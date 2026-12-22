import "../../"
import "../../components"
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: root

    property bool accountActionsBusy: false
    property var accounts: []
    property bool backendConnected: true
    property var calendars: []
    property var collapsedAccounts: ({})
    property string errorMessage: ""
    property bool loading: false
    property var syncingAccounts: ({})
    property string viewMode: "month"

    signal accountReconnectRequested(var account)
    signal accountRemoveRequested(string accountId)
    signal accountRetryRequested(string accountId)
    signal accountToggled(string accountId, bool visible)
    signal calendarToggled(string calendarId, bool visible)
    signal collapseRequested
    signal connectRequested
    signal createRequested
    signal viewModeSelected(string mode)
    signal windowMaximizeToggled
    signal windowMoveRequested

    function calendarsForAccount(accountId) {
        var wanted = String(accountId || "");
        var result = [];
        var list = calendars || [];
        for (var index = 0; index < list.length; ++index) {
            if (list[index] && String(list[index].accountId || "") === wanted)
                result.push(list[index]);
        }
        return result;
    }
    function isAccountCollapsed(accountId) {
        return Boolean(collapsedAccounts && collapsedAccounts[String(accountId || "")]);
    }
    function providerAccent(provider) {
        if (provider === "microsoft")
            return Config.md3.secondary;
        if (provider === "caldav" || provider === "icloud")
            return Config.md3.tertiary;
        return Config.md3.primary;
    }
    function providerLabel(provider) {
        if (provider === "microsoft")
            return qsTr("Microsoft 365");
        if (provider === "caldav" || provider === "icloud")
            return qsTr("iCloud");
        return qsTr("Google");
    }
    function rawAccountById(accountId) {
        var wanted = String(accountId || "");
        var list = accounts || [];
        for (var index = 0; index < list.length; ++index) {
            if (list[index] && String(list[index].id || "") === wanted)
                return list[index];
        }
        return null;
    }
    function syncAccountModel() {
        var list = accounts || [];
        var sameOrder = accountListModel.count === list.length;
        if (sameOrder) {
            for (var checkIndex = 0; checkIndex < list.length; ++checkIndex) {
                var item = list[checkIndex];
                if (!item || accountListModel.get(checkIndex).accountId !== String(item.id || "")) {
                    sameOrder = false;
                    break;
                }
            }
        }
        if (sameOrder) {
            for (var updateIndex = 0; updateIndex < list.length; ++updateIndex) {
                var src = list[updateIndex];
                var existing = accountListModel.get(updateIndex);
                var nextDisplay = String(src.displayName || "");
                var nextEmail = String(src.email || "");
                var nextProvider = String(src.provider || "");
                var nextEnabled = src.enabled !== false;
                var nextReauth = src.needsReauth === true;
                var nextError = String(src.lastError || "");
                if (existing.displayName !== nextDisplay)
                    accountListModel.setProperty(updateIndex, "displayName", nextDisplay);
                if (existing.email !== nextEmail)
                    accountListModel.setProperty(updateIndex, "email", nextEmail);
                if (existing.provider !== nextProvider)
                    accountListModel.setProperty(updateIndex, "provider", nextProvider);
                if (existing.accountEnabled !== nextEnabled)
                    accountListModel.setProperty(updateIndex, "accountEnabled", nextEnabled);
                if (existing.needsReauth !== nextReauth)
                    accountListModel.setProperty(updateIndex, "needsReauth", nextReauth);
                if (existing.lastError !== nextError)
                    accountListModel.setProperty(updateIndex, "lastError", nextError);
            }
            return;
        }
        accountListModel.clear();
        for (var index = 0; index < list.length; ++index) {
            var acc = list[index];
            if (!acc)
                continue;
            accountListModel.append({
                "accountEnabled": acc.enabled !== false,
                "accountId": String(acc.id || ""),
                "displayName": String(acc.displayName || ""),
                "email": String(acc.email || ""),
                "lastError": String(acc.lastError || ""),
                "needsReauth": acc.needsReauth === true,
                "provider": String(acc.provider || "")
            });
        }
    }
    function toggleAccountCollapsed(accountId) {
        var key = String(accountId || "");
        var next = Object.assign({}, collapsedAccounts);
        next[key] = !next[key];
        collapsedAccounts = next;
    }

    color: Config.md3.surface_container_lowest

    Component.onCompleted: syncAccountModel()
    onAccountsChanged: syncAccountModel()

    ListModel {
        id: accountListModel
    }
    ColumnLayout {
        anchors.bottomMargin: 16
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 0
        spacing: 0

        // Brand header row (aligns with right-side toolbar)
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 60

            MouseArea {
                acceptedButtons: Qt.LeftButton
                anchors.fill: parent

                onDoubleClicked: root.windowMaximizeToggled()
                onPressed: root.windowMoveRequested()
            }
            RowLayout {
                anchors.fill: parent
                spacing: 10

                SownteeAppIcon {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredHeight: 36
                    Layout.preferredWidth: 36
                    kind: "calendar"
                }
                Text {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: true
                    color: Config.md3.on_surface
                    elide: Text.ElideRight
                    font.family: Config.fontName
                    font.letterSpacing: -0.2
                    font.pixelSize: 18
                    font.weight: 600
                    text: qsTr("Calendar")
                }
                Rectangle {
                    id: collapseButton

                    Accessible.name: qsTr("Hide sidebar")
                    Accessible.role: Accessible.Button
                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredHeight: 28
                    Layout.preferredWidth: 28
                    activeFocusOnTab: true
                    color: collapseMouse.pressed ? Config.md3.surface_container_highest : collapseMouse.containsMouse ? Config.md3.surface_container_high : "transparent"
                    radius: Md3.shape.small

                    Behavior on color {
                        Md3ColorAnimation {
                            role: "state"
                        }
                    }

                    Md3Icon {
                        anchors.centerIn: parent
                        color: collapseMouse.containsMouse ? Config.md3.on_surface : Config.md3.on_surface_variant
                        name: "go-previous-symbolic"
                        size: 17
                    }
                    MouseArea {
                        id: collapseMouse

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true

                        onClicked: root.collapseRequested()
                    }
                    Md3ToolTip {
                        text: qsTr("Hide sidebar")
                        visible: collapseMouse.containsMouse
                        x: Math.round((collapseButton.width - width) / 2)
                        y: collapseButton.height + 6
                    }
                }
            }
        }

        // Primary CTA: + Create event
        Rectangle {
            id: createButton

            Accessible.name: qsTr("Create event")
            Accessible.role: Accessible.Button
            Layout.fillWidth: true
            Layout.preferredHeight: 44
            Layout.topMargin: 4
            activeFocusOnTab: true
            color: Config.md3.primary
            radius: 12
            scale: createMouse.pressed ? 0.985 : 1

            Behavior on color {
                Md3ColorAnimation {
                    role: "state"
                }
            }
            Behavior on scale {
                Md3NumberAnimation {
                    role: "microSpatial"
                }
            }

            Keys.onReturnPressed: event => {
                root.createRequested();
                event.accepted = true;
            }
            Keys.onSpacePressed: event => {
                root.createRequested();
                event.accepted = true;
            }

            Rectangle {
                anchors.fill: parent
                color: Config.alpha(Config.md3.on_primary, createMouse.pressed ? Md3.state.pressed : createMouse.containsMouse ? Md3.state.hover : 0)
                radius: parent.radius

                Behavior on color {
                    Md3ColorAnimation {
                        role: "state"
                    }
                }
            }
            Row {
                anchors.centerIn: parent
                spacing: 8

                Md3Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    color: Config.md3.on_primary
                    name: "list-add-symbolic"
                    size: 18
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    color: Config.md3.on_primary
                    font.family: Config.fontName
                    font.letterSpacing: Md3.typeScale.labelLarge.letterSpacing
                    font.pixelSize: 14
                    font.weight: 600
                    text: qsTr("Create event")
                }
            }
            MouseArea {
                id: createMouse

                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true

                onClicked: root.createRequested()
            }
        }

        // Vertical View Switcher: Day / Week / Month / Agenda
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 16
            spacing: 4

            Repeater {
                model: [
                    {
                        "icon": "calendar_view_day",
                        "id": "day",
                        "label": qsTr("Day")
                    },
                    {
                        "icon": "calendar_view_week",
                        "id": "week",
                        "label": qsTr("Week")
                    },
                    {
                        "icon": "calendar_view_month",
                        "id": "month",
                        "label": qsTr("Month")
                    },
                    {
                        "icon": "view_agenda",
                        "id": "agenda",
                        "label": qsTr("Agenda")
                    }
                ]

                Rectangle {
                    id: navItem

                    readonly property bool active: root.viewMode === modelData.id
                    required property var modelData

                    Accessible.checked: active
                    Accessible.name: modelData.label
                    Accessible.role: Accessible.RadioButton
                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    activeFocusOnTab: true
                    border.color: navItem.active ? Config.alpha(Config.md3.primary, 0.26) : "transparent"
                    border.width: navItem.active ? 1 : 0
                    color: navItem.active ? (Config.lightTheme ? Config.md3.secondary_container : Config.md3.surface_container_high) : navMouse.pressed ? Config.md3.surface_container : navMouse.containsMouse ? Config.md3.surface_container_low : "transparent"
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

                    Keys.onReturnPressed: event => {
                        root.viewModeSelected(navItem.modelData.id);
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: event => {
                        root.viewModeSelected(navItem.modelData.id);
                        event.accepted = true;
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.leftMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        color: Config.md3.primary
                        height: 18
                        radius: 1.5
                        visible: navItem.active
                        width: 3
                    }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 12
                        spacing: 13

                        Md3Icon {
                            Layout.alignment: Qt.AlignVCenter
                            color: navItem.active ? Config.md3.primary : Config.md3.on_surface_variant
                            filled: navItem.active
                            name: navItem.modelData.icon
                            size: 19

                            Behavior on color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }
                        }
                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.fillWidth: true
                            color: navItem.active ? Config.md3.on_surface : Config.alpha(Config.md3.on_surface, 0.84)
                            elide: Text.ElideRight
                            font.family: Config.fontName
                            font.letterSpacing: Md3.typeScale.bodyLarge.letterSpacing
                            font.pixelSize: 14
                            font.weight: navItem.active ? 600 : 500
                            text: navItem.modelData.label

                            Behavior on color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }
                        }
                    }
                    MouseArea {
                        id: navMouse

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true

                        onClicked: root.viewModeSelected(navItem.modelData.id)
                    }
                }
            }
        }

        // Crisp subtle divider
        Rectangle {
            Layout.bottomMargin: 14
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.topMargin: 16
            color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.42 : 0.30)
        }

        // My calendars header + direct Add account button
        RowLayout {
            Layout.bottomMargin: 10
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 2
            spacing: 8

            Text {
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                color: Config.md3.on_surface_variant
                font.capitalization: Font.AllUppercase
                font.family: Config.fontName
                font.letterSpacing: 0.8
                font.pixelSize: 11
                font.weight: 600
                text: qsTr("My calendars")
            }
            Rectangle {
                id: addAccountHeaderBtn

                Accessible.name: qsTr("Add calendar account")
                Accessible.role: Accessible.Button
                Layout.alignment: Qt.AlignVCenter
                Layout.preferredHeight: 26
                Layout.preferredWidth: 26
                activeFocusOnTab: true
                color: addHeaderMouse.pressed ? Config.md3.surface_container_highest : addHeaderMouse.containsMouse ? Config.md3.surface_container_high : "transparent"
                enabled: !root.loading
                radius: Md3.shape.small

                Behavior on color {
                    Md3ColorAnimation {
                        role: "state"
                    }
                }

                Keys.onReturnPressed: event => {
                    root.connectRequested();
                    event.accepted = true;
                }
                Keys.onSpacePressed: event => {
                    root.connectRequested();
                    event.accepted = true;
                }

                Md3Icon {
                    anchors.centerIn: parent
                    color: addHeaderMouse.containsMouse ? Config.md3.primary : Config.md3.on_surface_variant
                    name: "list-add-symbolic"
                    size: 16
                }
                MouseArea {
                    id: addHeaderMouse

                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: true

                    onClicked: root.connectRequested()
                }
                Md3ToolTip {
                    text: qsTr("Add calendar account")
                    visible: addHeaderMouse.containsMouse
                    x: Math.round((addAccountHeaderBtn.width - width) / 2)
                    y: addAccountHeaderBtn.height + 6
                }
            }
        }

        // Flat account-grouped calendars list (no heavy cards, no popup)
        Flickable {
            id: calendarsFlickable

            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.minimumHeight: 0
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            contentHeight: accountsColumn.implicitHeight
            contentWidth: width
            flickableDirection: Flickable.VerticalFlick
            interactive: contentHeight > height

            ColumnLayout {
                id: accountsColumn

                spacing: 14
                width: calendarsFlickable.width

                Repeater {
                    model: accountListModel

                    ColumnLayout {
                        id: accountSection

                        required property bool accountEnabled
                        readonly property string accountError: lastError
                        required property string accountId
                        readonly property bool attentionRequired: needsReauth || accountError !== "" || !root.backendConnected || !accountEnabled
                        readonly property bool collapsed: root.isAccountCollapsed(accountId)
                        required property string displayName
                        required property string email
                        readonly property bool isSyncing: Boolean(root.syncingAccounts && root.syncingAccounts[accountId])
                        required property string lastError
                        required property bool needsReauth
                        required property string provider
                        readonly property color providerColor: root.providerAccent(provider)
                        property bool removeArmed: false
                        readonly property string statusTooltip: needsReauth ? qsTr("Sign in again (%1)").arg(titleText) : !root.backendConnected ? qsTr("Calendar service disconnected") : !accountEnabled ? qsTr("Account disabled") : accountError !== "" ? accountError : qsTr("Sync %1").arg(titleText)
                        readonly property string titleText: displayName !== "" ? displayName : (email !== "" ? email : root.providerLabel(provider))

                        function syncCalendarModel() {
                            var list = root.calendarsForAccount(accountSection.accountId);
                            var sameOrder = calendarListModel.count === list.length;
                            if (sameOrder) {
                                for (var checkIndex = 0; checkIndex < list.length; ++checkIndex) {
                                    var item = list[checkIndex];
                                    if (!item || calendarListModel.get(checkIndex).calendarId !== String(item.id || "")) {
                                        sameOrder = false;
                                        break;
                                    }
                                }
                            }
                            if (sameOrder) {
                                for (var updateIndex = 0; updateIndex < list.length; ++updateIndex) {
                                    var src = list[updateIndex];
                                    var existing = calendarListModel.get(updateIndex);
                                    var nextName = String(src.name || qsTr("Calendar"));
                                    var nextColor = String(src.color || "");
                                    var nextChecked = src.visible !== false;
                                    if (existing.name !== nextName)
                                        calendarListModel.setProperty(updateIndex, "name", nextName);
                                    if (existing.colorText !== nextColor)
                                        calendarListModel.setProperty(updateIndex, "colorText", nextColor);
                                    if (existing.checked !== nextChecked)
                                        calendarListModel.setProperty(updateIndex, "checked", nextChecked);
                                }
                                return;
                            }
                            calendarListModel.clear();
                            for (var index = 0; index < list.length; ++index) {
                                var cal = list[index];
                                if (!cal)
                                    continue;
                                calendarListModel.append({
                                    "calendarId": String(cal.id || ""),
                                    "checked": cal.visible !== false,
                                    "colorText": String(cal.color || ""),
                                    "name": String(cal.name || qsTr("Calendar"))
                                });
                            }
                        }

                        Layout.fillWidth: true
                        spacing: 2

                        Component.onCompleted: syncCalendarModel()
                        onAccountIdChanged: syncCalendarModel()
                        onVisibleChanged: {
                            if (!visible) {
                                removeArmed = false;
                                removeArmTimer.stop();
                            }
                        }

                        ListModel {
                            id: calendarListModel
                        }
                        Connections {
                            function onCalendarsChanged() {
                                accountSection.syncCalendarModel();
                            }

                            target: root
                        }
                        Timer {
                            id: removeArmTimer

                            interval: 3000
                            repeat: false

                            onTriggered: accountSection.removeArmed = false
                        }

                        // Flat account group header row
                        Rectangle {
                            id: groupHeader

                            Layout.fillWidth: true
                            Layout.preferredHeight: 30
                            color: headerHover.hovered ? Config.md3.surface_container_low : "transparent"
                            radius: 8

                            Behavior on color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }

                            HoverHandler {
                                id: headerHover

                                cursorShape: Qt.PointingHandCursor
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                hoverEnabled: false

                                onClicked: root.toggleAccountCollapsed(accountSection.accountId)
                            }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 4
                                spacing: 8

                                CalendarProviderIcon {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 14
                                    Layout.preferredWidth: 14
                                    provider: accountSection.provider
                                    tint: headerHover.hovered ? accountSection.providerColor : Config.md3.on_surface_variant
                                }
                                Text {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    color: headerHover.hovered ? Config.md3.on_surface : Config.md3.on_surface_variant
                                    elide: Text.ElideRight
                                    font.family: Config.fontName
                                    font.letterSpacing: Md3.typeScale.labelMedium.letterSpacing
                                    font.pixelSize: 12
                                    font.weight: 600
                                    text: accountSection.titleText

                                    Behavior on color {
                                        Md3ColorAnimation {
                                            role: "state"
                                        }
                                    }
                                }
                                Md3Icon {
                                    Layout.alignment: Qt.AlignVCenter
                                    color: Config.md3.on_surface_variant
                                    name: "pan-down-symbolic"
                                    rotation: accountSection.collapsed ? -90 : 0
                                    size: 14
                                    visible: accountSection.collapsed || headerHover.hovered

                                    Behavior on rotation {
                                        Md3NumberAnimation {
                                            role: "microSpatial"
                                        }
                                    }
                                }

                                // Single warning/reconnect icon per account when attention is required
                                Rectangle {
                                    id: attentionBtn

                                    Accessible.name: accountSection.statusTooltip
                                    Accessible.role: Accessible.Button
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 24
                                    Layout.preferredWidth: 24
                                    color: attentionMouse.pressed ? Config.md3.error_container : attentionMouse.containsMouse ? Config.alpha(Config.lightTheme ? Config.md3.error : "#f5c542", 0.16) : "transparent"
                                    radius: 6
                                    visible: accountSection.attentionRequired && !accountSection.isSyncing

                                    Md3Icon {
                                        anchors.centerIn: parent
                                        color: Config.lightTheme ? Config.md3.error : "#f5c542"
                                        filled: true
                                        name: "warning"
                                        size: 15
                                    }
                                    MouseArea {
                                        id: attentionMouse

                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        hoverEnabled: true

                                        onClicked: {
                                            if (accountSection.needsReauth) {
                                                var rawAccount = root.rawAccountById(accountSection.accountId);
                                                if (rawAccount)
                                                    root.accountReconnectRequested(rawAccount);
                                            } else if (!root.accountActionsBusy && root.backendConnected) {
                                                root.accountRetryRequested(accountSection.accountId);
                                            }
                                        }
                                    }
                                    Md3ToolTip {
                                        text: accountSection.statusTooltip
                                        visible: attentionMouse.containsMouse
                                        x: Math.round((attentionBtn.width - width) / 2)
                                        y: attentionBtn.height + 6
                                    }
                                }

                                // Sync button (visible while syncing, or on header hover when healthy)
                                Rectangle {
                                    id: syncBtn

                                    Accessible.name: accountSection.isSyncing ? qsTr("Syncing…") : qsTr("Sync account")
                                    Accessible.role: Accessible.Button
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 24
                                    Layout.preferredWidth: 24
                                    color: syncMouse.pressed ? Config.md3.surface_container_highest : syncMouse.containsMouse ? Config.md3.surface_container_high : "transparent"
                                    enabled: !accountSection.isSyncing && !root.accountActionsBusy && root.backendConnected && accountSection.accountEnabled
                                    radius: 6
                                    visible: accountSection.isSyncing || (headerHover.hovered && !accountSection.needsReauth)

                                    Md3Icon {
                                        anchors.centerIn: parent
                                        color: accountSection.isSyncing || syncMouse.containsMouse ? Config.md3.primary : Config.md3.on_surface_variant
                                        name: "emblem-synchronizing-symbolic"
                                        size: 15

                                        RotationAnimation on rotation {
                                            duration: 1000
                                            from: 0
                                            loops: Animation.Infinite
                                            running: accountSection.isSyncing && root.visible
                                            to: 360
                                        }
                                    }
                                    MouseArea {
                                        id: syncMouse

                                        anchors.fill: parent
                                        cursorShape: parent.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        hoverEnabled: true

                                        onClicked: root.accountRetryRequested(accountSection.accountId)
                                    }
                                    Md3ToolTip {
                                        text: accountSection.isSyncing ? qsTr("Syncing…") : qsTr("Sync account")
                                        visible: syncMouse.containsMouse
                                        x: Math.round((syncBtn.width - width) / 2)
                                        y: syncBtn.height + 6
                                    }
                                }

                                // Remove account button (visible on header hover or while armed)
                                Rectangle {
                                    id: removeBtn

                                    Accessible.name: accountSection.removeArmed ? qsTr("Confirm removal") : qsTr("Remove account")
                                    Accessible.role: Accessible.Button
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredHeight: 24
                                    Layout.preferredWidth: accountSection.removeArmed ? removeRow.implicitWidth + 12 : 24
                                    clip: true
                                    color: accountSection.removeArmed ? Config.md3.error : removeMouse.containsMouse ? Config.md3.error_container : "transparent"
                                    radius: 6
                                    visible: accountSection.removeArmed || headerHover.hovered

                                    Behavior on Layout.preferredWidth {
                                        Md3NumberAnimation {
                                            role: "microSpatial"
                                        }
                                    }
                                    Behavior on color {
                                        Md3ColorAnimation {
                                            role: "state"
                                        }
                                    }

                                    Row {
                                        id: removeRow

                                        anchors.centerIn: parent
                                        spacing: 4

                                        Md3Icon {
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: accountSection.removeArmed ? Config.md3.on_error : removeMouse.containsMouse ? Config.md3.on_error_container : Config.md3.on_surface_variant
                                            name: accountSection.removeArmed ? "checkmark-symbolic" : "user-trash-symbolic"
                                            size: 14
                                        }
                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            color: Config.md3.on_error
                                            font.family: Config.fontName
                                            font.pixelSize: 11
                                            font.weight: 600
                                            text: qsTr("Remove")
                                            visible: accountSection.removeArmed
                                        }
                                    }
                                    MouseArea {
                                        id: removeMouse

                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        hoverEnabled: true

                                        onClicked: {
                                            if (accountSection.removeArmed) {
                                                accountSection.removeArmed = false;
                                                removeArmTimer.stop();
                                                root.accountRemoveRequested(accountSection.accountId);
                                            } else {
                                                accountSection.removeArmed = true;
                                                removeArmTimer.restart();
                                            }
                                        }
                                    }
                                    Md3ToolTip {
                                        text: accountSection.removeArmed ? qsTr("Click again to confirm") : qsTr("Remove account")
                                        visible: removeMouse.containsMouse
                                        x: Math.round((removeBtn.width - width) / 2)
                                        y: removeBtn.height + 6
                                    }
                                }
                            }
                        }

                        // Flat calendars under this account (zero dead hover gap between rows)
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            visible: !accountSection.collapsed

                            Repeater {
                                model: calendarListModel

                                Item {
                                    id: calendarItem

                                    readonly property color accentColor: colorText !== "" ? colorText : accountSection.providerColor
                                    required property string calendarId
                                    required property bool checked
                                    required property string colorText
                                    required property string name

                                    Accessible.checked: checked
                                    Accessible.name: name
                                    Accessible.role: Accessible.CheckBox
                                    Layout.fillWidth: true
                                    activeFocusOnTab: true
                                    implicitHeight: Math.max(35, calRow.implicitHeight + 12)

                                    Keys.onReturnPressed: event => {
                                        root.calendarToggled(calendarItem.calendarId, !calendarItem.checked);
                                        event.accepted = true;
                                    }
                                    Keys.onSpacePressed: event => {
                                        root.calendarToggled(calendarItem.calendarId, !calendarItem.checked);
                                        event.accepted = true;
                                    }

                                    Rectangle {
                                        anchors.bottomMargin: 1
                                        anchors.fill: parent
                                        anchors.topMargin: 1
                                        color: calTap.pressed ? Config.md3.surface_container : calHover.hovered ? Config.md3.surface_container_low : "transparent"
                                        radius: 8

                                        Behavior on color {
                                            Md3ColorAnimation {
                                                role: "state"
                                            }
                                        }
                                    }
                                    RowLayout {
                                        id: calRow

                                        anchors.left: parent.left
                                        anchors.leftMargin: 6
                                        anchors.right: parent.right
                                        anchors.rightMargin: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: 11

                                        Rectangle {
                                            Layout.alignment: Qt.AlignVCenter
                                            Layout.preferredHeight: 15
                                            Layout.preferredWidth: 15
                                            border.color: calendarItem.checked ? calendarItem.accentColor : Config.alpha(calendarItem.accentColor, 0.78)
                                            border.width: calendarItem.checked ? 0 : 2
                                            color: calendarItem.checked ? calendarItem.accentColor : "transparent"
                                            radius: 4.5

                                            Behavior on color {
                                                Md3ColorAnimation {
                                                    role: "state"
                                                }
                                            }
                                        }
                                        Text {
                                            id: calNameText

                                            Layout.alignment: Qt.AlignVCenter
                                            Layout.fillWidth: true
                                            Layout.minimumWidth: 0
                                            color: calendarItem.checked ? Config.md3.on_surface : Config.alpha(Config.md3.on_surface, 0.42)
                                            elide: Text.ElideRight
                                            font.family: Config.fontName
                                            font.letterSpacing: Md3.typeScale.bodyLarge.letterSpacing
                                            font.pixelSize: 14
                                            font.weight: 400
                                            maximumLineCount: 2
                                            text: calendarItem.name
                                            wrapMode: Text.WordWrap

                                            Behavior on color {
                                                Md3ColorAnimation {
                                                    role: "state"
                                                }
                                            }
                                        }
                                    }
                                    HoverHandler {
                                        id: calHover

                                        cursorShape: Qt.PointingHandCursor
                                    }
                                    TapHandler {
                                        id: calTap

                                        onTapped: root.calendarToggled(calendarItem.calendarId, !calendarItem.checked)
                                    }
                                    Md3ToolTip {
                                        text: calNameText.text
                                        visible: calHover.hovered && calNameText.truncated
                                        x: calendarItem.width + 8
                                        y: Math.round((calendarItem.height - height) / 2)
                                    }
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                Layout.leftMargin: 32
                                Layout.rightMargin: 6
                                color: Config.alpha(Config.md3.on_surface_variant, 0.72)
                                font.family: Config.fontName
                                font.pixelSize: 12
                                text: accountSection.isSyncing ? qsTr("Syncing calendars…") : qsTr("No calendars")
                                visible: calendarListModel.count === 0
                            }
                        }
                    }
                }

                // Subtle separator before Local tasks
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Config.alpha(Config.md3.outline_variant, Config.lightTheme ? 0.36 : 0.26)
                    visible: root.accounts.length > 0
                }

                // Local tasks flat row
                Rectangle {
                    id: localTasksRow

                    Accessible.checked: Config.calendarShowLocalTasks
                    Accessible.name: qsTr("Local tasks")
                    Accessible.role: Accessible.CheckBox
                    Layout.fillWidth: true
                    activeFocusOnTab: true
                    color: localTasksTap.pressed ? Config.md3.surface_container : localTasksHover.hovered ? Config.md3.surface_container_low : "transparent"
                    implicitHeight: 33
                    radius: 8

                    Behavior on color {
                        Md3ColorAnimation {
                            role: "state"
                        }
                    }

                    Keys.onReturnPressed: event => {
                        Config.calendarShowLocalTasks = !Config.calendarShowLocalTasks;
                        event.accepted = true;
                    }
                    Keys.onSpacePressed: event => {
                        Config.calendarShowLocalTasks = !Config.calendarShowLocalTasks;
                        event.accepted = true;
                    }

                    RowLayout {
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 11

                        Rectangle {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredHeight: 15
                            Layout.preferredWidth: 15
                            border.color: Config.calendarShowLocalTasks ? Config.md3.tertiary : Config.alpha(Config.md3.tertiary, 0.78)
                            border.width: Config.calendarShowLocalTasks ? 0 : 2
                            color: Config.calendarShowLocalTasks ? Config.md3.tertiary : "transparent"
                            radius: 4.5

                            Behavior on color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }
                        }
                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.fillWidth: true
                            color: Config.calendarShowLocalTasks ? Config.md3.on_surface : Config.alpha(Config.md3.on_surface, 0.42)
                            elide: Text.ElideRight
                            font.family: Config.fontName
                            font.letterSpacing: Md3.typeScale.bodyLarge.letterSpacing
                            font.pixelSize: 14
                            font.weight: 400
                            text: qsTr("Local tasks")

                            Behavior on color {
                                Md3ColorAnimation {
                                    role: "state"
                                }
                            }
                        }
                    }
                    HoverHandler {
                        id: localTasksHover

                        cursorShape: Qt.PointingHandCursor
                    }
                    TapHandler {
                        id: localTasksTap

                        onTapped: Config.calendarShowLocalTasks = !Config.calendarShowLocalTasks
                    }
                }

                // Minimal loading placeholders
                Repeater {
                    model: root.loading && root.accounts.length === 0 ? 4 : 0

                    RowLayout {
                        required property int index

                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                        Layout.preferredHeight: 33
                        Layout.rightMargin: 6
                        spacing: 11

                        Rectangle {
                            Layout.preferredHeight: 15
                            Layout.preferredWidth: 15
                            color: Config.md3.surface_container_highest
                            radius: 4.5
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.maximumWidth: 120 + (index % 3) * 28
                            Layout.preferredHeight: 10
                            color: Config.md3.surface_container_high
                            radius: 5
                        }
                        Item {
                            Layout.fillWidth: true
                        }
                    }
                }

                // Add account shortcut when no accounts connected
                Rectangle {
                    id: addAccountRow

                    Accessible.name: qsTr("Add account")
                    Accessible.role: Accessible.Button
                    Layout.fillWidth: true
                    color: addAccountMouse.pressed ? Config.md3.secondary_container : addAccountMouse.containsMouse ? Config.md3.surface_container_low : "transparent"
                    implicitHeight: 36
                    radius: 8
                    visible: root.accounts.length === 0 && !root.loading

                    RowLayout {
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 10

                        Md3Icon {
                            Layout.alignment: Qt.AlignVCenter
                            color: Config.md3.primary
                            name: "list-add-symbolic"
                            size: 16
                        }
                        Text {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.fillWidth: true
                            color: Config.md3.primary
                            font.family: Config.fontName
                            font.pixelSize: 13
                            font.weight: 600
                            text: qsTr("Add account")
                        }
                    }
                    MouseArea {
                        id: addAccountMouse

                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true

                        onClicked: root.connectRequested()
                    }
                }
                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: 6
                    Layout.rightMargin: 6
                    color: Config.md3.error
                    font.family: Config.fontName
                    font.pixelSize: 12
                    text: !root.backendConnected ? qsTr("Calendar service disconnected") : root.errorMessage
                    visible: !root.backendConnected || root.errorMessage !== ""
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
