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

    readonly property var available: (Records.fixed[group] ?? []).filter(key => !store.rows.some(row => row.key === key))
    required property real columnWidth
    property int confirming: -1
    readonly property bool editing: selected >= -1
    readonly property string group: store.group
    property string insertionKey: ""
    readonly property var moveDirections: [-1, 1]
    required property bool nested
    readonly property string note: {
        if (store.data?.readonly)
            return qsTr("An override is active. Clear it before editing the source.");
        switch (group) {
        case "general.autostart":
            return qsTr("Runs at the next login. Keep the shell startup command if you want this desktop to start.");
        case "environment":
            return qsTr("Stored as plain text in your config. Avoid passwords and tokens.");
        case "global_shortcuts":
            return qsTr("Remap shortcuts registered by apps. New shortcuts require Umbriel approval. To launch an app, use Keybinds.");
        case "input":
            return qsTr("Any X11 app can control your keyboard and pointer without asking. Leave off to require permission.");
        case "drm":
            return qsTr("Excluding the wrong GPU can prevent the next session from starting.");
        case "security_context_rule":
            return qsTr("Only grant Wayland globals to trusted clients.");
        case "output":
            return qsTr("Use Display for mode, position, scale, rotation, startup focus and VRR.");
        default:
            return "";
        }
    }
    readonly property bool ordered: Records.lists.includes(group) || Records.rules.includes(group)
    property int selected: -2
    required property UmbrielRecords store
    required property string title

    signal back
    signal shortcuts

    function addEntry(after = "") {
        if (!store.writable)
            return;
        cancel();
        insertionKey = after;
        selected = -1;
    }
    function cancel() {
        if (store.busy)
            return;
        selected = -2;
        confirming = -1;
        store.error = "";
    }

    Component.onCompleted: entries.updateRows()
    onGroupChanged: {
        selected = -2;
        confirming = -1;
        loadingDelay.restart();
        list.positionViewAtBeginning();
    }
    onVisibleChanged: if (!visible)
        confirming = -1

    Timer {
        id: loadingDelay

        interval: 200
    }
    ListModel {
        id: entries

        property var sections: []

        function updateRows() {
            const data = root.store.data;
            const rows = data?.rows ?? [];
            sections = data?.group === "keybinds" ? Records.keybindSections(rows) : [];
            let sectionIndex = 0;
            for (const [index, row] of rows.entries()) {
                if (index === sections[sectionIndex + 1]?.first)
                    ++sectionIndex;
                const section = sections[sectionIndex];
                set(index, {
                    sectionId: String(sectionIndex),
                    first: index === (section?.first ?? 0),
                    last: index === (section?.last ?? rows.length - 1),
                    shortcut: row.key ?? "",
                    heading: Records.heading(data.group, row, index),
                    detail: Records.details(data.group, row),
                    editable: row.writable,
                    offset: row.offset,
                    canMoveUp: rows[index - 1]?.source === row.source,
                    canMoveDown: rows[index + 1]?.source === row.source
                });
            }
            if (count > rows.length)
                remove(rows.length, count - rows.length);
        }
    }
    Connections {
        function onDataChanged() {
            const addedKey = root.selected === -1 && root.store.data?.group === "keybinds" ? (editor.item as RecordEditor)?.key : "";
            root.selected = -2;
            root.confirming = -1;
            entries.updateRows();
            if (addedKey) {
                const index = root.store.data.rows.findIndex(row => row.key === addedKey);
                if (index >= 0)
                    list.positionViewAtIndex(index, ListView.Contain);
            }
        }

        target: root.store
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.maximumWidth: root.columnWidth
            visible: !root.editing

            SettingsActionButton {
                iconName: "go-previous-symbolic"
                iconOnly: true
                tooltipText: qsTr("Back")
                visible: root.nested

                onClicked: root.back()
            }
            SettingsLabelBlock {
                Layout.fillWidth: true
                emphasized: true
                headline: root.title + (root.store.data ? "  ·  " + root.store.rows.length : "")
                supportingText: root.store.data?.target ?? ""
            }
            SettingsActionButton {
                text: qsTr("Global shortcuts")
                visible: root.group === "keybinds"

                onClicked: root.shortcuts()
            }
            SettingsActionButton {
                dimWhenDisabled: root.store.readOnly || (!root.store.data && !!root.store.error)
                enabled: root.store.writable
                iconName: "list-add-symbolic"
                objectName: "umbriel.add"
                primary: true
                text: qsTr("Add")
                visible: root.group !== "output" && (!Records.fixed[root.group] || (!!root.store.data && root.available.length > 0))

                onClicked: root.addEntry()
            }
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.maximumWidth: root.columnWidth
            color: root.store.error ? Config.md3.error : Config.md3.on_surface_variant
            elide: Text.ElideRight
            font.family: Config.fontName
            font.pixelSize: 14
            maximumLineCount: 3
            text: root.store.error || root.note
            textFormat: Text.PlainText
            visible: text !== ""
            wrapMode: Text.Wrap
        }
        Loader {
            id: editor

            Layout.fillHeight: true
            Layout.fillWidth: true
            active: root.editing
            visible: active

            sourceComponent: RecordEditor {
                available: root.available
                columnWidth: root.columnWidth
                keybindSections: entries.sections.filter(section => section.source === root.store.data?.target)
                rowIndex: root.selected
                sectionIndex: Math.max(0, keybindSections.findIndex(section => section.after === root.insertionKey))
                store: root.store

                onCancelled: root.cancel()
            }
        }
        ListView {
            id: list

            Layout.fillHeight: true
            Layout.fillWidth: true
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: 260
            clip: true
            currentIndex: -1
            model: entries
            section.property: entries.sections.length ? "sectionId" : ""
            spacing: 3
            visible: !root.editing

            ScrollBar.vertical: SlimScrollBar {
                accentColor: Config.md3.secondary
            }
            delegate: SettingsExpressiveTile {
                id: tile

                required property bool canMoveDown
                required property bool canMoveUp
                readonly property bool confirm: root.confirming === index
                required property string detail
                required property bool editable
                required property bool first
                required property string heading
                required property int index
                required property bool last
                required property int offset
                required property string shortcut
                readonly property bool showBinding: root.group === "keybinds" && !confirm

                anchors.horizontalCenter: list.contentItem.horizontalCenter
                contentMarginVertical: 8
                firstInGroup: first
                interactive: editable && root.store.writable
                lastInGroup: last
                width: root.columnWidth

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    SettingsLabelBlock {
                        Layout.fillWidth: true
                        headline: tile.confirm ? qsTr("Remove %1?").arg(tile.heading) : tile.heading
                        supportingMaximumLineCount: 1
                        supportingText: tile.confirm ? "" : tile.detail
                        visible: !tile.showBinding
                    }
                    Text {
                        id: command

                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        color: Config.md3.on_surface
                        elide: Text.ElideMiddle
                        font.family: Config.fontName
                        font.pixelSize: Md3.typeScale.bodyLarge.size
                        text: tile.detail
                        textFormat: Text.PlainText
                        visible: tile.showBinding

                        HoverHandler {
                            id: commandHover
                        }
                        Md3ToolTip {
                            maximumTextWidth: Math.min(580, tile.width - 48)
                            plainText: true
                            text: command.text
                            visible: command.truncated && commandHover.hovered && !list.moving
                        }
                    }
                    Rectangle {
                        Layout.rightMargin: 8
                        color: Config.md3.secondary_container
                        implicitHeight: 34
                        implicitWidth: Math.min(tile.width * 0.38, keyText.implicitWidth + 24)
                        radius: 11
                        visible: tile.showBinding

                        Text {
                            id: keyText

                            anchors.centerIn: parent
                            color: Config.md3.on_secondary_container
                            elide: Text.ElideRight
                            font.family: Config.fontName
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignHCenter
                            text: tile.shortcut
                            textFormat: Text.PlainText
                            width: parent.width - 16
                        }
                    }
                    RowLayout {
                        enabled: root.store.writable
                        spacing: 4
                        visible: !tile.confirm && tile.editable

                        Repeater {
                            model: root.ordered && list.count > 1 ? root.moveDirections : null

                            delegate: SettingsActionButton {
                                readonly property bool canMove: modelData < 0 ? tile.canMoveUp : tile.canMoveDown
                                required property int modelData

                                dimWhenDisabled: !canMove || root.store.readOnly
                                enabled: canMove
                                iconName: modelData < 0 ? "go-up-symbolic" : "go-down-symbolic"
                                iconOnly: true
                                implicitHeight: 36
                                tooltipText: modelData < 0 ? qsTr("Move up") : qsTr("Move down")

                                onClicked: root.store.edit(tile.index, {
                                    destination: tile.offset + modelData
                                })
                            }
                        }
                        SettingsActionButton {
                            dimWhenDisabled: root.store.readOnly
                            iconName: "document-edit-symbolic"
                            iconOnly: true
                            implicitHeight: 36
                            objectName: "umbriel.edit." + tile.index
                            tooltipText: qsTr("Edit")

                            onClicked: {
                                root.cancel();
                                root.selected = tile.index;
                            }
                        }
                        SettingsActionButton {
                            dimWhenDisabled: root.store.readOnly
                            iconName: "user-trash-symbolic"
                            iconOnly: true
                            implicitHeight: 36
                            tooltipText: qsTr("Remove")
                            visible: root.group !== "output"

                            onClicked: root.confirming = tile.index
                        }
                    }
                    SettingsActionButton {
                        text: qsTr("Cancel")
                        visible: tile.confirm

                        onClicked: root.cancel()
                    }
                    SettingsActionButton {
                        destructive: true
                        dimWhenDisabled: root.store.readOnly
                        enabled: root.store.writable
                        text: qsTr("Remove")
                        visible: tile.confirm

                        onClicked: root.store.edit(tile.index, {
                            remove: true
                        })
                    }
                }
            }
            footer: Item {
                height: Md3.spacing.xl
            }
            section.delegate: Item {
                id: header

                readonly property var info: entries.sections[section]
                required property string section

                height: !info ? 0 : info.first === 0 ? 40 : 56
                objectName: "umbriel.keybindSection." + section
                visible: !!info
                width: list.width

                RowLayout {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 5
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: 34
                    spacing: 10
                    width: root.columnWidth - 24

                    Text {
                        Layout.maximumWidth: parent.width - 100
                        Layout.minimumWidth: 0
                        color: Config.md3.primary
                        elide: Text.ElideRight
                        font.family: Config.fontName
                        font.pixelSize: Md3.typeScale.titleMedium.size
                        font.weight: Font.DemiBold
                        text: header.info?.title ?? ""
                        textFormat: Text.PlainText
                    }
                    Rectangle {
                        color: Config.md3.secondary_container
                        implicitHeight: 22
                        implicitWidth: Math.max(24, countLabel.implicitWidth + 14)
                        radius: 11

                        Text {
                            id: countLabel

                            anchors.centerIn: parent
                            color: Config.md3.on_secondary_container
                            font.family: Config.fontName
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            text: header.info ? header.info.last - header.info.first + 1 : ""
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        color: Config.alpha(Config.md3.outline_variant, 0.5)
                        implicitHeight: 1
                    }
                    SettingsActionButton {
                        dimWhenDisabled: false
                        enabled: root.store.writable
                        iconName: "list-add-symbolic"
                        iconOnly: true
                        implicitHeight: 34
                        objectName: "umbriel.addToSection." + header.section
                        tooltipText: qsTr("Add to %1").arg(header.info?.title ?? "")
                        visible: header.info?.source === root.store.data?.target && !root.store.readOnly

                        onClicked: root.addEntry(header.info.after)
                    }
                }
            }

            onMovementStarted: root.confirming = -1

            Text {
                anchors.centerIn: parent
                color: Config.md3.on_surface_variant
                font.family: Config.fontName
                font.pixelSize: 15
                text: root.store.data ? qsTr("No entries configured") : qsTr("Loading…")
                visible: !list.count && !root.store.error && (!!root.store.data || (root.store.busy && !loadingDelay.running))
            }
        }
    }
}
