use super::SettingsPaths;
use super::parser::*;
use super::snapshot;
use crate::infrastructure::storage::atomic_write;
use anyhow::{Context, Result, bail};
use regex::Regex;
use serde_json::{Map, Value, json};
use std::collections::HashSet;
use std::fs;
use tokio::process::Command;
use tokio_util::sync::CancellationToken;

pub async fn quickshell(
    paths: &SettingsPaths,
    payload: &Value,
    _cancellation: CancellationToken,
) -> Value {
    let settings = match sanitize_quickshell(paths, payload) {
        Ok(settings) => settings,
        Err(error) => return failure(error),
    };
    match write_runtime_settings(paths, settings) {
        Ok(()) => json!({"ok": true, "message": "SownteeShell Settings applied"}),
        Err(error) => failure(error),
    }
}

fn write_runtime_settings(paths: &SettingsPaths, settings: Map<String, Value>) -> Result<()> {
    let encoded = serde_json::to_string_pretty(&Value::Object(settings))? + "\n";
    atomic_write(&paths.runtime_settings, &encoded, Some(0o600))
}

pub async fn gtk(
    _paths: &SettingsPaths,
    payload: &Value,
    cancellation: CancellationToken,
) -> Value {
    let gtk_fb = snapshot::gtk_defaults();
    let qt_fb = snapshot::qt_defaults();
    let fb_str = |map: &serde_json::Map<String, Value>, key: &str, default: &str| {
        map.get(key)
            .and_then(Value::as_str)
            .unwrap_or(default)
            .to_string()
    };
    let fb_i64 = |map: &serde_json::Map<String, Value>, key: &str, default: i64| {
        map.get(key).and_then(Value::as_i64).unwrap_or(default)
    };

    let gtk_theme = match required_setting(payload, "gtkTheme", "GTK theme") {
        Ok(val) => val,
        Err(_) => fb_str(&gtk_fb, "gtkTheme", "adw-gtk3-dark"),
    };
    let icon_theme = match required_setting(payload, "iconTheme", "icon theme") {
        Ok(val) => val,
        Err(_) => fb_str(&gtk_fb, "iconTheme", "WhiteSur"),
    };
    let cursor_theme = match required_setting(payload, "cursorTheme", "cursor theme") {
        Ok(val) => val,
        Err(_) => fb_str(&gtk_fb, "cursorTheme", "Dark_Cursor"),
    };
    let font_name = match required_setting(payload, "fontName", "interface font") {
        Ok(val) => val,
        Err(_) => fb_str(&gtk_fb, "fontName", "SF Pro Text 10.5"),
    };
    let cursor_size =
        value_i64(payload, "cursorSize", fb_i64(&gtk_fb, "cursorSize", 24)).clamp(12, 128);
    let cursor_size_str = cursor_size.to_string();

    let values = [
        ("gtk-theme", &gtk_theme),
        ("icon-theme", &icon_theme),
        ("cursor-theme", &cursor_theme),
        ("cursor-size", &cursor_size_str),
        ("font-name", &font_name),
    ];

    for (key, value) in values {
        if let Err(error) = set_gsettings_value(key, value, &cancellation).await {
            return failure(error);
        }
    }

    let cursor_warning =
        crate::integrations::umbriel::config::update_cursor(&cursor_theme, cursor_size, cancellation.clone())
            .await
            .err()
            .map(|error| error.to_string());

    let qt_style = non_empty_string(payload, "qtStyle", &fb_str(&qt_fb, "qtStyle", "kvantum"));
    let qt_color_scheme = non_empty_string(
        payload,
        "qtColorScheme",
        &fb_str(&qt_fb, "qtColorScheme", "matugen"),
    );
    let qt_dialogs = allowed_string(
        payload,
        "qtDialogs",
        &fb_str(&qt_fb, "qtDialogs", "gtk3"),
        &["gtk3", "default", "xdgdesktopportal"],
    );

    // Synchronize Qt5 and Qt6 configuration (qt5ct / qt6ct)
    if let Err(error) = sync_qt_settings(
        &icon_theme,
        &font_name,
        &qt_style,
        &qt_color_scheme,
        &qt_dialogs,
    ) {
        eprintln!("Warning: failed to synchronize Qt settings: {error}");
    }

    // Synchronize GTK 3 and GTK 4 settings.ini
    if let Err(error) = sync_gtk_ini_settings(
        &gtk_theme,
        &icon_theme,
        &cursor_theme,
        cursor_size,
        &font_name,
    ) {
        eprintln!("Warning: failed to synchronize GTK settings.ini: {error}");
    }

    // Broadcast XSettings for XWayland applications
    let _ =
        crate::features::theme::xsettings::apply(&gtk_theme, &icon_theme, &cursor_theme, cursor_size as i32);

    let message = match &cursor_warning {
        Some(error) => {
            format!("GTK and Qt appearance applied; Umbriel cursor sync failed: {error}")
        }
        None => "GTK and Qt appearance applied".to_string(),
    };
    json!({"ok": true, "message": message, "warning": cursor_warning})
}

pub async fn general(
    paths: &SettingsPaths,
    payload: &Value,
    cancellation: CancellationToken,
) -> Value {
    let quickshell_payload = payload.get("quickshell").unwrap_or(&Value::Null);
    let gtk_payload = payload.get("gtk").unwrap_or(&Value::Null);

    let quickshell_result = quickshell(paths, quickshell_payload, cancellation.clone()).await;
    if quickshell_result.get("ok").and_then(Value::as_bool) != Some(true) {
        return quickshell_result;
    }

    let gtk_result = gtk(paths, gtk_payload, cancellation).await;
    if gtk_result.get("ok").and_then(Value::as_bool) != Some(true) {
        return gtk_result;
    }
    if gtk_result.get("warning").and_then(Value::as_str).is_some() {
        return gtk_result;
    }

    json!({"ok": true, "message": "General, GTK and Qt settings applied"})
}

