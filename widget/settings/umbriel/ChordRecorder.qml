pragma ComponentBehavior: Bound
import "../../../components"
import QtQuick

FocusScope {
    id: root

    property string held: ""
    required property string modifier
    property bool recording: false

    signal recorded(string chord)

    function finish(chord) {
        held = "";
        recording = false;
        if (chord)
            recorded(chord);
    }
    function keyName(key) {
        if (key >= Qt.Key_F1 && key <= Qt.Key_F35)
            return "F" + (key - Qt.Key_F1 + 1);
        if (key >= Qt.Key_A && key <= Qt.Key_Z || key >= Qt.Key_0 && key <= Qt.Key_9)
            return String.fromCharCode(key);
        return ({
                [Qt.Key_Space]: "Space",
                [Qt.Key_Return]: "Return",
                [Qt.Key_Enter]: "KP_Enter",
                [Qt.Key_Escape]: "Escape",
                [Qt.Key_Tab]: "Tab",
                [Qt.Key_Backtab]: "Tab",
                [Qt.Key_Backspace]: "BackSpace",
                [Qt.Key_Left]: "Left",
                [Qt.Key_Right]: "Right",
                [Qt.Key_Up]: "Up",
                [Qt.Key_Down]: "Down",
                [Qt.Key_Home]: "Home",
                [Qt.Key_End]: "End",
                [Qt.Key_Insert]: "Insert",
                [Qt.Key_Delete]: "Delete",
                [Qt.Key_PageUp]: "Page_Up",
                [Qt.Key_PageDown]: "Page_Down",
                [Qt.Key_Print]: "Print",
                [Qt.Key_Period]: "period",
                [Qt.Key_Comma]: "comma",
                [Qt.Key_Slash]: "slash",
                [Qt.Key_Backslash]: "backslash",
                [Qt.Key_BracketLeft]: "bracketleft",
                [Qt.Key_BracketRight]: "bracketright",
                [Qt.Key_Semicolon]: "semicolon",
                [Qt.Key_QuoteLeft]: "grave",
                [Qt.Key_Apostrophe]: "apostrophe",
                [Qt.Key_Minus]: "minus",
                [Qt.Key_Equal]: "equal",
                [Qt.Key_VolumeUp]: "XF86AudioRaiseVolume",
                [Qt.Key_VolumeDown]: "XF86AudioLowerVolume",
                [Qt.Key_VolumeMute]: "XF86AudioMute",
                [Qt.Key_MediaPlay]: "XF86AudioPlay",
                [Qt.Key_MediaNext]: "XF86AudioNext",
                [Qt.Key_MediaPrevious]: "XF86AudioPrev"
            })[key] || "";
    }
    function modName(name) {
        return name.toLowerCase() === modifier.toLowerCase() ? "Mod" : name;
    }

    implicitHeight: button.implicitHeight
    implicitWidth: button.implicitWidth
    objectName: "umbriel.recorder"

    Keys.onPressed: event => {
        if (!recording)
            return;
        event.accepted = true;
        if (event.isAutoRepeat)
            return;
        const single = ({
                [Qt.Key_Meta]: "Super",
                [Qt.Key_Alt]: "Alt",
                [Qt.Key_Shift]: "Shift",
                [Qt.Key_Control]: "Ctrl"
            })[event.key];
        if (single) {
            held = modName(single);
            return;
        }
        held = "";
        if (event.key === Qt.Key_Escape && !event.modifiers) {
            finish("");
            return;
        }
        const key = keyName(event.key);
        if (!key)
            return;
        const keys = [];
        if (event.modifiers & Qt.MetaModifier)
            keys.push(modName("Super"));
        if (event.modifiers & Qt.ControlModifier)
            keys.push(modName("Ctrl"));
        if (event.modifiers & Qt.AltModifier)
            keys.push(modName("Alt"));
        if (event.modifiers & Qt.ShiftModifier)
            keys.push("Shift");
        finish(keys.concat(key).join("+"));
    }
    Keys.onReleased: event => {
        if (recording && held && !event.isAutoRepeat) {
            event.accepted = true;
            finish(held);
        }
    }
    Keys.onShortcutOverride: event => event.accepted = recording
    onActiveFocusChanged: if (!activeFocus)
        recording = false

    SettingsActionButton {
        id: button

        iconName: "input-keyboard-symbolic"
        primary: root.recording
        text: root.recording ? qsTr("Press keys…") : qsTr("Record")

        onClicked: {
            root.held = "";
            root.recording = !root.recording;
            if (root.recording)
                capture.forceActiveFocus();
        }
    }
    Item {
        id: capture
    }
}
