import "../../"
import "../../components"
import "../../service"
import "lunar.js" as Lunar
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    readonly property var agendaDays: buildAgendaDays(events)
    property bool available: false
    property var events: []
    property var hiddenCalendars: ({})
    property bool loading: false
    property date now: new Date()
    property date selectedDate: new Date()
    property int spanDays: 30

    signal createRequested(var value, var anchorRect)
    signal daySelected(var value)
    signal eventClicked(var eventData, var anchorRect)

    function addDays(value, amount) {
        return new Date(value.getFullYear(), value.getMonth(), value.getDate() + amount);
    }
    function buildAgendaDays(sourceEvents) {
        var rangeStart = startOfDay(selectedDate);
        var count = Math.max(7, spanDays);
        var rangeEnd = addDays(rangeStart, count);
        var buckets = {};
        var orderedKeys = [];

        for (var i = 0; i < count; ++i) {
            var d = addDays(rangeStart, i);
            var k = dateKey(d);
            buckets[k] = {
                "date": d,
                "key": k,
                "events": []
            };
            orderedKeys.push(k);
        }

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

            var type = CalendarService.eventRecurrenceType(eventData);
            if (type === "none") {
                var clippedFirst = firstDay < rangeStart ? rangeStart : firstDay;
                var clippedLast = lastDayExclusive > rangeEnd ? rangeEnd : lastDayExclusive;
                for (var cursor = clippedFirst; cursor < clippedLast; cursor = addDays(cursor, 1)) {
                    var key = dateKey(cursor);
                    if (buckets[key])
                        buckets[key].events.push(eventData);
                }
            } else {
                for (var occurrenceOffset = -occurrenceSpanDays; occurrenceOffset < count; ++occurrenceOffset) {
                    var occurrenceDay = addDays(rangeStart, occurrenceOffset);
                    if (!CalendarService.eventOccursOnDay(eventData, occurrenceDay))
                        continue;

                    var occurrenceEnd = addDays(occurrenceDay, occurrenceSpanDays);
                    for (var c = rangeStart; c < rangeEnd; c = addDays(c, 1)) {
                        var dayEnd = addDays(c, 1);
                        if (occurrenceDay < dayEnd && occurrenceEnd > c) {
                            var occKey = dateKey(c);
                            if (buckets[occKey])
                                buckets[occKey].events.push(eventData);
                        }
                    }
                }
            }
        }

        var result = [];
        var lastMonthKey = "";
        for (var j = 0; j < orderedKeys.length; ++j) {
            var bucket = buckets[orderedKeys[j]];
            if (bucket.events.length === 0)
                continue;
            bucket.events.sort(function (first, second) {
                if (first.allDay !== second.allDay)
                    return first.allDay ? -1 : 1;
                return eventStartTime(first) - eventStartTime(second);
            });
            var monthKey = bucket.date.getFullYear() + "-" + bucket.date.getMonth();
            bucket.showMonthHeader = monthKey !== lastMonthKey;
            bucket.monthLabel = bucket.date.toLocaleString(Qt.locale(), "MMMM yyyy");
            lastMonthKey = monthKey;
            result.push(bucket);
        }
        return result;
    }
    function cleanSubtitle(eventData) {
        if (!eventData)
            return "";
        var loc = String(eventData.location || "").replace(/\s+/g, " ").trim();
        if (loc !== "")
            return loc;
        var desc = String(eventData.description || "").trim();
        if (desc === "")
            return "";
        var lines = desc.split(/\r?\n/);
        var kept = [];
        for (var i = 0; i < lines.length; ++i) {
            var line = lines[i].trim();
            if (line === "")
                continue;
            if (line.indexOf("Để ẩn các ngày lễ") === 0 || line.indexOf("To hide") === 0)
                continue;
            kept.push(line);
        }
        return kept.join(" · ");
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
        var start = new Date(eventData.start);
        return isNaN(start.getTime()) ? 0 : start.getHours() * 60 + start.getMinutes();
    }
    function formatEventTime(eventData) {
        if (!eventData || eventData.allDay)
            return qsTr("All day");
        var start = new Date(eventData.start);
        var end = new Date(eventData.end);
        if (isNaN(start.getTime()))
            return "";
        var startText = Qt.formatTime(start, "HH:mm");
        if (isNaN(end.getTime()))
            return startText;
        return startText + " – " + Qt.formatTime(end, "HH:mm");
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

    color: "transparent"

    Timer {
        interval: 60000
        repeat: true
        running: root.visible
        triggeredOnStart: true

        onTriggered: root.now = new Date()
    }
    ListView {
        id: agendaList

        anchors.fill: parent
        bottomMargin: 32
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        model: root.agendaDays
        spacing: 14
        topMargin: 20
        visible: root.available && root.agendaDays.length > 0

        delegate: Item {
            id: dayGroup

            readonly property real columnWidth: Math.min(960, Math.max(320, agendaList.width - 56))
            readonly property var lunarDate: Config.calendarShowLunar ? Lunar.getLunarDateForDate(modelData.date) : null
            readonly property string lunarLabel: lunarDate ? (lunarDate.day === 1 ? `${lunarDate.day}/${lunarDate.month}` : String(lunarDate.day)) : ""
            readonly property bool lunarSpecial: Boolean(lunarDate && (lunarDate.day === 1 || lunarDate.day === 15))
            required property var modelData
            readonly property bool today: root.isSameDay(modelData.date, root.now)

            height: groupColumn.implicitHeight
            width: agendaList.width

            ColumnLayout {
                id: groupColumn

                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                width: dayGroup.columnWidth

                // Month section divider when month changes
                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    spacing: 12
                    visible: dayGroup.modelData.showMonthHeader === true

                    Text {
                        color: Config.md3.primary
                        font.capitalization: Font.AllUppercase
                        font.family: Config.fontName
                        font.letterSpacing: 1.0
                        font.pixelSize: 12
                        font.weight: 700
                        text: dayGroup.modelData.monthLabel
                    }
                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.42 : 0.30)
                    }
                }

                // Day row: date tile on left, solid event cards on right
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 18

                    ColumnLayout {
                        Layout.alignment: Qt.AlignTop
                        Layout.preferredWidth: 74
                        spacing: 4

                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredHeight: 42
                            Layout.preferredWidth: 42
                            border.color: dayGroup.today ? Config.md3.primary : Config.alpha(Config.md3.outline_variant, 0.36)
                            border.width: dayGroup.today ? 0 : 1
                            color: dayGroup.today ? Config.md3.primary : Config.md3.surface_container_low
                            radius: 12

                            Text {
                                anchors.centerIn: parent
                                color: dayGroup.today ? Config.md3.on_primary : Config.md3.on_surface
                                font.family: Config.fontName
                                font.pixelSize: 18
                                font.weight: 700
                                text: dayGroup.modelData.date.getDate()
                            }
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            color: dayGroup.today ? Config.md3.primary : Config.md3.on_surface_variant
                            font.capitalization: Font.AllUppercase
                            font.family: Config.fontName
                            font.letterSpacing: 0.5
                            font.pixelSize: 11
                            font.weight: 600
                            text: Qt.formatDate(dayGroup.modelData.date, "ddd") + " · " + Qt.formatDate(dayGroup.modelData.date, "MMM")
                        }
                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            color: dayGroup.lunarSpecial ? Config.md3.tertiary : Config.alpha(Config.md3.on_surface_variant, 0.72)
                            font.family: Config.fontName
                            font.pixelSize: 11
                            font.weight: dayGroup.lunarSpecial ? 600 : 400
                            text: dayGroup.lunarLabel
                            visible: Config.calendarShowLunar
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Repeater {
                            model: dayGroup.modelData.events

                            Rectangle {
                                id: agendaItem

                                readonly property color accentColor: root.eventColor(modelData)
                                readonly property bool hasLocation: String(modelData.location || "").trim() !== ""
                                readonly property bool isCompletedTask: modelData.isTask === true && modelData.status === "completed"
                                required property var modelData
                                readonly property string subtitleText: root.cleanSubtitle(modelData)

                                Layout.fillWidth: true
                                border.color: agendaMouse.containsMouse ? Config.alpha(accentColor, 0.58) : Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.38 : 0.28)
                                border.width: 1
                                color: agendaMouse.pressed ? Config.md3.surface_container_high : agendaMouse.containsMouse ? Config.md3.surface_container : Config.md3.surface_container_low
                                implicitHeight: itemContent.implicitHeight + 22
                                radius: 12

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

                                // Left vertical color accent bar
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 8
                                    anchors.left: parent.left
                                    anchors.leftMargin: 6
                                    anchors.top: parent.top
                                    anchors.topMargin: 8
                                    color: agendaItem.accentColor
                                    radius: 2
                                    width: 3.5
                                }
                                RowLayout {
                                    id: itemContent

                                    anchors.bottomMargin: 11
                                    anchors.fill: parent
                                    anchors.leftMargin: 18
                                    anchors.rightMargin: 14
                                    anchors.topMargin: 11
                                    spacing: 14

                                    // Compact time chip
                                    Rectangle {
                                        Layout.alignment: Qt.AlignVCenter
                                        Layout.preferredHeight: 24
                                        Layout.preferredWidth: Math.max(72, timeText.implicitWidth + 16)
                                        color: Config.md3.surface_container_high
                                        radius: 6

                                        Text {
                                            id: timeText

                                            anchors.centerIn: parent
                                            color: Config.md3.on_surface_variant
                                            font.family: Config.fontName
                                            font.pixelSize: 12
                                            font.weight: 600
                                            text: root.formatEventTime(agendaItem.modelData)
                                        }
                                    }

                                    // Task circle when applicable
                                    Rectangle {
                                        Layout.alignment: Qt.AlignVCenter
                                        Layout.preferredHeight: 15
                                        Layout.preferredWidth: 15
                                        border.color: agendaItem.accentColor
                                        border.width: 1.6
                                        color: agendaItem.isCompletedTask ? Config.alpha(agendaItem.accentColor, 0.2) : "transparent"
                                        radius: 7.5
                                        visible: agendaItem.modelData.isTask === true

                                        Md3Icon {
                                            anchors.centerIn: parent
                                            color: agendaItem.accentColor
                                            name: "checkmark-symbolic"
                                            size: 10
                                            visible: agendaItem.isCompletedTask
                                            weight: 700
                                        }
                                    }

                                    // Title + clean 1-line subtitle
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.minimumWidth: 0
                                        spacing: 3

                                        Text {
                                            Layout.fillWidth: true
                                            color: agendaItem.isCompletedTask ? Config.alpha(Config.md3.on_surface, 0.52) : Config.md3.on_surface
                                            elide: Text.ElideRight
                                            font.family: Config.fontName
                                            font.letterSpacing: 0.1
                                            font.pixelSize: 14
                                            font.strikeout: agendaItem.isCompletedTask
                                            font.weight: agendaItem.isCompletedTask ? 400 : 600
                                            text: agendaItem.modelData.title || qsTr("Untitled event")
                                        }
                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 4
                                            visible: agendaItem.subtitleText !== ""

                                            Md3Icon {
                                                Layout.alignment: Qt.AlignVCenter
                                                color: Config.md3.on_surface_variant
                                                name: "place"
                                                size: 13
                                                visible: agendaItem.hasLocation
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                Layout.minimumWidth: 0
                                                color: Config.md3.on_surface_variant
                                                elide: Text.ElideRight
                                                font.family: Config.fontName
                                                font.pixelSize: 12
                                                maximumLineCount: 1
                                                text: agendaItem.subtitleText
                                            }
                                        }
                                    }

                                    // Tinted calendar badge pill
                                    Rectangle {
                                        Layout.alignment: Qt.AlignVCenter
                                        Layout.maximumWidth: 180
                                        Layout.preferredHeight: 24
                                        Layout.preferredWidth: Math.min(180, badgeRow.implicitWidth + 16)
                                        border.color: Config.alpha(agendaItem.accentColor, 0.28)
                                        border.width: 1
                                        color: Config.alpha(agendaItem.accentColor, Config.lightTheme ? 0.12 : 0.14)
                                        radius: Md3.shape.full
                                        visible: String(agendaItem.modelData.calendarName || "") !== ""

                                        RowLayout {
                                            id: badgeRow

                                            anchors.centerIn: parent
                                            spacing: 6
                                            width: Math.min(implicitWidth, parent.width - 14)

                                            Rectangle {
                                                Layout.alignment: Qt.AlignVCenter
                                                Layout.preferredHeight: 7
                                                Layout.preferredWidth: 7
                                                color: agendaItem.accentColor
                                                radius: 3.5
                                            }
                                            Text {
                                                Layout.alignment: Qt.AlignVCenter
                                                Layout.fillWidth: true
                                                color: Config.md3.on_surface
                                                elide: Text.ElideRight
                                                font.family: Config.fontName
                                                font.pixelSize: 12
                                                font.weight: 500
                                                text: String(agendaItem.modelData.calendarName || "")
                                            }
                                        }
                                    }
                                }
                                MouseArea {
                                    id: agendaMouse

                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    hoverEnabled: true

                                    onClicked: {
                                        var position = agendaItem.mapToItem(root, 0, 0);
                                        root.eventClicked(agendaItem.modelData, {
                                            "x": position.x,
                                            "y": position.y,
                                            "width": agendaItem.width,
                                            "height": agendaItem.height
                                        });
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Item {
        anchors.fill: parent
        visible: root.available && !root.loading && root.agendaDays.length === 0

        Column {
            anchors.centerIn: parent
            spacing: 12
            width: Math.min(340, parent.width - 48)

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                color: Config.md3.surface_container_high
                height: 54
                radius: 16
                width: 54

                Md3Icon {
                    anchors.centerIn: parent
                    color: Config.md3.primary
                    name: "view_agenda"
                    size: 26
                }
            }
            Text {
                color: Config.md3.on_surface
                font.family: Config.fontName
                font.letterSpacing: Md3.typeScale.titleMedium.letterSpacing
                font.pixelSize: 16
                font.weight: 600
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("No upcoming events")
                width: parent.width
            }
            Text {
                color: Config.md3.on_surface_variant
                font.family: Config.fontName
                font.letterSpacing: Md3.typeScale.bodyMedium.letterSpacing
                font.pixelSize: Md3.typeScale.bodyMedium.size
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Nothing scheduled in the next %1 days from %2.").arg(root.spanDays).arg(Qt.formatDate(root.selectedDate, "MMM d, yyyy"))
                width: parent.width
                wrapMode: Text.Wrap
            }
            SettingsActionButton {
                anchors.horizontalCenter: parent.horizontalCenter
                iconName: "list-add-symbolic"
                implicitHeight: 38
                primary: true
                radius: Md3.shape.medium
                text: qsTr("Create event")

                onClicked: root.createRequested(root.selectedDate, null)
            }
        }
    }
    Item {
        anchors.fill: parent
        visible: !root.available && !root.loading
        z: 20

        Column {
            anchors.centerIn: parent
            spacing: 12
            width: Math.min(360, parent.width - 48)

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                color: Config.md3.surface_container_high
                height: 56
                radius: 16
                width: 56

                Md3Icon {
                    anchors.centerIn: parent
                    color: Config.md3.primary
                    name: "calendar_month"
                    size: 28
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
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("Add Google, Microsoft 365, or iCloud from My calendars to see your agenda here.")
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