fn sync_qt_settings(
    icon_theme: &str,
    font_name: &str,
    style: &str,
    color_scheme: &str,
    dialogs: &str,
) -> Result<()> {
    let (family, size) = parse_font_name(font_name);
    let qt5_font = format!("\"{family},{size},-1,5,50,0,0,0,0,0\"");
    let qt6_font = format!("\"{family},{size},-1,5,400,0,0,0,0,0,0,0,0,0,0,1,,0,0\"");

    let config_dir = std::env::var_os("XDG_CONFIG_HOME")
        .map(std::path::PathBuf::from)
        .or_else(|| {
            std::env::var_os("HOME").map(|home| std::path::PathBuf::from(home).join(".config"))
        })
        .context("could not determine user configuration directory")?;

    let qt5_path = config_dir.join("qt5ct/qt5ct.conf");
    let qt6_path = config_dir.join("qt6ct/qt6ct.conf");

    sync_single_qt_conf(
        &qt5_path,
        "qt5ct",
        &config_dir,
        icon_theme,
        &qt5_font,
        style,
        color_scheme,
        dialogs,
    )?;
    sync_single_qt_conf(
        &qt6_path,
        "qt6ct",
        &config_dir,
        icon_theme,
        &qt6_font,
        style,
        color_scheme,
        dialogs,
    )?;

    Ok(())
}

fn parse_font_name(font_name: &str) -> (String, String) {
    let text = font_name.trim();
    if let Ok(re) = Regex::new(r"^(.+?)\s+([0-9]+(?:\.[0-9]+)?)$") {
        if let Some(captures) = re.captures(text) {
            let family = captures
                .get(1)
                .map(|m| m.as_str().trim().to_string())
                .unwrap_or_else(|| "SF Pro Text".into());
            let size = captures
                .get(2)
                .map(|m| m.as_str().trim().to_string())
                .unwrap_or_else(|| "10.5".into());
            return (family, size);
        }
    }
    (text.to_string(), "10.5".into())
}

fn sync_single_qt_conf(
    path: &std::path::Path,
    ct_name: &str,
    config_dir: &std::path::Path,
    icon_theme: &str,
    font_value: &str,
    style: &str,
    color_scheme: &str,
    dialogs: &str,
) -> Result<()> {
    let target = fs::canonicalize(path).unwrap_or_else(|_| path.to_path_buf());
    let original = fs::read_to_string(&target).unwrap_or_default();

    let (custom_palette_val, resolved_color_path) = match color_scheme {
        "system" => (false, String::new()),
        "style" => (
            true,
            format!("~/.config/{ct_name}/colors/style-colors.conf"),
        ),
        val => {
            let kcolor_path = format!("/usr/share/color-schemes/{val}.colors");
            let local_kcolor = config_dir
                .parent()
                .unwrap_or(config_dir)
                .join(format!(".local/share/color-schemes/{val}.colors"));
            if local_kcolor.is_file() {
                (true, local_kcolor.to_string_lossy().to_string())
            } else if std::path::Path::new(&kcolor_path).is_file() {
                (true, kcolor_path)
            } else {
                let user_color = format!("~/.config/{ct_name}/colors/{val}.conf");
                let expanded_user_color = config_dir.join(format!("{ct_name}/colors/{val}.conf"));
                let system_color = format!("/usr/share/{ct_name}/colors/{val}.conf");
                if expanded_user_color.is_file() {
                    (true, user_color)
                } else if std::path::Path::new(&system_color).is_file() {
                    (true, system_color)
                } else {
                    (true, user_color)
                }
            }
        }
    };

    let updated = update_qt_conf_content(
        &original,
        icon_theme,
        font_value,
        style,
        &resolved_color_path,
        custom_palette_val,
        dialogs,
    );

    if let Some(parent) = target.parent() {
        let _ = fs::create_dir_all(parent);
    }
    fs::write(&target, updated.as_bytes())
        .with_context(|| format!("write {}", target.display()))?;
    Ok(())
}

