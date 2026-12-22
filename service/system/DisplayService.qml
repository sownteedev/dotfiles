pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import ".."

QtObject {
    id: root

    readonly property var activeOutputs: outputs.filter(output => output.logical && output.logical.width > 0 && output.logical.height > 0)

    // Dark mode
    property string applyingDarkmodeMode: ""
    readonly property bool canConfirmChanges: displayConfirmationPending && !confirmationRequest.active && !displayModeApplying && (displayConfirmationKind !== "duplicate" || mirrorActive)
    readonly property bool canExtend: outputs.length > 1
    property Connections compositorOutputConnections: Connections {
        function onOutputsChanged() {
            root.outputHotplugRefresh.restart();
        }

        target: CompositorService
    }
    property Timer configApplyDebounce: Timer {
        interval: 70
        repeat: false

        onTriggered: root.startPendingConfigUpdate()
    }
    readonly property string configPath: Config.umbrielOutputConfig
    property CoreRequest configUpdater: CoreRequest {
        cancellable: false
        timeoutMs: 30000

        onFailed: message => root.displayUpdateFailed(message)
        onSucceeded: response => root.displayUpdateSucceeded(response)
    }
    property CoreRequest confirmationRequest: CoreRequest {
        cancellable: false
        timeoutMs: 30000

        onFailed: message => {
            root.displayModeError = message;
            root.clearDisplayConfirmation();
            root.delayedRefresh.restart();
        }
        onSucceeded: {
            const restoreMirror = root.displayConfirmationReverting && root.displayConfirmationPreviousMode === "duplicate";
            root.clearDisplayConfirmation();
            if (restoreMirror && root.hasMultipleOutputs)
                root.waitForMirrorOutputs();
            root.delayedRefresh.restart();
            DisplayHotplugService.refreshOutputs();
        }
    }
    readonly property string coreRunner: Config.sownteeshellDir + "/backend/rust/core-daemon/run-core-daemon"
    property Process darkmodeApply: Process {
        onExited: (exitCode, exitStatus) => {
            var completedMode = root.applyingDarkmodeMode;
            root.applyingDarkmodeMode = "";
            if (root.pendingDarkmodeMode !== "") {
                root.startPendingDarkmodeApply();
                return;
            }
            if (exitCode !== 0) {
                console.warn("[DisplayService] Failed to apply color mode:", exitCode);
                root.delayedRefresh.restart();
                return;
            }

            if (completedMode !== "")
                ThemeService.updateMode(completedMode, true);
        }
    }
    property bool darkmodeEnabled: false
    property Process darkmodeQuery: Process {
        command: ["sh", "-c", "gsettings get org.gnome.desktop.interface color-scheme"]

        stdout: StdioCollector {
            onStreamFinished: {
                ThemeService.syncSystemMode(text, ThemeService.modeResolved);
                root.darkmodeEnabled = ThemeService.colorMode === "dark";
            }
        }
    }
    property Timer delayedRefresh: Timer {
        interval: 400
        repeat: false

        onTriggered: root.refresh()
    }
    property int displayChangeRevision: 0
    property string displayConfirmationKind: ""
    property string displayConfirmationOutputs: ""
    property bool displayConfirmationPending: false
    property string displayConfirmationPreviousMode: ""
    property bool displayConfirmationReverting: false
    property int displayConfirmationSeconds: 0
    property Timer displayConfirmationTimer: Timer {
        interval: 1000
        repeat: true
        running: root.displayConfirmationPending

        onTriggered: {
            root.displayConfirmationSeconds = Math.max(0, root.displayConfirmationSeconds - 1);
            if (root.displayConfirmationSeconds === 0)
                root.revertDisplayChanges();
        }
    }
    property string displayConfirmationToken: ""
    readonly property string displayMode: mirrorRequested ? "duplicate" : detectDisplayMode()
    property bool displayModeApplying: false
    property string displayModeError: ""
    property CoreRequest displayModeExecutor: CoreRequest {
        cancellable: false
        timeoutMs: 30000

        onFailed: message => root.displayUpdateFailed(message)
        onSucceeded: response => root.displayUpdateSucceeded(response)
    }
    readonly property bool hasExternalOutput: externalOutputNames().length > 0
    readonly property bool hasInternalOutput: internalOutputNames().length > 0
    readonly property bool hasMultipleOutputs: outputs.length > 1
    property string internalHardwareId: ""
    property bool mirrorActive: false
    property Process mirrorAvailabilityQuery: Process {
        command: ["sh", "-c", "command -v wl-mirror >/dev/null 2>&1"]

        onExited: (exitCode, exitStatus) => {
            root.mirrorAvailable = exitCode === 0;
        }
    }
    property bool mirrorAvailable: false
    property string mirrorPendingMode: ""
    property string mirrorPendingOutput: ""
    property Process mirrorProcess: Process {
        stderr: StdioCollector {
            id: mirrorErrorOutput
        }
        stdout: SplitParser {
            onRead: target => {
                if (!root.mirrorRequested || root.mirrorRestartPending || !root.mirrorTargetNames.includes(target))
                    return;
                root.mirrorTargetNames = root.mirrorTargetNames.filter(name => name !== target);
                root.displayModeError = qsTr("Mirroring stopped on %1").arg(target);
                root.refreshOutputs();
            }
        }

        onExited: (exitCode, exitStatus) => {
            var requestedMode = root.mirrorPendingMode;
            var requestedOutput = root.mirrorPendingOutput;
            var restartRequested = root.mirrorRestartPending;
            root.mirrorActive = false;
            root.mirrorPendingMode = "";
            root.mirrorPendingOutput = "";
            root.mirrorRestartPending = false;

            if (restartRequested) {
                root.startMirror();
                return;
            }

            if (requestedMode !== "") {
                root.applyCompositorDisplayMode(requestedMode, requestedOutput);
                return;
            }

            root.displayModeApplying = false;
            if (root.mirrorRequested) {
                root.mirrorRequested = false;
                if (root.displayConfirmationKind === "duplicate")
                    root.revertDisplayChanges();
                if (exitCode !== 0) {
                    const details = mirrorErrorOutput.text.trim();
                    root.displayModeError = details.split("\n")[0] || "Could not start display mirroring";
                    console.warn("[DisplayService] Display mirror failed:", exitCode, details);
                }
            }
            root.delayedRefresh.restart();
        }
        onStarted: {
            root.mirrorActive = true;
            root.displayModeApplying = false;
            if (root.displayConfirmationKind === "duplicate" && !root.displayConfirmationPending)
                root.beginDisplayConfirmation();
        }
    }
    property Timer mirrorReadyTimeout: Timer {
        interval: 5000

        onTriggered: root.mirrorPreparationFailed(qsTr("Displays were not ready for Duplicate"))
    }
    property bool mirrorRequested: false
    property bool mirrorRestartPending: false
    readonly property string mirrorRunner: Config.sownteeshellDir + "/scripts/system/display-mirror.sh"
    property string mirrorScaling: "fit"
    property string mirrorSourceName: ""
    property var mirrorTargetNames: []
    property int nightlightAppliedTemperature: 4000
    property Timer nightlightApplyDelay: Timer {
        // Keep the visual thumb frame-perfect while capping compositor updates
        // to 20 Hz. wl-gammarelay-rs applies these updates without restarting.
        interval: 50
        repeat: false

        onTriggered: root.applyNightlightTemperature()
    }
    property int nightlightApplyingTemperature: -1
    property bool nightlightAvailable: false
    property FileView nightlightConfigFile: FileView {
        atomicWrites: true
        path: root.nightlightConfigPath
        printErrors: false
        watchChanges: false
    }
    readonly property string nightlightConfigPath: Config.cacheRoot + "/nightlight.conf"
    property bool nightlightControllerReady: false
    property bool nightlightControllerStarting: false

    // Night Light
    property bool nightlightEnabled: false
    property Process nightlightQuery: Process {
        command: ["sh", "-c", "saved=$(sed -n -e '/^[0-9][0-9]*$/p' -e 's/^temp-day=\\([0-9][0-9]*\\)$/\\1/p' '" + root.nightlightConfigPath + "' 2>/dev/null | head -n 1); " + "[ -n \"$saved\" ] || saved=4000; " + "if ! command -v wl-gammarelay-rs >/dev/null 2>&1; then printf 'unavailable:off:%s:stopped\\n' \"$saved\"; exit 0; fi; " + "current=$(busctl --user get-property rs.wl-gammarelay / rs.wl.gammarelay Temperature 2>/dev/null | awk '{print $2}'); " + "if [ -n \"$current\" ]; then " + "if [ \"$current\" -lt 6500 ]; then printf 'relay:on:%s:ready\\n' \"$current\"; else printf 'relay:off:%s:ready\\n' \"$saved\"; fi; " + "else printf 'relay:off:%s:stopped\\n' \"$saved\"; fi"]

        stdout: StdioCollector {
            onStreamFinished: {
                var cleaned = text.trim();
                if (cleaned === "")
                    return;
                var nightState = cleaned.split(":");
                root.nightlightAvailable = nightState[0] === "relay";
                root.nightlightControllerReady = root.nightlightAvailable && nightState.length > 3 && nightState[3] === "ready";
                root.nightlightEnabled = nightState.length > 1 && nightState[1] === "on";
                if (nightState.length > 2) {
                    var detectedTemperature = parseInt(nightState[2], 10);
                    if (!isNaN(detectedTemperature)) {
                        root.nightlightTemperature = detectedTemperature;
                        root.nightlightRequestedTemperature = detectedTemperature;
                        root.nightlightAppliedTemperature = detectedTemperature;
                    }
                }
            }
        }
    }
    property int nightlightRequestedTemperature: 4000
    property Process nightlightSetter: Process {
        onExited: (exitCode, exitStatus) => {
            var completedTemperature = root.nightlightApplyingTemperature;
            if (exitCode === 0) {
                root.nightlightAppliedTemperature = completedTemperature;
                if (root.nightlightControllerStarting)
                    root.nightlightControllerReady = true;
            } else {
                root.nightlightControllerReady = false;
                console.warn("[DisplayService] Night Light update failed:", exitCode);
            }
            root.nightlightApplyingTemperature = -1;
            root.nightlightControllerStarting = false;
            if (exitCode === 0 && root.nightlightEnabled && root.nightlightRequestedTemperature !== root.nightlightAppliedTemperature && !root.nightlightApplyDelay.running)
                root.nightlightApplyDelay.start();
        }
    }
    property int nightlightTemperature: 4000
    property Process nightlightToggleProcess: Process {
    }
    property CoreRequest optionsQuery: CoreRequest {
        cancellable: false
        timeoutMs: 10000

        onFailed: message => console.warn("[DisplayService] Failed to read output options:", message)
        onSucceeded: response => root.outputOptions = response || ({})
    }
    property var outputHardwareIds: ({})
    property Connections outputHotplugConnections: Connections {
        function onScreensChanged() {
            root.outputHotplugRefresh.restart();
        }

        target: Quickshell
    }
    property Timer outputHotplugRefresh: Timer {
        interval: 250
        repeat: false

        onTriggered: {
            root.refreshOutputs();
            root.refreshOptions();
        }
    }
    property bool outputInventoryReady: false
    property var outputOptions: ({})
    property var outputs: []
    property CoreRequest outputsQuery: CoreRequest {
        property string lastQueryError: ""

        function finishRefresh() {
            if (root.outputsRefreshPending) {
                root.outputsRefreshPending = false;
                Qt.callLater(root.refreshOutputs);
            }
        }

        cancellable: false
        timeoutMs: 10000

        onFailed: message => {
            lastQueryError = message;
            root.displayModeError = message;
            finishRefresh();
        }
        onSucceeded: response => {
            if (lastQueryError && root.displayModeError === lastQueryError)
                root.displayModeError = "";
            lastQueryError = "";
            var nextOutputs = response || [];
            var identities = root.buildOutputIdentities(nextOutputs);
            const topologyChanged = root.outputInventoryReady && JSON.stringify(identities) !== JSON.stringify(root.outputHardwareIds);
            var internalId = "";
            for (var outputIndex = 0; outputIndex < nextOutputs.length; ++outputIndex) {
                var outputName = String(nextOutputs[outputIndex].name || "");
                nextOutputs[outputIndex].hardwareId = identities[outputName] || outputName;
                if (root.isInternalOutput(outputName))
                    internalId = nextOutputs[outputIndex].hardwareId;
            }
            var previousSource = root.mirrorSourceName;
            root.outputHardwareIds = identities;
            root.internalHardwareId = internalId;
            if (JSON.stringify(root.outputs) !== JSON.stringify(nextOutputs))
                root.outputs = nextOutputs;
            root.outputInventoryReady = true;
            if (topologyChanged)
                DisplayHotplugService.scheduleRefresh();
            root.ensureMirrorSelection();
            if (root.displayConfirmationPending && root.displayConfirmationOutputs !== root.allOutputNames().sort().join("\n"))
                root.revertDisplayChanges();
            if (root.mirrorRequested && (previousSource !== root.mirrorSourceName || root.mirrorTargetNames.length === 0))
                root.stopMirror();
            if (root.mirrorReadyTimeout.running && !root.outputsRefreshPending)
                root.tryStartMirror();
            finishRefresh();
        }
    }
    property bool outputsRefreshPending: false
    property var pendingConfigUpdates: []
    property CoreRequest pendingConfirmationQuery: CoreRequest {
        cancellable: false
        timeoutMs: 30000

        onFailed: message => console.warn("[DisplayService] Could not restore confirmation:", message)
        onSucceeded: response => {
            if (root.pendingConfirmationRevision !== root.displayChangeRevision || root.configUpdater.active || root.displayModeExecutor.active || root.confirmationRequest.active)
                return;
            var token = String(response && response.token || "");
            if (token !== "" && root.displayConfirmationToken === "") {
                root.displayConfirmationToken = token;
                root.displayConfirmationOutputs = (response.outputs || []).slice().sort().join("\n");
                root.displayConfirmationSeconds = Math.max(0, Number(response.secondsRemaining) || 0);
                root.displayConfirmationPending = true;
                if (root.displayConfirmationSeconds > 0)
                    root.displayConfirmationTimer.restart();
                else
                    root.revertDisplayChanges();
            } else if (token === "" && root.displayConfirmationToken !== "") {
                root.clearDisplayConfirmation();
            }
        }
    }
    property int pendingConfirmationRevision: -1
    property string pendingDarkmodeMode: ""
    readonly property string primaryOutputName: resolvePrimaryOutputName()
    readonly property string secondaryOutputName: resolveSecondaryOutputName()
    property bool sunshineBusy: sunshineProfileProcess.running
    readonly property string sunshineConfigPath: Config.homeDir + "/.config/sunshine/sunshine.conf"
    property Process sunshineProfileProcess: Process {
        stdout: StdioCollector {
            id: sunshineProfileOutput
        }

        onExited: (exitCode, exitStatus) => {
            try {
                var result = JSON.parse(sunshineProfileOutput.text.trim() || "{}");
                if (exitCode === 0 && !result.error)
                    root.sunshineStatus = result.label + " • Display " + result.display_id + " • " + result.output;
                else
                    root.sunshineStatus = String(result.error || "Could not configure Sunshine");
            } catch (error) {
                root.sunshineStatus = "Invalid response from Sunshine profile helper";
            }
            if (root.sunshineStatusRefreshPending) {
                root.sunshineStatusRefreshPending = false;
                Qt.callLater(root.refreshSunshineStatus);
            }
        }
    }
    property string sunshineStatus: "Select a display to configure Sunshine"
    property string sunshineStatusOutput: ""
    property CoreRequest sunshineStatusQuery: CoreRequest {
        timeoutMs: 20000

        onFailed: message => {
            root.sunshineStatusOutput = "";
            root.sunshineStatus = String(message || "Could not read Sunshine configuration");
            root.finishSunshineStatusRefresh();
        }
        onSucceeded: result => {
            if (result && result.ok !== false && result.configured === true) {
                var output = String(result.output || "");
                root.sunshineStatusOutput = output;
                root.sunshineStatus = String(result.label || "Sunshine") + " • Display " + result.display_id + (output !== "" ? " • " + output : "");
            } else if (result && result.ok !== false) {
                root.sunshineStatusOutput = "";
                root.sunshineStatus = "Select a display to configure Sunshine";
            } else {
                root.sunshineStatusOutput = "";
                root.sunshineStatus = String(result && (result.error || result.message) || "Could not read Sunshine configuration");
            }
            root.finishSunshineStatusRefresh();
        }
    }
    property bool sunshineStatusRefreshPending: false
    property Connections themeConnections: Connections {
        function onColorModeChanged() {
            root.darkmodeEnabled = ThemeService.colorMode === "dark";
        }

        target: ThemeService
    }

    function allOutputNames() {
        var result = [];
        for (var i = 0; i < outputs.length; ++i) {
            var name = String(outputs[i] && outputs[i].name || "");
            if (name !== "")
                result.push(name);
        }
        return result;
    }
    function applyCompositorDisplayMode(mode, preferredExternal) {
        if (mode === "extend" && !canExtend) {
            displayUpdateFailed("Connect at least two displays to enable Extend");
            return;
        }
        if ((mode === "primary" || mode === "secondary") && outputs.length === 0) {
            displayUpdateFailed("No display is connected");
            return;
        }
        if (mode === "external" && !hasExternalOutput) {
            displayUpdateFailed("Connect an external display first");
            return;
        }
        if (mode === "internal" && !hasInternalOutput) {
            displayUpdateFailed("No internal display is available");
            return;
        }
        displayModeError = "";
        displayModeApplying = true;
        displayChangeRevision++;
        displayModeExecutor.start("display.umbriel.mode", {
            "configPath": configPath,
            "mode": mode,
            "preferredExternal": String(preferredExternal || "")
        });
    }
    function applyDisplayMode(mode, preferredExternal) {
        if (displayModeApplying || displayConfirmationPending || pendingConfigUpdates.length > 0 || confirmationRequest.active)
            return;
        var previousMode = displayMode;
        if (previousMode === mode)
            return;
        displayConfirmationPreviousMode = previousMode;
        displayConfirmationKind = mode === "duplicate" ? "duplicate" : "mode";
        displayConfirmationOutputs = allOutputNames().sort().join("\n");
        if (mode === "duplicate") {
            if (!mirrorAvailable || !hasMultipleOutputs) {
                displayUpdateFailed(!mirrorAvailable ? "Install wl-mirror to enable Duplicate" : "Connect at least two displays to enable Duplicate");
                return;
            }
            ensureMirrorSelection();
            if (activeOutputs.length !== outputs.length)
                applyCompositorDisplayMode("extend", "");
            else
                waitForMirrorOutputs();
            return;
        }
        if (mirrorProcess.running || mirrorActive) {
            mirrorRequested = false;
            mirrorRestartPending = false;
            mirrorPendingMode = mode;
            mirrorPendingOutput = String(preferredExternal || "");
            displayModeApplying = true;
            mirrorProcess.running = false;
            return;
        }
        applyCompositorDisplayMode(mode, preferredExternal);
    }
    function applyNightlightTemperature() {
        if (!nightlightEnabled || !nightlightAvailable || nightlightSetter.running)
            return;
        var nextTemperature = nightlightRequestedTemperature;
        nightlightApplyingTemperature = nextTemperature;
        if (nightlightControllerReady) {
            nightlightControllerStarting = false;
            nightlightSetter.command = ["busctl", "--user", "set-property", "rs.wl-gammarelay", "/", "rs.wl.gammarelay", "Temperature", "q", String(nextTemperature)];
        } else {
            nightlightControllerStarting = true;
            nightlightSetter.command = ["sh", "-c", "if ! busctl --user get-property rs.wl-gammarelay / rs.wl.gammarelay Temperature >/dev/null 2>&1; then " + "wl-gammarelay-rs run >/dev/null 2>&1 & " + "i=0; while [ \"$i\" -lt 25 ]; do " + "busctl --user get-property rs.wl-gammarelay / rs.wl.gammarelay Temperature >/dev/null 2>&1 && break; " + "i=$((i + 1)); sleep 0.02; done; fi; " + "busctl --user set-property rs.wl-gammarelay / rs.wl.gammarelay Temperature q " + nextTemperature];
        }
        nightlightSetter.running = true;
    }
    function applyPositions(positions) {
        var updates = [];
        for (var output in positions) {
            if (positions.hasOwnProperty(output))
                updates.push({
                    "output": output,
                    "position": [Math.round(positions[output].x), Math.round(positions[output].y)]
                });
        }
        return queueOutputUpdates(updates);
    }
    function beginDisplayConfirmation(seconds = 15) {
        if (displayConfirmationOutputs !== allOutputNames().sort().join("\n")) {
            revertDisplayChanges();
            return false;
        }
        displayConfirmationSeconds = Math.max(1, Math.ceil(seconds));
        displayConfirmationPending = true;
        displayConfirmationTimer.restart();
        return true;
    }
    function buildOutputIdentities(outputList) {
        var identities = {};
        for (var index = 0; index < outputList.length; ++index)
            identities[outputList[index].name] = outputList[index].config_name || outputList[index].name;
        return identities;
    }
    function clearDisplayConfirmation() {
        displayChangeRevision++;
        displayConfirmationTimer.stop();
        displayConfirmationPending = false;
        displayConfirmationToken = "";
        displayConfirmationOutputs = "";
        displayConfirmationKind = "";
        displayConfirmationPreviousMode = "";
        displayConfirmationReverting = false;
        displayConfirmationSeconds = 0;
    }
    function commitNightlightTemperature(temperature) {
        setNightlightTemperature(temperature);
        writeNightlightConfig(nightlightTemperature);
        if (nightlightEnabled && nightlightRequestedTemperature !== nightlightAppliedTemperature && !nightlightApplyDelay.running)
            nightlightApplyDelay.start();
    }
    function configIdentity(output) {
        var connector = String(output || "");
        return String(outputHardwareIds[connector] || connector);
    }
    function configureSunshine(output) {
        var connector = String(output || "");
        if (connector === "" || sunshineProfileProcess.running)
            return;
        var displayId = -1;
        for (var i = 0; i < outputs.length; ++i) {
            if (String(outputs[i] && outputs[i].name || "") === connector) {
                displayId = i;
                break;
            }
        }
        if (displayId < 0) {
            sunshineStatusOutput = connector;
            sunshineStatus = "Selected output is no longer connected";
            return;
        }
        sunshineStatusOutput = connector;
        sunshineStatus = "Restarting Sunshine for " + connector + "…";
        sunshineProfileProcess.command = [coreRunner, "display-sunshine-apply", sunshineConfigPath, connector, String(displayId)];
        sunshineProfileProcess.running = true;
    }
    function confirmDisplayChanges() {
        if (!canConfirmChanges)
            return;
        if (displayConfirmationToken !== "") {
            displayConfirmationTimer.stop();
            confirmationRequest.start("display.umbriel.confirm", {
                "token": displayConfirmationToken
            });
        } else {
            clearDisplayConfirmation();
        }
    }
    function defaultMirrorSource() {
        if (outputs.length === 0)
            return "";
        if (primaryOutputName !== "")
            return primaryOutputName;
        for (var i = 0; i < outputs.length; ++i) {
            var candidate = outputs[i];
            if (candidate && candidate.logical && Number(candidate.logical.x) === 0 && Number(candidate.logical.y) === 0)
                return String(candidate.name || "");
        }
        return String(outputs[0].name || "");
    }
    function detectDisplayMode() {
        var enabledCount = 0;
        var internalEnabled = false;
        var enabledOutputName = "";
        var externalEnabled = false;
        for (var i = 0; i < outputs.length; ++i) {
            var output = outputs[i];
            if (!output || !output.logical)
                continue;
            enabledCount++;
            enabledOutputName = String(output.name || "");
            if (isInternalOutput(String(output.name || "")))
                internalEnabled = true;
            else
                externalEnabled = true;
        }
        if (enabledCount > 1)
            return "extend";
        if (!hasInternalOutput && enabledCount === 1)
            return enabledOutputName === primaryOutputName ? "primary" : "secondary";
        if (internalEnabled && externalEnabled)
            return "extend";
        if (internalEnabled)
            return "internal";
        if (externalEnabled)
            return "external";
        return "";
    }
    function displayUpdateFailed(message) {
        const restoreMirror = displayConfirmationPreviousMode === "duplicate" && hasMultipleOutputs;
        displayModeApplying = false;
        pendingConfigUpdates = [];
        clearDisplayConfirmation();
        displayModeError = message;
        if (restoreMirror)
            waitForMirrorOutputs();
        delayedRefresh.restart();
    }
    function displayUpdateSucceeded(response) {
        displayModeApplying = false;
        displayConfirmationToken = String(response && response.confirmationToken || "");
        if (displayConfirmationToken !== "" && !beginDisplayConfirmation(response.secondsRemaining))
            return;
        if (displayConfirmationKind === "duplicate")
            waitForMirrorOutputs();
        else if (!displayConfirmationPending)
            clearDisplayConfirmation();
        if (pendingConfigUpdates.length > 0 && !displayConfirmationPending)
            configApplyDebounce.restart();
        refreshOptions();
        delayedRefresh.restart();
    }
    function ensureMirrorSelection() {
        var names = allOutputNames();
        if (names.length === 0) {
            mirrorSourceName = "";
            mirrorTargetNames = [];
            return;
        }
        if (mirrorSourceName === "" || names.indexOf(mirrorSourceName) < 0)
            mirrorSourceName = defaultMirrorSource();

        var filteredTargets = [];
        for (var i = 0; i < mirrorTargetNames.length; ++i) {
            var target = String(mirrorTargetNames[i] || "");
            if (target !== "" && target !== mirrorSourceName && names.indexOf(target) >= 0 && filteredTargets.indexOf(target) < 0)
                filteredTargets.push(target);
        }
        if (!mirrorRequested && filteredTargets.length === 0 && names.length > 1) {
            for (var j = 0; j < names.length; ++j) {
                if (names[j] !== mirrorSourceName)
                    filteredTargets.push(names[j]);
            }
        }
        mirrorTargetNames = filteredTargets;
    }
    function externalOutputNames() {
        var result = [];
        for (var i = 0; i < outputs.length; ++i) {
            var name = String(outputs[i] && outputs[i].name || "");
            if (name !== "" && !isInternalOutput(name))
                result.push(name);
        }
        return result;
    }
    function finishSunshineStatusRefresh() {
        if (!sunshineStatusRefreshPending)
            return;
        sunshineStatusRefreshPending = false;
        Qt.callLater(root.refreshSunshineStatus);
    }
    function internalOutputNames() {
        var result = [];
        for (var i = 0; i < outputs.length; ++i) {
            var name = String(outputs[i] && outputs[i].name || "");
            if (isInternalOutput(name))
                result.push(name);
        }
        return result;
    }
    function isInternalOutput(name) {
        var connector = String(name || "");
        return connector.startsWith("eDP-") || connector.startsWith("LVDS-") || connector.startsWith("DSI-");
    }
    function mirrorPreparationFailed(message) {
        mirrorReadyTimeout.stop();
        displayModeApplying = false;
        displayModeError = message;
        if (displayConfirmationKind === "duplicate")
            revertDisplayChanges();
        else
            stopMirror();
    }
    function nightlightConfigText(temperature) {
        return String(temperature) + "\n";
    }
    function optionEnabled(output, option) {
        var values = outputOptions[configIdentity(output)];
        return values && values[option] !== undefined ? values[option] : false;
    }
    function outputsToUpdate(output) {
        var identity = configIdentity(output);
        return identity === "" ? [] : [identity];
    }
    function queueOutputUpdates(updates) {
        if (!updates.length || displayConfirmationPending || displayModeApplying || confirmationRequest.active || configUpdater.active)
            return false;
        pendingConfigUpdates = pendingConfigUpdates.concat(updates);
        configApplyDebounce.restart();
        return true;
    }
    function refresh() {
        refreshOutputs();
        refreshSunshineStatus();
        refreshOptions();
        if (!pendingConfirmationQuery.active && !configUpdater.active && !displayModeExecutor.active) {
            pendingConfirmationRevision = displayChangeRevision;
            pendingConfirmationQuery.start("display.umbriel.pending", {});
        }
        mirrorAvailabilityQuery.running = false;
        mirrorAvailabilityQuery.running = true;
        darkmodeQuery.running = false;
        darkmodeQuery.running = true;
        nightlightQuery.running = false;
        nightlightQuery.running = true;
    }
    function refreshOptions() {
        optionsQuery.start("display.umbriel.options", {
            "configPath": configPath
        });
    }
    function refreshOutputs() {
        if (outputsQuery.active) {
            outputsRefreshPending = true;
            return;
        }
        outputsRefreshPending = false;
        outputsQuery.start("display.umbriel.outputs", {});
    }
    function refreshSunshineStatus() {
        if (sunshineProfileProcess.running || sunshineStatusQuery.active) {
            sunshineStatusRefreshPending = true;
            return;
        }
        sunshineStatusRefreshPending = false;
        sunshineStatusQuery.start("display.sunshine.status", {
            "configPath": sunshineConfigPath
        });
    }
    function resolvePrimaryOutputName() {
        var configured = String(Config.displayMainOutput || "");
        if (configured !== "" && allOutputNames().indexOf(configured) >= 0)
            return configured;
        for (var i = 0; i < outputs.length; ++i) {
            var candidate = outputs[i];
            if (candidate && candidate.logical && Number(candidate.logical.x) === 0 && Number(candidate.logical.y) === 0)
                return String(candidate.name || "");
        }
        return outputs.length > 0 ? String(outputs[0].name || "") : "";
    }
    function resolveSecondaryOutputName() {
        var primary = primaryOutputName;
        for (var i = 0; i < outputs.length; ++i) {
            var name = String(outputs[i] && outputs[i].name || "");
            if (name !== "" && name !== primary)
                return name;
        }
        return "";
    }
    function restartMirror() {
        if (!mirrorRequested || mirrorRestartPending)
            return;
        if (mirrorProcess.running) {
            mirrorRestartPending = true;
            displayModeApplying = true;
            mirrorProcess.running = false;
            return;
        }
        startMirror();
    }
    function revertDisplayChanges() {
        if (confirmationRequest.active)
            return;
        if (displayConfirmationKind === "duplicate")
            stopMirror();
        if (displayConfirmationToken !== "") {
            displayConfirmationTimer.stop();
            displayConfirmationReverting = true;
            confirmationRequest.start("display.umbriel.revert", {
                "token": displayConfirmationToken
            });
            return;
        }
        clearDisplayConfirmation();
        delayedRefresh.restart();
    }
    function setDarkmodeEnabled(enabled) {
        darkmodeEnabled = enabled;
        pendingDarkmodeMode = enabled ? "dark" : "light";
        if (!darkmodeApply.running)
            startPendingDarkmodeApply();
    }
    function setMirrorScaling(scaling) {
        var next = String(scaling || "fit");
        if (next !== "fit" && next !== "cover")
            next = "fit";
        if (mirrorScaling === next)
            return;
        mirrorScaling = next;
        if (mirrorRequested)
            restartMirror();
    }
    function setMirrorSource(source) {
        var next = String(source || "");
        if (next === mirrorSourceName || allOutputNames().indexOf(next) < 0)
            return;
        var nextTargets = mirrorTargetNames.slice();
        var index = nextTargets.indexOf(next);
        if (index >= 0)
            nextTargets[index] = mirrorSourceName;
        mirrorSourceName = next;
        mirrorTargetNames = nextTargets;
        if (mirrorRequested)
            restartMirror();
    }
    function setMirrorTarget(target, enabled) {
        var targetName = String(target || "");
        if (targetName === "" || targetName === mirrorSourceName || allOutputNames().indexOf(targetName) < 0)
            return;
        var nextTargets = mirrorTargetNames.slice();
        var index = nextTargets.indexOf(targetName);
        if (enabled && index < 0)
            nextTargets.push(targetName);
        else if (!enabled && index >= 0)
            nextTargets.splice(index, 1);
        else
            return;
        mirrorTargetNames = nextTargets;
        if (mirrorRequested && nextTargets.length === 0) {
            if (displayConfirmationKind === "duplicate")
                revertDisplayChanges();
            else
                stopMirror();
        } else if (mirrorRequested)
            restartMirror();
    }
    function setNightlightEnabled(enabled) {
        if (enabled && !nightlightAvailable) {
            nightlightEnabled = false;
            console.warn("[DisplayService] wl-gammarelay-rs is not installed");
            return;
        }
        nightlightEnabled = enabled;
        nightlightApplyDelay.stop();
        nightlightSetter.running = false;
        if (enabled) {
            nightlightRequestedTemperature = nightlightTemperature;
            nightlightAppliedTemperature = -1;
            writeNightlightConfig(nightlightTemperature);
            applyNightlightTemperature();
        } else {
            nightlightToggleProcess.command = ["busctl", "--user", "set-property", "rs.wl-gammarelay", "/", "rs.wl.gammarelay", "Temperature", "q", "6500"];
            nightlightToggleProcess.running = false;
            nightlightToggleProcess.running = true;
        }
        delayedRefresh.restart();
    }
    function setNightlightTemperature(temperature) {
        nightlightTemperature = Math.max(2500, Math.min(6500, Math.round(temperature / 50) * 50));
        nightlightRequestedTemperature = nightlightTemperature;
        if (nightlightEnabled && !nightlightApplyDelay.running)
            nightlightApplyDelay.start();
    }
    function setPrimaryOutput(outputName) {
        var next = String(outputName || "");
        if (allOutputNames().indexOf(next) < 0)
            return;
        Config.displayMainOutput = next;
    }
    function setVrrMode(output, mode) {
        if (["disabled", "always", "fullscreen"].indexOf(mode) !== -1)
            queueOutputUpdates([
                {
                    "output": output,
                    "vrr": mode
                }
            ]);
    }
    function startMirror() {
        if (!mirrorAvailable) {
            mirrorPreparationFailed("Install wl-mirror to enable Duplicate");
            return;
        }
        ensureMirrorSelection();
        if (mirrorSourceName === "" || mirrorTargetNames.length === 0) {
            mirrorPreparationFailed("Connect at least two displays to enable Duplicate");
            return;
        }
        displayModeError = "";
        mirrorRequested = true;
        displayModeApplying = true;
        if (mirrorProcess.running) {
            mirrorRestartPending = true;
            mirrorProcess.running = false;
            return;
        }
        mirrorProcess.command = [mirrorRunner, mirrorSourceName, mirrorScaling].concat(mirrorTargetNames);
        mirrorProcess.running = true;
    }
    function startPendingConfigUpdate() {
        if (configUpdater.active || displayModeApplying || displayConfirmationPending || pendingConfigUpdates.length === 0)
            return;
        var updates = pendingConfigUpdates.slice();
        pendingConfigUpdates = [];
        displayModeError = "";
        displayModeApplying = true;
        displayChangeRevision++;
        displayConfirmationOutputs = allOutputNames().sort().join("\n");
        configUpdater.start("display.umbriel.apply", {
            "configPath": configPath,
            "updates": updates
        });
    }
    function startPendingDarkmodeApply() {
        if (darkmodeApply.running || pendingDarkmodeMode === "")
            return;

        var mode = pendingDarkmodeMode;
        pendingDarkmodeMode = "";
        applyingDarkmodeMode = mode;
        darkmodeApply.command = ["gsettings", "set", "org.gnome.desktop.interface", "color-scheme", mode === "dark" ? "prefer-dark" : "prefer-light"];
        darkmodeApply.running = true;
    }
    function stopMirror() {
        mirrorReadyTimeout.stop();
        mirrorRequested = false;
        mirrorRestartPending = false;
        if (mirrorProcess.running) {
            displayModeApplying = true;
            mirrorProcess.running = false;
        } else {
            mirrorActive = false;
            displayModeApplying = false;
        }
    }
    function toggleOption(output, option, enabled) {
        if (option === "vrr")
            setVrrMode(output, enabled ? "fullscreen" : "disabled");
        else if (option === "focus")
            queueOutputUpdates([
                {
                    "output": output,
                    "focus_at_startup": enabled
                }
            ]);
    }
    function tryStartMirror() {
        if (!hasMultipleOutputs || !mirrorSourceName || !mirrorTargetNames.length) {
            mirrorPreparationFailed(qsTr("Connect at least two displays to enable Duplicate"));
            return;
        }
        const screens = Quickshell.screens.map(screen => screen.name);
        const ready = [mirrorSourceName].concat(mirrorTargetNames).every(name => screens.includes(name) && activeOutputs.some(output => output.name === name));
        if (!ready)
            return;
        mirrorReadyTimeout.stop();
        startMirror();
    }
    function updateConfig(output, field, value) {
        if (["mode", "scale", "transform"].indexOf(field) === -1)
            return;
        var update = {
            "output": output
        };
        update[field] = field === "scale" ? Number(value) : String(value);
        queueOutputUpdates([update]);
    }
    function vrrMode(output) {
        var values = outputOptions[configIdentity(output)];
        return String(values && values.vrrMode || "disabled");
    }
    function waitForMirrorOutputs() {
        displayModeApplying = true;
        mirrorReadyTimeout.restart();
        refreshOutputs();
    }
    function writeNightlightConfig(temperature) {
        nightlightConfigFile.setText(nightlightConfigText(temperature));
    }

    Component.onCompleted: refresh()
    Component.onDestruction: {
        mirrorProcess.running = false;
    }
}
