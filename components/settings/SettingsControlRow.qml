import "../../"
import ".."
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    default property alias contentData: controls.data
    property real controlWidth: 260
    property bool firstInGroup: true
    property real horizontalPadding: segmented ? Md3.settings.rowInset : Md3.spacing.xxs
    property string label: ""
    property bool lastInGroup: true
    property string note: ""
    property bool segmented: false
    property bool showDivider: true
    readonly property bool stacked: width < 560

    Layout.fillWidth: true
    Layout.minimumWidth: 0
    border.color: segmented ? Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.34 : 0.20) : "transparent"
    border.width: segmented ? 1 : 0
    bottomLeftRadius: segmented ? (lastInGroup ? 18 : 4) : 0
    bottomRightRadius: bottomLeftRadius
    color: segmented ? Config.md3.surface_container_low : "transparent"
    implicitHeight: row.implicitHeight + 2 * Md3.spacing.md + (segmented ? 2 * Md3.settings.verticalInset : 0)
    implicitWidth: 0
    topLeftRadius: segmented ? (firstInGroup ? 18 : 4) : 0
    topRightRadius: topLeftRadius

    Behavior on bottomLeftRadius {
        Md3NumberAnimation {
            role: "microSpatial"
        }
    }
    Behavior on topLeftRadius {
        Md3NumberAnimation {
            role: "microSpatial"
        }
    }

    GridLayout {
        id: row

        anchors.left: parent.left
        anchors.leftMargin: root.horizontalPadding
        anchors.right: parent.right
        anchors.rightMargin: root.horizontalPadding
        anchors.verticalCenter: parent.verticalCenter
        columnSpacing: Md3.spacing.lg
        columns: root.stacked ? 1 : 2
        rowSpacing: Md3.spacing.sm

        SettingsLabelBlock {
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            headline: root.label
            supportingText: root.note
        }
        RowLayout {
            id: controls

            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            Layout.maximumWidth: root.stacked ? Infinity : root.controlWidth
            Layout.minimumWidth: 0
            Layout.preferredWidth: root.stacked ? 0 : root.controlWidth
            spacing: Md3.spacing.xs
        }
    }
    Rectangle {
        anchors.bottom: parent.bottom
        color: Config.alpha(Config.md3.outline_variant, 0.32)
        height: 1
        visible: root.showDivider && !root.segmented
        width: parent.width
    }
}
