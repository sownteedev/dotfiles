pragma ComponentBehavior: Bound
import "../../"
import "../../components"
import "../../service"
import "umbriel" as Umbriel
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root

    property string baselineState: ""
    property bool capturePopupOpen: false
    property bool capturePopupOpenAbove: false
    property real capturePopupRightMargin: 12
    property string capturePopupTarget: ""
    property real capturePopupY: 0
    readonly property var dotfilePaths: screenshotRows.map(row => "screenshot." + row.key).filter(path => UmbrielService.canApplyToDotfiles(path))
    property string editorDefaultTool: "pen"
    readonly property var editorToolOptions: [
        {
            "label": qsTr("Select and move"),
            "value": "select"
        },
        {
            "label": qsTr("Pen"),
            "value": "pen"
        },
        {
            "label": qsTr("Highlighter"),
            "value": "highlight"
        },
        {
            "label": qsTr("Line"),
            "value": "line"
        },
        {
            "label": qsTr("Arrow"),
            "value": "arrow"
        },
        {
            "label": qsTr("Rectangle"),
            "value": "rectangle"
        },
        {
            "label": qsTr("Ellipse"),
            "value": "ellipse"
        },
        {
            "label": qsTr("Blur"),
            "value": "blur"
        },
        {
            "label": qsTr("Pixelate"),
            "value": "pixelate"
        },
        {
            "label": qsTr("Text"),
            "value": "text"
        },
        {
            "label": qsTr("Number marker"),
            "value": "number"
        },
        {
            "label": qsTr("Zoom callout"),
            "value": "callout"
        },
        {
            "label": qsTr("Magnifier"),
            "value": "loupe"
        },
        {
            "label": qsTr("Crop"),
            "value": "crop"
        },
        {
            "label": qsTr("OCR"),
            "value": "ocr"
        },
        {
            "label": qsTr("Eraser"),
            "value": "eraser"
        }
    ]
    readonly property bool headerActionEnabled: !SettingsHubService.busy
    readonly property string headerActionIcon: "document-save-symbolic"
    readonly property string headerActionText: SettingsHubService.busy ? qsTr("Saving…") : qsTr("Save changes")
    readonly property bool headerActionVisible: headerResetVisible
    readonly property bool headerResetVisible: baselineState !== "" && JSON.stringify(currentState()) !== baselineState
    readonly property var recordingMicrophoneOptions: {
        var options = (CaptureService.recordingMicrophoneOptions || []).slice();
        var current = String(recordingMicrophoneSource || "default_input");
        var present = false;
        for (var i = 0; i < options.length; ++i) {
            if (String(options[i].value) === current) {
                present = true;
                break;
            }
        }
        if (!present)
            options.push({
                "label": qsTr("Unavailable device"),
                "value": current
            });

        return options;
    }
    property string recordingMicrophoneSource: "default_input"
    readonly property var screenshotOptions: [
        {
            key: "confirm_region",
            label: qsTr("Confirm selection before capture")
        },
        {
            key: "freeze_screen",
            label: qsTr("Freeze screen")
        },
        {
            key: "region_modifier",
            label: qsTr("Move and resize modifier")
        },
        {
            key: "region_border_width",
            label: qsTr("Selection border width")
        },
        {
            key: "region_dim_opacity",
            label: qsTr("Dim outside selection")
        },
        {
            key: "show_region_dimensions",
            label: qsTr("Show selection size in pixels")
        },
        {
            key: "show_region_hint",
            label: qsTr("Show selection shortcuts")
        },
        {
            key: "copy_to_clipboard",
            label: qsTr("Copy to clipboard")
        },
        {
            key: "save_to_file",
            label: qsTr("Save to file")
        },
        {
            key: "path",
            label: qsTr("PNG file path")
        }
    ]
    readonly property bool screenshotPopup: capturePopupTarget.startsWith("screenshot.")
    readonly property var screenshotRows: screenshotOptions.filter(row => UmbrielService.editablePaths.includes("screenshot." + row.key))

    function capturePopupOptions() {
        if (screenshotPopup)
            return (UmbrielService.schema[capturePopupTarget]?.values ?? []).map(value => ({
                        label: value,
                        value
                    }));
        return capturePopupTarget === "editor-tool" ? editorToolOptions : recordingMicrophoneOptions;
    }
    function capturePopupValue() {
        if (screenshotPopup)
            return UmbrielService.currentValue(capturePopupTarget);
        return capturePopupTarget === "editor-tool" ? editorDefaultTool : recordingMicrophoneSource;
    }
    function closeCapturePopup() {
        capturePopupOpen = false;
    }
    function currentState() {
        return {
            "captureRecordingDirPath": recordingDirField.text,
            "captureAutoCopyScreenshot": copyScreenshotToggle.checked,
            "captureAutoCopyRecording": copyRecordingToggle.checked,
            "captureRecordingFps": Number(recordingFpsField.text),
            "captureRecordingCodec": recordingCodecChoice.value,
            "captureRecordingCountdown": Number(recordingCountdownChoice.value),
            "captureRecordingCursor": recordingCursorToggle.checked,
            "captureRecordingQuality": recordingQualityChoice.value,
            "captureRecordingMicrophone": recordingMicrophoneToggle.checked,
            "captureRecordingMicrophoneSource": recordingMicrophoneSource,
            "captureRecordingMode": recordingModeChoice.value,
            "captureScreenshotAction": screenshotActionChoice.value,
            "captureScreenshotFilenameTemplate": screenshotFilenameField.text,
            "captureScreenshotFormat": screenshotFormatChoice.value,
            "captureScreenshotQuality": Number(screenshotQualityField.text),
            "captureEditorTool": editorDefaultTool
        };
    }
    function openCapturePopup(sourceItem, target) {
        if (!sourceItem)
            return;

        if (capturePopupOpen && capturePopupTarget === target) {
            closeCapturePopup();
            return;
        }
        if (target === "microphone")
            CaptureService.refreshRecordingMicrophones();

        capturePopupTarget = target;
        var position = sourceItem.mapToItem(root, 0, 0);
        var popupHeight = Math.min(height - 24, capturePopupOptions().length * 44 + 16);
        var belowY = position.y + sourceItem.height + 8;
        capturePopupOpenAbove = belowY + popupHeight > height;
        capturePopupY = capturePopupOpenAbove ? position.y - popupHeight - 8 : belowY;
        capturePopupRightMargin = Math.max(12, width - position.x - sourceItem.width);
        capturePopupOpen = true;
    }
    function optionLabel(options, value, fallback) {
        for (var i = 0; i < options.length; ++i) {
            if (String(options[i].value) === String(value))
                return String(options[i].label);
        }
        return fallback;
    }
    function resetPage() {
        syncFields();
    }
    function reviewDotfiles() {
        closeCapturePopup();
        review.present();
    }
    function selectCapturePopupItem(item) {
        if (!item)
            return;

        if (screenshotPopup) {
            if (item.value !== capturePopupValue())
                UmbrielService.save(capturePopupTarget, item.value);
        } else if (capturePopupTarget === "editor-tool")
            editorDefaultTool = String(item.value);
        else
            recordingMicrophoneSource = String(item.value);
        closeCapturePopup();
    }
    function syncFields() {
        closeCapturePopup();
        var settings = SettingsHubService.quickshellSettings || ({});
        recordingDirField.text = settings.captureRecordingDirPath || Config.captureRecordingDirPath;
        copyScreenshotToggle.checked = settings.captureAutoCopyScreenshot ?? Config.captureAutoCopyScreenshot;
        copyRecordingToggle.checked = settings.captureAutoCopyRecording ?? Config.captureAutoCopyRecording;
        recordingFpsField.text = String(settings.captureRecordingFps ?? Config.captureRecordingFps);
        recordingCodecChoice.value = settings.captureRecordingCodec || Config.captureRecordingCodec;
        recordingCountdownChoice.value = String(settings.captureRecordingCountdown ?? Config.captureRecordingCountdown);
        recordingCursorToggle.checked = settings.captureRecordingCursor ?? Config.captureRecordingCursor;
        recordingQualityChoice.value = settings.captureRecordingQuality || Config.captureRecordingQuality;
        recordingMicrophoneToggle.checked = settings.captureRecordingMicrophone ?? Config.captureRecordingMicrophone;
        recordingMicrophoneSource = settings.captureRecordingMicrophoneSource || Config.captureRecordingMicrophoneSource;
        recordingModeChoice.value = settings.captureRecordingMode || Config.captureRecordingMode;
        const action = settings.captureScreenshotAction || Config.captureScreenshotAction;
        screenshotActionChoice.value = action === "copy" || action === "save" ? "silent" : action;
        screenshotFilenameField.text = settings.captureScreenshotFilenameTemplate || Config.captureScreenshotFilenameTemplate;
        screenshotFormatChoice.value = settings.captureScreenshotFormat || Config.captureScreenshotFormat;
        screenshotQualityField.text = String(settings.captureScreenshotQuality ?? Config.captureScreenshotQuality);
        editorDefaultTool = settings.captureEditorTool || Config.captureEditorTool;
        baselineState = JSON.stringify(currentState());
    }
    function triggerHeaderAction() {
        closeCapturePopup();
        const settings = currentState();
        // Older Core versions still expose a separate screenshot folder and reject "silent".
        if (settings.captureScreenshotAction === "silent" && SettingsHubService.quickshellSettings?.captureScreenshotDirPath !== undefined)
            settings.captureScreenshotAction = "save";
        SettingsHubService.saveQuickshell(settings);
    }

    Component.onCompleted: {
        syncFields();
        UmbrielService.refresh(!UmbrielService.revision);
        CaptureService.refreshRecordingMicrophones();
    }

    Umbriel.DotfileReview {
        id: review

        canApply: root.headerActionEnabled && !UmbrielService.busy
        paths: root.dotfilePaths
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
        scrollBarColor: Config.md3.primary

        onMovementStarted: root.closeCapturePopup()

        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "camera-photo-symbolic"
            note: UmbrielService.connected && UmbrielService.schema["screenshot.region_modifier"] && !UmbrielService.values["screenshot.region_modifier"] ? qsTr("Sign out and back in to use the new region controls in Umbriel.") : qsTr("Umbriel · Changes apply immediately to Print shortcuts and Mod+Shift+S.")
            title: qsTr("Screenshots")

            SettingsControlRow {
                label: UmbrielService.busy ? qsTr("Reading Umbriel settings…") : qsTr("Screenshot settings unavailable")
                note: {
                    if (UmbrielService.error || UmbrielService.busy)
                        return UmbrielService.error;
                    if (!UmbrielService.overridesPath)
                        return qsTr("Start Umbriel with --overrides to edit these settings.");
                    return qsTr("Check that your Umbriel version supports screenshots.");
                }
                showDivider: false
                visible: !root.screenshotRows.length || !UmbrielService.writable || (UmbrielService.error !== "" && !UmbrielService.errorKey)

                SettingsActionButton {
                    enabled: !UmbrielService.busy
                    iconName: "view-refresh-symbolic"
                    text: qsTr("Retry")

                    onClicked: UmbrielService.refresh(true)
                }
            }
            Repeater {
                model: root.screenshotRows

                delegate: Umbriel.OptionRow {
                    required property var modelData

                    label: modelData.label
                    optionKey: "screenshot." + modelData.key

                    onSelectRequested: (anchor, path) => root.openCapturePopup(anchor, path)
                }
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.secondary
            iconName: "document-edit-symbolic"
            note: qsTr("Mod+Shift+S only · Silent skips the preview and editor.")
            title: qsTr("Screenshot Editor")

            SettingsExpressiveTile {
                SettingsChoiceRow {
                    id: screenshotActionChoice

                    Layout.fillWidth: true
                    label: qsTr("After capture")
                    options: [
                        {
                            "label": qsTr("Notification"),
                            "value": "notification"
                        },
                        {
                            "label": qsTr("Open editor"),
                            "value": "editor"
                        },
                        {
                            "label": qsTr("Silent"),
                            "value": "silent"
                        }
                    ]
                }
            }
            SettingsExpressiveTile {
                SettingsChoiceRow {
                    id: screenshotFormatChoice

                    Layout.fillWidth: true
                    label: qsTr("Edited image format")
                    note: qsTr("Original screenshots are always PNG")
                    options: [
                        {
                            "label": "PNG",
                            "value": "png"
                        },
                        {
                            "label": "JPEG",
                            "value": "jpeg"
                        },
                        {
                            "label": "WebP",
                            "value": "webp"
                        }
                    ]
                }
            }
            SettingsExpressiveTile {
                GridLayout {
                    Layout.fillWidth: true
                    columnSpacing: 12
                    columns: screenshotQualityField.visible && width >= 620 ? 2 : 1
                    rowSpacing: 10
                    uniformCellWidths: true

                    SettingsTextField {
                        id: screenshotFilenameField

                        Layout.fillWidth: true
                        label: qsTr("Edited filename · {date} and {time}")
                        placeholder: "{date}_{time}-edited"
                    }
                    SettingsTextField {
                        id: screenshotQualityField

                        Layout.fillWidth: true
                        label: qsTr("Image quality (1–100)")
                        placeholder: "90"
                        visible: screenshotFormatChoice.value !== "png"

                        inputItem.validator: IntValidator {
                            bottom: 1
                            top: 100
                        }
                    }
                }
            }
            SettingsSelectRow {
                accentColor: Config.md3.primary
                label: qsTr("Default editor tool")
                valueText: root.optionLabel(root.editorToolOptions, root.editorDefaultTool, qsTr("Pen"))

                onClicked: sourceItem => root.openCapturePopup(sourceItem, "editor-tool")
            }
            SettingsToggleRow {
                id: copyScreenshotToggle

                label: qsTr("Copy after editing")
                note: qsTr("Places the final exported image on the clipboard")

                onToggled: value => checked = value
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.secondary
            iconName: "media-record-symbolic"
            note: qsTr("Capture area, encoding and recording behavior")
            title: qsTr("Screen Recording")

            SettingsExpressiveTile {
                SettingsTextField {
                    id: recordingDirField

                    Layout.fillWidth: true
                    actionIcon: "folder-open-symbolic"
                    label: qsTr("Recording folder")
                    placeholder: "~/Videos"

                    onActionClicked: SettingsHubService.filePickerDialog.open(recordingDirField, "file://" + Config.expandHomePath("~"), true)
                }
            }
            SettingsExpressiveTile {
                GridLayout {
                    Layout.fillWidth: true
                    columnSpacing: 16
                    columns: width >= 620 ? 2 : 1
                    rowSpacing: 12
                    uniformCellWidths: true

                    SettingsChoiceRow {
                        id: recordingModeChoice

                        Layout.fillWidth: true
                        label: qsTr("Capture area")
                        options: [
                            {
                                "label": qsTr("Region"),
                                "value": "region"
                            },
                            {
                                "label": qsTr("Full screen"),
                                "value": "screen"
                            }
                        ]
                    }
                    SettingsChoiceRow {
                        id: recordingCountdownChoice

                        Layout.fillWidth: true
                        label: qsTr("Start delay")
                        options: [
                            {
                                "label": qsTr("Off"),
                                "value": "0"
                            },
                            {
                                "label": qsTr("3 s"),
                                "value": "3"
                            },
                            {
                                "label": qsTr("5 s"),
                                "value": "5"
                            },
                            {
                                "label": qsTr("10 s"),
                                "value": "10"
                            }
                        ]
                    }
                }
            }
            SettingsExpressiveTile {
                GridLayout {
                    Layout.fillWidth: true
                    columnSpacing: 14
                    columns: width >= 620 ? 2 : 1
                    rowSpacing: 12
                    uniformCellWidths: true

                    SettingsTextField {
                        id: recordingFpsField

                        Layout.fillWidth: true
                        label: qsTr("Frame rate (FPS)")
                        placeholder: "60"

                        inputItem.validator: IntValidator {
                            bottom: 5
                            top: 165
                        }
                    }
                    SettingsChoiceRow {
                        id: recordingCodecChoice

                        Layout.fillWidth: true
                        label: qsTr("Codec")
                        options: [
                            {
                                "label": "H.264",
                                "value": "h264"
                            },
                            {
                                "label": "HEVC",
                                "value": "hevc"
                            }
                        ]
                    }
                    SettingsChoiceRow {
                        id: recordingQualityChoice

                        Layout.columnSpan: width >= 620 ? 2 : 1
                        Layout.fillWidth: true
                        label: qsTr("Quality")
                        options: [
                            {
                                "label": qsTr("Medium"),
                                "value": "medium"
                            },
                            {
                                "label": qsTr("High"),
                                "value": "high"
                            },
                            {
                                "label": qsTr("Very high"),
                                "value": "very_high"
                            }
                        ]
                    }
                }
            }
            SettingsToggleRow {
                id: recordingCursorToggle

                label: qsTr("Capture cursor")
                note: qsTr("Show the pointer in the video")

                onToggled: value => checked = value
            }
            SettingsToggleRow {
                id: recordingMicrophoneToggle

                label: qsTr("Record microphone")
                note: qsTr("Mix voice with system audio")

                onToggled: value => checked = value
            }
            SettingsSelectRow {
                accentColor: Config.md3.secondary
                controlWidth: 260
                enabled: recordingMicrophoneToggle.checked
                label: qsTr("Microphone source")
                note: CaptureService.recordingMicrophoneQueryBusy ? qsTr("Refreshing available devices…") : qsTr("Select the input device used for your voice")
                valueText: root.optionLabel(root.recordingMicrophoneOptions, root.recordingMicrophoneSource, qsTr("Default microphone"))
                visible: recordingMicrophoneToggle.checked

                onClicked: sourceItem => root.openCapturePopup(sourceItem, "microphone")
            }
            SettingsToggleRow {
                id: copyRecordingToggle

                label: qsTr("Copy after stop")
                note: qsTr("Copy the recording as a file")

                onToggled: value => checked = value
            }
        }
    }
    SelectPopup {
        accentColor: Config.md3.primary
        anchors.fill: parent
        itemActive: item => {
            return item && String(item.value) === root.capturePopupValue();
        }
        model: root.capturePopupOptions()
        openAbove: root.capturePopupOpenAbove
        opened: root.capturePopupOpen
        popupWidth: 360
        popupY: root.capturePopupY
        rightMargin: root.capturePopupRightMargin
        rowHeight: 44
        shadowOpacity: 0.5
        surfaceColor: Config.appPopupSurface
        z: 30

        onDismissed: root.closeCapturePopup()
        onItemSelected: item => {
            return root.selectCapturePopupItem(item);
        }
    }
}
