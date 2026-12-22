import "../../"
import "../../components"
import "../../service"
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    property string baselineState: ""
    readonly property bool headerActionEnabled: !SettingsHubService.busy
    readonly property string headerActionIcon: "document-save-symbolic"
    readonly property string headerActionText: SettingsHubService.busy ? qsTr("Saving…") : qsTr("Apply & save")
    readonly property bool headerActionVisible: true
    readonly property bool headerResetVisible: baselineState !== "" && JSON.stringify(currentState()) !== baselineState

    function currentState() {
        return {
            "launcherFuzzySearch": fuzzyToggle.checked,
            "launcherClipboardAutoPaste": autoPasteToggle.checked,
            "launcherMaxResults": maxResultsField.text.trim() === "" ? Config.launcherMaxResults : Number(maxResultsField.text),
            "launcherClipboardEnabled": clipboardToggle.checked,
            "launcherFilesEnabled": filesToggle.checked,
            "launcherCalculatorAngleMode": calculatorAngleChoice.value,
            "launcherCalculatorEnabled": calculatorToggle.checked,
            "launcherEmojiEnabled": emojiToggle.checked,
            "launcherGifEnabled": gifToggle.checked,
            "launcherStickerEnabled": stickerToggle.checked,
            "launcherClipboardPrefix": clipboardPrefixField.text,
            "launcherFilesPrefix": filesPrefixField.text,
            "launcherCalculatorPrefix": calculatorPrefixField.text,
            "launcherEmojiPrefix": emojiPrefixField.text,
            "launcherGifPrefix": gifPrefixField.text,
            "launcherStickerPrefix": stickerPrefixField.text
        };
    }
    function resetPage() {
        syncFields();
    }
    function syncFields() {
        var settings = SettingsHubService.quickshellSettings || ({});
        fuzzyToggle.checked = settings.launcherFuzzySearch ?? Config.launcherFuzzySearch;
        autoPasteToggle.checked = settings.launcherClipboardAutoPaste ?? Config.launcherClipboardAutoPaste;
        maxResultsField.text = String(settings.launcherMaxResults ?? Config.launcherMaxResults);
        clipboardToggle.checked = settings.launcherClipboardEnabled ?? Config.launcherClipboardEnabled;
        filesToggle.checked = settings.launcherFilesEnabled ?? Config.launcherFilesEnabled;
        calculatorAngleChoice.value = settings.launcherCalculatorAngleMode || Config.launcherCalculatorAngleMode;
        calculatorToggle.checked = settings.launcherCalculatorEnabled ?? Config.launcherCalculatorEnabled;
        emojiToggle.checked = settings.launcherEmojiEnabled ?? Config.launcherEmojiEnabled;
        gifToggle.checked = settings.launcherGifEnabled ?? Config.launcherGifEnabled;
        stickerToggle.checked = settings.launcherStickerEnabled ?? Config.launcherStickerEnabled;
        clipboardPrefixField.text = settings.launcherClipboardPrefix || Config.launcherClipboardPrefix;
        filesPrefixField.text = settings.launcherFilesPrefix || Config.launcherFilesPrefix;
        calculatorPrefixField.text = settings.launcherCalculatorPrefix || Config.launcherCalculatorPrefix;
        emojiPrefixField.text = settings.launcherEmojiPrefix || Config.launcherEmojiPrefix;
        gifPrefixField.text = settings.launcherGifPrefix || Config.launcherGifPrefix;
        stickerPrefixField.text = settings.launcherStickerPrefix || Config.launcherStickerPrefix;
        baselineState = JSON.stringify(currentState());
    }
    function triggerHeaderAction() {
        SettingsHubService.saveQuickshell(currentState());
    }

    Component.onCompleted: syncFields()

    Connections {
        function onQuickshellSettingsChanged() {
            root.syncFields();
        }

        target: SettingsHubService
    }
    SettingsPageContent {
        id: pageContent

        anchors.fill: parent

        SettingsExpressiveGroup {
            accentColor: Config.md3.primary
            iconName: "system-search-symbolic"
            note: qsTr("Search behavior shared by applications and every optional provider")
            title: qsTr("Search")

            SettingsControlRow {
                controlWidth: 160
                label: qsTr("Maximum results")
                note: qsTr("Allowed range: 5–50 results")

                SettingsTextField {
                    id: maxResultsField

                    Layout.fillWidth: true
                    fieldHeight: 42
                    label: qsTr("Maximum results")
                    placeholder: "20"
                    showLabel: false

                    inputItem.validator: IntValidator {
                        bottom: 5
                        top: 50
                    }
                }
            }
            SettingsToggleTile {
                id: fuzzyToggle

                label: qsTr("Fuzzy matching")
                note: qsTr("Match ordered characters when needed")
            }
            SettingsToggleTile {
                id: autoPasteToggle

                label: qsTr("Automatic clipboard paste")
                note: qsTr("Paste into the previously focused app")
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.secondary
            iconName: "view-grid-symbolic"
            note: qsTr("Applications remain the default provider and cannot be disabled")
            title: qsTr("Providers")

            SettingsToggleTile {
                id: clipboardToggle

                label: qsTr("Clipboard")
            }
            SettingsToggleTile {
                id: filesToggle

                label: qsTr("Files")
            }
            SettingsToggleTile {
                id: calculatorToggle

                label: qsTr("Calculator")
            }
            SettingsExpressiveTile {
                enabled: calculatorToggle.checked
                visible: calculatorToggle.checked

                SettingsChoiceRow {
                    id: calculatorAngleChoice

                    Layout.fillWidth: true
                    enabled: calculatorToggle.checked
                    label: qsTr("Trigonometry")
                    note: qsTr("Angle unit used by sin, cos, tan and inverse functions")
                    options: [
                        {
                            "label": "DEG",
                            "value": "deg"
                        },
                        {
                            "label": "RAD",
                            "value": "rad"
                        }
                    ]
                }
            }
            SettingsToggleTile {
                id: emojiToggle

                label: qsTr("Emoji & Unicode")
            }
            SettingsToggleTile {
                id: gifToggle

                label: qsTr("GIF Search")
                note: qsTr("Online results powered by KLIPY")
            }
            SettingsToggleTile {
                id: stickerToggle

                label: qsTr("Sticker Search")
                note: qsTr("Online results powered by KLIPY")
            }
        }
        SettingsExpressiveGroup {
            accentColor: Config.md3.tertiary
            iconName: "preferences-desktop-keyboard-shortcuts-symbolic"
            note: qsTr("Type the prefix followed by a space to activate a provider")
            title: qsTr("Prefixes")

            SettingsExpressiveTile {
                GridLayout {
                    Layout.fillWidth: true
                    columnSpacing: 12
                    columns: width >= 680 ? 3 : width >= 440 ? 2 : 1
                    rowSpacing: 12
                    uniformCellWidths: true

                    SettingsTextField {
                        id: clipboardPrefixField

                        Layout.fillWidth: true
                        inputItem.maximumLength: 3
                        label: qsTr("Clipboard")
                        placeholder: "c"
                    }
                    SettingsTextField {
                        id: filesPrefixField

                        Layout.fillWidth: true
                        inputItem.maximumLength: 3
                        label: qsTr("Files")
                        placeholder: "f"
                    }
                    SettingsTextField {
                        id: calculatorPrefixField

                        Layout.fillWidth: true
                        inputItem.maximumLength: 3
                        label: qsTr("Calculator")
                        placeholder: "="
                    }
                    SettingsTextField {
                        id: emojiPrefixField

                        Layout.fillWidth: true
                        inputItem.maximumLength: 3
                        label: qsTr("Emoji & Unicode")
                        placeholder: "e"
                    }
                    SettingsTextField {
                        id: gifPrefixField

                        Layout.fillWidth: true
                        inputItem.maximumLength: 3
                        label: qsTr("GIF Search")
                        placeholder: "g"
                    }
                    SettingsTextField {
                        id: stickerPrefixField

                        Layout.fillWidth: true
                        inputItem.maximumLength: 3
                        label: qsTr("Sticker Search")
                        placeholder: "s"
                    }
                }
            }
        }
    }
}
