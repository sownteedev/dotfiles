import QtQuick
import QtQuick.Layouts
import "../../"
import "../../components"

ColumnLayout {
    id: root

    property string actionIcon: ""
    property alias echoMode: input.echoMode
    property bool editable: true
    property int fieldHeight: 46

    // Customization aliases
    property alias horizontalAlignment: input.horizontalAlignment
    property alias inputItem: input
    property string label: ""
    property alias passwordCharacter: input.passwordCharacter
    property string placeholder: ""
    property color placeholderColor: Config.alpha(Config.md3.on_surface_variant, 0.55)
    property bool showLabel: true
    property alias text: input.text
    property alias verticalAlignment: input.verticalAlignment

    signal actionClicked

    Layout.minimumWidth: 0
    opacity: enabled && editable ? 1 : Md3.state.disabledContent
    spacing: 7

    Behavior on opacity {
        enabled: root.visible

        Md3NumberAnimation {
            role: "state"
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        color: Config.md3.on_surface
        elide: Text.ElideRight
        font.family: Config.fontName
        font.letterSpacing: Md3.typeScale.labelLarge.letterSpacing
        font.pixelSize: Md3.typeScale.labelLarge.size
        font.weight: Md3.typeScale.labelLarge.emphasizedWeight
        lineHeight: Md3.typeScale.labelLarge.lineHeight
        lineHeightMode: Text.FixedHeight
        renderType: Text.NativeRendering
        text: root.label
        visible: root.showLabel && text !== ""
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.preferredHeight: root.fieldHeight
            border.color: input.activeFocus ? Config.md3.primary : Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.65 : 0.50)
            border.width: input.activeFocus ? 2 : 1
            color: Config.md3.surface_container_high
            radius: Md3.shape.medium

            Behavior on border.color {
                Md3ColorAnimation {
                    role: "state"
                }
            }

            TextInput {
                id: input

                Accessible.description: root.placeholder
                Accessible.name: root.label !== "" ? root.label : root.placeholder
                Accessible.role: Accessible.EditableText
                activeFocusOnTab: root.editable
                anchors.fill: parent
                clip: true
                color: Config.md3.on_surface
                enabled: root.editable
                font.family: Config.fontName
                font.letterSpacing: Md3.typeScale.bodyLarge.letterSpacing
                font.pixelSize: Md3.typeScale.bodyLarge.size
                font.weight: Font.Medium
                leftPadding: 14
                rightPadding: 14
                verticalAlignment: TextInput.AlignVCenter
            }
            Text {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                color: root.placeholderColor
                elide: Text.ElideRight
                font: input.font
                renderType: Text.NativeRendering
                text: root.placeholder
                verticalAlignment: Text.AlignVCenter
                visible: input.text === ""
            }
        }
        SettingsActionButton {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredHeight: root.fieldHeight
            Layout.preferredWidth: root.fieldHeight
            enabled: root.enabled && root.editable
            iconName: root.actionIcon
            iconOnly: true
            tonal: true
            visible: root.actionIcon !== ""

            onClicked: root.actionClicked()
        }
    }
}
