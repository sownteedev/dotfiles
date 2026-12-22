import "../../"
import "../../components"
import "../../service"
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property string activeTab: "startup"
    readonly property bool contentMoving: startupSection.scrolling || userSection.scrolling || systemSection.scrolling
    readonly property bool headerActionEnabled: false
    readonly property bool headerActionVisible: false
    readonly property var matchingStartupEntries: root.matchingEntries(DiagnosticsService.startupApps)
    readonly property var matchingSystemEntries: root.matchingEntries(DiagnosticsService.systemServices)
    readonly property var matchingUserEntries: root.matchingEntries(DiagnosticsService.userServices)
    property int modelsRevision: 0
    property Timer refreshTimer: Timer {
        interval: 3000
        repeat: true
        running: root.visible && !root.contentMoving

        onTriggered: DiagnosticsService.refresh()
    }
    property alias searchQuery: searchInput.text

    function itemMatches(item, queryText) {
        var query = root.normalize(queryText);
        if (query === "")
            return true;

        var searchable = [item.name, item.file, item.description, item.exec, item.scope, item.path, item.state, item.subState, item.startup, item.enabled === true ? "on enabled active" : "off disabled inactive", item.manageable === true ? "manageable" : ""].join(" ");
        var tokens = query.split(" ");
        var normalizedSearchable = root.normalize(searchable);
        for (var tokenIndex = 0; tokenIndex < tokens.length; ++tokenIndex) {
            if (tokens[tokenIndex] !== "" && normalizedSearchable.indexOf(tokens[tokenIndex]) < 0)
                return false;
        }
        return true;
    }
    function matchingEntries(source) {
        var modelRevision = root.modelsRevision;
        var matches = [];
        for (var index = 0; index < source.count; ++index) {
            var entry = source.get(index);
            var payload = String(entry.payload || "");
            var item = {};
            try {
                item = JSON.parse(payload || "{}");
            } catch (error) {
                item = {};
            }
            if (root.itemMatches(item, root.searchQuery))
                matches.push({
                    "payload": payload,
                    "stableKey": String(entry.stableKey || item.name || item.path || "")
                });
        }
        return matches;
    }
    function normalize(value) {
        var text = String(value || "").toLowerCase();
        if (text.normalize)
            text = text.normalize("NFD");
        return text.replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9]+/g, " ").trim();
    }
    function refresh() {
        DiagnosticsService.refresh();
    }
    function syncFilteredModel(model, entries) {
        var keys = {};
        for (var entry of entries)
            keys[entry.stableKey] = true;
        for (var removeIdx = model.count - 1; removeIdx >= 0; --removeIdx) {
            if (!keys[model.get(removeIdx).stableKey])
                model.remove(removeIdx);
        }
        for (var insertIdx = 0; insertIdx < entries.length; ++insertIdx) {
            var nextEntry = entries[insertIdx];
            var existingIndex = insertIdx;
            while (existingIndex < model.count && model.get(existingIndex).stableKey !== nextEntry.stableKey)
                ++existingIndex;
            if (existingIndex === model.count) {
                model.insert(insertIdx, nextEntry);
            } else {
                if (existingIndex !== insertIdx)
                    model.move(existingIndex, insertIdx, 1);
                if (model.get(insertIdx).payload !== nextEntry.payload)
                    model.setProperty(insertIdx, "payload", nextEntry.payload);
            }
        }
    }
    function syncServiceModels() {
        root.syncFilteredModel(filteredStartupApps, root.matchingStartupEntries);
        root.syncFilteredModel(filteredUserServices, root.matchingUserEntries);
        root.syncFilteredModel(filteredSystemServices, root.matchingSystemEntries);
    }

    Component.onCompleted: {
        root.syncServiceModels();
        root.refresh();
    }
    onMatchingStartupEntriesChanged: Qt.callLater(root.syncServiceModels)
    onMatchingSystemEntriesChanged: Qt.callLater(root.syncServiceModels)
    onMatchingUserEntriesChanged: Qt.callLater(root.syncServiceModels)

    ListModel {
        id: filteredStartupApps
    }
    ListModel {
        id: filteredUserServices
    }
    ListModel {
        id: filteredSystemServices
    }
    Connections {
        function onDataChanged() {
            ++root.modelsRevision;
        }
        function onModelReset() {
            ++root.modelsRevision;
        }
        function onRowsInserted() {
            ++root.modelsRevision;
        }
        function onRowsMoved() {
            ++root.modelsRevision;
        }
        function onRowsRemoved() {
            ++root.modelsRevision;
        }

        target: DiagnosticsService.startupApps
    }
    Connections {
        function onDataChanged() {
            ++root.modelsRevision;
        }
        function onModelReset() {
            ++root.modelsRevision;
        }
        function onRowsInserted() {
            ++root.modelsRevision;
        }
        function onRowsMoved() {
            ++root.modelsRevision;
        }
        function onRowsRemoved() {
            ++root.modelsRevision;
        }

        target: DiagnosticsService.userServices
    }
    Connections {
        function onDataChanged() {
            ++root.modelsRevision;
        }
        function onModelReset() {
            ++root.modelsRevision;
        }
        function onRowsInserted() {
            ++root.modelsRevision;
        }
        function onRowsMoved() {
            ++root.modelsRevision;
        }
        function onRowsRemoved() {
            ++root.modelsRevision;
        }

        target: DiagnosticsService.systemServices
    }
    ColumnLayout {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        spacing: 14
        width: Math.min(920, parent.width)

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                border.color: searchInput.activeFocus ? Config.md3.primary : Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.55 : 0.42)
                border.width: searchInput.activeFocus ? 2 : 1
                color: Config.md3.surface_container_low
                radius: Md3.shape.full

                Behavior on border.color {
                    Md3ColorAnimation {
                        role: "state"
                    }
                }

                Md3Icon {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    color: searchInput.activeFocus ? Config.md3.primary : Config.md3.on_surface_variant
                    name: "system-search-symbolic"
                    size: 20
                }
                TextInput {
                    id: searchInput

                    activeFocusOnTab: true
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.leftMargin: 46
                    anchors.right: clearButton.visible ? clearButton.left : parent.right
                    anchors.rightMargin: clearButton.visible ? 8 : 16
                    anchors.top: parent.top
                    clip: true
                    color: Config.md3.on_surface
                    font.family: Config.fontName
                    font.letterSpacing: Md3.typeScale.bodyLarge.letterSpacing
                    font.pixelSize: Md3.typeScale.bodyLarge.size
                    font.weight: Font.Medium
                    selectByMouse: true
                    verticalAlignment: TextInput.AlignVCenter
                }
                Text {
                    anchors.fill: searchInput
                    color: Config.alpha(Config.md3.on_surface_variant, 0.65)
                    elide: Text.ElideRight
                    font: searchInput.font
                    text: qsTr("Filter startup apps, user services, or systemd units…")
                    verticalAlignment: Text.AlignVCenter
                    visible: searchInput.text === ""
                }
                Rectangle {
                    id: clearButton

                    Accessible.name: qsTr("Clear search")
                    Accessible.role: Accessible.Button
                    activeFocusOnTab: true
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    color: clearMouse.containsMouse ? Config.md3.surface_container_high : "transparent"
                    height: 30
                    radius: 15
                    visible: searchInput.text !== ""
                    width: 30

                    Md3Icon {
                        anchors.centerIn: parent
                        color: clearMouse.containsMouse ? Config.md3.on_surface : Config.md3.on_surface_variant
                        name: "edit-clear-symbolic"
                        size: 17
                    }
                    MouseArea {
                        id: clearMouse

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true

                        onClicked: searchInput.clear()
                    }
                }
            }
            SettingsActionButton {
                Layout.preferredHeight: 46
                Layout.preferredWidth: 46
                enabled: !DiagnosticsService.busy
                iconName: "view-refresh-symbolic"
                iconOnly: true
                spinning: DiagnosticsService.busy
                tonal: true
                tooltipText: qsTr("Refresh lists")

                onClicked: root.refresh()
            }
        }
        SettingsSegmentedControl {
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            accessibleName: qsTr("Service category")
            minimumSegmentWidth: 140
            options: [
                {
                    "label": qsTr("Startup Apps (%1)").arg(filteredStartupApps.count),
                    "value": "startup"
                },
                {
                    "label": qsTr("User Services (%1)").arg(filteredUserServices.count),
                    "value": "user"
                },
                {
                    "label": qsTr("System Services (%1)").arg(filteredSystemServices.count),
                    "value": "system"
                }
            ]
            selectedValue: root.activeTab

            onSelected: value => root.activeTab = value
        }
        StartupServiceList {
            id: startupSection

            accentColor: Config.md3.primary
            emptyText: root.searchQuery.trim() === "" ? qsTr("No startup applications found") : qsTr("No matching startup applications")
            kind: "startup"
            model: filteredStartupApps
            note: qsTr("Desktop entries launched automatically with your user session")
            title: qsTr("Startup Apps")
            visible: root.activeTab === "startup"

            onToggleRequested: (path, enabled) => DiagnosticsService.startupAction(path, enabled)
        }
        StartupServiceList {
            id: userSection

            accentColor: Config.md3.secondary
            emptyText: root.searchQuery.trim() === "" ? qsTr("No user services found") : qsTr("No matching user services")
            kind: "user"
            model: filteredUserServices
            note: qsTr("User systemd services; changes apply immediately without administrator access")
            title: qsTr("User Services")
            visible: root.activeTab === "user"

            onActionRequested: (name, action) => DiagnosticsService.serviceAction(name, action, "user")
        }
        StartupServiceList {
            id: systemSection

            accentColor: Config.md3.tertiary
            emptyText: root.searchQuery.trim() === "" ? qsTr("No system services found") : qsTr("No matching system services")
            kind: "system"
            model: filteredSystemServices
            note: qsTr("Administrator authorization may be required. Stopping services can affect networking or your desktop session.")
            title: qsTr("System Services")
            visible: root.activeTab === "system"

            onActionRequested: (name, action) => DiagnosticsService.serviceAction(name, action, "system")
        }
    }
}
