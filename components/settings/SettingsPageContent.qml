import "../../"
import ".."
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

ScrollView {
    id: root

    readonly property int columnCount: 1
    property real maximumContentWidth: Md3.settings.columnWidth
    default property alias pageData: content.data
    property real pageSpacing: Md3.settings.groupGap
    property color scrollBarColor: Config.md3.primary

    signal movementStarted

    contentHeight: viewport.height
    contentWidth: availableWidth

    ScrollBar.horizontal: SlimScrollBar {
        accentColor: root.scrollBarColor
    }
    ScrollBar.vertical: SlimScrollBar {
        accentColor: root.scrollBarColor
    }

    Connections {
        function onMovementStarted() {
            root.movementStarted();
        }

        ignoreUnknownSignals: true
        target: root.contentItem
    }
    Item {
        id: viewport

        height: content.implicitHeight + 32
        width: root.availableWidth

        GridLayout {
            id: content

            anchors.horizontalCenter: parent.horizontalCenter
            columnSpacing: root.pageSpacing
            columns: root.columnCount
            rowSpacing: root.pageSpacing
            uniformCellWidths: true
            width: root.maximumContentWidth > 0 ? Math.min(parent.width, root.maximumContentWidth) : parent.width
        }
    }
}