fn update_qt_conf_content(
    original: &str,
    icon_theme: &str,
    font_value: &str,
    style: &str,
    color_scheme_path: &str,
    custom_palette: bool,
    dialogs: &str,
) -> String {
    if original.trim().is_empty() {
        return format!(
            "[Appearance]\ncolor_scheme_path={color_scheme_path}\ncustom_palette={custom_palette}\nicon_theme={icon_theme}\nstandard_dialogs={dialogs}\nstyle={style}\n\n[Fonts]\nfixed={font_value}\ngeneral={font_value}\n\n[Interface]\nactivate_item_on_single_click=1\nbuttonbox_layout=0\ncursor_flash_time=1000\ndialog_buttons_have_icons=1\ndouble_click_interval=400\ngui_effects=@Invalid()\nkeyboard_scheme=2\nmenus_have_icons=true\nshow_shortcuts_in_context_menus=true\nstylesheets=@Invalid()\ntoolbutton_style=4\nunderline_shortcut=1\nwheel_scroll_lines=3\n\n[Troubleshooting]\nforce_raster_widgets=1\nignored_applications=@Invalid()\n"
        );
    }

    let mut lines: Vec<String> = Vec::new();
    let mut in_appearance = false;
    let mut in_fonts = false;
    let mut found_style = false;
    let mut found_palette = false;
    let mut found_color = false;
    let mut found_icon = false;
    let mut found_dialogs = false;
    let mut found_fixed = false;
    let mut found_general = false;
    let mut has_appearance_header = false;
    let mut has_fonts_header = false;

    for line in original.lines() {
        let trimmed = line.trim();
        if trimmed.starts_with('[') && trimmed.ends_with(']') {
            if in_appearance {
                if !found_color {
                    lines.push(format!("color_scheme_path={color_scheme_path}"));
                }
                if !found_palette {
                    lines.push(format!("custom_palette={custom_palette}"));
                }
                if !found_icon {
                    lines.push(format!("icon_theme={icon_theme}"));
                }
                if !found_dialogs {
                    lines.push(format!("standard_dialogs={dialogs}"));
                }
                if !found_style {
                    lines.push(format!("style={style}"));
                }
            } else if in_fonts {
                if !found_fixed {
                    lines.push(format!("fixed={font_value}"));
                }
                if !found_general {
                    lines.push(format!("general={font_value}"));
                }
            }

            if trimmed == "[Appearance]" {
                in_appearance = true;
                in_fonts = false;
                has_appearance_header = true;
            } else if trimmed == "[Fonts]" {
                in_appearance = false;
                in_fonts = true;
                has_fonts_header = true;
            } else {
                in_appearance = false;
                in_fonts = false;
            }
            lines.push(line.to_string());
            continue;
        }

        if in_appearance {
            if trimmed.starts_with("style=") || trimmed.starts_with("style =") {
                lines.push(format!("style={style}"));
                found_style = true;
                continue;
            }
            if trimmed.starts_with("custom_palette=") || trimmed.starts_with("custom_palette =") {
                lines.push(format!("custom_palette={custom_palette}"));
                found_palette = true;
                continue;
            }
            if trimmed.starts_with("color_scheme_path=")
                || trimmed.starts_with("color_scheme_path =")
            {
                lines.push(format!("color_scheme_path={color_scheme_path}"));
                found_color = true;
                continue;
            }
            if trimmed.starts_with("icon_theme=") || trimmed.starts_with("icon_theme =") {
                lines.push(format!("icon_theme={icon_theme}"));
                found_icon = true;
                continue;
            }
            if trimmed.starts_with("standard_dialogs=") || trimmed.starts_with("standard_dialogs =")
            {
                lines.push(format!("standard_dialogs={dialogs}"));
                found_dialogs = true;
                continue;
            }
        }

        if in_fonts {
            if trimmed.starts_with("fixed=") || trimmed.starts_with("fixed =") {
                lines.push(format!("fixed={font_value}"));
                found_fixed = true;
                continue;
            }
            if trimmed.starts_with("general=") || trimmed.starts_with("general =") {
                lines.push(format!("general={font_value}"));
                found_general = true;
                continue;
            }
        }

        lines.push(line.to_string());
    }

    if in_appearance {
        if !found_color {
            lines.push(format!("color_scheme_path={color_scheme_path}"));
        }
        if !found_palette {
            lines.push(format!("custom_palette={custom_palette}"));
        }
        if !found_icon {
            lines.push(format!("icon_theme={icon_theme}"));
        }
        if !found_dialogs {
            lines.push(format!("standard_dialogs={dialogs}"));
        }
        if !found_style {
            lines.push(format!("style={style}"));
        }
    } else if in_fonts {
        if !found_fixed {
            lines.push(format!("fixed={font_value}"));
        }
        if !found_general {
            lines.push(format!("general={font_value}"));
        }
    }

    if !has_appearance_header {
        lines.push(String::new());
        lines.push("[Appearance]".to_string());
        lines.push(format!("color_scheme_path={color_scheme_path}"));
        lines.push(format!("custom_palette={custom_palette}"));
        lines.push(format!("icon_theme={icon_theme}"));
        lines.push(format!("standard_dialogs={dialogs}"));
        lines.push(format!("style={style}"));
    }
    if !has_fonts_header {
        lines.push(String::new());
        lines.push("[Fonts]".to_string());
        lines.push(format!("fixed={font_value}"));
        lines.push(format!("general={font_value}"));
    }

    let mut result = lines.join("\n");
    result.push('\n');
    result
}

fn sync_gtk_ini_settings(
    gtk_theme: &str,
    icon_theme: &str,
    cursor_theme: &str,
    cursor_size: i64,
    font_name: &str,
) -> Result<()> {
    let config_dir = std::env::var_os("XDG_CONFIG_HOME")
        .map(std::path::PathBuf::from)
        .or_else(|| {
            std::env::var_os("HOME").map(|home| std::path::PathBuf::from(home).join(".config"))
        })
        .context("could not determine user configuration directory")?;

    for version in &["gtk-3.0", "gtk-4.0"] {
        let ini_path = config_dir.join(version).join("settings.ini");
        if ini_path.is_file() {
            let _ = update_gtk_ini_file(
                &ini_path,
                gtk_theme,
                icon_theme,
                cursor_theme,
                cursor_size,
                font_name,
            );
        }
    }
    Ok(())
}

fn update_gtk_ini_file(
    path: &std::path::Path,
    gtk_theme: &str,
    icon_theme: &str,
    cursor_theme: &str,
    cursor_size: i64,
    font_name: &str,
) -> Result<()> {
    let target = fs::canonicalize(path).unwrap_or_else(|_| path.to_path_buf());
    let original = fs::read_to_string(&target)?;
    let updated = update_gtk_ini_content(
        &original,
        gtk_theme,
        icon_theme,
        cursor_theme,
        cursor_size,
        font_name,
    );
    atomic_write(&target, &updated, Some(0o644))?;
    Ok(())
}

