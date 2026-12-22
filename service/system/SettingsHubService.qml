pragma Singleton
import "../../"
import ".."
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root

    property string activeFilePickerRequestId: ""
    property var activeFilePickerTarget: null
    property bool busy: false
    readonly property string coreRunner: Config.sownteeshellDir + "/backend/rust/core-daemon/run-core-daemon"
    property bool editorSessionActive: false
    property string errorMessage: ""
    readonly property bool filePickerActive: activeFilePickerRequestId !== ""
    property QtObject filePickerDialog: QtObject {
        id: filePickerDialog

        readonly property bool running: root.filePickerActive

        function open(targetField, folder, folderOnly, filters) {
            if (running || PortalFilePickerService.active)
                return false;

            root.activeFilePickerTarget = targetField;
            root.activeFilePickerRequestId = PortalFilePickerService.nextRequestId("settings");
            var started = PortalFilePickerService.open(root.activeFilePickerRequestId, {
                "title": folderOnly ? qsTr("Select folder") : qsTr("Select file"),
                "currentFolder": folder || "",
                "directory": folderOnly === true,
                "filters": filters || []
            });
            if (!started) {
                root.activeFilePickerRequestId = "";
                root.activeFilePickerTarget = null;
            }
            return started;
        }
    }
    property var gtkSettings: ({
            "gtkTheme": "adw-gtk3-dark",
            "iconTheme": "WhiteSur",
            "cursorTheme": "Dark_Cursor",
            "cursorSize": 24,
            "fontName": "SF Pro Text 10.5",
            "qtStyle": "kvantum",
            "qtColorScheme": "matugen",
            "qtDialogs": "gtk3",
            "gtkThemes": [],
            "iconThemes": [],
            "cursorThemes": [],
            "qtStyles": [],
            "qtColorSchemes": [],
            "qtDialogOptions": []
        })
    property var pendingPayload: ({})
    property Connections portalFilePickerConnections: Connections {
        function onAccepted(requestId, paths, uris) {
            if (requestId !== root.activeFilePickerRequestId)
                return;
            var targetField = root.activeFilePickerTarget;
            root.activeFilePickerRequestId = "";
            root.activeFilePickerTarget = null;
            if (targetField && paths.length > 0)
                targetField.text = paths[0];
        }
        function onCanceled(requestId) {
            if (requestId !== root.activeFilePickerRequestId)
                return;
            root.activeFilePickerRequestId = "";
            root.activeFilePickerTarget = null;
        }
        function onFailed(requestId, message) {
            if (requestId !== root.activeFilePickerRequestId)
                return;
            root.activeFilePickerRequestId = "";
            root.activeFilePickerTarget = null;
            root.errorMessage = message;
        }

        target: PortalFilePickerService
    }
    property var quickshellSettings: ({
            "fontName": Config.fontName,
            "audioMaxVolume": Config.audioMaxVolume,
            "barDensity": Config.barDensity,
            "barHeight": Config.barHeight,
            "barShowActiveClient": Config.barShowActiveClient,
            "barShowBattery": Config.barShowBattery,
            "barShowBluetooth": Config.barShowBluetooth,
            "barShowClock": Config.barShowClock,
            "barShowMedia": Config.barShowMedia,
            "barShowMicrophone": Config.barShowMicrophone,
            "barShowNetwork": Config.barShowNetwork,
            "barShowNotifications": Config.barShowNotifications,
            "barShowRecording": Config.barShowRecording,
            "barShowSysTray": Config.barShowSysTray,
            "barShowWeather": Config.barShowWeather,
            "barShowWorkspaces": Config.barShowWorkspaces,
            "caffeineAutoDisableMinutes": Config.caffeineAutoDisableMinutes,
            "cavaEnabled": Config.cavaEnabled,
            "idleBatteryDisplayTimeout": Config.idleBatteryDisplayTimeout,
            "idleBatteryLockTimeout": Config.idleBatteryLockTimeout,
            "idleBatterySleepAction": Config.idleBatterySleepAction,
            "idleBatterySuspendTimeout": Config.idleBatterySuspendTimeout,
            "idleDimDuration": Config.idleDimDuration,
            "idleDimOpacity": Config.idleDimOpacity,
            "idleDisplayTimeout": Config.idleDisplayTimeout,
            "idleEnabled": Config.idleEnabled,
            "idleLockBeforeSleep": Config.idleLockBeforeSleep,
            "idleLockedDisplayTimeout": Config.idleLockedDisplayTimeout,
            "idleLockTimeout": Config.idleLockTimeout,
            "idleRespectInhibitors": Config.idleRespectInhibitors,
            "idleSeparatePowerProfiles": Config.idleSeparatePowerProfiles,
            "idleSleepAction": Config.idleSleepAction,
            "idleSuspendTimeout": Config.idleSuspendTimeout,
            "lockFaceMaxAttempts": Config.lockFaceMaxAttempts,
            "lockFaceRetryOnWake": Config.lockFaceRetryOnWake,
            "launcherCalculatorAngleMode": Config.launcherCalculatorAngleMode,
            "launcherCalculatorEnabled": Config.launcherCalculatorEnabled,
            "launcherCalculatorPrefix": Config.launcherCalculatorPrefix,
            "launcherClipboardAutoPaste": Config.launcherClipboardAutoPaste,
            "launcherClipboardEnabled": Config.launcherClipboardEnabled,
            "launcherClipboardPrefix": Config.launcherClipboardPrefix,
            "launcherEmojiEnabled": Config.launcherEmojiEnabled,
            "launcherEmojiPrefix": Config.launcherEmojiPrefix,
            "launcherFilesEnabled": Config.launcherFilesEnabled,
            "launcherFilesPrefix": Config.launcherFilesPrefix,
            "launcherFuzzySearch": Config.launcherFuzzySearch,
            "launcherGifEnabled": Config.launcherGifEnabled,
            "launcherGifPrefix": Config.launcherGifPrefix,
            "launcherKlipyApiKey": Config.launcherKlipyApiKey,
            "launcherMaxResults": Config.launcherMaxResults,
            "launcherStickerEnabled": Config.launcherStickerEnabled,
            "launcherStickerPrefix": Config.launcherStickerPrefix,
            "notificationBlockedApps": Config.notificationBlockedApps,
            "notificationCriticalTimeout": Config.notificationCriticalTimeout,
            "notificationDndEnd": Config.notificationDndEnd,
            "notificationDndScheduleEnabled": Config.notificationDndScheduleEnabled,
            "notificationDndStart": Config.notificationDndStart,
            "notificationHistoryExcludedApps": Config.notificationHistoryExcludedApps,
            "notificationHistoryLimit": Config.notificationHistoryLimit,
            "notificationLowTimeout": Config.notificationLowTimeout,
            "notificationLockscreenPrivacy": Config.notificationLockscreenPrivacy,
            "notificationMaxVisible": Config.notificationMaxVisible,
            "notificationNormalTimeout": Config.notificationNormalTimeout,
            "notificationPopupDuration": Config.notificationPopupDuration,
            "notificationPosition": Config.notificationPosition,
            "notificationShowInFullscreen": Config.notificationShowInFullscreen,
            "notificationShowOnLock": Config.notificationShowOnLock,
            "osdDuration": Config.osdDuration,
            "osdEnabled": Config.osdEnabled,
            "osdPosition": Config.osdPosition,
            "osdShowBrightness": Config.osdShowBrightness,
            "osdShowMicrophone": Config.osdShowMicrophone,
            "osdShowVolume": Config.osdShowVolume,
            "defaultAudioPlayer": Config.defaultAudioPlayer,
            "defaultBrowser": Config.defaultBrowser,
            "defaultDocumentViewer": Config.defaultDocumentViewer,
            "defaultEditor": Config.defaultEditor,
            "defaultFileManager": Config.defaultFileManager,
            "defaultImageViewer": Config.defaultImageViewer,
            "displayMainOutput": Config.displayMainOutput,
            "defaultTerminal": Config.defaultTerminal,
            "defaultVideoPlayer": Config.defaultVideoPlayer,
            "profileImagePath": Config.profileImagePath,
            "greeterDefaultSession": Config.greeterDefaultSession,
            "greeterRememberLastSession": Config.greeterRememberLastSession,
            "shellAnimationScale": Config.shellAnimationScale,
            "shellBlurBarEnabled": Config.shellBlurBarEnabled,
            "shellBlurBarOpacityDark": Config.shellBlurBarOpacityDark,
            "shellBlurBarOpacityLight": Config.shellBlurBarOpacityLight,
            "shellBlurControlLeftEnabled": Config.shellBlurControlLeftEnabled,
            "shellBlurControlRightEnabled": Config.shellBlurControlRightEnabled,
            "shellBlurDockEnabled": Config.shellBlurDockEnabled,
            "shellBlurLauncherEnabled": Config.shellBlurLauncherEnabled,
            "shellBlurNotificationEnabled": Config.shellBlurNotificationEnabled,
            "shellBlurOsdEnabled": Config.shellBlurOsdEnabled,
            "shellBlurPanelOpacityDark": Config.shellBlurPanelOpacityDark,
            "shellBlurPanelOpacityLight": Config.shellBlurPanelOpacityLight,
            "shellBlurSettingsEnabled": Config.shellBlurSettingsEnabled,
            "shellComponentShadowBlur": Config.shellComponentShadowBlur,
            "shellComponentShadowEnabled": Config.shellComponentShadowEnabled,
            "shellComponentShadowOffsetX": Config.shellComponentShadowOffsetX,
            "shellComponentShadowOffsetY": Config.shellComponentShadowOffsetY,
            "shellComponentShadowOpacity": Config.shellComponentShadowOpacity,
            "shellComponentShadowSpread": Config.shellComponentShadowSpread,
            "shellLowPowerMode": Config.shellLowPowerMode,
            "shellReducedMotion": Config.shellReducedMotion,
            "shellShadowBlur": Config.shellShadowBlur,
            "shellShadowEnabled": Config.shellShadowEnabled,
            "shellShadowOffsetX": Config.shellShadowOffsetX,
            "shellShadowOffsetY": Config.shellShadowOffsetY,
            "shellShadowOpacity": Config.shellShadowOpacity,
            "shellShadowSpread": Config.shellShadowSpread,
            "latLon": Config.latLon,
            "apiWeather": Config.apiWeather,
            "steamUsername": Config.steamUsername,
            "steamWebApiKey": Config.steamWebApiKey,
            "wallhavenUsername": Config.wallhavenUsername,
            "wallhavenApiKey": Config.wallhavenApiKey,
            "wallhavenShowNsfw": Config.wallhavenShowNsfw,
            "wallpaperWorkshopShowNsfw": Config.wallpaperWorkshopShowNsfw,
            "wallFolderPath": Config.wallFolderPath,
            "liveWallFolderPath": Config.liveWallFolderPath,
            "wallpaperBatteryFps": Config.wallpaperBatteryFps,
            "wallpaperEngineFps": Config.wallpaperEngineFps,
            "wallpaperPauseOnFullscreen": Config.wallpaperPauseOnFullscreen,
            "wallpaperPauseOnLock": Config.wallpaperPauseOnLock,
            "wallpaperScalingMode": Config.wallpaperScalingMode,
            "wallpaperTransitionDuration": Config.wallpaperTransitionDuration,
            "matugenEnabled": Config.matugenEnabled,
            "matugenAnimateColors": Config.matugenAnimateColors,
            "matugenTransitionDuration": Config.matugenTransitionDuration,
            "captureRecordingDirPath": Config.captureRecordingDirPath,
            "captureAutoCopyScreenshot": Config.captureAutoCopyScreenshot,
            "captureAutoCopyRecording": Config.captureAutoCopyRecording,
            "captureRecordingFps": Config.captureRecordingFps,
            "captureRecordingCodec": Config.captureRecordingCodec,
            "captureRecordingCountdown": Config.captureRecordingCountdown,
            "captureRecordingCursor": Config.captureRecordingCursor,
            "captureRecordingQuality": Config.captureRecordingQuality,
            "captureRecordingMicrophone": Config.captureRecordingMicrophone,
            "captureRecordingMicrophoneSource": Config.captureRecordingMicrophoneSource,
            "captureRecordingMode": Config.captureRecordingMode,
            "captureScreenshotAction": Config.captureScreenshotAction,
            "captureScreenshotFilenameTemplate": Config.captureScreenshotFilenameTemplate,
            "captureScreenshotFormat": Config.captureScreenshotFormat,
            "captureScreenshotQuality": Config.captureScreenshotQuality,
            "captureEditorTool": Config.captureEditorTool,
            "captureEditorColor": Config.captureEditorColor,
            "captureEditorWidth": Config.captureEditorWidth,
            "wallpaperEngineAssetsDirPath": Config.wallpaperEngineAssetsDirPath,
            "wallpaperEngineWorkshopDirPath": Config.wallpaperEngineWorkshopDirPath,
            "clock24h": Config.clock24h,
            "temperatureUnit": Config.temperatureUnit
        })
    property bool ready: false
    property Timer releaseEditorDataTimer: Timer {
        interval: 5000
        repeat: false

        onTriggered: {
            if (root.editorSessionActive)
                return;
            if (root.busy || root.snapshotProcess.running || root.saveProcess.running) {
                restart();
                return;
            }
            root.releaseEditorData();
        }
    }
    property Process saveProcess: Process {
        id: saveProcess

        property string operation: ""
        property string payloadJson: "{}"
        property bool timedOut: false

        command: [root.coreRunner, "request-stdin", root.methodForOperation(operation)]
        stdinEnabled: true

        stderr: StdioCollector {
            id: saveError
        }
        stdout: StdioCollector {
            id: saveOutput
        }

        onExited: (exitCode, exitStatus) => {
            saveWatchdog.stop();
            root.busy = false;
            if (timedOut) {
                timedOut = false;
                root.pendingPayload = {};
                root.setStatus(false, "Settings apply timed out after 30 seconds");
                return;
            }
            var response = null;
            try {
                response = JSON.parse(saveOutput.text);
            } catch (error) {
                response = {
                    "ok": false,
                    "message": saveError.text.trim() || "Settings helper returned invalid data"
                };
            }
            var success = exitCode === 0 && response.ok === true;
            root.setStatus(success, response.message || (success ? "Saved" : "Could not save settings"));
            if (success) {
                if (operation === "set-quickshell")
                    root.applyQuickshellRuntime(root.pendingPayload);
                root.refresh();
            }
            root.pendingPayload = {};
        }
        onStarted: {
            timedOut = false;
            saveWatchdog.restart();
            write(payloadJson + "\n");
            payloadJson = "{}";
        }
    }
    property Timer saveWatchdog: Timer {
        interval: 30000
        repeat: false

        onTriggered: {
            if (!saveProcess.running)
                return;
            saveProcess.timedOut = true;
            saveProcess.signal(15);
        }
    }
    property Process snapshotProcess: Process {
        id: snapshotProcess

        command: [root.coreRunner, "request-stdin", "settings.snapshot"]
        stdinEnabled: true

        stderr: StdioCollector {
            id: snapshotError
        }
        stdout: StdioCollector {
            id: snapshotOutput
        }

        onExited: (exitCode, exitStatus) => {
            snapshotWatchdog.stop();
            root.busy = false;
            if (exitCode !== 0) {
                root.setStatus(false, snapshotError.text.trim() || "Could not read settings");
                return;
            }
            try {
                var data = JSON.parse(snapshotOutput.text);
                root.applySnapshot(data);
                root.errorMessage = "";
                root.ready = true;
            } catch (error) {
                root.setStatus(false, "Invalid settings response: " + error);
            }
        }
        onStarted: {
            snapshotWatchdog.restart();
            write(JSON.stringify({
                "quickshellDir": Config.sownteeshellDir
            }) + "\n");
        }
    }
    property Timer snapshotWatchdog: Timer {
        interval: 10000
        repeat: false

        onTriggered: {
            if (!snapshotProcess.running)
                return;
            snapshotProcess.signal(15);
            root.busy = false;
            root.setStatus(false, "Reading settings timed out");
        }
    }
    property string statusMessage: ""
    property bool statusSuccess: true

    signal operationFinished(bool success, string message)

    function applyQuickshellRuntime(settings) {
        for (var key in settings) {
            if (Config[key] !== undefined)
                Config[key] = settings[key];
        }
    }
    function applySnapshot(data) {
        gtkSettings = data.gtk || gtkSettings;
        quickshellSettings = data.quickshell || quickshellSettings;
    }
    function beginEditorSession() {
        editorSessionActive = true;
        releaseEditorDataTimer.stop();
    }
    function endEditorSession() {
        if (!editorSessionActive && releaseEditorDataTimer.running)
            return;
        editorSessionActive = false;
        releaseEditorDataTimer.restart();
    }
    function methodForOperation(operation) {
        switch (operation) {
        case "set-quickshell":
            return "settings.quickshell.apply";
        case "set-gtk":
            return "settings.gtk.apply";
        case "set-general":
            return "settings.general.apply";
        default:
            return "";
        }
    }
    function openFile(path) {
        var target = String(path || "");
        Quickshell.execDetached(/^https?:\/\//i.test(target) ? DefaultAppsService.openUrl(target) : DefaultAppsService.fileCommand(target));
    }
    function refresh() {
        if (snapshotProcess.running || saveProcess.running)
            return;

        busy = true;
        snapshotProcess.running = true;
    }
    function releaseEditorData() {
        if (editorSessionActive)
            return;

        ready = false;
        statusMessage = "";
        errorMessage = "";
    }
    function save(operation, payload) {
        if (busy)
            return;

        pendingPayload = payload;
        saveProcess.payloadJson = JSON.stringify(Object.assign({}, payload, {
            "quickshellDir": Config.sownteeshellDir
        }));
        saveProcess.operation = operation;
        busy = true;
        Qt.callLater(function () {
            if (root.busy && !saveProcess.running)
                saveProcess.running = true;
        });
    }
    function saveGeneral(quickshellSettings, gtkSettings) {
        save("set-general", {
            "quickshell": quickshellSettings,
            "gtk": gtkSettings
        });
    }
    function saveGtk(settings) {
        save("set-gtk", settings);
    }
    function saveQuickshell(settings) {
        save("set-quickshell", settings);
    }
    function setStatus(success, message) {
        statusSuccess = success;
        statusMessage = message;
        errorMessage = success ? "" : message;
        operationFinished(success, message);
    }
}
