import "../../"
import ".."
import QtQuick

Rectangle {
    id: root

    property bool destructive: false
    property bool dimWhenDisabled: true
    property string iconName: ""
    property bool iconOnly: false
    property int iconSize: 19
    property bool primary: false
    property bool spinning: false
    property string text: ""
    property int textPixelSize: Md3.typeScale.labelLarge.size
    property int textWeight: Font.DemiBold
    property bool tonal: false
    property string tooltipText: ""

    signal clicked
    signal pressEnded
    signal pressStarted

    Accessible.name: tooltipText !== "" ? tooltipText : text
    Accessible.role: Accessible.Button
    activeFocusOnTab: true
    border.color: "transparent"
    border.width: 1
    color: {
        if (!enabled && dimWhenDisabled)
            return Config.md3.surface_container_high;
        if (primary)
            return Config.md3.primary;
        if (destructive)
            return Config.md3.error_container;
        if (tonal)
            return Config.md3.secondary_container;
        return Config.md3.surface_container_high;
    }
    implicitHeight: 42
    implicitWidth: iconOnly ? implicitHeight : content.implicitWidth + 32
    opacity: enabled || !dimWhenDisabled ? 1 : 0.62
    radius: Md3.shape.full
    z: mouse.containsMouse ? 1 : 0

    Behavior on color {
        Md3ColorAnimation {
            role: "state"
        }
    }
    Behavior on opacity {
        enabled: root.visible && root.dimWhenDisabled

        Md3NumberAnimation {
            role: "state"
        }
    }

    Accessible.onPressAction: {
        if (root.enabled)
            root.clicked();
    }
    Keys.onReturnPressed: event => {
        if (root.enabled)
            root.clicked();
        event.accepted = true;
    }
    Keys.onSpacePressed: event => {
        if (root.enabled)
            root.clicked();
        event.accepted = true;
    }

    Rectangle {
        anchors.fill: parent
        color: Config.alpha(!root.enabled ? Config.md3.on_surface : root.primary ? Config.md3.on_primary : root.destructive ? Config.md3.on_error_container : root.tonal ? Config.md3.on_secondary_container : Config.md3.on_surface, mouse.pressed ? Md3.state.pressed : mouse.containsMouse ? Md3.state.hover : 0)
        radius: root.radius

        Behavior on color {
            Md3ColorAnimation {
                role: "state"
            }
        }
    }
    Row {
        id: content

        anchors.centerIn: parent
        spacing: Math.max(8, Math.round(root.iconSize * 0.45))

        Item {
            id: iconSlot

            anchors.verticalCenter: parent.verticalCenter
            height: root.iconSize
            visible: root.spinning || (root.iconName !== "")
            width: root.iconSize

            Md3Icon {
                anchors.centerIn: parent
                color: !root.enabled && root.dimWhenDisabled ? Config.md3.on_surface_variant : root.primary ? Config.md3.on_primary : root.destructive ? Config.md3.on_error_container : root.tonal ? Config.md3.on_secondary_container : Config.md3.on_surface
                name: root.iconName
                size: root.iconSize
                visible: !root.spinning && root.iconName !== ""
            }
            AnimatedSpinner {
                id: actionSpinner

                anchors.centerIn: parent
                color: root.primary ? Config.md3.on_primary : root.destructive ? Config.md3.on_error_container : root.tonal ? Config.md3.on_secondary_container : Config.md3.primary
                height: Math.max(16, root.iconSize - 2)
                lineWidth: 2
                running: root.spinning && root.visible
                visible: root.spinning
                width: Math.max(16, root.iconSize - 2)
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            color: !root.enabled && root.dimWhenDisabled ? Config.md3.on_surface_variant : root.primary ? Config.md3.on_primary : root.destructive ? Config.md3.on_error_container : root.tonal ? Config.md3.on_secondary_container : Config.md3.on_surface
            font.family: Config.fontName
            font.letterSpacing: Md3.typeScale.labelLarge.letterSpacing
            font.pixelSize: root.textPixelSize
            font.weight: root.textWeight
            text: root.text
            visible: !root.iconOnly && text !== ""
        }
    }
    MouseArea {
        id: mouse

        anchors.fill: parent
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: root.enabled
        hoverEnabled: true

        onClicked: root.clicked()
        onPressed: root.pressStarted()
        onReleased: root.pressEnded()
    }
    Md3ToolTip {
        id: actionToolTip

        text: root.tooltipText !== "" ? root.tooltipText : root.text
        visible: (root.iconOnly || root.tooltipText !== "") && mouse.containsMouse && actionToolTip.text !== ""
        x: Math.round((root.width - width) / 2)
        y: root.height + Md3.spacing.xs
    }
}
