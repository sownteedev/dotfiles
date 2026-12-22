import "../../"
import "../../components"
import "../../service"
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property string baselineState: ""
    property string confirmCacheScope: ""
    readonly property bool headerActionEnabled: !SettingsHubService.busy
    readonly property string headerActionIcon: "document-save-symbolic"
    readonly property string headerActionText: SettingsHubService.busy ? qsTr("Saving…") : qsTr("Apply & save")
    readonly property bool headerActionVisible: true
    readonly property bool headerResetVisible: baselineState !== "" && JSON.stringify(currentState()) !== baselineState

    function currentState() {
        return {
            "shellReducedMotion": reducedMotionToggle.checked,
            "shellAnimationScale": animationScaleField.text.trim() === "" ? Config.shellAnimationScale : Number(animationScaleField.text),
            "shellLowPowerMode": lowPowerToggle.checked,
            "cavaEnabled": cavaToggle.checked,
            "osdEnabled": osdToggle.checked,
            "osdDuration": osdDurationField.text.trim() === "" ? Config.osdDuration : Number(osdDurationField.text),
            "osdPosition": osdPositionChoice.value,
            "osdShowVolume": volumeOsdToggle.checked,
            "osdShowMicrophone": microphoneOsdToggle.checked,
            "osdShowBrightness": brightnessOsdToggle.checked,
            "audioMaxVolume": (maxVolumeField.text.trim() === "" ? Math.round(Config.audioMaxVolume * 100) : Number(maxVolumeField.text)) / 100
        };
    }
    function resetPage() {
        confirmCacheScope = "";
        cacheConfirmTimer.stop();
        syncFields();
    }
    function syncFields() {
        var settings = SettingsHubService.quickshellSettings || ({});
        reducedMotionToggle.checked = settings.shellReducedMotion ?? Config.shellReducedMotion;
        animationScaleField.text = String(settings.shellAnimationScale ?? Config.shellAnimationScale);
        lowPowerToggle.checked = settings.shellLowPowerMode ?? Config.shellLowPowerMode;
        cavaToggle.checked = settings.cavaEnabled ?? Config.cavaEnabled;
        osdToggle.checked = settings.osdEnabled ?? Config.osdEnabled;
        osdDurationField.text = String(settings.osdDuration ?? Config.osdDuration);
        osdPositionChoice.value = settings.osdPosition || Config.osdPosition;
        volumeOsdToggle.checked = settings.osdShowVolume ?? Config.osdShowVolume;
        microphoneOsdToggle.checked = settings.osdShowMicrophone ?? Config.osdShowMicrophone;
        brightnessOsdToggle.checked = settings.osdShowBrightness ?? Config.osdShowBrightness;
        maxVolumeField.text = String(Math.round(Number(settings.audioMaxVolume ?? Config.audioMaxVolume) * 100));
        baselineState = JSON.stringify(currentState());
    }
    function triggerHeaderAction() {
        SettingsHubService.saveQuickshell(currentState());
    }

    Component.onCompleted: {
        syncFields();
        DiagnosticsService.refresh();
    }

    Timer {
        id: cacheConfirmTimer

        interval: 3500
        repeat: false

        onTriggered: root.confirmCacheScope = ""
    }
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
            iconName: "applications-system-symbolic"
            note: qsTr("Reduce rendering work without changing the visual hierarchy")
            title: qsTr("Motion and performance")

            SettingsControlRow {
                controlWidth: 160
                label: qsTr("Animation scale")
                note: qsTr("Multiplier from 0.0 to 2.0")

                SettingsTextField {
                    id: animationScaleField

                    Layout.fillWidth: true
                    fieldHeight: 42
                    label: qsTr("Animation scale")
                    placeholder: "1.0"
                    showLabel: false

                    inputItem.validator: DoubleValidator {
                        bottom: 0
                        decimals: 2
                        notation: DoubleValidator.StandardNotation
                        top: 2
                    }
                }
            }
            SettingsToggleTile {
                id: reducedMotionToggle

                label: qsTr("Reduce motion")
                note: qsTr("Prefer short fades over large movement")
            }
            SettingsToggleTile {
                id: lowPowerToggle

                label: qsTr("Low-power rendering")
                note: qsTr("Reduce decorative rendering work")
            }
            SettingsToggleTile {
                id: cavaToggle

                label: qsTr("Audio spectrum")
                note: qsTr("Cava visualization in media surfaces")
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "audio-volume-high-symbolic"
            note: qsTr("On-screen feedback and audio limits for hardware controls")
            title: qsTr("OSD and audio")

            SettingsControlRow {
                controlWidth: 160
                label: qsTr("Maximum volume (%)")
                note: qsTr("Upper volume limit (50–150%)")

                SettingsTextField {
                    id: maxVolumeField

                    Layout.fillWidth: true
                    fieldHeight: 42
                    label: qsTr("Maximum volume (%)")
                    placeholder: "100"
                    showLabel: false

                    inputItem.validator: IntValidator {
                        bottom: 50
                        top: 150
                    }
                }
            }
            SettingsToggleTile {
                id: osdToggle

                label: qsTr("Enable OSD")
                note: qsTr("Show feedback for volume, microphone and brightness")
            }
            SettingsControlRow {
                controlWidth: 160
                enabled: osdToggle.checked
                label: qsTr("OSD duration (ms)")
                note: qsTr("How long popups stay visible (500–10000 ms)")

                SettingsTextField {
                    id: osdDurationField

                    Layout.fillWidth: true
                    editable: osdToggle.checked
                    fieldHeight: 42
                    label: qsTr("Duration (ms)")
                    placeholder: "2000"
                    showLabel: false

                    inputItem.validator: IntValidator {
                        bottom: 500
                        top: 10000
                    }
                }
            }
            SettingsExpressiveTile {
                enabled: osdToggle.checked

                SettingsChoiceRow {
                    id: osdPositionChoice

                    Layout.fillWidth: true
                    enabled: osdToggle.checked
                    label: qsTr("OSD position")
                    options: [
                        {
                            "label": qsTr("Bottom"),
                            "value": "bottom"
                        },
                        {
                            "label": qsTr("Top"),
                            "value": "top"
                        }
                    ]
                }
            }
            SettingsToggleTile {
                id: volumeOsdToggle

                enabled: osdToggle.checked
                label: qsTr("Volume OSD")
            }
            SettingsToggleTile {
                id: microphoneOsdToggle

                enabled: osdToggle.checked
                label: qsTr("Microphone OSD")
            }
            SettingsToggleTile {
                id: brightnessOsdToggle

                enabled: osdToggle.checked
                label: qsTr("Brightness OSD")
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.tertiary
            iconName: "system-run-symbolic"
            note: DiagnosticsService.busy ? qsTr("Checking the local system…") : qsTr("Required tools should be available; optional tools only affect their matching feature")
            title: qsTr("Dependencies")

            SettingsExpressiveTile {
                Flow {
                    Layout.fillWidth: true
                    spacing: 8

                    Repeater {
                        model: DiagnosticsService.dependencies

                        delegate: Rectangle {
                            id: dependencyBadge

                            readonly property color badgeColor: modelData.available ? Config.md3.primary : modelData.required ? Config.md3.error : Config.md3.tertiary
                            required property var modelData

                            border.color: Config.alpha(badgeColor, 0.34)
                            border.width: 1
                            color: Config.alpha(badgeColor, Config.lightTheme ? 0.12 : 0.14)
                            height: 32
                            radius: Md3.shape.full
                            width: dependencyText.implicitWidth + 22

                            Text {
                                id: dependencyText

                                anchors.centerIn: parent
                                color: dependencyBadge.badgeColor
                                font.family: Config.fontName
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                text: (dependencyBadge.modelData.available ? "✓ " : "! ") + dependencyBadge.modelData.name + (dependencyBadge.modelData.status ? " · " + dependencyBadge.modelData.status : "")
                            }
                        }
                    }
                }
                SettingsActionButton {
                    Layout.topMargin: 4
                    enabled: !DiagnosticsService.busy
                    iconName: "view-refresh-symbolic"
                    spinning: DiagnosticsService.busy
                    text: DiagnosticsService.busy ? qsTr("Checking…") : qsTr("Refresh diagnostics")
                    tonal: true

                    onClicked: DiagnosticsService.refresh()
                }
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.error
            iconName: "user-trash-symbolic"
            note: qsTr("Only generated previews and backdrops are removed; downloaded wallpapers stay installed")
            title: qsTr("Cache")

            Repeater {
                model: DiagnosticsService.caches

                delegate: SettingsExpressiveTile {
                    id: cacheRow

                    required property var modelData

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12

                        SettingsLabelBlock {
                            Layout.fillWidth: true
                            emphasized: true
                            headline: cacheRow.modelData.label || cacheRow.modelData.scope
                            supportingMaximumLineCount: 1
                            supportingText: DiagnosticsService.formatBytes(cacheRow.modelData.bytes) + "  ·  " + cacheRow.modelData.path
                        }
                        SettingsActionButton {
                            Layout.preferredHeight: 38
                            destructive: root.confirmCacheScope === cacheRow.modelData.scope
                            enabled: !DiagnosticsService.busy
                            iconName: root.confirmCacheScope === cacheRow.modelData.scope ? "dialog-warning-symbolic" : "user-trash-symbolic"
                            text: root.confirmCacheScope === cacheRow.modelData.scope ? qsTr("Confirm clear") : qsTr("Clear")
                            tonal: root.confirmCacheScope !== cacheRow.modelData.scope

                            onClicked: {
                                if (root.confirmCacheScope !== cacheRow.modelData.scope) {
                                    root.confirmCacheScope = cacheRow.modelData.scope;
                                    cacheConfirmTimer.restart();
                                    return;
                                }
                                cacheConfirmTimer.stop();
                                root.confirmCacheScope = "";
                                DiagnosticsService.clearCache(cacheRow.modelData.scope);
                            }
                        }
                    }
                }
            }
        }
    }
}
