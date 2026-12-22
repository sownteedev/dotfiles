pragma Singleton
import QtQuick
import Quickshell
import "../../"
import ".."

QtObject {
    id: root

    property Timer deferredRefresh: Timer {
        interval: 15500

        onTriggered: root.refreshOutputs()
    }
    property CoreRequest outputPersistor: CoreRequest {
        cancellable: false
        timeoutMs: 30000

        onFailed: message => {
            console.warn("[DisplayHotplugService]", message);
            root.finishRefresh();
        }
        onSucceeded: response => {
            if (response && response.deferred)
                root.deferredRefresh.restart();
            else
                root.deferredRefresh.stop();
            root.finishRefresh();
        }
    }
    property bool refreshPending: false
    property Connections screenConnections: Connections {
        function onScreensChanged() {
            root.scheduleRefresh();
        }

        target: Quickshell
    }
    property Timer syncDelay: Timer {
        interval: 450
        repeat: false

        onTriggered: root.refreshOutputs()
    }

    function finishRefresh() {
        if (refreshPending) {
            refreshPending = false;
            scheduleRefresh();
        }
    }
    function refreshOutputs() {
        if (outputPersistor.active) {
            refreshPending = true;
            return;
        }
        outputPersistor.start("display.umbriel.persist", {
            "configPath": Config.umbrielOutputConfig
        });
    }
    function scheduleRefresh() {
        syncDelay.restart();
    }
    function start() {
        scheduleRefresh();
    }
}
