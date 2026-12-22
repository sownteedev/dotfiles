import "../../"
import "../../components"
import "../../service"
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: root

    property bool accountMenuOpen: false
    property var accounts: []
    property date anchorDate: new Date()
    property bool calendarMenuOpen: false
    property var calendars: []
    readonly property bool compact: panelCard.width < 560
    property var events: []
    readonly property bool filtersActive: selectedAccountId !== "" || selectedCalendarId !== "" || rangeMode !== "all" || root.query !== ""
    property bool opened: false
    property alias query: queryInput.text
    property string rangeMode: "all"
    readonly property var results: root.opened ? buildResults() : []
    property string selectedAccountId: ""
    property string selectedCalendarId: ""
    property date todayDate: startOfDay(new Date())

    signal closed
    signal resultSelected(var eventData, var resolvedDate)

    function accountOptions() {
        var list = [
            {
                "id": "",
                "label": qsTr("All accounts"),
                "provider": ""
            }
        ];
        var accs = root.accounts || [];
        for (var i = 0; i < accs.length; ++i) {
            var acc = accs[i];
            if (!acc)
                continue;
            list.push({
                "id": String(acc.id || ""),
                "label": String(acc.displayName || acc.email || root.providerLabel(String(acc.provider || ""))),
                "provider": String(acc.provider || "")
            });
        }
        return list;
    }
    function activateSelection() {
        if (results.length === 0)
            return;
        var index = resultList.currentIndex < 0 ? 0 : resultList.currentIndex;
        if (index < results.length) {
            var entry = results[index];
            root.resultSelected(entry.eventData, entry.displayDate);
        }
    }
    function activeFilterSummary() {
        var summary = [];
        if (rangeMode !== "all")
            summary.push(rangeLabel());
        if (selectedAccountId !== "")
            summary.push(selectedAccountLabel());
        if (selectedCalendarId !== "")
            summary.push(selectedCalendarLabel());
        return summary.join(" · ");
    }
    function addDays(value, amount) {
        return new Date(value.getFullYear(), value.getMonth(), value.getDate() + amount);
    }
    function buildResults() {
        var values = events || [];
        var wanted = root.query.trim().toLowerCase();
        var today = startOfDay(root.todayDate);
        var rangeStart = null;
        var rangeEnd = null;
        if (root.rangeMode === "week") {
            rangeStart = startOfDay(root.anchorDate);
            var weekOffset = rangeStart.getDay() === 0 ? -6 : 1 - rangeStart.getDay();
            rangeStart = addDays(rangeStart, weekOffset);
            rangeEnd = addDays(rangeStart, 7);
        } else if (root.rangeMode === "month") {
            rangeStart = new Date(root.anchorDate.getFullYear(), root.anchorDate.getMonth(), 1);
            rangeEnd = new Date(root.anchorDate.getFullYear(), root.anchorDate.getMonth() + 1, 1);
        }

        var calendarMap = {};
        var calList = root.calendars || [];
        for (var c = 0; c < calList.length; ++c) {
            if (calList[c])
                calendarMap[String(calList[c].id || "")] = calList[c];
        }

        var result = [];
        for (var index = 0; index < values.length; ++index) {
            var eventData = values[index];
            if (!eventData)
                continue;
            var matchingCalendar = calendarMap[String(eventData.calendarId || "")] || null;
            if (matchingCalendar && matchingCalendar.visible === false)
                continue;
            if (root.selectedAccountId !== "") {
                var eventAccId = String(eventData.accountId || (matchingCalendar ? matchingCalendar.accountId : "") || "");
                if (eventAccId !== root.selectedAccountId)
                    continue;
            }
            if (root.selectedCalendarId !== "" && String(eventData.calendarId || "") !== root.selectedCalendarId)
                continue;

            var haystack = [eventData.title, eventData.description, eventData.location, eventData.accountName, eventData.accountEmail, eventData.calendarName, eventData.taskListName].join(" ").toLowerCase();
            if (wanted !== "" && haystack.indexOf(wanted) < 0)
                continue;

            var recType = CalendarService.eventRecurrenceType(eventData);
            var resolved = resolveOccurrenceDate(eventData, recType, rangeStart, rangeEnd, today);
            if (!resolved)
                continue;

            var resolvedDay = startOfDay(resolved);
            result.push({
                "displayDate": resolved,
                "dayTime": resolvedDay.getTime(),
                "eventData": eventData,
                "isRecurring": recType !== "none",
                "isUpcoming": resolvedDay.getTime() >= today.getTime(),
                "startTime": eventData.allDay ? -1 : (resolved.getHours() * 60 + resolved.getMinutes())
            });
        }

        result.sort(function (first, second) {
            if (first.isUpcoming !== second.isUpcoming)
                return first.isUpcoming ? -1 : 1;
            if (first.dayTime !== second.dayTime)
                return first.isUpcoming ? (first.dayTime - second.dayTime) : (second.dayTime - first.dayTime);
            if (first.startTime !== second.startTime)
                return first.startTime - second.startTime;
            return String(first.eventData.title || "").localeCompare(String(second.eventData.title || ""));
        });
        return result.slice(0, 100);
    }
    function calendarOptions() {
        var list = [
            {
                "color": "",
                "id": "",
                "isTask": false,
                "label": qsTr("All calendars")
            }
        ];
        var cals = root.calendars || [];
        for (var i = 0; i < cals.length; ++i) {
            var cal = cals[i];
            if (!cal || cal.visible === false)
                continue;
            if (root.selectedAccountId !== "" && String(cal.accountId || "") !== root.selectedAccountId)
                continue;
            list.push({
                "color": String(cal.color || ""),
                "id": String(cal.id || ""),
                "isTask": Boolean(cal.isTaskList),
                "label": String(cal.name || (cal.isTaskList ? qsTr("Tasks") : qsTr("Calendar")))
            });
        }
        return list;
    }
    function clearFilters() {
        root.query = "";
        root.selectedAccountId = "";
        root.selectedCalendarId = "";
        root.rangeMode = "all";
        root.accountMenuOpen = false;
        root.calendarMenuOpen = false;
        queryInput.forceActiveFocus();
    }
    function closeMenus() {
        root.accountMenuOpen = false;
        root.calendarMenuOpen = false;
    }
    function focusSearchInput(selectExisting) {
        queryInput.forceActiveFocus();
        if (selectExisting && queryInput.text !== "")
            queryInput.selectAll();
    }
    function formatMetadata(eventData) {
        var parts = [];
        var start = new Date(eventData.start);
        var end = eventData.end ? new Date(eventData.end) : null;
        if (eventData.allDay) {
            parts.push(qsTr("All day"));
        } else if (!isNaN(start.getTime())) {
            var timeStr = Qt.formatTime(start, "HH:mm");
            if (end && !isNaN(end.getTime()))
                timeStr += " – " + Qt.formatTime(end, "HH:mm");
            parts.push(timeStr);
        }
        var location = String(eventData.location || "").replace(/\s+/g, " ").trim();
        if (location !== "")
            parts.push(location);

        var sourceName = eventData.isTask ? (eventData.taskListName || qsTr("Tasks")) : (eventData.calendarName || qsTr("Calendar"));
        if (sourceName !== "")
            parts.push(sourceName);
        if ((root.accounts || []).length > 1 && eventData.accountName)
            parts.push(String(eventData.accountName));
        return parts.join(" · ");
    }
    function formatRelativeBadge(displayDate) {
        var target = startOfDay(displayDate);
        var today = startOfDay(root.todayDate);
        var diffDays = Math.round((target.getTime() - today.getTime()) / 86400000);
        if (diffDays === 0)
            return qsTr("Today");
        if (diffDays === 1)
            return qsTr("Tomorrow");
        if (diffDays === -1)
            return qsTr("Yesterday");
        if (target.getFullYear() !== today.getFullYear())
            return String(target.getFullYear());
        if (diffDays > 1 && diffDays <= 14)
            return qsTr("In %1d").arg(diffDays);
        return "";
    }
    function moveSelection(amount) {
        if (results.length === 0)
            return;
        var nextIndex = resultList.currentIndex < 0 ? (amount > 0 ? 0 : results.length - 1) : (resultList.currentIndex + amount + results.length) % results.length;
        resultList.currentIndex = nextIndex;
        resultList.positionViewAtIndex(nextIndex, ListView.Contain);
    }
    function parseDateOnly(value) {
        var parts = String(value || "").slice(0, 10).split("-");
        if (parts.length !== 3)
            return new Date(NaN);
        return new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
    }
    function providerLabel(provider) {
        if (provider === "microsoft")
            return qsTr("Microsoft 365");
        if (provider === "caldav" || provider === "icloud")
            return qsTr("iCloud");
        return qsTr("Google");
    }
    function rangeLabel() {
        if (rangeMode === "week")
            return qsTr("This week");
        if (rangeMode === "month")
            return qsTr("This month");
        return qsTr("All dates");
    }
    function resolveOccurrenceDate(eventData, recType, rangeStart, rangeEnd, today) {
        var eventStart = eventData.allDay ? parseDateOnly(eventData.start) : new Date(eventData.start);
        var eventEnd = eventData.allDay ? parseDateOnly(eventData.end) : new Date(eventData.end);
        if (isNaN(eventStart.getTime()))
            return null;
        if (isNaN(eventEnd.getTime()) || eventEnd <= eventStart)
            eventEnd = eventData.allDay ? addDays(eventStart, 1) : new Date(eventStart.getTime() + 3600000);

        var firstDay = startOfDay(eventStart);
        var lastDayExclusive = eventData.allDay ? startOfDay(eventEnd) : addDays(startOfDay(new Date(eventEnd.getTime() - 1)), 1);
        if (lastDayExclusive <= firstDay)
            lastDayExclusive = addDays(firstDay, 1);

        if (recType === "none") {
            if (rangeStart) {
                if (lastDayExclusive <= rangeStart || firstDay >= rangeEnd)
                    return null;
                return firstDay < rangeStart ? rangeStart : eventStart;
            }
            return eventStart;
        }

        if (rangeStart) {
            for (var scan = new Date(rangeStart); scan < rangeEnd; scan = addDays(scan, 1)) {
                if (CalendarService.eventOccursOnDay(eventData, scan))
                    return withEventTime(scan, eventStart, eventData.allDay);
            }
            return null;
        }

        if (firstDay >= today)
            return eventStart;

        if (recType === "yearly") {
            var baseYear = today.getFullYear();
            for (var yearOffset = 0; yearOffset <= 4; ++yearOffset) {
                var targetYear = baseYear + yearOffset;
                var maxDay = new Date(targetYear, firstDay.getMonth() + 1, 0).getDate();
                var yearlyCandidate = new Date(targetYear, firstDay.getMonth(), Math.min(firstDay.getDate(), maxDay));
                if (yearlyCandidate < today)
                    continue;
                if (CalendarService.eventOccursOnDay(eventData, yearlyCandidate))
                    return withEventTime(yearlyCandidate, eventStart, eventData.allDay);
            }
            return eventStart;
        }

        if (recType === "monthly") {
            for (var monthOffset = 0; monthOffset <= 12; ++monthOffset) {
                var probeMonth = new Date(today.getFullYear(), today.getMonth() + monthOffset, 1);
                var monthMaxDay = new Date(probeMonth.getFullYear(), probeMonth.getMonth() + 1, 0).getDate();
                var monthlyCandidate = new Date(probeMonth.getFullYear(), probeMonth.getMonth(), Math.min(firstDay.getDate(), monthMaxDay));
                if (monthlyCandidate < today)
                    continue;
                if (CalendarService.eventOccursOnDay(eventData, monthlyCandidate))
                    return withEventTime(monthlyCandidate, eventStart, eventData.allDay);
            }
            return eventStart;
        }

        var maxDays = recType === "weekly" ? 28 : 14;
        for (var dayOffset = 0; dayOffset < maxDays; ++dayOffset) {
            var candidate = addDays(today, dayOffset);
            if (CalendarService.eventOccursOnDay(eventData, candidate))
                return withEventTime(candidate, eventStart, eventData.allDay);
        }
        return eventStart;
    }
    function selectedAccountLabel() {
        if (root.selectedAccountId === "")
            return qsTr("Account");
        var accs = root.accounts || [];
        for (var i = 0; i < accs.length; ++i) {
            if (String(accs[i].id || "") === root.selectedAccountId)
                return String(accs[i].displayName || accs[i].email || root.providerLabel(String(accs[i].provider || "")));
        }
        return qsTr("Account");
    }
    function selectedAccountProvider() {
        if (root.selectedAccountId === "")
            return "";
        var accs = root.accounts || [];
        for (var i = 0; i < accs.length; ++i) {
            if (String(accs[i].id || "") === root.selectedAccountId)
                return String(accs[i].provider || "");
        }
        return "";
    }
    function selectedCalendarColor() {
        if (root.selectedCalendarId === "")
            return "";
        var cals = root.calendars || [];
        for (var i = 0; i < cals.length; ++i) {
            if (String(cals[i].id || "") === root.selectedCalendarId)
                return String(cals[i].color || "");
        }
        return "";
    }
    function selectedCalendarLabel() {
        if (root.selectedCalendarId === "")
            return qsTr("Calendar");
        var cals = root.calendars || [];
        for (var i = 0; i < cals.length; ++i) {
            if (String(cals[i].id || "") === root.selectedCalendarId)
                return String(cals[i].name || qsTr("Calendar"));
        }
        return qsTr("Calendar");
    }
    function startOfDay(value) {
        return new Date(value.getFullYear(), value.getMonth(), value.getDate());
    }
    function withEventTime(dayDate, sourceStart, allDay) {
        if (allDay)
            return new Date(dayDate.getFullYear(), dayDate.getMonth(), dayDate.getDate());
        return new Date(dayDate.getFullYear(), dayDate.getMonth(), dayDate.getDate(), sourceStart.getHours(), sourceStart.getMinutes(), sourceStart.getSeconds());
    }

    enabled: root.opened
    visible: root.opened || backdrop.opacity > 0.01

    Keys.onEscapePressed: event => {
        if (root.accountMenuOpen || root.calendarMenuOpen) {
            root.closeMenus();
        } else {
            root.closed();
        }
        event.accepted = true;
    }
    onOpenedChanged: {
        if (opened) {
            root.todayDate = startOfDay(new Date());
            root.closeMenus();
            Qt.callLater(function () {
                if (root.opened)
                    root.focusSearchInput(true);
            });
        } else {
            root.closeMenus();
        }
    }
    onResultsChanged: Qt.callLater(function () {
        resultList.currentIndex = root.results.length > 0 && root.query.trim() !== "" ? 0 : -1;
        resultList.positionViewAtBeginning();
    })
    onSelectedAccountIdChanged: {
        if (root.selectedCalendarId === "")
            return;
        var valid = false;
        var opts = root.calendarOptions();
        for (var i = 0; i < opts.length; ++i) {
            if (opts[i].id === root.selectedCalendarId) {
                valid = true;
                break;
            }
        }
        if (!valid)
            root.selectedCalendarId = "";
    }

    // Subtle backdrop scrim; clicking outside dismisses Search cleanly
    Rectangle {
        id: backdrop

        anchors.fill: parent
        color: Config.appPopupScrim
        opacity: root.opened ? 1 : 0

        Behavior on opacity {
            Md3NumberAnimation {
                role: "state"
            }
        }

        MouseArea {
            acceptedButtons: Qt.AllButtons
            anchors.fill: parent
            hoverEnabled: true

            onClicked: {
                if (root.accountMenuOpen || root.calendarMenuOpen)
                    root.closeMenus();
                else
                    root.closed();
            }
            onWheel: wheel => wheel.accepted = true
        }
    }
    ShellShadow {
        active: root.opened
        cornerRadius: panelCard.radius
        level: 4
        target: panelCard
        z: 1
    }

    // Centered command-palette search surface (horizontally & vertically centered in Calendar)
    Rectangle {
        id: panelCard

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.opened ? 0 : -8
        border.color: Config.appPopupOutline
        border.width: 1
        clip: true
        color: Config.appPopupSurface
        height: Math.min(548, Math.max(300, root.height - 64))
        opacity: root.opened ? 1 : 0
        radius: 18
        scale: root.opened ? 1 : 0.98
        width: Math.min(640, Math.max(360, root.width - 40))
        z: 2

        Behavior on anchors.verticalCenterOffset {
            Md3NumberAnimation {
                role: "microSpatial"
            }
        }
        Behavior on opacity {
            Md3NumberAnimation {
                role: "state"
            }
        }
        Behavior on scale {
            Md3NumberAnimation {
                role: "microSpatial"
            }
        }

        MouseArea {
            acceptedButtons: Qt.AllButtons
            anchors.fill: parent
            hoverEnabled: true

            onClicked: root.closeMenus()
            onWheel: wheel => wheel.accepted = true
        }
        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Integrated top search bar (flush, borderless input)
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 54

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 14
                    spacing: 12

                    Md3Icon {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredHeight: 20
                        Layout.preferredWidth: 20
                        color: queryInput.activeFocus || root.query !== "" ? Config.md3.primary : Config.md3.on_surface_variant
                        name: "search"
                        size: 20

                        Behavior on color {
                            Md3ColorAnimation {
                                role: "state"
                            }
                        }
                    }
                    TextField {
                        id: queryInput

                        Accessible.name: qsTr("Search events and tasks")
                        Layout.alignment: Qt.AlignVCenter
                        Layout.fillHeight: true
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        bottomPadding: 0
                        color: Config.md3.on_surface
                        font.family: Config.fontName
                        font.pixelSize: 15
                        leftPadding: 0
                        placeholderText: qsTr("Search events, tasks, locations…")
                        placeholderTextColor: Config.alpha(Config.md3.on_surface_variant, 0.68)
                        rightPadding: 0
                        selectByMouse: true
                        topPadding: 0
                        verticalAlignment: TextInput.AlignVCenter

                        background: Item {
                        }

                        Keys.onDownPressed: event => {
                            root.moveSelection(1);
                            event.accepted = true;
                        }
                        Keys.onEscapePressed: event => {
                            if (root.accountMenuOpen || root.calendarMenuOpen)
                                root.closeMenus();
                            else
                                root.closed();
                            event.accepted = true;
                        }
                        Keys.onUpPressed: event => {
                            root.moveSelection(-1);
                            event.accepted = true;
                        }
                        onAccepted: root.activateSelection()
                    }
                    Rectangle {
                        id: clearQueryBtn

                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: 28
                        color: clearMouse.pressed ? Config.md3.surface_container_highest : clearMouse.containsMouse ? Config.md3.surface_container_high : "transparent"
                        radius: Md3.shape.full
                        visible: root.query !== ""

                        Behavior on color {
                            Md3ColorAnimation {
                                role: "state"
                            }
                        }

                        Md3Icon {
                            anchors.centerIn: parent
                            color: clearMouse.containsMouse ? Config.md3.on_surface : Config.md3.on_surface_variant
                            name: "close"
                            size: 16
                        }
                        MouseArea {
                            id: clearMouse

                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true

                            onClicked: {
                                root.query = "";
                                queryInput.forceActiveFocus();
                            }
                        }
                    }
                    Rectangle {
                        id: escBadge

                        Accessible.name: qsTr("Close search")
                        Accessible.role: Accessible.Button
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredHeight: 26
                        Layout.preferredWidth: escText.implicitWidth + 16
                        border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.55 : 0.38)
                        border.width: 1
                        color: escMouse.pressed ? Config.md3.surface_container_high : escMouse.containsMouse ? Config.md3.surface_container : Config.md3.surface_container_low
                        radius: 7

                        Behavior on color {
                            Md3ColorAnimation {
                                role: "state"
                            }
                        }

                        Text {
                            id: escText

                            anchors.centerIn: parent
                            color: escMouse.containsMouse ? Config.md3.on_surface : Config.md3.on_surface_variant
                            font.family: Config.fontName
                            font.pixelSize: 11
                            font.weight: 600
                            text: "Esc"
                        }
                        MouseArea {
                            id: escMouse

                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true

                            onClicked: root.closed()
                        }
                    }
                }
            }

            // Crisp hairline divider
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.42 : 0.26)
            }

            // Compact, aligned filter toolbar
            Item {
                id: filterBar

                Layout.fillWidth: true
                Layout.preferredHeight: filterGrid.implicitHeight + 20

                GridLayout {
                    id: filterGrid

                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    columnSpacing: 8
                    columns: root.compact ? 1 : 2
                    rowSpacing: 8

                    // Compact segmented date range pill
                    Rectangle {
                        id: rangePill

                        readonly property int selectedIndex: root.rangeMode === "week" ? 1 : root.rangeMode === "month" ? 2 : 0

                        Layout.fillWidth: root.compact
                        Layout.preferredHeight: 32
                        Layout.preferredWidth: root.compact ? 0 : 258
                        border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.48 : 0.30)
                        border.width: 1
                        color: Config.md3.surface_container_low
                        radius: 10

                        Rectangle {
                            color: Config.md3.secondary_container
                            height: rangePill.height - 6
                            radius: 7
                            width: Math.max(0, (rangePill.width - 6) / 3)
                            x: 3 + rangePill.selectedIndex * width
                            y: 3

                            Behavior on x {
                                Md3NumberAnimation {
                                    role: "microSpatial"
                                }
                            }
                        }
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: 3
                            spacing: 0

                            Repeater {
                                model: [
                                    {
                                        "key": "all",
                                        "label": qsTr("All dates")
                                    },
                                    {
                                        "key": "week",
                                        "label": qsTr("This week")
                                    },
                                    {
                                        "key": "month",
                                        "label": qsTr("This month")
                                    }
                                ]

                                Item {
                                    id: segBtn

                                    required property var modelData
                                    readonly property bool selected: root.rangeMode === modelData.key

                                    Layout.fillHeight: true
                                    Layout.fillWidth: true
                                    Layout.preferredWidth: 1

                                    Text {
                                        anchors.centerIn: parent
                                        color: segBtn.selected ? Config.md3.on_secondary_container : (segHover.hovered ? Config.md3.on_surface : Config.md3.on_surface_variant)
                                        font.family: Config.fontName
                                        font.pixelSize: 12
                                        font.weight: segBtn.selected ? 600 : 500
                                        text: segBtn.modelData.label

                                        Behavior on color {
                                            Md3ColorAnimation {
                                                role: "state"
                                            }
                                        }
                                    }
                                    HoverHandler {
                                        id: segHover

                                        cursorShape: Qt.PointingHandCursor
                                    }
                                    TapHandler {
                                        onTapped: {
                                            root.closeMenus();
                                            root.rangeMode = segBtn.modelData.key;
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Account + Calendar filter pills + inline Reset
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 8

                        // Account filter pill
                        Rectangle {
                            id: accountChip

                            readonly property bool active: root.selectedAccountId !== ""

                            Layout.fillWidth: true
                            Layout.minimumWidth: 110
                            Layout.preferredHeight: 32
                            border.color: active ? Config.alpha(Config.md3.primary, 0.50) : root.accountMenuOpen ? Config.alpha(Config.md3.primary, 0.42) : Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.48 : 0.30)
                            border.width: 1
                            color: active ? Config.alpha(Config.md3.primary, Config.lightTheme ? 0.12 : 0.16) : accMouse.containsMouse || root.accountMenuOpen ? Config.md3.surface_container : Config.md3.surface_container_low
                            radius: 10

                            Behavior on border.color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }
                            Behavior on color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 7

                                CalendarProviderIcon {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 15
                                    Layout.preferredWidth: 15
                                    provider: root.selectedAccountProvider()
                                    tint: accountChip.active ? Config.md3.primary : Config.md3.on_surface_variant
                                    visible: accountChip.active && root.selectedAccountProvider() !== ""
                                }
                                Md3Icon {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 16
                                    Layout.preferredWidth: 16
                                    color: accountChip.active ? Config.md3.primary : Config.md3.on_surface_variant
                                    name: "avatar-default-symbolic"
                                    size: 16
                                    visible: !accountChip.active || root.selectedAccountProvider() === ""
                                }
                                Text {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    color: accountChip.active ? Config.md3.primary : Config.md3.on_surface
                                    elide: Text.ElideRight
                                    font.family: Config.fontName
                                    font.pixelSize: 12
                                    font.weight: accountChip.active ? 600 : 500
                                    maximumLineCount: 1
                                    text: root.selectedAccountLabel()
                                    verticalAlignment: Text.AlignVCenter
                                }
                                Md3Icon {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 16
                                    Layout.preferredWidth: 16
                                    color: accountChip.active ? Config.md3.primary : Config.md3.on_surface_variant
                                    name: "expand_more"
                                    rotation: root.accountMenuOpen ? 180 : 0
                                    size: 16

                                    Behavior on rotation {
                                        Md3NumberAnimation {
                                            role: "microSpatial"
                                        }
                                    }
                                }
                            }
                            MouseArea {
                                id: accMouse

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true

                                onClicked: {
                                    root.calendarMenuOpen = false;
                                    root.accountMenuOpen = !root.accountMenuOpen;
                                }
                            }
                        }

                        // Calendar filter pill
                        Rectangle {
                            id: calendarChip

                            readonly property bool active: root.selectedCalendarId !== ""
                            readonly property color calAccentColor: root.selectedCalendarColor() !== "" ? root.selectedCalendarColor() : Config.md3.primary

                            Layout.fillWidth: true
                            Layout.minimumWidth: 110
                            Layout.preferredHeight: 32
                            border.color: active ? Config.alpha(calAccentColor, 0.55) : root.calendarMenuOpen ? Config.alpha(Config.md3.primary, 0.42) : Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.48 : 0.30)
                            border.width: 1
                            color: active ? Config.alpha(calAccentColor, Config.lightTheme ? 0.12 : 0.16) : calChipMouse.containsMouse || root.calendarMenuOpen ? Config.md3.surface_container : Config.md3.surface_container_low
                            radius: 10

                            Behavior on border.color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }
                            Behavior on color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 8
                                spacing: 7

                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 9
                                    Layout.preferredWidth: 9
                                    color: calendarChip.calAccentColor
                                    radius: 3
                                    visible: calendarChip.active
                                }
                                Md3Icon {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 16
                                    Layout.preferredWidth: 16
                                    color: Config.md3.on_surface_variant
                                    name: "calendar_month"
                                    size: 16
                                    visible: !calendarChip.active
                                }
                                Text {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    color: Config.md3.on_surface
                                    elide: Text.ElideRight
                                    font.family: Config.fontName
                                    font.pixelSize: 12
                                    font.weight: calendarChip.active ? 600 : 500
                                    maximumLineCount: 1
                                    text: root.selectedCalendarLabel()
                                    verticalAlignment: Text.AlignVCenter
                                }
                                Md3Icon {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 16
                                    Layout.preferredWidth: 16
                                    color: Config.md3.on_surface_variant
                                    name: "expand_more"
                                    rotation: root.calendarMenuOpen ? 180 : 0
                                    size: 16

                                    Behavior on rotation {
                                        Md3NumberAnimation {
                                            role: "microSpatial"
                                        }
                                    }
                                }
                            }
                            MouseArea {
                                id: calChipMouse

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true

                                onClicked: {
                                    root.accountMenuOpen = false;
                                    root.calendarMenuOpen = !root.calendarMenuOpen;
                                }
                            }
                        }

                        // Inline filter reset button (only when filters are active)
                        Rectangle {
                            id: resetFilterBtn

                            Accessible.name: qsTr("Reset filters")
                            Accessible.role: Accessible.Button
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 32
                            Layout.preferredWidth: 32
                            border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.48 : 0.30)
                            border.width: 1
                            color: resetMouse.pressed ? Config.md3.surface_container_high : resetMouse.containsMouse ? Config.md3.surface_container : Config.md3.surface_container_low
                            radius: 10
                            visible: root.filtersActive

                            Behavior on color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }

                            Md3Icon {
                                anchors.centerIn: parent
                                color: resetMouse.containsMouse ? Config.md3.primary : Config.md3.on_surface_variant
                                name: "edit-undo-symbolic"
                                size: 16
                            }
                            MouseArea {
                                id: resetMouse

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true

                                onClicked: root.clearFilters()
                            }
                            Md3ToolTip {
                                text: qsTr("Reset filters")
                                visible: resetMouse.containsMouse
                                x: Math.round((resetFilterBtn.width - width) / 2)
                                y: resetFilterBtn.height + 6
                            }
                        }
                    }
                }
            }

            // Quiet results summary & keyboard hints
            RowLayout {
                Layout.bottomMargin: 6
                Layout.fillWidth: true
                Layout.leftMargin: 16
                Layout.preferredHeight: 22
                Layout.rightMargin: 16
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    color: Config.md3.on_surface_variant
                    elide: Text.ElideRight
                    font.family: Config.fontName
                    font.pixelSize: 12
                    font.weight: 500
                    text: {
                        var countLabel = root.results.length === 1 ? qsTr("1 result") : qsTr("%1 results").arg(root.results.length);
                        var filterSummary = root.activeFilterSummary();
                        return filterSummary !== "" ? countLabel + " · " + filterSummary : countLabel;
                    }
                }
                Text {
                    color: Config.alpha(Config.md3.on_surface_variant, 0.72)
                    font.family: Config.fontName
                    font.pixelSize: 11
                    text: qsTr("↑↓ navigate · ↵ jump")
                    visible: root.results.length > 0 && !root.compact
                }
            }

            // Results List / Empty State
            Item {
                Layout.bottomMargin: 10
                Layout.fillHeight: true
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.minimumHeight: 0
                Layout.rightMargin: 8
                clip: true

                ListView {
                    id: resultList

                    anchors.fill: parent
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    currentIndex: -1
                    model: root.results
                    spacing: 2

                    ScrollBar.vertical: SlimScrollBar {
                    }
                    delegate: Rectangle {
                        id: resultItem

                        readonly property color accentColor: eventObj.calendarColor ? String(eventObj.calendarColor) : Config.md3.primary
                        readonly property date displayDate: modelData.displayDate
                        readonly property var eventObj: modelData.eventData
                        readonly property bool highlighted: ListView.isCurrentItem
                        required property int index
                        readonly property bool isCompletedTask: eventObj.isTask === true && eventObj.status === "completed"
                        readonly property bool isToday: root.startOfDay(displayDate).getTime() === root.startOfDay(root.todayDate).getTime()
                        required property var modelData
                        readonly property string relativeBadge: root.formatRelativeBadge(displayDate)

                        Accessible.name: qsTr("%1, %2").arg(eventObj.title || qsTr("Untitled")).arg(root.formatMetadata(eventObj))
                        Accessible.role: Accessible.Button
                        color: highlighted ? Config.md3.secondary_container : (resultTap.pressed ? Config.md3.surface_container_high : resultHover.hovered ? Config.md3.surface_container : "transparent")
                        height: 58
                        radius: 12
                        width: ListView.view.width

                        Behavior on color {
                            Md3ColorAnimation {
                                role: "state"
                            }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 14
                            spacing: 12

                            // Compact date tile
                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                Layout.preferredHeight: 42
                                Layout.preferredWidth: 42
                                color: resultItem.isToday ? Config.md3.primary : (resultItem.highlighted ? Config.alpha(Config.md3.on_secondary_container, 0.12) : Config.md3.surface_container_low)
                                radius: 10

                                Column {
                                    anchors.centerIn: parent
                                    spacing: 1

                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        color: resultItem.isToday ? Config.md3.on_primary : (resultItem.highlighted ? Config.md3.on_secondary_container : Config.md3.on_surface)
                                        font.family: Config.fontName
                                        font.pixelSize: 15
                                        font.weight: 700
                                        lineHeight: 16
                                        lineHeightMode: Text.FixedHeight
                                        text: String(resultItem.displayDate.getDate())
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        color: resultItem.isToday ? Config.alpha(Config.md3.on_primary, 0.88) : (resultItem.highlighted ? Config.alpha(Config.md3.on_secondary_container, 0.78) : Config.md3.on_surface_variant)
                                        font.capitalization: Font.AllUppercase
                                        font.family: Config.fontName
                                        font.letterSpacing: 0.4
                                        font.pixelSize: 10
                                        font.weight: 600
                                        lineHeight: 11
                                        lineHeightMode: Text.FixedHeight
                                        text: Qt.formatDate(resultItem.displayDate, "MMM")
                                    }
                                }
                            }

                            // Calendar color indicator bar
                            Rectangle {
                                Layout.alignment: Qt.AlignVCenter
                                Layout.preferredHeight: 28
                                Layout.preferredWidth: 3
                                color: resultItem.accentColor
                                radius: 1.5
                            }

                            // Event title + single-line metadata
                            ColumnLayout {
                                Layout.alignment: Qt.AlignVCenter
                                Layout.fillWidth: true
                                Layout.minimumWidth: 0
                                spacing: 2

                                Text {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    color: resultItem.highlighted ? Config.md3.on_secondary_container : Config.md3.on_surface
                                    elide: Text.ElideRight
                                    font.family: Config.fontName
                                    font.pixelSize: 14
                                    font.strikeout: resultItem.isCompletedTask
                                    font.weight: 600
                                    maximumLineCount: 1
                                    text: resultItem.eventObj.title || qsTr("Untitled")
                                }
                                Text {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    color: resultItem.highlighted ? Config.alpha(Config.md3.on_secondary_container, 0.80) : Config.md3.on_surface_variant
                                    elide: Text.ElideRight
                                    font.family: Config.fontName
                                    font.pixelSize: 12
                                    maximumLineCount: 1
                                    text: root.formatMetadata(resultItem.eventObj)
                                }
                            }

                            // Trailing indicators & relative badge (all centered on one horizontal axis)
                            RowLayout {
                                Layout.alignment: Qt.AlignVCenter
                                spacing: 8

                                Md3Icon {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 16
                                    Layout.preferredWidth: 16
                                    color: resultItem.highlighted ? Config.alpha(Config.md3.on_secondary_container, 0.80) : Config.md3.on_surface_variant
                                    name: "task_alt"
                                    size: 16
                                    visible: resultItem.eventObj.isTask === true
                                }
                                Md3Icon {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 16
                                    Layout.preferredWidth: 16
                                    color: resultItem.highlighted ? Config.alpha(Config.md3.on_secondary_container, 0.74) : Config.alpha(Config.md3.on_surface_variant, 0.75)
                                    name: "repeat"
                                    size: 16
                                    visible: resultItem.modelData.isRecurring === true
                                }
                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 24
                                    Layout.preferredWidth: Math.max(46, badgeLabel.implicitWidth + 16)
                                    color: resultItem.isToday ? Config.alpha(Config.md3.primary, Config.lightTheme ? 0.14 : 0.20) : (resultItem.highlighted ? Config.alpha(Config.md3.on_secondary_container, 0.12) : Config.md3.surface_container)
                                    radius: Md3.shape.full
                                    visible: resultItem.relativeBadge !== ""

                                    Text {
                                        id: badgeLabel

                                        anchors.centerIn: parent
                                        color: resultItem.isToday ? Config.md3.primary : (resultItem.highlighted ? Config.md3.on_secondary_container : Config.md3.on_surface_variant)
                                        font.family: Config.fontName
                                        font.pixelSize: 11
                                        font.weight: 600
                                        text: resultItem.relativeBadge
                                    }
                                }
                            }
                        }
                        HoverHandler {
                            id: resultHover

                            cursorShape: Qt.PointingHandCursor
                        }
                        TapHandler {
                            id: resultTap

                            onTapped: root.resultSelected(resultItem.eventObj, resultItem.displayDate)
                        }
                    }
                }

                // Clean empty state
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 10
                    visible: root.results.length === 0
                    width: Math.max(0, parent.width - 48)

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredHeight: 48
                        Layout.preferredWidth: 48
                        color: Config.md3.surface_container
                        radius: 14

                        Md3Icon {
                            anchors.centerIn: parent
                            color: Config.md3.on_surface_variant
                            name: "search"
                            size: 24
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        color: Config.md3.on_surface
                        font.family: Config.fontName
                        font.pixelSize: 14
                        font.weight: 600
                        horizontalAlignment: Text.AlignHCenter
                        text: qsTr("No matching events or tasks")
                        wrapMode: Text.Wrap
                    }
                    Text {
                        Layout.fillWidth: true
                        color: Config.md3.on_surface_variant
                        font.family: Config.fontName
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter
                        text: qsTr("Try another keyword or clear your active filters.")
                        wrapMode: Text.Wrap
                    }
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredHeight: 34
                        Layout.preferredWidth: emptyResetText.implicitWidth + 24
                        Layout.topMargin: 4
                        color: emptyResetMouse.pressed ? Config.md3.primary : Config.md3.secondary_container
                        radius: Md3.shape.full
                        visible: root.filtersActive

                        Behavior on color {
                            Md3ColorAnimation {
                                role: "state"
                            }
                        }

                        Text {
                            id: emptyResetText

                            anchors.centerIn: parent
                            color: emptyResetMouse.pressed ? Config.md3.on_primary : Config.md3.on_secondary_container
                            font.family: Config.fontName
                            font.pixelSize: 12
                            font.weight: 600
                            text: qsTr("Reset filters")
                        }
                        MouseArea {
                            id: emptyResetMouse

                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            hoverEnabled: true

                            onClicked: root.clearFilters()
                        }
                    }
                }
            }
        }

        // Click-outside overlay inside palette card for dropdown menus
        MouseArea {
            anchors.fill: parent
            visible: root.accountMenuOpen || root.calendarMenuOpen
            z: 20

            onClicked: root.closeMenus()
        }

        // Account Dropdown Menu
        ShellShadow {
            active: root.accountMenuOpen
            cornerRadius: accountMenuCard.radius
            level: 3
            target: accountMenuCard
            z: 24
        }
        Rectangle {
            id: accountMenuCard

            readonly property point chipPos: (root.accountMenuOpen && panelCard.width > 0 && accountChip.width > 0) ? accountChip.mapToItem(panelCard, 0, accountChip.height + 6) : Qt.point(12, 100)

            border.color: Config.appPopupOutline
            border.width: 1
            color: Config.appPopupSurface
            height: Math.min(240, accountMenuList.contentHeight + 12)
            radius: 12
            visible: root.accountMenuOpen
            width: Math.max(210, Math.min(280, accountChip.width + 40))
            x: Math.max(12, Math.min(panelCard.width - width - 12, chipPos.x))
            y: Math.min(panelCard.height - height - 12, chipPos.y)
            z: 25

            ListView {
                id: accountMenuList

                anchors.fill: parent
                anchors.margins: 6
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                model: root.accountMenuOpen ? root.accountOptions() : []
                spacing: 2

                delegate: Rectangle {
                    id: accOptionItem

                    required property var modelData
                    readonly property bool selected: String(modelData.id || "") === root.selectedAccountId

                    color: selected ? Config.md3.secondary_container : (accOptHover.hovered ? Config.md3.surface_container_highest : "transparent")
                    height: 36
                    radius: 8
                    width: ListView.view.width

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        CalendarProviderIcon {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 16
                            Layout.preferredWidth: 16
                            provider: String(accOptionItem.modelData.provider || "google")
                            tint: accOptionItem.selected ? Config.md3.on_secondary_container : Config.md3.primary
                            visible: accOptionItem.modelData.provider !== ""
                        }
                        Md3Icon {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 16
                            Layout.preferredWidth: 16
                            color: accOptionItem.selected ? Config.md3.on_secondary_container : Config.md3.on_surface_variant
                            name: "avatar-default-symbolic"
                            size: 16
                            visible: accOptionItem.modelData.provider === ""
                        }
                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.fillWidth: true
                            color: accOptionItem.selected ? Config.md3.on_secondary_container : Config.md3.on_surface
                            elide: Text.ElideRight
                            font.family: Config.fontName
                            font.pixelSize: 13
                            font.weight: accOptionItem.selected ? 600 : 400
                            text: accOptionItem.modelData.label
                            verticalAlignment: Text.AlignVCenter
                        }
                        Md3Icon {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 15
                            Layout.preferredWidth: 15
                            color: accOptionItem.selected ? Config.md3.on_secondary_container : Config.md3.primary
                            name: "checkmark-symbolic"
                            size: 15
                            visible: accOptionItem.selected
                        }
                    }
                    HoverHandler {
                        id: accOptHover

                        cursorShape: Qt.PointingHandCursor
                    }
                    TapHandler {
                        onTapped: {
                            root.selectedAccountId = String(accOptionItem.modelData.id || "");
                            root.accountMenuOpen = false;
                            queryInput.forceActiveFocus();
                        }
                    }
                }
            }
        }

        // Calendar Dropdown Menu
        ShellShadow {
            active: root.calendarMenuOpen
            cornerRadius: calendarMenuCard.radius
            level: 3
            target: calendarMenuCard
            z: 24
        }
        Rectangle {
            id: calendarMenuCard

            readonly property point chipPos: (root.calendarMenuOpen && panelCard.width > 0 && calendarChip.width > 0) ? calendarChip.mapToItem(panelCard, 0, calendarChip.height + 6) : Qt.point(12, 100)

            border.color: Config.appPopupOutline
            border.width: 1
            color: Config.appPopupSurface
            height: Math.min(260, calendarMenuList.contentHeight + 12)
            radius: 12
            visible: root.calendarMenuOpen
            width: Math.max(210, Math.min(290, calendarChip.width + 40))
            x: Math.max(12, Math.min(panelCard.width - width - 12, chipPos.x))
            y: Math.min(panelCard.height - height - 12, chipPos.y)
            z: 25

            ListView {
                id: calendarMenuList

                anchors.fill: parent
                anchors.margins: 6
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                model: root.calendarMenuOpen ? root.calendarOptions() : []
                spacing: 2

                delegate: Rectangle {
                    id: calOptionItem

                    required property var modelData
                    readonly property bool selected: String(modelData.id || "") === root.selectedCalendarId

                    color: selected ? Config.md3.secondary_container : (calOptHover.hovered ? Config.md3.surface_container_highest : "transparent")
                    height: 36
                    radius: 8
                    width: ListView.view.width

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 8

                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 10
                            Layout.preferredWidth: 10
                            color: calOptionItem.modelData.color !== "" ? calOptionItem.modelData.color : Config.md3.primary
                            radius: 3
                            visible: calOptionItem.modelData.id !== ""
                        }
                        Md3Icon {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 16
                            Layout.preferredWidth: 16
                            color: calOptionItem.selected ? Config.md3.on_secondary_container : Config.md3.on_surface_variant
                            name: "calendar_month"
                            size: 16
                            visible: calOptionItem.modelData.id === ""
                        }
                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.fillWidth: true
                            color: calOptionItem.selected ? Config.md3.on_secondary_container : Config.md3.on_surface
                            elide: Text.ElideRight
                            font.family: Config.fontName
                            font.pixelSize: 13
                            font.weight: calOptionItem.selected ? 600 : 400
                            text: calOptionItem.modelData.label
                            verticalAlignment: Text.AlignVCenter
                        }
                        Md3Icon {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 15
                            Layout.preferredWidth: 15
                            color: calOptionItem.selected ? Config.md3.on_secondary_container : Config.md3.primary
                            name: "checkmark-symbolic"
                            size: 15
                            visible: calOptionItem.selected
                        }
                    }
                    HoverHandler {
                        id: calOptHover

                        cursorShape: Qt.PointingHandCursor
                    }
                    TapHandler {
                        onTapped: {
                            root.selectedCalendarId = String(calOptionItem.modelData.id || "");
                            root.calendarMenuOpen = false;
                            queryInput.forceActiveFocus();
                        }
                    }
                }
            }
        }
    }
}
