pragma ComponentBehavior: Bound
import "../../"
import "../../components"
import "../../service"
import "umbriel" as Umbriel
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

FloatingWindow {
    id: root

    property bool active: false
    readonly property int activePage: pageLoader.page
    property int activeQuickshellSection: 0
    property int activeSecuritySection: 0
    readonly property string activeSubtitle: activePage === catalog.page ? umbrielSection.subtitle : activePage === homePage ? qsTr("Make your desktop feel like home") : activePage === 1 ? quickshellSectionSubtitles[activeQuickshellSection] : securitySectionSubtitles[activeSecuritySection]
    readonly property string activeTitle: activePage === catalog.page ? umbrielSection.title : activePage === homePage ? qsTr("Home") : activePage === 1 ? quickshellSectionNames[activeQuickshellSection] : securitySectionNames[activeSecuritySection]
    property int activeUmbrielSection: 0
    property bool blurActive: false
    readonly property bool compactHeader: settingsContentWidth < 740
    readonly property bool compactHeight: Responsive.isCompactHeight(height)
    readonly property var compactNavigationItems: {
        var items = [];
        var index = 0;

        for (index = 0; index < quickshellSectionNames.length; ++index) {
            items.push({
                "divider": index === 0,
                "icon": quickshellSectionIcons[index],
                "page": 1,
                "section": index,
                "title": quickshellSectionNames[index]
            });
        }
        for (const link of catalog.links)
            items.push(Object.assign({
                divider: link.section === 0
            }, link));
        for (index = 0; index < securitySectionNames.length; ++index) {
            items.push({
                "divider": index === 0,
                "icon": securitySectionIcons[index],
                "page": 2,
                "section": index,
                "title": securitySectionNames[index]
            });
        }
        return items;
    }
    readonly property real compactSidebarWidth: compactViewport ? 80 : 84
    readonly property bool compactViewport: compactWidth || (Responsive.isMediumWidth(width) && compactHeight)
    readonly property bool compactWidth: Responsive.isCompactWidth(width)
    readonly property real expandedSidebarWidth: width < 1100 ? 248 : 268
    readonly property int homePage: 3
    property SectionLoader pageLoader: homeLoader
    property SectionLoader pendingLoader: homeLoader
    property int pendingSection: 0
    property bool quickshellExpanded: true
    readonly property var quickshellSectionColors: [Config.md3.primary, Config.md3.primary, Config.md3.primary, Config.md3.primary, Config.md3.primary, Config.md3.primary, Config.md3.primary, Config.md3.primary, Config.md3.primary]
    readonly property var quickshellSectionIcons: ["preferences-desktop-theme-symbolic", "view-grid-symbolic", "system-search-symbolic", "preferences-system-notifications-symbolic", "preferences-desktop-wallpaper-symbolic", "camera-photo-symbolic", "network-workgroup-symbolic", "system-run-symbolic", "applications-engineering-symbolic"]
    readonly property var quickshellSectionNames: [qsTr("General"), qsTr("Bar & Panels"), qsTr("Launcher"), qsTr("Notifications"), qsTr("Wallpaper"), qsTr("Capture"), qsTr("Integrations"), qsTr("Startup & Services"), qsTr("Advanced")]
    readonly property var quickshellSectionSubtitles: [qsTr("Configure shell appearance and localization"), qsTr("Choose bar density and visible modules"), qsTr("Tune providers, prefixes, and clipboard behavior"), qsTr("Control popups, history, rules, and Do Not Disturb"), qsTr("Configure wallpaper playback and colors"), qsTr("Configure screenshots, the editor and screen recording"), qsTr("Configure external services and integrations"), qsTr("Manage startup apps and background services"), qsTr("Tune performance, OSD, audio, and diagnostics")]
    readonly property var quickshellSectionSummaries: [qsTr("Appearance, fonts and applications"), qsTr("Layout, position and widgets"), qsTr("Search, apps and clipboard"), qsTr("Popups, history and rules"), qsTr("Wallpapers, playback and colors"), qsTr("Screenshots, editor and recording"), qsTr("Accounts and external services"), qsTr("Startup entries and systemd services"), qsTr("Performance, audio and diagnostics")]
    property bool resizeActive: false
    readonly property var searchItems: [
        {
            "title": qsTr("Home"),
            "group": "Settings",
            "keywords": "overview appearance personalization desktop security",
            "page": homePage,
            "section": 0
        },
        {
            "title": "General",
            "group": "Quickshell",
            "keywords": "font clock appearance localization blur shadow opacity spread offset transparency effects",
            "page": 1,
            "section": 0
        },
        {
            "title": "Bar & Panels",
            "group": "Quickshell",
            "keywords": "height density widgets systray battery clock workspace media weather temperature",
            "page": 1,
            "section": 1
        },
        {
            "title": "Launcher",
            "group": "Quickshell",
            "keywords": "apps files clipboard emoji unicode symbol math character calculator gif sticker prefix fuzzy paste",
            "page": 1,
            "section": 2
        },
        {
            "title": "Notifications",
            "group": "Quickshell",
            "keywords": "popup history dnd fullscreen lock application rules",
            "page": 1,
            "section": 3
        },
        {
            "title": "Wallpaper",
            "group": "Quickshell",
            "keywords": "matugen theme colors video engine wallhaven",
            "page": 1,
            "section": 4
        },
        {
            "title": "Capture",
            "group": "Quickshell",
            "keywords": "capture screenshot editor notification annotation ocr recording codec fps microphone",
            "page": 1,
            "section": 5
        },
        {
            "title": "Integrations",
            "group": "Quickshell",
            "keywords": "weather google steam wallhaven klipy gif sticker launcher media api key",
            "page": 1,
            "section": 6
        },
        {
            "title": "Startup & Services",
            "group": "Quickshell",
            "keywords": "startup autostart apps user system systemd daemon services",
            "page": 1,
            "section": 7
        },
        {
            "title": "Advanced",
            "group": "Quickshell",
            "keywords": "performance animation reduced motion osd audio diagnostics cache dependencies",
            "page": 1,
            "section": 8
        },
        {
            "title": "Lock & Face",
            "group": "Security",
            "keywords": "howdy camera authentication password",
            "page": 2,
            "section": 0
        },
        {
            "title": "Idle & Power",
            "group": "Security",
            "keywords": "swayidle lock suspend screen display caffeine timeout",
            "page": 2,
            "section": 1
        },

        // Searchable controls inside each page. These entries intentionally
        // point to their owning tab so a lazy-loaded page is opened first.
        searchEntry("Shell font", "General · Fonts", "font typeface inter variable sf pro typography", 1, 0), searchEntry("Application font", "General · Fonts", "font gtk qt app application text", 1, 0), searchEntry("Application font size", "General · Fonts", "font size scale text", 1, 0), searchEntry("GTK theme", "General · Appearance", "gtk theme adw dark light application", 1, 0), searchEntry("Icon theme", "General · Appearance", "icons whitesur theme", 1, 0), searchEntry("Cursor theme", "General · Appearance", "cursor mouse pointer theme", 1, 0), searchEntry("Cursor size", "General · Appearance", "cursor mouse pointer size", 1, 0), searchEntry("Interactive terminal", "General · Default applications", "terminal blackbox black box update steamcmd", 1, 0), searchEntry("Folder editor", "General · Default applications", "editor neovide vscode code launcher folder", 1, 0), searchEntry("Qt widget style", "General · Qt integration", "qt qt5 qt6 widget style controls", 1, 0), searchEntry("Qt color scheme", "General · Qt integration", "qt dark light color scheme palette", 1, 0), searchEntry("Standard dialogs", "General · Qt integration", "qt file picker dialog native", 1, 0), searchEntry("Panel blur", "General · Surface blur", "blur transparency opacity panel bar launcher osd notification settings", 1, 0), searchEntry("Panel shadows", "General · Shadows", "shadow blur opacity spread offset panel", 1, 0), searchEntry("Component shadows", "General · Shadows", "shadow blur opacity spread offset component", 1, 0), searchEntry("24-hour time format", "General · Date & time", "clock time date 12 24 hour", 1, 0), searchEntry("Temperature unit", "General · Date & time", "weather temperature celsius fahrenheit c f", 1, 0), searchEntry("Bar height", "Bar & Panels · Layout", "bar panel height size px", 1, 1), searchEntry("Bar density", "Bar & Panels · Layout", "bar panel density compact spacing", 1, 1), searchEntry("Active application", "Bar & Panels · Left and center", "bar app window title active", 1, 1), searchEntry("Media module", "Bar & Panels · Left and center", "bar media music player mpris", 1, 1), searchEntry("Workspace module", "Bar & Panels · Left and center", "bar workspace umbriel", 1, 1), searchEntry("System tray", "Bar & Panels · Status area", "bar tray systray status icon", 1, 1), searchEntry("Weather module", "Bar & Panels · Status area", "bar weather temperature forecast", 1, 1), searchEntry("Clock and date", "Bar & Panels · Status area", "bar clock date time calendar", 1, 1), searchEntry("Maximum launcher results", "Launcher · Search", "launcher search results limit count", 1, 2), searchEntry("Fuzzy matching", "Launcher · Search", "launcher search fuzzy matching", 1, 2), searchEntry("Automatic clipboard paste", "Launcher · Search", "launcher clipboard paste enter", 1, 2), searchEntry("Emoji and Unicode provider", "Launcher · Providers", "launcher emoji unicode symbols characters", 1, 2), searchEntry("GIF search provider", "Launcher · Providers", "launcher gif klipy search", 1, 2), searchEntry("Sticker search provider", "Launcher · Providers", "launcher sticker klipy search", 1, 2), searchEntry("Clipboard prefix", "Launcher · Prefixes", "launcher clipboard prefix", 1, 2), searchEntry("Calculator prefix", "Launcher · Prefixes", "launcher calculator math prefix", 1, 2), searchEntry("Maximum visible notifications", "Notifications · Popups", "notification popup visible limit count", 1, 3), searchEntry("Notification position", "Notifications · Popups", "notification popup position top bottom left right", 1, 3), searchEntry("Fullscreen notifications", "Notifications · Popups", "notification fullscreen game application", 1, 3), searchEntry("Lock screen privacy", "Notifications · Popups", "notification lock screen privacy content", 1, 3), searchEntry("Notification timeout", "Notifications · Timeouts", "notification timeout low normal critical duration", 1, 3), searchEntry("Do Not Disturb schedule", "Notifications · Do Not Disturb", "notification dnd schedule start end", 1, 3), searchEntry("Notification history limit", "Notifications · History", "notification history limit storage", 1, 3), searchEntry("Image wallpaper folder", "Wallpaper · Library", "wallpaper image folder directory", 1, 4), searchEntry("Video wallpaper folder", "Wallpaper · Library", "wallpaper video live folder directory", 1, 4), searchEntry("Wallpaper scaling mode", "Wallpaper · Playback", "wallpaper scale fit crop stretch", 1, 4), searchEntry("Wallpaper engine FPS", "Wallpaper · Playback", "wallpaper engine fps performance battery", 1, 4), searchEntry("Wallpaper transition", "Wallpaper · Playback", "wallpaper animation transition duration", 1, 4), searchEntry("Pause wallpaper fullscreen", "Wallpaper · Playback", "wallpaper pause fullscreen", 1, 4), searchEntry("Generate dynamic colors", "Wallpaper · Matugen", "wallpaper matugen dynamic colors theme", 1, 4), searchEntry("Animate shell colors", "Wallpaper · Matugen", "wallpaper matugen animate colors transition", 1, 4), searchEntry("Screenshots", "Capture · Umbriel", "capture print region modifier move resize border width dim opacity selection dimensions hint freeze confirm clipboard save path folder png", 1, 5), searchEntry("Screenshot Editor", "Capture", "screenshot annotation ocr default editor tool image format quality filename folder", 1, 5), searchEntry("After capture", "Capture · Screenshot Editor", "screenshot notification open editor silent", 1, 5), searchEntry("Recording folder", "Capture · Storage", "screen recording video folder path", 1, 5), searchEntry("Capture area", "Capture", "recording capture area screen region", 1, 5), searchEntry("Frame rate", "Capture · Encoding", "recording fps frame rate", 1, 5), searchEntry("Recording codec", "Capture · Encoding", "recording codec h264 h265 vp9", 1, 5), searchEntry("Record microphone", "Capture · Behavior", "recording microphone audio source", 1, 5), searchEntry("Weather location", "Integrations · Weather", "weather location coordinates", 1, 6), searchEntry("OpenWeatherMap API key", "Integrations · Weather", "weather openweathermap api key", 1, 6), searchEntry("Google Tasks", "Integrations · Productivity", "google tasks todo calendar account sync", 1, 6), searchEntry("KLIPY API key", "Integrations · Launcher", "klipy gif sticker api key", 1, 6), searchEntry("Tailscale integration", "Integrations · Network", "tailscale vpn online peers bar", 1, 6), searchEntry("Startup & Services", "Startup & Services", "startup autostart user system services daemon systemd enable disable", 1, 7), searchEntry("Animation scale", "Advanced · Motion", "advanced animation scale speed", 1, 8), searchEntry("Reduce motion", "Advanced · Motion", "advanced reduced motion animation accessibility", 1, 8), searchEntry("Low-power rendering", "Advanced · Motion", "advanced low power performance rendering", 1, 8), searchEntry("Enable OSD", "Advanced · OSD and audio", "advanced osd volume microphone brightness", 1, 8), searchEntry("OSD duration", "Advanced · OSD and audio", "advanced osd duration timeout", 1, 8), searchEntry("Maximum volume", "Advanced · OSD and audio", "advanced audio volume maximum", 1, 8), searchEntry("Cache", "Advanced · Diagnostics", "advanced cache diagnostics data cleanup", 1, 8), searchEntry("Face authentication", "Lock & Face · Unlock", "security lock face howdy authentication", 2, 0), searchEntry("Camera device", "Lock & Face · Camera", "security face camera device webcam", 2, 0), searchEntry("Face models", "Lock & Face · Models", "security face model enroll", 2, 0), searchEntry("Greeter session", "Lock & Face · Greeter", "security greetd greeter session", 2, 0), searchEntry("Lock screen privacy", "Lock & Face · Notifications", "security lock notification privacy", 2, 0), searchEntry("Idle management", "Idle & Power · Policy", "power idle swayidle timeout", 2, 1), searchEntry("Lock before sleep", "Idle & Power · Schedule", "power sleep lock suspend", 2, 1), searchEntry("Display off timeout", "Idle & Power · Schedule", "power display off screen timeout", 2, 1), searchEntry("Dim before display off", "Idle & Power · Dimming", "power dim brightness display", 2, 1), searchEntry("Caffeine", "Idle & Power · Caffeine", "power caffeine prevent sleep awake", 2, 1)]
    property bool securityExpanded: true
    readonly property var securitySectionColors: [Config.md3.tertiary, Config.md3.tertiary]
    readonly property var securitySectionIcons: ["avatar-default-symbolic", "power-profile-balanced-symbolic"]
    readonly property var securitySectionNames: [qsTr("Lock & Face"), qsTr("Idle & Power")]
    readonly property var securitySectionSubtitles: [qsTr("Manage lock screen authentication and face models"), qsTr("Configure idle, display-off, suspend, and Caffeine behavior")]
    readonly property var securitySectionSummaries: [qsTr("Lock screen and authentication"), qsTr("Timeouts, suspend and Caffeine")]
    readonly property real settingsContentWidth: Math.max(0, width - sidebarWidth - 1 - (compactViewport ? 20 : 36))
    property bool sidebarExpanded: !compactWidth
    readonly property real sidebarProgress: {
        var range = expandedSidebarWidth - compactSidebarWidth;
        if (range <= 0)
            return sidebarExpanded ? 1 : 0;
        return Math.max(0, Math.min(1, (sidebarWidth - compactSidebarWidth) / range));
    }
    readonly property real sidebarTargetWidth: sidebarExpanded ? expandedSidebarWidth : compactSidebarWidth
    property real sidebarWidth: sidebarTargetWidth
    property bool umbrielExpanded: true
    readonly property var umbrielSection: catalog.items[activeUmbrielSection]

    signal dismissed

    function beginSystemResize(edges) {
        resizeActive = true;
        resizeIdleTimer.restart();
        startSystemResize(edges);
    }
    function closeSettings() {
        if (!active)
            return;
        blurAcquireTimer.stop();
        resizeIdleTimer.stop();
        resizeActive = false;
        visible = false;
        active = false;
        SettingsHubService.endEditorSession();
        dismissed();
    }
    function openSettings() {
        var targetScreen = StateManager.resolvePanelScreen();
        if (targetScreen)
            screen = targetScreen;
        blurAcquireTimer.stop();
        blurActive = false;
        resizeIdleTimer.stop();
        resizeActive = false;
        pageSlide.stop();
        pageOffset.x = 0;
        if (!active) {
            pageLoader = homeLoader;
            pendingLoader = homeLoader;
            pendingSection = 0;
            sidebarFlickable.contentY = 0;
        }
        visible = true;
        active = true;
        SettingsHubService.beginEditorSession();
        blurAcquireTimer.restart();
        panel.forceActiveFocus();
        SettingsHubService.refresh();
        if (!FaceAuthService.initialized)
            FaceAuthService.refresh();
    }
    function searchEntry(title, group, keywords, page, section) {
        return {
            "group": group,
            "keywords": keywords,
            "page": page,
            "section": section,
            "title": title
        };
    }
    function sectionColor(page, section) {
        if (page === catalog.page)
            return Config.md3.secondary;
        if (page === 1)
            return quickshellSectionColors[section];
        return securitySectionColors[section];
    }
    function sectionIndex(page) {
        if (page === catalog.page)
            return activeUmbrielSection;
        return page === homePage ? 0 : page === 1 ? activeQuickshellSection : activeSecuritySection;
    }
    function showPendingPage() {
        if (!visible || pendingLoader.status !== Loader.Ready)
            return;
        if (pendingLoader === pageLoader && sectionIndex(activePage) === pendingSection)
            return;
        if (pendingLoader === umbrielLoader) {
            if (!UmbrielService.connected && !UmbrielService.error)
                return;
            activeUmbrielSection = pendingSection;
        } else if (pendingLoader.page === 1) {
            activeQuickshellSection = pendingSection;
        } else if (pendingLoader.page === 2) {
            activeSecuritySection = pendingSection;
        }
        pageLoader = pendingLoader;
        pageSlide.restart();
    }
    function switchSection(page, section) {
        let target = homeLoader;
        if (page === 1)
            target = quickshellPages.itemAt(section) || homeLoader;
        else if (page === 2)
            target = securityPages.itemAt(section) || homeLoader;
        else if (page === catalog.page) {
            target = umbrielLoader;
            if (!catalog.items[section])
                section = 0;
            if (pendingLoader !== umbrielLoader && pageLoader !== umbrielLoader)
                UmbrielService.refresh(!UmbrielService.revision);
        }
        pendingSection = target === homeLoader ? 0 : section;
        pendingLoader = target;
        showPendingPage();
    }

    color: "transparent"
    implicitHeight: 860
    implicitWidth: 1240
    minimumSize: Qt.size(720, 520)
    title: "SownteeShell Settings"
    visible: false

    BackgroundEffect.blurRegion: Region {
        item: null
        radius: 0
    }
    Behavior on sidebarWidth {
        enabled: !root.resizeActive

        NumberAnimation {
            duration: Config.animationDuration(280)
            easing.type: root.sidebarExpanded ? Easing.OutCubic : Easing.InOutCubic
        }
    }

    Component.onDestruction: SettingsHubService.endEditorSession()
    onClosed: {
        if (!root.active)
            return;

        blurAcquireTimer.stop();
        resizeIdleTimer.stop();
        root.active = false;
        root.resizeActive = false;
        root.visible = false;
        SettingsHubService.endEditorSession();
        root.dismissed();
    }
    onHeightChanged: {
        if (resizeActive)
            resizeIdleTimer.restart();
    }
    onWidthChanged: {
        if (resizeActive)
            resizeIdleTimer.restart();
    }

    Umbriel.Sections {
        id: catalog
    }

    // Match Calendar's entrance; retain the acquired blur until the surface closes.
    Timer {
        id: blurAcquireTimer

        interval: Math.max(1, Config.animationDuration(40))
        repeat: false

        onTriggered: {
            if (root.active)
                root.blurActive = true;
        }
    }
    Timer {
        id: resizeIdleTimer

        interval: 140
        repeat: false

        onTriggered: root.resizeActive = false
    }
    NumberAnimation {
        id: pageSlide

        duration: Config.animationDuration(175)
        easing.type: Easing.OutCubic
        from: -10
        property: "x"
        target: pageOffset
        to: 0
    }
    Item {
        id: panelBlurRegion

        anchors.fill: panel
    }
    Item {
        id: resizeHandles

        readonly property int cornerSize: 14
        readonly property int edgeSize: 7

        anchors.fill: parent
        enabled: root.active && !root.maximized
        z: 100

        MouseArea {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: resizeHandles.cornerSize
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.topMargin: resizeHandles.cornerSize
            cursorShape: Qt.SizeHorCursor
            hoverEnabled: true
            width: resizeHandles.edgeSize

            onPressed: root.beginSystemResize(Qt.LeftEdge)
        }
        MouseArea {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: resizeHandles.cornerSize
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: resizeHandles.cornerSize
            cursorShape: Qt.SizeHorCursor
            hoverEnabled: true
            width: resizeHandles.edgeSize

            onPressed: root.beginSystemResize(Qt.RightEdge)
        }
        MouseArea {
            anchors.left: parent.left
            anchors.leftMargin: resizeHandles.cornerSize
            anchors.right: parent.right
            anchors.rightMargin: resizeHandles.cornerSize
            anchors.top: parent.top
            cursorShape: Qt.SizeVerCursor
            height: resizeHandles.edgeSize
            hoverEnabled: true

            onPressed: root.beginSystemResize(Qt.TopEdge)
        }
        MouseArea {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.leftMargin: resizeHandles.cornerSize
            anchors.right: parent.right
            anchors.rightMargin: resizeHandles.cornerSize
            cursorShape: Qt.SizeVerCursor
            height: resizeHandles.edgeSize
            hoverEnabled: true

            onPressed: root.beginSystemResize(Qt.BottomEdge)
        }
        MouseArea {
            anchors.left: parent.left
            anchors.top: parent.top
            cursorShape: Qt.SizeFDiagCursor
            height: resizeHandles.cornerSize
            hoverEnabled: true
            width: resizeHandles.cornerSize

            onPressed: root.beginSystemResize(Qt.LeftEdge | Qt.TopEdge)
        }
        MouseArea {
            anchors.right: parent.right
            anchors.top: parent.top
            cursorShape: Qt.SizeBDiagCursor
            height: resizeHandles.cornerSize
            hoverEnabled: true
            width: resizeHandles.cornerSize

            onPressed: root.beginSystemResize(Qt.RightEdge | Qt.TopEdge)
        }
        MouseArea {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            cursorShape: Qt.SizeBDiagCursor
            height: resizeHandles.cornerSize
            hoverEnabled: true
            width: resizeHandles.cornerSize

            onPressed: root.beginSystemResize(Qt.LeftEdge | Qt.BottomEdge)
        }
        MouseArea {
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            cursorShape: Qt.SizeFDiagCursor
            height: resizeHandles.cornerSize
            hoverEnabled: true
            width: resizeHandles.cornerSize

            onPressed: root.beginSystemResize(Qt.RightEdge | Qt.BottomEdge)
        }
    }
    Rectangle {
        id: panel

        anchors.fill: parent
        clip: true
        color: Config.md3.surface
        focus: true
        opacity: root.active ? 1 : 0
        radius: root.maximized ? 0 : Md3.appWindowRadius
        scale: root.active ? 1 : 0.975

        Behavior on opacity {
            Md3NumberAnimation {
                role: "state"
            }
        }
        Behavior on scale {
            Md3NumberAnimation {
                role: "spatial"
            }
        }

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (root.pageLoader !== umbrielLoader || !umbrielLoader.item?.goBack())
                    root.closeSettings();
                event.accepted = true;
            }
        }

        MouseArea {
            readonly property Item editor: panel.Window.activeFocusItem

            anchors.fill: parent
            enabled: editor instanceof TextInput || editor instanceof TextEdit
            z: 1

            onPressed: mouse => {
                mouse.accepted = false;
                if (!editor.contains(editor.mapFromItem(panel, mouse.x, mouse.y)))
                    panel.forceActiveFocus(Qt.MouseFocusReason);
            }
        }
        RowLayout {
            anchors.fill: parent
            spacing: 0

            Rectangle {
                id: sidebarPanel

                readonly property real contentInset: 10 + 4 * root.sidebarProgress

                Layout.fillHeight: true
                Layout.maximumWidth: root.sidebarWidth
                Layout.minimumWidth: root.sidebarWidth
                Layout.preferredWidth: root.sidebarWidth
                bottomLeftRadius: panel.radius
                clip: true
                color: Config.md3.surface_container_lowest
                topLeftRadius: panel.radius

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 0

                    Item {
                        Layout.bottomMargin: root.compactViewport ? 6 : 8
                        Layout.fillWidth: true
                        Layout.leftMargin: sidebarPanel.contentInset
                        Layout.preferredHeight: 52
                        Layout.rightMargin: sidebarPanel.contentInset
                        Layout.topMargin: sidebarPanel.contentInset

                        MouseArea {
                            acceptedButtons: Qt.LeftButton
                            anchors.fill: parent

                            onDoubleClicked: root.maximized = !root.maximized
                            onPressed: root.startSystemMove()
                        }
                        Column {
                            id: sidebarHeaderTitle

                            anchors.left: settingsAppIcon.right
                            anchors.leftMargin: 10
                            anchors.right: collapseSidebarBtn.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            opacity: root.sidebarExpanded ? Math.max(0, Math.min(1, (root.sidebarProgress - 0.55) / 0.45)) : Math.max(0, Math.min(1, (root.sidebarProgress - 0.78) / 0.22))
                            spacing: 1
                            visible: opacity > 0

                            Text {
                                color: Config.md3.on_surface
                                font.family: Config.fontName
                                font.letterSpacing: -0.2
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                                text: qsTr("Settings")
                            }
                            Text {
                                color: Config.md3.on_surface_variant
                                font.family: Config.fontName
                                font.pixelSize: 11
                                text: "SownteeShell"
                            }
                        }
                        SownteeAppIcon {
                            id: settingsAppIcon

                            anchors.verticalCenter: parent.verticalCenter
                            height: 36
                            kind: "settings"
                            scale: settingsIconMouse.pressed ? 0.94 : settingsIconMouse.containsMouse ? 1.04 : 1
                            width: 36
                            x: Math.round((1 - root.sidebarProgress) * ((parent.width - width) / 2))

                            Behavior on scale {
                                ScaleAnimator {
                                    duration: Config.animationDuration(140)
                                    easing.type: Easing.OutCubic
                                }
                            }

                            MouseArea {
                                id: settingsIconMouse

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true

                                onClicked: root.sidebarExpanded = !root.sidebarExpanded
                            }
                            Md3ToolTip {
                                text: root.sidebarExpanded ? qsTr("Switch to compact rail") : qsTr("Expand sidebar")
                                visible: settingsIconMouse.containsMouse
                            }
                        }
                        Rectangle {
                            id: collapseSidebarBtn

                            Accessible.name: qsTr("Collapse sidebar")
                            Accessible.role: Accessible.Button
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            color: collapseBtnMouse.pressed ? Config.md3.surface_container_highest : collapseBtnMouse.containsMouse ? Config.md3.surface_container_high : "transparent"
                            height: 34
                            opacity: sidebarHeaderTitle.opacity
                            radius: 10
                            visible: opacity > 0.1
                            width: 34

                            Behavior on color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }

                            Md3Icon {
                                anchors.centerIn: parent
                                color: collapseBtnMouse.containsMouse ? Config.md3.on_surface : Config.md3.on_surface_variant
                                name: "go-previous-symbolic"
                                size: 20
                            }
                            MouseArea {
                                id: collapseBtnMouse

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true

                                onClicked: root.sidebarExpanded = false
                            }
                            Md3ToolTip {
                                text: qsTr("Compact rail")
                                visible: collapseBtnMouse.containsMouse
                            }
                        }
                    }
                    Flickable {
                        id: sidebarFlickable

                        readonly property real contentInset: sidebarPanel.contentInset

                        Layout.fillHeight: true
                        Layout.fillWidth: true
                        boundsBehavior: Flickable.StopAtBounds
                        clip: true
                        contentHeight: Math.max(height, (expandedSectionsColumn.opacity > 0 ? expandedSectionsColumn.implicitHeight : compactRailColumn.implicitHeight) + contentInset * 2)
                        contentWidth: width
                        flickableDirection: Flickable.VerticalFlick
                        interactive: contentHeight > height

                        Item {
                            id: sidebarContentContainer

                            height: Math.max(sidebarFlickable.height, (expandedSectionsColumn.opacity > 0 ? expandedSectionsColumn.implicitHeight : compactRailColumn.implicitHeight) + 16)
                            width: Math.max(0, root.sidebarWidth - sidebarFlickable.contentInset * 2)
                            x: sidebarFlickable.contentInset
                            y: 0

                            ColumnLayout {
                                id: compactRailColumn

                                anchors.horizontalCenter: parent.horizontalCenter
                                opacity: root.sidebarExpanded ? Math.max(0, Math.min(1, (0.35 - root.sidebarProgress) / 0.35)) : Math.max(0, Math.min(1, (0.45 - root.sidebarProgress) / 0.45))
                                spacing: 4
                                visible: opacity > 0
                                width: Math.max(0, root.compactSidebarWidth - 16)

                                SettingsNavButton {
                                    Layout.fillWidth: true
                                    active: root.activePage === root.homePage
                                    compact: true
                                    iconColor: Config.md3.primary
                                    iconForegroundColor: Config.md3.on_primary
                                    iconName: "home"
                                    rail: true
                                    text: qsTr("Home")

                                    onClicked: root.switchSection(root.homePage, 0)
                                }
                                Repeater {
                                    model: root.compactNavigationItems

                                    delegate: ColumnLayout {
                                        required property int index
                                        required property var modelData

                                        Layout.fillWidth: true
                                        spacing: 4

                                        Rectangle {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.bottomMargin: 4
                                            Layout.preferredHeight: 1
                                            Layout.preferredWidth: 32
                                            Layout.topMargin: 4
                                            color: Config.alpha(Config.md3.outline_variant, 0.42)
                                            visible: modelData.divider
                                        }
                                        SettingsNavButton {
                                            Layout.fillWidth: true
                                            active: root.activePage === modelData.page && root.sectionIndex(modelData.page) === modelData.section
                                            compact: true
                                            dense: true
                                            iconColor: root.sectionColor(modelData.page, modelData.section)
                                            iconForegroundColor: modelData.page === catalog.page ? Config.md3.on_secondary : modelData.page === 1 ? Config.md3.on_primary : Config.md3.on_tertiary
                                            iconName: modelData.icon
                                            indented: false
                                            rail: true
                                            text: modelData.title

                                            onClicked: root.switchSection(modelData.page, modelData.section)
                                        }
                                    }
                                }
                            }
                            ColumnLayout {
                                id: expandedSectionsColumn

                                anchors.left: parent.left
                                opacity: root.sidebarExpanded ? Math.max(0, Math.min(1, (root.sidebarProgress - 0.45) / 0.55)) : Math.max(0, Math.min(1, (root.sidebarProgress - 0.78) / 0.22))
                                spacing: 4
                                visible: opacity > 0
                                width: Math.max(0, root.expandedSidebarWidth - 28)

                                SettingsSearch {
                                    Layout.bottomMargin: 10
                                    Layout.fillWidth: true
                                    items: root.searchItems.concat(catalog.searchItems)

                                    onProfileClicked: root.switchSection(1, 0)
                                    onSelected: (page, section) => root.switchSection(page, section)
                                }
                                SettingsNavButton {
                                    Layout.fillWidth: true
                                    active: root.activePage === root.homePage
                                    iconName: "home"
                                    text: qsTr("Home")

                                    onClicked: root.switchSection(root.homePage, 0)
                                }
                                Rectangle {
                                    Layout.bottomMargin: 6
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    Layout.topMargin: 8
                                    color: Config.alpha(Config.md3.outline_variant, 0.28)
                                }
                                Rectangle {
                                    id: quickshellGroupHeader

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    color: qsHeaderMouse.containsMouse ? Config.md3.surface_container_low : "transparent"
                                    radius: 8

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Text {
                                            Layout.fillWidth: true
                                            color: Config.md3.primary
                                            font.capitalization: Font.AllUppercase
                                            font.family: Config.fontName
                                            font.letterSpacing: 0.9
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            text: qsTr("Quickshell")
                                        }
                                        Md3Icon {
                                            color: Config.md3.on_surface_variant
                                            name: "pan-down-symbolic"
                                            rotation: root.quickshellExpanded ? 0 : -90
                                            size: 18

                                            Behavior on rotation {
                                                Md3NumberAnimation {
                                                    role: "microSpatial"
                                                }
                                            }
                                        }
                                    }
                                    MouseArea {
                                        id: qsHeaderMouse

                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        hoverEnabled: true

                                        onClicked: root.quickshellExpanded = !root.quickshellExpanded
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    visible: root.quickshellExpanded

                                    Repeater {
                                        model: root.quickshellSectionNames.length

                                        delegate: SettingsNavButton {
                                            required property int index

                                            Layout.fillWidth: true
                                            active: root.activePage === 1 && root.activeQuickshellSection === index
                                            iconName: root.quickshellSectionIcons[index]
                                            text: root.quickshellSectionNames[index]

                                            onClicked: root.switchSection(1, index)
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.bottomMargin: 6
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    Layout.topMargin: 8
                                    color: Config.alpha(Config.md3.outline_variant, 0.28)
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    color: umbrielHeaderMouse.containsMouse ? Config.md3.surface_container_low : "transparent"
                                    radius: 8

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10

                                        Text {
                                            Layout.fillWidth: true
                                            color: Config.md3.secondary
                                            font.capitalization: Font.AllUppercase
                                            font.family: Config.fontName
                                            font.letterSpacing: 0.9
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            text: "Umbriel"
                                        }
                                        Md3Icon {
                                            color: Config.md3.on_surface_variant
                                            name: "pan-down-symbolic"
                                            rotation: root.umbrielExpanded ? 0 : -90
                                            size: 18

                                            Behavior on rotation {
                                                Md3NumberAnimation {
                                                    role: "microSpatial"
                                                }
                                            }
                                        }
                                    }
                                    MouseArea {
                                        id: umbrielHeaderMouse

                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        hoverEnabled: true

                                        onClicked: root.umbrielExpanded = !root.umbrielExpanded
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    visible: root.umbrielExpanded

                                    Repeater {
                                        model: catalog.links

                                        delegate: SettingsNavButton {
                                            required property var modelData

                                            Layout.fillWidth: true
                                            active: root.activePage === catalog.page && root.activeUmbrielSection === modelData.section
                                            iconName: modelData.icon
                                            text: modelData.title

                                            onClicked: root.switchSection(catalog.page, modelData.section)
                                        }
                                    }
                                }
                                Rectangle {
                                    Layout.bottomMargin: 6
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 1
                                    Layout.topMargin: 8
                                    color: Config.alpha(Config.md3.outline_variant, 0.28)
                                }
                                Rectangle {
                                    id: securityGroupHeader

                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 30
                                    color: secHeaderMouse.containsMouse ? Config.md3.surface_container_low : "transparent"
                                    radius: 8

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Text {
                                            Layout.fillWidth: true
                                            color: Config.md3.tertiary
                                            font.capitalization: Font.AllUppercase
                                            font.family: Config.fontName
                                            font.letterSpacing: 0.9
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            text: qsTr("Security & Power")
                                        }
                                        Md3Icon {
                                            color: Config.md3.on_surface_variant
                                            name: "pan-down-symbolic"
                                            rotation: root.securityExpanded ? 0 : -90
                                            size: 18

                                            Behavior on rotation {
                                                Md3NumberAnimation {
                                                    role: "microSpatial"
                                                }
                                            }
                                        }
                                    }
                                    MouseArea {
                                        id: secHeaderMouse

                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        hoverEnabled: true

                                        onClicked: root.securityExpanded = !root.securityExpanded
                                    }
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    visible: root.securityExpanded

                                    Repeater {
                                        model: root.securitySectionNames.length

                                        delegate: SettingsNavButton {
                                            required property int index

                                            Layout.fillWidth: true
                                            active: root.activePage === 2 && root.activeSecuritySection === index
                                            iconName: root.securitySectionIcons[index]
                                            text: root.securitySectionNames[index]

                                            onClicked: root.switchSection(2, index)
                                        }
                                    }
                                }
                                Item {
                                    Layout.fillHeight: true
                                }
                            }
                        }
                    }
                }
            }
            Rectangle {
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.44 : 0.32)
            }
            ColumnLayout {
                id: settingsMainColumn

                Layout.bottomMargin: 0
                Layout.fillHeight: true
                Layout.fillWidth: true
                Layout.leftMargin: 0
                Layout.minimumWidth: 0
                Layout.preferredWidth: root.settingsContentWidth
                Layout.rightMargin: 0
                Layout.topMargin: 0
                spacing: 0

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 68
                    color: Config.md3.surface
                    topRightRadius: panel.radius

                    MouseArea {
                        acceptedButtons: Qt.LeftButton
                        anchors.fill: parent

                        onDoubleClicked: root.maximized = !root.maximized
                        onPressed: root.startSystemMove()
                    }
                    SettingsLabelBlock {
                        anchors.left: parent.left
                        anchors.leftMargin: root.compactViewport ? 14 : 24
                        anchors.right: headerActions.left
                        anchors.rightMargin: root.compactHeader ? 12 : 18
                        anchors.verticalCenter: parent.verticalCenter
                        emphasized: true
                        headline: root.activeTitle
                        headlineRole: "headlineSmall"
                        supportingMaximumLineCount: 1
                        supportingText: root.activeSubtitle
                    }
                    RowLayout {
                        id: headerActions

                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8

                        Rectangle {
                            id: statusChip

                            readonly property color accentColor: SettingsHubService.statusSuccess ? Config.md3.primary : Config.md3.error

                            Accessible.name: SettingsHubService.statusMessage
                            Accessible.role: Accessible.StaticText
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: root.compactHeader ? 34 : Math.min(260, statusInnerRow.implicitWidth + 22)
                            border.color: Config.alpha(accentColor, 0.34)
                            border.width: 1
                            color: SettingsHubService.statusSuccess ? Config.alpha(Config.md3.primary_container, Config.lightTheme ? 0.55 : 0.72) : Config.md3.error_container
                            radius: Md3.shape.full
                            visible: SettingsHubService.statusMessage !== ""
                            z: statusHover.containsMouse ? 20 : 0

                            RowLayout {
                                id: statusInnerRow

                                anchors.fill: parent
                                anchors.leftMargin: root.compactHeader ? 8 : 10
                                anchors.rightMargin: root.compactHeader ? 8 : 12
                                spacing: 7

                                Md3Icon {
                                    Layout.alignment: Qt.AlignVCenter
                                    color: SettingsHubService.statusSuccess ? Config.md3.on_primary_container : Config.md3.on_error_container
                                    name: SettingsHubService.statusSuccess ? "check" : "warning"
                                    size: 18
                                }
                                Text {
                                    Layout.fillWidth: true
                                    color: SettingsHubService.statusSuccess ? Config.md3.on_primary_container : Config.md3.on_error_container
                                    elide: Text.ElideRight
                                    font.family: Config.fontName
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    maximumLineCount: 1
                                    text: SettingsHubService.statusMessage
                                    visible: !root.compactHeader
                                }
                            }
                            Md3ToolTip {
                                text: SettingsHubService.statusMessage
                                visible: root.compactHeader && statusHover.containsMouse
                            }
                            MouseArea {
                                id: statusHover

                                acceptedButtons: Qt.NoButton
                                anchors.fill: parent
                                hoverEnabled: true
                            }
                        }
                        SettingsActionButton {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 36
                            enabled: !SettingsHubService.busy
                            iconName: "edit-undo-symbolic"
                            iconOnly: root.compactHeader
                            iconSize: 19
                            text: qsTr("Reset")
                            tonal: true
                            visible: Boolean(pageLoader.item && pageLoader.item.headerResetVisible === true)

                            onClicked: {
                                if (pageLoader.item && pageLoader.item.resetPage)
                                    pageLoader.item.resetPage();
                            }
                        }
                        SettingsActionButton {
                            readonly property var page: root.pageLoader.status === Loader.Ready && (root.pageLoader === umbrielLoader || root.pageLoader === quickshellPages.itemAt(5)) ? root.pageLoader.item : null

                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 36
                            dimWhenDisabled: false
                            enabled: page?.headerActionEnabled === true && !UmbrielService.busy
                            iconName: "document-save-symbolic"
                            iconOnly: root.compactHeader
                            text: qsTr("Apply to Dotfiles")
                            tonal: true
                            visible: (page?.dotfilePaths.length ?? 0) > 0

                            onClicked: page?.reviewDotfiles()
                        }
                        SettingsActionButton {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 36
                            dimWhenDisabled: root.activePage !== catalog.page
                            enabled: Boolean(pageLoader.item && pageLoader.item.headerActionEnabled !== false && (root.activePage === catalog.page || !SettingsHubService.busy))
                            iconName: pageLoader.item ? pageLoader.item.headerActionIcon || "document-save-symbolic" : "document-save-symbolic"
                            iconOnly: root.compactHeader
                            iconSize: 19
                            primary: true
                            spinning: root.activePage === catalog.page ? (umbrielLoader.item as Umbriel.UmbrielPage)?.headerActionSpinning === true : SettingsHubService.busy
                            text: pageLoader.item ? pageLoader.item.headerActionText || qsTr("Apply & save") : qsTr("Apply & save")
                            visible: Boolean(pageLoader.item && pageLoader.item.headerActionVisible === true)

                            onClicked: {
                                if (pageLoader.item && pageLoader.item.triggerHeaderAction)
                                    pageLoader.item.triggerHeaderAction();
                            }
                        }
                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.leftMargin: 2
                            Layout.preferredHeight: 20
                            Layout.preferredWidth: 1
                            Layout.rightMargin: 2
                            color: Config.alpha(Config.md3.outline_variant, 0.42)
                            visible: Boolean(pageLoader.item && (pageLoader.item.headerActionVisible === true || pageLoader.item.headerResetVisible === true)) || SettingsHubService.statusMessage !== ""
                        }
                        HeaderWindowButton {
                            iconName: "window-minimize-symbolic"
                            tooltipText: qsTr("Minimize")

                            onClicked: root.minimized = true
                        }
                        HeaderWindowButton {
                            iconName: root.maximized ? "window-restore-symbolic" : "window-maximize-symbolic"
                            tooltipText: root.maximized ? qsTr("Restore") : qsTr("Maximize")

                            onClicked: root.maximized = !root.maximized
                        }
                        HeaderWindowButton {
                            destructiveHover: true
                            iconName: "window-close-symbolic"
                            tooltipText: qsTr("Close")

                            onClicked: root.closeSettings()
                        }
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.42 : 0.28)
                        height: 1
                        width: parent.width
                    }
                }
                Item {
                    id: pageFrame

                    Layout.bottomMargin: 0
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    Layout.leftMargin: root.compactViewport ? 12 : 24
                    Layout.rightMargin: root.compactViewport ? 12 : 24
                    Layout.topMargin: 18

                    transform: Translate {
                        id: pageOffset
                    }

                    SectionLoader {
                        id: homeLoader

                        page: root.homePage
                        source: "SettingsHomePage.qml"
                    }
                    Repeater {
                        id: quickshellPages

                        model: ["GeneralSettingsPage.qml", "BarSettingsPage.qml", "LauncherSettingsPage.qml", "NotificationSettingsPage.qml", "WallpaperSettingsPage.qml", "CaptureSettingsPage.qml", "IntegrationsSettingsPage.qml", "StartupServicesPage.qml", "AdvancedSettingsPage.qml"]

                        delegate: SectionLoader {
                            required property string modelData

                            page: 1
                            source: modelData
                        }
                    }
                    Repeater {
                        id: securityPages

                        model: ["SecuritySettingsPage.qml", "IdlePowerSettingsPage.qml"]

                        delegate: SectionLoader {
                            required property string modelData

                            page: 2
                            source: modelData
                        }
                    }
                    SectionLoader {
                        id: umbrielLoader

                        anchors.leftMargin: -pageFrame.Layout.leftMargin
                        anchors.rightMargin: -pageFrame.Layout.rightMargin
                        page: catalog.page
                        source: "umbriel/UmbrielPage.qml"
                    }
                    Connections {
                        function onConnectedChanged() {
                            root.showPendingPage();
                        }
                        function onErrorChanged() {
                            root.showPendingPage();
                        }

                        target: root.pendingLoader === umbrielLoader && root.pageLoader !== umbrielLoader ? UmbrielService : null
                    }
                    Column {
                        anchors.centerIn: parent
                        spacing: 10
                        visible: root.activePage !== root.homePage && root.activePage !== catalog.page && SettingsHubService.busy && !SettingsHubService.ready

                        AnimatedSpinner {
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: Config.md3.primary
                            height: 30
                            running: visible
                            width: 30
                        }
                        Text {
                            color: Config.md3.on_surface_variant
                            font.family: Config.fontName
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            text: qsTr("Reading configuration…")
                        }
                    }
                    Connections {
                        function onNavigateRequested(page, section) {
                            root.switchSection(page, section);
                        }

                        ignoreUnknownSignals: true
                        target: pageLoader.status === Loader.Ready ? pageLoader.item : null
                    }
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.55 : 0.42)
            border.width: 1
            color: "transparent"
            radius: panel.radius
            visible: !root.maximized
            z: 90
        }
    }

    component HeaderWindowButton: Rectangle {
        id: winBtn

        property bool destructiveHover: false
        property string iconName: ""
        property string tooltipText: ""

        signal clicked

        Accessible.name: tooltipText
        Accessible.role: Accessible.Button
        Layout.alignment: Qt.AlignVCenter
        Layout.preferredHeight: 36
        Layout.preferredWidth: 36
        activeFocusOnTab: true
        color: {
            if (destructiveHover && (winMouse.containsMouse || winMouse.pressed))
                return Config.md3.error_container;
            if (winMouse.pressed)
                return Config.md3.surface_container_highest;
            if (winMouse.containsMouse)
                return Config.md3.surface_container_high;
            return "transparent";
        }
        radius: 10

        Behavior on color {
            Md3ColorAnimation {
                role: "state"
            }
        }

        Keys.onReturnPressed: event => {
            winBtn.clicked();
            event.accepted = true;
        }
        Keys.onSpacePressed: event => {
            winBtn.clicked();
            event.accepted = true;
        }

        Md3Icon {
            anchors.centerIn: parent
            color: (winBtn.destructiveHover && (winMouse.containsMouse || winMouse.pressed)) ? Config.md3.on_error_container : (winMouse.containsMouse ? Config.md3.on_surface : Config.md3.on_surface_variant)
            name: winBtn.iconName
            size: 20
        }
        MouseArea {
            id: winMouse

            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true

            onClicked: winBtn.clicked()
        }
        Md3ToolTip {
            text: winBtn.tooltipText
            visible: winMouse.containsMouse && text !== ""
            x: Math.round((winBtn.width - width) / 2)
            y: winBtn.height + Md3.spacing.xs
        }
    }
    component SectionLoader: Loader {
        id: slot

        required property int page

        active: root.visible && (root.pageLoader === slot || root.pendingLoader === slot)
        anchors.fill: parent
        asynchronous: true
        visible: root.pageLoader === slot && status === Loader.Ready

        onLoaded: {
            if (root.pendingLoader === slot)
                root.showPendingPage();
            if (slot === umbrielLoader) {
                const umbriel = item as Umbriel.UmbrielPage;
                umbriel.availableWidth = Qt.binding(() => pageFrame.width);
                umbriel.section = Qt.binding(() => root.umbrielSection);
            }
        }
    }
}
