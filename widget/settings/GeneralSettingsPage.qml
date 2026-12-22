import "../../"
import "../../components"
import "../../service"
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    property string activePopupKind: ""
    property var activePopupModel: []
    property string baselineState: ""
    readonly property var cursorSizeOptions: [16, 20, 24, 28, 32, 36, 40, 48, 56, 64]
    property int cursorSizeValue: 24
    property string cursorThemeValue: "Dark_Cursor"
    property string defaultAudioPlayerValue: "system"
    property string defaultBrowserValue: "system"
    property string defaultDocumentViewerValue: "system"
    property string defaultEditorValue: "neovide"
    property string defaultFileManagerValue: "system"
    property string defaultImageViewerValue: "system"
    readonly property var defaultQtDialogOptions: [
        {
            "label": "Default",
            "value": "default"
        },
        {
            "label": "GTK3",
            "value": "gtk3"
        },
        {
            "label": "XDG Desktop Portal",
            "value": "xdgdesktopportal"
        }
    ]
    property string defaultTerminalValue: "blackbox-terminal"
    property string defaultVideoPlayerValue: "system"
    readonly property bool gtkFontSizeValid: {
        var size = Number(gtkFontSizeField.text);
        return gtkFontSizeField.text !== "" && !isNaN(size) && size >= 6 && size <= 32;
    }
    property string gtkThemeValue: "adw-gtk3-dark"
    readonly property bool headerActionEnabled: !SettingsHubService.busy && gtkFontSizeValid
    readonly property string headerActionIcon: "document-save-symbolic"
    readonly property string headerActionText: SettingsHubService.busy ? "Saving…" : "Apply & save"
    readonly property bool headerActionVisible: true
    readonly property bool headerResetVisible: baselineState !== "" && JSON.stringify(pageState()) !== baselineState
    property string iconThemeValue: "WhiteSur"
    property QtObject profileImageField: QtObject {
        property string text: ""
    }
    property string qtColorSchemeValue: "matugen"
    readonly property var qtDialogOptions: (SettingsHubService.gtkSettings && SettingsHubService.gtkSettings.qtDialogOptions && SettingsHubService.gtkSettings.qtDialogOptions.length > 0) ? SettingsHubService.gtkSettings.qtDialogOptions : defaultQtDialogOptions
    property string qtDialogsValue: "gtk3"
    property string qtStyleValue: "kvantum"
    property bool selectorPopupOpen: false
    property bool selectorPopupOpenAbove: false
    property real selectorPopupRightMargin: 12
    property real selectorPopupY: 0

    function currentPopupValue() {
        switch (activePopupKind) {
        case "gtk":
            return gtkThemeValue;
        case "icons":
            return iconThemeValue;
        case "cursor":
            return cursorThemeValue;
        case "cursorSize":
            return String(cursorSizeValue);
        case "qtStyle":
            return qtStyleValue;
        case "qtColorScheme":
            return qtColorSchemeValue;
        case "qtDialogs":
            return qtDialogsValue;
        case "defaultAudioPlayer":
            return defaultAudioPlayerValue;
        case "defaultBrowser":
            return defaultBrowserValue;
        case "defaultDocumentViewer":
            return defaultDocumentViewerValue;
        case "defaultEditor":
            return defaultEditorValue;
        case "defaultFileManager":
            return defaultFileManagerValue;
        case "defaultImageViewer":
            return defaultImageViewerValue;
        case "defaultTerminal":
            return defaultTerminalValue;
        case "defaultVideoPlayer":
            return defaultVideoPlayerValue;
        default:
            return "";
        }
    }
    function currentState() {
        return {
            "fontName": fontField.text,
            "profileImagePath": profileImageField.text,
            "shellBlurBarEnabled": barBlurToggle.checked,
            "shellBlurBarOpacityDark": barOpacityDarkField.text === "" ? Config.shellBlurBarOpacityDark : Number(barOpacityDarkField.text),
            "shellBlurBarOpacityLight": barOpacityLightField.text === "" ? Config.shellBlurBarOpacityLight : Number(barOpacityLightField.text),
            "shellBlurControlLeftEnabled": controlLeftBlurToggle.checked,
            "shellBlurControlRightEnabled": controlRightBlurToggle.checked,
            "shellBlurDockEnabled": dockBlurToggle.checked,
            "shellBlurLauncherEnabled": launcherBlurToggle.checked,
            "shellBlurNotificationEnabled": notificationBlurToggle.checked,
            "shellBlurOsdEnabled": osdBlurToggle.checked,
            "shellBlurPanelOpacityDark": panelOpacityDarkField.text === "" ? Config.shellBlurPanelOpacityDark : Number(panelOpacityDarkField.text),
            "shellBlurPanelOpacityLight": panelOpacityLightField.text === "" ? Config.shellBlurPanelOpacityLight : Number(panelOpacityLightField.text),
            "shellBlurSettingsEnabled": settingsBlurToggle.checked,
            "shellComponentShadowBlur": componentShadowBlurField.text === "" ? Config.shellComponentShadowBlur : Number(componentShadowBlurField.text),
            "shellComponentShadowEnabled": componentShadowEnabledToggle.checked,
            "shellComponentShadowOffsetX": componentShadowOffsetXField.text === "" ? Config.shellComponentShadowOffsetX : Number(componentShadowOffsetXField.text),
            "shellComponentShadowOffsetY": componentShadowOffsetYField.text === "" ? Config.shellComponentShadowOffsetY : Number(componentShadowOffsetYField.text),
            "shellComponentShadowOpacity": componentShadowOpacityField.text === "" ? Config.shellComponentShadowOpacity : Number(componentShadowOpacityField.text),
            "shellComponentShadowSpread": componentShadowSpreadField.text === "" ? Config.shellComponentShadowSpread : Number(componentShadowSpreadField.text),
            "shellShadowBlur": shadowBlurField.text.trim() === "" ? Config.shellShadowBlur : Number(shadowBlurField.text),
            "shellShadowEnabled": shadowEnabledToggle.checked,
            "shellShadowOffsetX": shadowOffsetXField.text.trim() === "" ? Config.shellShadowOffsetX : Number(shadowOffsetXField.text),
            "shellShadowOffsetY": shadowOffsetYField.text.trim() === "" ? Config.shellShadowOffsetY : Number(shadowOffsetYField.text),
            "shellShadowOpacity": shadowOpacityField.text.trim() === "" ? Config.shellShadowOpacity : Number(shadowOpacityField.text),
            "shellShadowSpread": shadowSpreadField.text.trim() === "" ? Config.shellShadowSpread : Number(shadowSpreadField.text),
            "clock24h": clockToggle.checked,
            "defaultAudioPlayer": defaultAudioPlayerValue,
            "defaultBrowser": defaultBrowserValue,
            "defaultDocumentViewer": defaultDocumentViewerValue,
            "defaultEditor": defaultEditorValue,
            "defaultFileManager": defaultFileManagerValue,
            "defaultImageViewer": defaultImageViewerValue,
            "defaultTerminal": defaultTerminalValue,
            "defaultVideoPlayer": defaultVideoPlayerValue,
            "temperatureUnit": temperatureUnitChoice.value
        };
    }
    function gtkState() {
        return {
            "gtkTheme": gtkThemeValue,
            "iconTheme": iconThemeValue,
            "cursorTheme": cursorThemeValue,
            "cursorSize": cursorSizeValue,
            "fontName": gtkFontFamilyField.text.trim() + " " + normalizedGtkFontSize(),
            "qtStyle": qtStyleValue,
            "qtColorScheme": qtColorSchemeValue,
            "qtDialogs": qtDialogsValue
        };
    }
    function normalizedGtkFontSize() {
        var size = Number(gtkFontSizeField.text);
        return !isNaN(size) && size >= 6 && size <= 32 ? String(size) : "10.5";
    }
    function openSelector(sourceItem, kind, values) {
        selectorPopupOpen = false;
        activePopupKind = kind;
        activePopupModel = optionModel(values, currentPopupValue());

        var position = sourceItem.mapToItem(root, 0, 0);
        var popupHeight = Math.min(activePopupModel.length * 46 + 16, height - 24);
        var belowY = position.y + sourceItem.height + 8;
        selectorPopupOpenAbove = belowY + popupHeight > height - 12 && position.y >= popupHeight + 20;
        selectorPopupY = selectorPopupOpenAbove ? position.y - popupHeight - 8 : belowY;
        selectorPopupRightMargin = Math.max(12, width - position.x - sourceItem.width);
        selectorPopupOpen = activePopupModel.length > 0;
    }
    function optionLabel(options, value) {
        var selected = String(value || "");
        for (var index = 0; index < options.length; ++index) {
            if (String(options[index].value) === selected)
                return String(options[index].label);
        }
        return selected;
    }
    function optionModel(values, currentValue) {
        var result = [];
        var seen = {};
        var source = values || [];
        for (var index = 0; index < source.length; ++index) {
            var item = source[index];
            var val = typeof item === "object" && item !== null && item.value !== undefined ? String(item.value) : String(item);
            var lbl = typeof item === "object" && item !== null && item.label !== undefined ? String(item.label) : (activePopupKind === "cursorSize" ? qsTr("%1 px").arg(val) : val);
            if (val === "" || seen[val])
                continue;
            seen[val] = true;
            result.push({
                "label": lbl,
                "value": val
            });
        }
        var current = String(currentValue || "");
        if (current !== "" && !seen[current]) {
            result.unshift({
                "label": activePopupKind === "cursorSize" ? qsTr("%1 px").arg(current) : current,
                "value": current
            });
        }
        return result;
    }
    function pageState() {
        return {
            "quickshell": currentState(),
            "gtk": gtkState()
        };
    }
    function parseGtkFontName(value) {
        var text = String(value || "").trim();
        var match = text.match(/^(.+?)\s+([0-9]+(?:\.[0-9]+)?)$/);
        return match ? {
            "family": match[1],
            "size": match[2]
        } : {
            "family": text || "SF Pro Text",
            "size": "10.5"
        };
    }
    function qtColorSchemeLabel() {
        var schemes = (SettingsHubService.gtkSettings && SettingsHubService.gtkSettings.qtColorSchemes) || [];
        for (var i = 0; i < schemes.length; ++i) {
            var item = schemes[i];
            if (item && item.value === qtColorSchemeValue)
                return item.label;
        }
        if (qtColorSchemeValue === "system")
            return qsTr("Default");
        if (qtColorSchemeValue === "style")
            return qsTr("Style's colors");
        return qtColorSchemeValue || "matugen";
    }
    function qtDialogsLabel() {
        var options = root.qtDialogOptions || [];
        for (var i = 0; i < options.length; ++i) {
            if (options[i].value === qtDialogsValue)
                return options[i].label;
        }
        return qtDialogsValue || "GTK3";
    }
    function resetPage() {
        syncFields();
    }
    function selectPopupItem(item) {
        if (!item)
            return;

        var value = String(item.value || "");
        if (activePopupKind === "gtk")
            gtkThemeValue = value;
        else if (activePopupKind === "icons")
            iconThemeValue = value;
        else if (activePopupKind === "cursor")
            cursorThemeValue = value;
        else if (activePopupKind === "cursorSize")
            cursorSizeValue = Number(value) || 24;
        else if (activePopupKind === "qtStyle")
            qtStyleValue = value;
        else if (activePopupKind === "qtColorScheme")
            qtColorSchemeValue = value;
        else if (activePopupKind === "qtDialogs")
            qtDialogsValue = value;
        else if (activePopupKind === "defaultAudioPlayer") {
            defaultAudioPlayerValue = value;
            Config.defaultAudioPlayer = value;
        } else if (activePopupKind === "defaultBrowser") {
            defaultBrowserValue = value;
            Config.defaultBrowser = value;
        } else if (activePopupKind === "defaultDocumentViewer") {
            defaultDocumentViewerValue = value;
            Config.defaultDocumentViewer = value;
        } else if (activePopupKind === "defaultEditor") {
            defaultEditorValue = value;
            Config.defaultEditor = value;
        } else if (activePopupKind === "defaultFileManager") {
            defaultFileManagerValue = value;
            Config.defaultFileManager = value;
        } else if (activePopupKind === "defaultImageViewer") {
            defaultImageViewerValue = value;
            Config.defaultImageViewer = value;
        } else if (activePopupKind === "defaultTerminal") {
            defaultTerminalValue = value;
            Config.defaultTerminal = value;
        } else if (activePopupKind === "defaultVideoPlayer") {
            defaultVideoPlayerValue = value;
            Config.defaultVideoPlayer = value;
        }
        selectorPopupOpen = false;
    }
    function syncFields() {
        var settings = SettingsHubService.quickshellSettings || ({});
        fontField.text = settings.fontName || Config.fontName;
        profileImageField.text = settings.profileImagePath || Config.profileImagePath;
        barBlurToggle.checked = settings.shellBlurBarEnabled ?? Config.shellBlurBarEnabled;
        barOpacityDarkField.text = String(settings.shellBlurBarOpacityDark ?? Config.shellBlurBarOpacityDark);
        barOpacityLightField.text = String(settings.shellBlurBarOpacityLight ?? Config.shellBlurBarOpacityLight);
        controlLeftBlurToggle.checked = settings.shellBlurControlLeftEnabled ?? Config.shellBlurControlLeftEnabled;
        controlRightBlurToggle.checked = settings.shellBlurControlRightEnabled ?? Config.shellBlurControlRightEnabled;
        dockBlurToggle.checked = settings.shellBlurDockEnabled ?? Config.shellBlurDockEnabled;
        launcherBlurToggle.checked = settings.shellBlurLauncherEnabled ?? Config.shellBlurLauncherEnabled;
        notificationBlurToggle.checked = settings.shellBlurNotificationEnabled ?? Config.shellBlurNotificationEnabled;
        osdBlurToggle.checked = settings.shellBlurOsdEnabled ?? Config.shellBlurOsdEnabled;
        panelOpacityDarkField.text = String(settings.shellBlurPanelOpacityDark ?? Config.shellBlurPanelOpacityDark);
        panelOpacityLightField.text = String(settings.shellBlurPanelOpacityLight ?? Config.shellBlurPanelOpacityLight);
        settingsBlurToggle.checked = settings.shellBlurSettingsEnabled ?? Config.shellBlurSettingsEnabled;
        componentShadowBlurField.text = String(settings.shellComponentShadowBlur ?? Config.shellComponentShadowBlur);
        componentShadowEnabledToggle.checked = settings.shellComponentShadowEnabled ?? Config.shellComponentShadowEnabled;
        componentShadowOffsetXField.text = String(settings.shellComponentShadowOffsetX ?? Config.shellComponentShadowOffsetX);
        componentShadowOffsetYField.text = String(settings.shellComponentShadowOffsetY ?? Config.shellComponentShadowOffsetY);
        componentShadowOpacityField.text = String(settings.shellComponentShadowOpacity ?? Config.shellComponentShadowOpacity);
        componentShadowSpreadField.text = String(settings.shellComponentShadowSpread ?? Config.shellComponentShadowSpread);
        shadowBlurField.text = String(settings.shellShadowBlur ?? Config.shellShadowBlur);
        shadowEnabledToggle.checked = settings.shellShadowEnabled ?? Config.shellShadowEnabled;
        shadowOffsetXField.text = String(settings.shellShadowOffsetX ?? Config.shellShadowOffsetX);
        shadowOffsetYField.text = String(settings.shellShadowOffsetY ?? Config.shellShadowOffsetY);
        shadowOpacityField.text = String(settings.shellShadowOpacity ?? Config.shellShadowOpacity);
        shadowSpreadField.text = String(settings.shellShadowSpread ?? Config.shellShadowSpread);
        clockToggle.checked = settings.clock24h ?? Config.clock24h;
        temperatureUnitChoice.value = settings.temperatureUnit || Config.temperatureUnit;
        var gtkSettings = SettingsHubService.gtkSettings || ({});
        gtkThemeValue = String(gtkSettings.gtkTheme || "adw-gtk3-dark");
        iconThemeValue = String(gtkSettings.iconTheme || "WhiteSur");
        cursorThemeValue = String(gtkSettings.cursorTheme || "Dark_Cursor");
        cursorSizeValue = Number(gtkSettings.cursorSize) || 24;
        qtStyleValue = String(gtkSettings.qtStyle || "kvantum");
        qtColorSchemeValue = String(gtkSettings.qtColorScheme || "matugen");
        qtDialogsValue = String(gtkSettings.qtDialogs || "gtk3");
        defaultAudioPlayerValue = Config.defaultAudioPlayer;
        defaultBrowserValue = Config.defaultBrowser;
        defaultDocumentViewerValue = Config.defaultDocumentViewer;
        defaultEditorValue = Config.defaultEditor;
        defaultFileManagerValue = Config.defaultFileManager;
        defaultImageViewerValue = Config.defaultImageViewer;
        defaultTerminalValue = Config.defaultTerminal;
        defaultVideoPlayerValue = Config.defaultVideoPlayer;
        var gtkFont = parseGtkFontName(gtkSettings.fontName || "SF Pro Text 10.5");
        gtkFontFamilyField.text = gtkFont.family;
        gtkFontSizeField.text = gtkFont.size;
        baselineState = JSON.stringify(pageState());
    }
    function triggerHeaderAction() {
        if (gtkFontSizeValid)
            SettingsHubService.saveGeneral(currentState(), gtkState());
    }

    Component.onCompleted: {
        syncFields();
    }

    Connections {
        function onGtkSettingsChanged() {
            root.syncFields();
        }
        function onQuickshellSettingsChanged() {
            root.syncFields();
        }

        target: SettingsHubService
    }
    SettingsPageContent {
        id: pageContent

        anchors.fill: parent
        scrollBarColor: Config.md3.secondary

        onMovementStarted: root.selectorPopupOpen = false

        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "avatar-default-symbolic"
            title: qsTr("Profile")

            SettingsExpressiveTile {
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 16

                    ProfileAvatar {
                        Layout.preferredHeight: 56
                        Layout.preferredWidth: 56
                        sourcePath: root.profileImageField.text
                    }
                    SettingsLabelBlock {
                        Layout.fillWidth: true
                        emphasized: true
                        headline: qsTr("Profile image")
                        supportingText: ProfileImageService.errorMessage || ProfileImageService.statusMessage || (root.profileImageField.text === "" ? qsTr("Used on the login screen and authentication prompts") : root.profileImageField.text.split("/").pop())
                        supportingTextColor: ProfileImageService.errorMessage !== "" ? Config.md3.error : Config.md3.on_surface_variant
                    }
                    SettingsActionButton {
                        iconName: "document-open-symbolic"
                        text: qsTr("Choose")
                        tonal: true

                        onClicked: SettingsHubService.filePickerDialog.open(root.profileImageField, "file://" + Config.expandHomePath("~"), false, [qsTr("Images | *.png *.jpg *.jpeg *.webp *.avif")])
                    }
                    SettingsActionButton {
                        destructive: true
                        enabled: root.profileImageField.text !== ""
                        iconName: "user-trash-symbolic"
                        iconOnly: true
                        text: qsTr("Remove profile image")

                        onClicked: root.profileImageField.text = ""
                    }
                }
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.secondary
            iconName: "applications-system-symbolic"
            note: qsTr("Changes save immediately and only affect SownteeShell")
            title: qsTr("Default applications")

            SettingsSelectRow {
                accentColor: Config.md3.secondary
                controlWidth: 250
                label: qsTr("Interactive terminal")
                note: qsTr("Used for package updates and SteamCMD login")
                valueText: root.optionLabel(DefaultAppsService.terminalOptions, root.defaultTerminalValue)

                onClicked: sourceItem => root.openSelector(sourceItem, "defaultTerminal", DefaultAppsService.terminalOptions)
            }
            SettingsSelectRow {
                accentColor: Config.md3.secondary
                controlWidth: 250
                label: qsTr("Text editor")
                note: qsTr("Used for text and code files from Launcher")
                valueText: root.optionLabel(DefaultAppsService.editorOptions, root.defaultEditorValue)

                onClicked: sourceItem => root.openSelector(sourceItem, "defaultEditor", DefaultAppsService.editorOptions)
            }
            SettingsSelectRow {
                accentColor: Config.md3.secondary
                controlWidth: 250
                label: qsTr("Browser")
                note: qsTr("Used for web links, QR links and provider setup pages")
                valueText: root.optionLabel(DefaultAppsService.browserOptions, root.defaultBrowserValue)

                onClicked: sourceItem => root.openSelector(sourceItem, "defaultBrowser", DefaultAppsService.browserOptions)
            }
            SettingsSelectRow {
                accentColor: Config.md3.secondary
                controlWidth: 250
                label: qsTr("File manager")
                note: qsTr("Used when opening folders from Launcher and Capture")
                valueText: root.optionLabel(DefaultAppsService.fileManagerOptions, root.defaultFileManagerValue)

                onClicked: sourceItem => root.openSelector(sourceItem, "defaultFileManager", DefaultAppsService.fileManagerOptions)
            }
            SettingsSelectRow {
                accentColor: Config.md3.secondary
                controlWidth: 250
                label: qsTr("Image viewer")
                note: qsTr("Used for image files opened from Launcher and Capture")
                valueText: root.optionLabel(DefaultAppsService.imageViewerOptions, root.defaultImageViewerValue)

                onClicked: sourceItem => root.openSelector(sourceItem, "defaultImageViewer", DefaultAppsService.imageViewerOptions)
            }
            SettingsSelectRow {
                accentColor: Config.md3.secondary
                controlWidth: 250
                label: qsTr("Video player")
                note: qsTr("Used for videos and screen recordings")
                valueText: root.optionLabel(DefaultAppsService.videoPlayerOptions, root.defaultVideoPlayerValue)

                onClicked: sourceItem => root.openSelector(sourceItem, "defaultVideoPlayer", DefaultAppsService.videoPlayerOptions)
            }
            SettingsSelectRow {
                accentColor: Config.md3.secondary
                controlWidth: 250
                label: qsTr("Audio player")
                note: qsTr("Used for audio files opened from Launcher")
                valueText: root.optionLabel(DefaultAppsService.audioPlayerOptions, root.defaultAudioPlayerValue)

                onClicked: sourceItem => root.openSelector(sourceItem, "defaultAudioPlayer", DefaultAppsService.audioPlayerOptions)
            }
            SettingsSelectRow {
                accentColor: Config.md3.secondary
                controlWidth: 250
                label: qsTr("PDF / document viewer")
                note: qsTr("Used for PDF, EPUB and DJVU files")
                valueText: root.optionLabel(DefaultAppsService.documentViewerOptions, root.defaultDocumentViewerValue)

                onClicked: sourceItem => root.openSelector(sourceItem, "defaultDocumentViewer", DefaultAppsService.documentViewerOptions)
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "preferences-desktop-font-symbolic"
            title: qsTr("Fonts")

            SettingsControlRow {
                label: qsTr("Shell font")
                note: qsTr("Used throughout SownteeShell")

                SettingsFontPicker {
                    id: fontField

                    Layout.fillWidth: true
                    fieldHeight: 42
                    label: qsTr("Shell font")
                    placeholder: Config.fontName
                    showLabel: false
                }
            }
            SettingsControlRow {
                label: qsTr("Application font")
                note: qsTr("Synchronized across GTK and Qt applications")

                SettingsFontPicker {
                    id: gtkFontFamilyField

                    Layout.fillWidth: true
                    fieldHeight: 42
                    label: qsTr("Application font")
                    placeholder: qsTr("Select an installed font")
                    showLabel: false
                }
            }
            SettingsControlRow {
                label: qsTr("Application font size")
                note: qsTr("Size in points (6–32)")

                SettingsTextField {
                    id: gtkFontSizeField

                    Layout.fillWidth: true
                    fieldHeight: 42
                    label: qsTr("Application font size")
                    placeholder: "10.5"
                    showLabel: false

                    inputItem.validator: DoubleValidator {
                        bottom: 6
                        decimals: 1
                        notation: DoubleValidator.StandardNotation
                        top: 32
                    }
                }
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "preferences-desktop-theme-symbolic"
            title: qsTr("Appearance")

            SettingsSelectRow {
                controlWidth: 250
                label: qsTr("Application theme (GTK)")
                note: qsTr("Qt applications use Kvantum with the Matugen palette")
                valueText: root.gtkThemeValue

                onClicked: sourceItem => root.openSelector(sourceItem, "gtk", SettingsHubService.gtkSettings.gtkThemes)
            }
            SettingsSelectRow {
                controlWidth: 250
                label: qsTr("Icon theme")
                note: qsTr("GTK, Qt and SownteeShell; reload the shell to update its icons")
                valueText: root.iconThemeValue

                onClicked: sourceItem => root.openSelector(sourceItem, "icons", SettingsHubService.gtkSettings.iconThemes)
            }
            SettingsSelectRow {
                id: cursorThemeField

                controlWidth: 250
                label: qsTr("Cursor theme")
                valueText: root.cursorThemeValue

                onClicked: sourceItem => root.openSelector(sourceItem, "cursor", SettingsHubService.gtkSettings.cursorThemes)
            }
            SettingsSelectRow {
                id: cursorSizeField

                controlWidth: 250
                label: qsTr("Cursor size")
                valueText: qsTr("%1 px").arg(root.cursorSizeValue)

                onClicked: sourceItem => root.openSelector(sourceItem, "cursorSize", root.cursorSizeOptions)
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "applications-graphics-symbolic"
            title: qsTr("Qt integration")

            SettingsSelectRow {
                id: qtStyleField

                controlWidth: 250
                label: qsTr("Widget style")
                valueText: root.qtStyleValue

                onClicked: sourceItem => root.openSelector(sourceItem, "qtStyle", SettingsHubService.gtkSettings.qtStyles)
            }
            SettingsSelectRow {
                id: qtColorSchemeField

                controlWidth: 250
                label: qsTr("Color scheme")
                valueText: root.qtColorSchemeLabel()

                onClicked: sourceItem => root.openSelector(sourceItem, "qtColorScheme", SettingsHubService.gtkSettings.qtColorSchemes)
            }
            SettingsSelectRow {
                controlWidth: 250
                label: qsTr("Standard dialogs")
                note: qsTr("File chooser and message dialogs for Qt applications")
                valueText: root.qtDialogsLabel()

                onClicked: sourceItem => root.openSelector(sourceItem, "qtDialogs", root.qtDialogOptions)
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.secondary
            iconName: "weather-fog-symbolic"
            note: qsTr("Higher values make surfaces more opaque")
            title: qsTr("Surface blur")

            SettingsExpressiveTile {
                GridLayout {
                    Layout.fillWidth: true
                    columnSpacing: 12
                    columns: width >= 580 ? 2 : 1
                    rowSpacing: 12
                    uniformCellWidths: true

                    SettingsTextField {
                        id: panelOpacityLightField

                        Layout.fillWidth: true
                        label: qsTr("Panels · Light mode")
                        placeholder: "0.88"

                        inputItem.validator: DoubleValidator {
                            bottom: 0
                            decimals: 2
                            notation: DoubleValidator.StandardNotation
                            top: 1
                        }
                    }
                    SettingsTextField {
                        id: panelOpacityDarkField

                        Layout.fillWidth: true
                        label: qsTr("Panels · Dark mode")
                        placeholder: "0.76"

                        inputItem.validator: DoubleValidator {
                            bottom: 0
                            decimals: 2
                            notation: DoubleValidator.StandardNotation
                            top: 1
                        }
                    }
                    SettingsTextField {
                        id: barOpacityLightField

                        Layout.fillWidth: true
                        label: qsTr("Bar · Light mode")
                        placeholder: "0.86"

                        inputItem.validator: DoubleValidator {
                            bottom: 0
                            decimals: 2
                            notation: DoubleValidator.StandardNotation
                            top: 1
                        }
                    }
                    SettingsTextField {
                        id: barOpacityDarkField

                        Layout.fillWidth: true
                        label: qsTr("Bar · Dark mode")
                        placeholder: "0.24"

                        inputItem.validator: DoubleValidator {
                            bottom: 0
                            decimals: 2
                            notation: DoubleValidator.StandardNotation
                            top: 1
                        }
                    }
                }
            }
            SettingsExpressiveTile {
                contentMarginHorizontal: Md3.settings.tileInset

                GridLayout {
                    Layout.fillWidth: true
                    columnSpacing: 10
                    columns: width >= 580 ? 2 : 1
                    rowSpacing: 4
                    uniformCellWidths: true

                    SettingsToggleTile {
                        id: barBlurToggle

                        label: qsTr("Bar")
                    }
                    SettingsToggleTile {
                        id: launcherBlurToggle

                        label: qsTr("Launcher")
                    }
                    SettingsToggleTile {
                        id: osdBlurToggle

                        label: qsTr("OSD")
                    }
                    SettingsToggleTile {
                        id: notificationBlurToggle

                        label: qsTr("Notifications")
                    }
                    SettingsToggleTile {
                        id: settingsBlurToggle

                        label: qsTr("Settings")
                    }
                    SettingsToggleTile {
                        id: controlLeftBlurToggle

                        label: qsTr("Control Left")
                    }
                    SettingsToggleTile {
                        id: controlRightBlurToggle

                        label: qsTr("Control Right")
                    }
                    SettingsToggleTile {
                        id: dockBlurToggle

                        label: qsTr("Dock")
                    }
                }
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.tertiary
            iconName: "preferences-desktop-effects-symbolic"
            note: qsTr("Shadow used by large panels, dialogs and popups")
            title: qsTr("Panel shadows")

            SettingsToggleTile {
                id: shadowEnabledToggle

                label: qsTr("Enable panel shadows")
                note: qsTr("Uses the current Material You shadow color")
            }
            SettingsExpressiveTile {
                GridLayout {
                    Layout.fillWidth: true
                    columnSpacing: 12
                    columns: width >= 620 ? 3 : 2
                    rowSpacing: 12
                    uniformCellWidths: true

                    SettingsTextField {
                        id: shadowBlurField

                        Layout.fillWidth: true
                        editable: shadowEnabledToggle.checked
                        label: qsTr("Blur (0–64)")
                        placeholder: "18"

                        inputItem.validator: DoubleValidator {
                            bottom: 0
                            decimals: 1
                            notation: DoubleValidator.StandardNotation
                            top: 64
                        }
                    }
                    SettingsTextField {
                        id: shadowOpacityField

                        Layout.fillWidth: true
                        editable: shadowEnabledToggle.checked
                        label: qsTr("Opacity (0–1)")
                        placeholder: "0.28"

                        inputItem.validator: DoubleValidator {
                            bottom: 0
                            decimals: 2
                            notation: DoubleValidator.StandardNotation
                            top: 1
                        }
                    }
                    SettingsTextField {
                        id: shadowSpreadField

                        Layout.fillWidth: true
                        editable: shadowEnabledToggle.checked
                        label: qsTr("Spread (-32–32)")
                        placeholder: "1"

                        inputItem.validator: DoubleValidator {
                            bottom: -32
                            decimals: 1
                            notation: DoubleValidator.StandardNotation
                            top: 32
                        }
                    }
                    SettingsTextField {
                        id: shadowOffsetXField

                        Layout.fillWidth: true
                        editable: shadowEnabledToggle.checked
                        label: qsTr("Horizontal offset")
                        placeholder: "0"

                        inputItem.validator: DoubleValidator {
                            bottom: -32
                            decimals: 1
                            notation: DoubleValidator.StandardNotation
                            top: 32
                        }
                    }
                    SettingsTextField {
                        id: shadowOffsetYField

                        Layout.fillWidth: true
                        editable: shadowEnabledToggle.checked
                        label: qsTr("Vertical offset")
                        placeholder: "3"

                        inputItem.validator: DoubleValidator {
                            bottom: -32
                            decimals: 1
                            notation: DoubleValidator.StandardNotation
                            top: 32
                        }
                    }
                }
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "color-select-symbolic"
            note: qsTr("Lighter shadow for buttons, tabs and compact controls")
            title: qsTr("Component shadows")

            SettingsToggleTile {
                id: componentShadowEnabledToggle

                label: qsTr("Enable component shadows")
                note: qsTr("Independent from panel shadow settings")
            }
            SettingsExpressiveTile {
                GridLayout {
                    Layout.fillWidth: true
                    columnSpacing: 12
                    columns: width >= 620 ? 3 : 2
                    rowSpacing: 12
                    uniformCellWidths: true

                    SettingsTextField {
                        id: componentShadowBlurField

                        Layout.fillWidth: true
                        editable: componentShadowEnabledToggle.checked
                        label: qsTr("Blur (0–64)")
                        placeholder: "10"

                        inputItem.validator: DoubleValidator {
                            bottom: 0
                            decimals: 1
                            notation: DoubleValidator.StandardNotation
                            top: 64
                        }
                    }
                    SettingsTextField {
                        id: componentShadowOpacityField

                        Layout.fillWidth: true
                        editable: componentShadowEnabledToggle.checked
                        label: qsTr("Opacity (0–1)")
                        placeholder: "0.18"

                        inputItem.validator: DoubleValidator {
                            bottom: 0
                            decimals: 2
                            notation: DoubleValidator.StandardNotation
                            top: 1
                        }
                    }
                    SettingsTextField {
                        id: componentShadowSpreadField

                        Layout.fillWidth: true
                        editable: componentShadowEnabledToggle.checked
                        label: qsTr("Spread (-32–32)")
                        placeholder: "0"

                        inputItem.validator: DoubleValidator {
                            bottom: -32
                            decimals: 1
                            notation: DoubleValidator.StandardNotation
                            top: 32
                        }
                    }
                    SettingsTextField {
                        id: componentShadowOffsetXField

                        Layout.fillWidth: true
                        editable: componentShadowEnabledToggle.checked
                        label: qsTr("Horizontal offset")
                        placeholder: "0"

                        inputItem.validator: DoubleValidator {
                            bottom: -32
                            decimals: 1
                            notation: DoubleValidator.StandardNotation
                            top: 32
                        }
                    }
                    SettingsTextField {
                        id: componentShadowOffsetYField

                        Layout.fillWidth: true
                        editable: componentShadowEnabledToggle.checked
                        label: qsTr("Vertical offset")
                        placeholder: "2"

                        inputItem.validator: DoubleValidator {
                            bottom: -32
                            decimals: 1
                            notation: DoubleValidator.StandardNotation
                            top: 32
                        }
                    }
                }
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "preferences-system-time-symbolic"
            note: qsTr("Regional date, time and temperature presentation")
            title: qsTr("Date & time")

            SettingsToggleTile {
                id: clockToggle

                label: qsTr("Use 24-hour time format")
                note: qsTr("Turn off to use 12-hour AM/PM format")
            }
            SettingsExpressiveTile {
                SettingsChoiceRow {
                    id: temperatureUnitChoice

                    Layout.fillWidth: true
                    label: qsTr("Temperature unit")
                    note: qsTr("Used by weather on the bar, lock screen and Control Left")
                    options: [
                        {
                            "label": qsTr("Celsius (°C)"),
                            "value": "celsius"
                        },
                        {
                            "label": qsTr("Fahrenheit (°F)"),
                            "value": "fahrenheit"
                        }
                    ]
                }
            }
        }
    }
    SelectPopup {
        accentColor: activePopupKind === "cursorSize" || activePopupKind === "cursor" ? Config.md3.primary : activePopupKind === "icons" ? Config.md3.secondary : Config.md3.tertiary
        anchors.fill: parent
        itemActive: item => item && String(item.value) === root.currentPopupValue()
        model: root.activePopupModel
        openAbove: root.selectorPopupOpenAbove
        opened: root.selectorPopupOpen
        popupWidth: activePopupKind === "cursorSize" ? 200 : activePopupKind === "qtColorScheme" ? 340 : activePopupKind === "cursor" || activePopupKind === "qtStyle" || activePopupKind === "qtDialogs" ? 260 : 320
        popupY: root.selectorPopupY
        rightMargin: root.selectorPopupRightMargin
        shadowOpacity: 0.5
        surfaceColor: Config.appPopupSurface
        z: 40

        onDismissed: root.selectorPopupOpen = false
        onItemSelected: item => root.selectPopupItem(item)
    }
}
