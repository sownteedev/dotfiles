pragma ComponentBehavior: Bound
import "../../../"
import "../../../components"
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

SettingsControlRow {
    id: root

    required property var choices
    required property var selected

    signal edited(var types)

    controlWidth: 398
    showDivider: false

    RowLayout {
        Accessible.name: root.label
        Accessible.role: Accessible.Grouping
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Md3.spacing.xxs

        Repeater {
            model: root.choices

            delegate: AbstractButton {
                id: option

                required property int index
                readonly property color ink: selected ? Config.md3.on_primary_container : Config.md3.on_surface_variant
                required property string modelData
                readonly property bool selected: root.selected.includes(modelData)

                Accessible.checked: selected
                Accessible.name: text
                Accessible.role: Accessible.CheckBox
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: 44
                Layout.preferredWidth: 1
                focusPolicy: Qt.TabFocus
                hoverEnabled: true
                objectName: "fullscreenType." + modelData
                text: ({
                        tiled: qsTr("Tiled"),
                        floating: qsTr("Floating"),
                        pinned: qsTr("Pinned")
                    })[modelData] ?? modelData

                background: Rectangle {
                    border.color: option.visualFocus ? Config.md3.primary : option.hovered ? Config.md3.outline : "transparent"
                    border.width: option.visualFocus ? 2 : 1
                    bottomLeftRadius: topLeftRadius
                    bottomRightRadius: topRightRadius
                    color: option.selected ? Config.md3.primary_container : Config.md3.surface_container_high
                    topLeftRadius: option.index === 0 ? height / 2 : Md3.spacing.xxs
                    topRightRadius: option.index === root.choices.length - 1 ? height / 2 : Md3.spacing.xxs

                    Behavior on color {
                        Md3ColorAnimation {
                            role: "state"
                        }
                    }
                }
                contentItem: Item {
                    Row {
                        anchors.centerIn: parent
                        scale: option.down ? 0.95 : 1
                        spacing: 6

                        Behavior on scale {
                            Md3NumberAnimation {
                                role: "microSpatial"
                            }
                        }

                        Md3Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            color: option.ink
                            name: ({
                                    tiled: "grid_view",
                                    floating: "select_window",
                                    pinned: "push_pin"
                                })[option.modelData] ?? "desktop_windows"
                            size: 19
                            visible: option.width >= 116
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            color: option.ink
                            font.family: Config.fontName
                            font.pixelSize: Md3.typeScale.labelLarge.size
                            font.weight: Font.DemiBold
                            text: option.text
                        }
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            border.color: option.selected ? "transparent" : Config.md3.outline
                            border.width: 1
                            color: option.selected ? Config.md3.primary : "transparent"
                            height: 16
                            radius: 5
                            width: 16

                            Md3Icon {
                                anchors.centerIn: parent
                                color: Config.md3.on_primary
                                name: "check"
                                size: 14
                                visible: option.selected
                                weight: 700
                            }
                        }
                    }
                }

                Keys.onReturnPressed: click()
                onClicked: root.edited(root.choices.filter(type => type === modelData ? !selected : root.selected.includes(type)))

                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }
            }
        }
    }
}
