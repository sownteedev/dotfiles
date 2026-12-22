pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking
import "../../../../" // for Config
import "../../../../service"
import "../../../../components"

Item {
    id: wifiPageRoot

    readonly property string activeBandwidth: WifiService.activeBandwidth
    readonly property string activeFreq: WifiService.activeFrequency
    readonly property string activeIp: WifiService.activeIp
    readonly property int activeSignal: WifiService.activeSignal
    readonly property string activeSsid: WifiService.activeSsid
    property string connectionError: ""

    // ── Existing state ──────────────────────────────────────────────────────
    readonly property string connectionName: WifiService.connectionName || qsTr("Disconnected")
    readonly property string connectionType: WifiService.connectionType
    property string expandedSsid: ""
    readonly property bool hasWifiDevice: WifiService.hasWifiDevice
    readonly property bool isScanning: expandedSsid === "" && WifiService.scanning

    function connectWithPassword(network, password) {
        wifiPageRoot.connectionError = "";
        WifiService.connectWithPassword(network, password);
    }
    function openSettings(ssid) {
        settingsPanel.openFor(ssid);
        WifiService.loadSettings(ssid);
    }
    function setPasswordTarget(ssid) {
        if (ssid !== "" && expandedSsid === "")
            availableListView.heldSsids = availableListView.model.values.slice();
        connectionError = "";
        expandedSsid = ssid;
    }
    function startScan() {
        WifiService.scan();
    }
    function updateServiceActivity() {
        const active = controlRightWindow.active && wifiPageRoot.visible;
        if (!active)
            setPasswordTarget("");
        WifiService.active = active;
    }

    anchors.fill: parent

    Component.onCompleted: updateServiceActivity()
    Component.onDestruction: {
        WifiService.active = false;
    }

    SettingsPageTransition {
        panelActive: controlRightWindow.active
        targetItem: wifiPageRoot
    }
    Connections {
        function onVisibleChanged() {
            wifiPageRoot.updateServiceActivity();
        }

        target: wifiPageRoot
    }
    Connections {
        function onActiveChanged() {
            wifiPageRoot.updateServiceActivity();
        }
        function onWifiEnabledChanged() {
            if (!controlRightWindow.wifiEnabled)
                wifiPageRoot.setPasswordTarget("");
        }

        target: controlRightWindow
    }
    Connections {
        function onStatsUpdated() {
            if (controlRightWindow.active && wifiPageRoot.visible && networkChart) {
                networkChart.requestPaint();
            }
        }

        target: SysStats
    }
    Connections {
        function onSettingsLoaded(ssid, settings) {
            settingsPanel.loadSettings(ssid, settings);
        }
        function onSettingsSaveFailed(ssid, message) {
            if (settingsPanel.networkSsid === ssid)
                settingsPanel.markSaveFailed(message);
        }
        function onSettingsSaveSucceeded(ssid) {
            if (settingsPanel.networkSsid === ssid)
                settingsPanel.markSaveSucceeded();
        }

        target: WifiService
    }

    // ══════════════════════════════════════════════════════════════════════
    //  ROOT – toggles between list view and settings panel
    // ══════════════════════════════════════════════════════════════════════
    Flickable {
        id: wifiPageFlick

        anchors.fill: parent
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        contentHeight: settingsPanel.opened ? height : Math.max(height, wifiListContent.implicitHeight)
        contentWidth: width
        flickableDirection: Flickable.VerticalFlick
        interactive: !settingsPanel.opened && !controlRightWindow.wifiQrPopupOpen && contentHeight > height
        maximumFlickVelocity: 1800

        // ── LIST VIEW ──────────────────────────────────────────────────────
        ColumnLayout {
            id: wifiListContent

            anchors.fill: parent
            spacing: 15
            visible: !settingsPanel.opened

            // 1. Current network card
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: currentNetworkLayout.implicitHeight + 36
                border.color: controlRightWindow.sectionCardBorderColor
                border.width: 1
                color: controlRightWindow.sectionCardColor
                radius: 12

                ColumnLayout {
                    id: currentNetworkLayout

                    anchors.left: parent.left
                    anchors.margins: 18
                    anchors.right: parent.right
                    anchors.top: parent.top
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        WifiSignalIcon {
                            color: !WifiService.connected ? Config.md3.on_surface_variant : Config.md3.primary
                            connected: WifiService.connected
                            connectivityIssue: WifiService.connectivityIssue
                            height: 26
                            signalStrength: WifiService.activeSignal
                            visible: WifiService.connectionType !== "ethernet"
                            width: 26
                        }
                        Md3Icon {
                            color: Config.md3.primary
                            name: WifiService.iconName
                            size: 26
                            visible: WifiService.connectionType === "ethernet"
                        }
                        Text {
                            Layout.fillWidth: true
                            color: Config.md3.on_surface
                            elide: Text.ElideRight
                            font.family: Config.fontName
                            font.letterSpacing: Md3.typeScale.titleMedium.letterSpacing
                            font.pixelSize: Md3.typeScale.titleMedium.size
                            font.weight: Font.DemiBold
                            lineHeight: Md3.typeScale.titleMedium.lineHeight
                            lineHeightMode: Text.FixedHeight
                            text: wifiPageRoot.connectionName
                        }
                        Rectangle {
                            color: reloadMouse.containsMouse ? Config.alpha(Config.md3.on_surface, 0.12) : "transparent"
                            enabled: wifiPageRoot.expandedSsid === ""
                            height: 35
                            opacity: enabled ? 1 : 0.4
                            radius: 15
                            visible: wifiPageRoot.hasWifiDevice
                            width: 35

                            AnimatedSpinner {
                                anchors.centerIn: parent
                                color: Config.md3.on_surface
                                height: 25
                                lineWidth: 2.5
                                running: wifiPageRoot.isScanning
                                width: 25
                            }
                            MouseArea {
                                id: reloadMouse

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                enabled: wifiPageRoot.hasWifiDevice
                                hoverEnabled: true

                                onClicked: {
                                    if (!wifiPageRoot.isScanning)
                                        startScan();
                                }
                            }
                        }
                    }
                    GridLayout {
                        Layout.fillWidth: true
                        columnSpacing: 15
                        columns: 2
                        rowSpacing: 10

                        Text {
                            color: Config.md3.on_surface_variant
                            font.family: Config.fontName
                            font.letterSpacing: Md3.typeScale.titleMedium.letterSpacing
                            font.pixelSize: Md3.typeScale.titleMedium.size
                            font.weight: Font.DemiBold
                            lineHeight: Md3.typeScale.titleMedium.lineHeight
                            lineHeightMode: Text.FixedHeight
                            renderType: Text.NativeRendering
                            text: "Frequency:"
                            visible: wifiPageRoot.connectionType !== "ethernet"
                        }
                        Text {
                            Layout.fillWidth: true
                            color: Config.md3.on_surface
                            font.family: Config.fontName
                            font.letterSpacing: Md3.typeScale.titleMedium.letterSpacing
                            font.pixelSize: Md3.typeScale.titleMedium.size
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignRight
                            lineHeight: Md3.typeScale.titleMedium.lineHeight
                            lineHeightMode: Text.FixedHeight
                            renderType: Text.NativeRendering
                            text: wifiPageRoot.activeFreq
                            visible: wifiPageRoot.connectionType !== "ethernet"
                        }
                        Text {
                            color: Config.md3.on_surface_variant
                            font.family: Config.fontName
                            font.letterSpacing: Md3.typeScale.titleMedium.letterSpacing
                            font.pixelSize: Md3.typeScale.titleMedium.size
                            font.weight: Font.DemiBold
                            lineHeight: Md3.typeScale.titleMedium.lineHeight
                            lineHeightMode: Text.FixedHeight
                            renderType: Text.NativeRendering
                            text: "Bandwidth:"
                            visible: wifiPageRoot.connectionType !== "ethernet"
                        }
                        Text {
                            Layout.fillWidth: true
                            color: Config.md3.on_surface
                            font.family: Config.fontName
                            font.letterSpacing: Md3.typeScale.titleMedium.letterSpacing
                            font.pixelSize: Md3.typeScale.titleMedium.size
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignRight
                            lineHeight: Md3.typeScale.titleMedium.lineHeight
                            lineHeightMode: Text.FixedHeight
                            renderType: Text.NativeRendering
                            text: wifiPageRoot.activeBandwidth
                            visible: wifiPageRoot.connectionType !== "ethernet"
                        }
                        Text {
                            color: Config.md3.on_surface_variant
                            font.family: Config.fontName
                            font.letterSpacing: Md3.typeScale.titleMedium.letterSpacing
                            font.pixelSize: Md3.typeScale.titleMedium.size
                            font.weight: Font.DemiBold
                            lineHeight: Md3.typeScale.titleMedium.lineHeight
                            lineHeightMode: Text.FixedHeight
                            renderType: Text.NativeRendering
                            text: "IP Address:"
                        }
                        Text {
                            Layout.fillWidth: true
                            color: Config.md3.on_surface
                            font.family: Config.fontName
                            font.letterSpacing: Md3.typeScale.titleMedium.letterSpacing
                            font.pixelSize: Md3.typeScale.titleMedium.size
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignRight
                            lineHeight: Md3.typeScale.titleMedium.lineHeight
                            lineHeightMode: Text.FixedHeight
                            renderType: Text.NativeRendering
                            text: wifiPageRoot.activeIp
                        }
                        StatChart {
                            id: networkChart

                            Layout.columnSpan: 2
                            Layout.fillWidth: true
                            Layout.preferredHeight: implicitHeight
                            chartHeight: 50
                            historyData: SysStats.rxHistory
                            historyData2: SysStats.txHistory
                            lineColor: Config.md3.primary
                            lineColor2: Config.md3.secondary
                            maxValue: SysStats.maxNetworkSpeed
                            modelFontSize: 15
                            modelText: "<font color='" + Config.md3.primary + "'>↓ " + SysStats.downloadSpeed + "</font>  <font color='" + Config.md3.on_surface_variant + "'>•</font>  <font color='" + Config.md3.secondary + "'>↑ " + SysStats.uploadSpeed + "</font>"
                            title: "Network"
                            titleFontSize: 15
                            valueText: ""
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 48
                        border.color: Config.alpha(WifiService.connectivityColor, 0.35)
                        border.width: 1
                        color: Config.alpha(WifiService.connectivityColor, 0.10)
                        radius: 12
                        visible: WifiService.connectivityIssue

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 8
                            spacing: 10

                            WifiSignalIcon {
                                color: WifiService.connectivityColor
                                connected: true
                                connectivityIssue: true
                                height: 21
                                signalStrength: WifiService.activeSignal
                                width: 21
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    Layout.fillWidth: true
                                    color: Config.md3.on_surface
                                    font.family: Config.fontName
                                    font.letterSpacing: Md3.typeScale.titleMedium.letterSpacing
                                    font.pixelSize: Md3.typeScale.titleMedium.size
                                    font.weight: Font.DemiBold
                                    lineHeight: Md3.typeScale.titleMedium.lineHeight
                                    lineHeightMode: Text.FixedHeight
                                    text: WifiService.connectivityText
                                }
                                Text {
                                    Layout.fillWidth: true
                                    color: Config.md3.on_surface_variant
                                    elide: Text.ElideRight
                                    font.family: Config.fontName
                                    font.letterSpacing: Md3.typeScale.bodyMedium.letterSpacing
                                    font.pixelSize: Md3.typeScale.bodyMedium.size
                                    font.weight: Md3.typeScale.bodyMedium.weight
                                    lineHeight: Md3.typeScale.bodyMedium.lineHeight
                                    lineHeightMode: Text.FixedHeight
                                    text: WifiService.captivePortal ? "Open the network login page" : "The network is connected but Internet access is restricted"
                                }
                            }
                            Rectangle {
                                Layout.preferredHeight: 34
                                Layout.preferredWidth: issueActionLabel.implicitWidth + 22
                                color: issueActionMouse.containsMouse ? Config.alpha(WifiService.connectivityColor, 0.28) : Config.alpha(WifiService.connectivityColor, 0.18)
                                radius: 10

                                Behavior on color {
                                    ColorAnimation {
                                        duration: Config.animationDuration(140)
                                    }
                                }

                                Text {
                                    id: issueActionLabel

                                    anchors.centerIn: parent
                                    color: Config.md3.on_surface
                                    font.family: Config.fontName
                                    font.letterSpacing: Md3.typeScale.labelLarge.letterSpacing
                                    font.pixelSize: Md3.typeScale.labelLarge.size
                                    font.weight: Md3.typeScale.labelLarge.weight
                                    lineHeight: Md3.typeScale.labelLarge.lineHeight
                                    lineHeightMode: Text.FixedHeight
                                    text: WifiService.captivePortal ? "Sign in" : "Check again"
                                }
                                MouseArea {
                                    id: issueActionMouse

                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    hoverEnabled: true

                                    onClicked: {
                                        if (WifiService.captivePortal)
                                            WifiService.openCaptivePortal();
                                        else
                                            WifiService.recheckConnectivity();
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 2. Section title
            Text {
                color: Config.md3.on_surface
                font.family: Config.fontName
                font.letterSpacing: Md3.typeScale.titleMedium.letterSpacing
                font.pixelSize: Md3.typeScale.titleMedium.size
                font.weight: Font.DemiBold
                lineHeight: Md3.typeScale.titleMedium.lineHeight
                lineHeightMode: Text.FixedHeight
                text: qsTr("Available Wi-Fi networks")
                visible: wifiPageRoot.hasWifiDevice
            }

            // 3. Network list
            Item {
                Layout.fillHeight: true
                Layout.fillWidth: true
                Layout.preferredHeight: availableListView.contentHeight
                visible: wifiPageRoot.hasWifiDevice

                ListView {
                    id: availableListView

                    property var heldSsids: []
                    readonly property var networksBySsid: {
                        const networks = new Map();
                        for (const network of WifiService.networkValues)
                            networks.set(network.name, network);
                        return networks;
                    }

                    anchors.fill: parent
                    clip: true
                    interactive: false
                    spacing: 8

                    delegate: WifiNetworkRow {
                        id: networkRow

                        required property string modelData
                        readonly property var network: availableListView.networksBySsid.get(ssid) ?? null

                        available: network !== null
                        connected: network?.connected ?? false
                        connecting: network?.state === ConnectionState.Connecting
                        errorMessage: expanded ? wifiPageRoot.connectionError : ""
                        expanded: ssid === wifiPageRoot.expandedSsid
                        saved: network?.known ?? false
                        secured: network?.security !== WifiSecurityType.Open
                        signalStrength: Math.round((network?.signalStrength ?? 0) * 100)
                        ssid: modelData

                        onActivateRequested: {
                            WifiService.connectNetwork(network);
                        }
                        onClearErrorRequested: wifiPageRoot.connectionError = ""
                        onConnectRequested: password => {
                            wifiPageRoot.connectWithPassword(network, password);
                        }
                        onConnectedChanged: {
                            if (connected && expanded)
                                wifiPageRoot.setPasswordTarget("");
                        }
                        onExpansionToggleRequested: wifiPageRoot.setPasswordTarget(expanded ? "" : ssid)
                        onForgetRequested: {
                            WifiService.forgetNetwork(network);
                        }
                        onQrRequested: controlRightWindow.openWifiQrCode(network)
                        onSettingsRequested: wifiPageRoot.openSettings(ssid)

                        Connections {
                            function onConnectionFailed(reason) {
                                if (!networkRow.expanded)
                                    return;
                                wifiPageRoot.connectionError = reason === ConnectionFailReason.NoSecrets ? "Wrong password or missing credentials" : "Connection failed: " + ConnectionFailReason.toString(reason);
                            }

                            target: networkRow.network
                        }
                    }
                    model: ScriptModel {
                        values: wifiPageRoot.expandedSsid !== "" ? availableListView.heldSsids : Array.from(availableListView.networksBySsid.keys())
                    }
                } // ListView
            } // network list Item
        } // list ColumnLayout

        // (Password panel removed — password entry is now inline in the list)

        // ══════════════════════════════════════════════════════════════════
        //  SETTINGS PANEL
        // ══════════════════════════════════════════════════════════════════
        WifiSettingsPanel {
            id: settingsPanel

            anchors.fill: parent

            onApplyRequested: (ssid, settings) => WifiService.saveSettings(ssid, settings)
            onForgetRequested: ssid => WifiService.forgetNetwork(ssid)
        }
    } // root Flickable
} // wifiPageRoot
