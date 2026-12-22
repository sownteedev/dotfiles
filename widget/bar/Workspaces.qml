import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../../"
import "../../service"
import "../../components"

Row {
    id: root

    readonly property var activeWindow: WorkspaceService.activeWindowByOutput[root.outputName] || null
    readonly property string activeWindowId: activeWindow ? String(activeWindow.id || "") : WorkspaceService.activeWindowId
    property bool compact: false
    property int desktopEntriesRevision: 0
    readonly property int focusAnimationDuration: Config.animationDuration(250)
    readonly property int maxWorkspaceIdx: {
        var max = 0;
        var targetOutput = outputName || WorkspaceService.focusedOutputName;
        for (var i = 0; i < workspaces.length; i++) {
            if (workspaces[i].output === targetOutput && workspaces[i].windows.length > 0 && workspaces[i].idx > max)
                max = workspaces[i].idx;
        }
        return max;
    }
    property string outputName: ""
    property string titleWindowId: ""
    readonly property int windowCloseDuration: Config.animationDuration(500)
    readonly property int windowCloseFadeDuration: windowCloseDuration
    readonly property string windowDragMimeType: "application/x-sownteeshell-window"
    readonly property int windowEnterDuration: Config.animationDuration(220)
    readonly property int windowExitDuration: Config.animationDuration(320)
    readonly property int windowReflowDuration: windowCloseDuration
    readonly property real workspaceGap: compact ? 10 : 18
    readonly property var workspaces: WorkspaceService.workspaces

    signal holdTitleWidths

    function acceptWindowDrag(drag) {
        if (!windowDragData(drag)) {
            drag.accepted = false;
            return;
        }
        drag.accept(Qt.MoveAction);
    }

    // Helper to resolve application icon path
    function getAppIcon(appId) {
        if (!appId)
            return Quickshell.iconPath("application-x-executable");
        var entry = DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId);
        if (entry && entry.icon) {
            var iconPath = Quickshell.iconPath(entry.icon, true);
            if (iconPath)
                return iconPath;
        }
        var path = Quickshell.iconPath(appId, true);
        if (!path) {
            path = Quickshell.iconPath(appId.toLowerCase(), true);
        }
        return path ? path : Quickshell.iconPath("application-x-executable");
    }
    function getAppName(appId) {
        if (!appId)
            return "";
        var entry = DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId);
        return entry ? entry.name : appId;
    }
    function getWindowIcon(windowData) {
        var shellIcon = WorkspaceService.shellWindowIconName(windowData);
        return shellIcon !== "" ? Quickshell.iconPath(shellIcon) : getAppIcon(windowData && windowData.app_id);
    }
    function getWindowName(windowData) {
        var shellName = WorkspaceService.shellWindowDisplayName(windowData);
        return shellName !== "" ? shellName : getAppName(windowData && windowData.app_id);
    }
    function removeWorkspaceModelEntry(workspaceId) {
        for (var index = 0; index < workspaceModel.count; index++) {
            var entry = workspaceModel.get(index);
            if (String(entry.workspaceId) === String(workspaceId) && entry.pendingRemoval) {
                workspaceModel.remove(index);
                return;
            }
        }
    }
    function syncTitleWindow() {
        if (!closeTitleDelay.running)
            titleWindowId = activeWindowId;
    }
    function syncWorkspaceModel() {
        var allWorkspaces = root.workspaces || [];
        var source = [];
        var targetOutput = root.outputName || WorkspaceService.focusedOutputName;
        for (var sourceIndex = 0; sourceIndex < allWorkspaces.length; sourceIndex++) {
            if (targetOutput === "" || String(allWorkspaces[sourceIndex].output || "") === targetOutput)
                source.push(allWorkspaces[sourceIndex]);
        }
        var sourceIds = {};
        for (var idIndex = 0; idIndex < source.length; idIndex++)
            sourceIds[String(source[idIndex].id)] = true;

        for (var removeIndex = workspaceModel.count - 1; removeIndex >= 0; removeIndex--) {
            var removedEntry = workspaceModel.get(removeIndex);
            if (!sourceIds[String(removedEntry.workspaceId)]) {
                if (removedEntry.workspaceData.windows.length > 0 && !removedEntry.pendingRemoval) {
                    var closingWorkspace = Object.assign({}, removedEntry.workspaceData);
                    closingWorkspace.windows = [];
                    workspaceModel.setProperty(removeIndex, "workspaceData", closingWorkspace);
                    workspaceModel.setProperty(removeIndex, "pendingRemoval", true);
                } else if (!removedEntry.pendingRemoval) {
                    workspaceModel.setProperty(removeIndex, "pendingRemoval", true);
                }
            }
        }

        var insertionIndex = 0;
        for (var targetIndex = 0; targetIndex < source.length; targetIndex++) {
            while (insertionIndex < workspaceModel.count && workspaceModel.get(insertionIndex).pendingRemoval && !sourceIds[String(workspaceModel.get(insertionIndex).workspaceId)])
                insertionIndex++;
            var targetWorkspace = source[targetIndex];
            var currentIndex = -1;
            for (var modelIndex = 0; modelIndex < workspaceModel.count; modelIndex++) {
                if (String(workspaceModel.get(modelIndex).workspaceId) === String(targetWorkspace.id)) {
                    currentIndex = modelIndex;
                    break;
                }
            }

            if (currentIndex === -1) {
                workspaceModel.insert(insertionIndex, {
                    "pendingRemoval": false,
                    "workspaceId": targetWorkspace.id,
                    "workspaceData": targetWorkspace
                });
            } else {
                if (currentIndex !== insertionIndex)
                    workspaceModel.move(currentIndex, insertionIndex, 1);
                var currentEntry = workspaceModel.get(insertionIndex);
                if (!workspaceDataMatches(currentEntry.workspaceData, targetWorkspace))
                    workspaceModel.setProperty(insertionIndex, "workspaceData", targetWorkspace);
                if (currentEntry.pendingRemoval)
                    workspaceModel.setProperty(insertionIndex, "pendingRemoval", false);
            }
            insertionIndex++;
        }
    }
    function windowDragData(drop) {
        if (!drop)
            return null;

        var encoded = "";
        if (drop.formats && drop.formats.indexOf(root.windowDragMimeType) !== -1)
            encoded = String(drop.getDataAsString(root.windowDragMimeType) || "");
        if (encoded !== "") {
            try {
                var payload = JSON.parse(encoded);
                if (payload && String(payload.windowId || "") !== "")
                    return payload;
            } catch (error) {
                console.warn("[Workspaces] Invalid window drag payload:", error);
            }
        }

        var source = drop.source;
        if (!source || String(source.windowId || "") === "")
            return null;
        return {
            "windowId": String(source.windowId),
            "workspaceId": String(source.workspaceId),
            "workspaceIdx": Number(source.workspaceIdx),
            "workspaceOutput": String(source.workspaceOutput || "")
        };
    }
    function windowStillOpen(windowId) {
        for (var workspaceIndex = 0; workspaceIndex < workspaces.length; workspaceIndex++) {
            var windows = workspaces[workspaceIndex].windows || [];
            for (var windowIndex = 0; windowIndex < windows.length; windowIndex++) {
                if (String(windows[windowIndex].id) === String(windowId))
                    return true;
            }
        }
        return false;
    }
    function workspaceDataMatches(previous, current) {
        if (!previous || !current)
            return false;
        if (String(previous.id) !== String(current.id) || Number(previous.idx) !== Number(current.idx) || String(previous.output || "") !== String(current.output || "") || String(previous.name || "") !== String(current.name || "") || previous.layout_mode !== current.layout_mode)
            return false;

        var previousWindows = previous.windows || [];
        var currentWindows = current.windows || [];
        if (previousWindows.length !== currentWindows.length)
            return false;
        for (var index = 0; index < currentWindows.length; index++) {
            if (String(previousWindows[index].id || "") !== String(currentWindows[index].id || "") || WorkspaceService.windowMetadataChanged(previousWindows[index], currentWindows[index]))
                return false;
        }
        return true;
    }
    function workspaceDisplayWindows(windows) {
        var source = windows || [];
        var visibleWindows = [];
        for (var index = 0; index < source.length; index++) {
            if (WorkspaceService.showInWorkspaceAndDock(source[index]))
                visibleWindows.push(source[index]);
        }
        return visibleWindows;
    }

    spacing: 0

    Component.onCompleted: {
        titleWindowId = activeWindowId;
        syncWorkspaceModel();
    }
    onActiveWindowIdChanged: Qt.callLater(root.syncTitleWindow)
    onOutputNameChanged: syncWorkspaceModel()
    onTitleWindowIdChanged: focusTransitionTimer.restart()

    Timer {
        id: closeLayoutTimer

        interval: root.windowCloseDuration + 32
    }
    Timer {
        id: closeTitleDelay

        interval: root.windowCloseDuration

        onTriggered: root.syncTitleWindow()
    }
    Timer {
        id: focusTransitionTimer

        interval: root.focusAnimationDuration + 32
    }
    ListModel {
        id: workspaceModel

        dynamicRoles: true
    }
    Connections {
        function onApplicationsChanged() {
            root.desktopEntriesRevision++;
        }

        target: DesktopEntries
    }
    Connections {
        function onWorkspacesChanged() {
            root.syncWorkspaceModel();
        }

        target: WorkspaceService
    }
    Repeater {
        model: workspaceModel

        delegate: Rectangle {
            id: wsButton

            property bool closingInPlace: false
            property real closingOpacity: 1
            property real closingProgress: 1
            property real closingWidth: 0
            readonly property var displayWindows: root.workspaceDisplayWindows(workspaceData.windows)
            property bool expanded: false
            property real expansionProgress: expanded ? 1 : 0
            readonly property bool hasWindows: displayWindows.length > 0
            property bool inLayout: false
            readonly property bool isActiveWorkspace: {
                var activeId = WorkspaceService.activeWorkspaceIdByOutput[workspaceOutput];
                return activeId === undefined || activeId === null ? workspaceData.is_active === true : String(workspaceId) === String(activeId);
            }
            required property bool pendingRemoval
            property bool windowModelReady: false
            required property var workspaceData
            readonly property var workspaceId: workspaceData.id
            readonly property int workspaceIdx: workspaceData.idx
            readonly property string workspaceOutput: workspaceData.output

            function finishCollapse() {
                if (!hasWindows) {
                    inLayout = false;
                    if (pendingRemoval)
                        root.removeWorkspaceModelEntry(workspaceId);
                }
            }
            function finishWindowEntry(windowId) {
                for (var index = 0; index < windowModel.count; index++) {
                    var entry = windowModel.get(index);
                    if (String(entry.windowData.id || "") === String(windowId) && entry.windowEntering) {
                        windowModel.setProperty(index, "windowEntering", false);
                        return;
                    }
                }
            }
            function removeWindowModelEntry(windowId) {
                for (var index = 0; index < windowModel.count; index++) {
                    var entry = windowModel.get(index);
                    if (String(entry.windowData.id || "") === String(windowId) && entry.windowPendingRemoval) {
                        windowModel.remove(index);
                        return;
                    }
                }
            }
            function syncWindowModel() {
                var nextWindows = wsButton.displayWindows || [];
                var animateInsertions = windowModelReady;
                var nextIds = {};
                for (var nextIndex = 0; nextIndex < nextWindows.length; nextIndex++)
                    nextIds[String(nextWindows[nextIndex].id)] = true;

                for (var removeIndex = 0; removeIndex < windowModel.count; removeIndex++) {
                    var existing = windowModel.get(removeIndex);
                    var existingId = String(existing.windowData.id || "");
                    if (!nextIds[existingId] && !existing.windowPendingRemoval)
                        windowModel.setProperty(removeIndex, "windowPendingRemoval", true);
                }

                var insertionIndex = 0;
                for (var targetIndex = 0; targetIndex < nextWindows.length; targetIndex++) {
                    // Keep exiting icons in their slots while surviving icons close the gap.
                    while (insertionIndex < windowModel.count && windowModel.get(insertionIndex).windowPendingRemoval && !nextIds[String(windowModel.get(insertionIndex).windowData.id)])
                        insertionIndex++;
                    var targetWindow = nextWindows[targetIndex];
                    var targetId = String(targetWindow.id || "");
                    var currentIndex = -1;
                    for (var modelIndex = 0; modelIndex < windowModel.count; modelIndex++) {
                        if (String(windowModel.get(modelIndex).windowData.id || "") === targetId) {
                            currentIndex = modelIndex;
                            break;
                        }
                    }

                    if (currentIndex < 0) {
                        windowModel.insert(insertionIndex, {
                            "windowData": targetWindow,
                            "windowPendingRemoval": false,
                            "windowEntering": animateInsertions
                        });
                    } else {
                        if (currentIndex !== insertionIndex)
                            windowModel.move(currentIndex, insertionIndex, 1);
                        if (WorkspaceService.windowMetadataChanged(windowModel.get(insertionIndex).windowData, targetWindow))
                            windowModel.setProperty(insertionIndex, "windowData", targetWindow);
                        windowModel.setProperty(insertionIndex, "windowPendingRemoval", false);
                    }
                    insertionIndex++;
                }
                windowModelReady = true;
            }

            border.width: 0
            color: "transparent"
            implicitHeight: 38
            implicitWidth: (hasWindows ? wsLayout.implicitWidth + 30 + root.workspaceGap : closingWidth) * (closingInPlace ? closingProgress : expansionProgress)
            opacity: closingInPlace ? closingOpacity : (expanded ? 1 : 0)
            scale: closingInPlace ? 1 : (expanded ? 1 : 0.82)
            visible: inLayout
            y: (root.height - height) / 2

            Behavior on expansionProgress {
                enabled: !wsButton.closingInPlace

                NumberAnimation {
                    duration: expanded ? 260 : root.windowExitDuration
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on opacity {
                enabled: !wsButton.closingInPlace

                NumberAnimation {
                    duration: expanded ? 180 : root.windowExitDuration
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 220
                    easing.type: Easing.OutBack
                }
            }

            Component.onCompleted: {
                syncWindowModel();
                if (hasWindows) {
                    inLayout = true;
                    Qt.callLater(function () {
                        if (wsButton.hasWindows)
                            wsButton.expanded = true;
                    });
                }
            }
            onDisplayWindowsChanged: syncWindowModel()
            onHasWindowsChanged: {
                if (hasWindows) {
                    collapseTimer.stop();
                    collapseDelay.stop();
                    workspaceCloseFade.stop();
                    workspaceCloseReflow.stop();
                    closingOpacity = 1;
                    closingProgress = 1;
                    closingInPlace = false;
                    inLayout = true;
                    Qt.callLater(function () {
                        if (wsButton.hasWindows)
                            wsButton.expanded = true;
                    });
                } else {
                    closingWidth = width / Math.max(0.001, expansionProgress);
                    closingInPlace = false;
                    for (var index = 0; index < windowModel.count; index++) {
                        if (!root.windowStillOpen(windowModel.get(index).windowData.id)) {
                            closingInPlace = true;
                            break;
                        }
                    }
                    if (closingInPlace) {
                        workspaceCloseFade.restart();
                        workspaceCloseReflow.restart();
                    } else {
                        expanded = false;
                        collapseTimer.restart();
                    }
                }
            }
            onPendingRemovalChanged: {
                if (pendingRemoval && !hasWindows && !inLayout)
                    Qt.callLater(root.removeWorkspaceModelEntry, workspaceId);
            }
            onWorkspaceDataChanged: syncWindowModel()

            NumberAnimation {
                id: workspaceCloseReflow

                duration: root.windowReflowDuration
                easing.type: Easing.InOutCubic
                property: "closingProgress"
                target: wsButton
                to: 0

                onFinished: Qt.callLater(wsButton.finishCollapse)
            }
            NumberAnimation {
                id: workspaceCloseFade

                duration: root.windowCloseFadeDuration
                easing.type: Easing.OutCubic
                property: "closingOpacity"
                target: wsButton
                to: 0
            }
            Timer {
                id: collapseDelay

                interval: root.windowCloseFadeDuration

                onTriggered: {
                    if (!wsButton.hasWindows) {
                        wsButton.expanded = false;
                    }
                }
            }
            Timer {
                id: collapseTimer

                interval: root.windowExitDuration + 20

                onTriggered: wsButton.finishCollapse()
            }
            Rectangle {
                id: workspaceSurface

                border.color: dropArea.containsDrag ? Config.md3.surface_container_highest : "transparent"
                border.width: 1
                color: dropArea.containsDrag ? Config.alpha(Config.md3.surface_container_high, Config.lightTheme ? 0.8 : 0.6) : (wsButton.isActiveWorkspace ? Config.alpha(Config.md3.surface_container_highest, Config.lightTheme ? 0.7 : 0.5) : Config.alpha(Config.md3.surface_container, Config.lightTheme ? 0.7 : 0.5))
                height: 38
                radius: 7
                scale: dropArea.containsDrag ? 1.05 : 1.0
                width: Math.max(0, wsButton.width - root.workspaceGap)
                x: root.workspaceGap / 2

                Behavior on border.color {
                    ColorAnimation {
                        duration: 150
                    }
                }
                Behavior on color {
                    ColorAnimation {
                        duration: 150
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: 150
                        easing.type: Easing.OutQuad
                    }
                }
            }
            DropArea {
                id: dropArea

                anchors.fill: workspaceSurface

                onDropped: drop => {
                    var payload = root.windowDragData(drop);
                    if (!payload) {
                        drop.accepted = false;
                        return;
                    }
                    console.log("Dropped window:", payload.windowId, "to workspace:", wsButton.workspaceIdx, "on", wsButton.workspaceOutput);
                    WorkspaceService.moveWindowToWorkspace(payload.windowId, wsButton.workspaceData);
                    drop.accept(Qt.MoveAction);
                }
                onEntered: drag => root.acceptWindowDrag(drag)
            }
            ListModel {
                id: windowModel

                dynamicRoles: true
            }
            MouseArea {
                anchors.fill: workspaceSurface

                onClicked: {
                    WorkspaceService.focusWorkspace(wsButton.workspaceData);
                }
            }
            Row {
                id: wsLayout

                anchors.centerIn: workspaceSurface
                spacing: 0

                // Workspace ID/Index
                Text {
                    color: Config.md3.on_surface
                    font.family: Config.fontName
                    font.features: {
                        "tnum": 1
                    }
                    font.pixelSize: root.compact ? 11 : 14
                    font.weight: Font.Black
                    text: String(wsButton.workspaceIdx)
                    y: (wsLayout.height - height) / 2
                }

                // Window list inside workspace (flat, no inner pills)
                Row {
                    spacing: 0
                    visible: windowModel.count > 0

                    Repeater {
                        model: windowModel

                        delegate: Item {
                            id: winIconItem

                            property real closingIconWidth: 0
                            property bool closingInPlace: false
                            property real closingOpacity: 1
                            property real closingTitleOpacity: 0
                            property real closingTitleWidth: 0
                            property real enterProgress: 1
                            property real exitProgress: 1
                            property real iconGap: index === 0 || (closeLayoutTimer.running && !closeTitleDelay.running && wsButton.displayWindows.length > 0 && String(wsButton.displayWindows[0].id) === String(modelData.id)) ? (root.compact ? 8 : 12) : (root.compact ? 6 : 10)
                            required property int index
                            readonly property var modelData: windowData
                            readonly property bool shellWindow: shellWindowKind !== ""
                            readonly property string shellWindowKind: WorkspaceService.shellWindowKind(modelData)
                            required property var windowData
                            required property bool windowEntering
                            required property bool windowPendingRemoval

                            enabled: !windowPendingRemoval
                            implicitHeight: 22
                            implicitWidth: (windowPendingRemoval ? closingIconWidth : winIconLayout.implicitWidth + iconGap) * exitProgress * enterProgress
                            opacity: (closingInPlace ? closingOpacity : exitProgress) * enterProgress
                            scale: closingInPlace ? (0.92 + 0.08 * closingOpacity) * (0.82 + 0.18 * enterProgress) : 0.82 + 0.18 * (exitProgress * enterProgress)
                            z: winIconMouseArea.drag.active ? 9999 : 1

                            Behavior on exitProgress {
                                enabled: !winIconItem.closingInPlace

                                NumberAnimation {
                                    duration: root.windowExitDuration
                                    easing.type: Easing.InOutCubic
                                }
                            }
                            Behavior on iconGap {
                                enabled: closeLayoutTimer.running

                                NumberAnimation {
                                    duration: root.windowReflowDuration
                                    easing.type: Easing.InOutCubic
                                }
                            }
                            Behavior on x {
                                enabled: wsButton.windowModelReady && !winIconMouseArea.drag.active && !focusTransitionTimer.running && !closeLayoutTimer.running

                                NumberAnimation {
                                    duration: root.windowEnterDuration
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Component.onCompleted: {
                                if (windowEntering) {
                                    enterProgress = 0;
                                    enterAnimation.restart();
                                }
                            }
                            onWindowPendingRemovalChanged: {
                                if (windowPendingRemoval) {
                                    closingIconWidth = winIconLayout.implicitWidth + iconGap;
                                    closingTitleWidth = titleReveal.width;
                                    closingTitleOpacity = titleReveal.opacity;
                                    closingInPlace = !root.windowStillOpen(modelData.id);
                                    if (closingInPlace) {
                                        root.holdTitleWidths();
                                        closeTitleDelay.restart();
                                        closeLayoutTimer.restart();
                                        closeFadeAnimation.restart();
                                        closeSlotAnimation.restart();
                                    } else
                                        exitProgress = 0;
                                } else {
                                    closeFadeAnimation.stop();
                                    closeSlotAnimation.stop();
                                    closingInPlace = false;
                                    closingOpacity = 1;
                                    exitProgress = 1;
                                }
                            }

                            NumberAnimation {
                                id: closeSlotAnimation

                                duration: root.windowReflowDuration
                                easing.type: Easing.InOutCubic
                                property: "exitProgress"
                                target: winIconItem
                                to: 0

                                onFinished: Qt.callLater(function () {
                                    if (winIconItem.windowPendingRemoval)
                                        wsButton.removeWindowModelEntry(String(winIconItem.modelData.id || ""));
                                })
                            }
                            NumberAnimation {
                                id: closeFadeAnimation

                                duration: root.windowCloseFadeDuration
                                easing.type: Easing.OutCubic
                                property: "closingOpacity"
                                target: winIconItem
                                to: 0

                                onFinished: {}
                            }
                            NumberAnimation {
                                id: enterAnimation

                                duration: root.windowEnterDuration
                                easing.type: Easing.OutCubic
                                property: "enterProgress"
                                target: winIconItem
                                to: 1

                                onFinished: wsButton.finishWindowEntry(String(winIconItem.modelData.id || ""))
                            }
                            Timer {
                                interval: root.windowExitDuration + 10
                                repeat: false
                                running: winIconItem.windowPendingRemoval && !winIconItem.closingInPlace

                                onTriggered: wsButton.removeWindowModelEntry(String(modelData.id || ""))
                            }
                            DropArea {
                                id: iconDropArea

                                anchors.fill: parent

                                onDropped: drop => {
                                    var payload = root.windowDragData(drop);
                                    if (!payload) {
                                        drop.accepted = false;
                                        return;
                                    }
                                    var draggedWinId = payload.windowId;
                                    var draggedFromWorkspaceId = payload.workspaceId;
                                    var targetWinId = modelData.id;

                                    if (String(draggedWinId) === String(targetWinId)) {
                                        drop.accepted = false;
                                        return;
                                    }

                                    if (String(draggedFromWorkspaceId) === String(wsButton.workspaceId)) {
                                        // Moving within the same workspace: re-order column position
                                        WorkspaceService.moveWindowToColumn(draggedWinId, targetWinId);
                                    } else {
                                        WorkspaceService.moveWindowToWorkspace(draggedWinId, wsButton.workspaceData, targetWinId);
                                    }
                                    drop.accept(Qt.MoveAction);
                                }
                                onEntered: drag => root.acceptWindowDrag(drag)
                            }
                            Item {
                                id: dragProxy

                                property bool acceptedDropPending: false
                                property bool iconGrabPending: false
                                property real returnOpacity: 1.0
                                property real returnScale: 1.0
                                property bool returningToSource: false
                                property bool sourceHidden: false
                                property string windowId: String(modelData.id)
                                property var workspaceId: wsButton.workspaceId
                                property int workspaceIdx: wsButton.workspaceIdx
                                property string workspaceOutput: wsButton.workspaceOutput

                                function beginPlatformDrag() {
                                    if (dragProxy.Drag.active || iconGrabPending)
                                        return;

                                    acceptedDropReset.stop();
                                    acceptedDropPending = false;
                                    iconGrabPending = true;
                                    var grabStarted = windowIcon.grabToImage(function (result) {
                                        iconGrabPending = false;
                                        if (!winIconMouseArea.drag.active) {
                                            WorkspaceService.windowDragActive = false;
                                            return;
                                        }

                                        var previewPath = "/tmp/sownteeshell-workspace-drag-" + dragProxy.windowId + ".png";
                                        dragProxy.Drag.imageSource = result.saveToFile(previewPath) ? "file://" + previewPath : "";
                                        dragProxy.sourceHidden = true;
                                        dragProxy.Drag.active = true;
                                    }, Qt.size(32, 32));
                                    if (!grabStarted) {
                                        iconGrabPending = false;
                                        dragProxy.Drag.imageSource = "";
                                        dragProxy.sourceHidden = true;
                                        dragProxy.Drag.active = true;
                                    }
                                }
                                function finishPlatformDrag(dropAction) {
                                    dragProxy.Drag.active = false;
                                    WorkspaceService.windowDragActive = false;

                                    if (dropAction === Qt.MoveAction) {
                                        acceptedDropPending = true;
                                        returningToSource = false;
                                        returnOpacity = 1.0;
                                        returnScale = 1.0;
                                        dragProxy.x = 0;
                                        dragProxy.y = 0;
                                        acceptedDropReset.restart();
                                        return;
                                    }

                                    acceptedDropPending = false;
                                    sourceHidden = true;
                                    returningToSource = true;
                                    returnOpacity = 0.0;
                                    returnScale = 0.72;
                                    dragProxy.x = 0;
                                    dragProxy.y = 0;
                                    returnRevealTimer.restart();
                                }

                                Drag.dragType: Drag.Automatic
                                Drag.hotSpot.x: 12
                                Drag.hotSpot.y: 12
                                Drag.imageSourceSize: Qt.size(32, 32)
                                Drag.mimeData: {
                                    var data = {};
                                    data[root.windowDragMimeType] = JSON.stringify({
                                        "windowId": dragProxy.windowId,
                                        "workspaceId": dragProxy.workspaceId,
                                        "workspaceIdx": dragProxy.workspaceIdx,
                                        "workspaceOutput": dragProxy.workspaceOutput
                                    });
                                    return data;
                                }
                                Drag.proposedAction: Qt.MoveAction
                                Drag.supportedActions: Qt.MoveAction
                                height: 25
                                opacity: 0
                                visible: true
                                width: 25

                                Drag.onDragFinished: dropAction => dragProxy.finishPlatformDrag(dropAction)

                                Timer {
                                    id: acceptedDropReset

                                    interval: 260
                                    repeat: false

                                    onTriggered: {
                                        dragProxy.acceptedDropPending = false;
                                        dragProxy.sourceHidden = false;
                                    }
                                }
                                Timer {
                                    id: returnRevealTimer

                                    interval: 35
                                    repeat: false

                                    onTriggered: {
                                        dragProxy.sourceHidden = false;
                                        returnAnimation.restart();
                                    }
                                }
                                ParallelAnimation {
                                    id: returnAnimation

                                    onFinished: {
                                        dragProxy.x = 0;
                                        dragProxy.y = 0;
                                        dragProxy.returnOpacity = 1.0;
                                        dragProxy.returnScale = 1.0;
                                        dragProxy.returningToSource = false;
                                        dragProxy.acceptedDropPending = false;
                                    }

                                    NumberAnimation {
                                        duration: 120
                                        easing.type: Easing.OutQuad
                                        property: "returnOpacity"
                                        target: dragProxy
                                        to: 1.0
                                    }
                                    NumberAnimation {
                                        duration: 210
                                        easing.type: Easing.OutBack
                                        property: "returnScale"
                                        target: dragProxy
                                        to: 1.0
                                    }
                                }
                            }
                            MouseArea {
                                id: winIconMouseArea

                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                drag.target: dragProxy
                                hoverEnabled: true

                                drag.onActiveChanged: {
                                    if (drag.active) {
                                        WorkspaceService.windowDragActive = true;
                                        dragProxy.beginPlatformDrag();
                                    }
                                }
                                onCanceled: {
                                    if (!dragProxy.Drag.active) {
                                        WorkspaceService.windowDragActive = false;
                                        if (!dragProxy.returningToSource && !dragProxy.acceptedDropPending) {
                                            dragProxy.sourceHidden = false;
                                            dragProxy.x = 0;
                                            dragProxy.y = 0;
                                        }
                                    }
                                }
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        CompositorService.closeWindow(modelData.id);
                                    } else {
                                        CompositorService.toggleMinimizeWindow(modelData, WorkspaceService.activeWindowId);
                                    }
                                }
                                onReleased: {
                                    if (!dragProxy.Drag.active && !dragProxy.iconGrabPending && !dragProxy.returningToSource && !dragProxy.acceptedDropPending) {
                                        dragProxy.sourceHidden = false;
                                        dragProxy.x = 0;
                                        dragProxy.y = 0;
                                    }
                                }
                            }
                            Item {
                                id: winIconLayout

                                anchors.verticalCenter: (winIconMouseArea.drag.active || dragProxy.returningToSource) ? undefined : parent.verticalCenter
                                implicitHeight: windowIcon.height
                                implicitWidth: windowIcon.width + titleReveal.width
                                opacity: dragProxy.returningToSource ? dragProxy.returnOpacity : (winIconMouseArea.drag.active ? 0.75 : 1.0)
                                rotation: winIconMouseArea.drag.active ? 6 : 0
                                scale: dragProxy.returningToSource ? dragProxy.returnScale : (winIconMouseArea.drag.active ? 1.25 : (iconDropArea.containsDrag ? 0.85 : 1.0))
                                visible: !dragProxy.sourceHidden
                                x: dragProxy.x + winIconItem.iconGap
                                y: (winIconMouseArea.drag.active || dragProxy.returningToSource) ? dragProxy.y : (winIconMouseArea.containsMouse ? -5 : 0)

                                Behavior on opacity {
                                    enabled: !dragProxy.returningToSource

                                    NumberAnimation {
                                        duration: 150
                                    }
                                }
                                Behavior on rotation {
                                    NumberAnimation {
                                        duration: 150
                                        easing.type: Easing.OutQuad
                                    }
                                }
                                Behavior on scale {
                                    enabled: !dragProxy.returningToSource

                                    NumberAnimation {
                                        duration: 150
                                        easing.type: Easing.OutQuad
                                    }
                                }
                                Behavior on y {
                                    enabled: !winIconMouseArea.drag.active

                                    NumberAnimation {
                                        duration: 150
                                        easing.type: Easing.OutQuad
                                    }
                                }

                                SownteeAppIcon {
                                    id: windowIcon

                                    height: root.compact ? 22 : 25
                                    kind: winIconItem.shellWindowKind
                                    opacity: winIconItem.modelData.is_minimized === true ? 0.45 : 1.0
                                    scale: (winIconMouseArea.containsMouse && !winIconMouseArea.drag.active) ? 1.15 : 1.0
                                    source: {
                                        root.desktopEntriesRevision;
                                        return root.getWindowIcon(modelData);
                                    }
                                    width: root.compact ? 22 : 25

                                    Behavior on opacity {
                                        NumberAnimation {
                                            duration: Config.animationDuration(150)
                                            easing.type: Easing.OutQuad
                                        }
                                    }
                                    Behavior on scale {
                                        NumberAnimation {
                                            duration: 150
                                            easing.type: Easing.OutBack
                                        }
                                    }

                                    Image {
                                        id: pinBadge

                                        anchors.right: parent.right
                                        anchors.rightMargin: -2
                                        anchors.top: parent.top
                                        anchors.topMargin: -3
                                        height: root.compact ? 12 : 14
                                        source: "../../assets/icons/window-pinned.svg"
                                        sourceSize.height: height * 2
                                        sourceSize.width: width * 2
                                        visible: modelData.is_pinned === true
                                        width: height
                                        z: 2
                                    }
                                }
                                Item {
                                    id: titleReveal

                                    property real heldWidth: 0

                                    clip: true
                                    height: windowIcon.height
                                    opacity: winIconItem.closingInPlace ? winIconItem.closingTitleOpacity : (!winIconMouseArea.drag.active && String(modelData.id) === root.titleWindowId ? 1 : 0)
                                    width: winIconItem.closingInPlace ? winIconItem.closingTitleWidth : (closeTitleDelay.running ? heldWidth : (!winIconMouseArea.drag.active && String(modelData.id) === root.titleWindowId ? Math.min(titleText.implicitWidth, root.compact ? 86 : 150) + 7 : 0))
                                    x: windowIcon.width

                                    Behavior on opacity {
                                        enabled: !winIconItem.closingInPlace

                                        NumberAnimation {
                                            duration: 150
                                        }
                                    }
                                    Behavior on width {
                                        enabled: !winIconItem.closingInPlace && !closeTitleDelay.running

                                        NumberAnimation {
                                            duration: closeLayoutTimer.running ? root.windowReflowDuration : root.focusAnimationDuration
                                            easing.type: closeLayoutTimer.running ? Easing.InOutCubic : Easing.OutCubic
                                        }
                                    }

                                    Connections {
                                        function onHoldTitleWidths() {
                                            titleReveal.heldWidth = titleReveal.width;
                                        }

                                        target: root
                                    }
                                    Text {
                                        id: titleText

                                        anchors.left: parent.left
                                        anchors.leftMargin: 7
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: Config.md3.on_surface
                                        elide: Text.ElideRight
                                        font.family: Config.fontName
                                        font.pixelSize: root.compact ? 13 : 15
                                        font.weight: Font.Medium
                                        text: {
                                            root.desktopEntriesRevision;
                                            return root.getWindowName(modelData);
                                        }
                                        width: Math.min(implicitWidth, root.compact ? 86 : 150)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // "New workspace" drop zone — appears only while dragging
    Item {
        implicitHeight: newWsRect.implicitHeight
        implicitWidth: newWsRect.implicitWidth
        opacity: WorkspaceService.windowDragActive ? 1.0 : 0.0
        visible: WorkspaceService.windowDragActive
        y: (root.height - height) / 2

        Behavior on opacity {
            NumberAnimation {
                duration: 180
                easing.type: Easing.OutQuad
            }
        }

        Rectangle {
            id: newWsRect

            border.color: dropNewArea.containsDrag ? Config.md3.primary : Config.md3.surface_container_highest
            border.width: 1
            color: dropNewArea.containsDrag ? Config.alpha(Config.md3.primary, 0.35) : Config.alpha(Config.md3.surface, Config.lightTheme ? 0.7 : 0.5)
            implicitHeight: 38
            implicitWidth: 38
            radius: 7
            scale: dropNewArea.containsDrag ? 1.08 : 1.0

            Behavior on border.color {
                ColorAnimation {
                    duration: 150
                }
            }
            Behavior on color {
                ColorAnimation {
                    duration: 150
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: 150
                    easing.type: Easing.OutBack
                }
            }

            DropArea {
                id: dropNewArea

                anchors.fill: parent

                onDropped: drop => {
                    var payload = root.windowDragData(drop);
                    if (!payload) {
                        drop.accepted = false;
                        return;
                    }
                    var newIdx = root.maxWorkspaceIdx + 1;
                    var targetOutput = root.outputName || WorkspaceService.focusedOutputName;
                    console.log("[Workspaces] Moving window", payload.windowId, "to new workspace", newIdx, "on", targetOutput);
                    WorkspaceService.moveWindowToWorkspace(payload.windowId, {
                        "idx": newIdx,
                        "name": "",
                        "output": targetOutput
                    });
                    drop.accept(Qt.MoveAction);
                }
                onEntered: drag => root.acceptWindowDrag(drag)
            }

            // "+" label
            Text {
                anchors.centerIn: parent
                color: dropNewArea.containsDrag ? Config.md3.primary : Config.alpha(Config.md3.on_surface, 0.55)
                font.family: Config.fontName
                font.pixelSize: 18
                font.weight: Font.Bold
                text: "+"

                Behavior on color {
                    ColorAnimation {
                        duration: 150
                    }
                }
            }
        }
    }
}
