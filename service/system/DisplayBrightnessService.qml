pragma Singleton
import QtQuick
import ".."

QtObject {
    id: root

    readonly property bool available: internalOutput ? BrightnessService.available : externalAvailable
    readonly property string backendLabel: internalOutput ? "Laptop backlight" : externalAvailable ? "DDC/CI • " + outputName : externalError
    property bool externalAvailable: false
    property int externalBus: -1
    property string externalError: "Select a display"
    property int externalMaximum: 100
    property real externalRequestedValue: -1
    property real externalValue: 0
    readonly property bool internalOutput: DisplayService.isInternalOutput(outputName)
    property string outputIdentity: ""
    property string outputName: ""
    property CoreRequest probe: CoreRequest {
        timeoutMs: 12000

        onFailed: message => root.brightnessFailed(message)
        onSucceeded: response => root.applyResponse(response)
    }
    readonly property bool probing: probe.active
    property Timer setDelay: Timer {
        interval: 140
        repeat: false

        onTriggered: root.applyExternalValue()
    }
    property CoreRequest setter: CoreRequest {
        cancellable: false
        timeoutMs: 12000

        onFailed: message => root.brightnessFailed(message)
        onSucceeded: response => {
            if (root.externalRequestedValue < 0)
                root.applyResponse(response);
            else if (!root.setDelay.running)
                root.setDelay.restart();
        }
    }
    readonly property real value: internalOutput ? BrightnessService.value : externalValue

    function applyExternalValue() {
        if (internalOutput || !externalAvailable || setter.active || externalRequestedValue < 0)
            return;
        const requested = externalRequestedValue;
        externalRequestedValue = -1;
        setter.start("display.ddc.set", {
            "output": outputName,
            "value": requested,
            "bus": externalBus,
            "maximum": externalMaximum
        });
    }
    function applyResponse(result) {
        if (!result || result.output !== outputName)
            return;
        if (!result.available || !(result.bus >= 0)) {
            brightnessFailed(result.error);
            return;
        }
        externalBus = Number(result.bus);
        externalMaximum = Math.max(1, Number(result.maximum) || 100);
        externalValue = Math.max(0, Math.min(1, Number(result.value) || 0));
        externalAvailable = true;
    }
    function brightnessFailed(message) {
        externalRequestedValue = -1;
        externalAvailable = false;
        externalError = String(message || qsTr("Brightness unavailable"));
    }
    function refresh() {
        if (outputName === "") {
            externalAvailable = false;
            externalError = "Select a display";
            return;
        }
        if (internalOutput) {
            BrightnessService.refresh();
            return;
        }
        if (!probe.active && !setter.active && externalRequestedValue < 0)
            probe.start("display.ddc.get", {
                "output": outputName
            });
    }
    function selectOutput(name) {
        const next = String(name || "");
        const identity = DisplayService.configIdentity(next);
        if (outputName === next && outputIdentity === identity)
            return;
        setDelay.stop();
        probe.cancel();
        setter.stop(false, false);
        externalAvailable = false;
        externalValue = 0;
        externalError = qsTr("Checking brightness…");
        externalBus = -1;
        externalMaximum = 100;
        externalRequestedValue = -1;
        outputIdentity = identity;
        outputName = next;
        refresh();
    }
    function setValue(newValue) {
        var nextValue = Math.max(0, Math.min(1, Number(newValue) || 0));
        if (internalOutput) {
            BrightnessService.setValue(nextValue);
            return;
        }
        if (!externalAvailable)
            return;
        probe.cancel();
        externalValue = nextValue;
        externalRequestedValue = nextValue;
        setDelay.restart();
    }
}
