import ".."
import "../../"
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property color accentColor: Config.md3.primary
    property real controlWidth: 200
    property bool firstInGroup: true
    property real horizontalPadding: segmented ? Md3.settings.rowInset : Md3.settings.editorInset
    property string iconName: ""
    property string label: ""
    property bool lastInGroup: true
    property string note: ""
    property bool segmented: false
    property bool showDivider: false
    readonly property bool stacked: width < 520
    property color valueBadgeColor: "transparent"
    property string valueText: ""

    signal clicked(var sourceItem)

    function activate() {
        if (!enabled)
            return;

        clicked(selectorButton);
    }

    Accessible.description: note
    Accessible.name: qsTr("%1: %2").arg(label).arg(valueText)
    Accessible.role: Accessible.ComboBox
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    activeFocusOnTab: true
    border.color: segmented ? Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.34 : 0.20) : "transparent"
    border.width: segmented ? 1 : 0
    bottomLeftRadius: segmented ? (lastInGroup ? 18 : 4) : Md3.shape.medium
    bottomRightRadius: bottomLeftRadius
    color: {
        if (segmented) {
            if (tileMouse.pressed)
                return Config.md3.surface_container_high;
            if (tileMouse.containsMouse)
                return Config.md3.surface_container;
            return Config.md3.surface_container_low;
        }
        if (tileMouse.containsMouse)
            return Config.md3.surface_container;
        return "transparent";
    }
    implicitHeight: Math.max(56, row.implicitHeight + 22) + (segmented ? 2 * Md3.settings.verticalInset : 0)
    implicitWidth: 0
    opacity: enabled ? 1 : Md3.state.disabledContent
    topLeftRadius: segmented ? (firstInGroup ? 18 : 4) : Md3.shape.medium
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
    Behavior on opacity {
        enabled: root.visible

        NumberAnimation {
            duration: Config.animationDuration(Md3.motion.short2)
        }
    }
    Behavior on topLeftRadius {
        Md3NumberAnimation {
            role: "microSpatial"
        }
    }

    Accessible.onPressAction: activate()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space || event.key === Qt.Key_Down) {
            activate();
            event.accepted = true;
        }
    }

    GridLayout {
        id: row

        anchors.left: parent.left
        anchors.leftMargin: root.horizontalPadding
        anchors.right: parent.right
        anchors.rightMargin: root.horizontalPadding
        anchors.verticalCenter: parent.verticalCenter
        columnSpacing: Md3.spacing.md
        columns: root.stacked ? 1 : 2
        rowSpacing: Md3.spacing.xs

        RowLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredWidth: 0
            spacing: 12

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredHeight: 38
                Layout.preferredWidth: 38
                color: Config.alpha(root.accentColor, Config.lightTheme ? 0.14 : 0.16)
                radius: 11
                visible: root.iconName !== ""

                Md3Icon {
                    anchors.centerIn: parent
                    color: root.accentColor
                    name: root.iconName
                    size: 22
                }
            }
            SettingsLabelBlock {
                id: labelBlock

                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                headline: root.label
                supportingText: root.note
            }
        }
        Rectangle {
            id: selectorButton

            readonly property bool hovered: tileMouse.containsMouse && selectorButton.contains(selectorButton.mapFromItem(tileMouse, tileMouse.mouseX, tileMouse.mouseY))

            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: root.stacked
            Layout.maximumWidth: root.stacked ? Infinity : root.controlWidth
            Layout.minimumWidth: 0
            Layout.preferredHeight: 40
            Layout.preferredWidth: root.stacked ? 0 : root.controlWidth
            border.color: hovered ? Config.alpha(root.accentColor, 0.55) : Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.65 : 0.50)
            border.width: 1
            color: tileMouse.pressed && hovered ? Config.md3.surface_container_highest : Config.md3.surface_container_high
            radius: 11

            Behavior on border.color {
                Md3ColorAnimation {
                    role: "state"
                }
            }
            Behavior on color {
                Md3ColorAnimation {
                    role: "state"
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 13
                anchors.rightMargin: 10
                spacing: 8

                Rectangle {
                    Layout.preferredHeight: 8
                    Layout.preferredWidth: 8
                    color: root.valueBadgeColor
                    radius: 4
                    visible: root.valueBadgeColor.a > 0
                }
                Text {
                    Layout.fillWidth: true
                    color: Config.md3.on_surface
                    elide: Text.ElideRight
                    font.family: Config.fontName
                    font.letterSpacing: Md3.typeScale.labelLarge.letterSpacing
                    font.pixelSize: Md3.typeScale.labelLarge.size
                    font.weight: Font.Medium
                    horizontalAlignment: Text.AlignLeft
                    renderType: Text.NativeRendering
                    text: root.valueText
                }
                Md3Icon {
                    Layout.preferredHeight: 20
                    Layout.preferredWidth: 20
                    color: Config.md3.on_surface_variant
                    name: "expand_more"
                    size: 20
                }
            }
        }
    }
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.leftMargin: root.horizontalPadding
        anchors.right: parent.right
        anchors.rightMargin: root.horizontalPadding
        color: Config.alpha(Config.md3.outline_variant, 0.32)
        height: 1
        visible: root.showDivider && !root.segmented
    }
    MouseArea {
        id: tileMouse

        anchors.fill: parent
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: root.enabled
        hoverEnabled: true

        onClicked: root.activate()
    }
}
