import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: edgeTrigger

    readonly property var adjacentScreens: {
        const current = edgeTrigger.screen;
        if (!current)
            return [];
        const left = edgeSide === Qt.LeftEdge;
        const boundary = left ? current.x : current.x + current.width;
        return Quickshell.screens.filter(other => {
            if (other === current || other.y >= current.y + current.height || other.y + other.height <= current.y)
                return false;
            const opposite = left ? other.x + other.width : other.x;
            return Math.abs(boundary - opposite) <= 1;
        });
    }
    property real commitDistance: 30
    required property int edgeSide
    property bool overlay: false
    property real revealDistance: 640

    signal dragFinished(int side, bool shouldOpen)
    signal dragMoved(int side, real progress)
    signal dragStarted(int side, var targetScreen)

    WlrLayershell.layer: overlay ? WlrLayer.Overlay : WlrLayer.Top
    WlrLayershell.namespace: edgeSide === Qt.LeftEdge ? "edge-left" : "edge-right"
    anchors.bottom: true
    anchors.left: edgeSide === Qt.LeftEdge
    anchors.right: edgeSide === Qt.RightEdge
    anchors.top: true
    color: "transparent"
    exclusiveZone: 0
    implicitWidth: adjacentScreens.length > 0 ? 8 : 2

    onAdjacentScreensChanged: gesture.finish(false)

    MouseArea {
        id: gesture

        property real distance: 0
        property int dragSide: 0
        property var neighbor: null
        property real startX: 0

        function begin(side, targetScreen) {
            dragSide = side;
            edgeTrigger.dragStarted(side, targetScreen);
        }
        function finish(commit) {
            const side = dragSide;
            dragSide = 0;
            neighbor = null;
            if (side)
                edgeTrigger.dragFinished(side, commit && distance >= edgeTrigger.commitDistance);
            distance = 0;
        }

        anchors.fill: parent

        Component.onDestruction: finish(false)
        onCanceled: finish(false)
        onPositionChanged: mouse => {
            if (!pressed || (!dragSide && !neighbor))
                return;

            const delta = mouse.x - startX;
            if (!dragSide) {
                // A press can land just across the seam. Lock the panel to the first inward drag.
                if (Math.abs(delta) < 4)
                    return;
                const side = delta > 0 ? Qt.LeftEdge : Qt.RightEdge;
                if (side !== edgeTrigger.edgeSide && mouse.x >= 0 && mouse.x < width)
                    return;
                begin(side, side === edgeTrigger.edgeSide ? edgeTrigger.screen : neighbor);
            }
            distance = Math.max(0, dragSide === Qt.LeftEdge ? delta : -delta);
            edgeTrigger.dragMoved(dragSide, Math.min(1, distance / Math.max(1, edgeTrigger.revealDistance)));
        }
        onPressed: mouse => {
            startX = mouse.x;
            const current = edgeTrigger.screen;
            // The strip ends at the output bottom but starts below the bar.
            const globalY = current.y + current.height - height + mouse.y;
            neighbor = edgeTrigger.adjacentScreens.find(other => globalY >= other.y && globalY < other.y + other.height) || null;
            if (!neighbor)
                begin(edgeTrigger.edgeSide, current);
        }
        onReleased: finish(true)
    }
}
