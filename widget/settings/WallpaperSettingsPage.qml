import "../../"
import "../../components"
import "../../service"
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property string baselineState: ""
    readonly property bool headerActionEnabled: !SettingsHubService.busy
    readonly property string headerActionIcon: "document-save-symbolic"
    readonly property string headerActionText: SettingsHubService.busy ? qsTr("Saving…") : qsTr("Apply & save")
    readonly property bool headerActionVisible: true
    readonly property bool headerResetVisible: baselineState !== "" && JSON.stringify(currentState()) !== baselineState

    function currentState() {
        return {
            "wallFolderPath": wallFolderField.text,
            "liveWallFolderPath": liveWallFolderField.text,
            "wallpaperBatteryFps": batteryFpsField.text.trim() === "" ? Config.wallpaperBatteryFps : Number(batteryFpsField.text),
            "wallpaperEngineFps": engineFpsField.text.trim() === "" ? Config.wallpaperEngineFps : Number(engineFpsField.text),
            "wallpaperPauseOnFullscreen": pauseFullscreenToggle.checked,
            "wallpaperPauseOnLock": pauseLockToggle.checked,
            "wallpaperScalingMode": wallpaperScalingChoice.value,
            "wallpaperTransitionDuration": wallpaperTransitionField.text.trim() === "" ? Config.wallpaperTransitionDuration : Number(wallpaperTransitionField.text),
            "matugenEnabled": matugenToggle.checked,
            "matugenAnimateColors": matugenAnimationToggle.checked,
            "matugenTransitionDuration": matugenTransitionField.text.trim() === "" ? Config.matugenTransitionDuration : Number(matugenTransitionField.text)
        };
    }
    function resetPage() {
        syncFields();
    }
    function syncFields() {
        var settings = SettingsHubService.quickshellSettings || ({});
        wallFolderField.text = settings.wallFolderPath || Config.wallFolderPath;
        liveWallFolderField.text = settings.liveWallFolderPath || Config.liveWallFolderPath;
        batteryFpsField.text = String(settings.wallpaperBatteryFps ?? Config.wallpaperBatteryFps);
        engineFpsField.text = String(settings.wallpaperEngineFps ?? Config.wallpaperEngineFps);
        pauseFullscreenToggle.checked = settings.wallpaperPauseOnFullscreen ?? Config.wallpaperPauseOnFullscreen;
        pauseLockToggle.checked = settings.wallpaperPauseOnLock ?? Config.wallpaperPauseOnLock;
        wallpaperScalingChoice.value = settings.wallpaperScalingMode || Config.wallpaperScalingMode;
        wallpaperTransitionField.text = String(settings.wallpaperTransitionDuration ?? Config.wallpaperTransitionDuration);
        matugenToggle.checked = settings.matugenEnabled ?? Config.matugenEnabled;
        matugenAnimationToggle.checked = settings.matugenAnimateColors ?? Config.matugenAnimateColors;
        matugenTransitionField.text = String(settings.matugenTransitionDuration ?? Config.matugenTransitionDuration);
        baselineState = JSON.stringify(currentState());
    }
    function triggerHeaderAction() {
        SettingsHubService.saveQuickshell(currentState());
    }

    Component.onCompleted: syncFields()

    Connections {
        function onQuickshellSettingsChanged() {
            root.syncFields();
        }

        target: SettingsHubService
    }
    SettingsPageContent {
        id: pageContent

        anchors.fill: parent
        scrollBarColor: Config.md3.tertiary

        SettingsExpressiveGroup {
            accentColor: Config.md3.tertiary
            iconName: "preferences-desktop-wallpaper-symbolic"
            note: qsTr("Folders scanned by the static and live wallpaper selectors")
            title: qsTr("Wallpaper library")

            SettingsExpressiveTile {
                GridLayout {
                    Layout.fillWidth: true
                    columnSpacing: 14
                    columns: width >= 580 ? 2 : 1
                    rowSpacing: 12
                    uniformCellWidths: true

                    SettingsTextField {
                        id: wallFolderField

                        Layout.fillWidth: true
                        actionIcon: "folder-open-symbolic"
                        label: qsTr("Image folder")
                        placeholder: "~/Dotfiles/dotf/.walls"

                        onActionClicked: SettingsHubService.filePickerDialog.open(wallFolderField, "file://" + Config.expandHomePath("~"), true)
                    }
                    SettingsTextField {
                        id: liveWallFolderField

                        Layout.fillWidth: true
                        actionIcon: "folder-open-symbolic"
                        label: qsTr("Video folder")
                        placeholder: "~/Dotfiles/dotf/.walls/live"

                        onActionClicked: SettingsHubService.filePickerDialog.open(liveWallFolderField, "file://" + Config.expandHomePath("~"), true)
                    }
                }
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.tertiary
            iconName: "media-playback-start-symbolic"
            note: qsTr("Playback policy and transition timing")
            title: qsTr("Playback")

            SettingsExpressiveTile {
                SettingsChoiceRow {
                    id: wallpaperScalingChoice

                    Layout.fillWidth: true
                    label: qsTr("Scaling mode")
                    note: qsTr("Choose whether wallpapers crop, preserve their full aspect ratio, or stretch to the screen")
                    options: [
                        {
                            "label": qsTr("Fill"),
                            "value": "fill"
                        },
                        {
                            "label": qsTr("Fit"),
                            "value": "fit"
                        },
                        {
                            "label": qsTr("Stretch"),
                            "value": "stretch"
                        }
                    ]
                }
            }
            SettingsExpressiveTile {
                GridLayout {
                    Layout.fillWidth: true
                    columnSpacing: 12
                    columns: width >= 620 ? 3 : 1
                    rowSpacing: 12
                    uniformCellWidths: true

                    SettingsTextField {
                        id: batteryFpsField

                        Layout.fillWidth: true
                        label: qsTr("Engine battery FPS")
                        placeholder: "20"

                        inputItem.validator: IntValidator {
                            bottom: 5
                            top: 60
                        }
                    }
                    SettingsTextField {
                        id: engineFpsField

                        Layout.fillWidth: true
                        label: qsTr("Engine FPS")
                        placeholder: "30"

                        inputItem.validator: IntValidator {
                            bottom: 5
                            top: 165
                        }
                    }
                    SettingsTextField {
                        id: wallpaperTransitionField

                        Layout.fillWidth: true
                        label: qsTr("Transition (ms)")
                        placeholder: "360"

                        inputItem.validator: IntValidator {
                            bottom: 0
                            top: 2000
                        }
                    }
                }
            }
            SettingsToggleRow {
                id: pauseFullscreenToggle

                label: qsTr("Pause while fullscreen")
                note: qsTr("Stops live wallpaper decoding behind a fullscreen window")

                onToggled: value => checked = value
            }
            SettingsToggleRow {
                id: pauseLockToggle

                label: qsTr("Pause while locked")
                note: qsTr("Resumes automatically after the lock screen closes")

                onToggled: value => checked = value
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "color-select-symbolic"
            note: qsTr("Generate the shell and application palette from the selected wallpaper")
            title: qsTr("Matugen dynamic colors")

            SettingsToggleRow {
                id: matugenToggle

                label: qsTr("Generate dynamic colors")
                note: qsTr("Disabling this keeps the current palette when wallpaper changes")

                onToggled: value => checked = value
            }
            SettingsToggleRow {
                id: matugenAnimationToggle

                enabled: matugenToggle.checked
                label: qsTr("Animate shell colors")
                note: qsTr("Blend smoothly between the old and new palette")

                onToggled: value => checked = value
            }
            SettingsControlRow {
                controlWidth: 160
                enabled: matugenToggle.checked && matugenAnimationToggle.checked
                label: qsTr("Color transition (ms)")
                note: qsTr("Blend duration in milliseconds (0–2000)")

                SettingsTextField {
                    id: matugenTransitionField

                    Layout.fillWidth: true
                    editable: matugenToggle.checked && matugenAnimationToggle.checked
                    fieldHeight: 42
                    label: qsTr("Color transition (ms)")
                    placeholder: "300"
                    showLabel: false

                    inputItem.validator: IntValidator {
                        bottom: 0
                        top: 2000
                    }
                }
            }
        }
    }
}
