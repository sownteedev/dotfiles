pragma ComponentBehavior: Bound
import "../../../"
import "../../../components"
import "../../../service"
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ListView {
    id: root

    readonly property int changeCount: (diff?.added?.length ?? 0) + (diff?.changed?.length ?? 0) + (diff?.removed?.length ?? 0)
    required property real columnWidth
    readonly property var diff: UmbrielService.changes
    readonly property UmbrielUpdates updates: UmbrielService.updates

    bottomMargin: Md3.spacing.xl
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    currentIndex: -1
    model: updates.commits
    spacing: Md3.settings.rowGap

    ScrollBar.vertical: SlimScrollBar {
        accentColor: Config.md3.secondary
    }
    delegate: SettingsExpressiveTile {
        id: entry

        required property int index
        required property var modelData

        anchors.horizontalCenter: root.contentItem.horizontalCenter
        contentMarginVertical: 8
        firstInGroup: index === 0
        lastInGroup: index === root.count - 1
        width: root.columnWidth

        RowLayout {
            Layout.fillWidth: true
            spacing: Md3.spacing.md

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Md3.spacing.xxs

                Text {
                    Layout.fillWidth: true
                    color: Config.md3.on_surface
                    font.family: Config.fontName
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    text: entry.modelData.title
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                }
                Text {
                    Layout.fillWidth: true
                    color: Config.md3.on_surface_variant
                    elide: Text.ElideRight
                    font.family: Config.fontName
                    font.pixelSize: 13
                    text: entry.modelData.author + " · " + entry.modelData.date
                    textFormat: Text.PlainText
                }
            }
            SettingsActionButton {
                iconName: "external-link-symbolic"
                iconOnly: root.columnWidth < 480
                text: entry.modelData.sha.slice(0, 8)
                tooltipText: qsTr("Open commit %1 on GitHub").arg(text)

                onClicked: SettingsHubService.openFile("https://github.com/" + root.updates.repository + "/commit/" + entry.modelData.sha)
            }
        }
    }
    header: SettingsExpressiveGroup {
        anchors.horizontalCenter: root.contentItem.horizontalCenter
        showHeader: false
        width: root.columnWidth

        onHeightChanged: if (!root.moving && root.contentY < 0)
            Qt.callLater(root.positionViewAtBeginning)

        SettingsExpressiveTile {
            contentMarginHorizontal: Md3.settings.tileInset
            contentMarginVertical: Md3.spacing.md

            RowLayout {
                Layout.fillWidth: true
                spacing: Md3.spacing.sm

                Rectangle {
                    Layout.preferredHeight: 46
                    Layout.preferredWidth: 46
                    color: Config.alpha(Config.md3.primary, 0.14)
                    radius: Md3.shape.large

                    Md3Icon {
                        anchors.centerIn: parent
                        color: Config.md3.primary
                        name: "video-display-symbolic"
                        size: 26
                    }
                }
                SettingsLabelBlock {
                    Layout.fillWidth: true
                    emphasized: true
                    headline: "Umbriel"
                    headlineSize: 18
                    supportingText: UmbrielService.revision
                }
                SettingsActionButton {
                    dimWhenDisabled: false
                    enabled: !spinning && !UmbrielService.busy
                    iconName: "system-software-update-symbolic"
                    iconOnly: root.columnWidth < 560
                    objectName: "umbriel.checkUpdates"
                    primary: true
                    spinning: UmbrielService.checkingUpdates
                    text: qsTr("Check for updates")

                    onClicked: UmbrielService.checkUpdates()
                }
            }
        }
        SettingsExpressiveTile {
            contentMarginHorizontal: 0
            contentMarginVertical: 0
            contentSpacing: 0
            hovered: disclosure.hovered || disclosure.visualFocus
            interactive: true
            pressed: disclosure.down

            AbstractButton {
                id: disclosure

                Layout.fillWidth: true
                background: null
                checkable: true
                horizontalPadding: Md3.settings.tileInset
                hoverEnabled: true
                objectName: "umbriel.schemaDetails"
                text: qsTr("Schema details")
                verticalPadding: Md3.spacing.sm

                contentItem: RowLayout {
                    spacing: Md3.spacing.sm

                    Md3Icon {
                        Layout.preferredWidth: 46
                        color: Config.md3.on_surface_variant
                        name: "emblem-system-symbolic"
                        size: 22
                    }
                    SettingsLabelBlock {
                        Layout.fillWidth: true
                        headline: disclosure.text
                    }
                    Rectangle {
                        color: root.diff?.error ? Config.md3.error_container : Config.md3.secondary_container
                        implicitHeight: 26
                        implicitWidth: badge.implicitWidth + Md3.spacing.md
                        radius: Md3.shape.full
                        visible: root.changeCount > 0 || !!root.diff?.error

                        Text {
                            id: badge

                            anchors.centerIn: parent
                            color: root.diff?.error ? Config.md3.on_error_container : Config.md3.on_secondary_container
                            font.family: Config.fontName
                            font.pixelSize: Md3.typeScale.labelMedium.size
                            font.weight: Font.DemiBold
                            text: root.diff?.error ? qsTr("Unavailable") : root.changeCount === 1 ? qsTr("1 change") : qsTr("%1 changes").arg(root.changeCount)
                        }
                    }
                    Md3Icon {
                        color: Config.md3.on_surface_variant
                        name: "pan-down-symbolic"
                        rotation: disclosure.checked ? 180 : 0

                        Behavior on rotation {
                            Md3NumberAnimation {
                                role: "microSpatial"
                            }
                        }
                    }
                }

                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }
            }
            Item {
                Layout.fillWidth: true
                Layout.leftMargin: Md3.settings.rowInset
                Layout.rightMargin: Md3.settings.rowInset
                clip: true
                implicitHeight: disclosure.checked ? details.implicitHeight + Md3.spacing.md : 0
                visible: implicitHeight > 0

                Behavior on implicitHeight {
                    Md3NumberAnimation {
                        role: "transform"
                    }
                }

                ColumnLayout {
                    id: details

                    spacing: Md3.spacing.xs
                    width: parent.width

                    DetailRow {
                        label: qsTr("Schema")
                        value: qsTr("%1 controls · %2 entries").arg(UmbrielService.editablePaths.length).arg(UmbrielService.schemaCount)
                    }
                    DetailRow {
                        label: qsTr("Dotfiles")
                        value: UmbrielService.configPath
                    }
                    DetailRow {
                        label: qsTr("Overrides")
                        value: UmbrielService.overridesPath
                    }
                    Rectangle {
                        Layout.bottomMargin: Md3.spacing.xxs
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        Layout.topMargin: Md3.spacing.xxs
                        color: Config.alpha(Config.md3.outline_variant, 0.5)
                    }
                    DetailRow {
                        label: qsTr("Changes")
                        value: !root.diff ? qsTr("Baseline recorded") : root.diff.error || (root.changeCount ? qsTr("Since %1").arg(root.diff.from) : qsTr("No changes since %1").arg(root.diff.from))
                    }
                    DetailRow {
                        label: qsTr("Added")
                        value: root.diff?.added?.join("\n") ?? ""
                    }
                    DetailRow {
                        label: qsTr("Changed")
                        value: root.diff?.changed?.join("\n") ?? ""
                    }
                    DetailRow {
                        label: qsTr("Removed")
                        value: root.diff?.removed?.join("\n") ?? ""
                    }
                }
            }
        }
        SettingsExpressiveTile {
            contentMarginVertical: 8
            visible: !!root.updates.summary || !!root.updates.error

            RowLayout {
                Layout.fillWidth: true

                Text {
                    Layout.fillWidth: true
                    color: root.updates.error ? Config.md3.error : Config.md3.primary
                    font.family: Config.fontName
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    text: root.updates.error || root.updates.summary
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                }
                SettingsActionButton {
                    iconName: "external-link-symbolic"
                    iconOnly: root.columnWidth < 560
                    text: qsTr("Compare")
                    tooltipText: qsTr("View full comparison on GitHub")
                    visible: root.count > 0

                    onClicked: SettingsHubService.openFile("https://github.com/" + root.updates.comparePath)
                }
            }
        }
        Item {
            Layout.preferredHeight: Md3.spacing.sm
            visible: root.count > 0
        }
    }

    onModelChanged: Qt.callLater(positionViewAtBeginning)

    component DetailRow: RowLayout {
        id: detail

        required property string label
        required property string value

        Layout.fillWidth: true
        spacing: Md3.spacing.sm
        visible: value !== ""

        Text {
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 88
            color: Config.md3.on_surface_variant
            font.family: Config.fontName
            font.pixelSize: Md3.typeScale.bodyMedium.size
            text: detail.label
            wrapMode: Text.Wrap
        }
        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            color: Config.md3.on_surface
            font.family: Config.fontName
            font.pixelSize: Md3.typeScale.bodyMedium.size
            text: detail.value
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
        }
    }
}
