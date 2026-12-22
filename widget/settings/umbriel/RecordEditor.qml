pragma ComponentBehavior: Bound
import "../../../"
import "../../../components"
import "../../../service"
import "."
import "Records.js" as Records
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: root

    required property var available
    readonly property bool binding: group === "keybinds"
    readonly property bool canSave: store.writable && !duplicate && (!name.visible || !!name.text.trim()) && (!creatingSection || (!!sectionName && !sectionError))
    required property real columnWidth
    property bool creatingSection: false
    property var draft: ({})
    readonly property bool duplicate: key !== "" && store.rows.some((other, index) => {
        if (index === rowIndex || (global && other.app !== application.text.trim()))
            return false;
        const modifier = store.data?.modifier || "Super";
        return binding ? Records.chord(key, modifier) === Records.chord(other.key, modifier) : key === other.key;
    })
    property string effectKind: original.kind ?? specs.kind?.values?.[0] ?? ""
    property var fields: []
    readonly property bool global: group === "global_shortcuts"
    readonly property string group: store.group
    readonly property string key: Records.fixed[group] ? fixedName.text : binding && submap.text.trim() ? "submap[" + submap.text.trim() + "]," + name.text.trim() : name.text.trim()
    required property var keybindSections
    readonly property var offered: group !== "effects.preset" ? unused : unused.filter(key => {
        if (["kind", "shader", "palette"].includes(key))
            return true;
        return key === "radius" ? effectKind === "cursor" : effectKind === "border";
    })
    readonly property var original: binding && typeof row?.value === "string" ? {
        action: row.value
    } : row?.value ?? {}
    readonly property var row: store.rows[rowIndex] ?? null
    required property int rowIndex
    readonly property string sectionError: {
        if (!creatingSection || !sectionName)
            return "";
        if (/[#=\x00-\x1f\x7f-\x9f]/.test(groupName.text))
            return qsTr("Group names cannot contain #, = or control characters.");
        const folded = sectionName.toLowerCase();
        return store.rows.some(item => (item.section || qsTr("General")).toLowerCase() === folded) ? qsTr("Group already exists: %1").arg(sectionName) : "";
    }
    property int sectionIndex: 0
    readonly property string sectionName: groupName.text.trim()
    property var selection: null
    readonly property bool simple: Records.lists.includes(group) || !!Records.fixed[group] || global || group === "environment" || group === "animation.beziers"
    readonly property var specs: simple ? {} : Records.fields(group, UmbrielService.schema)
    required property UmbrielRecords store
    readonly property var unused: Object.keys(specs).filter(key => !fields.includes(key)).sort()

    signal cancelled

    function choose(anchor, options, callback) {
        const point = anchor.mapToItem(root, 0, 0);
        const below = point.y + anchor.height + 6;
        const above = point.y - 6;
        selector.openAbove = above > height - below;
        selector.maxPopupHeight = Math.max(48, selector.openAbove ? above : height - below);
        selector.popupY = selector.openAbove ? above - Math.min(options.length * selector.rowHeight + 16, selector.maxPopupHeight) : below;
        selector.rightMargin = Math.max(0, Math.min(width - selector.popupWidth, width - point.x - anchor.width));
        selector.model = options;
        selection = callback;
    }
    function entryValue() {
        if (simple)
            return Records.parse(single.spec, single.text, row?.value);
        const value = JSON.parse(JSON.stringify(original));
        if (!fields.length && !Object.keys(value).length)
            throw new Error(qsTr("Add a field before saving."));
        for (const path of unused)
            Records.put(value, path, undefined);
        for (let index = 0; index < editors.count; ++index) {
            const editor = editors.itemAt(index);
            const before = Records.get(original, editor.field);
            try {
                const field = before !== undefined && Records.format(before) === editor.text ? before : Records.parse(editor.spec, editor.text, before);
                Records.put(value, editor.field, field);
            } catch (error) {
                throw new Error(editor.title + ": " + error.message);
            }
        }
        if (group === "security_context_rule" && (!value.allow_globals?.length || !value.match))
            throw new Error(qsTr("Choose an application or sandbox and at least one allowed global."));
        if (binding && Object.keys(value).length === 1 && value.action && (!row || typeof row.value === "string"))
            return value.action;
        return value;
    }
    function save() {
        if (!canSave)
            return;
        try {
            const entry = {
                key: key,
                app: global ? application.text.trim() : "",
                value: entryValue()
            };
            saveDelay.restart();
            const changes = {
                entry
            };
            if (binding && !row) {
                if (creatingSection)
                    changes.newSection = sectionName;
                else if (keybindSections.length)
                    changes.after = keybindSections[sectionIndex].after;
            }
            store.edit(rowIndex, changes);
        } catch (error) {
            store.error = error.message;
        }
    }

    objectName: "umbriel.editor"

    Component.onCompleted: {
        if (!simple)
            fields = row ? Object.keys(specs).filter(path => Records.get(original, path) !== undefined) : Records.initial(group).filter(path => specs[path]);
    }
    onHeightChanged: selection = null
    onWidthChanged: selection = null

    Timer {
        id: saveDelay

        interval: 200
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.maximumWidth: root.columnWidth

            SettingsLabelBlock {
                Layout.fillWidth: true
                emphasized: true
                headline: root.sectionError || (root.duplicate ? qsTr("Already configured: %1").arg(root.key) : root.row ? qsTr("Edit entry") : qsTr("New entry"))
                headlineColor: root.sectionError || root.duplicate ? Config.md3.error : Config.md3.on_surface
                supportingText: root.row?.source || root.store.data?.target || ""
            }
            SettingsActionButton {
                dimWhenDisabled: false
                enabled: !root.store.busy
                text: qsTr("Cancel")

                onClicked: root.cancelled()
            }
            SettingsActionButton {
                dimWhenDisabled: !root.store.busy
                enabled: root.canSave
                objectName: "umbriel.save"
                primary: true
                spinning: root.store.busy && !saveDelay.running
                text: qsTr("Save")

                onClicked: root.save()
            }
        }
        Flickable {
            id: scroll

            Layout.fillHeight: true
            Layout.fillWidth: true
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            contentHeight: form.implicitHeight + Md3.spacing.xl
            contentWidth: width

            ScrollBar.vertical: SlimScrollBar {
                accentColor: Config.md3.secondary
            }

            onMovementStarted: root.selection = null

            SettingsExpressiveTile {
                id: form

                anchors.horizontalCenter: parent.horizontalCenter
                contentSpacing: 14
                enabled: !root.store.busy
                opacity: 1
                width: root.columnWidth

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    visible: root.binding && !root.row

                    SettingsSelectField {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        dimWhenDisabled: false
                        enabled: root.keybindSections.length > 1
                        fieldHeight: 46
                        label: qsTr("Group")
                        objectName: "umbriel.group"
                        valueText: root.keybindSections[root.sectionIndex]?.title ?? qsTr("General")
                        visible: !root.creatingSection

                        onClicked: anchor => root.choose(anchor, root.keybindSections.map((section, index) => ({
                                        label: section.title,
                                        value: index,
                                        selected: index === root.sectionIndex
                                    })), index => root.sectionIndex = index)
                    }
                    SettingsTextField {
                        id: groupName

                        Layout.fillWidth: true
                        inputItem.maximumLength: 64
                        label: qsTr("Group name")
                        objectName: "umbriel.groupName"
                        placeholder: qsTr("Name your group")
                        visible: root.creatingSection

                        inputItem.onAccepted: name.inputItem.forceActiveFocus()
                    }
                    SettingsActionButton {
                        Layout.alignment: Qt.AlignBottom
                        iconName: root.creatingSection ? "go-previous-symbolic" : "list-add-symbolic"
                        implicitHeight: 46
                        objectName: "umbriel.newGroup"
                        text: root.creatingSection ? qsTr("Use existing") : qsTr("New group")
                        tonal: true

                        onClicked: {
                            root.creatingSection = !root.creatingSection;
                            if (root.creatingSection)
                                groupName.inputItem.forceActiveFocus();
                        }
                    }
                }
                SettingsTextField {
                    id: application

                    Layout.fillWidth: true
                    label: qsTr("Application ID")
                    text: root.row?.app ?? ""
                    visible: root.global
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: !Records.lists.includes(root.group) && !Records.rules.includes(root.group) && !Records.fixed[root.group]

                    SettingsTextField {
                        id: name

                        Layout.fillWidth: true
                        editable: root.group !== "output"
                        label: root.binding ? qsTr("Key combination") : root.global ? qsTr("Shortcut ID") : qsTr("Name")
                        objectName: "umbriel.name"
                        placeholder: root.binding ? "Mod+Shift+K" : ""
                        text: root.binding ? (root.row?.key ?? "").replace(/^submap\[[^\]]+\],/, "") : root.row?.key ?? ""
                    }
                    ChordRecorder {
                        Layout.alignment: Qt.AlignBottom
                        modifier: root.store.data?.modifier || "Super"
                        visible: root.binding || root.global

                        onRecorded: chord => {
                            if (root.global)
                                single.update(chord);
                            else
                                name.text = chord;
                        }
                    }
                }
                SettingsTextField {
                    id: submap

                    Layout.fillWidth: true
                    label: qsTr("Active submap")
                    placeholder: qsTr("Default")
                    text: /^submap\[([^\]]+)\],/.exec(root.row?.key ?? "")?.[1] ?? ""
                    visible: root.binding
                }
                SettingsActionButton {
                    id: fixedName

                    enabled: !root.row && root.available.length > 1
                    text: root.row?.key || root.available[0] || ""
                    visible: !!Records.fixed[root.group]

                    onClicked: root.choose(fixedName, root.available.map(key => ({
                                label: Records.label(key),
                                value: key
                            })), key => fixedName.text = key)
                }
                RecordField {
                    id: single

                    actions: []
                    field: "value"
                    initial: root.row?.value
                    secret: root.group === "environment"
                    spec: UmbrielService.schema[Records.fixed[root.group] ? root.group + "." + root.key : root.group + ".<name>"] ?? {
                        type: "string"
                    }
                    title: ({
                            "general.autostart": qsTr("Command"),
                            "animation.beziers": qsTr("Control points · x1, y1, x2, y2"),
                            global_shortcuts: qsTr("Key combination · empty disables"),
                            events: qsTr("Command"),
                            input: qsTr("Allow X11 input"),
                            drm: qsTr("Excluded devices or addresses")
                        })[root.group] ?? qsTr("Value")
                    visible: root.simple
                }
                Repeater {
                    id: editors

                    model: root.fields

                    delegate: RecordField {
                        required property string modelData

                        actions: root.store.data?.actions ?? []
                        field: modelData
                        initial: root.draft[field] ?? Records.get(root.original, field)
                        optional: true
                        spec: root.specs[field] ?? {
                            type: "string"
                        }
                        title: root.binding && field === "submap" ? qsTr("Switch submap after action") : Records.label(field)

                        onChanged: value => {
                            root.draft[field] = value;
                            if (field === "kind")
                                root.effectKind = value;
                        }
                        onChoose: (anchor, options, callback) => root.choose(anchor, options, callback)
                        onRemove: {
                            delete root.draft[field];
                            root.fields = root.fields.filter(key => key !== field);
                        }
                    }
                }
                SettingsActionButton {
                    id: add

                    iconName: "list-add-symbolic"
                    text: qsTr("Add field")
                    tonal: true
                    visible: !root.simple && root.offered.length > 0

                    onClicked: root.choose(add, root.offered.map(key => ({
                                label: Records.label(key),
                                value: key
                            })), key => {
                        root.fields = root.fields.concat(key);
                        Qt.callLater(() => scroll.contentY = Math.max(0, scroll.contentHeight - scroll.height));
                    })
                }
            }
        }
    }
    SelectPopup {
        id: selector

        anchors.fill: parent
        itemActive: item => !!item.selected
        opened: !!root.selection
        popupWidth: Math.min(420, root.width)
        surfaceColor: Config.appPopupSurface

        onDismissed: root.selection = null
        onItemSelected: item => {
            const callback = root.selection;
            root.selection = null;
            if (callback)
                callback(item.value);
        }
    }
}
