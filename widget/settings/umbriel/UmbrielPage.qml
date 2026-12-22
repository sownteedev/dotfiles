pragma ComponentBehavior: Bound
import "../../../"
import "../../../components"
import "../../../service"
import "."
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: root

    readonly property bool advanced: section?.key === "advanced"
    property real availableWidth: width
    property string collection: ""
    readonly property real columnWidth: Math.min(Md3.settings.columnWidth, availableWidth)
    readonly property var dotfilePaths: collection ? [] : rows.map(row => row.path).filter(path => UmbrielService.canApplyToDotfiles(path))
    readonly property bool headerActionEnabled: !UmbrielService.busy && !records.busy && !panel?.editing
    readonly property string headerActionIcon: "view-refresh-symbolic"
    readonly property bool headerActionSpinning: manualRefresh && !refreshDelay.running
    readonly property string headerActionText: qsTr("Refresh")
    readonly property bool headerActionVisible: true
    readonly property bool headerResetVisible: false
    property bool manualRefresh: false
    readonly property var names: ({
            workspace: qsTr("Workspace rules"),
            output: qsTr("Output profiles"),
            "input.device": qsTr("Device overrides"),
            "animation.beziers": qsTr("Bézier curves"),
            "animation.springs": qsTr("Springs"),
            "effects.preset": qsTr("Effect presets"),
            "effects.pool": qsTr("Effect pools"),
            events: qsTr("Lid events"),
            drm: qsTr("DRM exclusions"),
            security_context_rule: qsTr("Security contexts"),
            input: qsTr("X11 input access"),
            global_shortcuts: qsTr("Global shortcuts")
        })
    readonly property RecordPanel panel: recordPanel.item as RecordPanel
    property string popupKey: ""
    readonly property var rows: {
        if (!section || section.collection || advanced)
            return [];
        const source = UmbrielService.editablePaths;
        const switches = new Set(source.filter(path => path.endsWith(".enabled")));
        const grouped = {};
        for (const path of source) {
            if (!path.startsWith(section.key + ".") && !section.groups.includes(path.split(".")[0]))
                continue;
            const name = path.slice(0, path.lastIndexOf("."));
            if (!grouped[name])
                grouped[name] = [];
            const keys = grouped[name];
            if (switches.has(path)) {
                const prefix = path.slice(0, path.lastIndexOf(".") + 1);
                const first = keys.findIndex(key => key.startsWith(prefix));
                keys.splice(first < 0 ? keys.length : first, 0, path);
            } else {
                keys.push(path);
            }
        }
        const names = section.groups.concat(Object.keys(grouped).filter(name => !section.groups.includes(name)));
        const model = [];
        for (const name of names) {
            const keys = grouped[name] || [];
            const collapsible = switches.has(keys[0]);
            for (const [index, path] of keys.entries()) {
                const parents = [];
                let group = path;
                while (group.includes(".")) {
                    group = group.slice(0, group.lastIndexOf("."));
                    const toggle = group + ".enabled";
                    if (toggle !== path && switches.has(toggle))
                        parents.push(toggle);
                }
                const detail = collapsible && index > 0;
                model.push({
                    path,
                    parents,
                    title: index === 0 ? groupTitle(name) : "",
                    last: index === keys.length - 1,
                    count: detail ? keys.length - 1 : 1,
                    offset: detail ? index - 1 : 0
                });
            }
        }
        return model;
    }
    property var section: null
    readonly property bool showX11Access: !!UmbrielService.schema["input.x11_input_allow"] && !UmbrielService.values["input.x11_input_allow"]
    readonly property var tools: ({
            workspaces: ["workspace", "output"],
            input: showX11Access ? ["input.device", "input"] : ["input.device"],
            animation: ["animation.beziers", "animation.springs"],
            effects: ["effects.preset", "effects.pool"],
            advanced: ["events", "drm", "security_context_rule"]
        })[section?.key] ?? []

    function goBack() {
        if (panel?.editing || panel?.confirming >= 0) {
            panel.cancel();
            return true;
        }
        if (collection !== initialCollection()) {
            collection = initialCollection();
            return true;
        }
        return false;
    }
    function groupTitle(name) {
        if (name === "screencast")
            return qsTr("Screen sharing");
        if (name === "overview.switcher")
            return qsTr("Window switcher · Alt+Tab");
        if (name.startsWith("hot_corners."))
            return qsTr("Hot corners · %1").arg(titleCase(name.split(".")[1]));
        if (!name.startsWith(section.key))
            return titleCase(name);
        if (name === section.key)
            return section.title;
        return titleCase(name.slice(section.key.length + 1).replace(/\./g, " · "));
    }
    function initialCollection() {
        return section?.key === "advanced" ? "events" : section?.collection || "";
    }
    function optionLabel(path) {
        switch (path) {
        case "input.x11_input_allow":
            return qsTr("Allow X11 input without prompting");
        case "overview.switcher.style":
            return qsTr("Switcher layout");
        case "overview.switcher.mru":
            return qsTr("Most recently used first");
        case "overview.switcher.show_caption":
            return qsTr("Show window title");
        case "overview.switcher.show_count":
            return qsTr("Show position and total");
        case "overview.switcher.show_all_outputs":
            return qsTr("Include all displays");
        default:
            return titleCase(path.split(".").pop());
        }
    }
    function reviewDotfiles() {
        popupKey = "";
        review.present();
    }
    function showChoice(anchor, path) {
        const point = anchor.mapToItem(root, 0, 0);
        const spec = UmbrielService.schema[path];
        const values = UmbrielService.values[path]?.choices ?? (spec.type === "bool" ? [true, false] : spec.values);
        const desired = Math.min(values.length * selector.rowHeight + 16, height - 24);
        const below = point.y + anchor.height + 6;
        selector.openAbove = height - below < desired + 12 && point.y > height - below;
        selector.maxPopupHeight = Math.max(48, selector.openAbove ? point.y - 18 : height - below - 12);
        selector.popupY = selector.openAbove ? point.y - Math.min(desired, selector.maxPopupHeight) - 6 : below;
        selector.rightMargin = Math.max(12, Math.min(width - selector.popupWidth - 12, width - point.x - anchor.width));
        selector.model = values.map(value => ({
                    label: typeof value === "boolean" ? (value ? qsTr("On") : qsTr("Off")) : String(value),
                    value: value
                }));
        popupKey = path;
    }
    function titleCase(name) {
        const words = name.replace(/_/g, " ").replace(/\bms$/, "(ms)").replace(/\bpx$/, "(px)").replace(/\b(csd|fps)\b/g, word => word.toUpperCase()).replace(/xwayland/g, "Xwayland");
        return words.charAt(0).toUpperCase() + words.slice(1);
    }
    function triggerHeaderAction() {
        if (!headerActionEnabled)
            return;
        popupKey = "";
        refreshDelay.restart();
        manualRefresh = true;
        if (collection)
            records.refresh();
        UmbrielService.refresh(true);
    }

    onHeaderActionEnabledChanged: if (headerActionEnabled)
        manualRefresh = false
    onHeightChanged: popupKey = ""
    onSectionChanged: {
        popupKey = "";
        manualRefresh = false;
        collection = initialCollection();
    }
    onWidthChanged: popupKey = ""

    Timer {
        id: refreshDelay

        interval: 200
    }
    UmbrielRecords {
        id: records

        group: root.collection
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        SettingsSegmentedControl {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.maximumWidth: root.columnWidth
            Layout.preferredHeight: 48
            accessibleName: root.section?.title ?? ""
            clip: true
            enabled: !root.panel?.editing
            minimumSegmentWidth: 140
            options: {
                const tabs = root.tools.map(key => ({
                            label: root.names[key],
                            value: key
                        }));
                if (root.advanced)
                    tabs.push({
                        label: qsTr("Schema"),
                        value: "options"
                    });
                else if (tabs.length)
                    tabs.unshift({
                        label: qsTr("Options"),
                        value: "options"
                    });
                return tabs;
            }
            selectedValue: root.collection || "options"
            visible: root.tools.length > 0

            onGeometryStableChanged: if (geometryStable && visible)
                revealSelection()
            onSelected: value => {
                root.popupKey = "";
                root.collection = value === "options" ? "" : value;
            }
        }
        Loader {
            id: recordPanel

            Layout.fillHeight: true
            Layout.fillWidth: true
            active: root.collection !== ""
            visible: active

            sourceComponent: RecordPanel {
                columnWidth: root.columnWidth
                nested: root.collection !== root.section?.collection && !root.tools.includes(root.collection)
                store: records
                title: root.names[root.collection] ?? root.section?.title ?? ""

                onBack: root.goBack()
                onShortcuts: root.collection = "global_shortcuts"
            }
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            Layout.maximumWidth: root.columnWidth
            color: UmbrielService.error ? Config.md3.error : Config.md3.on_surface_variant
            font.family: Config.fontName
            font.pixelSize: 14
            text: {
                if (UmbrielService.error)
                    return UmbrielService.error + qsTr("  ·  Refresh to retry.");
                if (UmbrielService.connected && !UmbrielService.supportsOverrides)
                    return qsTr("Read only: update SownteeShell Core to edit Umbriel overrides.");
                if (UmbrielService.connected && !UmbrielService.overridesPath)
                    return qsTr("Read only: start Umbriel with --overrides to save settings.");
                return "";
            }
            textFormat: Text.PlainText
            visible: !root.collection && text !== ""
            wrapMode: Text.Wrap
        }
        Loader {
            Layout.fillHeight: true
            Layout.fillWidth: true
            active: root.advanced && !root.collection && UmbrielService.connected
            visible: active

            sourceComponent: SchemaSummary {
                columnWidth: root.columnWidth
            }
        }
        ListView {
            id: content

            Layout.fillHeight: true
            Layout.fillWidth: true
            bottomMargin: Md3.spacing.xl
            boundsBehavior: Flickable.StopAtBounds
            cacheBuffer: 320
            clip: true
            currentIndex: -1
            model: root.rows
            spacing: 0
            visible: !root.collection && !root.advanced

            ScrollBar.vertical: SlimScrollBar {
                accentColor: Config.md3.secondary
            }
            delegate: Loader {
                id: row

                readonly property bool expanded: modelData.parents.every(path => UmbrielService.currentValue(path) !== false)
                readonly property real fraction: Math.max(0, Math.min(1, reveal * modelData.count - modelData.offset))
                required property int index
                required property var modelData
                property real reveal: expanded ? 1 : 0

                active: fraction > 0
                anchors.horizontalCenter: content.contentItem.horizontalCenter
                clip: fraction < 1
                height: Math.round(implicitHeight * fraction)
                visible: active
                width: root.columnWidth

                Behavior on reveal {
                    Md3NumberAnimation {
                        role: "transform"
                    }
                }
                sourceComponent: Column {
                    spacing: Md3.settings.headerGap
                    topPadding: row.index === 0 ? 0 : row.modelData.title ? Md3.settings.groupGap : Md3.settings.rowGap

                    transform: Translate {
                        y: (row.reveal - 1) * Md3.spacing.md
                    }

                    Loader {
                        active: row.modelData.title !== ""
                        visible: active
                        width: parent.width

                        sourceComponent: SettingsExpressiveGroup {
                            accentColor: Config.md3.secondary
                            iconName: root.section?.icon ?? ""
                            title: row.modelData.title
                        }
                    }
                    OptionRow {
                        firstInGroup: row.modelData.title !== ""
                        label: root.optionLabel(optionKey)
                        lastInGroup: row.modelData.last || (firstInGroup && optionKey.endsWith(".enabled") && current === false)
                        optionKey: row.modelData.path
                        width: parent.width

                        onSelectRequested: (anchor, path) => root.showChoice(anchor, path)
                    }
                }
            }

            onModelChanged: {
                root.popupKey = "";
                positionViewAtBeginning();
            }
            onMovementStarted: root.popupKey = ""

            Text {
                anchors.centerIn: parent
                color: Config.md3.on_surface_variant
                font.family: Config.fontName
                font.pixelSize: 14
                text: qsTr("No options available in this session")
                visible: !root.rows.length && !root.advanced && !root.collection && !UmbrielService.error
            }
        }
    }
    DotfileReview {
        id: review

        canApply: root.headerActionEnabled
        paths: root.dotfilePaths
    }
    SelectPopup {
        id: selector

        anchors.fill: parent
        itemActive: item => item && item.value === UmbrielService.values[root.popupKey]?.effective
        opened: root.popupKey !== ""
        surfaceColor: Config.appPopupSurface

        onDismissed: root.popupKey = ""
        onItemSelected: item => {
            UmbrielService.save(root.popupKey, item.value);
            root.popupKey = "";
        }
    }
}
