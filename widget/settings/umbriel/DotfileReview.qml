pragma ComponentBehavior: Bound
import "../../../"
import "../../../components"
import "../../../service"
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

Popup {
    id: review

    required property bool canApply
    required property var paths
    property var selected: []
    readonly property string singlePath: review.paths.length === 1 ? review.paths[0] : ""

    function describe(path) {
        const state = UmbrielService.values[path];
        return state ? qsTr("%1 → %2\n%3").arg(displayValue(state.saved ?? state.base)).arg(displayValue(state.override)).arg(state.source) : "";
    }
    function displayValue(value) {
        if (typeof value === "boolean")
            return value ? qsTr("On") : qsTr("Off");
        return value == null ? qsTr("Automatic") : JSON.stringify(value);
    }
    function present() {
        if (!canApply || !paths.length)
            return;
        selected = paths.slice();
        open();
    }

    anchors.centerIn: parent
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    focus: true
    modal: true
    padding: 20
    width: Math.min(500, parent.width - 24)

    background: Rectangle {
        border.color: Config.appPopupOutline
        color: Config.appPopupSurface
        radius: Md3.shape.large
    }
    contentItem: ColumnLayout {
        spacing: 12

        SettingsLabelBlock {
            Layout.fillWidth: true
            emphasized: true
            headline: qsTr("Apply to Dotfiles?")
            supportingText: review.singlePath ? qsTr("Write this value and clear its override.") : qsTr("Write the selected values and clear their overrides.")
        }
        SettingsLabelBlock {
            Layout.fillWidth: true
            headline: review.singlePath
            supportingMaximumLineCount: 4
            supportingText: review.describe(review.singlePath)
            visible: review.singlePath !== ""
        }
        ListView {
            id: changesList

            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, Math.max(84, parent.height - 200))
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            model: review.visible && visible ? review.paths : []
            visible: review.singlePath === ""

            ScrollBar.vertical: SlimScrollBar {
                accentColor: Config.md3.secondary
            }
            delegate: SettingsToggleRow {
                required property string modelData

                checked: review.selected.includes(modelData)
                label: modelData
                note: review.describe(modelData)
                width: changesList.width

                onToggled: checked => review.selected = checked ? review.selected.concat([modelData]) : review.selected.filter(path => path !== modelData)
            }
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: 8

            SettingsActionButton {
                text: qsTr("Cancel")

                onClicked: review.close()
            }
            SettingsActionButton {
                enabled: review.canApply && review.selected.length > 0
                primary: true
                text: qsTr("Apply")

                onClicked: {
                    review.close();
                    UmbrielService.applyToDotfiles(review.selected);
                }
            }
        }
    }

    onPathsChanged: if (visible)
        close()
}
