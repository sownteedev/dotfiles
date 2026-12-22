<div align="center">

# SownteeShell

**A wallpaper-driven Material You desktop shell for Umbriel, built with Quickshell and Qt 6.**

[![Arch Linux](https://img.shields.io/badge/ARCH%20LINUX-PERSONAL%20SETUP-6d92bf?style=for-the-badge&labelColor=111418&logo=archlinux&logoColor=D9E0EE)](https://archlinux.org/)
[![Umbriel](https://img.shields.io/badge/UMBRIEL-WAYLAND%20COMPOSITOR-da696f?style=for-the-badge&labelColor=111418)](https://github.com/noctalia-dev/umbriel)
[![Quickshell](https://img.shields.io/badge/QUICKSHELL-QT%206%20%2F%20QML-74be88?style=for-the-badge&labelColor=111418&logo=qt&logoColor=D9E0EE)](https://quickshell.org/)

</div>

> [!IMPORTANT]
> SownteeShell is my personal Arch Linux and Umbriel setup. It is tuned around my workflow, hardware, and services, so treat it as a showcase and reference implementation rather than a supported drop-in desktop.

<!-- <div align="center">
  <video
    src=""
    controls
    playsinline
    preload="metadata"
    width="900">
  </video>
</div> -->

[Highlights](#highlights) · [Using SownteeShell](#using-sownteeshell) · [Configuration](#where-settings-are-saved) · [Dependencies](#dependencies) · [Backend and IPC](backend/README.md)

## Highlights

### Desktop and navigation

- **Umbriel workspaces** show windows per output, dim minimized apps and mark always-on-top windows with a pin. Drag to reorder or move a window between workspaces while keeping focus on the window you were using. Umbriel manages scrolling, dwindle, master and stacking layouts.
- **Dynamic Dock** for pinned and running applications, with drag ordering, live window previews, focus-aware unread badges, right-click pinning, and overlap-aware auto-hide.
- **Launcher and All Apps** with fuzzy application search, a full-screen paged grid, horizontal touchpad navigation, keyboard control, contextual app actions, package-aware Pacman/Flatpak uninstall, and persistent drag-and-drop folders with rename and drag-out ungrouping.
- **Search providers** for files (`f`), clipboard (`c`), calculator (`=`), a unified emoji/Unicode catalog (`e`), and lazy KLIPY GIF (`g`) or sticker (`s`) grids when an API key is configured. Clipboard history supports pinned text, URLs, colors, file lists, images, and video thumbnails with optional direct paste.
- **Configurable bar** with workspaces, active client, media and Cava, weather, battery, Wi-Fi, Bluetooth, microphone privacy, recording, notifications, clock, and StatusNotifier items.

### Panels, productivity, and system control

- **Left panel** with Weather, Music, Stats, and Timer: OpenWeather/GeoClue forecasts, MPRIS playback, album art, system charts, process management, and countdown timers. Click a synced lyric to seek. [Lyrics](backend/README.md#lyrics-lookup) use word-by-word highlighting when available, then timed lines or plain text.
- A standalone, responsive **SownteeShell Calendar** with:
    - Week/month views, Vietnamese lunar dates, a current-time indicator with auto-scroll, timeline zoom, and filtered event/task search with jump-to-date results.
    - Multi-day drag-to-create with 15-minute snapping and time validation; drag-to-move/resize for editable, non-recurring timed events. Other entry types use their editors.
    - Event details, all-day mode, calendar selection, location, description, daily/weekly/monthly/yearly recurrence with intervals and end rules, one synced reminder, availability, privacy, and iCalendar preview/import.
    - Multi-account Google Tasks with list selection, colors, inline editing/completion, dated tasks, and independently visible device-local tasks.
    - [Google, Microsoft, and iCloud/CalDAV](backend/README.md#calendar-daemon) accounts with independent visibility, background sync, and last-sync status. Cancel a pending browser login and retry without restarting the shell. Google reconnect keeps the original account.
- **Right panel** with Notifications, Wi-Fi/Ethernet, Bluetooth, Display, Power, and Volume: hardware-aware network controls, IPv4/IPv6 profiles, Wi-Fi QR sharing, AirPods battery levels, and per-app PipeWire mixing with peak meters and device routing.
- **Desktop and laptop power controls** with detected power modes, startup defaults, idle/sleep settings, and supported battery features: health, charge limits, low-battery automation, and separate battery/AC policies.
- **Display control** with single-screen, Duplicate, and Extend modes, independent main-display and Umbriel startup-focus choices, and drag arrangement with a 15-second revert safeguard. Includes orientation, resolution, refresh rate, scale, VRR, multi-output `wl-mirror` mirroring with source/target and Fit/Fill choices, DDC/CI brightness, and Sunshine output selection.
- **Persistent rotation shortcuts** via `sownteeshell display rotate left|right|normal [output]`. Unlike Display settings, [rotation shortcuts](backend/README.md#rotation-shortcuts) save immediately without a confirmation. Omit the output to rotate the focused display.
- **System telemetry** with battery health and supported charge thresholds, power profiles, `auto-cpufreq`, Arch/AUR/Flatpak updates, live CPU/RAM/GPU charts, grouped process management, and RSS/PSS memory details.
- **Quick controls** for Airplane Mode, Caffeine, DND, night light, power profiles, Tailscale, and Cloudflare WARP, with edge-drag access to both panels.

### Settings

- Searchable, responsive, resizable **SownteeShell Settings** with an MD3 Home dashboard, category shortcuts, palette preview, and animated tab transitions.
- **GTK & Qt appearance** and default applications: themes, shared icons, cursors, fonts, Qt styles/colors/dialogs, and preferred browser, file manager, terminal, editor, and image/video viewers. Settings synchronize across GTK, Qt, GSettings, and XWayland.
- **Umbriel Settings** covers window appearance and colors, layout, workspaces, input devices, animation curves, effects, overview and hot corners. The available individual controls depend on the installed Umbriel schema and the running compositor.
- **Appearance → Title Bar → Buttons** lets you drag buttons into place, click to hide one and use **+** to bring it back. **Layout → Exit fullscreen** lets you choose whether opening a tiled, floating or pinned window exits fullscreen. Turn all three off to stay in fullscreen.
- **Keybinds** shows all groups in one scrollable list. Use **+** beside a group to add a shortcut there, or **Add → New group** to save a named `## Group name` heading with its first shortcut in `include/keybinds.toml`. Recording, conflict checks and submaps are supported. **Global shortcuts** lets you remap shortcuts registered by apps.
- **Umbriel → Input → Allow X11 input without prompting** controls whether all X11 apps can emulate keyboard and pointer input without permission. Leave it off to keep permission prompts.
- Dedicated editors handle window and layer rules, scratchpads, autostart, environment variables and output profiles. **Umbriel → Advanced** groups lid events, GPU exclusions, security contexts and schema details.
- Shell controls for typography, bar modules, launcher providers, notifications, wallpapers, the screenshot editor, screen recording, integrations, audio, OSDs, idle behavior, and performance.
- **Umbriel → Overview → Window switcher** configures Alt+Tab previews, layout, focus order, icons and workspace/display scope.
- **Startup & Services** with searchable Startup Apps, User Services, and System Services, live status filters, start/stop/restart controls, boot or login toggles, and Polkit-backed system actions. All three virtualized lists scroll independently on one fixed page, with search always visible.
- Per-surface blur, light/dark surface opacity, separate panel/component shadows, reduced motion, low-power mode, dependency diagnostics, and scoped cache cleanup.
- A shared profile image for Settings, Polkit, and Greetd, plus Howdy face-model management when supported.
- **[SownteeShell Connect](backend/README.md#wallpaper-website-accounts)** for Wallhaven and Steam Community in **Settings → Integrations**, with themed sign-in windows and persistent website sessions. Expired sessions still require sign-in.

### Wallpapers and Material You

- Static images, GIFs, and local videos, with isolated video rendering and memory reclaimed when playback stops.
- Wallpaper Engine support routes video projects through the native renderer and scene projects through `linux-wallpaperengine`, with battery-aware FPS and pause-on-lock/fullscreen policies.
- Scene properties from `project.json`: switches, sliders, lists, text, and RGB controls, with per-wallpaper overrides and renderer-only restarts.
- Wallhaven and Steam Workshop browsers with search, filters, cached previews, source links, installed-library management, and desktop/Greetd/both destinations.
- **Wallhaven** stars save to the first available collection or remove a saved wallpaper. **Workshop** separates Browse, Subscribed and Installed: unsubscribing does not delete a download. Hearts show Wallhaven favorites or Workshop subscribers across tabs.
- Permanent drag-to-delete for static and animated wallpapers, with active-wallpaper protection and a replacement-before-delete flow.
- Frame-aware video handoff, cached covers, rollback-safe transitions, and synchronized live theme previews while browsing.
- Matugen-generated Material You colors with animated shell transitions, soft secondary/tertiary accents for monochrome wallpapers, and optional theme propagation through configured system templates.
- Greetd keeps its own background and palette, generated independently from its selected image or Wallpaper Engine video.

### Capture and notifications

- **Quickshell → Capture → Screenshots** controls Umbriel's region selection, freeze, confirmation, hints, dimensions, PNG path and clipboard delivery. On supported versions, adjust the selection border (0–20 px), outside dimming (0–100%) and move/resize modifier here too.
- For `Mod+Shift+S`, choose **Notification** (preview with Edit), **Open editor** or **Silent** (native capture without a preview). All use the same **Save to file** and **Copy to clipboard** settings. Enable at least one for Silent and Print shortcuts. With saving off, the preview and editor use a temporary image.
- With **Confirm selection before capture** enabled, select a region in **Notification** or **Open editor** mode. Press `Ctrl+C` to copy only or `Ctrl+S` to save only, without opening a preview or editor. `Enter` follows your settings; `Space` also confirms unless assigned as the modifier. `Esc` cancels. The two overrides require Umbriel's [screen capture protocol](backend/README.md#umbriel-region-capture).
- Use **Save changes** for editor and recording preferences. **Copy after editing** controls only the exported image, independently of copying the original.
- Annotate, crop, blur, stitch images, extract text with OCR or search with Google Lens. Export edits as PNG, JPEG or WebP.
- `Print` captures the focused display, `Mod+Print` a region, `Shift+Print` all displays and `Ctrl+Print` the focused window. These shortcuts use Umbriel's file and clipboard settings directly, without the editor. Press Enter to confirm a region (when enabled) or Esc to cancel.
- **Quickshell → Capture → Screen Recording** configures `Mod+Shift+R`: record a region or display with configurable FPS, codec, quality, optional microphone and CPU-encoding fallback.
- Grouped notification popups with application actions, priority-aware timeouts, configurable placement, direction-aware stacking, swipe dismissal, persistent history, scheduled DND, lock-screen delivery, exclusions, and retention controls.

### Session and runtime

- **Sowntee Horizon greeter for Greetd** runs on Cage with network and battery status, profile sync, power actions and wallpaper-derived colors. It defaults to `start-umbriel` but discovers installed Wayland and X11 sessions. Press **Alt** to cycle through them before signing in.
- A responsive login card with an avatar that morphs on password-length edits and a centered, enlarged clock after ten seconds of eligible inactivity, without interrupting authentication.
- PAM error and lockout feedback, with a live countdown when timing is available. During a known lock, submits check status without sending another password or restarting the timer.
- Multi-monitor PAM lock screen with password authentication, optional Howdy face recognition, camera preview and device-aware V4L2 controls, retry after monitor wake, media, and notifications.
- Native Polkit dialogs, session and power menus, and position-aware volume, brightness, microphone and media OSDs.
- **Idle & Power** can respect playback even when the player is in the background. Recognized music delays sleep but still allows locking and screen-off. Video or unclassified playback also keeps the display awake. **Caffeine** pauses both idle policies manually.
- On-demand QML surfaces, event-driven Umbriel/PipeWire/NetworkManager/UPower integration, a native image-cache provider, and persistent Rust Core and Calendar services with direct IPC, bounded jobs, and systemd-managed lifecycles. Camera controls, focus-preserving workspace actions, and multi-provider lyrics run in the Rust Core backend; Python remains for isolated web-account UI, Howdy, portal file picking, and catalog generation.

## Using SownteeShell

The desktop shell runs on **Umbriel only**. My setup uses three matching checkouts: `sownteeshell/` for the shell, `dotf/` for the Umbriel configuration and assets, and `install/` for Arch deployment. The [backend guide](backend/README.md#installation-and-lifecycle) covers the two user services, CLI and Umbriel service drop-in.

The matching Umbriel autostart entry runs [`./run-sownteeshell`](run-sownteeshell). On an already configured desktop without that entry, run it once from this checkout. It installs the CLI, Settings and Calendar desktop entries and icons, builds the image-cache plugin when needed, and launches Quickshell. It does **not** install the Rust services. Do not start a second copy if the shell is already running.

Open **Settings** or **Calendar** from Launcher, All Apps or a pinned Dock icon. With `~/.local/bin` on `PATH`, the same windows and the backend are available from a terminal:

```sh
sownteeshell open settings
sownteeshell open calendar
sownteeshell ipc call core ping
sownteeshell ipc call calendar ping
sownteeshell --help
```

### Where settings are saved

| What you change | Where it goes |
| --- | --- |
| Shell preferences such as bar, launcher and notifications | `$XDG_CACHE_HOME/sownteeshell/settings.json` (normally `~/.cache/sownteeshell/settings.json`). Keep this file when clearing caches manually. |
| Individual Umbriel options such as Overview zoom | Persistent overrides, normally `~/.local/state/sownteeshell/umbriel-overrides.toml`. No source file edit is needed to keep a change after login. |
| Display arrangement, modes, rotation and hotplug | The same overrides file, not `include/outputs.toml`. [Display previews](backend/README.md#display-rpcs) revert after 15 seconds unless confirmed. |
| Keybinds, rules, output profiles and other structured records | The relevant source TOML under `~/.config/umbriel`, including symlinked Dotfiles. Cursor theme and size also sync directly to `include/cursor.toml`. |

For individual Umbriel options, **Reset** removes the override and follows your Dotfiles, including Matugen colors. **Restore default** uses the installed compositor's default, which can differ from your Dotfiles. **Refresh** rereads the configuration; it does not reset it.

**Apply to Dotfiles** appears in the tab header only for changes that can be written back. Review the destination and values, then apply one change or select several. This changes the source files; Reset cannot undo it. See [Umbriel settings](backend/README.md#umbriel-settings) for the write rules and examples.

## Architecture

```text
shell.qml              Entry point, IPC, screen variants, and lazy surfaces
Config.qml             Shared theme values and persisted runtime settings
StateManager.qml       Cross-surface state and open/close coordination
widget/                Bar, Dock, panels, desktop, notifications, session, and Settings
components/            Reusable MD3 controls, effects, editors, and popups
service/               System, media, productivity, capture, and wallpaper services
backend/               Rust Core/Calendar services and on-demand Python/native helpers
plugin/                Native QML image-cache provider
scripts/               Shell integrations grouped by capture, connectivity, power, system, and theme
```

Quickshell owns its QML, shader, pipeline and crash caches. The shell keeps its own caches separate from [persistent data and account storage](backend/README.md#storage-and-privacy). API keys and account credentials are intentionally absent from source defaults.

## Dependencies

The main stack includes Umbriel, `quickshell` (stable package), Qt 6, PipeWire/WirePlumber, NetworkManager, UPower, `swayidle`, Matugen, Material Symbols Rounded, `wl-clipboard`, `cliphist`, FFmpeg, ImageMagick and `jq`. Building the backends requires Rust/Cargo; the native image-cache plugin needs `qmake6`, `make` and a C++ compiler.

- **Display and capture:** `wl-mirror` for Duplicate, `ddcutil` for external brightness, Umbriel for screenshots, `libnotify` for previews, `zbar` for QR codes, Tesseract with English or Vietnamese data for OCR, `gpu-screen-recorder` for video and `slurp` only for selecting a recording region. The region client builds on first use with `base-devel`, `wayland`, `wayland-protocols` and `libpng` on Arch.
- **Media and accounts:** Cava, SteamCMD and `linux-wallpaperengine` for the corresponding media features, matching `pyside6` and `qt6-webengine` for website sign-in, and a desktop Secret Service for Calendar credentials.
- **Session and hardware:** Greetd and Cage for the greeter, Howdy and V4L2 for face authentication, GeoClue for location detection, and optional Tailscale or Cloudflare WARP integrations.

**Settings → Advanced → Dependencies** checks common integrations. Charge thresholds, brightness, hardware acceleration and face authentication depend on the machine and its drivers. Verify multi-monitor switching, capture, greeter login and sleep/resume on the target hardware.

## Inspiration

Design and workflow inspiration comes from [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell), [end-4's dots](https://github.com/end-4/dots-hyprland) and [Caelestia Shell](https://github.com/caelestia-dots/shell).

Built on the work of the [Umbriel](https://github.com/noctalia-dev/umbriel), [Quickshell](https://quickshell.org/), and [Matugen](https://github.com/InioX/matugen) communities.
