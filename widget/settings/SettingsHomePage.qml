import "../../"
import "../../components"
import "../../service"
import "umbriel" as Umbriel
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    readonly property var groups: [
        {
            "color": Config.md3.primary,
            "icon": "preferences-desktop-theme-symbolic",
            "items": [
                {
                    "icon": "view-grid-symbolic",
                    "page": 1,
                    "section": 1,
                    "subtitle": qsTr("Layout, density and visible modules"),
                    "title": qsTr("Bar & Panels")
                },
                {
                    "icon": "system-search-symbolic",
                    "page": 1,
                    "section": 2,
                    "subtitle": qsTr("Search, providers, clipboard and prefixes"),
                    "title": qsTr("Launcher")
                },
                {
                    "icon": "preferences-system-notifications-symbolic",
                    "page": 1,
                    "section": 3,
                    "subtitle": qsTr("Popups, timeouts, history and Do Not Disturb"),
                    "title": qsTr("Notifications")
                },
                {
                    "icon": "preferences-desktop-wallpaper-symbolic",
                    "page": 1,
                    "section": 4,
                    "subtitle": qsTr("Static and live folders, playback and Matugen"),
                    "title": qsTr("Wallpaper")
                }
            ],
            "note": qsTr("Your shell, your way"),
            "title": qsTr("Personalization")
        },
        {
            "color": Config.md3.secondary,
            "icon": "applications-engineering-symbolic",
            "items": [
                {
                    "icon": "camera-photo-symbolic",
                    "page": 1,
                    "section": 5,
                    "subtitle": qsTr("Screenshots, editor and recording"),
                    "title": qsTr("Capture")
                },
                {
                    "icon": "network-workgroup-symbolic",
                    "page": 1,
                    "section": 6,
                    "subtitle": qsTr("Weather, KLIPY, Steam and Wallhaven"),
                    "title": qsTr("Integrations")
                },
                {
                    "icon": "system-run-symbolic",
                    "page": 1,
                    "section": 7,
                    "subtitle": qsTr("Autostart entries and systemd services"),
                    "title": qsTr("Startup & Services")
                },
                {
                    "icon": "applications-engineering-symbolic",
                    "page": 1,
                    "section": 8,
                    "subtitle": qsTr("Motion, OSD, dependencies and cache"),
                    "title": qsTr("Advanced")
                }
            ],
            "note": qsTr("Workflow, tools and diagnostics"),
            "title": qsTr("System & Tools")
        },
        {
            "color": Config.md3.secondary,
            "icon": "preferences-desktop-display-symbolic",
            "items": catalog.links.filter(item => ["appearance", "layout", "input", "advanced"].includes(item.key)),
            "note": qsTr("Window manager and compositor"),
            "title": "Umbriel"
        },
        {
            "color": Config.md3.tertiary,
            "icon": "system-lock-screen-symbolic",
            "items": [
                {
                    "icon": "avatar-default-symbolic",
                    "page": 2,
                    "section": 0,
                    "subtitle": qsTr("Face authentication, camera and greeter"),
                    "title": qsTr("Lock & Face")
                },
                {
                    "icon": "power-profile-balanced-symbolic",
                    "page": 2,
                    "section": 1,
                    "subtitle": qsTr("Idle timeouts, dimming, sleep and Caffeine"),
                    "title": qsTr("Idle & Power")
                }
            ],
            "note": qsTr("Lock screen and power behavior"),
            "title": qsTr("Security & Power")
        }
    ]
    readonly property bool headerActionVisible: false
    readonly property bool headerResetVisible: false
    readonly property string previewPath: WallpaperService.currentMode === "video" ? (WallpaperService.lastVideoFrame || WallpaperService.fallbackVideoThumbnail) : WallpaperService.displayWallpaper
    readonly property url previewSource: previewPath === "" ? "" : previewPath.startsWith("/") ? "file://" + previewPath.split("/").map(encodeURIComponent).join("/") : previewPath

    signal navigateRequested(int page, int section)

    Umbriel.Sections {
        id: catalog
    }
    SettingsPageContent {
        id: pageContent

        anchors.fill: parent
        pageSpacing: 24

        // MD3 Expressive Hero Appearance Card
        Rectangle {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.42 : 0.28)
            border.width: 1
            color: Config.md3.surface_container_low
            implicitHeight: appearanceContent.implicitHeight + 40
            radius: 22

            GridLayout {
                id: appearanceContent

                readonly property bool stacked: width < 640

                anchors.fill: parent
                anchors.margins: 20
                columnSpacing: 24
                columns: stacked ? 1 : 2
                rowSpacing: 16

                Rectangle {
                    id: preview

                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredHeight: appearanceContent.stacked ? Math.min(200, width * 9 / 16) : 196
                    Layout.preferredWidth: 340
                    border.color: Config.alpha(Config.md3.outline_variant, 0.35)
                    border.width: 1
                    clip: true
                    color: Config.md3.surface_container_high
                    radius: 16

                    Image {
                        id: wallpaperImage

                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        source: root.previewSource
                        sourceSize: Qt.size(680, 392)
                        visible: status === Image.Ready
                    }
                    Md3Icon {
                        anchors.centerIn: parent
                        color: Config.md3.on_surface_variant
                        name: "preferences-desktop-wallpaper-symbolic"
                        size: 40
                        visible: wallpaperImage.status !== Image.Ready
                    }
                }
                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredWidth: 360
                    spacing: 14

                    SettingsLabelBlock {
                        Layout.fillWidth: true
                        emphasized: true
                        headline: qsTr("A desktop that's yours")
                        headlineRole: "headlineSmall"
                        supportingText: qsTr("Personalize your wallpaper, dynamic Material You colors, and shell appearance.")
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        Rectangle {
                            Layout.preferredHeight: 28
                            Layout.preferredWidth: modeChipRow.implicitWidth + 20
                            color: Config.md3.secondary_container
                            radius: Md3.shape.full

                            Row {
                                id: modeChipRow

                                anchors.centerIn: parent
                                spacing: 6

                                Md3Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: Config.md3.on_secondary_container
                                    name: Config.lightTheme ? "weather-clear-symbolic" : "dark-mode-symbolic"
                                    size: 16
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: Config.md3.on_secondary_container
                                    font.family: Config.fontName
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    text: Config.lightTheme ? qsTr("Light") : qsTr("Dark")
                                }
                            }
                        }
                        Row {
                            Accessible.name: qsTr("Current theme colors")
                            Accessible.role: Accessible.StaticText
                            spacing: 6

                            Repeater {
                                model: [Config.md3.primary, Config.md3.secondary, Config.md3.tertiary, Config.md3.primary_container, Config.md3.secondary_container]

                                Rectangle {
                                    required property color modelData

                                    Accessible.ignored: true
                                    border.color: Config.alpha(Config.md3.on_surface, 0.14)
                                    border.width: 1
                                    color: modelData
                                    height: 22
                                    radius: 11
                                    width: 22
                                }
                            }
                        }
                    }
                    Flow {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 10

                        SettingsActionButton {
                            iconName: "preferences-desktop-theme-symbolic"
                            primary: true
                            text: qsTr("General")

                            onClicked: root.navigateRequested(1, 0)
                        }
                        SettingsActionButton {
                            iconName: "preferences-desktop-wallpaper-symbolic"
                            text: qsTr("Wallpaper")
                            tonal: true

                            onClicked: root.navigateRequested(1, 4)
                        }
                    }
                }
            }
        }

        // MD3 Expressive Quick-Link Groups
        GridLayout {
            id: sections

            Layout.fillWidth: true
            Layout.minimumWidth: 0
            columnSpacing: 20
            columns: width >= 700 ? 2 : 1
            rowSpacing: 22
            uniformCellWidths: true

            Repeater {
                model: root.groups

                SettingsExpressiveGroup {
                    id: sectionGroup

                    required property var modelData

                    accentColor: sectionGroup.modelData.color
                    iconName: sectionGroup.modelData.icon
                    note: sectionGroup.modelData.note
                    title: sectionGroup.modelData.title

                    Repeater {
                        model: sectionGroup.modelData.items

                        SettingsExpressiveTile {
                            id: quickTile

                            required property var modelData

                            contentMarginHorizontal: 14
                            contentMarginVertical: 12
                            hovered: tileMouse.containsMouse
                            interactive: true
                            pressed: tileMouse.pressed

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12

                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 40
                                    Layout.preferredWidth: 40
                                    color: Config.alpha(sectionGroup.accentColor, Config.lightTheme ? 0.14 : 0.16)
                                    radius: Md3.shape.medium

                                    Md3Icon {
                                        anchors.centerIn: parent
                                        color: sectionGroup.accentColor
                                        filled: true
                                        name: quickTile.modelData.icon
                                        size: 22
                                    }
                                }
                                SettingsLabelBlock {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.fillWidth: true
                                    emphasized: true
                                    headline: quickTile.modelData.title
                                    headlineSize: 14
                                    supportingMaximumLineCount: 1
                                    supportingText: quickTile.modelData.subtitle
                                }
                                Md3Icon {
                                    Layout.alignment: Qt.AlignVCenter
                                    color: tileMouse.containsMouse ? sectionGroup.accentColor : Config.md3.on_surface_variant
                                    name: "chevron_right"
                                    size: 20
                                }
                            }
                            MouseArea {
                                id: tileMouse

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true
                                parent: quickTile

                                onClicked: root.navigateRequested(quickTile.modelData.page, quickTile.modelData.section)
                            }
                        }
                    }
                }
            }
        }
    }
}
