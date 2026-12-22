import "../../"
import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ColumnLayout {
    id: root

    property color accentColor: Config.md3.primary
    property bool compact: false
    property string emptyText: ""
    required property string kind
    property alias model: list.model
    property string note: ""
    readonly property bool scrolling: list.moving || scrollBar.pressed
    required property string title

    signal actionRequested(string name, string action)
    signal toggleRequested(string path, bool enabled)

    Layout.fillHeight: true
    Layout.fillWidth: true
    Layout.minimumHeight: 0
    Layout.minimumWidth: 0
    Layout.preferredHeight: 1
    spacing: 10

    SettingsLabelBlock {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        emphasized: true
        headline: root.title
        headlineColor: root.accentColor
        headlineSize: 15
        supportingText: root.compact ? "" : root.note
        visible: root.title !== "" || (!root.compact && root.note !== "")
    }
    Item {
        Layout.fillHeight: true
        Layout.fillWidth: true
        Layout.minimumHeight: 0
        Layout.preferredHeight: 1
        clip: true

        ListView {
            id: list

            anchors.fill: parent
            bottomMargin: 12
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            flickableDirection: Flickable.VerticalFlick
            interactive: true
            reuseItems: true
            spacing: 3

            ScrollBar.vertical: SlimScrollBar {
                id: scrollBar

                accentColor: root.accentColor
            }
            delegate: StartupServiceRow {
                id: serviceRow

                required property int index

                firstInGroup: index === 0
                height: 68
                kind: root.kind
                lastInGroup: index === list.count - 1
                width: Math.max(0, list.width - (scrollBar.visible ? scrollBar.width + 6 : 0))

                onActionRequested: action => root.actionRequested(serviceRow.modelData.name, action)
                onToggleRequested: enabled => root.toggleRequested(serviceRow.modelData.path, enabled)
            }
        }
        Rectangle {
            anchors.fill: parent
            border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.34 : 0.20)
            border.width: 1
            color: Config.md3.surface_container_low
            radius: 18
            visible: list.count === 0

            SettingsEmptyState {
                accentColor: root.accentColor
                anchors.centerIn: parent
                height: implicitHeight
                scale: Math.min(1, parent.height / Math.max(1, implicitHeight))
                text: root.emptyText
                width: parent.width
            }
        }
    }
}
