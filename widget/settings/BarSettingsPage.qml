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
            "barHeight": heightField.text.trim() === "" ? Config.barHeight : Number(heightField.text),
            "barDensity": densityChoice.value,
            "barShowActiveClient": activeClientToggle.checked,
            "barShowMedia": mediaToggle.checked,
            "barShowWorkspaces": workspacesToggle.checked,
            "barShowRecording": recordingToggle.checked,
            "barShowSysTray": trayToggle.checked,
            "barShowMicrophone": microphoneToggle.checked,
            "barShowNetwork": networkToggle.checked,
            "barShowBluetooth": bluetoothToggle.checked,
            "barShowBattery": batteryToggle.checked,
            "barShowNotifications": notificationsToggle.checked,
            "barShowWeather": weatherToggle.checked,
            "barShowClock": clockToggle.checked
        };
    }
    function resetPage() {
        syncFields();
    }
    function syncFields() {
        var settings = SettingsHubService.quickshellSettings || ({});
        heightField.text = String(settings.barHeight ?? Config.barHeight);
        densityChoice.value = settings.barDensity || Config.barDensity;
        activeClientToggle.checked = settings.barShowActiveClient ?? Config.barShowActiveClient;
        mediaToggle.checked = settings.barShowMedia ?? Config.barShowMedia;
        workspacesToggle.checked = settings.barShowWorkspaces ?? Config.barShowWorkspaces;
        recordingToggle.checked = settings.barShowRecording ?? Config.barShowRecording;
        trayToggle.checked = settings.barShowSysTray ?? Config.barShowSysTray;
        microphoneToggle.checked = settings.barShowMicrophone ?? Config.barShowMicrophone;
        networkToggle.checked = settings.barShowNetwork ?? Config.barShowNetwork;
        bluetoothToggle.checked = settings.barShowBluetooth ?? Config.barShowBluetooth;
        batteryToggle.checked = settings.barShowBattery ?? Config.barShowBattery;
        notificationsToggle.checked = settings.barShowNotifications ?? Config.barShowNotifications;
        weatherToggle.checked = settings.barShowWeather ?? Config.barShowWeather;
        clockToggle.checked = settings.barShowClock ?? Config.barShowClock;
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

        SettingsExpressiveGroup {
            accentColor: Config.md3.secondary
            iconName: "view-grid-symbolic"
            note: qsTr("Global bar geometry. Responsive compression still applies on narrow outputs.")
            title: qsTr("Layout")

            SettingsControlRow {
                controlWidth: 160
                label: qsTr("Bar height (px)")
                note: qsTr("Allowed range: 40–72 px")

                SettingsTextField {
                    id: heightField

                    Layout.fillWidth: true
                    fieldHeight: 42
                    label: qsTr("Bar height (px)")
                    placeholder: "50"
                    showLabel: false

                    inputItem.validator: IntValidator {
                        bottom: 40
                        top: 72
                    }
                }
            }
            SettingsExpressiveTile {
                SettingsChoiceRow {
                    id: densityChoice

                    Layout.fillWidth: true
                    label: qsTr("Density")
                    note: qsTr("Adjusts spacing between bar modules")
                    options: [
                        {
                            "label": qsTr("Compact"),
                            "value": "compact"
                        },
                        {
                            "label": qsTr("Comfortable"),
                            "value": "comfortable"
                        },
                        {
                            "label": qsTr("Spacious"),
                            "value": "spacious"
                        }
                    ]
                }
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "focus-windows-symbolic"
            note: qsTr("Primary navigation and current workspace context")
            title: qsTr("Left and center")

            SettingsToggleTile {
                id: activeClientToggle

                label: qsTr("Active application")
                note: qsTr("Focused application name and title")
            }
            SettingsToggleTile {
                id: mediaToggle

                label: qsTr("Media")
                note: qsTr("Playback metadata and spectrum")
            }
            SettingsToggleTile {
                id: workspacesToggle

                label: qsTr("Workspaces")
                note: qsTr("Workspace strip in the center zone")
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.tertiary
            iconName: "emblem-system-symbolic"
            note: qsTr("Status modules are hidden without stopping their underlying services")
            title: qsTr("Status area")

            SettingsToggleTile {
                id: recordingToggle

                label: qsTr("Recording indicator")
            }
            SettingsToggleTile {
                id: trayToggle

                label: qsTr("System tray")
            }
            SettingsToggleTile {
                id: microphoneToggle

                label: qsTr("Microphone privacy")
            }
            SettingsToggleTile {
                id: networkToggle

                label: qsTr("Wi-Fi")
            }
            SettingsToggleTile {
                id: bluetoothToggle

                label: qsTr("Bluetooth")
            }
            SettingsToggleTile {
                id: batteryToggle

                label: qsTr("Battery")
            }
            SettingsToggleTile {
                id: notificationsToggle

                label: qsTr("Notifications")
            }
            SettingsToggleTile {
                id: weatherToggle

                label: qsTr("Weather")
                note: qsTr("Current condition and temperature")
            }
            SettingsToggleTile {
                id: clockToggle

                label: qsTr("Clock and date")
            }
        }
    }
}