fn update_gtk_ini_content(
    original: &str,
    gtk_theme: &str,
    icon_theme: &str,
    cursor_theme: &str,
    cursor_size: i64,
    font_name: &str,
) -> String {
    let mut lines: Vec<String> = original.lines().map(str::to_string).collect();
    let mut found_theme = false;
    let mut found_icon = false;
    let mut found_cursor_theme = false;
    let mut found_cursor_size = false;
    let mut found_font = false;

    for line in &mut lines {
        let trimmed = line.trim();
        if trimmed.starts_with("gtk-theme-name=") || trimmed.starts_with("gtk-theme-name =") {
            *line = format!("gtk-theme-name={gtk_theme}");
            found_theme = true;
        } else if trimmed.starts_with("gtk-icon-theme-name=")
            || trimmed.starts_with("gtk-icon-theme-name =")
        {
            *line = format!("gtk-icon-theme-name={icon_theme}");
            found_icon = true;
        } else if trimmed.starts_with("gtk-cursor-theme-name=")
            || trimmed.starts_with("gtk-cursor-theme-name =")
        {
            *line = format!("gtk-cursor-theme-name={cursor_theme}");
            found_cursor_theme = true;
        } else if trimmed.starts_with("gtk-cursor-theme-size=")
            || trimmed.starts_with("gtk-cursor-theme-size =")
        {
            *line = format!("gtk-cursor-theme-size={cursor_size}");
            found_cursor_size = true;
        } else if trimmed.starts_with("gtk-font-name=") || trimmed.starts_with("gtk-font-name =") {
            *line = format!("gtk-font-name={font_name}");
            found_font = true;
        }
    }

    if !found_theme {
        lines.push(format!("gtk-theme-name={gtk_theme}"));
    }
    if !found_icon {
        lines.push(format!("gtk-icon-theme-name={icon_theme}"));
    }
    if !found_cursor_theme {
        lines.push(format!("gtk-cursor-theme-name={cursor_theme}"));
    }
    if !found_cursor_size {
        lines.push(format!("gtk-cursor-theme-size={cursor_size}"));
    }
    if !found_font {
        lines.push(format!("gtk-font-name={font_name}"));
    }

    let mut result = lines.join("\n");
    result.push('\n');
    result
}

fn required_setting(payload: &Value, key: &str, label: &str) -> Result<String> {
    let value = payload
        .get(key)
        .and_then(Value::as_str)
        .map(str::trim)
        .filter(|value| !value.is_empty())
        .with_context(|| format!("{label} is required"))?;
    if value.len() > 256 || value.chars().any(char::is_control) {
        bail!("{label} contains invalid characters");
    }
    Ok(value.into())
}

async fn set_gsettings_value(
    key: &str,
    value: &str,
    cancellation: &CancellationToken,
) -> Result<()> {
    if cancellation.is_cancelled() {
        bail!("GTK appearance update cancelled");
    }

    let mut command = Command::new("gsettings");
    command
        .args(["set", "org.gnome.desktop.interface", key, value])
        .kill_on_drop(true);
    let output = tokio::select! {
        result = command.output() => result.with_context(|| format!("run gsettings for {key}"))?,
        _ = cancellation.cancelled() => bail!("GTK appearance update cancelled"),
    };
    if !output.status.success() {
        let message = String::from_utf8_lossy(&output.stderr).trim().to_string();
        bail!(
            "could not set {key}: {}",
            if message.is_empty() {
                "gsettings failed"
            } else {
                &message
            }
        );
    }
    Ok(())
}

