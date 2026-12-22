import "../../"
import ".."
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property bool active: false
    property bool compact: false
    property bool dense: false
    property bool expandable: false
    property bool expanded: false
    property bool firstInGroup: true
    property bool iconBadge: false
    property color iconColor: Config.md3.primary
    property color iconForegroundColor: Config.md3.on_primary
    property string iconName: ""
    readonly property real iconSize: rail ? 24 : iconBadge ? 22 : compact ? 22 : 22
    property url iconSource: ""
    readonly property real iconViewportSize: iconBadge ? 40 : compact ? 28 : 24
    property bool indented: false
    property bool lastInGroup: true
    property bool rail: false
    property string subtitle: ""
    property string text: ""

    signal clicked

    Accessible.description: root.subtitle
    Accessible.name: root.text
    Accessible.role: Accessible.Button
    activeFocusOnTab: true
    border.color: "transparent"
    border.width: 0
    color: "transparent"
    implicitHeight: rail ? 56 : compact ? 44 : subtitle !== "" ? (dense ? 56 : 64) : 44
    radius: Md3.shape.full

    Accessible.onPressAction: {
        if (root.enabled)
            root.clicked();
    }
    Keys.onReturnPressed: event => {
        root.clicked();
        event.accepted = true;
    }
    Keys.onSpacePressed: event => {
        root.clicked();
        event.accepted = true;
    }

    // --- Material 3 Navigation Drawer Pill Layout ---
    Rectangle {
        id: navBackground

        anchors.centerIn: parent
        color: root.active ? Config.md3.secondary_container : (mouse.pressed ? Config.md3.surface_container_high : mouse.containsMouse ? Config.md3.surface_container_low : "transparent")
        height: root.compact ? width : root.height
        radius: root.compact ? height / 2 : root.radius
        visible: !root.rail
        width: root.compact ? Math.min(root.width, root.height) : root.width

        Behavior on color {
            Md3ColorAnimation {
                role: "state"
            }
        }
    }
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.compact ? (root.width - root.iconViewportSize) / 2 : 14
        anchors.rightMargin: root.compact ? (root.width - root.iconViewportSize) / 2 : 14
        spacing: 12
        visible: !root.rail

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredHeight: root.iconViewportSize
            Layout.preferredWidth: root.iconViewportSize
            color: root.iconBadge ? Config.alpha(root.iconColor, Config.lightTheme ? 0.14 : 0.16) : "transparent"
            radius: root.iconBadge ? 12 : 0
            visible: root.iconName !== "" || root.iconSource.toString() !== ""

            Image {
                Accessible.ignored: true
                anchors.centerIn: parent
                fillMode: Image.PreserveAspectFit
                height: width
                source: root.iconSource
                sourceSize: Qt.size(width, height)
                visible: root.iconSource.toString() !== ""
                width: root.iconSize
            }
            Md3Icon {
                anchors.centerIn: parent
                color: root.active ? Config.md3.on_secondary_container : (root.iconBadge ? root.iconColor : mouse.containsMouse ? Config.md3.on_surface : Config.md3.on_surface_variant)
                filled: root.active || root.iconBadge
                name: root.iconName
                size: root.iconSize
                visible: root.iconSource.toString() === ""

                Behavior on color {
                    Md3ColorAnimation {
                        role: "state"
                    }
                }
            }
        }
        ColumnLayout {
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 2
            visible: !root.compact

            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                color: root.active ? Config.md3.on_secondary_container : Config.md3.on_surface
                elide: Text.ElideRight
                font.family: Config.fontName
                font.letterSpacing: Md3.typeScale.labelLarge.letterSpacing
                font.pixelSize: 14
                font.weight: root.active ? Font.DemiBold : Font.Medium
                text: root.text

                Behavior on color {
                    Md3ColorAnimation {
                        role: "state"
                    }
                }
            }
            Text {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                color: root.active ? Config.alpha(Config.md3.on_secondary_container, 0.78) : Config.md3.on_surface_variant
                elide: Text.ElideRight
                font.family: Config.fontName
                font.letterSpacing: Md3.typeScale.bodySmall.letterSpacing
                font.pixelSize: 12
                maximumLineCount: 1
                text: root.subtitle
                visible: text !== ""
            }
        }
        Md3Icon {
            Layout.alignment: Qt.AlignVCenter
            color: root.active ? Config.md3.on_secondary_container : Config.md3.on_surface_variant
            name: root.expanded ? "expand_more" : "chevron_right"
            size: 20
            visible: root.expandable && !root.compact
        }
    }

    // --- Material 3 Navigation Rail Layout (Compact Pill + Label) ---
    Item {
        id: railItem

        anchors.fill: parent
        visible: root.rail

        Rectangle {
            id: railPill

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 2
            color: root.active ? Config.md3.secondary_container : (mouse.pressed ? Config.md3.surface_container_high : mouse.containsMouse ? Config.md3.surface_container_low : "transparent")
            height: 32
            radius: height / 2
            width: 56

            Behavior on color {
                Md3ColorAnimation {
                    role: "state"
                }
            }

            Image {
                Accessible.ignored: true
                anchors.centerIn: parent
                fillMode: Image.PreserveAspectFit
                height: 22
                source: root.iconSource
                sourceSize: Qt.size(22, 22)
                visible: root.iconSource.toString() !== ""
                width: 22
            }
            Md3Icon {
                anchors.centerIn: parent
                color: root.active ? Config.md3.on_secondary_container : (mouse.containsMouse ? Config.md3.on_surface : Config.md3.on_surface_variant)
                filled: root.active
                name: root.iconName
                size: 24
                visible: root.iconSource.toString() === ""

                Behavior on color {
                    Md3ColorAnimation {
                        role: "state"
                    }
                }
            }
        }
        Text {
            id: railLabel

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: railPill.bottom
            anchors.topMargin: 4
            color: root.active ? Config.md3.on_surface : Config.md3.on_surface_variant
            elide: Text.ElideRight
            font.family: Config.fontName
            font.letterSpacing: Md3.typeScale.labelMedium.letterSpacing
            font.pixelSize: 11
            font.weight: root.active ? Font.DemiBold : Font.Medium
            horizontalAlignment: Text.AlignHCenter
            maximumLineCount: 1
            text: root.text
            width: Math.max(0, parent.width - 4)

            Behavior on color {
                Md3ColorAnimation {
                    role: "state"
                }
            }
        }
    }
    MouseArea {
        id: mouse

        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true

        onClicked: root.clicked()
    }
    Md3ToolTip {
        id: compactToolTip

        text: root.text
        visible: (root.rail ? (mouse.containsMouse && railLabel.truncated) : (root.compact && mouse.containsMouse && root.text !== ""))
        x: root.width + 8
        y: (root.height - height) / 2
    }
}
