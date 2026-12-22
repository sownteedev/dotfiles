import QtQuick
import "LauncherFileTypes.js" as FileTypes

Item {
    id: root

    readonly property color accent: FileTypes.colorFor(label)
    required property string fileName
    required property string fontFamily
    readonly property string label: FileTypes.labelFor(fileName)

    implicitHeight: 50
    implicitWidth: 50

    Rectangle {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 1
        color: "#38000000"
        height: 46
        radius: 8
        width: 38
    }
    Rectangle {
        id: paper

        anchors.centerIn: parent
        height: 44
        radius: 7
        width: 36

        gradient: Gradient {
            GradientStop {
                color: "#ffffff"
                position: 0
            }
            GradientStop {
                color: "#f2f4f7"
                position: 0.6
            }
        }

        Rectangle {
            color: "#bfc4ca"
            height: 2
            radius: 1
            width: 18
            x: 7
            y: 9
        }
        Rectangle {
            color: "#d3d7dc"
            height: 2
            radius: 1
            width: 22
            x: 7
            y: 15
        }
        Rectangle {
            anchors.bottom: parent.bottom
            bottomLeftRadius: paper.radius
            bottomRightRadius: paper.radius
            height: 18
            width: parent.width

            gradient: Gradient {
                GradientStop {
                    color: Qt.lighter(root.accent, 1.08)
                    position: 0
                }
                GradientStop {
                    color: Qt.darker(root.accent, 1.09)
                    position: 1
                }
            }

            Text {
                anchors.fill: parent
                anchors.leftMargin: 2
                anchors.rightMargin: 2
                color: "white"
                font.family: root.fontFamily
                font.pixelSize: 11
                font.weight: Font.Bold
                fontSizeMode: Text.HorizontalFit
                horizontalAlignment: Text.AlignHCenter
                minimumPixelSize: 7
                text: root.label
                textFormat: Text.PlainText
                verticalAlignment: Text.AlignVCenter
            }
        }
    }
}