fn sanitize_quickshell(paths: &SettingsPaths, payload: &Value) -> Result<Map<String, Value>> {
    let defaults = snapshot::defaults();
    let mut stored = fs::read_to_string(&paths.runtime_settings)
        .ok()
        .and_then(|source| serde_json::from_str::<Value>(&source).ok())
        .and_then(|value| value.as_object().cloned())
        .unwrap_or_default();
    let legacy_timeout = stored
        .get("notificationPopupDuration")
        .cloned()
        .or_else(|| defaults.get("notificationPopupDuration").cloned())
        .unwrap_or_else(|| json!(5000));
    stored
        .entry("notificationLowTimeout")
        .or_insert_with(|| legacy_timeout.clone());
    stored
        .entry("notificationNormalTimeout")
        .or_insert(legacy_timeout);
    if !valid_privacy(stored.get("notificationLockscreenPrivacy")) {
        let show = stored
            .get("notificationShowOnLock")
            .map(snapshot::json_truthy)
            .unwrap_or(false);
        stored.insert(
            "notificationLockscreenPrivacy".into(),
            Value::String(if show { "full" } else { "hidden" }.into()),
        );
    }
    let mut supplied = payload.as_object().cloned().unwrap_or_default();
    if !valid_privacy(supplied.get("notificationLockscreenPrivacy"))
        && supplied.contains_key("notificationShowOnLock")
    {
        let show = supplied
            .get("notificationShowOnLock")
            .map(snapshot::json_truthy)
            .unwrap_or(false);
        supplied.insert(
            "notificationLockscreenPrivacy".into(),
            Value::String(if show { "full" } else { "hidden" }.into()),
        );
    }
    let legacy_blur = stored
        .get("shellBlurEnabled")
        .map(snapshot::json_truthy)
        .unwrap_or(true);
    for key in snapshot::blur_keys() {
        stored.entry(*key).or_insert(Value::Bool(legacy_blur));
    }

    let mut merged = defaults.clone();
    for (key, value) in stored.into_iter().chain(supplied) {
        if defaults.contains_key(&key) {
            merged.insert(key, value);
        }
    }
    let mut settings = merged.clone();
    for name in [
        "fontName",
        "greeterDefaultSession",
        "profileImagePath",
        "latLon",
        "apiWeather",
        "steamUsername",
        "steamWebApiKey",
        "launcherKlipyApiKey",
        "wallhavenUsername",
        "wallhavenApiKey",
        "wallFolderPath",
        "liveWallFolderPath",
        "wallpaperScalingMode",
        "captureRecordingDirPath",
        "captureRecordingCodec",
        "captureRecordingQuality",
        "captureRecordingMicrophoneSource",
        "captureRecordingMode",
        "captureScreenshotAction",
        "captureScreenshotFilenameTemplate",
        "captureScreenshotFormat",
        "captureEditorTool",
        "captureEditorColor",
        "wallpaperEngineAssetsDirPath",
        "wallpaperEngineWorkshopDirPath",
        "defaultAudioPlayer",
        "defaultBrowser",
        "defaultDocumentViewer",
        "defaultEditor",
        "defaultFileManager",
        "defaultImageViewer",
        "displayMainOutput",
        "defaultTerminal",
        "defaultVideoPlayer",
        "notificationBlockedApps",
        "notificationHistoryExcludedApps",
        "notificationLockscreenPrivacy",
    ] {
        let fallback = defaults.get(name).map(json_text).unwrap_or_default();
        settings.insert(
            name.into(),
            Value::String(
                merged
                    .get(name)
                    .map(json_text)
                    .unwrap_or(fallback)
                    .trim()
                    .to_string(),
            ),
        );
    }
    if settings
        .get("fontName")
        .and_then(Value::as_str)
        .unwrap_or_default()
        .is_empty()
    {
        settings.insert("fontName".into(), Value::String("Inter Variable".into()));
    }
    let greeter_session = settings
        .get("greeterDefaultSession")
        .and_then(Value::as_str)
        .unwrap_or_default()
        .chars()
        .take(80)
        .filter(|character| {
            character.is_ascii_alphanumeric() || matches!(character, '.' | '_' | '+' | '-')
        })
        .collect::<String>();
    settings.insert(
        "greeterDefaultSession".into(),
        Value::String(if greeter_session.is_empty() {
            "umbriel".into()
        } else {
            greeter_session
        }),
    );

    let prefix_defaults = [
        ("launcherClipboardPrefix", "c"),
        ("launcherFilesPrefix", "f"),
        ("launcherCalculatorPrefix", "="),
        ("launcherEmojiPrefix", "e"),
        ("launcherGifPrefix", "g"),
        ("launcherStickerPrefix", "s"),
    ];
    let available_fallbacks = prefix_defaults.map(|(_, fallback)| fallback);
    let mut used_prefixes = HashSet::new();
    for (name, fallback) in prefix_defaults {
        let prefix = merged
            .get(name)
            .map(json_text)
            .unwrap_or_else(|| fallback.into())
            .chars()
            .filter(|character| !character.is_whitespace())
            .collect::<String>();
        let mut candidate = if prefix.is_empty() {
            fallback.to_string()
        } else {
            prefix.chars().take(3).collect()
        };
        if used_prefixes.contains(&candidate.to_lowercase()) {
            candidate = available_fallbacks
                .iter()
                .find(|value| !used_prefixes.contains(&value.to_lowercase()))
                .copied()
                .unwrap_or(fallback)
                .to_string();
        }
        used_prefixes.insert(candidate.to_lowercase());
        settings.insert(name.into(), Value::String(candidate));
    }

    let time_pattern = Regex::new(r"^(?:[01]\d|2[0-3]):[0-5]\d$")?;
    for (name, fallback) in [
        ("notificationDndStart", "23:00"),
        ("notificationDndEnd", "07:00"),
    ] {
        let value = merged
            .get(name)
            .map(json_text)
            .unwrap_or_else(|| fallback.into())
            .trim()
            .to_string();
        settings.insert(
            name.into(),
            Value::String(if time_pattern.is_match(&value) {
                value
            } else {
                fallback.into()
            }),
        );
    }
    set_enum(
        &mut settings,
        &merged,
        "barDensity",
        "comfortable",
        &["compact", "comfortable", "spacious"],
        false,
    );
    set_enum(
        &mut settings,
        &merged,
        "launcherCalculatorAngleMode",
        "rad",
        &["deg", "rad"],
        true,
    );
    set_enum(
        &mut settings,
        &merged,
        "temperatureUnit",
        "celsius",
        &["celsius", "fahrenheit"],
        true,
    );
    set_enum(
        &mut settings,
        &merged,
        "wallpaperScalingMode",
        "fill",
        &["fill", "fit", "stretch"],
        true,
    );
    for name in ["idleSleepAction", "idleBatterySleepAction"] {
        set_enum(
            &mut settings,
            &merged,
            name,
            "suspend",
            &["none", "suspend", "suspend-then-hibernate", "hibernate"],
            true,
        );
    }
    set_enum(
        &mut settings,
        &merged,
        "notificationPosition",
        "top",
        &["top", "top-right", "bottom-right"],
        false,
    );
    set_enum(
        &mut settings,
        &merged,
        "notificationLockscreenPrivacy",
        "hidden",
        &["hidden", "icons", "full"],
        true,
    );
    let show_on_lock = settings
        .get("notificationLockscreenPrivacy")
        .and_then(Value::as_str)
        != Some("hidden");
    settings.insert("notificationShowOnLock".into(), Value::Bool(show_on_lock));
    set_enum(
        &mut settings,
        &merged,
        "osdPosition",
        "bottom",
        &["top", "bottom"],
        false,
    );
    normalize_existing_enum(
        &mut settings,
        "captureRecordingCodec",
        "hevc",
        &["h264", "hevc"],
    );
    normalize_existing_enum(
        &mut settings,
        "captureRecordingQuality",
        "high",
        &["medium", "high", "very_high"],
    );
    normalize_existing_enum(
        &mut settings,
        "captureRecordingMode",
        "region",
        &["region", "screen"],
    );
    snapshot::migrate_capture_action(&mut settings);
    normalize_existing_enum(
        &mut settings,
        "captureScreenshotAction",
        "notification",
        &["notification", "editor", "silent"],
    );
    normalize_existing_enum(
        &mut settings,
        "captureScreenshotFormat",
        "png",
        &["png", "jpeg", "webp"],
    );
    let microphone_source = settings
        .get("captureRecordingMicrophoneSource")
        .map(json_text)
        .unwrap_or_default()
        .replace('\0', "")
        .trim()
        .chars()
        .take(512)
        .collect::<String>();
    settings.insert(
        "captureRecordingMicrophoneSource".into(),
        Value::String(if microphone_source.is_empty() {
            "default_input".into()
        } else {
            microphone_source
        }),
    );
    let filename_template = settings
        .get("captureScreenshotFilenameTemplate")
        .map(json_text)
        .unwrap_or_default()
        .replace('\0', "")
        .trim()
        .replace(['/', '\\'], "-")
        .chars()
        .take(128)
        .collect::<String>();
    settings.insert(
        "captureScreenshotFilenameTemplate".into(),
        Value::String(if filename_template.is_empty() {
            "{date}_{time}-edited".into()
        } else {
            filename_template
        }),
    );
    normalize_existing_enum(
        &mut settings,
        "captureEditorTool",
        "pen",
        &[
            "select",
            "pen",
            "line",
            "rectangle",
            "ellipse",
            "arrow",
            "highlight",
            "blur",
            "pixelate",
            "text",
            "number",
            "callout",
            "loupe",
            "crop",
            "ocr",
            "eraser",
        ],
    );
    let recording_countdown = python_i64(merged.get("captureRecordingCountdown"), 0);
    settings.insert(
        "captureRecordingCountdown".into(),
        json!(if [0, 3, 5, 10].contains(&recording_countdown) {
            recording_countdown
        } else {
            0
        }),
    );

    for (name, minimum, maximum, fallback) in [
        ("barHeight", 40, 72, 50),
        ("caffeineAutoDisableMinutes", 0, 720, 0),
        ("idleBatteryDisplayTimeout", 0, 86400, 300),
        ("idleBatteryLockTimeout", 0, 86400, 300),
        ("idleBatterySuspendTimeout", 0, 86400, 900),
        ("idleDimDuration", 0, 30, 5),
        ("idleDisplayTimeout", 0, 86400, 600),
        ("idleLockedDisplayTimeout", 0, 86400, 60),
        ("idleLockTimeout", 0, 86400, 600),
        ("idleSuspendTimeout", 0, 86400, 0),
        ("lockFaceMaxAttempts", 1, 3, 3),
        ("launcherMaxResults", 5, 50, 20),
        ("notificationCriticalTimeout", 0, 60000, 0),
        ("notificationHistoryLimit", 0, 500, 100),
        ("notificationLowTimeout", 0, 60000, 5000),
        ("notificationMaxVisible", 1, 6, 3),
        ("notificationNormalTimeout", 0, 60000, 5000),
        ("notificationPopupDuration", 1000, 30000, 5000),
        ("osdDuration", 500, 10000, 2000),
        ("wallpaperBatteryFps", 5, 60, 20),
        ("wallpaperEngineFps", 5, 165, 30),
        ("wallpaperTransitionDuration", 0, 2000, 360),
        ("matugenTransitionDuration", 0, 2000, 300),
        ("captureRecordingFps", 5, 165, 60),
        ("captureScreenshotQuality", 1, 100, 90),
        ("captureEditorWidth", 1, 96, 6),
    ] {
        let value = python_i64(merged.get(name), fallback).clamp(minimum, maximum);
        settings.insert(name.into(), json!(value));
    }
    for (name, minimum, maximum, fallback) in [
        ("audioMaxVolume", 0.5, 1.5, 1.0),
        ("idleDimOpacity", 0.2, 0.9, 0.55),
        ("shellAnimationScale", 0.0, 2.0, 1.0),
        ("shellBlurBarOpacityDark", 0.0, 1.0, 0.24),
        ("shellBlurBarOpacityLight", 0.0, 1.0, 0.86),
        ("shellBlurPanelOpacityDark", 0.0, 1.0, 0.76),
        ("shellBlurPanelOpacityLight", 0.0, 1.0, 0.88),
        ("shellComponentShadowBlur", 0.0, 64.0, 10.0),
        ("shellComponentShadowOffsetX", -32.0, 32.0, 0.0),
        ("shellComponentShadowOffsetY", -32.0, 32.0, 2.0),
        ("shellComponentShadowOpacity", 0.0, 1.0, 0.18),
        ("shellComponentShadowSpread", -32.0, 32.0, 0.0),
        ("shellShadowBlur", 0.0, 64.0, 18.0),
        ("shellShadowOffsetX", -32.0, 32.0, 0.0),
        ("shellShadowOffsetY", -32.0, 32.0, 3.0),
        ("shellShadowOpacity", 0.0, 1.0, 0.28),
        ("shellShadowSpread", -32.0, 32.0, 1.0),
    ] {
        let value = python_f64(merged.get(name), fallback).clamp(minimum, maximum);
        settings.insert(name.into(), json!(value));
    }
    for (name, fallback) in [
        ("barShowActiveClient", true),
        ("barShowBattery", true),
        ("barShowBluetooth", true),
        ("barShowClock", true),
        ("barShowMedia", true),
        ("barShowMicrophone", true),
        ("barShowNetwork", true),
        ("barShowNotifications", true),
        ("barShowRecording", true),
        ("barShowSysTray", true),
        ("barShowWeather", true),
        ("barShowWorkspaces", true),
        ("cavaEnabled", true),
        ("idleEnabled", true),
        ("idleLockBeforeSleep", true),
        ("idleRespectInhibitors", true),
        ("idleSeparatePowerProfiles", false),
        ("lockFaceRetryOnWake", true),
        ("launcherCalculatorEnabled", true),
        ("launcherClipboardAutoPaste", true),
        ("launcherClipboardEnabled", true),
        ("launcherEmojiEnabled", true),
        ("launcherFilesEnabled", true),
        ("launcherFuzzySearch", true),
        ("launcherGifEnabled", true),
        ("launcherStickerEnabled", true),
        ("notificationDndScheduleEnabled", false),
        ("notificationShowInFullscreen", true),
        ("osdEnabled", true),
        ("osdShowBrightness", true),
        ("osdShowMicrophone", true),
        ("osdShowVolume", true),
        ("shellBlurBarEnabled", true),
        ("shellBlurControlLeftEnabled", true),
        ("shellBlurControlRightEnabled", true),
        ("shellBlurDockEnabled", true),
        ("shellBlurLauncherEnabled", true),
        ("shellBlurNotificationEnabled", true),
        ("shellBlurOsdEnabled", true),
        ("shellBlurSettingsEnabled", true),
        ("shellComponentShadowEnabled", true),
        ("shellLowPowerMode", false),
        ("shellReducedMotion", false),
        ("shellShadowEnabled", true),
        ("wallpaperPauseOnFullscreen", true),
        ("wallpaperPauseOnLock", true),
        ("matugenEnabled", true),
        ("matugenAnimateColors", true),
        ("captureAutoCopyScreenshot", true),
        ("captureAutoCopyRecording", true),
        ("captureRecordingMicrophone", false),
        ("captureRecordingCursor", true),
        ("clock24h", true),
        ("wallhavenShowNsfw", false),
        ("wallpaperWorkshopShowNsfw", false),
        ("greeterRememberLastSession", false),
    ] {
        let value = merged
            .get(name)
            .map(snapshot::json_truthy)
            .unwrap_or(fallback);
        settings.insert(name.into(), Value::Bool(value));
    }
    let privacy = settings
        .get("notificationLockscreenPrivacy")
        .and_then(Value::as_str)
        .unwrap_or_default();
    settings.insert(
        "notificationShowOnLock".into(),
        Value::Bool(privacy != "hidden"),
    );
    Ok(settings)
}

