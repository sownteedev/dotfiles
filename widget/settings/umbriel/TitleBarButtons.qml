pragma ComponentBehavior: Bound
import "../../../"
import "../../../components"
import QtQuick
import QtQuick.Layouts

SettingsControlRow {
    id: root

    required property var buttons
    required property bool buttonsOnLeft
    required property var choices
    readonly property int destination: Math.max(0, Math.min(buttons.length - 1, origin + Math.round(direction * offset / pitch)))
    readonly property int direction: buttonsOnLeft ? -1 : 1
    property string dragged: ""
    readonly property var hiddenButtons: choices.filter(name => !buttons.includes(name))
    readonly property int hiddenWidth: hiddenButtons.length ? hiddenButtons.length * pitch + 6 : 0
    property real offset: 0
    readonly property int origin: buttons.indexOf(dragged)
    readonly property int pitch: 44

    signal edited(var order)

    function move(from, to) {
        if (from < 0 || to < 0 || to >= buttons.length || from === to)
            return;
        const order = buttons.slice();
        order.splice(to, 0, order.splice(from, 1)[0]);
        edited(order);
    }
    function slot(index) {
        if (origin >= 0 && index !== origin) {
            if (index > origin && index <= destination)
                return index - 1;
            if (index < origin && index >= destination)
                return index + 1;
        }
        return index;
    }

    controlWidth: 300
    showDivider: false

    Item {
        id: strip

        Layout.fillWidth: true
        Layout.preferredHeight: 52

        Rectangle {
            border.color: Config.alpha(Config.md3.outline_variant, 0.55)
            color: Config.md3.surface_container
            height: strip.height
            radius: Md3.shape.medium
            width: strip.width - root.hiddenWidth
            x: root.buttonsOnLeft ? root.hiddenWidth : 0

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 14 + (root.buttonsOnLeft ? root.buttons.length * root.pitch : 0)
                anchors.right: parent.right
                anchors.rightMargin: 14 + (root.buttonsOnLeft ? 0 : root.buttons.length * root.pitch)
                anchors.verticalCenter: parent.verticalCenter
                color: Config.md3.on_surface_variant
                elide: Text.ElideRight
                font.family: Config.fontName
                font.pixelSize: Md3.typeScale.bodyMedium.size
                horizontalAlignment: root.buttonsOnLeft ? Text.AlignRight : Text.AlignLeft
                text: qsTr("Window title")
            }
        }
        Repeater {
            model: root.choices

            delegate: Rectangle {
                id: button

                readonly property int distance: shown ? root.hiddenWidth + 6 + (root.buttons.length - 1 - root.slot(position)) * root.pitch : (root.hiddenButtons.length - 1 - root.hiddenButtons.indexOf(modelData)) * root.pitch
                readonly property bool lifted: root.dragged === modelData
                required property string modelData
                readonly property int position: root.buttons.indexOf(modelData)
                readonly property bool shown: position >= 0
                readonly property string title: ({
                        minimize: qsTr("Minimize"),
                        maximize: qsTr("Maximize"),
                        close: qsTr("Close")
                    })[modelData] ?? modelData

                function toggle() {
                    root.edited(shown ? root.buttons.filter(name => name !== modelData) : root.buttons.concat([modelData]));
                }

                Accessible.checked: shown
                Accessible.description: root.note
                Accessible.name: title
                Accessible.role: Accessible.CheckBox
                activeFocusOnTab: true
                anchors.verticalCenter: parent.verticalCenter
                border.color: activeFocus ? Config.md3.primary : shown ? "transparent" : Config.md3.outline_variant
                border.width: activeFocus ? 2 : 1
                color: lifted ? Config.md3.primary : pointer.containsMouse ? Config.md3.secondary_container : shown ? Config.md3.surface_container_highest : "transparent"
                height: 40
                objectName: "titleBarButton." + modelData
                radius: Md3.shape.small
                width: 40
                x: (root.buttonsOnLeft ? distance : strip.width - width - distance) + (lifted ? root.offset : 0)
                z: lifted ? 1 : 0

                Behavior on color {
                    Md3ColorAnimation {
                        role: "state"
                    }
                }
                Behavior on x {
                    enabled: root.dragged !== "" && !button.lifted

                    Md3NumberAnimation {
                        role: "microSpatial"
                    }
                }

                Accessible.onPressAction: toggle()
                Keys.onLeftPressed: root.move(position, position - root.direction)
                Keys.onReturnPressed: toggle()
                Keys.onRightPressed: root.move(position, position + root.direction)
                Keys.onSpacePressed: toggle()

                Md3Icon {
                    anchors.centerIn: parent
                    color: button.lifted ? Config.md3.on_primary : pointer.containsMouse ? Config.md3.on_secondary_container : button.shown ? Config.md3.on_surface : Config.md3.on_surface_variant
                    name: "window-" + button.modelData + "-symbolic"
                    size: 20
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    color: Config.md3.primary_container
                    height: 16
                    radius: 8
                    visible: !button.shown
                    width: 16

                    Md3Icon {
                        anchors.centerIn: parent
                        color: Config.md3.on_primary_container
                        name: "add"
                        size: 14
                    }
                }
                MouseArea {
                    id: pointer

                    property real startX: 0

                    anchors.fill: parent
                    cursorShape: button.lifted ? Qt.ClosedHandCursor : button.shown && root.buttons.length > 1 ? Qt.OpenHandCursor : Qt.PointingHandCursor
                    hoverEnabled: true

                    onCanceled: {
                        root.dragged = "";
                        root.offset = 0;
                    }
                    onPositionChanged: mouse => {
                        if (!pressed || !button.shown || root.buttons.length < 2)
                            return;
                        const delta = mapToItem(strip, mouse.x, mouse.y).x - startX;
                        if (!button.lifted && Math.abs(delta) < Qt.styleHints.startDragDistance)
                            return;
                        root.dragged = button.modelData;
                        const step = root.direction * root.pitch;
                        root.offset = step * Math.max(-button.position, Math.min(root.buttons.length - 1 - button.position, delta / step));
                    }
                    onPressed: mouse => startX = mapToItem(strip, mouse.x, mouse.y).x
                    onReleased: {
                        if (button.lifted) {
                            const target = root.destination;
                            root.dragged = "";
                            root.offset = 0;
                            root.move(button.position, target);
                        } else if (containsMouse) {
                            button.toggle();
                        }
                    }
                }
                Md3ToolTip {
                    text: button.shown ? qsTr("Hide %1").arg(button.title) : qsTr("Show %1").arg(button.title)
                    visible: pointer.containsMouse && root.dragged === "" && !pointer.pressed
                }
            }
        }
    }
}
