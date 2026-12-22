pragma ComponentBehavior: Bound

import "../../"
import "../../service"
import ".."
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: root

    readonly property bool compact: width < 400
    readonly property bool fillScreen: DisplayService.mirrorScaling === "cover"
    readonly property var outputs: DisplayService.activeOutputs
    readonly property var targetOutputNames: outputs.filter(output => output && output.name && output.name !== DisplayService.mirrorSourceName).map(output => output.name)

    signal sourceActivated(var sourceItem)

    function outputDetails(name, compact) {
        const output = root.outputs.find(item => item && item.name === name);
        if (!output)
            return "";
        const mode = (output.modes || [])[output.current_mode];
        const model = String(output.model || output.make || "").trim();
        if (!mode)
            return model;
        const resolution = mode.width + "×" + mode.height;
        return compact || !model ? resolution : resolution + " · " + model;
    }

    spacing: Md3.spacing.sm

    RowLayout {
        Layout.fillWidth: true
        spacing: root.compact ? Md3.spacing.xxs : Md3.spacing.xs

        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            spacing: Md3.spacing.xs

            OutputTile {
                outputName: DisplayService.mirrorSourceName
                source: true
            }
            SettingsActionButton {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredHeight: 36
                enabled: root.targetOutputNames.some(name => !DisplayService.mirrorTargetNames.includes(name))
                text: root.compact ? qsTr("Select all") : qsTr("Select all targets")
                visible: root.targetOutputNames.length > 1

                onClicked: {
                    for (const name of root.targetOutputNames)
                        DisplayService.setMirrorTarget(name, true);
                }
            }
        }
        Md3Icon {
            color: Config.md3.primary
            name: "arrow-right-symbolic"
            size: root.compact ? 18 : 22
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            spacing: Md3.spacing.xs

            Repeater {
                model: root.targetOutputNames

                delegate: OutputTile {
                    required property string modelData

                    outputName: modelData
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: Md3.spacing.xs

        Md3Icon {
            Layout.leftMargin: Md3.spacing.sm
            color: Config.md3.on_surface_variant
            name: root.fillScreen ? "image-crop-symbolic" : "zoom-fit-best-symbolic"
            size: 22
            visible: !root.compact
        }
        Text {
            Layout.fillWidth: true
            color: Config.md3.on_surface_variant
            elide: Text.ElideRight
            font.family: Config.fontName
            font.pixelSize: Md3.typography.bodyMedium
            text: DisplayService.displayModeApplying ? qsTr("Applying…") : root.fillScreen ? qsTr("Crop to fill") : qsTr("Show entire screen")
        }
        SettingsSegmentedControl {
            Layout.preferredHeight: 38
            Layout.preferredWidth: root.compact ? 132 : 168
            accessibleName: qsTr("Scaling")
            backgroundColor: Config.alpha(Config.md3.on_surface, 0.07)
            minimumSegmentWidth: 56
            options: [
                {
                    label: qsTr("Fit"),
                    value: "fit"
                },
                {
                    label: qsTr("Fill"),
                    value: "cover"
                }
            ]
            selectedValue: DisplayService.mirrorScaling

            onSelected: value => DisplayService.setMirrorScaling(value)
        }
    }

    component OutputTile: Rectangle {
        id: tile

        readonly property string details: root.outputDetails(outputName, false)
        required property string outputName
        readonly property bool selected: !source && DisplayService.mirrorTargetNames.includes(outputName)
        property bool source: false

        function activate() {
            if (source)
                root.sourceActivated(tile);
            else
                DisplayService.setMirrorTarget(outputName, !selected);
        }

        Accessible.checked: selected
        Accessible.description: details
        Accessible.name: (source ? qsTr("Source: %1") : qsTr("Mirror to %1")).arg(outputName)
        Accessible.role: source ? Accessible.ComboBox : Accessible.CheckBox
        Layout.fillWidth: true
        activeFocusOnTab: true
        border.color: activeFocus ? Config.md3.primary : "transparent"
        border.width: 2
        color: selected ? Config.md3.secondary_container : Config.md3.surface_container_high
        implicitHeight: 60
        radius: Md3.shape.large

        Behavior on color {
            Md3ColorAnimation {
            }
        }

        Accessible.onPressAction: activate()
        Keys.onEnterPressed: activate()
        Keys.onReturnPressed: activate()
        Keys.onSpacePressed: activate()

        Rectangle {
            anchors.fill: parent
            color: Config.alpha(Config.md3.on_surface, pointer.pressed ? Md3.state.pressed : pointer.containsMouse ? Md3.state.hover : 0)
            radius: tile.radius

            Behavior on color {
                Md3ColorAnimation {
                }
            }
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: root.compact ? Md3.spacing.xs : Md3.spacing.sm
            anchors.rightMargin: anchors.leftMargin
            spacing: root.compact ? Md3.spacing.xxs : Md3.spacing.xs

            Md3Icon {
                color: tile.selected ? Config.md3.on_secondary_container : Config.md3.on_surface_variant
                name: DisplayService.isInternalOutput(tile.outputName) ? "computer-laptop-symbolic" : "video-display-symbolic"
                size: 24
                visible: !root.compact
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    id: connectorLabel

                    Layout.fillWidth: true
                    color: tile.selected ? Config.md3.on_secondary_container : Config.md3.on_surface
                    elide: Text.ElideRight
                    font.family: Config.fontName
                    font.pixelSize: Md3.typography.titleMedium
                    font.weight: Font.DemiBold
                    text: tile.outputName
                    textFormat: Text.PlainText
                }
                Text {
                    id: detailLabel

                    Layout.fillWidth: true
                    color: tile.selected ? Config.md3.on_secondary_container : Config.md3.on_surface_variant
                    elide: Text.ElideRight
                    font.family: Config.fontName
                    font.pixelSize: Md3.typography.bodyMedium
                    text: root.compact ? root.outputDetails(tile.outputName, true) : tile.details
                    textFormat: Text.PlainText
                    visible: text !== ""
                }
            }
            Md3Icon {
                color: tile.selected ? Config.md3.primary : Config.md3.on_surface_variant
                filled: tile.selected
                name: tile.source ? "pan-down-symbolic" : tile.selected ? "emblem-ok-symbolic" : "list-add-symbolic"
                size: 20
            }
        }
        MouseArea {
            id: pointer

            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            hoverEnabled: true

            onClicked: tile.activate()
        }
        Md3ToolTip {
            maximumTextWidth: 280
            plainText: true
            text: tile.outputName + (tile.details ? "\n" + tile.details : "")
            visible: pointer.containsMouse && !pointer.pressed && (connectorLabel.truncated || detailLabel.truncated || detailLabel.text !== tile.details)
            x: Math.round((tile.width - width) / 2)
            y: tile.height + Md3.spacing.xxs
        }
    }
}