fn valid_privacy(value: Option<&Value>) -> bool {
    value
        .map(json_text)
        .map(|value| {
            matches!(
                value.to_ascii_lowercase().as_str(),
                "hidden" | "icons" | "full"
            )
        })
        .unwrap_or(false)
}

fn set_enum(
    settings: &mut Map<String, Value>,
    merged: &Map<String, Value>,
    name: &str,
    fallback: &str,
    allowed: &[&str],
    lowercase: bool,
) {
    let mut value = merged
        .get(name)
        .map(json_text)
        .unwrap_or_else(|| fallback.into());
    if lowercase {
        value = value.to_ascii_lowercase();
    }
    if !allowed.contains(&value.as_str()) {
        value = fallback.into();
    }
    settings.insert(name.into(), Value::String(value));
}

fn normalize_existing_enum(
    settings: &mut Map<String, Value>,
    name: &str,
    fallback: &str,
    allowed: &[&str],
) {
    let value = settings.get(name).map(json_text).unwrap_or_default();
    if !allowed.contains(&value.as_str()) {
        settings.insert(name.into(), Value::String(fallback.into()));
    }
}

fn python_i64(value: Option<&Value>, fallback: i64) -> i64 {
    match value {
        Some(Value::Bool(value)) => i64::from(*value),
        Some(Value::Number(value)) => value
            .as_i64()
            .or_else(|| value.as_f64().map(|value| value as i64))
            .unwrap_or(fallback),
        Some(Value::String(value)) => value.trim().parse().unwrap_or(fallback),
        _ => fallback,
    }
}

