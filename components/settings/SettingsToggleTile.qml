import "../../"
import ".."
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property bool checked: false
    property bool firstInGroup: true
    property real horizontalPadding: segmented ? Md3.settings.rowInset : Md3.settings.editorInset
    property color iconColor: Config.md3.primary
    property string iconName: ""
    property string label: ""
    property bool lastInGroup: true
    property string note: ""
    property bool segmented: false
    property bool updateCheckedInternally: true

    signal toggled(bool checked)

    function requestToggle() {
        if (!enabled)
            return;
        var nextChecked = !checked;
        if (updateCheckedInternally)
            checked = nextChecked;
        toggled(nextChecked);
    }

    Accessible.checked: checked
    Accessible.description: note
    Accessible.name: label
    Accessible.role: Accessible.CheckBox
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
        if (tileMouse.pressed)
            return Config.md3.surface_container_high;
        if (tileMouse.containsMouse)
            return Config.md3.surface_container;
        return "transparent";
    }
    implicitHeight: Math.max(54, labelBlock.implicitHeight + 20) + (segmented ? 2 * Md3.settings.verticalInset : 0)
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

    Accessible.onPressAction: requestToggle()
    Keys.onReturnPressed: event => {
        requestToggle();
        event.accepted = true;
    }
    Keys.onSpacePressed: event => {
        requestToggle();
        event.accepted = true;
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.horizontalPadding
        anchors.rightMargin: root.horizontalPadding
        spacing: 14

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredHeight: 38
            Layout.preferredWidth: 38
            color: Config.alpha(root.iconColor, Config.lightTheme ? 0.14 : 0.16)
            radius: 11
            visible: root.iconName !== ""

            Md3Icon {
                anchors.centerIn: parent
                color: root.iconColor
                filled: root.checked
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
        ToggleSwitch {
            id: toggleControl

            Accessible.ignored: true
            Layout.alignment: Qt.AlignVCenter
            checked: root.checked
            hovered: {
                var pointer = toggleControl.mapFromItem(tileMouse, tileMouse.mouseX, tileMouse.mouseY);
                return tileMouse.containsMouse && pointer.x >= 0 && pointer.x < toggleControl.width && pointer.y >= 0 && pointer.y < toggleControl.height;
            }
            interactive: false
            pressed: tileMouse.pressed && hovered
        }
    }
    MouseArea {
        id: tileMouse

        anchors.fill: parent
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        enabled: root.enabled
        hoverEnabled: true

        onClicked: {
            root.focus = false;
            root.requestToggle();
        }
    }
}
