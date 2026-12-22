import "../../"
import ".."
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property color accentColor: Config.md3.secondary
    property bool compact: false
    default property alias contentData: body.data
    property real contentSpacing: compact ? Md3.spacing.sm : Md3.spacing.md
    readonly property real headerOffset: headerOutside && showHeader ? externalHeader.implicitHeight + Md3.spacing.sm : 0
    property bool headerOutside: false
    property string iconName: ""
    property string note: ""
    property bool showHeader: true
    property string title: ""

    Layout.alignment: Qt.AlignTop
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    border.color: headerOutside ? "transparent" : Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.36 : 0.22)
    border.width: headerOutside ? 0 : 1
    color: headerOutside ? "transparent" : Config.md3.surface_container_low
    implicitHeight: body.implicitHeight + 2 * (compact ? Md3.spacing.md : Md3.spacing.md + 2) + headerOffset
    implicitWidth: 0
    radius: 20

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: root.headerOffset
        border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.36 : 0.22)
        border.width: 1
        color: Config.md3.surface_container_low
        radius: root.radius
        visible: root.headerOutside
    }
    RowLayout {
        id: externalHeader

        anchors.left: parent.left
        anchors.leftMargin: 4
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.top: parent.top
        spacing: 12
        visible: root.headerOutside && root.showHeader

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredHeight: 40
            Layout.preferredWidth: 40
            color: Config.alpha(root.accentColor, Config.lightTheme ? 0.14 : 0.16)
            radius: Md3.shape.medium
            visible: root.iconName !== ""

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
            headlineColor: root.accentColor
            headlineRole: "titleMedium"
            headlineSize: 15
            supportingText: root.note
        }
    }
    ColumnLayout {
        id: body

        anchors.bottomMargin: root.compact ? Md3.spacing.md : Md3.spacing.md + 2
        anchors.fill: parent
        anchors.leftMargin: root.compact ? Md3.spacing.md + 2 : Md3.spacing.md + 4
        anchors.rightMargin: root.compact ? Md3.spacing.md + 2 : Md3.spacing.md + 4
        anchors.topMargin: (root.compact ? Md3.spacing.md : Md3.spacing.md + 2) + root.headerOffset
        spacing: root.contentSpacing

        RowLayout {
            Layout.fillWidth: true
            spacing: Md3.spacing.sm
            visible: root.showHeader && !root.headerOutside

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredHeight: 40
                Layout.preferredWidth: 40
                color: Config.alpha(root.accentColor, Config.lightTheme ? 0.14 : 0.16)
                radius: Md3.shape.medium
                visible: root.iconName !== ""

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
                supportingText: root.note
            }
        }
    }
}
