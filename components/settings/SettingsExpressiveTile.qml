import "../../"
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    default property alias contentData: innerColumn.data
    property real contentMarginHorizontal: Md3.settings.rowInset
    property real contentMarginVertical: 14
    property real contentSpacing: Md3.spacing.sm
    property bool firstInGroup: true
    property bool hovered: tileHover.hovered
    property bool interactive: false
    property bool lastInGroup: true
    property bool pressed: false
    property bool segmented: true
    property color tileColor: Config.md3.surface_container_low

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.34 : 0.20)
    border.width: 1
    bottomLeftRadius: segmented ? (lastInGroup ? 18 : 4) : 16
    bottomRightRadius: bottomLeftRadius
    color: interactive ? (pressed ? Config.md3.surface_container_high : hovered ? Config.md3.surface_container : tileColor) : tileColor
    implicitHeight: innerColumn.implicitHeight + contentMarginVertical * 2
    implicitWidth: 0
    opacity: enabled ? 1 : Md3.state.disabledContent
    topLeftRadius: segmented ? (firstInGroup ? 18 : 4) : 16
    topRightRadius: topLeftRadius

    Behavior on bottomLeftRadius {
        Md3NumberAnimation {
            role: "microSpatial"
        }
    }
    Behavior on color {
        Md3ColorAnimation {
            role: "state"
        }
    }
    Behavior on topLeftRadius {
        Md3NumberAnimation {
            role: "microSpatial"
        }
    }

    HoverHandler {
        id: tileHover

        blocking: false
        enabled: root.interactive
    }
    ColumnLayout {
        id: innerColumn

        anchors.bottomMargin: root.contentMarginVertical
        anchors.fill: parent
        anchors.leftMargin: root.contentMarginHorizontal
        anchors.rightMargin: root.contentMarginHorizontal
        anchors.topMargin: root.contentMarginVertical
        spacing: root.contentSpacing
    }
}
