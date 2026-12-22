pragma Singleton
import QtQuick
import Quickshell
import "../../"

QtObject {
    id: root

    property bool connected: false
    readonly property var eventCommand: ["umbriel", "subscribe", "windows,workspaces,overview,outputs"]
    readonly property string iconName: "umbriel"
    readonly property var logoutCommand: ["umbriel", "msg", "session-quit", "skip-confirmation"]
    readonly property string name: "Umbriel"
    readonly property var powerOffCommand: ["umbriel", "msg", "dpms-off"]
    readonly property string statusMessage: connected ? "" : qsTr("Umbriel IPC is unavailable")

    signal outputsChanged

    function closeWindow(windowId) {
        var id = String(windowId || "");
        if (id !== "")
            Quickshell.execDetached(["umbriel", "msg", "window-close", id]);
    }
    function focusWindow(windowId) {
        var id = String(windowId || "");
        if (id !== "")
            Quickshell.execDetached(["umbriel", "msg", "window-focus", id]);
    }
    function moveWindowCommand(request) {
        return umbrielCommand("move-window", request);
    }
    function toggleLayoutCommand(output) {
        return umbrielCommand("toggle-layout", {
            "output": output
        });
    }
    function toggleMinimizeWindow(windowData, focusedWindowId) {
        if (!windowData)
            return;
        var id = String(windowData.id || "");
        if (id === "")
            return;
        if (id !== String(focusedWindowId || "") || windowData.is_minimized === true || windowData.is_floating !== true || windowData.is_fullscreen === true)
            focusWindow(id);
        else
            Quickshell.execDetached(["umbriel", "msg", "window-minimize", id]);
    }
    function umbrielCommand(action, argument) {
        return [Config.sownteeshellDir + "/backend/rust/core-daemon/run-core-daemon", "workspace-action", action, JSON.stringify(argument)];
    }
}
