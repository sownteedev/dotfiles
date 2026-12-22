import "../../"
import "../../components"
import "../../service"
import "lunar.js" as Lunar
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property bool available: false
    readonly property var eventBuckets: buildEventBuckets(events)
    property var events: []
    readonly property date gridStart: beginningOfGrid(monthStart)
    property var hiddenCalendars: ({})
    property bool loading: false
    property date monthDate: new Date()
    readonly property var monthDays: buildMonthDays()
    readonly property date monthStart: new Date(monthDate.getFullYear(), monthDate.getMonth(), 1)
    property date now: new Date()
    property date selectedDate: new Date()
    readonly property real weekdayHeaderHeight: 36

    signal createRequested(var value, var anchorRect)
    signal daySelected(var value)
    signal eventClicked(var eventData, var anchorRect)
    signal weekRequested(var value)

    function addDays(value, amount) {
        return new Date(value.getFullYear(), value.getMonth(), value.getDate() + amount);
    }
    function beginningOfGrid(value) {
        var day = value.getDay();
        var offset = day === 0 ? -6 : 1 - day;
        return addDays(value, offset);
    }
    function buildEventBuckets(sourceEvents) {
        var result = {};
        for (var dayIndex = 0; dayIndex < monthDays.length; ++dayIndex)
            result[monthDays[dayIndex].key] = [];

        var rangeStart = startOfDay(gridStart);
        var rangeEnd = addDays(rangeStart, 42);
        var source = sourceEvents || events || [];
        for (var eventIndex = 0; eventIndex < source.length; ++eventIndex) {
            var eventData = source[eventIndex];
            if (!eventData || isCalendarHidden(eventData.calendarId))
                continue;

            var eventStart = eventData.allDay ? parseDateOnly(eventData.start) : new Date(eventData.start);
            var eventEnd = eventData.allDay ? parseDateOnly(eventData.end) : new Date(eventData.end);
            if (isNaN(eventStart.getTime()))
                continue;
            if (isNaN(eventEnd.getTime()) || eventEnd <= eventStart)
                eventEnd = eventData.allDay ? addDays(eventStart, 1) : new Date(eventStart.getTime() + 3600000);

            var firstDay = startOfDay(eventStart);
            var lastDayExclusive = eventData.allDay ? startOfDay(eventEnd) : addDays(startOfDay(new Date(eventEnd.getTime() - 1)), 1);
            if (lastDayExclusive <= firstDay)
                lastDayExclusive = addDays(firstDay, 1);
            var occurrenceSpanDays = Math.max(1, Math.round((lastDayExclusive.getTime() - firstDay.getTime()) / 86400000));
            if (firstDay < rangeStart)
                firstDay = rangeStart;
            if (lastDayExclusive > rangeEnd)
                lastDayExclusive = rangeEnd;

            var type = CalendarService.eventRecurrenceType(eventData);
            if (type === "none") {
                for (var cursor = firstDay; cursor < lastDayExclusive; cursor = addDays(cursor, 1)) {
                    var key = dateKey(cursor);
                    if (result[key])
                        result[key].push(eventData);
                }
            } else {
                for (var occurrenceOffset = -occurrenceSpanDays; occurrenceOffset < 42; ++occurrenceOffset) {
                    var occurrenceDay = addDays(rangeStart, occurrenceOffset);
                    if (!CalendarService.eventOccursOnDay(eventData, occurrenceDay))
                        continue;

                    var occurrenceEnd = addDays(occurrenceDay, occurrenceSpanDays);
                    for (var cursor = rangeStart; cursor < rangeEnd; cursor = addDays(cursor, 1)) {
                        var dayEnd = addDays(cursor, 1);
                        if (occurrenceDay < dayEnd && occurrenceEnd > cursor) {
                            var key = dateKey(cursor);
                            if (result[key])
                                result[key].push(eventData);
                        }
                    }
                }
            }
        }

        var keys = Object.keys(result);
        for (var keyIndex = 0; keyIndex < keys.length; ++keyIndex) {
            result[keys[keyIndex]].sort(function (first, second) {
                if (first.allDay !== second.allDay)
                    return first.allDay ? -1 : 1;
                return eventStartTime(first) - eventStartTime(second);
            });
        }
        return result;
    }
    function buildMonthDays() {
        var result = [];
        for (var index = 0; index < 42; ++index) {
            var value = addDays(gridStart, index);
            result.push({
                "date": value,
                "inMonth": value.getMonth() === monthStart.getMonth() && value.getFullYear() === monthStart.getFullYear(),
                "key": dateKey(value)
            });
        }
        return result;
    }
    function clearSelection() {
    }
    function dateKey(value) {
        return String(value.getFullYear()) + "-" + String(value.getMonth() + 1).padStart(2, "0") + "-" + String(value.getDate()).padStart(2, "0");
    }
    function eventColor(eventData) {
        var candidate = eventData && eventData.calendarColor ? String(eventData.calendarColor) : "";
        return candidate !== "" ? candidate : Config.md3.primary;
    }
    function eventStartTime(eventData) {
        if (!eventData)
            return 0;
        var value = eventData.allDay ? parseDateOnly(eventData.start) : new Date(eventData.start);
        return isNaN(value.getTime()) ? 0 : value.getTime();
    }
    function eventsForDay(key) {
        return eventBuckets[key] || [];
    }
    function formatEventTime(eventData) {
        if (!eventData || eventData.allDay)
            return "";
        var value = new Date(eventData.start);
        return isNaN(value.getTime()) ? "" : Qt.formatTime(value, "HH:mm");
    }
    function isCalendarHidden(calendarId) {
        return Boolean(hiddenCalendars && hiddenCalendars[String(calendarId || "")]);
    }
    function isSameDay(first, second) {
        return first.getDate() === second.getDate() && first.getMonth() === second.getMonth() && first.getFullYear() === second.getFullYear();
    }
    function parseDateOnly(value) {
        var parts = String(value || "").slice(0, 10).split("-");
        if (parts.length !== 3)
            return new Date(NaN);
        return new Date(Number(parts[0]), Number(parts[1]) - 1, Number(parts[2]));
    }
    function startOfDay(value) {
        return new Date(value.getFullYear(), value.getMonth(), value.getDate());
    }

    clip: true
    color: "transparent"
    radius: 0

    Timer {
        interval: 60000
        repeat: true
        running: root.visible
        triggeredOnStart: true

        onTriggered: root.now = new Date()
    }
    Column {
        anchors.fill: parent

        Rectangle {
            id: weekdayHeader

            color: Config.md3.surface_container_lowest
            height: root.weekdayHeaderHeight
            width: parent.width

            Row {
                anchors.fill: parent

                Repeater {
                    model: 7

                    Item {
                        required property int index

                        height: weekdayHeader.height
                        width: weekdayHeader.width / 7

                        Text {
                            anchors.centerIn: parent
                            color: index >= 5 ? Config.md3.tertiary : Config.md3.on_surface_variant
                            font.capitalization: Font.AllUppercase
                            font.family: Config.fontName
                            font.letterSpacing: 0.7
                            font.pixelSize: 11
                            font.weight: 600
                            text: Qt.formatDate(root.addDays(root.gridStart, index), "ddd")
                        }
                    }
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.44 : 0.32)
                height: 1
                width: parent.width
            }
        }
        Grid {
            id: monthGrid

            columns: 7
            height: Math.max(0, parent.height - root.weekdayHeaderHeight)
            rows: 6
            width: parent.width

            Repeater {
                model: root.monthDays

                Rectangle {
                    id: dayCell

                    readonly property var dayEvents: root.eventsForDay(modelData.key)
                    readonly property int eventSlotCapacity: Math.max(1, Math.min(4, Math.floor((height - 43) / 25)))
                    readonly property int extraEventCount: Math.max(0, dayEvents.length - visibleEvents.length)
                    required property int index
                    readonly property var lunarDate: Config.calendarShowLunar ? Lunar.getLunarDateForDate(modelData.date) : null
                    readonly property string lunarLabel: lunarDate ? (lunarDate.day === 1 ? `${lunarDate.day}/${lunarDate.month}` : String(lunarDate.day)) : ""
                    readonly property bool lunarSpecial: Boolean(lunarDate && (lunarDate.day === 1 || lunarDate.day === 15))
                    required property var modelData
                    readonly property bool selected: root.isSameDay(modelData.date, root.selectedDate)
                    readonly property bool today: root.isSameDay(modelData.date, root.now)
                    readonly property int visibleEventCount: dayEvents.length > eventSlotCapacity ? Math.max(0, eventSlotCapacity - 1) : Math.min(dayEvents.length, eventSlotCapacity)
                    readonly property var visibleEvents: dayEvents.slice(0, visibleEventCount)

                    Accessible.name: Config.calendarShowLunar ? qsTr("%1, lunar %2").arg(Qt.formatDate(modelData.date, Qt.DefaultLocaleLongDate)).arg(dayCell.lunarLabel) : Qt.formatDate(modelData.date, Qt.DefaultLocaleLongDate)
                    Accessible.role: Accessible.Button
                    color: selected ? Config.alpha(Config.md3.primary, Config.lightTheme ? 0.09 : 0.12) : dayMouse.containsMouse ? Config.md3.surface_container_low : modelData.inMonth ? "transparent" : Config.alpha(Config.md3.surface_container_lowest, 0.55)
                    height: monthGrid.height / 6
                    width: monthGrid.width / 7

                    Behavior on color {
                        ColorAnimation {
                            duration: Config.animationDuration(100)
                        }
                    }

                    Rectangle {
                        anchors.bottom: parent.bottom
                        color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.36 : 0.26)
                        height: 1
                        width: parent.width
                    }
                    Rectangle {
                        anchors.right: parent.right
                        color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.36 : 0.26)
                        height: parent.height
                        width: 1
                    }
                    MouseArea {
                        id: dayMouse

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true

                        onClicked: root.daySelected(dayCell.modelData.date)
                        onDoubleClicked: {
                            var position = dayCell.mapToItem(root, 0, 0);
                            root.createRequested(dayCell.modelData.date, {
                                "x": position.x,
                                "y": position.y,
                                "width": dayCell.width,
                                "height": dayCell.height
                            });
                        }
                    }
                    Item {
                        id: dateHeader

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.topMargin: 6
                        height: 26

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 6

                            Rectangle {
                                color: dayCell.today ? Config.md3.primary : dayCell.selected ? Config.alpha(Config.md3.primary, 0.16) : "transparent"
                                height: 24
                                radius: 12
                                width: 24

                                Text {
                                    anchors.centerIn: parent
                                    color: dayCell.today ? Config.md3.on_primary : dayCell.modelData.inMonth ? Config.md3.on_surface : Config.alpha(Config.md3.on_surface, 0.36)
                                    font.family: Config.fontName
                                    font.letterSpacing: Md3.typeScale.labelMedium.letterSpacing
                                    font.pixelSize: 12
                                    font.weight: dayCell.today || dayCell.selected ? 600 : 500
                                    text: dayCell.modelData.date.getDate()
                                }
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                color: dayCell.lunarSpecial ? Config.md3.tertiary : dayCell.modelData.inMonth ? Config.md3.on_surface_variant : Config.alpha(Config.md3.on_surface_variant, 0.42)
                                font.family: Config.fontName
                                font.letterSpacing: Md3.typeScale.labelSmall.letterSpacing
                                font.pixelSize: Math.max(10, Md3.typeScale.labelSmall.size - 1)
                                font.weight: dayCell.lunarSpecial ? Font.DemiBold : Md3.typeScale.labelSmall.weight
                                text: dayCell.lunarLabel
                                visible: Config.calendarShowLunar
                            }
                        }
                    }
                    Column {
                        id: eventColumn

                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        anchors.left: parent.left
                        anchors.leftMargin: 5
                        anchors.right: parent.right
                        anchors.rightMargin: 5
                        anchors.top: dateHeader.bottom
                        anchors.topMargin: 3
                        spacing: 2

                        Repeater {
                            model: dayCell.visibleEvents

                            Rectangle {
                                id: eventChip

                                readonly property color accentColor: root.eventColor(modelData)
                                required property int index
                                readonly property bool isCompletedTask: eventChip.modelData.isTask === true && eventChip.modelData.status === "completed"
                                required property var modelData

                                border.color: Config.alpha(accentColor, eventMouse.containsMouse ? 0.52 : 0.30)
                                border.width: 1
                                color: eventMouse.containsMouse ? Config.alpha(accentColor, Config.lightTheme ? (eventChip.isCompletedTask ? 0.18 : 0.26) : (eventChip.isCompletedTask ? 0.24 : 0.34)) : Config.alpha(accentColor, Config.lightTheme ? (eventChip.isCompletedTask ? 0.11 : 0.16) : (eventChip.isCompletedTask ? 0.16 : 0.24))
                                height: 23
                                radius: 6
                                width: eventColumn.width

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Config.animationDuration(100)
                                    }
                                }

                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.left: parent.left
                                    anchors.top: parent.top
                                    color: eventChip.accentColor
                                    radius: 2
                                    width: 3
                                }
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 7
                                    anchors.rightMargin: 5
                                    spacing: 5

                                    Rectangle {
                                        Layout.preferredHeight: 11
                                        Layout.preferredWidth: 11
                                        border.color: eventChip.accentColor
                                        border.width: 1.3
                                        color: eventChip.isCompletedTask ? Config.alpha(eventChip.accentColor, 0.18) : "transparent"
                                        radius: 5.5
                                        visible: eventChip.modelData.isTask === true

                                        Md3Icon {
                                            anchors.centerIn: parent
                                            color: eventChip.accentColor
                                            name: "checkmark-symbolic"
                                            size: 9
                                            visible: eventChip.isCompletedTask
                                            weight: 700
                                        }
                                    }
                                    Text {
                                        color: Config.alpha(Config.md3.on_surface, 0.7)
                                        font.family: Config.fontName
                                        font.letterSpacing: Md3.typeScale.labelSmall.letterSpacing
                                        font.pixelSize: Md3.typeScale.labelSmall.size
                                        font.weight: Md3.typeScale.labelSmall.weight
                                        text: root.formatEventTime(eventChip.modelData)
                                        visible: text !== "" && eventChip.width >= 125
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        color: eventChip.isCompletedTask ? Config.alpha(Config.md3.on_surface, 0.58) : Config.md3.on_surface
                                        elide: Text.ElideRight
                                        font.family: Config.fontName
                                        font.letterSpacing: Md3.typeScale.bodySmall.letterSpacing
                                        font.pixelSize: Md3.typeScale.bodySmall.size
                                        font.strikeout: eventChip.isCompletedTask
                                        font.weight: eventChip.isCompletedTask ? Font.Medium : Font.DemiBold
                                        text: eventChip.modelData.title || qsTr("Untitled event")
                                    }
                                }
                                MouseArea {
                                    id: eventMouse

                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    hoverEnabled: true

                                    onClicked: {
                                        var position = eventChip.mapToItem(root, 0, 0);
                                        root.eventClicked(eventChip.modelData, {
                                            "x": position.x,
                                            "y": position.y,
                                            "width": eventChip.width,
                                            "height": eventChip.height
                                        });
                                    }
                                }
                            }
                        }
                        Rectangle {
                            color: moreMouse.containsMouse ? Config.alpha(Config.md3.on_surface, 0.065) : "transparent"
                            height: dayCell.extraEventCount > 0 ? 20 : 0
                            radius: 6
                            visible: dayCell.extraEventCount > 0
                            width: eventColumn.width

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 7
                                anchors.verticalCenter: parent.verticalCenter
                                color: Config.md3.on_surface_variant
                                font.family: Config.fontName
                                font.letterSpacing: Md3.typeScale.labelSmall.letterSpacing
                                font.pixelSize: Md3.typeScale.labelSmall.size
                                font.weight: 600
                                text: qsTr("+%1 more").arg(dayCell.extraEventCount)
                            }
                            MouseArea {
                                id: moreMouse

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: true

                                onClicked: root.weekRequested(dayCell.modelData.date)
                            }
                        }
                    }
                }
            }
        }
    }
    Item {
        anchors.fill: parent
        visible: !root.available && !root.loading
        z: 20

        Rectangle {
            anchors.fill: parent
            color: Config.md3.surface
        }
        Column {
            anchors.centerIn: parent
            spacing: 12
            width: Math.min(360, parent.width - 48)

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                color: Config.alpha(Config.md3.primary, 0.14)
                height: 58
                radius: 19
                width: 58

                CalendarProviderIcon {
                    anchors.centerIn: parent
                    height: 32
                    provider: "google"
                    tint: Config.md3.primary
                    width: 32
                }
            }
            Text {
                color: Config.md3.on_surface
                font.family: Config.fontName
                font.letterSpacing: Md3.typeScale.titleLarge.letterSpacing
                font.pixelSize: Md3.typeScale.titleLarge.size
                font.weight: 600
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Connect a calendar account")
                width: parent.width
            }
            Text {
                color: Config.md3.on_surface_variant
                font.family: Config.fontName
                font.letterSpacing: Md3.typeScale.bodyMedium.letterSpacing
                font.pixelSize: Md3.typeScale.bodyMedium.size
                font.weight: Md3.typeScale.bodyMedium.weight
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Add Google, Microsoft 365, or iCloud from the sidebar. Every event appears in this shared calendar.")
                width: parent.width
                wrapMode: Text.Wrap
            }
        }
    }
    CalendarLoadingState {
        anchors.fill: parent
        visible: root.loading && root.events.length === 0
        z: 21
    }
}
