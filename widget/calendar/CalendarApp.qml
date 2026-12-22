import "../../"
import "../../components"
import "../../service"
import "."
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

FloatingWindow {
    id: root

    property bool active: false
    property string activeIcsPickerRequestId: ""
    property bool blurActive: false
    readonly property bool compactHeader: width < 1120
    readonly property var hiddenCalendars: buildHiddenCalendars()
    property bool icsParseBusy: false
    readonly property bool initialLoading: !CalendarService.initialLoaded && CalendarService.lastError === ""
    property bool pendingCreateAfterConnect: false
    property date pendingCreateDate: new Date()
    property date pendingCreateEndDate: new Date()
    property int pendingCreateEndMinutes: 11 * 60
    property int pendingCreateStartMinutes: 10 * 60
    property var pendingEditorAnchor: null
    property var pendingEventMove: null
    property bool searchOpen: false
    property date selectedDate: new Date()
    property bool serviceAcquired: false
    readonly property real sidebarContentWidth: Math.max(sidebarMinimumWidth, Math.min(sidebarMaximumWidth, sidebarPreferredWidth > 0 ? sidebarPreferredWidth : (width < 1160 ? 220 : 244)))
    property bool sidebarExpanded: true
    readonly property real sidebarMaximumWidth: Math.max(sidebarMinimumWidth, Math.min(360, calendarBody.width - 560 - 13))
    readonly property real sidebarMinimumWidth: 204
    property real sidebarPreferredWidth: 0
    property real sidebarReveal: sidebarExpanded ? 1 : 0
    readonly property real sidebarWidth: sidebarContentWidth * sidebarReveal
    property string viewMode: "month"
    readonly property var visibleEvents: pendingEventMove ? CalendarService.calendarAppEvents.map(event => event.id === pendingEventMove.id ? pendingEventMove : event) : CalendarService.calendarAppEvents
    property real weekHourHeight: 56
    property date weekStart: beginningOfWeek(new Date())
    readonly property bool writableCalendarAvailable: hasWritableCalendar()

    signal dismissed

    function acquireCalendarService() {
        if (serviceAcquired)
            return;
        CalendarService.acquire();
        serviceAcquired = true;
    }
    function addDays(value, amount) {
        return new Date(value.getFullYear(), value.getMonth(), value.getDate() + amount);
    }
    function beginningOfWeek(value) {
        var day = value.getDay();
        var offset = day === 0 ? -6 : 1 - day;
        return new Date(value.getFullYear(), value.getMonth(), value.getDate() + offset);
    }
    function buildHiddenCalendars() {
        var result = {};
        var calendars = CalendarService.calendars || [];
        for (var index = 0; index < calendars.length; ++index) {
            if (calendars[index] && calendars[index].visible === false)
                result[String(calendars[index].id || "")] = true;
        }
        return result;
    }
    function clearCurrentViewSelection() {
        if (calendarViewLoader.status !== Loader.Ready || !calendarViewLoader.item)
            return;
        if (typeof calendarViewLoader.item.clearSelection === "function")
            calendarViewLoader.item.clearSelection();
    }
    function closeCalendar() {
        if (!active)
            return;
        blurAcquireTimer.stop();
        blurActive = false;
        closeOwnedOverlays();
        active = false;
        visible = false;
        releaseCalendarService();
        dismissed();
    }
    function closeOwnedOverlays() {
        editorUnloadTimer.stop();
        eventEditorLoader.active = false;
        clearCurrentViewSelection();
        searchOpen = false;
        accountDialog.opened = false;
        icsDialog.opened = false;
        pendingCreateAfterConnect = false;
    }
    function closeSearch() {
        if (!searchOpen)
            return;
        searchOpen = false;
        panel.forceActiveFocus();
    }
    function createAtSelectedTime() {
        var current = new Date();
        var startMinutes = Math.ceil((current.getHours() * 60 + current.getMinutes()) / 30) * 30;
        startMinutes = Math.max(0, Math.min(23 * 60, startMinutes));
        requestCreate(selectedDate, startMinutes, Math.min(23 * 60 + 59, startMinutes + 60), null);
    }
    function createFromMonth(value, anchorRect) {
        var current = new Date();
        var startMinutes = 9 * 60;
        if (isSameDay(value, current))
            startMinutes = Math.ceil((current.getHours() * 60 + current.getMinutes()) / 30) * 30;
        startMinutes = Math.max(0, Math.min(23 * 60, startMinutes));
        requestCreate(value, startMinutes, Math.min(23 * 60 + 59, startMinutes + 60), editorAnchorFromView(anchorRect));
    }
    function editorAnchorFromView(anchorRect) {
        if (!anchorRect || calendarViewLoader.status !== Loader.Ready || !calendarViewLoader.item)
            return null;
        var position = calendarViewLoader.item.mapToItem(panel, Number(anchorRect.x || 0), Number(anchorRect.y || 0));
        return {
            "x": position.x,
            "y": position.y,
            "width": Number(anchorRect.width || 0),
            "height": Number(anchorRect.height || 0)
        };
    }
    function formatPeriodRange() {
        if (viewMode === "day")
            return Qt.formatDate(selectedDate, "dddd, MMM d, yyyy");
        if (viewMode === "month")
            return selectedDate.toLocaleString(Qt.locale(), "MMMM yyyy");
        if (viewMode === "agenda") {
            var agendaEnd = addDays(selectedDate, 29);
            if (selectedDate.getFullYear() !== agendaEnd.getFullYear())
                return Qt.formatDate(selectedDate, "MMM d, yyyy") + " – " + Qt.formatDate(agendaEnd, "MMM d, yyyy");
            return Qt.formatDate(selectedDate, "MMM d") + " – " + Qt.formatDate(agendaEnd, "MMM d, yyyy");
        }
        return formatWeekRange();
    }
    function formatSyncStatus() {
        if (CalendarService.eventActionBusy)
            return qsTr("Saving changes…");
        if (CalendarService.isLoading)
            return qsTr("Syncing all…");
        var updated = CalendarService.lastSuccessfulSyncAt;
        if (!updated || isNaN(updated.getTime()))
            return CalendarService.authenticated ? qsTr("Sync all") : qsTr("No accounts");
        return qsTr("Last sync %1").arg(Qt.formatDateTime(updated, "d MMM HH:mm"));
    }
    function formatWeekRange() {
        var end = addDays(weekStart, 6);
        if (weekStart.getFullYear() !== end.getFullYear())
            return Qt.formatDate(weekStart, "MMM d, yyyy") + " – " + Qt.formatDate(end, "MMM d, yyyy");
        if (weekStart.getMonth() !== end.getMonth())
            return Qt.formatDate(weekStart, "MMM d") + " – " + Qt.formatDate(end, "MMM d, yyyy");
        return Qt.formatDate(weekStart, "MMMM d") + "–" + Qt.formatDate(end, "d, yyyy");
    }
    function handleIcsFileSelected(filePath) {
        if (!filePath)
            return;
        icsParseBusy = true;
        CalendarService.parseIcs(filePath, function (success, result, message) {
            icsParseBusy = false;
            if (success && result && result.totalEvents > 0) {
                icsDialog.openWithSummary(filePath, result);
            } else {
                console.warn("[CalendarApp] Could not parse .ics file:", message);
            }
        });
    }
    function hasWritableCalendar() {
        var calendars = CalendarService.calendars || [];
        for (var index = 0; index < calendars.length; ++index) {
            if (calendars[index] && calendars[index].readOnly !== true)
                return true;
        }
        return false;
    }
    function isSameDay(first, second) {
        return first.getDate() === second.getDate() && first.getMonth() === second.getMonth() && first.getFullYear() === second.getFullYear();
    }
    function moveEvent(eventData, dayDelta, minuteDelta) {
        if (!eventData || CalendarService.eventActionBusy || pendingEventMove || eventData.readOnly === true || eventData.isTask === true || eventData.allDay === true || CalendarService.eventRecurrenceType(eventData) !== "none")
            return;
        var start = new Date(eventData.start);
        var end = new Date(eventData.end);
        if (isNaN(start.getTime()) || isNaN(end.getTime()) || end <= start)
            return;
        var duration = end.getTime() - start.getTime();
        start.setDate(start.getDate() + dayDelta);
        start.setMinutes(start.getMinutes() + minuteDelta);
        end = new Date(start.getTime() + duration);
        pendingEventMove = Object.assign({}, eventData, {
            "start": start.toISOString(),
            "end": end.toISOString()
        });
        CalendarService.updateEvent(eventData.calendarId, eventData.id, eventData.title || "", start, end, Qt.formatTime(start, "HH:mm"), Qt.formatTime(end, "HH:mm"), false, eventData.location || "", eventData.description || "", [], eventData.reminderMinutes, function (success, message) {
            root.pendingEventMove = null;
            if (!success)
                CalendarService.lastError = message;
        }, eventData.availability, eventData.visibility, eventData.useDefaultReminder);
    }
    function openCalendar() {
        var targetScreen = StateManager.resolvePanelScreen();
        if (targetScreen)
            screen = targetScreen;
        blurAcquireTimer.stop();
        blurActive = false;
        visible = true;
        active = true;
        acquireCalendarService();
        CalendarService.checkAccountConnections();
        blurAcquireTimer.restart();
        panel.forceActiveFocus();
        Qt.callLater(root.scrollCurrentWeekToWorkingHours);
    }
    function openEventEditor(eventData, anchorRect) {
        editorUnloadTimer.stop();
        eventEditorLoader.active = true;
        Qt.callLater(function () {
            if (eventEditorLoader.status === Loader.Ready)
                eventEditorLoader.item.openEvent(eventData, anchorRect);
        });
    }
    function openIcsFilePicker() {
        if (!hasWritableCalendar() || PortalFilePickerService.active)
            return;
        var requestId = PortalFilePickerService.nextRequestId("calendar-ics");
        activeIcsPickerRequestId = requestId;
        PortalFilePickerService.open(requestId, {
            "title": qsTr("Select iCalendar (.ics) file"),
            "filters": [qsTr("iCalendar files (*.ics, *.ical) | *.ics *.ical")]
        });
    }
    function openNewEditor(value, startMinutes, endMinutes, anchorRect, endValue) {
        editorUnloadTimer.stop();
        eventEditorLoader.active = true;
        Qt.callLater(function () {
            if (eventEditorLoader.status === Loader.Ready)
                eventEditorLoader.item.openNew(value, startMinutes, endMinutes, anchorRect, endValue);
        });
    }
    function openNewTaskEditor() {
        editorUnloadTimer.stop();
        eventEditorLoader.active = true;
        Qt.callLater(function () {
            if (eventEditorLoader.status === Loader.Ready && eventEditorLoader.item)
                eventEditorLoader.item.openNewTask(root.selectedDate);
        });
    }
    function openSearch() {
        if (accountDialog.opened || icsDialog.opened || (eventEditorLoader.item && eventEditorLoader.item.opened))
            return;
        if (!searchOpen)
            searchOpen = true;
        Qt.callLater(function () {
            if (root.searchOpen)
                searchPanel.focusSearchInput(true);
        });
    }
    function releaseCalendarService() {
        if (!serviceAcquired)
            return;
        CalendarService.release();
        serviceAcquired = false;
    }
    function requestCreate(value, startMinutes, endMinutes, anchorRect, endValue) {
        pendingCreateDate = new Date(value.getFullYear(), value.getMonth(), value.getDate());
        var requestedEndDate = endValue && typeof endValue.getTime === "function" && !isNaN(endValue.getTime()) ? endValue : pendingCreateDate;
        pendingCreateEndDate = new Date(requestedEndDate.getFullYear(), requestedEndDate.getMonth(), requestedEndDate.getDate());
        if (pendingCreateEndDate.getTime() < pendingCreateDate.getTime())
            pendingCreateEndDate = new Date(pendingCreateDate);
        pendingCreateStartMinutes = Math.max(0, Math.min(23 * 60 + 45, Number(startMinutes || 0)));
        var requestedEndMinutes = endMinutes === undefined || endMinutes === null ? pendingCreateStartMinutes + 60 : Number(endMinutes);
        var minimumEndMinutes = isSameDay(pendingCreateDate, pendingCreateEndDate) ? pendingCreateStartMinutes + 1 : 0;
        pendingCreateEndMinutes = Math.max(minimumEndMinutes, Math.min(23 * 60 + 59, requestedEndMinutes));
        pendingEditorAnchor = anchorRect || null;
        selectedDate = pendingCreateDate;
        if (!CalendarService.authenticated || !hasWritableCalendar()) {
            pendingCreateAfterConnect = true;
            accountDialog.open();
            return;
        }
        openNewEditor(pendingCreateDate, pendingCreateStartMinutes, pendingCreateEndMinutes, pendingEditorAnchor, pendingCreateEndDate);
    }
    function resizeEvent(eventData, startDeltaMinutes, endDeltaMinutes) {
        if (!eventData || CalendarService.eventActionBusy || pendingEventMove || eventData.readOnly === true || eventData.isTask === true || eventData.allDay === true || CalendarService.eventRecurrenceType(eventData) !== "none")
            return;
        var start = new Date(eventData.start);
        var end = new Date(eventData.end);
        if (isNaN(start.getTime()) || isNaN(end.getTime()) || end <= start)
            return;
        start.setMinutes(start.getMinutes() + Number(startDeltaMinutes || 0));
        end.setMinutes(end.getMinutes() + Number(endDeltaMinutes || 0));
        if (end <= start)
            return;
        pendingEventMove = Object.assign({}, eventData, {
            "start": start.toISOString(),
            "end": end.toISOString()
        });
        CalendarService.updateEvent(eventData.calendarId, eventData.id, eventData.title || "", start, end, Qt.formatTime(start, "HH:mm"), Qt.formatTime(end, "HH:mm"), false, eventData.location || "", eventData.description || "", [], eventData.reminderMinutes, function (success, message) {
            root.pendingEventMove = null;
            if (!success)
                CalendarService.lastError = message;
        }, eventData.availability, eventData.visibility, eventData.useDefaultReminder);
    }
    function resizeSidebar(value) {
        sidebarPreferredWidth = Math.max(sidebarMinimumWidth, Math.min(sidebarMaximumWidth, value));
    }
    function scrollCurrentWeekToWorkingHours() {
        if ((viewMode !== "week" && viewMode !== "day") || calendarViewLoader.status !== Loader.Ready || !calendarViewLoader.item)
            return;
        if (typeof calendarViewLoader.item.scrollToWorkingHours === "function")
            calendarViewLoader.item.scrollToWorkingHours();
    }
    function selectDate(value) {
        selectedDate = new Date(value.getFullYear(), value.getMonth(), value.getDate());
        weekStart = beginningOfWeek(selectedDate);
    }
    function selectSearchResult(eventData, resolvedDate) {
        if (!eventData)
            return;
        var start = resolvedDate instanceof Date && !isNaN(resolvedDate.getTime()) ? resolvedDate : new Date(eventData.start);
        if (isNaN(start.getTime()))
            return;
        selectedDate = new Date(start.getFullYear(), start.getMonth(), start.getDate());
        weekStart = beginningOfWeek(selectedDate);
        closeSearch();
    }
    function setViewMode(mode) {
        if (viewMode === mode)
            return;
        clearCurrentViewSelection();
        viewMode = mode;
        if (mode === "week" || mode === "day")
            Qt.callLater(root.scrollCurrentWeekToWorkingHours);
    }
    function shiftPeriod(amount) {
        if (viewMode === "day") {
            selectedDate = addDays(selectedDate, amount);
            weekStart = beginningOfWeek(selectedDate);
            return;
        }
        if (viewMode === "month") {
            selectedDate = new Date(selectedDate.getFullYear(), selectedDate.getMonth() + amount, 1);
            weekStart = beginningOfWeek(selectedDate);
            return;
        }
        if (viewMode === "agenda") {
            selectedDate = addDays(selectedDate, amount * 14);
            weekStart = beginningOfWeek(selectedDate);
            return;
        }
        weekStart = addDays(weekStart, amount * 7);
        selectedDate = addDays(selectedDate, amount * 7);
    }
    function showToday() {
        selectedDate = new Date();
        weekStart = beginningOfWeek(selectedDate);
        Qt.callLater(root.scrollCurrentWeekToWorkingHours);
    }
    function toggleCalendar(calendarId, visible) {
        CalendarService.setCalendarVisible(calendarId, visible);
    }
    function toggleViewMode() {
        setViewMode(viewMode === "week" ? "month" : "week");
    }
    function zoomWeekTimeline(step) {
        weekHourHeight = Math.max(36, Math.min(112, Math.round(weekHourHeight + step * 8)));
    }

    color: "transparent"
    implicitHeight: 900
    implicitWidth: 1440
    minimumSize: Qt.size(840, 560)
    title: "SownteeShell Calendar"
    visible: false

    BackgroundEffect.blurRegion: Region {
        item: null
        radius: 0
    }
    Behavior on sidebarReveal {
        Md3NumberAnimation {
            role: "transform"
        }
    }

    Component.onDestruction: releaseCalendarService()
    onClosed: {
        if (!root.active)
            return;
        blurAcquireTimer.stop();
        root.blurActive = false;
        root.closeOwnedOverlays();
        root.active = false;
        root.visible = false;
        root.releaseCalendarService();
        root.dismissed();
    }

    Timer {
        id: blurAcquireTimer

        interval: Math.max(1, Config.animationDuration(40))
        repeat: false

        onTriggered: {
            if (root.active)
                root.blurActive = true;
        }
    }
    Timer {
        id: editorUnloadTimer

        interval: Math.max(1, Config.animationDuration(180))
        repeat: false

        onTriggered: {
            if (!eventEditorLoader.item || !eventEditorLoader.item.opened)
                eventEditorLoader.active = false;
        }
    }
    Connections {
        function onAccountAdded(accountId) {
            if (root.pendingCreateAfterConnect) {
                root.pendingCreateAfterConnect = false;
                root.openNewEditor(root.pendingCreateDate, root.pendingCreateStartMinutes, root.pendingCreateEndMinutes, root.pendingEditorAnchor, root.pendingCreateEndDate);
            }
        }

        target: CalendarService
    }
    Item {
        id: panelBlurRegion

        anchors.fill: panel
    }
    Item {
        id: resizeHandles

        readonly property int cornerSize: 14
        readonly property int edgeSize: 7

        anchors.fill: parent
        enabled: root.active && !root.maximized
        z: 100

        MouseArea {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: resizeHandles.cornerSize
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.topMargin: resizeHandles.cornerSize
            cursorShape: Qt.SizeHorCursor
            width: resizeHandles.edgeSize

            onPressed: root.startSystemResize(Qt.LeftEdge)
        }
        MouseArea {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: resizeHandles.cornerSize
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: resizeHandles.cornerSize
            cursorShape: Qt.SizeHorCursor
            width: resizeHandles.edgeSize

            onPressed: root.startSystemResize(Qt.RightEdge)
        }
        MouseArea {
            anchors.left: parent.left
            anchors.leftMargin: resizeHandles.cornerSize
            anchors.right: parent.right
            anchors.rightMargin: resizeHandles.cornerSize
            anchors.top: parent.top
            cursorShape: Qt.SizeVerCursor
            height: resizeHandles.edgeSize

            onPressed: root.startSystemResize(Qt.TopEdge)
        }
        MouseArea {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.leftMargin: resizeHandles.cornerSize
            anchors.right: parent.right
            anchors.rightMargin: resizeHandles.cornerSize
            cursorShape: Qt.SizeVerCursor
            height: resizeHandles.edgeSize

            onPressed: root.startSystemResize(Qt.BottomEdge)
        }
        MouseArea {
            anchors.left: parent.left
            anchors.top: parent.top
            cursorShape: Qt.SizeFDiagCursor
            height: resizeHandles.cornerSize
            width: resizeHandles.cornerSize

            onPressed: root.startSystemResize(Qt.LeftEdge | Qt.TopEdge)
        }
        MouseArea {
            anchors.right: parent.right
            anchors.top: parent.top
            cursorShape: Qt.SizeBDiagCursor
            height: resizeHandles.cornerSize
            width: resizeHandles.cornerSize

            onPressed: root.startSystemResize(Qt.RightEdge | Qt.TopEdge)
        }
        MouseArea {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            cursorShape: Qt.SizeBDiagCursor
            height: resizeHandles.cornerSize
            width: resizeHandles.cornerSize

            onPressed: root.startSystemResize(Qt.LeftEdge | Qt.BottomEdge)
        }
        MouseArea {
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            cursorShape: Qt.SizeFDiagCursor
            height: resizeHandles.cornerSize
            width: resizeHandles.cornerSize

            onPressed: root.startSystemResize(Qt.RightEdge | Qt.BottomEdge)
        }
    }
    Rectangle {
        id: panel

        anchors.fill: parent
        clip: true
        color: Config.md3.surface
        focus: true
        opacity: root.active ? 1 : 0
        radius: root.maximized ? 0 : Md3.appWindowRadius
        scale: root.active ? 1 : 0.975

        Behavior on opacity {
            Md3NumberAnimation {
                role: "state"
            }
        }
        Behavior on scale {
            Md3NumberAnimation {
                role: "spatial"
            }
        }

        Keys.onPressed: event => {
            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_F) {
                root.openSearch();
                event.accepted = true;
                return;
            }
            if (event.key !== Qt.Key_Escape)
                return;
            if (eventEditorLoader.item && eventEditorLoader.item.opened)
                eventEditorLoader.item.close();
            else if (accountDialog.opened)
                accountDialog.close();
            else if (icsDialog.opened)
                icsDialog.close();
            else if (root.searchOpen)
                root.closeSearch();
            else if (calendarViewLoader.status === Loader.Ready && calendarViewLoader.item.eventDragging === true)
                calendarViewLoader.item.cancelEventDrag();
            else
                root.closeCalendar();
            event.accepted = true;
        }

        Shortcut {
            context: Qt.WindowShortcut
            enabled: root.active && !accountDialog.opened && !icsDialog.opened && !(eventEditorLoader.item && eventEditorLoader.item.opened)
            sequences: [StandardKey.Find]

            onActivated: root.openSearch()
        }
        MouseArea {
            anchors.fill: parent

            onClicked: panel.forceActiveFocus(Qt.MouseFocusReason)
        }
        RowLayout {
            id: calendarBody

            anchors.fill: parent
            spacing: 0

            Item {
                Layout.fillHeight: true
                Layout.maximumWidth: root.sidebarWidth
                Layout.minimumWidth: root.sidebarWidth
                Layout.preferredWidth: root.sidebarWidth
                clip: true
                visible: root.sidebarExpanded || root.sidebarReveal > 0

                CalendarSidebar {
                    accountActionsBusy: CalendarService.syncBusy || CalendarService.accountActionBusy
                    accounts: CalendarService.accounts
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    anchors.top: parent.top
                    backendConnected: CalendarService.backendConnected
                    bottomLeftRadius: root.maximized ? 0 : panel.radius
                    calendars: CalendarService.calendars
                    errorMessage: CalendarService.lastError
                    loading: root.initialLoading
                    syncingAccounts: CalendarService.syncingAccounts
                    topLeftRadius: root.maximized ? 0 : panel.radius
                    viewMode: root.viewMode
                    width: root.sidebarContentWidth

                    onAccountReconnectRequested: account => accountDialog.open(account)
                    onAccountRemoveRequested: accountId => CalendarService.removeAccount(accountId)
                    onAccountRetryRequested: accountId => CalendarService.syncNow(accountId)
                    onAccountToggled: (accountId, visible) => CalendarService.setAccountVisible(accountId, visible)
                    onCalendarToggled: (calendarId, visible) => root.toggleCalendar(calendarId, visible)
                    onCollapseRequested: root.sidebarExpanded = false
                    onConnectRequested: accountDialog.open()
                    onCreateRequested: root.createAtSelectedTime()
                    onViewModeSelected: mode => root.setViewMode(mode)
                    onWindowMaximizeToggled: root.maximized = !root.maximized
                    onWindowMoveRequested: root.startSystemMove()
                }
            }
            Item {
                id: sidebarDivider

                readonly property bool highlighted: sidebarResizeMouse.containsMouse || sidebarResizeMouse.pressed || (activeFocus && keyboardFocus)
                property bool keyboardFocus: false

                Accessible.name: qsTr("Resize sidebar")
                Accessible.role: Accessible.Separator
                Layout.fillHeight: true
                Layout.maximumWidth: root.sidebarReveal
                Layout.minimumWidth: root.sidebarReveal
                Layout.preferredWidth: root.sidebarReveal
                activeFocusOnTab: enabled
                enabled: root.sidebarExpanded && root.sidebarReveal >= 0.999
                opacity: root.sidebarReveal
                visible: root.sidebarExpanded || root.sidebarReveal > 0
                z: 1

                Keys.onEscapePressed: event => {
                    if (sidebarResizeMouse.pressed) {
                        sidebarResizeMouse.cancelResize();
                        event.accepted = true;
                    } else {
                        event.accepted = false;
                    }
                }
                Keys.onLeftPressed: {
                    keyboardFocus = true;
                    root.resizeSidebar(root.sidebarContentWidth - 16);
                }
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Home) {
                        keyboardFocus = true;
                        root.sidebarPreferredWidth = 0;
                        event.accepted = true;
                    }
                }
                Keys.onRightPressed: {
                    keyboardFocus = true;
                    root.resizeSidebar(root.sidebarContentWidth + 16);
                }
                onActiveFocusChanged: keyboardFocus = activeFocus && !sidebarResizeMouse.pressed

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    color: sidebarDivider.highlighted ? Config.md3.primary : Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.48 : 0.34)
                    height: parent.height
                    radius: width / 2
                    width: sidebarDivider.highlighted ? 3 : 1
                }
                MouseArea {
                    id: sidebarResizeMouse

                    property bool canceled: false
                    property real pressWidth: 0
                    property real pressX: 0
                    property real previousPreference: 0

                    function cancelResize() {
                        if (canceled)
                            return;
                        canceled = true;
                        root.sidebarPreferredWidth = previousPreference;
                    }

                    acceptedButtons: Qt.LeftButton
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    cursorShape: Qt.SplitHCursor
                    hoverEnabled: true
                    preventStealing: true
                    width: 13

                    onCanceled: cancelResize()
                    onDoubleClicked: {
                        canceled = true;
                        root.sidebarPreferredWidth = 0;
                    }
                    onPositionChanged: mouse => {
                        if (pressed && !canceled)
                            root.resizeSidebar(pressWidth + mapToItem(calendarBody, mouse.x, mouse.y).x - pressX);
                    }
                    onPressed: mouse => {
                        pressX = mapToItem(calendarBody, mouse.x, mouse.y).x;
                        pressWidth = root.sidebarContentWidth;
                        previousPreference = root.sidebarPreferredWidth;
                        canceled = false;
                        sidebarDivider.keyboardFocus = false;
                        sidebarDivider.forceActiveFocus(Qt.MouseFocusReason);
                    }
                }
            }
            ColumnLayout {
                Layout.fillHeight: true
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0

                Rectangle {
                    id: appHeader

                    Layout.fillWidth: true
                    Layout.preferredHeight: 60
                    color: Config.md3.surface
                    topLeftRadius: !root.sidebarExpanded && !root.maximized ? panel.radius : 0
                    topRightRadius: root.maximized ? 0 : panel.radius

                    MouseArea {
                        acceptedButtons: Qt.LeftButton
                        anchors.fill: parent

                        onDoubleClicked: root.maximized = !root.maximized
                        onPressed: root.startSystemMove()
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 14
                        spacing: 8

                        Item {
                            id: showSidebarBtn

                            Accessible.name: qsTr("Show sidebar")
                            Accessible.role: Accessible.Button
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 36
                            Layout.preferredWidth: 36
                            activeFocusOnTab: true
                            visible: !root.sidebarExpanded

                            Keys.onReturnPressed: event => {
                                root.sidebarExpanded = true;
                                event.accepted = true;
                            }
                            Keys.onSpacePressed: event => {
                                root.sidebarExpanded = true;
                                event.accepted = true;
                            }

                            SownteeAppIcon {
                                anchors.centerIn: parent
                                height: 34
                                kind: "calendar"
                                scale: showSidebarMouse.pressed ? 0.94 : showSidebarMouse.containsMouse ? 1.05 : 1
                                width: 34

                                Behavior on scale {
                                    ScaleAnimator {
                                        duration: Config.animationDuration(140)
                                        easing.type: Easing.OutCubic
                                    }
                                }
                            }
                            MouseArea {
                                id: showSidebarMouse

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true

                                onClicked: root.sidebarExpanded = true
                            }
                            Md3ToolTip {
                                text: qsTr("Show sidebar")
                                visible: showSidebarMouse.containsMouse
                                x: Math.round((showSidebarBtn.width - width) / 2)
                                y: showSidebarBtn.height + Md3.spacing.xs
                            }
                        }
                        HeaderGhostButton {
                            Layout.alignment: Qt.AlignVCenter
                            iconName: "today"
                            outlined: true
                            text: qsTr("Today")
                            tooltipText: qsTr("Jump to today")

                            onClicked: root.showToday()
                        }
                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: 67
                            border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.55 : 0.45)
                            border.width: 1
                            color: Config.md3.surface_container_low
                            radius: 9

                            RowLayout {
                                anchors.fill: parent
                                spacing: 0

                                HeaderGhostButton {
                                    Layout.fillHeight: true
                                    Layout.fillWidth: true
                                    iconName: "go-previous-symbolic"
                                    radius: 8
                                    tooltipText: root.viewMode === "day" ? qsTr("Previous day") : root.viewMode === "month" ? qsTr("Previous month") : root.viewMode === "agenda" ? qsTr("Previous 2 weeks") : qsTr("Previous week")

                                    onClicked: root.shiftPeriod(-1)
                                }
                                Rectangle {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 16
                                    Layout.preferredWidth: 1
                                    color: Config.alpha(Config.md3.outline_variant, 0.42)
                                }
                                HeaderGhostButton {
                                    Layout.fillHeight: true
                                    Layout.fillWidth: true
                                    iconName: "go-next-symbolic"
                                    radius: 8
                                    tooltipText: root.viewMode === "day" ? qsTr("Next day") : root.viewMode === "month" ? qsTr("Next month") : root.viewMode === "agenda" ? qsTr("Next 2 weeks") : qsTr("Next week")

                                    onClicked: root.shiftPeriod(1)
                                }
                            }
                        }
                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.leftMargin: 6
                            Layout.maximumWidth: root.compactHeader ? 240 : 460
                            color: Config.md3.on_surface
                            elide: Text.ElideRight
                            font.family: Config.fontName
                            font.letterSpacing: -0.2
                            font.pixelSize: 17
                            font.weight: 600
                            text: root.formatPeriodRange()
                            verticalAlignment: Text.AlignVCenter
                        }
                        Item {
                            Layout.fillWidth: true
                        }
                        HeaderGhostButton {
                            Layout.alignment: Qt.AlignVCenter
                            iconName: "weather-clear-night-symbolic"
                            toggled: Config.calendarShowLunar
                            tooltipText: Config.calendarShowLunar ? qsTr("Hide lunar dates") : qsTr("Show lunar dates")

                            onClicked: Config.calendarShowLunar = !Config.calendarShowLunar
                        }
                        HeaderGhostButton {
                            Layout.alignment: Qt.AlignVCenter
                            enabled: CalendarService.authenticated
                            iconName: "emblem-synchronizing-symbolic"
                            spinning: CalendarService.syncBusy
                            toggled: CalendarService.syncBusy
                            tooltipText: root.formatSyncStatus()

                            onClicked: {
                                if (!CalendarService.isLoading)
                                    CalendarService.syncNow("");
                            }
                        }
                        HeaderGhostButton {
                            Layout.alignment: Qt.AlignVCenter
                            iconName: "system-search-symbolic"
                            toggled: root.searchOpen
                            tooltipText: qsTr("Search events and tasks (Ctrl+F)")

                            onClicked: root.searchOpen ? root.closeSearch() : root.openSearch()
                        }
                        HeaderGhostButton {
                            Layout.alignment: Qt.AlignVCenter
                            enabled: root.writableCalendarAvailable && !root.icsParseBusy && !CalendarService.eventActionBusy
                            iconName: "document-import-symbolic"
                            spinning: root.icsParseBusy
                            toggled: root.icsParseBusy
                            tooltipText: qsTr("Import iCalendar (.ics)")

                            onClicked: root.openIcsFilePicker()
                        }
                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.leftMargin: 2
                            Layout.preferredHeight: 18
                            Layout.preferredWidth: 1
                            Layout.rightMargin: 2
                            color: Config.alpha(Config.md3.outline_variant, 0.45)
                        }
                        HeaderGhostButton {
                            Layout.alignment: Qt.AlignVCenter
                            iconName: "window-minimize-symbolic"
                            tooltipText: qsTr("Minimize")

                            onClicked: root.minimized = true
                        }
                        HeaderGhostButton {
                            Layout.alignment: Qt.AlignVCenter
                            iconName: root.maximized ? "window-restore-symbolic" : "window-maximize-symbolic"
                            tooltipText: root.maximized ? qsTr("Restore") : qsTr("Maximize")

                            onClicked: root.maximized = !root.maximized
                        }
                        HeaderGhostButton {
                            Layout.alignment: Qt.AlignVCenter
                            destructiveHover: true
                            iconName: "window-close-symbolic"
                            tooltipText: qsTr("Close")

                            onClicked: root.closeCalendar()
                        }
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.44 : 0.30)
                        height: 1
                        width: parent.width
                    }
                }
                Loader {
                    id: calendarViewLoader

                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    active: root.active
                    asynchronous: false
                    sourceComponent: root.viewMode === "month" ? monthViewComponent : root.viewMode === "day" ? dayViewComponent : root.viewMode === "agenda" ? agendaViewComponent : weekViewComponent

                    onLoaded: {
                        if (root.viewMode === "week" || root.viewMode === "day")
                            Qt.callLater(root.scrollCurrentWeekToWorkingHours);
                    }
                }
            }
        }
        CalendarSearchPanel {
            id: searchPanel

            accounts: CalendarService.accounts
            anchorDate: root.selectedDate
            anchors.fill: parent
            calendars: CalendarService.calendars
            events: CalendarService.calendarAppEvents
            opened: root.searchOpen
            z: 30

            onClosed: root.closeSearch()
            onResultSelected: (eventData, resolvedDate) => root.selectSearchResult(eventData, resolvedDate)
        }
        Component {
            id: dayViewComponent

            CalendarWeekView {
                available: CalendarService.authenticated || CalendarService.calendarAppEvents.length > 0
                dayCount: 1
                events: root.visibleEvents
                hiddenCalendars: root.hiddenCalendars
                hourHeight: root.weekHourHeight
                loading: root.initialLoading
                moveBusy: CalendarService.eventActionBusy || root.pendingEventMove !== null
                selectedDate: root.selectedDate
                weekStart: root.selectedDate

                onDaySelected: value => root.selectDate(value)
                onEventClicked: (eventData, anchorRect) => root.openEventEditor(eventData, root.editorAnchorFromView(anchorRect))
                onEventMoveRequested: (eventData, dayDelta, minuteDelta) => root.moveEvent(eventData, dayDelta, minuteDelta)
                onEventResizeRequested: (eventData, startDeltaMinutes, endDeltaMinutes) => root.resizeEvent(eventData, startDeltaMinutes, endDeltaMinutes)
                onHourHeightChanged: {
                    if (hourHeight !== root.weekHourHeight)
                        root.weekHourHeight = hourHeight;
                }
                onRangeSelected: (value, endValue, startMinutes, endMinutes, anchorRect) => root.requestCreate(value, startMinutes, endMinutes, root.editorAnchorFromView(anchorRect), endValue)
            }
        }
        Component {
            id: weekViewComponent

            CalendarWeekView {
                available: CalendarService.authenticated || CalendarService.calendarAppEvents.length > 0
                dayCount: 7
                events: root.visibleEvents
                hiddenCalendars: root.hiddenCalendars
                hourHeight: root.weekHourHeight
                loading: root.initialLoading
                moveBusy: CalendarService.eventActionBusy || root.pendingEventMove !== null
                selectedDate: root.selectedDate
                weekStart: root.weekStart

                onDaySelected: value => root.selectDate(value)
                onEventClicked: (eventData, anchorRect) => root.openEventEditor(eventData, root.editorAnchorFromView(anchorRect))
                onEventMoveRequested: (eventData, dayDelta, minuteDelta) => root.moveEvent(eventData, dayDelta, minuteDelta)
                onEventResizeRequested: (eventData, startDeltaMinutes, endDeltaMinutes) => root.resizeEvent(eventData, startDeltaMinutes, endDeltaMinutes)
                onHourHeightChanged: {
                    if (hourHeight !== root.weekHourHeight)
                        root.weekHourHeight = hourHeight;
                }
                onRangeSelected: (value, endValue, startMinutes, endMinutes, anchorRect) => root.requestCreate(value, startMinutes, endMinutes, root.editorAnchorFromView(anchorRect), endValue)
            }
        }
        Component {
            id: monthViewComponent

            CalendarMonthView {
                available: CalendarService.authenticated || CalendarService.calendarAppEvents.length > 0
                events: CalendarService.calendarAppEvents
                hiddenCalendars: root.hiddenCalendars
                loading: root.initialLoading
                monthDate: root.selectedDate
                selectedDate: root.selectedDate

                onCreateRequested: (value, anchorRect) => root.createFromMonth(value, anchorRect)
                onDaySelected: value => root.selectDate(value)
                onEventClicked: (eventData, anchorRect) => root.openEventEditor(eventData, root.editorAnchorFromView(anchorRect))
                onWeekRequested: value => {
                    root.selectDate(value);
                    root.setViewMode("week");
                }
            }
        }
        Component {
            id: agendaViewComponent

            CalendarAgendaView {
                available: CalendarService.authenticated || CalendarService.calendarAppEvents.length > 0
                events: CalendarService.calendarAppEvents
                hiddenCalendars: root.hiddenCalendars
                loading: root.initialLoading
                selectedDate: root.selectedDate

                onCreateRequested: (value, anchorRect) => root.createFromMonth(value, anchorRect)
                onDaySelected: value => root.selectDate(value)
                onEventClicked: (eventData, anchorRect) => root.openEventEditor(eventData, root.editorAnchorFromView(anchorRect))
            }
        }
        Loader {
            id: eventEditorLoader

            active: false
            anchors.fill: parent
            asynchronous: false
            source: Qt.resolvedUrl("CalendarEventEditor.qml")
        }
        Connections {
            function onClosed() {
                root.clearCurrentViewSelection();
                editorUnloadTimer.restart();
            }

            target: eventEditorLoader.item
        }
        CalendarAccountDialog {
            id: accountDialog

            anchors.fill: parent

            onClosed: root.pendingCreateAfterConnect = false
        }
        CalendarIcsDialog {
            id: icsDialog

            anchors.fill: parent
        }
        Connections {
            function onAccepted(requestId, paths, uris) {
                if (requestId !== root.activeIcsPickerRequestId)
                    return;
                root.activeIcsPickerRequestId = "";
                var filePath = (paths && paths.length > 0) ? String(paths[0]) : "";
                if (filePath === "" && uris && uris.length > 0)
                    filePath = String(uris[0]).replace(/^file:\/\//, "");
                if (filePath !== "")
                    root.handleIcsFileSelected(decodeURIComponent(filePath));
            }
            function onCanceled(requestId) {
                if (requestId === root.activeIcsPickerRequestId)
                    root.activeIcsPickerRequestId = "";
            }
            function onFailed(requestId, message) {
                if (requestId === root.activeIcsPickerRequestId) {
                    root.activeIcsPickerRequestId = "";
                    console.warn("[CalendarApp] File picker failed:", message);
                }
            }

            target: PortalFilePickerService
        }
        Rectangle {
            anchors.fill: parent
            border.color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.55 : 0.42)
            border.width: 1
            color: "transparent"
            radius: panel.radius
            visible: !root.maximized
            z: 90
        }
    }

    component HeaderGhostButton: Rectangle {
        id: ghostBtn

        property bool destructiveHover: false
        property string iconName: ""
        property bool outlined: false
        property bool spinning: false
        property string text: ""
        property bool toggled: false
        property string tooltipText: ""

        signal clicked

        Accessible.name: tooltipText !== "" ? tooltipText : text
        Accessible.role: Accessible.Button
        activeFocusOnTab: true
        border.color: outlined ? (ghostMouse.containsMouse ? Config.alpha(Config.md3.primary, 0.45) : Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.55 : 0.45)) : "transparent"
        border.width: outlined ? 1 : 0
        color: {
            if (destructiveHover && (ghostMouse.containsMouse || ghostMouse.pressed))
                return Config.md3.error_container;
            if (toggled)
                return Config.md3.secondary_container;
            if (ghostMouse.pressed)
                return Config.md3.surface_container_highest;
            if (ghostMouse.containsMouse)
                return Config.md3.surface_container_high;
            return outlined ? Config.md3.surface_container_low : "transparent";
        }
        implicitHeight: 34
        implicitWidth: text !== "" ? ghostRow.implicitWidth + 22 : 34
        opacity: enabled ? 1 : Md3.state.disabledContent
        radius: 9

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
        Behavior on opacity {
            Md3NumberAnimation {
                role: "state"
            }
        }

        Keys.onReturnPressed: event => {
            if (ghostBtn.enabled)
                ghostBtn.clicked();
            event.accepted = true;
        }
        Keys.onSpacePressed: event => {
            if (ghostBtn.enabled)
                ghostBtn.clicked();
            event.accepted = true;
        }

        Row {
            id: ghostRow

            anchors.centerIn: parent
            spacing: 7

            Item {
                anchors.verticalCenter: parent.verticalCenter
                height: 18
                visible: ghostBtn.spinning || ghostBtn.iconName !== ""
                width: 18

                Md3Icon {
                    anchors.centerIn: parent
                    color: {
                        if (ghostBtn.destructiveHover && (ghostMouse.containsMouse || ghostMouse.pressed))
                            return Config.md3.on_error_container;
                        if (ghostBtn.toggled)
                            return Config.md3.on_secondary_container;
                        if (ghostBtn.outlined)
                            return Config.md3.primary;
                        return ghostMouse.containsMouse ? Config.md3.on_surface : Config.md3.on_surface_variant;
                    }
                    name: ghostBtn.iconName
                    size: 18
                    visible: !ghostBtn.spinning && ghostBtn.iconName !== ""
                }
                AnimatedSpinner {
                    anchors.centerIn: parent
                    color: ghostBtn.toggled ? Config.md3.on_secondary_container : Config.md3.primary
                    height: 16
                    lineWidth: 2
                    running: ghostBtn.spinning && ghostBtn.visible
                    visible: ghostBtn.spinning
                    width: 16
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                color: ghostBtn.toggled ? Config.md3.on_secondary_container : Config.md3.on_surface
                font.family: Config.fontName
                font.letterSpacing: Md3.typeScale.labelLarge.letterSpacing
                font.pixelSize: 13
                font.weight: ghostBtn.outlined ? 600 : 500
                text: ghostBtn.text
                visible: text !== ""
            }
        }
        MouseArea {
            id: ghostMouse

            anchors.fill: parent
            cursorShape: ghostBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: ghostBtn.enabled
            hoverEnabled: true

            onClicked: ghostBtn.clicked()
        }
        Md3ToolTip {
            text: ghostBtn.tooltipText !== "" ? ghostBtn.tooltipText : ghostBtn.text
            visible: ghostMouse.containsMouse && text !== ""
            x: Math.round((ghostBtn.width - width) / 2)
            y: ghostBtn.height + Md3.spacing.xs
        }
    }
}
