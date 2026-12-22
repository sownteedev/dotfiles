import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Item {
    id: root

    required property string defaultUser
    readonly property bool isActualError: GreeterSession.hasError
    readonly property bool sessionPickerOpen: false

    signal inputActivity

    function clearSecret() {
        secretField.previousLength = 0;
        secretField.clear();
        root.focusInput();
    }
    function focusInput() {
        if (!enabled || !visible || GreeterSession.working || GreeterSession.checkingLockout || sessionPickerOpen)
            return;
        if (userField.text === "")
            userField.forceActiveFocus();
        else
            secretField.forceActiveFocus();
    }
    function submit() {
        if (GreeterSession.working || GreeterSession.checkingLockout || secretField.text.length === 0)
            return;
        if (GreeterSession.waitingForResponse)
            GreeterSession.respond(secretField.text);
        else
            GreeterSession.start(userField.text, secretField.text);
        root.clearSecret();
    }

    implicitHeight: cardContent.implicitHeight + 56
    implicitWidth: 520

    Component.onCompleted: root.focusInput()
    onEnabledChanged: Qt.callLater(root.focusInput)
    onIsActualErrorChanged: {
        if (isActualError)
            shakeAnimation.restart();
    }
    onVisibleChanged: Qt.callLater(root.focusInput)

    TextInput {
        id: secretField

        property int previousLength: 0

        Accessible.name: qsTr("Password")
        echoMode: TextInput.Password
        enabled: !GreeterSession.working && !GreeterSession.checkingLockout && !GreeterSession.launching
        height: 1
        inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        opacity: 0
        width: 1

        Keys.onPressed: event => {
            root.inputActivity();
            if (event.key === Qt.Key_Escape) {
                root.clearSecret();
                GreeterSession.cancel();
                event.accepted = true;
            } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                event.accepted = true;
            }
        }
        Keys.onReleased: event => {
            if (!event.isAutoRepeat && event.key === Qt.Key_Alt && GreeterSession.sessions.length > 1) {
                GreeterSession.cycleSession();
                event.accepted = true;
            }
        }
        onAccepted: root.submit()
        onLengthChanged: {
            if (length !== previousLength) {
                previousLength = length;
                profileAvatar.pulse();
            }
        }
        onTextEdited: root.inputActivity()
    }
    Connections {
        function onCheckingLockoutChanged() {
            if (!GreeterSession.checkingLockout)
                Qt.callLater(root.focusInput);
        }
        function onInputResetRequested() {
            root.clearSecret();
        }
        function onWorkingChanged() {
            if (!GreeterSession.working)
                Qt.callLater(root.focusInput);
        }

        target: GreeterSession
    }
    SequentialAnimation {
        id: shakeAnimation

        NumberAnimation {
            duration: 45
            easing.type: Easing.InOutQuad
            from: 0
            property: "x"
            target: cardTranslate
            to: -10
        }
        NumberAnimation {
            duration: 50
            easing.type: Easing.InOutQuad
            from: -10
            property: "x"
            target: cardTranslate
            to: 10
        }
        NumberAnimation {
            duration: 45
            easing.type: Easing.InOutQuad
            from: 10
            property: "x"
            target: cardTranslate
            to: -7
        }
        NumberAnimation {
            duration: 45
            easing.type: Easing.InOutQuad
            from: -7
            property: "x"
            target: cardTranslate
            to: 7
        }
        NumberAnimation {
            duration: 40
            easing.type: Easing.InOutQuad
            from: 7
            property: "x"
            target: cardTranslate
            to: 0
        }
    }
    Rectangle {
        id: card

        anchors.fill: parent
        color: "transparent"
        opacity: 0
        scale: 0.96

        transform: Translate {
            id: cardTranslate
        }

        ParallelAnimation {
            running: true

            OpacityAnimator {
                duration: 260
                easing.type: Easing.OutCubic
                from: 0
                target: card
                to: 1
            }
            ScaleAnimator {
                duration: 300
                easing.type: Easing.OutCubic
                from: 0.96
                target: card
                to: 1
            }
        }
        ColumnLayout {
            id: cardContent

            anchors.fill: parent
            anchors.margins: 28
            spacing: 24

            // Avatar & Identity Header Block
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: profileAvatar.implicitHeight
                spacing: 24

                TapHandler {
                    acceptedButtons: Qt.LeftButton

                    onTapped: (eventPoint, button) => {
                        root.inputActivity();
                        root.focusInput();
                    }
                }
                GreeterAvatar {
                    id: profileAvatar

                    Layout.alignment: Qt.AlignVCenter
                    Layout.preferredHeight: Math.min(implicitHeight, root.width * 0.24)
                    Layout.preferredWidth: Layout.preferredHeight
                }
                ColumnLayout {
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 4

                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        color: GreeterTheme.surfaceText
                        elide: Text.ElideRight
                        font.family: "Inter Display"
                        font.letterSpacing: 0.15
                        font.pixelSize: 30
                        font.weight: Font.DemiBold
                        text: root.defaultUser !== "" ? root.defaultUser : userField.text !== "" ? userField.text : qsTr("User")
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        color: GreeterTheme.surfaceVariantText
                        elide: Text.ElideRight
                        font.family: "Inter Display"
                        font.letterSpacing: 0.45
                        font.pixelSize: 19
                        font.weight: Font.Medium
                        text: "@" + GreeterSession.hostName
                        visible: GreeterSession.hostName !== ""
                    }
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 18

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            color: GreeterTheme.withAlpha(GreeterTheme.outlineVariant, 0.42)
                            height: 1
                        }
                        Rectangle {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            color: GreeterTheme.withAlpha(GreeterTheme.primary, 0.82)
                            height: 2
                            radius: 1
                            width: Math.min(48, parent.width * 0.18)
                        }
                        Rectangle {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            color: GreeterTheme.withAlpha(GreeterTheme.primary, 0.82)
                            height: 2
                            radius: 1
                            width: Math.min(48, parent.width * 0.18)
                        }
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: Math.min(36, parent.width * 0.14)
                            anchors.verticalCenter: parent.verticalCenter
                            color: GreeterTheme.primary
                            font.family: "Inter Display"
                            font.pixelSize: 13
                            text: "❧"
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.verticalCenter: parent.verticalCenter
                            color: GreeterTheme.primary
                            font.family: "Inter Display"
                            font.pixelSize: 12
                            text: "✿"
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: Math.min(36, parent.width * 0.14)
                            anchors.verticalCenter: parent.verticalCenter
                            color: GreeterTheme.primary
                            font.family: "Inter Display"
                            font.pixelSize: 13
                            text: "❧"
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            color: GreeterTheme.surfaceVariantText
                            elide: Text.ElideRight
                            font.family: "Inter Variable"
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            text: GreeterSession.sessionLabel
                        }
                        Text {
                            color: GreeterTheme.outline
                            font.family: "Inter Variable"
                            font.pixelSize: 12
                            text: "· " + String(GreeterSession.selectedSession.desktop || "wayland")
                        }
                    }
                }
            }

            // Username input (only shown if no default user configured)
            TextField {
                id: userField

                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 48 : 0
                color: GreeterTheme.surfaceText
                font.family: "Inter Variable"
                font.pixelSize: 14
                leftPadding: 16
                placeholderText: qsTr("User name")
                placeholderTextColor: GreeterTheme.surfaceVariantText
                rightPadding: 16
                text: root.defaultUser
                visible: root.defaultUser === ""

                background: Rectangle {
                    border.color: userField.activeFocus ? GreeterTheme.primary : GreeterTheme.withAlpha(GreeterTheme.outlineVariant, 0.45)
                    border.width: userField.activeFocus ? 2 : 1
                    color: GreeterTheme.withAlpha(GreeterTheme.surfaceContainerHighest, 0.55)
                    radius: 14
                }

                Keys.onReleased: event => {
                    if (!event.isAutoRepeat && event.key === Qt.Key_Alt && GreeterSession.sessions.length > 1) {
                        GreeterSession.cycleSession();
                        event.accepted = true;
                    }
                }
                onAccepted: secretField.forceActiveFocus()
                onTextEdited: root.inputActivity()
            }
            // Real Error Message Badge
            Rectangle {
                Layout.fillWidth: true
                border.color: GreeterTheme.withAlpha(GreeterTheme.error, 0.45)
                border.width: 1
                color: GreeterTheme.withAlpha(GreeterTheme.error, 0.16)
                implicitHeight: errorContent.implicitHeight + 20
                radius: 12
                visible: root.isActualError

                RowLayout {
                    id: errorContent

                    anchors.left: parent.left
                    anchors.margins: 12
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8

                    Text {
                        color: GreeterTheme.error
                        font.family: "Symbols Nerd Font"
                        font.pixelSize: 14
                        text: "󰅚"
                    }
                    Text {
                        Layout.fillWidth: true
                        color: GreeterTheme.error
                        font.family: "Inter Variable"
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        text: GreeterSession.displayMessage
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}