fn python_f64(value: Option<&Value>, fallback: f64) -> f64 {
    match value {
        Some(Value::Bool(value)) => f64::from(u8::from(*value)),
        Some(Value::Number(value)) => value.as_f64().unwrap_or(fallback),
        Some(Value::String(value)) => value.trim().parse().unwrap_or(fallback),
        _ => fallback,
    }
}

fn non_empty_string(payload: &Value, name: &str, fallback: &str) -> String {
    let value = value_string(payload, name, fallback).trim().to_string();
    if value.is_empty() {
        fallback.to_string()
    } else {
        value
    }
}

fn allowed_string(payload: &Value, name: &str, fallback: &str, allowed: &[&str]) -> String {
    let value = value_string(payload, name, fallback);
    if allowed.contains(&value.as_str()) {
        value
    } else {
        fallback.to_string()
    }
}

fn json_text(value: &Value) -> String {
    match value {
        Value::String(value) => value.clone(),
        Value::Bool(value) => {
            if *value {
                "True".into()
            } else {
                "False".into()
            }
        }
        Value::Null => "None".into(),
        Value::Number(value) => value.to_string(),
        value => value.to_string(),
    }
}

fn failure(error: impl std::fmt::Display) -> Value {
    json!({"ok": false, "message": error.to_string()})
}

