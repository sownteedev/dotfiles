import "../../"
import ".."
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root

    property color accentColor: Config.md3.primary
    default property alias contentData: listColumn.data
    property string iconName: ""
    property string note: ""
    property bool showHeader: true
    property string title: ""

    function updateCorners() {
        const tiles = listColumn.visibleChildren.filter(child => typeof child.segmented === "boolean");
        for (let index = 0; index < tiles.length; ++index) {
            tiles[index].segmented = true;
            tiles[index].firstInGroup = index === 0;
            tiles[index].lastInGroup = index === tiles.length - 1;
        }
    }

    Layout.alignment: Qt.AlignTop
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    implicitWidth: 0
    spacing: Md3.settings.headerGap

    Component.onCompleted: updateCorners()

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        spacing: 12
        visible: root.showHeader && (root.title !== "" || root.note !== "")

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
        id: listColumn

        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: Md3.settings.rowGap
        visible: children.length > 0

        onVisibleChildrenChanged: root.updateCorners()
    }
}
