pragma ComponentBehavior: Bound
import "../../../"
import "../../../components"
import "../../../service"
import "."
import QtQuick
import QtQuick.Layouts

SettingsExpressiveTile {
    id: root

    readonly property var current: UmbrielService.currentValue(optionKey)
    readonly property real editorPadding: Md3.settings.editorInset
    readonly property string failure: UmbrielService.errorKey === optionKey ? UmbrielService.error : ""
    readonly property bool fullscreenTypes: optionKey === "layout.new_exits_fullscreen"
    required property string label
    readonly property var layers: UmbrielService.values[optionKey] || null
    readonly property string note: {
        if (layers?.runtime != null)
            return qsTr("Temporary override active");
        if (optionKey === "input.x11_input_allow")
            return qsTr("Any X11 app can control your keyboard and pointer without asking. Leave off to require permission.");
        if (optionKey === "screencast.disable_dynamic_confirmation")
            return qsTr("Skip the prompt when switching the shared window or screen. This can expose other content.");
        if (optionKey === "screenshot.path")
            return qsTr("Use %Y-%m-%d and %H-%M-%S for the date and time.");
        if (optionKey === "screenshot.confirm_region")
            return UmbrielService.currentValue("screenshot.region_modifier") === "space" ? qsTr("Press Enter to confirm. Space moves or resizes the selection.") : qsTr("Press Enter or Space to confirm. Turn off to capture on mouse release.");
        if (optionKey === "screenshot.freeze_screen")
            return qsTr("Pause the image while selecting a region.");
        if (optionKey === "screenshot.region_modifier")
            return current === "none" ? qsTr("Drag the selection to move it or its edges to resize it.") : qsTr("Hold this key and drag with the left button to move or the right button to resize.");
        if (optionKey === "screenshot.save_to_file" && current === false && UmbrielService.currentValue("screenshot.copy_to_clipboard") === false)
            return qsTr("Print shortcuts and Silent mode need at least one destination.");
        if (optionKey.startsWith("hot_corners.") && optionKey.endsWith(".delay_ms"))
            return qsTr("How long the pointer must stay in this corner before the action runs.");
        if (["general.xwayland", "general.xwayland_native_resolution", "general.xwayland_xsettings"].includes(optionKey))
            return qsTr("Applies on the next login");
        if (numericList)
            return spec.min != null ? qsTr("Fractions from %1 to %2, separated by commas").arg(spec.min).arg(spec.max) : qsTr("Six numbers, separated by commas");
        if (titleButtons)
            return qsTr("Drag to reorder. Click to hide or show.");
        return current == null ? qsTr("Automatic · not explicitly set") : "";
    }
    readonly property bool numeric: spec.type === "int" || spec.type === "float"
    readonly property bool numericList: spec.type === "float_array"
    required property string optionKey
    readonly property bool saved: UmbrielService.hasOverride(optionKey)
    readonly property bool separateDefault: layers !== null && spec.default != null && !UmbrielService.sameValue(layers.base, spec.default, optionKey)
    readonly property var spec: UmbrielService.schema[optionKey] || ({})
    readonly property string suffix: optionKey.endsWith("_ms") ? " ms" : optionKey.endsWith("_px") ? " px" : ""
    readonly property bool titleButtons: optionKey === "appearance.title_bar.buttons"
    readonly property bool writable: UmbrielService.canEdit(layers)

    signal selectRequested(var anchor, string path)

    function save(value) {
        if (writable && !UmbrielService.sameValue(value, current, optionKey))
            UmbrielService.save(optionKey, value);
    }

    contentMarginHorizontal: Md3.settings.tileInset
    contentMarginVertical: Md3.settings.verticalInset
    contentSpacing: 4
    interactive: writable
    objectName: "umbriel." + optionKey

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Loader {
            id: editor

            Layout.fillWidth: true
            Layout.leftMargin: root.layers ? 0 : root.editorPadding
            Layout.minimumWidth: 0
            Layout.rightMargin: Layout.leftMargin
            enabled: root.writable || !root.layers
            sourceComponent: {
                if (!root.layers)
                    return unsupported;
                if (root.titleButtons)
                    return buttonOrder;
                if (root.fullscreenTypes)
                    return fullscreenEditor;
                if (root.spec.type === "bool")
                    return root.current == null ? choice : toggle;
                if (root.spec.type === "enum" || root.layers.choices?.length)
                    return choice;
                if (root.numeric && root.current != null)
                    return slider;
                return textControl;
            }
        }
        Loader {
            Layout.preferredWidth: 42
            active: root.saved
            visible: root.layers !== null

            sourceComponent: SettingsActionButton {
                enabled: root.writable
                iconName: "edit-undo-symbolic"
                iconOnly: true
                tooltipText: qsTr("Reset · inherit from Dotfiles")

                onClicked: UmbrielService.save(root.optionKey)
            }
        }
        Loader {
            Layout.preferredWidth: 42
            active: root.separateDefault && !UmbrielService.sameValue(root.current, root.spec.default, root.optionKey)
            visible: root.layers !== null

            sourceComponent: SettingsActionButton {
                enabled: root.writable
                iconName: "view-restore-symbolic"
                iconOnly: true
                tooltipText: qsTr("Restore default")

                onClicked: root.save(root.spec.default)
            }
        }
    }
    Text {
        Layout.fillWidth: true
        Layout.leftMargin: root.editorPadding
        Layout.rightMargin: root.editorPadding
        color: Config.md3.error
        font.family: Config.fontName
        font.pixelSize: 13
        text: root.failure
        textFormat: Text.PlainText
        visible: root.failure !== ""
        wrapMode: Text.Wrap
    }
    Component {
        id: unsupported

        SettingsLabelBlock {
            headline: root.label
            supportingText: {
                if (root.optionKey.startsWith("output"))
                    return qsTr("Managed in Display");
                if (["input.cursor.theme", "input.cursor.size"].includes(root.optionKey))
                    return qsTr("Managed in Quickshell · General");
                if (root.optionKey === "input.x11_input_allow")
                    return qsTr("Managed in Umbriel · Input");
                return qsTr("%1 · Configuration reference").arg(root.spec.type || "");
            }
        }
    }
    Component {
        id: toggle

        SettingsToggleRow {
            checked: root.current === true
            color: "transparent"
            horizontalPadding: root.editorPadding
            label: root.label
            note: root.note

            onToggled: checked => root.save(checked)
        }
    }
    Component {
        id: choice

        SettingsSelectRow {
            color: "transparent"
            horizontalPadding: root.editorPadding
            label: root.label
            note: root.note
            valueText: String(root.current ?? qsTr("Automatic"))

            onClicked: anchor => root.selectRequested(anchor, root.optionKey)
        }
    }
    Component {
        id: buttonOrder

        TitleBarButtons {
            buttons: root.current ?? []
            buttonsOnLeft: (UmbrielService.requested["appearance.title_bar.button_position"] ?? UmbrielService.values["appearance.title_bar.button_position"]?.effective) === "left"
            choices: root.spec.values ?? []
            horizontalPadding: root.editorPadding
            label: root.label
            note: root.note

            onEdited: order => root.save(order)
        }
    }
    Component {
        id: fullscreenEditor

        FullscreenTypes {
            choices: root.spec.values.filter(type => type !== "all")
            horizontalPadding: root.editorPadding
            label: root.label === root.optionKey ? root.label : qsTr("Exit fullscreen")
            note: {
                if (root.note)
                    return root.note;
                if (!selected.length)
                    return qsTr("Stay in fullscreen when windows open");
                return selected.length === choices.length ? qsTr("When any new window opens") : qsTr("When a selected window type opens");
            }
            selected: UmbrielService.selection(root.optionKey, root.current)

            onEdited: types => root.save(types)
        }
    }
    Component {
        id: slider

        SettingsSliderRow {
            readonly property string failure: root.failure
            readonly property bool percentage: root.optionKey === "screenshot.region_dim_opacity"
            readonly property bool regionBorder: root.optionKey === "screenshot.region_border_width"

            function displayValue(raw) {
                if (percentage)
                    return Math.round(raw * 100);
                if (regionBorder)
                    return Math.round(raw * 100) / 100;
                return Number(raw);
            }

            applyOnRelease: true
            from: percentage ? 0 : root.spec.min
            horizontalPadding: root.editorPadding
            label: root.label
            note: root.note
            stepSize: percentage || root.spec.type === "int" ? 1 : 0.01
            to: percentage ? 100 : root.spec.max
            value: displayValue(root.current)
            valueText: currentValue + (percentage ? "%" : regionBorder ? " px" : root.suffix)

            onEdited: value => {
                const base = root.layers?.base;
                if ((percentage || regionBorder) && base != null && value === displayValue(base))
                    root.save(base);
                else
                    root.save(percentage ? value / 100 : value);
            }
            onFailureChanged: if (failure)
                restoreValue()
        }
    }
    Component {
        id: textControl

        SettingsControlRow {
            controlWidth: root.optionKey === "screenshot.path" ? Math.min(440, width * 0.62) : 260
            horizontalPadding: root.editorPadding
            label: root.label
            note: root.spec.type === "color" && !root.note ? "#RRGGBB / #RRGGBBAA" : root.note
            showDivider: false

            Rectangle {
                border.color: Config.md3.outline_variant
                color: {
                    const hex = String(root.current ?? "");
                    if (!visible || !/^#[\da-f]{6}([\da-f]{2})?$/i.test(hex))
                        return "transparent";
                    return hex.length === 9 ? "#" + hex.slice(7) + hex.slice(1, 7) : hex;
                }
                implicitHeight: 24
                implicitWidth: 24
                radius: 12
                visible: root.spec.type === "color"
            }
            SettingsTextField {
                id: field

                readonly property string original: root.numericList ? root.current.join(", ") : String(root.current ?? "")

                function submit() {
                    if (root.numericList) {
                        const parts = text.split(",").map(part => part.trim());
                        if (parts.every(part => part && Number.isFinite(Number(part))))
                            root.save(parts.map(Number));
                    } else if (!root.numeric)
                        root.save(text);
                    else if (text.trim() && Number.isFinite(Number(text)))
                        root.save(Number(text));
                }

                Layout.fillWidth: true
                actionIcon: text !== original ? "object-select-symbolic" : ""
                fieldHeight: 40
                label: root.label
                placeholder: root.numeric ? qsTr("%1 to %2").arg(root.spec.min).arg(root.spec.max) : root.spec.format || qsTr("Enter value")
                showLabel: false
                text: original

                inputItem.onAccepted: submit()
                onActionClicked: submit()
            }
        }
    }
}
