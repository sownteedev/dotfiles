import "../../"
import ".."
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property color accentColor: Config.md3.primary
    property bool actionEnabled: true
    property string actionIcon: ""
    property string actionText: ""
    property bool actionVisible: false
    default property alias contentData: details.data
    property string iconName: "application-x-executable-symbolic"
    property string note: ""
    property color statusColor: Config.md3.secondary
    property string statusIcon: ""
    property string statusText: ""
    property string title: ""

    signal actionClicked

    Accessible.name: title
    Accessible.role: Accessible.Grouping
    Layout.alignment: Qt.AlignTop
    Layout.fillWidth: true
    border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.36 : 0.22)
    border.width: 1
    color: Config.md3.surface_container_low
    implicitHeight: body.implicitHeight + 36
    radius: 20

    ColumnLayout {
        id: body

        anchors.left: parent.left
        anchors.leftMargin: Md3.settings.rowInset
        anchors.right: parent.right
        anchors.rightMargin: Md3.settings.rowInset
        anchors.top: parent.top
        anchors.topMargin: 18
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredHeight: 44
                Layout.preferredWidth: 44
                color: Config.alpha(root.accentColor, Config.lightTheme ? 0.14 : 0.16)
                radius: 13

                Md3Icon {
                    anchors.centerIn: parent
                    color: root.accentColor
                    filled: true
                    name: root.iconName
                    size: 24
                }
            }
            SettingsLabelBlock {
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                emphasized: true
                headline: root.title
                headlineSize: 15
                supportingText: root.note
            }
            Rectangle {
                Accessible.name: root.statusText
                Accessible.role: Accessible.StaticText
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredHeight: 30
                Layout.preferredWidth: statusRow.implicitWidth + 20
                border.color: Config.alpha(root.statusColor, 0.28)
                border.width: 1
                color: Config.alpha(root.statusColor, Config.lightTheme ? 0.12 : 0.15)
                radius: Md3.shape.full
                visible: root.statusText !== "" || root.statusIcon !== ""

                Row {
                    id: statusRow

                    anchors.centerIn: parent
                    spacing: 6

                    Md3Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.statusColor
                        filled: true
                        name: root.statusIcon
                        size: 16
                        visible: root.statusIcon !== ""
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.statusColor
                        font.family: Config.fontName
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        text: root.statusText
                        visible: text !== ""
                    }
                }
            }
            SettingsActionButton {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredHeight: 38
                enabled: root.actionEnabled
                iconName: root.actionIcon
                iconOnly: root.actionText === ""
                text: root.actionText
                tonal: true
                visible: root.actionVisible && (root.actionIcon !== "" || root.actionText !== "")

                onClicked: root.actionClicked()
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Config.alpha(Config.md3.outline_variant, 0.24)
            visible: details.children.length > 0
        }
        ColumnLayout {
            id: details

            Layout.fillWidth: true
            spacing: 12
            visible: children.length > 0
        }
    }
}
