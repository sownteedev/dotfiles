pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import ".."
import "CompositorData.js" as CompositorData

QtObject {
    id: root

    property var activeWindowByOutput: ({})
    property string activeWindowId: ""
    property var activeWindowsByOutput: ({})
    property var activeWorkspaceId: -1
    property var activeWorkspaceIdByOutput: ({})
    property Timer debounceTimer: Timer {
        interval: 50
        repeat: false

        onTriggered: root.refresh()
    }
    property Process eventStream: Process {
        command: CompositorService.eventCommand
        running: true

        stdout: SplitParser {
            onRead: line => {
                root.handleUmbrielEvent(line);
                if (!root.debounceTimer.running)
                    root.debounceTimer.start();
            }
        }

        Component.onDestruction: running = false
        onExited: {
            root.spreadOpen = false;
            CompositorService.connected = false;
            root.reconnectTimer.restart();
        }
    }
    property var floatingByOutput: ({})
    property string focusedOutputName: ""
    property bool isWorkspaceFloating: false
    property var layoutModeByOutput: ({})
    property var outputNames: []
    property bool overviewOpen: false
    property string overviewWindowId: ""
    property Timer reconnectTimer: Timer {
        interval: 1000

        onTriggered: {
            if (root.eventStream.running)
                return;
            root.umbrielState = ({});
            root.eventStream.running = true;
        }
    }
    // Process objects survive hot reload. Force a fresh authoritative snapshot
    // after the new engine has restored the singleton and its event stream.
    property Timer reloadRefreshTimer: Timer {
        interval: 120
        running: true

        onTriggered: {
            root.eventStream.running = false;
            Qt.callLater(function () {
                root.eventStream.running = true;
                root.refresh();
            });
        }
    }
    property bool spreadOpen: false
    property var umbrielState: ({})
    property bool windowDragActive: false
    property Process windowMoveProcess: Process {
        stderr: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "")
                    console.warn("[Workspaces]", text.trim());
            }
        }

        onExited: {
            root.refresh();
            Qt.callLater(root.startNextWindowMove);
        }
    }
    property var windowMoveQueue: []
    property var workspaceIdByWindow: ({})
    property var workspaces: []

    function applyFocusedWindow(windowId, rememberOverviewSelection) {
        var id = String(windowId || "");
        if (id === "")
            return false;

        if (rememberOverviewSelection)
            root.overviewWindowId = id;
        var source = root.workspaces || [];
        for (var workspaceIndex = 0; workspaceIndex < source.length; workspaceIndex++) {
            var workspace = source[workspaceIndex];
            var windows = workspace.windows || [];
            for (var windowIndex = 0; windowIndex < windows.length; windowIndex++) {
                var window = windows[windowIndex];
                if (String(window.id) !== id)
                    continue;

                root.activeWindowId = id;
                root.activeWorkspaceId = workspace.id;
                if (workspace.output !== "") {
                    var activeByOutput = Object.assign({}, root.activeWindowByOutput || {});
                    activeByOutput[workspace.output] = root.windowSummary(window);
                    root.activeWindowByOutput = activeByOutput;
                    var activeWorkspaceByOutput = Object.assign({}, root.activeWorkspaceIdByOutput || {});
                    activeWorkspaceByOutput[workspace.output] = workspace.id;
                    root.activeWorkspaceIdByOutput = activeWorkspaceByOutput;
                    root.focusedOutputName = workspace.output;
                }
                return true;
            }
        }
        return false;
    }
    function applyWorkspaceSnapshot(text) {
        try {
            var data = typeof text === "string" ? JSON.parse(text) : text;
            var wsList = data.workspaces || [];
            var winList = data.windows || [];
            var overviewOpen = data.overview && data.overview.is_open === true;
            root.overviewOpen = overviewOpen;
            if (!overviewOpen)
                root.overviewWindowId = "";
            var focusedWindow = null;
            var newActiveWindowId = "";
            var newActiveWorkspaceId = -1;
            var newFocusedOutputName = "";
            for (var i = 0; i < winList.length; i++) {
                if (winList[i].is_focused) {
                    focusedWindow = winList[i];
                    newActiveWindowId = String(winList[i].id);
                    break;
                }
            }
            for (var j = 0; j < wsList.length; j++) {
                if (wsList[j].is_focused) {
                    newActiveWorkspaceId = wsList[j].id;
                    newFocusedOutputName = String(wsList[j].output || "");
                    if ((overviewOpen || newActiveWindowId === "") && wsList[j].active_window_id !== null && wsList[j].active_window_id !== undefined)
                        newActiveWindowId = String(wsList[j].active_window_id);
                }
            }
            if (data.focused_output)
                newFocusedOutputName = data.focused_output;
            var outputSet = {};
            var newOutputNames = [];
            var newActiveWorkspaceIdByOutput = {};
            for (var outputIndex = 0; outputIndex < wsList.length; outputIndex++) {
                var outputName = String(wsList[outputIndex].output || "");
                if (outputName !== "" && !outputSet[outputName]) {
                    outputSet[outputName] = true;
                    newOutputNames.push(outputName);
                }
                if (outputName !== "" && wsList[outputIndex].is_active)
                    newActiveWorkspaceIdByOutput[outputName] = wsList[outputIndex].id;
            }
            newOutputNames.sort();
            var floatingData = data.floating || {};
            var floating = false;
            if (newActiveWorkspaceId !== -1 && floatingData[String(newActiveWorkspaceId)])
                floating = true;
            var newFloatingByOutput = {};
            var newLayoutModeByOutput = {};
            for (var floatingIndex = 0; floatingIndex < wsList.length; floatingIndex++) {
                var floatingWorkspace = wsList[floatingIndex];
                var floatingOutput = String(floatingWorkspace.output || "");
                if (floatingWorkspace.is_active && floatingOutput !== "") {
                    newFloatingByOutput[floatingOutput] = floatingData[String(floatingWorkspace.id)] === true;
                    newLayoutModeByOutput[floatingOutput] = floatingWorkspace.layout_mode || (newFloatingByOutput[floatingOutput] ? "stacking" : "scrolling");
                }
            }

            var newWorkspaceIdByWindow = {};
            var windowsByWorkspace = {};
            for (var k = 0; k < winList.length; k++) {
                var win = winList[k];
                var windowId = String(win.id || "");
                var wsId = win.workspace_id;
                if (wsId === null || wsId === undefined)
                    continue;

                var resolvedWindow = win;
                if (windowId !== "")
                    newWorkspaceIdByWindow[windowId] = wsId;
                if (!windowsByWorkspace[wsId])
                    windowsByWorkspace[wsId] = [];

                windowsByWorkspace[wsId].push(resolvedWindow);
            }
            root.workspaceIdByWindow = newWorkspaceIdByWindow;
            var overviewWindowWorkspaceId = overviewOpen && root.overviewWindowId !== "" ? newWorkspaceIdByWindow[root.overviewWindowId] : undefined;
            if (overviewWindowWorkspaceId !== undefined && String(overviewWindowWorkspaceId) === String(newActiveWorkspaceId))
                newActiveWindowId = root.overviewWindowId;
            for (var wsIdKey in windowsByWorkspace) {
                var workspaceIsFloating = floatingData[String(wsIdKey)] === true;
                windowsByWorkspace[wsIdKey].sort(function (a, b) {
                    return root.compareWindowsByLayout(a, b, workspaceIsFloating);
                });
            }
            var processed = [];
            for (var m = 0; m < wsList.length; m++) {
                var ws = wsList[m];
                var wsWins = windowsByWorkspace[ws.id] || [];
                processed.push({
                    "id": ws.id,
                    "idx": ws.idx,
                    "active_window_id": ws.active_window_id === undefined ? null : ws.active_window_id,
                    "is_active": ws.is_active,
                    "is_focused": ws.is_focused,
                    "name": String(ws.name || ""),
                    "output": String(ws.output || ""),
                    "layout_mode": ws.layout_mode || "",
                    "windows": wsWins
                });
            }
            processed.sort(function (a, b) {
                if (a.output === b.output)
                    return a.idx - b.idx;
                return a.output < b.output ? -1 : 1;
            });
            var newActiveWindowByOutput = {};
            var newActiveWindowsByOutput = {};
            for (var activeWorkspaceIndex = 0; activeWorkspaceIndex < processed.length; activeWorkspaceIndex++) {
                var activeWorkspace = processed[activeWorkspaceIndex];
                if (!activeWorkspace.is_active || activeWorkspace.output === "")
                    continue;

                newActiveWindowsByOutput[activeWorkspace.output] = activeWorkspace.windows;
                var activeCandidate = null;
                var activeCandidateId = activeWorkspace.active_window_id;
                var focusedWindowWorkspaceId = focusedWindow ? newWorkspaceIdByWindow[String(focusedWindow.id || "")] : undefined;
                if (overviewOpen && root.overviewWindowId !== "" && String(overviewWindowWorkspaceId) === String(activeWorkspace.id))
                    activeCandidateId = root.overviewWindowId;
                else if (!overviewOpen && focusedWindow && activeWorkspace.output === newFocusedOutputName && String(focusedWindowWorkspaceId) === String(activeWorkspace.id))
                    activeCandidateId = focusedWindow.id;
                else if ((activeCandidateId === null || activeCandidateId === undefined) && activeWorkspace.output === newFocusedOutputName && newActiveWindowId !== "")
                    activeCandidateId = newActiveWindowId;
                if (activeCandidateId !== null && activeCandidateId !== undefined && String(activeCandidateId) !== "") {
                    for (var focusedWindowIndex = 0; focusedWindowIndex < activeWorkspace.windows.length; focusedWindowIndex++) {
                        if (String(activeWorkspace.windows[focusedWindowIndex].id) === String(activeCandidateId)) {
                            activeCandidate = activeWorkspace.windows[focusedWindowIndex];
                            break;
                        }
                    }
                }
                newActiveWindowByOutput[activeWorkspace.output] = root.windowSummary(activeCandidate);
            }
            var needsRebuild = root.workspaces.length !== processed.length;
            if (!needsRebuild) {
                for (var n = 0; n < processed.length && !needsRebuild; n++) {
                    if (root.workspaces[n].id !== processed[n].id || root.workspaces[n].idx !== processed[n].idx || root.workspaces[n].output !== processed[n].output || root.workspaces[n].name !== processed[n].name || root.workspaces[n].layout_mode !== processed[n].layout_mode || root.workspaces[n].windows.length !== processed[n].windows.length) {
                        needsRebuild = true;
                        break;
                    }
                    for (var p = 0; p < processed[n].windows.length; p++) {
                        if (root.workspaces[n].windows[p].id !== processed[n].windows[p].id || root.windowMetadataChanged(root.workspaces[n].windows[p], processed[n].windows[p])) {
                            needsRebuild = true;
                            break;
                        }
                    }
                }
            }
            root.activeWindowId = newActiveWindowId;
            root.activeWorkspaceId = newActiveWorkspaceId;
            if (JSON.stringify(root.activeWorkspaceIdByOutput) !== JSON.stringify(newActiveWorkspaceIdByOutput))
                root.activeWorkspaceIdByOutput = newActiveWorkspaceIdByOutput;
            if (JSON.stringify(root.activeWindowByOutput) !== JSON.stringify(newActiveWindowByOutput))
                root.activeWindowByOutput = newActiveWindowByOutput;
            if (JSON.stringify(root.activeWindowsByOutput) !== JSON.stringify(newActiveWindowsByOutput))
                root.activeWindowsByOutput = newActiveWindowsByOutput;
            root.focusedOutputName = newFocusedOutputName;
            if (root.isWorkspaceFloating !== floating)
                root.isWorkspaceFloating = floating;
            root.outputNames = newOutputNames;
            if (JSON.stringify(root.floatingByOutput) !== JSON.stringify(newFloatingByOutput))
                root.floatingByOutput = newFloatingByOutput;
            if (JSON.stringify(root.layoutModeByOutput) !== JSON.stringify(newLayoutModeByOutput))
                root.layoutModeByOutput = newLayoutModeByOutput;

            if (needsRebuild)
                root.workspaces = processed;
        } catch (error) {
            console.error("Failed to parse workspaces data:", error);
        }
    }
    function compareWindowIds(first, second) {
        return String(first) < String(second) ? -1 : String(first) > String(second) ? 1 : 0;
    }
    function compareWindowsByLayout(a, b, workspaceIsFloating) {
        var aFloating = Boolean(a && (a.is_floating === true || workspaceIsFloating));
        var bFloating = Boolean(b && (b.is_floating === true || workspaceIsFloating));

        if (!aFloating && bFloating)
            return -1;
        if (aFloating && !bFloating)
            return 1;

        if (aFloating && bFloating) {
            var aX = windowLayoutCoordinate(a, "tile_pos_in_workspace_view", 0);
            var bX = windowLayoutCoordinate(b, "tile_pos_in_workspace_view", 0);
            if (aX !== bX)
                return aX - bX;

            var aY = windowLayoutCoordinate(a, "tile_pos_in_workspace_view", 1);
            var bY = windowLayoutCoordinate(b, "tile_pos_in_workspace_view", 1);
            if (aY !== bY)
                return aY - bY;

            return root.compareWindowIds(a.id, b.id);
        }

        if (!root.layoutPositionIsValid((a.layout || {}).pos_in_scrolling_layout) && !root.layoutPositionIsValid((b.layout || {}).pos_in_scrolling_layout)) {
            var horizontal = windowLayoutCoordinate(a, "tile_pos_in_workspace_view", 0) - windowLayoutCoordinate(b, "tile_pos_in_workspace_view", 0);
            if (horizontal !== 0)
                return horizontal;
            var vertical = windowLayoutCoordinate(a, "tile_pos_in_workspace_view", 1) - windowLayoutCoordinate(b, "tile_pos_in_workspace_view", 1);
            if (vertical !== 0)
                return vertical;
        }

        var aCol = windowLayoutCoordinate(a, "pos_in_scrolling_layout", 0);
        var bCol = windowLayoutCoordinate(b, "pos_in_scrolling_layout", 0);
        if (aCol !== bCol)
            return aCol - bCol;

        var aRow = windowLayoutCoordinate(a, "pos_in_scrolling_layout", 1);
        var bRow = windowLayoutCoordinate(b, "pos_in_scrolling_layout", 1);
        if (aRow !== bRow)
            return aRow - bRow;

        return root.compareWindowIds(a.id, b.id);
    }
    function focusWorkspace(workspace) {
        if (workspace)
            Quickshell.execDetached(CompositorService.umbrielCommand("focus-workspace", {
                "id": workspace.id
            }));
    }
    function handleUmbrielEvent(line) {
        try {
            var event = JSON.parse(line);
            if (["windows", "workspaces", "outputs", "overview"].indexOf(event.event) !== -1) {
                root.umbrielState[event.event] = event.data;
                CompositorService.connected = true;
                if (event.event === "overview")
                    root.spreadOpen = event.data?.open === true && event.data.mode === "spread";
                if (event.event === "outputs")
                    CompositorService.outputsChanged();
            }
        } catch (error) {
            console.warn("[Workspaces] Invalid Umbriel event:", error);
        }
    }
    function isQuickshellWindow(windowData) {
        var appId = String(windowData && windowData.app_id || "").trim().toLowerCase();
        var shellAppId = String(Quickshell.appId || "org.quickshell").trim().toLowerCase();
        return appId === shellAppId || appId === "org.quickshell" || appId === "quickshell";
    }
    function layoutPositionIsValid(position) {
        if (!position || position.length < 2 || position[0] === null || position[0] === undefined || position[1] === null || position[1] === undefined)
            return false;
        return !isNaN(Number(position[0])) && !isNaN(Number(position[1]));
    }
    function moveWindowToColumn(windowId, targetWindowId) {
        var id = String(windowId || "");
        var targetId = String(targetWindowId || "");
        if (id === "" || targetId === "" || id === targetId)
            return;
        queueWindowMove({
            "window_id": id,
            "target_window_id": targetId
        });
    }
    function moveWindowToWorkspace(windowId, workspace, targetWindowId) {
        var id = String(windowId || "");
        if (id === "" || !workspace)
            return;
        queueWindowMove({
            "window_id": id,
            "target_window_id": String(targetWindowId || ""),
            "workspace": {
                "id": workspace.id,
                "idx": workspace.idx,
                "name": String(workspace.name || ""),
                "output": String(workspace.output || "")
            }
        });
    }
    function queueWindowMove(request) {
        root.windowMoveQueue = root.windowMoveQueue.concat([request]);
        root.startNextWindowMove();
    }
    function refresh() {
        if (root.umbrielState.workspaces && root.umbrielState.windows && root.umbrielState.outputs)
            root.applyWorkspaceSnapshot(CompositorData.normalizeUmbriel(root.umbrielState));
    }
    function restoreMinimizedShellWindow(kind) {
        for (const workspace of root.workspaces) {
            const match = workspace.windows.find(win => win.is_minimized && root.shellWindowKind(win) === kind && (root.isQuickshellWindow(win) || win.app_id === "sownteeshell-" + kind));
            if (match) {
                CompositorService.focusWindow(match.id);
                return true;
            }
        }
        return false;
    }
    function selectOverviewWindow(windowId) {
        root.applyFocusedWindow(windowId, true);
    }
    function shellWindowDisplayName(windowData) {
        if (String(windowData && windowData.app_id || "").trim().toLowerCase() === "sownteeshell-connect")
            return "SownteeShell Connect";
        var kind = shellWindowKind(windowData);
        if (kind === "settings")
            return qsTr("SownteeShell Settings");
        if (kind === "calendar")
            return qsTr("SownteeShell Calendar");
        return "";
    }
    function shellWindowEntryId(windowData) {
        var kind = shellWindowKind(windowData);
        return kind === "" ? "" : "sownteeshell-" + kind;
    }
    function shellWindowIconName(windowData) {
        if (String(windowData && windowData.app_id || "").trim().toLowerCase() === "sownteeshell-connect")
            return Config.sownteeshellDir + "/assets/icons/sownteeshell-connect.svg";
        var kind = shellWindowKind(windowData);
        if (kind === "settings")
            return "sownteeshell-settings";
        if (kind === "calendar")
            return "sownteeshell-calendar";
        return "";
    }
    function shellWindowKind(windowData) {
        var appId = String(windowData && windowData.app_id || "").trim().toLowerCase();
        if (appId === "sownteeshell-settings")
            return "settings";
        if (appId === "sownteeshell-calendar")
            return "calendar";
        if (appId === "sownteeshell-connect")
            return "connect";
        var title = String(windowData && windowData.title || "").trim().toLowerCase();
        if (title === "sownteeshell settings")
            return "settings";
        if (title === "sownteeshell calendar")
            return "calendar";
        return "";
    }
    function showInWorkspaceAndDock(windowData) {
        return !isQuickshellWindow(windowData) || shellWindowKind(windowData) !== "";
    }
    function startNextWindowMove() {
        if (root.windowMoveProcess.running || root.windowMoveQueue.length === 0)
            return;
        var request = root.windowMoveQueue[0];
        root.windowMoveQueue = root.windowMoveQueue.slice(1);
        root.windowMoveProcess.command = CompositorService.moveWindowCommand(request);
        root.windowMoveProcess.running = true;
    }
    function windowLayoutCoordinate(window, field, index) {
        var layout = window && window.layout;
        var position = layout && layout[field];
        if (!position || position.length <= index || position[index] === null || position[index] === undefined)
            return 999999;
        var value = Number(position[index]);
        return isNaN(value) ? 999999 : value;
    }
    function windowMetadataChanged(previous, current) {
        return String(previous.app_id || "") !== String(current.app_id || "") || String(previous.title || "") !== String(current.title || "") || previous.workspace_id !== current.workspace_id || previous.is_floating !== current.is_floating || previous.is_minimized !== current.is_minimized || previous.is_pinned !== current.is_pinned || previous.is_visible !== current.is_visible;
    }
    function windowSummary(window) {
        if (!window)
            return null;
        return {
            "id": String(window.id || ""),
            "app_id": String(window.app_id || ""),
            "title": String(window.title || "")
        };
    }
    function workspaceOutputForId(workspaceId) {
        var source = root.workspaces || [];
        for (var index = 0; index < source.length; index++) {
            if (String(source[index].id) === String(workspaceId))
                return String(source[index].output || "");
        }
        return "";
    }
    function workspaceReference(workspace) {
        var name = String(workspace && workspace.name || "");
        if (name !== "")
            return name;
        return workspace && workspace.idx !== undefined ? String(workspace.idx) : "";
    }
}
