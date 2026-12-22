import "../../"
import ".."
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts

Rectangle {
    id: root

    property color accentColor: Config.md3.primary
    property bool applyOnRelease: false
    readonly property real currentValue: Number(slider.value.toPrecision(12))
    property bool dimWhenDisabled: true
    property bool firstInGroup: true
    property real from: 0
    property real horizontalPadding: segmented ? Md3.settings.rowInset : Md3.spacing.xxs
    property string label: ""
    property bool lastInGroup: true
    property string note: ""
    property bool segmented: false
    property real stepSize: 0.01
    property real to: 1
    property real value: 0
    property string valueText: ""

    signal edited(real value)

    function restoreValue() {
        slider.value = Qt.binding(() => root.value);
    }

    Accessible.description: note
    Accessible.name: label
    Accessible.role: Accessible.Slider
    Layout.fillWidth: true
    Layout.minimumWidth: 0
    border.color: segmented ? Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.34 : 0.20) : "transparent"
    border.width: segmented ? 1 : 0
    bottomLeftRadius: segmented ? (lastInGroup ? 18 : 4) : Md3.shape.medium
    bottomRightRadius: bottomLeftRadius
    color: segmented ? Config.md3.surface_container_low : "transparent"
    implicitHeight: Math.max(80, sliderColumn.implicitHeight + 16) + (segmented ? 2 * Md3.settings.verticalInset : 0)
    opacity: enabled || !dimWhenDisabled ? 1 : Md3.state.disabledContent
    topLeftRadius: segmented ? (firstInGroup ? 18 : 4) : Md3.shape.medium
    topRightRadius: topLeftRadius

    Behavior on bottomLeftRadius {
        Md3NumberAnimation {
            role: "microSpatial"
        }
    }
    Behavior on opacity {
        enabled: root.dimWhenDisabled

        OpacityAnimator {
            duration: Config.animationDuration(Md3.motion.short2)
        }
    }
    Behavior on topLeftRadius {
        Md3NumberAnimation {
            role: "microSpatial"
        }
    }

    ColumnLayout {
        id: sliderColumn

        anchors.left: parent.left
        anchors.leftMargin: root.horizontalPadding
        anchors.right: parent.right
        anchors.rightMargin: root.horizontalPadding
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            SettingsLabelBlock {
                id: labelBlock

                Layout.fillWidth: true
                headline: root.label
                supportingText: root.note
            }
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                border.color: root.accentColor
                border.width: valueInput.activeFocus ? 2 : valueMouse.containsMouse ? 1 : 0
                color: Config.md3.secondary_container
                implicitHeight: 28
                implicitWidth: Math.max(60, valueLabel.implicitWidth + 18)
                radius: Md3.shape.full

                Text {
                    id: valueLabel

                    anchors.centerIn: parent
                    color: Config.md3.on_secondary_container
                    font.family: Config.fontName
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    text: root.valueText
                    visible: !valueInput.activeFocus
                }
                TextInput {
                    id: valueInput

                    readonly property bool integerStep: root.stepSize > 0 && Number.isInteger(root.stepSize)
                    property bool invalid: false
                    readonly property string rangeHint: integerStep && root.stepSize > 1 ? qsTr("Enter %1 to %2 in steps of %3").arg(root.from).arg(root.to).arg(root.stepSize) : integerStep ? qsTr("Enter a whole number from %1 to %2").arg(root.from).arg(root.to) : qsTr("Enter a value from %1 to %2").arg(root.from).arg(root.to)

                    Accessible.description: rangeHint
                    Accessible.name: root.label
                    activeFocusOnTab: true
                    anchors.fill: parent
                    clip: true
                    color: valueLabel.color
                    font: valueLabel.font
                    horizontalAlignment: TextInput.AlignHCenter
                    inputMethodHints: Qt.ImhFormattedNumbersOnly
                    leftPadding: 7
                    opacity: activeFocus ? 1 : 0
                    rightPadding: 7
                    selectByMouse: true
                    verticalAlignment: TextInput.AlignVCenter

                    Keys.onEscapePressed: focus = false
                    onAccepted: {
                        const raw = text.trim().replace(",", ".");
                        const next = Number(raw);
                        if (!/^[+-]?(?:\d+\.?\d*|\.\d+)$/.test(raw) || !Number.isFinite(next) || next < root.from || next > root.to || (integerStep && (next - root.from) % root.stepSize !== 0)) {
                            invalid = true;
                            selectAll();
                            return;
                        }
                        focus = false;
                        if (next !== root.currentValue)
                            root.edited(next);
                    }
                    onActiveFocusChanged: {
                        invalid = false;
                        if (activeFocus) {
                            text = String(root.currentValue);
                            selectAll();
                        }
                    }
                    onTextEdited: invalid = false
                }
                MouseArea {
                    id: valueMouse

                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    enabled: !valueInput.activeFocus
                    hoverEnabled: true

                    onClicked: valueInput.forceActiveFocus(Qt.MouseFocusReason)
                }
                Md3ToolTip {
                    delay: 0
                    text: valueInput.rangeHint
                    visible: valueInput.invalid
                }
            }
        }
        Controls.Slider {
            id: slider

            property real displayedPosition: visualPosition
            property bool pendingEdit: false

            Accessible.name: root.label
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            from: root.from
            live: true
            snapMode: Controls.Slider.SnapAlways
            stepSize: root.stepSize
            to: root.to
            value: root.value

            background: Rectangle {
                color: Config.md3.surface_container_highest
                height: 12
                radius: height / 2
                width: slider.availableWidth
                x: slider.leftPadding
                y: slider.topPadding + slider.availableHeight / 2 - height / 2

                Rectangle {
                    color: root.accentColor
                    height: parent.height
                    radius: parent.radius
                    width: Math.max(height, slider.displayedPosition * parent.width)
                }
            }
            Behavior on displayedPosition {
                enabled: !slider.pressed

                Md3NumberAnimation {
                    role: "state"
                }
            }
            handle: Rectangle {
                border.color: root.segmented ? Config.md3.surface_container_low : Config.md3.surface
                border.width: 3
                color: root.accentColor
                implicitHeight: slider.pressed ? 28 : 26
                implicitWidth: slider.pressed ? 10 : 12
                radius: width / 2
                x: slider.leftPadding + slider.displayedPosition * (slider.availableWidth - width)
                y: slider.topPadding + slider.availableHeight / 2 - height / 2

                Behavior on implicitWidth {
                    Md3NumberAnimation {
                        role: "microSpatial"
                    }
                }
            }

            onMoved: {
                if (root.applyOnRelease && pressed) {
                    pendingEdit = true;
                    return;
                }
                pendingEdit = false;
                root.edited(root.currentValue);
            }
            onPressedChanged: {
                if (!pressed && pendingEdit) {
                    pendingEdit = false;
                    root.edited(root.currentValue);
                }
            }

            HoverHandler {
                cursorShape: Qt.PointingHandCursor
                enabled: slider.enabled
            }
        }
    }
}
