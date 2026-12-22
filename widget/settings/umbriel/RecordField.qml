pragma ComponentBehavior: Bound
import "../../../"
import "../../../components"
import "Records.js" as Records
import QtQuick
import QtQuick.Layouts

RowLayout {
    id: root

    readonly property bool action: actions.length > 0 && (field === "action" || field === "release")
    required property var actions
    readonly property bool choice: spec.type === "enum" || spec.type === "bool"
    required property string field
    required property var initial
    property bool optional: false
    property bool revealed: false
    property bool secret: false
    required property var spec
    property string text: Records.format(initial ?? spec.default ?? (spec.type === "bool" ? false : spec.values?.[0]))
    required property string title

    signal changed(string value)
    signal choose(var anchor, var options, var callback)
    signal remove

    function options() {
        if (action) {
            choose(pick, actions.map(entry => ({
                        label: entry.label,
                        value: entry.name
                    })), name => {
                update(name + (name === "spawn" || name === "spawn-floating" ? " " : ""));
                fieldInput.inputItem.forceActiveFocus();
                fieldInput.inputItem.cursorPosition = text.length;
            });
        } else {
            choose(pick, spec.values.map(value => ({
                        label: String(value),
                        value: String(value)
                    })), value => update(value));
        }
    }
    function update(value) {
        text = value;
        changed(value);
    }

    Layout.fillWidth: true
    objectName: "umbriel.field." + field
    spacing: 8

    SettingsLabelBlock {
        Layout.fillWidth: true
        headline: root.title
        visible: root.choice
    }
    SettingsTextField {
        id: fieldInput

        Layout.fillWidth: true
        actionIcon: root.secret ? (root.revealed ? "view-conceal-symbolic" : "view-reveal-symbolic") : ""
        echoMode: root.secret && !root.revealed ? TextInput.Password : TextInput.Normal
        label: root.title
        placeholder: {
            if (root.action)
                return qsTr("Action and arguments, or spawn <command>");
            if (root.spec.type === "string_or_string_array")
                return qsTr("Pattern or [\"first\", \"second\"]");
            if (root.spec.type.endsWith("_array"))
                return qsTr("Comma-separated values");
            if (root.spec.min != null)
                return root.spec.min + " … " + (root.spec.max ?? "∞");
            return root.spec.format || "";
        }
        text: root.text
        visible: !root.choice

        onActionClicked: root.revealed = !root.revealed

        Connections {
            function onTextEdited() {
                root.update(fieldInput.text);
            }

            target: fieldInput.inputItem
        }
    }
    SettingsActionButton {
        id: pick

        Layout.alignment: root.choice ? Qt.AlignVCenter : Qt.AlignBottom
        iconName: root.spec.type === "bool" ? "" : "pan-down-symbolic"
        text: root.action ? qsTr("Actions") : root.spec.type === "bool" ? (root.text === "true" ? qsTr("On") : qsTr("Off")) : root.text
        tonal: true
        visible: root.choice || root.action

        onClicked: {
            if (root.spec.type === "bool")
                root.update(root.text === "true" ? "false" : "true");
            else
                root.options();
        }
    }
    SettingsActionButton {
        Layout.alignment: root.choice ? Qt.AlignVCenter : Qt.AlignBottom
        iconName: "list-remove-symbolic"
        iconOnly: true
        tooltipText: qsTr("Unset %1").arg(root.title)
        visible: root.optional

        onClicked: root.remove()
    }
}