#[cfg(test)]
mod tests {
    #[test]
    fn shell_settings_roundtrip_without_compositor_files() {
        let directory =
            std::env::temp_dir().join(format!("shell-settings-{}", uuid::Uuid::new_v4()));
        fs::create_dir_all(&directory).unwrap();
        let paths = SettingsPaths {
            sownteeshell_dir: directory.clone(),
            config_qml: directory.join("Config.qml"),
            runtime_settings: directory.join("settings.json"),
        };
        assert_eq!(
            sanitize_quickshell(&paths, &json!({})).unwrap()["barDensity"],
            "comfortable"
        );
        for (supplied, expected) in [
            ("compact", "compact"),
            ("comfortable", "comfortable"),
            ("invalid", "comfortable"),
        ] {
            let settings = sanitize_quickshell(&paths, &json!({"barDensity": supplied})).unwrap();
            assert_eq!(settings["barDensity"], expected);
            write_runtime_settings(&paths, settings).unwrap();
            let stored: Value =
                serde_json::from_str(&fs::read_to_string(&paths.runtime_settings).unwrap())
                    .unwrap();
            assert_eq!(stored["barDensity"], expected);
        }
        let path = &paths.runtime_settings;
        fs::write(path, r#"{"barDensity":"compact","barHeight":60}"#).unwrap();
        let updated = sanitize_quickshell(&paths, &json!({"clock24h": false})).unwrap();
        assert_eq!(updated["barDensity"], "compact");
        assert_eq!(updated["barHeight"], 60);
        assert_eq!(updated["clock24h"], false);
        for (action, expected) in [
            ("copy", "silent"),
            ("save", "silent"),
            ("silent", "silent"),
            ("editor", "editor"),
            ("unknown", "notification"),
        ] {
            let settings = sanitize_quickshell(
                &paths,
                &json!({"captureScreenshotAction": action, "captureScreenshotDirPath": "/old"}),
            )
            .unwrap();
            assert_eq!(settings["captureScreenshotAction"], expected);
            assert!(!settings.contains_key("captureScreenshotDirPath"));
        }
        for invalid in ["not json", "[]", r#"{"barDensity":true}"#] {
            fs::write(path, invalid).unwrap();
            assert_eq!(
                sanitize_quickshell(&paths, &json!({})).unwrap()["barDensity"],
                "comfortable"
            );
        }
        fs::remove_dir_all(directory).unwrap();
    }

    #[test]
    fn updates_gtk_ini_settings() {
        let sample = "[Settings]\ngtk-theme-name=OldTheme\ngtk-cursor-theme-size=24\n";
        let updated =
            update_gtk_ini_content(sample, "NewTheme", "NewIcons", "NewCursor", 32, "Inter 11");
        assert!(updated.contains("gtk-theme-name=NewTheme"));
        assert!(updated.contains("gtk-icon-theme-name=NewIcons"));
        assert!(updated.contains("gtk-cursor-theme-name=NewCursor"));
        assert!(updated.contains("gtk-cursor-theme-size=32"));
        assert!(updated.contains("gtk-font-name=Inter 11"));
    }

    use super::*;

    #[test]
    fn parses_font_names_with_sizes() {
        let (family, size) = parse_font_name("SF Pro Text 10.5");
        assert_eq!(family, "SF Pro Text");
        assert_eq!(size, "10.5");

        let (family, size) = parse_font_name("Inter Variable 11");
        assert_eq!(family, "Inter Variable");
        assert_eq!(size, "11");

        let (family, size) = parse_font_name("Noto Sans");
        assert_eq!(family, "Noto Sans");
        assert_eq!(size, "10.5");
    }

    #[test]
    fn updates_qt_conf_in_memory() {
        let sample = "[Appearance]\nicon_theme=OldTheme\nstyle=kvantum\n\n[Fonts]\nfixed=\"OldFont,10,-1,5,50,0,0,0,0,0\"\ngeneral=\"OldFont,10,-1,5,50,0,0,0,0,0\"\n";
        let temp_dir = std::env::temp_dir().join(format!("qt_test_{}", std::process::id()));
        let _ = fs::create_dir_all(&temp_dir);
        let file_path = temp_dir.join("qt5ct.conf");
        fs::write(&file_path, sample).unwrap();

        sync_single_qt_conf(
            &file_path,
            "qt5ct",
            &temp_dir,
            "WhiteSur",
            "\"SF Pro Text,10.5,-1,5,50,0,0,0,0,0\"",
            "kvantum",
            "matugen",
            "gtk3",
        )
        .unwrap();
        let content = fs::read_to_string(&file_path).unwrap();
        assert!(content.contains("icon_theme=WhiteSur"));
        assert!(content.contains("style=kvantum"));
        assert!(content.contains("standard_dialogs=gtk3"));
        assert!(content.contains("color_scheme_path="));
        assert!(content.contains("matugen.conf"));
        assert!(content.contains("general=\"SF Pro Text,10.5,-1,5,50,0,0,0,0,0\""));
        assert!(content.contains("fixed=\"SF Pro Text,10.5,-1,5,50,0,0,0,0,0\""));
        let _ = fs::remove_file(&file_path);
        let _ = fs::remove_dir(&temp_dir);
    }
}
