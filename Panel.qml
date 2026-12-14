import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Networking
import qs.Ui
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

Panel {
  id: root
  moduleName: "community.network"
  ipcTarget: "community.network"
  // manageIpc: false so this panel can own the single ShellIpc handler the
  // target permits — needed for the toggleNetwork and compat methods below.
  manageIpc: false

  // Null-safe theme helpers so Panel renders without TypeErrors when instantiated
  // outside a Bar host (e.g. headless harness / dynamic inspection).
  readonly property color panelForeground: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property string panelFontFamily: root.bar ? root.bar.fontFamily : Style.font.family
  readonly property color panelUrgent: root.bar ? root.bar.urgent : Commons.Color.urgent

  // Centralized close so callers can't forget to drop the passphrase prompt.
  function close() {
    root.controller.hide()
    cancelPasswordPrompt()
    if (hotspotEditing) cancelHotspotEdit()
  }

  function cancelPasswordPrompt() {
    passwordSsid = ""
    passwordText = ""
    identityText = ""
    domainText = ""
  }

  // Live connection details from `ip` / /sys / iw.
  property var info: ({})  // { iface, type, ip, prefix, gateway, speed, duplex, ssid, signal, freq, bitrate, rx_bytes, tx_bytes, router_ping_ms, internet_ping_ms }

  // Throughput tracking. Rates are computed as deltas between successive
  // `omarchy-network-status --verbose` samples (~1.5s apart via detailsPoll).
  // We hold "prev" alongside a timestamp so the first sample after open or
  // after an interface switch doesn't manufacture a spike.
  property real prevRxBytes: 0
  property real prevTxBytes: 0
  property real prevSampleTime: 0
  property string prevIface: ""
  property real downloadRate: 0  // bytes/sec
  property real uploadRate: 0    // bytes/sec
  property string pingIface: ""
  property var routerPingSamples: []
  property var internetPingSamples: []
  property real routerPingLatency: -1
  property real internetPingLatency: -1
  property int internetPingPacketLoss: 0
  readonly property int pingHistoryWindow: 24
  readonly property int pingAverageWindow: 5
  readonly property bool hasInternetPing: internetPingSamples.length > 0
  // Every stat row stays mounted whether or not there is data behind it, so a
  // sample arriving late never reflows the grid. This says whether the numbers
  // are real yet or the row should read "--".
  readonly property bool hasTransferStats: info.rx_bytes !== undefined
  property int connectionPhraseIndex: 0
  readonly property var connectionPhrases: [
    "Wiring bits",
    "Handling packets",
    "Sorting frames",
    "Hauling bytes",
    "Routing crumbs",
    "Counting collisions",
    "Bending light",
  ]
  readonly property string connectionPhrase: connectionPhrases[connectionPhraseIndex % connectionPhrases.length]
  readonly property bool networkManagerAvailable: Networking.backend === NetworkBackendType.NetworkManager
  readonly property var networkDevices: Networking.devices ? Networking.devices.values : []
  readonly property var wifiDevice: findDevice(DeviceType.Wifi)
  readonly property var wifiNetworkObjects: wifiDevice && wifiDevice.networks ? wifiDevice.networks.values : []
  readonly property var connectedWifiNetwork: findConnectedWifiNetwork()
  property var wifiNetworks: []
  property bool scanning: false
  property bool wifiStationAvailable: false
  property string dnsProvider: ""
  property string pendingDnsProvider: ""
  // Wi-Fi band state from `omarchy-network-band`. `bandCurrent` is the band
  // the radio is actually on; `bandSelected` is the pinned choice ("auto" when
  // nothing is pinned), and the two differ whenever Auto is in effect.
  property string bandCurrent: ""
  property string bandSelected: "auto"
  property var bandAvailable: []
  property string pendingBand: ""

  // Per-row in-flight state. `actionSsid` flips on for the row whose action
  // is currently running so it can render "Connecting…" / "Disconnecting…" /
  // "Forgetting…". `passwordSsid` is the row currently expanded into
  // password-entry mode; we keep it open across refresh cycles so a slow scan
  // doesn't collapse the input the user is typing into. Rows must gate
  // comparisons on the matching `*Kind`/`*Reason` being non-empty so a
  // hidden-SSID row (ssid == "") doesn't collide with the "" defaults.
  property string actionSsid: ""
  property string actionKind: ""  // "connect" | "disconnect" | "forget"
  property string failureSsid: ""
  property string failureReason: ""
  property string passwordSsid: ""
  property string passwordText: ""
  property string identityText: ""
  property string domainText: ""

  // Wired connection state
  property string wiredConnectionUuid: ""
  property string wiredConnectionName: "Wired connection 1"
  property string wiredDeviceName: ""
  property string wiredMethod: "auto"
  property string wiredSelectedMethod: "auto"
  property string wiredAddresses: ""
  property string wiredGateway: ""
  property string wiredDns: ""
  property string wiredSavedAddresses: ""
  property string wiredSavedGateway: ""
  property string wiredSavedDns: ""
  property bool wiredFormDirty: false
  property bool wiredBusy: false
  property string wiredStatusMsg: ""
  property bool wiredStatusIsError: false
  readonly property bool hasWired: true
  readonly property bool hasWiredHardware: wiredDeviceName !== "" || !!wiredDevice
  property bool wiredInputFocused: false
  property int wiredIndex: 0
  property int wiredRow: 0
  property int wiredActionIndex: 0

  // Hotspot state
  property bool hasHotspotSupport: true
  property string hotspotUuid: ""
  property string hotspotName: "Hotspot"
  property string hotspotSsid: "Omarchy-Hotspot"
  property string hotspotPassword: ""
  property bool hotspotInsecurePackage: false
  property string hotspotBand: "bg"
  property bool hotspotActive: false
  property string hotspotDevice: ""
  property int hotspotClients: 0
  property var hotspotClientList: []
  property bool hotspotIsRepeater: false
  property bool hotspotHasCreateAp: false
  property bool hotspotWifiConnected: false
  property string hotspotConnectedBand: ""
  property bool hotspotEthernetConnected: false
  property bool hotspotRepeaterCapable: false
  property bool hotspotBusy: false
  property bool hotspotPasswordVisible: false
  property bool hotspotEditing: false
  property string hotspotDraftSsid: ""
  property string hotspotDraftPassword: ""
  property string hotspotDraftBand: "bg"
  property string hotspotStatusMsg: ""
  property bool hotspotStatusIsError: false
  property bool hotspotInputFocused: false
  property int hotspotRow: 0
  property int hotspotActionIndex: 0
  property bool hotspotQrOpen: false
  property var hotspotQrRows: []
  property int hotspotQrSize: 0
  property bool hotspotQrLoading: false
  property string hotspotQrError: ""
  property bool hotspotExpectedStop: false
  property bool hotspotOverlayPasswordVisible: false
  property bool hotspotPasswordCopied: false
  readonly property bool hotspotQrShowingCode: hotspotQrSize > 0 && !hotspotQrLoading && hotspotQrError === ""

  // ConnectionFailReason values as a plain object, so Model.js helpers stay
  // pure JS and Node-testable.
  readonly property var connectionFailReasons: ({
    NoSecrets: ConnectionFailReason.NoSecrets,
    WifiAuthTimeout: ConnectionFailReason.WifiAuthTimeout,
    WifiNetworkLost: ConnectionFailReason.WifiNetworkLost,
    WifiClientDisconnected: ConnectionFailReason.WifiClientDisconnected,
    WifiClientFailed: ConnectionFailReason.WifiClientFailed
  })

  // True while any wifi action is mid-flight. Rows
  // disable themselves on this so clicks on the other rows don't silently
  // no-op against runNetworkAction's serialized guard.
  readonly property bool busy: actionKind !== ""

  // Index into `wifiNetworks` for keyboard navigation. -1 = no selection.
  property int selectedIndex: -1
  property bool wifiActionFocused: false
  property bool cursorActive: false

  // Keyboard focus zone for the panel. j/k crosses row boundaries:
  // header actions ⇄ DNS row ⇄ tabs ⇄ [band ⇄ Wi-Fi | hotspot | wired]
  property string focusSection: "dns"  // "header" | "dns" | "tabs" | "band" | "hotspot" | "wired" | "wifi"
  property int headerIndex: 0
  property string activeTab: "wifi"  // "wifi" | "hotspot" | "wired" (extensible for future VPN tab)
  property int tabCursorIndex: 0
  readonly property var visibleTabs: {
    var list = []
    if (wifiStationAvailable) list.push({ id: "wifi", label: "Wi-Fi" })
    if (hasHotspotSupport) list.push({ id: "hotspot", label: "Hotspot" })
    if (hasWired) list.push({ id: "wired", label: "Wired" })
    return list
  }
  readonly property bool canDisconnect: !!connectedWifiNetwork
  readonly property bool canShareWifi: (info.type === "wifi" && canShareNetwork(connectedWifiNetwork)) || root.hotspotActive
  // The hero switch is the Wi-Fi radio, so it only exists when there is a
  // radio to switch. On a wired box it would otherwise sit there reading
  // "off" beside a perfectly live Ethernet connection.
  readonly property bool canToggleWifi: networkManagerAvailable && wifiStationAvailable
  readonly property int qrHeaderIndex: canShareWifi ? 0 : -1
  readonly property int speedHeaderIndex: canRunSpeedTest ? (canShareWifi ? 1 : 0) : -1
  readonly property int hotspotHeaderIndex: hasHotspotSupport ? (canShareWifi ? 1 : 0) + (canRunSpeedTest ? 1 : 0) : -1
  readonly property int toggleHeaderIndex: canToggleWifi ? (canShareWifi ? 1 : 0) + (canRunSpeedTest ? 1 : 0) + (hasHotspotSupport ? 1 : 0) : -1
  readonly property int headerActionCount: (canShareWifi ? 1 : 0) + (canRunSpeedTest ? 1 : 0) + (hasHotspotSupport ? 1 : 0) + (canToggleWifi ? 1 : 0)
  readonly property bool qrHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === qrHeaderIndex
  readonly property bool speedHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === speedHeaderIndex
  readonly property bool hotspotHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === hotspotHeaderIndex
  readonly property bool toggleHeaderHasCursor: cursorActive && focusSection === "header" && headerIndex === toggleHeaderIndex
  readonly property string toggleHint: Networking.wifiEnabled ? "Turn Wi-Fi off" : "Turn Wi-Fi on"
  readonly property var dnsProviders: ["DHCP", "Cloudflare", "Google", "Custom"]
  property int dnsIndex: 0
  // ["2.4", "5", ...], or empty when there is nothing to choose between.
  // Wi-Fi only: on Ethernet the band of a secondary radio is not what the
  // panel is describing.
  // `bandBusy` keeps the section mounted across the reconnect a band change
  // causes: `kind` stops being "wifi" for a second or two in the middle of it,
  // and without this the whole segment would vanish and rebuild itself.
  // Worth showing when there is a real choice, or when a pin is in force even
  // though only one band answers right now -- otherwise the Automatic switch
  // vanishes and the pin becomes unclearable from the panel.
  readonly property bool canSelectBand: (kind === "wifi" || bandBusy)
    && (bandAvailable.length > 1 || bandPinned)
  // While a change is in flight, show the state that was asked for rather than
  // the one still in force, so the row answers the click immediately instead of
  // after the reconnect. actionProc puts it back if the change failed.
  readonly property string bandEffective: pendingBand !== "" ? pendingBand : bandSelected
  readonly property bool bandPinned: bandEffective !== "auto"
  // Under Automatic there is nothing to pick, so the pills collapse away and
  // the header states the live band instead.
  readonly property bool bandPillsVisible: canSelectBand && bandPinned
  readonly property string bandSectionTitle: Model.bandSectionTitle(bandEffective, bandCurrent)
  readonly property bool bandBusy: pendingBand !== ""
  // The speed test needs an interface to test, so its hero action only
  // appears once there is one.
  readonly property bool canRunSpeedTest: !!info.iface
  property int bandIndex: 0
  // The band section has up to two cursor rows: the Automatic switch on the
  // header line, then the pills. Same shape as wifiActionFocused.
  property bool bandAutoFocused: true

  onHeaderActionCountChanged: clampHeaderIndex()

  // Availability shifts as scans land, so the option list can shrink out from
  // under the cursor. Clamp the index and evacuate the section before it
  // disappears, or the panel is left highlighting nothing.
  onBandAvailableChanged: {
    if (bandIndex > bandAvailable.length - 1) bandIndex = Math.max(0, bandAvailable.length - 1)
  }

  onCanSelectBandChanged: {
    if (!canSelectBand && focusSection === "band") {
      focusSection = "dns"
      bandAutoFocused = true
    }
  }

  // Collapsing the pills out from under the cursor would leave it pointing at
  // nothing, so send it up to the switch that is still on screen.
  onBandPillsVisibleChanged: {
    if (!bandPillsVisible) bandAutoFocused = true
  }

  onHasHotspotSupportChanged: {
    if (!hasHotspotSupport && activeTab === "hotspot") {
      selectTab(visibleTabs.length > 0 ? visibleTabs[0].id : "wifi", false)
    }
  }

  onWifiStationAvailableChanged: {
    if (!wifiStationAvailable && activeTab === "wifi") {
      selectTab(visibleTabs.length > 0 ? visibleTabs[0].id : "wired", false)
    }
  }

  function activeTabIndex() {
    for (var i = 0; i < visibleTabs.length; i++) {
      if (visibleTabs[i].id === activeTab) return i
    }
    return 0
  }

  function selectTab(tabId, fromTabBar) {
    var target = visibleTabs.length > 0 ? visibleTabs[0].id : "wifi"
    var idx = 0
    for (var i = 0; i < visibleTabs.length; i++) {
      if (visibleTabs[i].id === tabId) {
        target = tabId
        idx = i
        break
      }
    }
    tabCursorIndex = idx
    if (activeTab === target) return
    cancelPasswordPrompt()
    if (hotspotEditing) cancelHotspotEdit()
    if (hotspotInputFocused || wiredInputFocused) {
      hotspotInputFocused = false
      wiredInputFocused = false
      var kc = panel.loadedContent
      if (root.opened && kc) kc.forceActiveFocus()
    }
    activeTab = target
    if (fromTabBar) {
      focusSection = "tabs"
    } else if (target === "hotspot") {
      focusSection = "hotspot"
      hotspotRow = 0
    } else if (target === "wired") {
      focusSection = "wired"
      wiredRow = 0
    } else {
      focusSection = (wifiStationAvailable && wifiNetworks.length > 0) ? "wifi" : "dns"
    }
  }

  function selectTabByDelta(delta) {
    if (visibleTabs.length === 0) return
    var next = Math.max(0, Math.min(visibleTabs.length - 1, activeTabIndex() + delta))
    selectTab(visibleTabs[next].id, true)
  }

  function clampHeaderIndex() {
    var max = Math.max(0, headerActionCount - 1)
    if (headerIndex > max) headerIndex = max
    if (headerIndex < 0) headerIndex = 0
  }

  function selectHeaderByDelta(delta) {
    headerIndex = Math.max(0, Math.min(headerActionCount - 1, headerIndex + delta))
  }

  function toggleNetwork() {
    if (!networkManagerAvailable) return
    Networking.wifiEnabled = !Networking.wifiEnabled
    Qt.callLater(function() { root.refresh(true) })
  }

  // Primary IPC handler coordinated across monitors by IpcRegistry via ShellIpc.
  ShellIpc {
    target: "community.network"

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function toggleNetwork() { root.toggleNetwork() }
    function showQr() { root.summonWifiQr(true) }
    function showHotspotQr() { root.summonHotspotQr() }
    function dismissHotspotQr() { root.dismissHotspotQr() }
    function speedTest() { root.summonSpeedTest() }
    function editHotspot() { root.open(); root.selectTab("hotspot", false); root.openHotspotEdit() }
    function toggleHotspot() { root.toggleHotspot() }
  }

  // Legacy omarchy.network IPC compatibility route coordinated via ShellIpc.
  ShellIpc {
    target: "omarchy.network"

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function toggleNetwork() { root.toggleNetwork() }
    // Compat routes for configs that summon the centered cards through the
    // network target; both cards are their own plugins now.
    function showQr() { root.summonWifiQr(true) }
    function showHotspotQr() { root.summonHotspotQr() }
    function dismissHotspotQr() { root.dismissHotspotQr() }
    function speedTest() { root.summonSpeedTest() }
    function editHotspot() { root.open(); root.selectTab("hotspot", false); root.openHotspotEdit() }
    function toggleHotspot() { root.toggleHotspot() }
  }

  function activateHeader() {
    if (headerIndex === qrHeaderIndex) {
      if (info.type === "wifi" && canShareNetwork(connectedWifiNetwork)) summonWifiQr()
      else if (root.hotspotActive) summonHotspotQr()
    }
    else if (headerIndex === speedHeaderIndex) summonSpeedTest()
    else if (headerIndex === hotspotHeaderIndex) toggleHotspot()
    else if (headerIndex === toggleHeaderIndex) toggleNetwork()
  }

  function selectHotspotByDelta(delta) {
    if (hotspotRow === 0) {
      return
    } else {
      hotspotActionIndex = Math.max(0, Math.min(1, hotspotActionIndex + delta))
    }
  }

  function activateHotspot() {
    if (hotspotRow === 0) {
      toggleHotspot()
    } else {
      if (hotspotEditing) {
        if (hotspotActionIndex === 0) saveHotspot()
        else cancelHotspotEdit()
      } else {
        if (hotspotActionIndex === 0) openHotspotEdit()
        else if (hotspotActive) summonHotspotQr()
        else if (!hotspotHasCreateAp) installLinuxWifiHotspot()
      }
    }
  }

  function setHeaderCursor(index) {
    cursorActive = true
    focusSection = "header"
    headerIndex = index
  }

  function selectDnsByDelta(delta) {
    dnsIndex = Math.max(0, Math.min(dnsProviders.length - 1, dnsIndex + delta))
  }

  function activateDns() {
    if (dnsIndex < 0 || dnsIndex >= dnsProviders.length) return
    setDns(dnsProviders[dnsIndex])
  }

  function selectWiredByDelta(delta) {
    if (!root.hasWiredHardware || wiredRow === 0) {
      return
    } else if (wiredRow === 1) {
      wiredIndex = Math.max(0, Math.min(1, wiredIndex + delta))
    } else {
      wiredActionIndex = Math.max(0, Math.min(1, wiredActionIndex + delta))
    }
  }

  function activateWired() {
    if (wiredRow === 0) {
      openNmtui()
      return
    }
    if (!root.hasWiredHardware) return
    if (wiredRow === 1) {
      if (wiredIndex === 0) {
        wiredSelectedMethod = "auto"
      } else if (wiredIndex === 1) {
        wiredSelectedMethod = "manual"
      }
    } else {
      if (wiredSelectedMethod === "auto") {
        applyWired("auto")
      } else if (wiredActionIndex === 0) {
        applyWired("manual")
      } else {
        resetWiredForm()
        wiredRow = 1
      }
    }
  }

  function selectBandByDelta(delta) {
    bandIndex = Math.max(0, Math.min(bandAvailable.length - 1, bandIndex + delta))
  }

  function activateBand() {
    if (bandAutoFocused) {
      toggleBandAuto()
      return
    }
    if (bandIndex < 0 || bandIndex >= bandAvailable.length) return
    setBand(bandAvailable[bandIndex])
  }

  // Switching Automatic off has to commit to something, so it pins whatever
  // band the radio already landed on -- the reading the pills are showing.
  function toggleBandAuto() {
    if (bandSelected !== "auto") {
      setBand("auto")
      return
    }
    if (bandCurrent === "") return
    setBand(bandCurrent)
  }

  // Park the cursor on the pinned band, so opening the panel highlights the
  // pill the user would expect. Under Automatic there are no pills, so the
  // cursor belongs on the switch.
  function syncBandIndex() {
    var idx = bandAvailable.indexOf(bandSelected)
    bandIndex = idx >= 0 ? idx : 0
    bandAutoFocused = !bandPillsVisible
  }

  function bandLabel(band) {
    return Model.bandLabel(band)
  }

  function bandTooltip(band) {
    return Model.bandTooltip(band)
  }

  // Single cursor model: exactly one highlighted spot across the whole
  // panel, located via `focusSection` + (`headerIndex` | `dnsIndex` |
  // `selectedIndex`). Mouse hover and keyboard nav both mutate this state
  // at the root; items never read containsMouse for visuals. See
  // CursorSurface for the shared chrome shared by rows and pills.
  readonly property color hoverFill: bar ? Style.hoverFillFor(bar.foreground, Commons.Color.accent) : "transparent"
  readonly property color selectedFill: bar ? Style.selectedFillFor(bar.foreground, Commons.Color.accent) : "transparent"

  // scannerEnabled lives on the shared WifiDevice, which has no reference
  // counting, and a bar widget is instantiated once per monitor. Tracking the
  // device this instance turned scanning on for keeps the release correct when
  // the panel closes, the device is replaced, or the widget is destroyed —
  // without a closed instance ever claiming the scanner.
  property var scannerDevice: null

  function setScannerEnabled(enabled) {
    if (root.hotspotActive) {
      if (scannerDevice) scannerDevice.scannerEnabled = false
      return
    }
    var nextDevice = opened ? wifiDevice : null

    if (scannerDevice && scannerDevice !== nextDevice)
      scannerDevice.scannerEnabled = false

    scannerDevice = nextDevice

    if (scannerDevice)
      scannerDevice.scannerEnabled = enabled
  }

  onHotspotActiveChanged: {
    if (hotspotActive) {
      setScannerEnabled(false)
    } else {
      root.dismissHotspotQr()
      if (opened) {
        setScannerEnabled(true)
      }
    }
  }

  Component.onDestruction: {
    if (scannerDevice) scannerDevice.scannerEnabled = false
  }

  // KeyboardPanel primes layer-shell focus whenever the panel opens. That's
  // what makes the SUPER+CTRL+W keybind land here with navigation ready.
  onOpenedChanged: {
    if (opened) {
      refresh(true)
      selectTab(wifiStationAvailable ? "wifi" : (visibleTabs.length > 0 ? visibleTabs[0].id : "wifi"), false)
      selectedIndex = wifiNetworks.length > 0 ? 0 : -1
      wifiActionFocused = false
      focusSection = (wifiStationAvailable && wifiNetworks.length > 0) ? "wifi" : "dns"
      var idx = dnsProviders.indexOf(dnsProvider)
      dnsIndex = idx >= 0 ? idx : 0
      syncBandIndex()
      cursorActive = false
    } else {
      hotspotInputFocused = false
      wiredInputFocused = false
      // Drop a restart armed by this open: without it a close/reopen inside
      // the 100ms window reuses the running timer and re-enables the scanner
      // almost immediately, undoing the deferral #6605 restored.
      scanRestart.stop()
      scanDone.stop()
      scanning = false
      // Reset throughput tracking so the next open doesn't compute a fake
      // rate from a sample taken minutes ago.
      prevSampleTime = 0
      downloadRate = 0
      uploadRate = 0
      pingIface = ""
      routerPingSamples = []
      internetPingSamples = []
      routerPingLatency = -1
      internetPingLatency = -1
      internetPingPacketLoss = 0
      setScannerEnabled(false)
      hotspotEditing = false
      hotspotDraftPassword = ""
      // The QR overlay outlives the panel and still needs it; dismissHotspotQr
      // clears it in that case.
      if (!hotspotQrOpen) {
        hotspotPassword = ""
        hotspotPasswordVisible = false
      }
      passwordSsid = ""
      passwordText = ""
      identityText = ""
      domainText = ""
    }
  }

  // When the passphrase prompt closes (Esc / Cancel / success) restore
  // focus to the keyCatcher so j/k/Enter resume working without a click.
  // The KeyboardPanel's focusTarget covers initial popup-open; this handles
  // the inline-editor case where focus was handed off to a child.
  onPasswordSsidChanged: {
    if (passwordSsid === "" && opened) {
      passwordText = ""
      identityText = ""
      domainText = ""
      Qt.callLater(function() {
        var kc = panel.loadedContent
        if (root.opened && kc) kc.forceActiveFocus()
      })
    }
  }

  // Keep selectedIndex valid as scans refresh the network list.
  // If the list empties (station gone, e.g. wifi off), bounce the cursor
  // back to the DNS row so the panel doesn't end up with no cursor at all.
  onWifiNetworksChanged: {
    if (wifiNetworks.length === 0) {
      selectedIndex = -1
      wifiActionFocused = false
      if (focusSection === "wifi") focusSection = "dns"
    } else if (passwordSsid !== "") {
      var passwordIndex = wifiIndexForSsid(passwordSsid)
      if (passwordIndex >= 0) {
        selectedIndex = passwordIndex
        focusSection = "wifi"
      }
    } else if (selectedIndex >= wifiNetworks.length) {
      selectedIndex = wifiNetworks.length - 1
    } else if (selectedIndex < 0 && opened) {
      selectedIndex = 0
    }

    if (selectedIndex < 0 || selectedIndex >= wifiNetworks.length || !canForgetNetwork(wifiNetworks[selectedIndex])) {
      wifiActionFocused = false
    }
  }

  onWifiDeviceChanged: {
    setScannerEnabled(true)
    syncWifiNetworks()
  }

  onWifiNetworkObjectsChanged: syncWifiNetworks()

  function selectByDelta(delta) {
    if (wifiNetworks.length === 0) { selectedIndex = -1; return }
    if (selectedIndex < 0) selectedIndex = delta > 0 ? 0 : wifiNetworks.length - 1
    else selectedIndex = Math.max(0, Math.min(wifiNetworks.length - 1, selectedIndex + delta))
    wifiActionFocused = false
  }

  function canForgetNetwork(net) {
    return Model.canForgetNetwork(net)
  }

  function canShareNetwork(net) {
    if (!net || !net.connected) return false
    return net.security !== WifiSecurityType.Wpa2Eap && net.security !== WifiSecurityType.WpaEap
  }

  function selectWifiActionByDelta(delta) {
    if (selectedIndex < 0 || selectedIndex >= wifiNetworks.length) return
    if (!canForgetNetwork(wifiNetworks[selectedIndex])) {
      wifiActionFocused = false
      return
    }
    if (delta > 0) wifiActionFocused = true
    else if (delta < 0) wifiActionFocused = false
  }

  // Enter/Space on the highlighted row. Mirrors row-click semantics:
  // connected → disconnect, credentials-required/unknown → prompt,
  // passwordless/known → connect.
  function activateSelected() {
    if (busy || selectedIndex < 0 || selectedIndex >= wifiNetworks.length) return
    var net = wifiNetworks[selectedIndex]
    if (!net) return
    if (wifiActionFocused && canForgetNetwork(net)) { forget(net); return }
    // Only act on a row that still resolves. disconnect() falls back to
    // connectedWifiNetwork when handed null, so a row left stale by scan churn
    // would otherwise tear down whatever is connected now instead.
    if (net.connected) { disconnectRow(net.ssid); return }
    if (requiresCredentials(net.security) && !net.known) { openPasswordPrompt(net.ssid); return }
    connectDirectly(net.ssid)
  }

  // Bar pill state, derived from the native NetworkManager service and active
  // route status so the icon accurately reflects connection changes and avoids
  // false ethernet identification when Wi-Fi is active.
  readonly property var wiredDevice: findDevice(DeviceType.Wired)
  readonly property bool isWifiConnected: !!(
    (connectedWifiNetwork && connectedWifiNetwork.connected) ||
    (wifiDevice && wifiDevice.connected) ||
    (info && info.type === "wifi")
  )
  readonly property bool isWiredConnected: !!(
    (wiredDevice && wiredDevice.connected) ||
    (info && info.type === "ethernet")
  )

  readonly property string kind: {
    if (isWifiConnected && !isWiredConnected) return "wifi"
    if (isWiredConnected && !isWifiConnected) return "ethernet"
    if (!isWifiConnected && !isWiredConnected) return "disconnected"

    // Both are connected: use the active default route from omarchy-network-status
    if (info && info.type === "wifi") return "wifi"
    if (info && info.type === "ethernet") return "ethernet"

    // Fallback when route info is not yet populated: wired is preferred
    return "ethernet"
  }

  readonly property int signalStrength: {
    if (connectedWifiNetwork && connectedWifiNetwork.signalStrength !== undefined && connectedWifiNetwork.signalStrength >= 0) {
      return Math.round(connectedWifiNetwork.signalStrength * 100)
    }
    if (info && info.signal !== undefined) {
      var s = parseInt(info.signal, 10)
      if (!isNaN(s) && s >= 0) return s
    }
    return -1
  }

  onIsWifiConnectedChanged: {
    if (!detailsProc.running) detailsProc.running = true
  }
  onIsWiredConnectedChanged: {
    if (!detailsProc.running) detailsProc.running = true
  }

  Process {
    id: clipboardProc
    property string textToCopy: ""
    property bool sensitive: false
    command: sensitive ? ["wl-copy", "--trim-newline", "--sensitive"] : ["wl-copy", "--trim-newline"]
    stdinEnabled: false
    onStarted: {
      write(textToCopy)
      textToCopy = ""
      stdinEnabled = false
    }
    onExited: {
      textToCopy = ""
      stdinEnabled = false
    }
  }

  // ---- Bounded clipboard paste -------------------------------------------------
  // Qt's own paste (Ctrl+V, Shift+Insert, middle-click) ends in QClipboard::text().
  // On Wayland that reads the clipboard owner's data in a loop on the GUI thread
  // whose 1 s poll deadline restarts after every chunk, with no total time limit
  // and no size cap, so a hostile owner can freeze the shell or exhaust its memory.
  // Every editable field routes paste here instead: a child process with a hard 1 s
  // limit and a 2 KiB cap. A failure (timeout, oversize, no text) pastes nothing.
  property Item pasteTarget: null
  property int pasteMaxChars: 128
  property bool pasteGotText: false
  property bool pasteGotExit: false
  property bool pasteExitOk: false
  property string pasteBuf: ""

  function isPasteKey(event) {
    return event.matches(StandardKey.Paste)
      || event.key === Qt.Key_Paste
      || (event.key === Qt.Key_V && (event.modifiers & Qt.ControlModifier))
      || (event.key === Qt.Key_Insert && (event.modifiers & Qt.ShiftModifier))
  }

  function boundedPaste(field, maxChars) {
    if (!field || pasteProc.running) return
    root.pasteTarget = field
    root.pasteMaxChars = maxChars > 0 ? maxChars : 128
    root.pasteGotText = false
    root.pasteGotExit = false
    root.pasteExitOk = false
    root.pasteBuf = ""
    pasteProc.running = true
  }

  function pasteMaybeFinish() {
    if (!root.pasteGotText || !root.pasteGotExit) return
    var ok = root.pasteExitOk
    var raw = root.pasteBuf
    var f = root.pasteTarget
    root.pasteGotText = false
    root.pasteGotExit = false
    root.pasteBuf = ""
    root.pasteTarget = null
    if (!ok || !f) return
    var t = String(raw || "").replace(/[\u0000-\u001f\u007f]/g, "")
    if (t === "") return
    // The fields are TextField-like but some are Ui wrappers, so feature-detect
    // instead of assuming the whole TextInput API is present.
    var cur = (typeof f.cursorPosition === "number") ? f.cursorPosition : String(f.text || "").length
    var selA = cur
    var selB = cur
    if (f.selectedText && typeof f.selectionStart === "number" && typeof f.selectionEnd === "number") {
      selA = Math.min(f.selectionStart, f.selectionEnd)
      selB = Math.max(f.selectionStart, f.selectionEnd)
    }
    var cur_text = String(f.text || "")
    var room = root.pasteMaxChars - (cur_text.length - (selB - selA))
    if (room <= 0) return
    var ins = t.slice(0, room)
    if (typeof f.remove === "function" && typeof f.insert === "function") {
      if (selB > selA) f.remove(selA, selB)
      f.insert(selA, ins)
    } else {
      f.text = cur_text.slice(0, selA) + ins + cur_text.slice(selB)
      if (typeof f.cursorPosition === "number") f.cursorPosition = selA + ins.length
    }
  }

  Process {
    id: pasteProc
    // pipefail: a timeout (124), an oversize clipboard (SIGPIPE) or a missing
    // wl-paste all fail the pipeline, and a failed paste inserts nothing.
    command: ["bash", "-c", "set -o pipefail; timeout 1 wl-paste --no-newline --type text/plain 2>/dev/null | head -c 2048"]
    stdout: StdioCollector {
      id: pasteStdout
      waitForEnd: true
      onStreamFinished: {
        root.pasteBuf = String(pasteStdout.text || "")
        root.pasteGotText = true
        root.pasteMaybeFinish()
      }
    }
    onExited: function(exitCode) {
      root.pasteExitOk = exitCode === 0
      root.pasteGotExit = true
      root.pasteMaybeFinish()
    }
  }

  function copyToClipboard(value, sensitive) {
    if (!value || clipboardProc.running) return
    clipboardProc.sensitive = !!sensitive
    clipboardProc.textToCopy = String(value)
    clipboardProc.stdinEnabled = true
    clipboardProc.running = true
  }

  readonly property string icon: Model.connectionIcon(kind, signalStrength)

  // The share card is its own panel plugin (omarchy.wifiqr) so a replacement
  // design can take it over; summon() routes to whichever implementation is
  // enabled. The panel's own button pins the interface it is showing. The
  // IPC route forces self-detection instead: details polling stops while the
  // panel is closed, so its cached interface can be stale.
  function summonWifiQr(forceDetect) {
    controller.hide()
    cancelPasswordPrompt()
    var payload = {}
    if (!forceDetect && info.type === "wifi" && info.iface) {
      payload.iface = info.iface
      if (info.ssid) payload.ssid = info.ssid
    }
    var jsonPayload = JSON.stringify(payload)
    if (root.bar && root.bar.shell && typeof root.bar.shell.summon === "function") {
      try {
        if (root.bar.shell.summon("omarchy.wifiqr", jsonPayload)) return
      } catch (e) {}
    }
    Quickshell.execDetached(["omarchy-shell", "shell", "summon", "omarchy.wifiqr", jsonPayload])
  }

  function refresh(scanWifi) {
    if (scanWifi === undefined) scanWifi = false
    if (!detailsProc.running) detailsProc.running = true
    if (!dnsProc.running) {
      dnsProc.command = ["omarchy-dns"]
      dnsProc.running = true
    }
    if (!bandProc.running && !root.hotspotActive) {
      bandProc.command = ["omarchy-network-band"]
      bandProc.running = true
    }
    root.refreshWired()
    root.refreshHotspot()
    // A closed panel has no nearby-network list to fill, and bare refresh()
    // reaches here from action completion, timeouts and construction.
    if (opened && wifiDevice && !root.hotspotActive) {
      if (scanWifi) {
        scanning = true
        scanDone.stop()
        setScannerEnabled(false)
        scanRestart.restart()
        if (!wifiRescanProc.running && Networking.wifiEnabled) {
          var devName = wifiDevice && wifiDevice.name ? String(wifiDevice.name) : ""
          wifiRescanProc.command = (devName !== "" && /^[A-Za-z0-9_.-]+$/.test(devName))
            ? ["nmcli", "device", "wifi", "rescan", "ifname", devName]
            : ["nmcli", "device", "wifi", "rescan"]
          wifiRescanProc.running = true
        }
      } else {
        setScannerEnabled(true)
      }
    }
    syncWifiNetworks()
  }

  function formatHeaderSpeed(mbps) {
    return Model.formatHeaderSpeed(mbps)
  }

  function formatHeaderFreq(mhz) {
    return Model.formatHeaderFreq(mhz)
  }

  function headerDetail() {
    return Model.headerDetail(info)
  }

  function updateDetails(raw) {
    var next = Model.parseKeyValue(raw)

    // A band change tears the link down and brings it back, and the status
    // command reports nothing at all while there is no route. Publishing that
    // would blank every stat and unmount the whole section mid-toggle, so the
    // last good sample stands until the reconnect settles. A real disconnect is
    // still reported, because nothing is in flight then.
    if (bandBusy && !next.iface) return

    info = next
    updateThroughput(next)
    updatePingLatency(next)
  }

  function updateThroughput(next) {
    var state = Model.throughputState({
      prevIface: prevIface,
      prevRxBytes: prevRxBytes,
      prevTxBytes: prevTxBytes,
      prevSampleTime: prevSampleTime,
      downloadRate: downloadRate,
      uploadRate: uploadRate
    }, next, Date.now() / 1000)

    prevIface = state.prevIface
    prevRxBytes = state.prevRxBytes
    prevTxBytes = state.prevTxBytes
    prevSampleTime = state.prevSampleTime
    downloadRate = state.downloadRate
    uploadRate = state.uploadRate
  }

  function updatePingLatency(next) {
    var state = Model.pingLatencyState({
      pingIface: pingIface,
      routerPingSamples: routerPingSamples,
      internetPingSamples: internetPingSamples
    }, next, pingHistoryWindow, pingAverageWindow)

    pingIface = state.pingIface
    routerPingSamples = state.routerPingSamples
    internetPingSamples = state.internetPingSamples
    routerPingLatency = state.routerPingLatency
    internetPingLatency = state.internetPingLatency
    internetPingPacketLoss = state.internetPingPacketLoss
  }

  function formatBytes(bytes) {
    return Model.formatBytes(bytes)
  }

  function formatRate(bytesPerSec) {
    return Model.formatRate(bytesPerSec)
  }

  function formatPingLatency(ms) {
    return Model.formatPingLatency(ms, hasInternetPing)
  }

  function formatPacketLoss(percent) {
    return Model.formatPacketLoss(percent, hasInternetPing)
  }

  function isPhysicalWired(device) {
    if (!device || !device.name) return false
    var name = String(device.name)
    // Filter out virtual, container, bridge, and tunnel interfaces
    if (name.startsWith("veth") || name.startsWith("docker") ||
        name.startsWith("br-") || name.startsWith("virbr") ||
        name.startsWith("dummy") || name.startsWith("lo") ||
        name.startsWith("tap") || name.startsWith("tun") ||
        name.startsWith("tailscale") || name.startsWith("wg") ||
        name.startsWith("zt")) {
      return false
    }
    // Not filtered on nmManaged: a NIC configured outside NetworkManager is
    // still a live wired link and must be detected as one.
    return name.startsWith("en") || name.startsWith("eth")
  }

  // Prefer a connected device: a machine can expose several NICs of the
  // same type (e.g. an idle onboard port alongside the active adapter),
  // and the first-enumerated one may be carrierless. Virtual ethernet
  // devices (veth, bridges, docker) are strictly filtered out for Wired.
  function findDevice(type) {
    var devices = networkDevices || []
    var fallback = null
    for (var i = 0; i < devices.length; i++) {
      var device = devices[i]
      if (!device || device.type !== type) continue
      if (type === DeviceType.Wired && !isPhysicalWired(device)) continue
      if (device.connected) return device
      if (!fallback) fallback = device
    }
    return fallback
  }

  function findConnectedWifiNetwork() {
    var networks = wifiNetworkObjects || []
    for (var i = 0; i < networks.length; i++) {
      if (networks[i] && networks[i].connected) return networks[i]
    }
    return null
  }

  function syncWifiNetworks() {
    var nets = []
    var networks = wifiNetworkObjects || []

    for (var i = 0; i < networks.length; i++) {
      var network = networks[i]
      if (!network) continue
      checkActionCompletion(network)
      var row = Model.wifiRow(network)
      if (row) nets.push(row)
    }
    wifiNetworks = Model.sortWifiRows(nets)
    wifiStationAvailable = !!wifiDevice
    if (!scanRestart.running && !scanDone.running && !wifiRescanProc.running) {
      scanning = false
    }
  }

  function wifiSectionTitle(index) {
    return Model.wifiSectionTitle(wifiNetworks, index)
  }

  function wifiIconFor(strength) {
    return Model.wifiIconFor(strength)
  }

  function updateDns(raw) {
    var value = String(raw || "").trim()
    dnsProvider = value || "DHCP"
  }

  function updateBand(raw) {
    var status = Model.parseBandStatus(raw)

    // Mid-reconnect there is no connected station, so the command reports
    // nothing. Publishing that would empty the option list and unmount the
    // section on every toggle -- same guard as updateDetails.
    if (bandBusy && status.available.length === 0) return

    bandCurrent = status.band
    bandSelected = status.selected
    bandAvailable = status.available
  }

  // Pinning a band reassociates, but the panel deliberately stays open: the
  // reconnect is the thing you want to watch, and the details rows above
  // report it as it happens.
  function setBand(band) {
    if (!band || actionProc.running) return

    root.pendingBand = band
    actionProc.command = ["omarchy-network-band", band]
    actionProc.running = true
  }

  // The speed test is its own panel plugin (omarchy.speedtest) so a
  // replacement design can take it over; summon() routes to whichever
  // implementation is enabled. The payload names the connection when this
  // panel knows it; the plugin looks it up itself otherwise.
  function summonSpeedTest() {
    controller.hide()
    cancelPasswordPrompt()
    var connection = ""
    if (info.type === "wifi") connection = info.ssid || "Wi-Fi"
    else if (info.type === "ethernet") connection = "Ethernet"
    var jsonPayload = connection ? JSON.stringify({ connection: connection }) : "{}"
    if (root.bar && root.bar.shell && typeof root.bar.shell.summon === "function") {
      try {
        if (root.bar.shell.summon("omarchy.speedtest", jsonPayload)) return
      } catch (e) {}
    }
    Quickshell.execDetached(["omarchy-shell", "shell", "summon", "omarchy.speedtest", jsonPayload])
  }

  function dnsCommand(provider) {
    var command = "omarchy-dns"
    if (provider) command += " " + Util.shellQuote(provider)
    return command
  }

  function setDns(provider) {
    if (!provider || actionProc.running) return

    if (provider === "Custom") {
      var cmd = root.dnsCommand(provider)
      if (root.bar && typeof root.bar.run === "function") {
        root.bar.run("omarchy-launch-floating-terminal-with-presentation " + Util.shellQuote(cmd))
      } else {
        Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", cmd])
      }
      root.close()
      return
    }

    root.pendingDnsProvider = provider
    actionProc.command = ["omarchy-dns", provider]
    actionProc.running = true
    root.close()
  }

  function updateWired(raw) {
    try {
      var data = JSON.parse(raw.trim())
      if (data && data.name) {
        root.wiredConnectionUuid = data.uuid || ""
        root.wiredConnectionName = data.name
        root.wiredDeviceName = data.device || ""
        root.wiredMethod = data.method || "auto"
        root.wiredSavedAddresses = data.addresses || ""
        root.wiredSavedGateway = data.gateway || ""
        root.wiredSavedDns = data.dns || ""
        if (!root.wiredFormDirty) {
          root.wiredAddresses = root.wiredSavedAddresses
          root.wiredGateway = root.wiredSavedGateway
          root.wiredDns = root.wiredSavedDns
          root.wiredSelectedMethod = root.wiredMethod
        }
      } else if (data) {
        root.wiredConnectionUuid = ""
        root.wiredDeviceName = ""
      }
    } catch (e) {}
  }

  function refreshWired() {
    if (!wiredProc.running) {
      wiredProc.command = ["timeout", "10s", "bash", "-c", Model.wiredQueryScript]
      wiredProc.running = true
    }
  }

  function isValidIpv4(ip) {
    if (!ip || typeof ip !== "string") return false
    var parts = ip.split(".")
    if (parts.length !== 4) return false
    for (var i = 0; i < 4; i++) {
      if (!/^\d+$/.test(parts[i])) return false
      var num = parseInt(parts[i], 10)
      if (num < 0 || num > 255 || (parts[i].length > 1 && parts[i][0] === "0")) return false
    }
    return true
  }

  function isValidIpv4Cidr(str) {
    if (!str || typeof str !== "string") return false
    var slashIdx = str.indexOf("/")
    if (slashIdx === -1) {
      return root.isValidIpv4(str)
    }
    var ip = str.substring(0, slashIdx)
    var prefix = str.substring(slashIdx + 1)
    if (!root.isValidIpv4(ip)) return false
    if (!/^\d+$/.test(prefix)) return false
    var p = parseInt(prefix, 10)
    return p >= 0 && p <= 32
  }

  function applyWired(method) {
    if (root.wiredBusy) return
    var targetMethod = method || root.wiredSelectedMethod
    if (targetMethod === "manual") {
      var addr = (root.wiredAddresses || "").trim()
      if (!addr) {
        root.wiredStatusMsg = "IP address is required for Static IP"
        root.wiredStatusIsError = true
        return
      }
      var addrs = addr.split(/[,\s]+/)
      for (var i = 0; i < addrs.length; i++) {
        if (!addrs[i]) continue
        if (!root.isValidIpv4Cidr(addrs[i])) {
          root.wiredStatusMsg = "Invalid IP address: " + addrs[i]
          root.wiredStatusIsError = true
          return
        }
      }
      var gw = (root.wiredGateway || "").trim()
      if (gw && !root.isValidIpv4(gw)) {
        root.wiredStatusMsg = "Invalid Gateway IP address: " + gw
        root.wiredStatusIsError = true
        return
      }
      var dns = (root.wiredDns || "").trim()
      if (dns) {
        var dnsList = dns.split(/[,\s]+/)
        for (var j = 0; j < dnsList.length; j++) {
          if (!dnsList[j]) continue
          if (!root.isValidIpv4(dnsList[j])) {
            root.wiredStatusMsg = "Invalid DNS IP address: " + dnsList[j]
            root.wiredStatusIsError = true
            return
          }
        }
      }
    }
    root.wiredBusy = true
    root.wiredStatusMsg = "Applying..."
    root.wiredStatusIsError = false
    wiredApplyProc.command = [
      "bash", "-c", Model.wiredApplyScript, "wired-apply",
      root.wiredConnectionName || "Wired connection 1",
      targetMethod,
      root.wiredAddresses,
      root.wiredGateway,
      root.wiredDns,
      root.wiredConnectionUuid || ""
    ]
    wiredApplyProc.running = true
    root.wiredFormDirty = false
  }

  function resetWiredForm() {
    root.wiredAddresses = root.wiredSavedAddresses
    root.wiredGateway = root.wiredSavedGateway
    root.wiredDns = root.wiredSavedDns
    root.wiredSelectedMethod = root.wiredMethod
    root.wiredFormDirty = false
    root.wiredStatusMsg = ""
    root.wiredStatusIsError = false
  }

  function openNmtui() {
    var con = root.wiredConnectionName || "Wired connection 1"
    if (typeof con === "string" && con.startsWith("-")) {
      con = "Wired connection 1"
    }
    if (root.bar && typeof root.bar.run === "function") {
      var launcher = con
        ? ("omarchy-launch-tui --app-id=TUI.float nmtui edit " + Util.shellQuote(con))
        : "omarchy-launch-tui --app-id=TUI.float nmtui"
      root.bar.run(launcher)
    } else {
      var args = ["omarchy-launch-tui", "--app-id=TUI.float", "nmtui"]
      if (con) {
        args.push("edit", con)
      }
      Quickshell.execDetached(args)
    }
    root.close()
  }

  function updateHotspot(raw) {
    try {
      var data = JSON.parse(raw.trim())
      if (data) {
        var keepSecret = root.opened || root.hotspotQrOpen
        root.hasHotspotSupport = !!data.hasAp
        root.hotspotInsecurePackage = !!data.insecureWihotspot
        root.hotspotUuid = data.uuid || ""
        root.hotspotName = data.name || "Hotspot"
        root.hotspotSsid = data.ssid || "Omarchy-Hotspot"
        root.hotspotPassword = keepSecret ? (data.password || "") : ""
        root.hotspotBand = data.band || "bg"
        root.hotspotActive = !!data.active
        root.hotspotDevice = data.device || ""
        root.hotspotClients = data.clients || 0
        root.hotspotClientList = Array.isArray(data.clientList) ? data.clientList : []
        root.hotspotIsRepeater = !!data.isRepeater
        root.hotspotHasCreateAp = !!data.hasCreateAp
        root.hotspotWifiConnected = !!data.wifiConnected
        root.hotspotEthernetConnected = !!data.ethernetConnected
        root.hotspotRepeaterCapable = !!data.repeaterCapable
        root.hotspotConnectedBand = data.connectedBand || ""
        if (data.active && root.hotspotStatusIsError) {
          root.hotspotStatusMsg = ""
          root.hotspotStatusIsError = false
        }
        if (!root.hotspotEditing) {
          root.hotspotDraftSsid = root.hotspotSsid
          root.hotspotDraftPassword = root.hotspotPassword
          if (!root.hotspotEthernetConnected && root.hotspotWifiConnected && root.hotspotConnectedBand) {
            root.hotspotDraftBand = root.hotspotConnectedBand
          } else {
            root.hotspotDraftBand = root.hotspotBand
          }
        } else if (!root.hotspotEthernetConnected && root.hotspotWifiConnected && root.hotspotConnectedBand) {
          root.hotspotDraftBand = root.hotspotConnectedBand
        }
      }
    } catch (e) {}
  }

  function refreshHotspot() {
    if (!hotspotProc.running) {
      hotspotProc.command = ["timeout", "10s", "bash", "-c", Model.hotspotQueryScript]
      hotspotProc.running = true
    }
  }

  function toggleHotspot() {
    if (root.hotspotBusy) return
    root.hotspotBusy = true
    root.hotspotStatusMsg = root.hotspotActive
      ? "Stopping hotspot..."
      : (!root.hotspotEthernetConnected && root.hotspotWifiConnected && root.hotspotHasCreateAp ? "Starting Wi-Fi repeater..." : "Starting hotspot...")
    root.hotspotStatusIsError = false
    hotspotApplyProc.secret = root.hotspotPassword || ""
    hotspotApplyProc.stdinEnabled = true
    var effectiveBand = (!root.hotspotEthernetConnected && root.hotspotWifiConnected && root.hotspotConnectedBand)
      ? root.hotspotConnectedBand
      : (root.hotspotBand || "bg")
    hotspotApplyProc.command = [
      "bash", "-c", Model.hotspotApplyScript, "hotspot-apply",
      "toggle",
      root.hotspotName || "Hotspot",
      root.hotspotSsid || "Omarchy-Hotspot",
      effectiveBand,
      root.hotspotUuid || ""
    ]
    hotspotApplyProc.running = true
  }

  function saveHotspot() {
    if (root.hotspotBusy) return
    var draftSsid = (root.hotspotDraftSsid || "").trim()
    if (!draftSsid) {
      root.hotspotStatusMsg = "SSID cannot be empty"
      root.hotspotStatusIsError = true
      return
    }
    if (draftSsid.length > 32) {
      root.hotspotStatusMsg = "SSID cannot exceed 32 characters"
      root.hotspotStatusIsError = true
      return
    }
    if (/[\r\n]/.test(draftSsid)) {
      root.hotspotStatusMsg = "SSID cannot contain line breaks"
      root.hotspotStatusIsError = true
      return
    }
    if (root.hotspotDraftPassword.length < 8) {
      root.hotspotStatusMsg = "Password must be at least 8 characters"
      root.hotspotStatusIsError = true
      return
    }
    if (root.hotspotDraftPassword.length > 63) {
      root.hotspotStatusMsg = "Password cannot exceed 63 characters"
      root.hotspotStatusIsError = true
      return
    }
    if (/[\r\n]/.test(root.hotspotDraftPassword)) {
      root.hotspotStatusMsg = "Password cannot contain line breaks"
      root.hotspotStatusIsError = true
      return
    }
    if (!/^[\x20-\x7E]+$/.test(root.hotspotDraftPassword)) {
      root.hotspotStatusMsg = "Password must contain only printable characters"
      root.hotspotStatusIsError = true
      return
    }
    root.hotspotBusy = true
    root.hotspotStatusMsg = "Saving..."
    root.hotspotStatusIsError = false
    var effectiveBand = (!root.hotspotEthernetConnected && root.hotspotWifiConnected && root.hotspotConnectedBand)
      ? root.hotspotConnectedBand
      : root.hotspotDraftBand
    hotspotApplyProc.secret = root.hotspotDraftPassword || root.hotspotPassword || ""
    hotspotApplyProc.stdinEnabled = true
    hotspotApplyProc.command = [
      "bash", "-c", Model.hotspotApplyScript, "hotspot-apply",
      "save",
      root.hotspotName || "Hotspot",
      draftSsid,
      effectiveBand,
      root.hotspotUuid || ""
    ]
    hotspotApplyProc.running = true
  }

  function openHotspotEdit() {
    root.hotspotDraftSsid = root.hotspotSsid
    root.hotspotDraftPassword = root.hotspotPassword
    if (!root.hotspotEthernetConnected && root.hotspotWifiConnected && root.hotspotConnectedBand) {
      root.hotspotDraftBand = root.hotspotConnectedBand
    } else {
      root.hotspotDraftBand = root.hotspotBand
    }
    root.hotspotEditing = true
    root.hotspotStatusMsg = ""
    root.hotspotStatusIsError = false
    root.hotspotRow = 1
    root.hotspotActionIndex = 0
  }

  function cancelHotspotEdit() {
    root.hotspotEditing = false
    root.hotspotDraftPassword = ""
    root.hotspotStatusMsg = ""
    root.hotspotStatusIsError = false
    root.hotspotRow = 0
    root.hotspotActionIndex = 0
  }

  function installLinuxWifiHotspot() {
    root.close()
    // Execute the standalone script file instead of passing an inline script
    // containing `${...}` / quotes through the terminal launcher chain.
    var scriptPath = decodeURIComponent(Qt.resolvedUrl("scripts/install-repeater.sh").toString().replace(/^file:\/\//, ""))
    var cmd = "bash " + Util.shellQuote(scriptPath)
    if (root.bar && typeof root.bar.run === "function") {
      var launcher = "omarchy-launch-floating-terminal-with-presentation " + Util.shellQuote(cmd)
      root.bar.run(launcher)
    } else {
      Quickshell.execDetached(["omarchy-launch-floating-terminal-with-presentation", cmd])
    }
  }

  function summonHotspotQr() {
    root.hotspotQrOpen = true
    root.close()
    root.hotspotExpectedStop = false
    root.hotspotOverlayPasswordVisible = false
    root.hotspotPasswordCopied = false
    if (root.hotspotPassword === "") {
      root.refreshHotspot()
    }
    root.generateHotspotQr()
    Qt.callLater(function() {
      if (root.hotspotQrOpen && hotspotKeyCatcher) {
        hotspotKeyCatcher.forceActiveFocus()
      }
    })
  }

  function dismissHotspotQr() {
    root.hotspotQrOpen = false
    root.hotspotQrLoading = false
    root.hotspotOverlayPasswordVisible = false
    root.hotspotPasswordCopied = false
    root.hotspotExpectedStop = true
    root.hotspotQrRows = []
    root.hotspotQrSize = 0
    if (hotspotQrProc.running) {
      hotspotQrProc.running = false
    }
    if (!root.opened) {
      root.hotspotPassword = ""
      root.hotspotPasswordVisible = false
    }
  }

  function generateHotspotQr() {
    if (hotspotQrProc.running) {
      root.hotspotExpectedStop = true
      hotspotQrProc.running = false
    }
    root.hotspotExpectedStop = false
    root.hotspotQrLoading = true
    root.hotspotQrError = ""
    root.hotspotQrSize = 0
    root.hotspotQrRows = []
    hotspotQrProc.secret = root.hotspotPassword || ""
    hotspotQrProc.stdinEnabled = true
    hotspotQrProc.command = [
      "bash", "-c", Model.hotspotQrScript, "hotspot-qr",
      root.hotspotSsid || "Omarchy-Hotspot",
      root.hotspotUuid || ""
    ]
    hotspotQrProc.running = true
  }

  function updateHotspotQr(text) {
    var parsed = Model.parseQrMatrix(text)
    root.hotspotQrRows = parsed.rows
    root.hotspotQrSize = parsed.size
    root.hotspotQrLoading = false
    if (root.hotspotQrSize > 0) {
      root.hotspotQrError = ""
    } else if (root.hotspotQrError === "") {
      root.hotspotQrError = "Could not generate Wi-Fi QR code"
    }
  }

  function copyHotspotPassword() {
    if (!root.hotspotPassword) return
    root.copyToClipboard(root.hotspotPassword, true)
    root.hotspotPasswordCopied = true
    hotspotCopiedTimer.restart()
  }

  function requiresCredentials(security) {
    return Model.requiresCredentials(security, WifiSecurityType.Open, WifiSecurityType.Owe)
  }

  function openPasswordPrompt(ssid) {
    if (passwordSsid !== ssid) {
      passwordText = ""
      identityText = ""
      domainText = ""
    }
    passwordSsid = ssid
  }

  function networkForSsid(ssid) {
    var networks = wifiNetworkObjects || []
    for (var i = 0; i < networks.length; i++) {
      if (networks[i] && networks[i].name === ssid) return networks[i]
    }
    return null
  }

  function wifiIndexForSsid(ssid) {
    for (var i = 0; i < wifiNetworks.length; i++) {
      if (wifiNetworks[i] && wifiNetworks[i].ssid === ssid) return i
    }
    return -1
  }

  function runNetworkAction(kind, network, callback) {
    if (actionKind !== "" || !network) return
    var ssid = network.name || ""
    actionSsid = ssid
    actionKind = kind
    failureSsid = ""
    failureReason = ""
    callback(network)
    // Safety net: if onExited never fires (process death, signal handler
    // throws, etc.), clear the busy state so the row doesn't get stuck on
    // "Connecting…" / "Disconnecting…" forever.
    actionTimeout.restart()
  }

  function clearNetworkAction() {
    actionTimeout.stop()
    if (actionKind === "connect") passwordSsid = ""
    failureSsid = ""
    failureReason = ""
    actionSsid = ""
    actionKind = ""
    refresh()
  }

  function failNetworkAction(network, reason) {
    if (!network || actionKind === "" || actionSsid !== (network.name || "")) return
    actionTimeout.stop()
    failureSsid = actionSsid
    failureReason = networkFailureReason(reason, requiresCredentials(network.security))
    actionSsid = ""
    actionKind = ""
    refresh()
  }

  function networkFailureReason(reason, needsCredentials) {
    return Model.networkFailureReason(reason, needsCredentials, connectionFailReasons)
  }

  function shouldRepromptPassphrase(reason, needsCredentials) {
    return Model.shouldRepromptPassphrase(reason, needsCredentials, connectionFailReasons)
  }

  function checkActionCompletion(network) {
    if (!network || actionKind === "" || actionSsid !== (network.name || "")) return
    if (actionKind === "connect" && network.connected) clearNetworkAction()
    else if (actionKind === "disconnect" && !network.connected && !network.stateChanging) clearNetworkAction()
    else if (actionKind === "forget" && !network.known && !network.stateChanging) clearNetworkAction()
  }

  function connectDirectly(ssid) {
    runNetworkAction("connect", networkForSsid(ssid), function(network) { network.connect() })
  }

  function connectWithPassphrase(ssid, passphrase) {
    runNetworkAction("connect", networkForSsid(ssid), function(network) { network.connectWithPsk(passphrase) })
  }

  function connectEnterprise(ssid, identity, passphrase, caCert, domain) {
    if (!ssid || /[\r\n]/.test(ssid)) return
    if (!identity || /[\r\n]/.test(identity)) return
    if (!passphrase || /[\r\n]/.test(passphrase)) return
    var ca = caCert || ""
    if (/[\r\n]/.test(ca)) return
    var dom = domain || ""
    if (/[\r\n]/.test(dom)) return
    // The expected RADIUS server name must always be pinned (a CA chain alone
    // accepts any host with a valid certificate for an unrelated domain).
    if (!Model.isValidServerDomain(dom)) return
    runNetworkAction("connect", networkForSsid(ssid), function(network) {
      enterpriseConnect.secret = passphrase + "\n" + identity
      enterpriseConnect.stdinEnabled = true
      enterpriseConnect.command = ["bash", "-c", Model.enterpriseConnectScript, "nmcli-eap", ssid, ca, dom]
      enterpriseConnect.running = true
      root.passwordText = ""
      root.identityText = ""
      root.domainText = ""
    })
  }

  // Creates and activates the 802.1X profile (see Model.enterpriseConnectScript).
  // The password goes over stdin, never argv.
  Process {
    id: enterpriseConnect
    property string secret: ""
    stdinEnabled: false
    onStarted: {
      if (stdinEnabled) {
        write(secret + "\n")
        secret = ""
        stdinEnabled = false
      }
    }
    onExited: function(exitCode) {
      secret = ""
      stdinEnabled = false
      if (exitCode !== 0) {
        root.failNetworkAction(root.networkForSsid(root.actionSsid), connectionFailReasons.WifiClientFailed)
      }
    }
  }

  function disconnect(network) {
    runNetworkAction("disconnect", network || connectedWifiNetwork, function(net) { net.disconnect() })
  }

  // Disconnect from a row's SSID. Rows are primitive snapshots that can outlive
  // their WifiNetwork, and disconnect()'s null fallback targets whatever is
  // connected now, so a stale row must do nothing rather than hit an unrelated
  // network. Callers that mean "drop the current connection" call disconnect().
  function disconnectRow(ssid) {
    var network = networkForSsid(ssid)
    if (network) disconnect(network)
  }

  function forget(net) {
    runNetworkAction("forget", net ? networkForSsid(net.ssid) : null, function(network) { network.forget() })
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Component.onCompleted: refresh()

  // Pulls everything we want about the active route's interface in one shot.
  Process {
    id: detailsProc
    command: ["omarchy-network-status", "--verbose"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateDetails(text)
    }
  }

  Timer {
    id: scanRestart
    interval: 100
    repeat: false
    onTriggered: {
      if (root.opened && root.wifiDevice && !root.hotspotActive) {
        root.setScannerEnabled(true)
        scanDone.start()
      }
    }
  }

  Timer {
    id: scanDone
    interval: 1500
    repeat: false
    onTriggered: root.syncWifiNetworks()
  }

  Process {
    id: wifiRescanProc
    onExited: function() {
      if (root.opened && root.wifiDevice && !root.hotspotActive) {
        root.setScannerEnabled(true)
      }
      root.syncWifiNetworks()
    }
  }

  Process {
    id: dnsProc
    command: ["omarchy-dns"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateDns(text)
    }
  }

  Process {
    id: bandProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateBand(text)
    }
  }

  // Slower than detailsPoll on purpose: this shells out to nmcli several times,
  // and band availability only moves when a scan turns up a new BSSID.
  Timer {
    id: bandPoll
    interval: 4000
    repeat: true
    running: root.opened && !root.hotspotActive
    onTriggered: {
      if (bandProc.running) return
      bandProc.command = ["omarchy-network-band"]
      bandProc.running = true
    }
  }

  // Action runner for DNS provider changes. Wi-Fi actions use the
  // Quickshell.Networking NetworkManager backend directly.
  Process {
    id: actionProc
    stdout: StdioCollector { id: actionStdout; waitForEnd: true }
    stderr: StdioCollector { id: actionStderr; waitForEnd: true }
    onExited: function(exitCode) {
      if (root.pendingDnsProvider !== "") {
        if (exitCode === 0) root.dnsProvider = root.pendingDnsProvider
        root.pendingDnsProvider = ""
      }
      if (root.pendingBand !== "") {
        // A refused or reverted pin leaves bandSelected alone, so the pills
        // keep showing what is actually in force rather than what was asked.
        if (exitCode === 0) root.bandSelected = root.pendingBand
        root.pendingBand = ""
        // The panel stayed open through the reconnect, so pull fresh state now
        // instead of leaving stale readings until the next poll tick.
        root.refresh()
      }
    }
  }

  Process {
    id: wiredProc
    command: ["timeout", "10s", "bash", "-c", Model.wiredQueryScript]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateWired(text)
    }
  }

  Process {
    id: wiredApplyProc
    stdout: StdioCollector {
      id: wiredApplyOut
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: wiredApplyErr
      waitForEnd: true
    }
    onExited: function(exitCode) {
      root.wiredBusy = false
      if (exitCode === 0) {
        root.wiredStatusMsg = "Applied"
        root.wiredStatusIsError = false
        root.refreshWired()
        root.refresh()
      } else {
        root.wiredStatusMsg = wiredApplyErr.text ? wiredApplyErr.text.trim() : "Failed to apply"
        root.wiredStatusIsError = true
      }
    }
  }

  Process {
    id: hotspotProc
    command: ["timeout", "10s", "bash", "-c", Model.hotspotQueryScript]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.updateHotspot(text)
    }
  }

  Process {
    id: hotspotApplyProc
    property string secret: ""
    stdinEnabled: false
    onStarted: {
      if (stdinEnabled) {
        write(secret + "\n")
        secret = ""
        stdinEnabled = false
      }
    }
    stdout: StdioCollector {
      id: hotspotApplyOut
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: hotspotApplyErr
      waitForEnd: true
    }
    onExited: function(exitCode) {
      secret = ""
      stdinEnabled = false
      root.hotspotBusy = false
      root.hotspotDraftPassword = ""
      if (exitCode === 0) {
        root.hotspotEditing = false
        root.hotspotStatusMsg = ""
        root.hotspotStatusIsError = false
        root.refreshHotspot()
        root.refresh()
      } else {
        root.hotspotStatusMsg = hotspotApplyErr.text ? hotspotApplyErr.text.trim() : "Failed to execute"
        root.hotspotStatusIsError = true
        if (root.opened && root.hasHotspotSupport) root.selectTab("hotspot", false)
        root.refreshHotspot()
      }
    }
  }


  Process {
    id: hotspotQrProc
    property string secret: ""
    stdinEnabled: false
    onStarted: {
      if (stdinEnabled) {
        write(secret + "\n")
        secret = ""
        stdinEnabled = false
      }
    }
    stdout: StdioCollector {
      id: qrStdout
      waitForEnd: true
      onStreamFinished: {
        if (!root.hotspotExpectedStop) {
          root.updateHotspotQr(qrStdout.text)
        }
      }
    }
    stderr: StdioCollector {
      id: qrStderr
      waitForEnd: true
      onStreamFinished: {
        if (!root.hotspotExpectedStop) {
          var err = String(qrStderr.text || "").trim()
          if (err !== "") root.hotspotQrError = err
        }
      }
    }
    onExited: function(exitCode) {
      secret = ""
      stdinEnabled = false
      root.hotspotQrLoading = false
      if (root.hotspotExpectedStop) return
      if (exitCode !== 0) {
        root.hotspotQrSize = 0
        root.hotspotQrRows = []
        if (root.hotspotQrError === "") {
          root.hotspotQrError = "Could not generate Wi-Fi QR code"
        }
      }
    }
  }

  Timer {
    id: hotspotCopiedTimer
    interval: 2000
    onTriggered: root.hotspotPasswordCopied = false
  }

  // Poll details while the panel is open so the IP/route header catches up
  // as soon as NetworkManager finishes activating a connection.
  Timer {
    id: detailsPoll
    interval: 2000
    repeat: true
    running: root.opened
    onTriggered: {
      if (!detailsProc.running) detailsProc.running = true
      if (!hotspotProc.running && !hotspotApplyProc.running) root.refreshHotspot()
    }
  }

  Timer {
    id: connectionPhraseTimer
    interval: 2800
    running: root.opened && (root.info.type === "ethernet" || (root.info.type === "wifi" && root.canDisconnect))
    repeat: true
    onTriggered: connectionPhraseSwap.restart()
  }

  SequentialAnimation {
    id: connectionPhraseSwap
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroMeta : null; property: "opacity"
      to: 0.0; duration: 180; easing.type: Easing.OutQuad
    }
    ScriptAction {
      script: root.connectionPhraseIndex = (root.connectionPhraseIndex + 1) % root.connectionPhrases.length
    }
    PropertyAnimation {
      target: panel.loadedContent ? panel.loadedContent.heroMeta : null; property: "opacity"
      to: 1.0; duration: 260; easing.type: Easing.InQuad
    }
  }

  Connections {
    target: root
    function onInfoChanged() {
      if (!(root.info.type === "ethernet" || (root.info.type === "wifi" && root.canDisconnect))) {
        connectionPhraseSwap.stop()
        if (panel.loadedContent && panel.loadedContent.heroMeta) panel.loadedContent.heroMeta.opacity = 1.0
      }
    }
  }

  Timer {
    id: actionTimeout
    // Must outlast NetworkManager's 25s supplicant timeout: a wrong saved
    // PSK fails with WifiAuthTimeout at ~25s, and that failure has to land
    // while the action is still tracked to show "Wrong password" and reopen
    // the passphrase prompt.
    interval: 30000
    repeat: false
    onTriggered: {
      if (!root.actionKind) return
      var reason
      if (root.actionKind === "connect") reason = "Timed out connecting"
      else if (root.actionKind === "disconnect") reason = "Timed out disconnecting"
      else reason = "Timed out forgetting"
      root.failureSsid = root.actionSsid
      root.failureReason = reason
      root.actionSsid = ""
      root.actionKind = ""
      root.refresh()
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.icon

    onPressed: function(b) {
      if (root.opened) root.close()
      // open() is enough: onOpenedChanged runs refresh(true), which defers the
      // PHY scan past the first frame. The bare refresh() that used to follow
      // took the no-scan branch and set scannerEnabled synchronously, undoing
      // that deferral and stalling the open on NetworkManager's AP flood.
      else root.open()
    }
  }

  // Keyboard-driven popup anchored to the bar widget icon. The shared
  // KeyboardPanel handles the layer-shell PanelWindow scaffolding
  // (focus priming on open, screen binding, anchored-to-icon positioning,
  // outside-click via an overlay MouseArea + Region mask that lets the bar
  // remain clickable, fade animation, popout coordination). What stays
  // here is the wifi-specific UI inside.
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(380))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    // Catches all unhandled keys for keyboard navigation. AfterItem priority
    // lets the passphrase TextField (a child via focus chain) get its keys
    // first; only events the focused subtree ignores bubble back here.
    content: PanelKeyCatcher {
      id: keyCatcher
      property alias heroMeta: heroMeta
      implicitHeight: column.implicitHeight
      anchors.fill: parent
      // Freeze the cursor model while the inline password prompt is open;
      // the TextField inside owns input until Esc/Enter/Cancel.
      blocked: root.passwordSsid !== "" || root.wiredInputFocused || root.hotspotInputFocused

      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) {
          root.cursorActive = true
          if (dy >= 0) return
        }
        if (dy !== 0) {
          // Vertical order is header ⇄ DNS ⇄ tabs ⇄ [band ⇄ wifi | hotspot | wired]
          if (root.focusSection === "header") {
            if (dy > 0) {
              root.focusSection = "dns"
            }
          } else if (root.focusSection === "dns") {
            if (dy < 0) {
              if (root.headerActionCount > 0) {
                root.focusSection = "header"
                root.headerIndex = 0
              }
            } else if (root.visibleTabs.length > 1) {
              root.focusSection = "tabs"
              root.tabCursorIndex = root.activeTabIndex()
            } else if (root.activeTab === "hotspot" && root.hasHotspotSupport) {
              root.focusSection = "hotspot"
              root.hotspotRow = 0
            } else if (root.activeTab === "wired" && root.hasWired) {
              root.focusSection = "wired"
              root.wiredRow = 0
            } else if (root.canSelectBand) {
              root.focusSection = "band"
              root.bandAutoFocused = true
            } else if (root.wifiStationAvailable && root.wifiNetworks.length > 0) {
              root.focusSection = "wifi"
              if (root.selectedIndex < 0) root.selectedIndex = 0
            }
          } else if (root.focusSection === "tabs") {
            if (dy < 0) {
              root.focusSection = "dns"
            } else if (root.activeTab === "hotspot" && root.hasHotspotSupport) {
              root.focusSection = "hotspot"
              root.hotspotRow = 0
            } else if (root.activeTab === "wired" && root.hasWired) {
              root.focusSection = "wired"
              root.wiredRow = 0
            } else if (root.canSelectBand) {
              root.focusSection = "band"
              root.bandAutoFocused = true
            } else if (root.wifiStationAvailable && root.wifiNetworks.length > 0) {
              root.focusSection = "wifi"
              if (root.selectedIndex < 0) root.selectedIndex = 0
            }
          } else if (root.focusSection === "band") {
            if (dy < 0) {
              if (!root.bandAutoFocused) {
                root.bandAutoFocused = true
              } else if (root.visibleTabs.length > 1) {
                root.focusSection = "tabs"
                root.tabCursorIndex = root.activeTabIndex()
              } else {
                root.focusSection = "dns"
              }
            } else if (root.bandAutoFocused && root.bandPillsVisible) {
              root.bandAutoFocused = false
            } else if (root.wifiStationAvailable && root.wifiNetworks.length > 0) {
              root.focusSection = "wifi"
              if (root.selectedIndex < 0) root.selectedIndex = 0
            }
          } else if (root.focusSection === "hotspot") {
            if (dy < 0) {
              if (root.hotspotRow === 1) {
                root.hotspotRow = 0
              } else if (root.visibleTabs.length > 1) {
                root.focusSection = "tabs"
                root.tabCursorIndex = root.activeTabIndex()
              } else {
                root.focusSection = "dns"
              }
            } else {
              if (root.hotspotRow === 0) {
                root.hotspotRow = 1
                root.hotspotActionIndex = 0
              }
            }
          } else if (root.focusSection === "wired") {
            if (!root.hasWiredHardware) {
              if (dy < 0) {
                if (root.visibleTabs.length > 1) {
                  root.focusSection = "tabs"
                  root.tabCursorIndex = root.activeTabIndex()
                } else {
                  root.focusSection = "dns"
                }
              }
              return
            }
            if (dy < 0) {
              if (root.wiredRow === 2) {
                if (root.wiredSelectedMethod === "manual" && typeof wiredDnsField !== "undefined" && manualFields.visible) {
                  wiredDnsField.forceActiveFocus()
                } else {
                  root.wiredRow = 1
                  root.wiredIndex = root.wiredSelectedMethod === "manual" ? 1 : 0
                }
              } else if (root.wiredRow === 1) {
                root.wiredRow = 0
              } else if (root.visibleTabs.length > 1) {
                root.focusSection = "tabs"
                root.tabCursorIndex = root.activeTabIndex()
              } else {
                root.focusSection = "dns"
              }
            } else {
              if (root.wiredRow === 0) {
                root.wiredRow = 1
                root.wiredIndex = root.wiredSelectedMethod === "manual" ? 1 : 0
              } else if (root.wiredRow === 1) {
                if (root.wiredSelectedMethod === "manual" && typeof wiredAddrField !== "undefined" && manualFields.visible) {
                  wiredAddrField.forceActiveFocus()
                } else if (root.wiredSelectedMethod === "auto" && root.wiredMethod !== "auto") {
                  root.wiredRow = 2
                  root.wiredActionIndex = 0
                }
              }
            }
          } else {  // wifi
            if (dy < 0 && root.selectedIndex <= 0) {
              root.wifiActionFocused = false
              if (root.canSelectBand) {
                root.focusSection = "band"
                root.bandAutoFocused = !root.bandPillsVisible
              } else if (root.visibleTabs.length > 1) {
                root.focusSection = "tabs"
                root.tabCursorIndex = root.activeTabIndex()
              } else {
                root.focusSection = "dns"
              }
            }
            else root.selectByDelta(dy)
          }
        }
        if (dx !== 0) {
          if (root.focusSection === "header") root.selectHeaderByDelta(dx)
          else if (root.focusSection === "tabs") root.selectTabByDelta(dx)
          else if (root.focusSection === "band") { if (!root.bandAutoFocused) root.selectBandByDelta(dx) }
          else if (root.focusSection === "hotspot") root.selectHotspotByDelta(dx)
          else if (root.focusSection === "wired") root.selectWiredByDelta(dx)
          else if (root.focusSection === "dns") root.selectDnsByDelta(dx)
          else if (root.focusSection === "wifi") root.selectWifiActionByDelta(dx)
        }
      }
      onActivateRequested: {
        if (root.cursorActive) {
          if (root.focusSection === "header") root.activateHeader()
          else if (root.focusSection === "tabs") {
            var tab = root.visibleTabs[root.tabCursorIndex]
            if (tab) root.selectTab(tab.id, true)
          }
          else if (root.focusSection === "band") root.activateBand()
          else if (root.focusSection === "hotspot") root.activateHotspot()
          else if (root.focusSection === "wired") root.activateWired()
          else if (root.focusSection === "dns") root.activateDns()
          else root.activateSelected()
        }
      }
      onCloseRequested: {
        root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (t === "r" || t === "R") root.refresh(true)
        else if (t === "w" || t === "W") root.toggleNetwork()
        else if (t === "n" || t === "N") root.openNmtui()
        else if (t === "h" || t === "H") root.toggleHotspot()
      }

    Column {
      id: column
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      spacing: Style.space(12)

      // ---------- Hero: network icon · SSID + state · actions ----------
      Item {
        width: parent.width
        implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight, heroActions.implicitHeight)

        // Status only — the switch owns toggling, mouse and keyboard alike.
        Text {
          id: heroIcon
          textFormat: Text.PlainText
          text: root.icon
          color: root.panelForeground
          font.family: root.panelFontFamily
          font.pixelSize: Style.font.display
          opacity: root.networkManagerAvailable ? 1.0 : 0.5
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
        }

        // Sharing belongs to the connected-network hero rather than the scan
        // result row. The radio switch remains beside it as the other hero action.
        RowLayout {
          id: heroActions
          spacing: Style.space(8)
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter

          Button {
            id: qrAction
            visible: root.canShareWifi
            iconText: "󰐲"
            tooltipText: (info.type === "wifi" && canShareNetwork(connectedWifiNetwork))
              ? "Show Wi-Fi QR code"
              : (root.hotspotIsRepeater ? "Show Repeater QR code" : "Show Hotspot QR code")
            foreground: root.panelForeground
            fontFamily: root.panelFontFamily
            iconSize: Style.font.subtitle * 1.5
            horizontalPadding: Style.space(5)
            verticalPadding: Style.space(2)
            hasCursor: root.qrHeaderHasCursor
            Layout.alignment: Qt.AlignVCenter
            onHovered: function(on) { if (on) root.setHeaderCursor(root.qrHeaderIndex) }
            onClicked: {
              if (info.type === "wifi" && canShareNetwork(connectedWifiNetwork)) {
                root.summonWifiQr()
              } else if (root.hotspotActive) {
                root.summonHotspotQr()
              }
            }
          }

          Button {
            id: speedAction
            visible: root.canRunSpeedTest
            iconText: "󰓅"
            tooltipText: "Run a speed test"
            foreground: root.panelForeground
            fontFamily: root.panelFontFamily
            iconSize: Style.font.subtitle * 1.5
            horizontalPadding: Style.space(5)
            verticalPadding: Style.space(2)
            hasCursor: root.speedHeaderHasCursor
            Layout.alignment: Qt.AlignVCenter
            onHovered: function(on) { if (on) root.setHeaderCursor(root.speedHeaderIndex) }
            onClicked: root.summonSpeedTest()
          }

          Button {
            id: hotspotAction
            visible: root.hasHotspotSupport
            iconText: root.hotspotActive && root.hotspotIsRepeater ? "󰤨" : "󱛇"
            tooltipText: root.hotspotActive
              ? ((root.hotspotIsRepeater ? "Repeater Active (" : "Hotspot Active (") + root.hotspotClients + " connected) - Click to Stop")
              : (root.hotspotEthernetConnected ? "Start Wi-Fi Hotspot (shares Ethernet)" : (root.hotspotWifiConnected && root.hotspotHasCreateAp ? "Start Wi-Fi Repeater" : "Start Wi-Fi Hotspot"))
            foreground: root.hotspotActive ? Commons.Color.accent : root.panelForeground
            fontFamily: root.panelFontFamily
            iconSize: Style.font.subtitle * 1.5
            horizontalPadding: Style.space(5)
            verticalPadding: Style.space(2)
            hasCursor: root.hotspotHeaderHasCursor
            Layout.alignment: Qt.AlignVCenter
            onHovered: function(on) { if (on) root.setHeaderCursor(root.hotspotHeaderIndex) }
            onClicked: root.toggleHotspot()
          }

          ToggleSwitch {
            id: powerSwitch
            visible: root.canToggleWifi
            checked: Networking.wifiEnabled
            hasCursor: root.toggleHeaderHasCursor
            foreground: root.panelForeground
            Layout.alignment: Qt.AlignVCenter
            onHovered: function(on) { if (on) root.setHeaderCursor(root.toggleHeaderIndex) }
            onToggled: root.toggleNetwork()

            PanelToolTip {
              visible: powerSwitch.containsMouse
              text: root.toggleHint
              fontFamily: root.panelFontFamily
            }
          }
        }

        Column {
          id: heroLabels
          anchors.left: heroIcon.right
          anchors.leftMargin: Style.space(14)
          anchors.right: parent.right
          anchors.rightMargin: heroActions.width > 0 ? heroActions.width + Style.space(12) : 0
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.space(2)

          // Link detail rides inline after the name — "Ethernet (2.5gbit)" —
          // rather than in a pill, which crowded the on/off switch.
          Text {
            id: heroSsid
            textFormat: Text.PlainText
            width: parent.width

            readonly property string title: {
              if (root.info.type === "wifi") return Model.displayText(root.info.ssid) || "Wi-Fi"
              if (root.info.type === "ethernet") return "Ethernet"
              return root.info.iface || (root.kind === "disconnected" ? "Disconnected" : "No connection")
            }
            readonly property string detail: root.headerDetail()

            text: heroSsid.detail !== "" ? heroSsid.title + " (" + heroSsid.detail + ")" : heroSsid.title
            color: root.panelForeground
            font.family: root.panelFontFamily
            font.pixelSize: Style.font.title
            font.bold: true
            elide: Text.ElideRight
          }

          Text {
            id: heroMeta
            textFormat: Text.PlainText
            width: parent.width
            text: {
              if (root.info.type === "wifi") {
                if (root.canDisconnect) return root.connectionPhrase.toUpperCase()
                if (root.kind === "disconnected") return "NOT CONNECTED"
                return ""
              }
              if (root.info.type === "ethernet") return root.connectionPhrase.toUpperCase()
              if (root.kind === "disconnected") return "NOT CONNECTED"
              return ""
            }
            visible: text !== ""
            color: Qt.darker(root.panelForeground, 1.4)
            font.family: root.panelFontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 1.2
            elide: Text.ElideRight
          }
        }

      }

      // Connection details: transfer metrics first, then IP/Gateway.
      Column {
        visible: !!root.info.iface
        width: parent.width
        spacing: Style.spacing.labelGap

        GridLayout {
          width: parent.width
          columns: 4
          columnSpacing: Style.space(20)
          rowSpacing: Style.spacing.labelGap

          // Always mounted: these two used to appear a beat after the panel
          // opened, once the first probe returned, shoving everything below
          // them down. They now hold their place and read "--" until there is
          // a sample.
          InfoLabel { text: "Ping" }
          DetailValue {
            text: root.formatPingLatency(root.internetPingLatency)
            color: root.internetPingPacketLoss > 0 ? root.panelUrgent : root.panelForeground
          }
          InfoLabel { text: "Packet Loss" }
          DetailValue {
            text: root.formatPacketLoss(root.internetPingPacketLoss)
            color: root.internetPingPacketLoss > 0 ? root.panelUrgent : root.panelForeground
          }

          InfoLabel { text: "Receiving" }
          DetailValue { text: root.hasTransferStats ? root.formatRate(root.downloadRate) : "--" }
          InfoLabel { text: "Sending" }
          DetailValue { text: root.hasTransferStats ? root.formatRate(root.uploadRate) : "--" }

          InfoLabel { text: "Downloaded" }
          DetailValue { text: root.hasTransferStats ? root.formatBytes(parseFloat(root.info.rx_bytes || "0")) : "--" }
          InfoLabel { text: "Uploaded" }
          DetailValue { text: root.hasTransferStats ? root.formatBytes(parseFloat(root.info.tx_bytes || "0")) : "--" }

          InfoLabel { text: "IP Address" }
          DetailValue {
            text: root.info.ip || "--"
            copyable: !!root.info.ip
            tooltipText: "Copy IP"
          }
          InfoLabel { text: "Gateway" }
          DetailValue {
            text: root.info.gateway || "--"
            copyable: !!root.info.gateway
            tooltipText: "Copy gateway"
          }
        }
      }

      // Common DNS provider selection (applies globally to both Wi-Fi and Wired).
      PanelSeparator {
        foreground: root.panelForeground
      }

      Column {
        width: parent.width
        spacing: Style.space(10)

        PanelSectionHeader {
          text: "DNS PROVIDER"
          foreground: root.panelForeground
          fontFamily: root.panelFontFamily
        }

        Row {
          id: dnsRow
          width: parent.width
          spacing: Style.space(6)

          readonly property int count: 4
          readonly property real cellWidth: (width - spacing * (count - 1)) / count

          DnsProviderPill {
            provider: "DHCP"
            index: 0
            tooltipText: "Use DNS from DHCP"
            width: dnsRow.cellWidth
            onClicked: root.setDns(provider)
          }

          DnsProviderPill {
            provider: "Cloudflare"
            index: 1
            tooltipText: "Set DNS to Cloudflare"
            width: dnsRow.cellWidth
            onClicked: root.setDns(provider)
          }

          DnsProviderPill {
            provider: "Google"
            index: 2
            tooltipText: "Set DNS to Google"
            width: dnsRow.cellWidth
            onClicked: root.setDns(provider)
          }

          DnsProviderPill {
            provider: "Custom"
            index: 3
            tooltipText: "Set custom DNS servers"
            width: dnsRow.cellWidth
            onClicked: root.setDns(provider)
          }
        }
      }

      // Section tabs (compact single-column organization; extensible for VPN)
      PanelSeparator {
        visible: root.visibleTabs.length > 1
        foreground: root.panelForeground
      }

      Row {
        id: tabBar
        visible: root.visibleTabs.length > 1
        width: parent.width
        spacing: Style.space(6)

        readonly property int count: Math.max(1, root.visibleTabs.length)
        readonly property real cellWidth: (width - spacing * (count - 1)) / count

        Repeater {
          model: root.visibleTabs

          delegate: Button {
            required property var modelData
            required property int index
            width: tabBar.cellWidth
            text: modelData.label
            fontSize: Style.font.bodySmall
            foreground: root.panelForeground
            fontFamily: root.panelFontFamily
            horizontalPadding: Style.space(6)
            verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
            bordered: true
            active: root.activeTab === modelData.id
            hasCursor: root.cursorActive && root.focusSection === "tabs" && root.tabCursorIndex === index
            onHovered: function(isHovered) {
              if (!isHovered) return
              root.cursorActive = true
              root.focusSection = "tabs"
              root.tabCursorIndex = index
            }
            onClicked: root.selectTab(modelData.id, true)
          }
        }
      }

      PanelSeparator {
        visible: root.visibleTabs.length > 0
        foreground: root.panelForeground
      }

      // Tab 1: Wi-Fi (Band and Wi-Fi networks)
      Column {
        id: wifiTabColumn
        visible: root.activeTab === "wifi" && root.wifiStationAvailable
        width: parent.width
        spacing: Style.space(12)

      // Wi-Fi band selection. Only on Wi-Fi, and only when the network answers
      // on more than one band -- a single-band AP has nothing to toggle.
      Column {
        visible: root.canSelectBand
        width: parent.width
        spacing: Style.space(10)

        // "Automatic" rides on the header line rather than under the pills: it
        // qualifies the whole row, and at header scale it reads as a modifier
        // instead of competing with the band choices for attention.
        Item {
          width: parent.width
          implicitHeight: Math.max(bandHeader.implicitHeight, bandAutoRow.implicitHeight)

          PanelSectionHeader {
            id: bandHeader
            text: root.bandSectionTitle
            foreground: root.panelForeground
            fontFamily: root.panelFontFamily
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Row {
            id: bandAutoRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            PanelSectionHeader {
              id: bandAutoLabel
              text: "AUTOMATIC"
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              anchors.verticalCenter: parent.verticalCenter
            }

            // Sized off the label rather than the theme's control height so it
            // reads as part of the header, and centred on the label's *glyphs*:
            // PanelSectionHeader carries topPadding to protect Nerd Font
            // overshoot, which pushes its text below its own box centre, so a
            // plain verticalCenter would sit the switch visibly high.
            ToggleSwitch {
              id: bandAutoSwitch
              trackHeight: Math.round(bandAutoLabel.font.pixelSize * 1.2)
              cursorPad: Style.space(3)
              anchors.verticalCenter: bandAutoLabel.verticalCenter
              anchors.verticalCenterOffset: Math.round(bandAutoLabel.topPadding / 2)
              checked: !root.bandPinned
              busy: root.bandBusy
              hasCursor: root.cursorActive && root.focusSection === "band" && root.bandAutoFocused
              foreground: root.panelForeground
              onToggled: root.toggleBandAuto()

              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "band"
                root.bandAutoFocused = true
              }

              PanelToolTip {
                visible: bandAutoSwitch.containsMouse
                text: root.bandPinned
                  ? "Let Wi-Fi pick the band"
                  : "Stay on " + root.bandLabel(root.bandCurrent)
                fontFamily: root.panelFontFamily
              }
            }
          }
        }

        // Collapsing container: the pills animate their height so toggling
        // Automatic slides the sections below into place instead of snapping.
        // `visible` only drops at a real zero, which keeps the row rendered for
        // the whole animation and takes it out of the Column's spacing once
        // it's actually gone.
        Item {
          id: bandPillsClip
          width: parent.width
          clip: true
          visible: height > 0
          height: root.bandPillsVisible ? bandRow.implicitHeight : 0
          opacity: root.bandPillsVisible ? 1 : 0

          Behavior on height {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
          }
          Behavior on opacity {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
          }

          Row {
            id: bandRow
            width: parent.width
            spacing: Style.space(6)

            readonly property int count: Math.max(1, root.bandAvailable.length)
            readonly property real cellWidth: (width - spacing * (count - 1)) / count

            // Wrapper takes modelData/index from the Repeater's delegate
            // context, which doesn't bind into nested `component` declarations,
            // and passes them down explicitly -- same shape as the network
            // list delegate.
            Repeater {
              model: root.bandAvailable

              delegate: Item {
                required property var modelData
                required property int index
                width: bandRow.cellWidth
                height: bandPill.implicitHeight

                BandPill {
                  id: bandPill
                  band: modelData
                  slot: index
                  width: parent.width
                }
              }
            }
          }
        }
      }

      // Wi-Fi networks (only if a Wi-Fi station is available).
      PanelSeparator {
        visible: root.canSelectBand && root.wifiStationAvailable
        foreground: root.panelForeground
      }

      Item {
        visible: root.wifiStationAvailable
        width: parent.width
        implicitHeight: Math.max(wifiListHeader.implicitHeight, wifiRefreshBtn.implicitHeight)

        PanelSectionHeader {
          id: wifiListHeader
          text: root.scanning ? "SCANNING WI-FI…" : "AVAILABLE NETWORKS"
          foreground: root.panelForeground
          fontFamily: root.panelFontFamily
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
        }

        Button {
          id: wifiRefreshBtn
          visible: Networking.wifiEnabled && !root.hotspotActive
          iconText: "󰑐"
          text: root.scanning ? "Scanning" : "Refresh"
          iconSpinning: root.scanning
          tooltipText: "Rescan Wi-Fi networks (R)"
          fontSize: Style.font.caption
          iconSize: Style.font.bodySmall
          foreground: root.panelForeground
          fontFamily: root.panelFontFamily
          bordered: true
          horizontalPadding: Style.space(6)
          verticalPadding: Style.space(2)
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          onClicked: root.refresh(true)
        }
      }

      // Scrollable network list — cap the height so a busy neighbourhood
      // doesn't push the popup off-screen. ListView (vs Repeater+Column)
      // gives us positionViewAtIndex for free, which is what keeps the
      // keyboard-selected row scrolled into view as j/k walk past the
      // visible window.
      ListView {
        id: networkList
        visible: root.wifiStationAvailable
        width: parent.width
        height: Math.min(contentHeight, Style.space(240))
        spacing: Style.space(4)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height

        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        model: root.wifiStationAvailable ? root.wifiNetworks : []
        currentIndex: root.selectedIndex
        onCurrentIndexChanged: if (currentIndex >= 0) positionViewAtIndex(currentIndex, ListView.Contain)

        // Wrapper takes the required props from ListView's delegate context
        // (which doesn't bind into nested `component` declarations like
        // NetworkRow) and passes them down explicitly.
        delegate: Item {
          required property var modelData
          required property int index
          readonly property string sectionTitle: root.wifiSectionTitle(index)
          width: ListView.view.width
          height: delegateColumn.implicitHeight

          Column {
            id: delegateColumn
            width: parent.width
            spacing: Style.space(4)

            PanelSectionHeader {
              visible: sectionTitle !== ""
              text: sectionTitle
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              height: visible ? implicitHeight : 0
            }

            NetworkRow {
              id: row
              width: parent.width
              net: modelData
              index: parent.parent.index
            }
          }
        }
      }
      }

      // Tab 2: Wi-Fi Hotspot / Repeater
      Column {
        id: hotspotSection
        visible: root.activeTab === "hotspot" && root.hasHotspotSupport
        width: parent.width
        spacing: Style.space(8)

        // Header line: Section title + Active/Inactive Badge + Toggle Switch
        Item {
          width: parent.width
          implicitHeight: Math.max(hotspotHeader.implicitHeight, hotspotToggleRow.implicitHeight)

          Row {
            id: hotspotTitleRow
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(8)

            PanelSectionHeader {
              id: hotspotHeader
              text: "WI-FI HOTSPOT"
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              anchors.verticalCenter: parent.verticalCenter
            }

            Rectangle {
              id: hotspotBadge
              anchors.verticalCenter: parent.verticalCenter
              radius: height / 2
              color: root.hotspotActive ? Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.2) : Qt.rgba(root.panelForeground.r, root.panelForeground.g, root.panelForeground.b, 0.08)
              border.color: root.hotspotActive ? Commons.Color.accent : "transparent"
              border.width: 1
              implicitWidth: hotspotBadgeText.implicitWidth + Style.space(12)
              implicitHeight: hotspotBadgeText.implicitHeight + Style.space(4)

              Text {
                textFormat: Text.PlainText
                id: hotspotBadgeText
                anchors.centerIn: parent
                text: root.hotspotActive
                  ? (root.hotspotClients > 0 ? "ACTIVE (" + root.hotspotClients + ")" : "ACTIVE")
                  : "INACTIVE"
                color: root.hotspotActive ? Commons.Color.accent : Qt.darker(root.panelForeground, 1.4)
                font.family: root.panelFontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }

            Rectangle {
              id: hotspotRepeaterBadge
              visible: root.hotspotActive && root.hotspotIsRepeater
              anchors.verticalCenter: parent.verticalCenter
              radius: height / 2
              color: Qt.rgba(Commons.Color.accent.r, Commons.Color.accent.g, Commons.Color.accent.b, 0.15)
              border.color: Commons.Color.accent
              border.width: 1
              implicitWidth: hotspotRepeaterBadgeText.implicitWidth + Style.space(10)
              implicitHeight: hotspotRepeaterBadgeText.implicitHeight + Style.space(4)

              Text {
                textFormat: Text.PlainText
                id: hotspotRepeaterBadgeText
                anchors.centerIn: parent
                text: "󰤨 REPEATER"
                color: Commons.Color.accent
                font.family: root.panelFontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }
            }
          }

          Row {
            id: hotspotToggleRow
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            ToggleSwitch {
              id: hotspotSwitch
              trackHeight: Math.round(hotspotHeader.font.pixelSize * 1.2)
              cursorPad: Style.space(3)
              anchors.verticalCenter: parent.verticalCenter
              checked: root.hotspotActive
              busy: root.hotspotBusy
              hasCursor: root.cursorActive && !root.hotspotInputFocused && root.focusSection === "hotspot" && root.hotspotRow === 0
              foreground: root.panelForeground
              onToggled: root.toggleHotspot()

              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "hotspot"
                root.hotspotRow = 0
              }

              PanelToolTip {
                visible: hotspotSwitch.containsMouse
                text: {
                  if (root.hotspotActive) return "Stop Wi-Fi Hotspot"
                  if (root.hotspotEthernetConnected) return "Start Wi-Fi Hotspot (shares Ethernet)"
                  if (root.hotspotWifiConnected && root.hotspotHasCreateAp) {
                    var bandName = root.hotspotConnectedBand === "a" ? "5 GHz" : (root.hotspotConnectedBand === "bg" ? "2.4 GHz" : "")
                    return root.hotspotRepeaterCapable
                      ? ("Start Wi-Fi Repeater (" + (bandName ? bandName + ", " : "") + "keep Wi-Fi connected)")
                      : "Cannot repeat restricted 5GHz channel"
                  }
                  return "Start Wi-Fi Hotspot"
                }
                fontFamily: root.panelFontFamily
              }
            }
          }
        }

        // Subtitle / capability hint
        Text {
          textFormat: Text.PlainText
          visible: root.hotspotStatusMsg === ""
          text: {
            if (root.hotspotActive) {
              return root.hotspotIsRepeater
                ? "󰤨 Repeating active Wi-Fi without disconnecting"
                : (root.hotspotEthernetConnected ? "󱛇 Sharing Ethernet connection via Wi-Fi hotspot" : "󱛇 Broadcasting standalone Wi-Fi hotspot")
            }
            if (root.hotspotEthernetConnected) {
              return "󱛇 Ethernet connected · Wi-Fi hotspot will share wired Internet"
            }
            if (root.hotspotWifiConnected) {
              if (!root.hotspotHasCreateAp) {
                return "󰤮 Simultaneous Wi-Fi repeater requires create_ap (use Install Repeater)"
              }
              var bandName = root.hotspotConnectedBand === "a" ? "5 GHz" : (root.hotspotConnectedBand === "bg" ? "2.4 GHz" : "")
              var bandSuffix = bandName !== "" ? " (" + bandName + ")" : ""
              return root.hotspotRepeaterCapable
                ? "󰤨 Repeater ready" + bandSuffix + " · Shares active Wi-Fi without disconnecting"
                : "󰤩 Channel restricted (no-IR) on active Wi-Fi · Connect to 2.4GHz Wi-Fi to repeat"
            }
            return root.hotspotHasCreateAp ? "Standard Wi-Fi Access Point" : "Standard Wi-Fi AP (Install create_ap for repeater and Ethernet sharing)"
          }
          color: Qt.darker(root.panelForeground, 1.4)
          font.family: root.panelFontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          width: parent.width
        }

        // The linux-wifi-hotspot package ships a Polkit policy that gives every active
        // local user a passwordless root create_ap / GUI. Say so, and how to remove it.
        Text {
          visible: root.hotspotInsecurePackage
          textFormat: Text.PlainText
          text: "󰀪 The linux-wifi-hotspot package is installed. Its Polkit rule lets any local user run root commands without a password. Remove it: sudo pacman -Rns linux-wifi-hotspot (this plugin only needs create_ap)"
          color: Commons.Color.urgent
          font.family: root.panelFontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          width: parent.width
        }

        // Status message if busy or error
        Text {
          textFormat: Text.PlainText
          text: root.hotspotStatusMsg
          color: root.hotspotStatusIsError ? Commons.Color.urgent : Commons.Color.accent
          font.family: root.panelFontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          width: parent.width
          visible: text !== ""
        }

        // When NOT editing: Display Card
        Column {
          visible: !root.hotspotEditing
          width: parent.width
          spacing: Style.space(6)

          // Info row: SSID and Password
          Row {
            width: parent.width
            spacing: Style.space(10)

            Column {
              width: (parent.width - Style.space(10)) * 0.55
              spacing: Style.space(2)

              Text {
                textFormat: Text.PlainText
                text: "SSID / NETWORK"
                color: Qt.darker(root.panelForeground, 1.4)
                font.family: root.panelFontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Text {
                textFormat: Text.PlainText
                text: Model.displayText(root.hotspotSsid, 32)
                color: root.panelForeground
                font.family: root.panelFontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: true
                elide: Text.ElideRight
                width: parent.width
              }
            }

            Column {
              width: (parent.width - Style.space(10)) * 0.45
              spacing: Style.space(2)

              Text {
                textFormat: Text.PlainText
                readonly property string activeBand: (!root.hotspotEthernetConnected && root.hotspotWifiConnected && root.hotspotConnectedBand)
                  ? (root.hotspotConnectedBand === "a" ? "5 GHz" : "2.4 GHz")
                  : (root.hotspotBand === "a" ? "5 GHz" : "2.4 GHz")
                text: "PASSWORD (" + activeBand + ")"
                color: Qt.darker(root.panelForeground, 1.4)
                font.family: root.panelFontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Row {
                spacing: Style.space(4)
                anchors.left: parent.left
                anchors.right: parent.right

                Text {
                  textFormat: Text.PlainText
                  id: hotspotPwdDisplay
                  text: root.hotspotPasswordVisible ? root.hotspotPassword : "••••••••"
                  color: root.panelForeground
                  font.family: root.panelFontFamily
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                  width: Math.min(implicitWidth, Math.max(0, parent.width - hotspotPwdEyeBtn.width - Style.space(4)))
                  anchors.verticalCenter: parent.verticalCenter
                }

                Button {
                  id: hotspotPwdEyeBtn
                  iconText: root.hotspotPasswordVisible ? "󰈈" : "󰈉"
                  tooltipText: root.hotspotPasswordVisible ? "Hide password" : "Show password"
                  fontSize: Style.font.caption
                  foreground: root.panelForeground
                  fontFamily: root.panelFontFamily
                  horizontalPadding: Style.space(4)
                  verticalPadding: Style.space(2)
                  anchors.verticalCenter: parent.verticalCenter
                  onClicked: root.hotspotPasswordVisible = !root.hotspotPasswordVisible
                }
              }
            }
          }

          // Action Buttons: [Edit Settings] and [Share QR Code] / [Install Repeater]
          Row {
            width: parent.width
            spacing: Style.space(6)

            Button {
              id: hotspotEditBtn
              width: (root.hotspotActive || !root.hotspotHasCreateAp) ? (parent.width - Style.space(6)) / 2 : parent.width
              text: "Edit Settings"
              iconText: "󰏫"
              tooltipText: "Configure Hotspot SSID, Password, and Band"
              fontSize: Style.font.bodySmall
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
              bordered: true
              hasCursor: root.cursorActive && !root.hotspotInputFocused && root.focusSection === "hotspot" && root.hotspotRow === 1 && root.hotspotActionIndex === 0
              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "hotspot"
                root.hotspotRow = 1
                root.hotspotActionIndex = 0
              }
              onClicked: root.openHotspotEdit()
            }

            Button {
              id: hotspotQrBtn
              visible: root.hotspotActive
              width: visible ? (parent.width - Style.space(6)) / 2 : 0
              text: "Share QR"
              iconText: "󰐲"
              tooltipText: root.hotspotIsRepeater ? "Show Repeater QR code" : "Show Hotspot QR code"
              fontSize: Style.font.bodySmall
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
              bordered: true
              hasCursor: root.cursorActive && !root.hotspotInputFocused && root.focusSection === "hotspot" && root.hotspotRow === 1 && root.hotspotActionIndex === 1
              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "hotspot"
                root.hotspotRow = 1
                root.hotspotActionIndex = 1
              }
              onClicked: root.summonHotspotQr()
            }

            Button {
              id: hotspotInstallBtn
              visible: !root.hotspotActive && !root.hotspotHasCreateAp
              width: visible ? (parent.width - Style.space(6)) / 2 : 0
              text: "Install Repeater"
              iconText: "󰏔"
              tooltipText: "Install the verified create_ap script (no GUI, no Polkit rule) for Wi-Fi repeater and Ethernet sharing"
              fontSize: Style.font.bodySmall
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
              bordered: true
              hasCursor: root.cursorActive && !root.hotspotInputFocused && root.focusSection === "hotspot" && root.hotspotRow === 1 && root.hotspotActionIndex === 1
              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "hotspot"
                root.hotspotRow = 1
                root.hotspotActionIndex = 1
              }
              onClicked: root.installLinuxWifiHotspot()
            }
          }

          // Connected Devices Section
          Column {
            visible: root.hotspotActive
            width: parent.width
            spacing: Style.space(4)

            RowLayout {
              width: parent.width

              Text {
                textFormat: Text.PlainText
                text: "CONNECTED DEVICES (" + root.hotspotClients + ")"
                color: Qt.darker(root.panelForeground, 1.4)
                font.family: root.panelFontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                Layout.alignment: Qt.AlignVCenter
              }

              Item { Layout.fillWidth: true }

              Text {
                textFormat: Text.PlainText
                visible: root.hotspotClients > 0
                text: root.hotspotClients === 1 ? "1 device" : (root.hotspotClients + " devices")
                color: Commons.Color.accent
                font.family: root.panelFontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
                Layout.alignment: Qt.AlignVCenter
              }
            }

            // Empty state placeholder
            Rectangle {
              visible: root.hotspotClients === 0
              width: parent.width
              height: Style.space(28)
              color: Qt.rgba(root.panelForeground.r, root.panelForeground.g, root.panelForeground.b, 0.03)
              radius: Style.cornerRadius
              border.width: 1
              border.color: Qt.rgba(root.panelForeground.r, root.panelForeground.g, root.panelForeground.b, 0.06)

              Row {
                anchors.centerIn: parent
                spacing: Style.space(6)

                Text {
                  textFormat: Text.PlainText
                  text: "󰤮"
                  color: Qt.darker(root.panelForeground, 2.0)
                  font.family: root.panelFontFamily
                  font.pixelSize: Style.font.caption
                  anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                  textFormat: Text.PlainText
                  text: "Waiting for devices to connect..."
                  color: Qt.darker(root.panelForeground, 1.8)
                  font.family: root.panelFontFamily
                  font.pixelSize: Style.font.caption
                  font.italic: true
                  anchors.verticalCenter: parent.verticalCenter
                }
              }
            }

            // Client items
            Repeater {
              model: root.hotspotClientList

              Rectangle {
                width: parent.width
                height: clientRow.implicitHeight + Style.space(12)
                color: Qt.rgba(root.panelForeground.r, root.panelForeground.g, root.panelForeground.b, 0.04)
                radius: Style.cornerRadius
                border.width: 1
                border.color: Qt.rgba(root.panelForeground.r, root.panelForeground.g, root.panelForeground.b, 0.08)

                RowLayout {
                  id: clientRow
                  anchors.fill: parent
                  anchors.leftMargin: Style.space(8)
                  anchors.rightMargin: Style.space(8)
                  spacing: Style.space(8)

                  // Device Icon
                  Text {
                    textFormat: Text.PlainText
                    text: {
                      var n = (modelData.name || "").toLowerCase()
                      var v = (modelData.vendor || "").toLowerCase()
                      if (n.indexOf("phone") !== -1 || n.indexOf("iphone") !== -1 || n.indexOf("android") !== -1 ||
                          v.indexOf("apple") !== -1 || v.indexOf("samsung") !== -1 || v.indexOf("xiaomi") !== -1 || v.indexOf("huawei") !== -1) {
                        return "󰄡"
                      }
                      if (n.indexOf("pc") !== -1 || n.indexOf("laptop") !== -1 || v.indexOf("intel") !== -1 || v.indexOf("dell") !== -1 || v.indexOf("lenovo") !== -1) {
                        return "󰌹"
                      }
                      return "󰛇"
                    }
                    color: Commons.Color.accent
                    font.family: root.panelFontFamily
                    font.pixelSize: Style.font.subtitle
                    Layout.alignment: Qt.AlignVCenter
                  }

                  // Device Info: Name, IP, MAC
                  ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                      textFormat: Text.PlainText
                      text: Model.displayText(modelData.name || modelData.ip || modelData.mac, 64)
                      color: root.panelForeground
                      font.family: root.panelFontFamily
                      font.pixelSize: Style.font.bodySmall
                      font.bold: true
                      elide: Text.ElideRight
                      Layout.fillWidth: true
                    }

                    Text {
                      textFormat: Text.PlainText
                      text: (modelData.ip ? (modelData.ip + "  ·  ") : "") + modelData.mac
                      color: Qt.darker(root.panelForeground, 1.5)
                      font.family: root.panelFontFamily
                      font.pixelSize: Style.font.caption
                      elide: Text.ElideRight
                      Layout.fillWidth: true
                    }
                  }

                  // Signal & Speed
                  ColumnLayout {
                    spacing: 1
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter

                    Row {
                      spacing: Style.space(4)
                      Layout.alignment: Qt.AlignRight

                      Text {
                        textFormat: Text.PlainText
                        text: {
                          var s = modelData.signal
                          if (s === null || s === undefined) return "󰤨"
                          if (s >= -55) return "󰤨"
                          if (s >= -65) return "󰤥"
                          if (s >= -75) return "󰤢"
                          return "󰤟"
                        }
                        color: Commons.Color.accent
                        font.family: root.panelFontFamily
                        font.pixelSize: Style.font.caption
                      }

                      Text {
                        textFormat: Text.PlainText
                        text: (modelData.signal !== null && modelData.signal !== undefined) ? (modelData.signal + " dBm") : ""
                        color: Qt.darker(root.panelForeground, 1.3)
                        font.family: root.panelFontFamily
                        font.pixelSize: Style.font.caption
                        font.bold: true
                      }
                    }

                    Text {
                      textFormat: Text.PlainText
                      visible: !!(modelData.txBitrate || modelData.connectedTime)
                      text: modelData.txBitrate ? modelData.txBitrate : (modelData.connectedTime ? ("up " + modelData.connectedTime) : "")
                      color: Qt.darker(root.panelForeground, 1.6)
                      font.family: root.panelFontFamily
                      font.pixelSize: Style.font.caption
                      Layout.alignment: Qt.AlignRight
                    }
                  }
                }
              }
            }
          }
        }

        // When EDITING: Form Fields + Save/Cancel Buttons
        Column {
          id: hotspotEditFields
          visible: root.hotspotEditing
          width: parent.width
          spacing: Style.space(6)

          Column {
            width: parent.width
            spacing: Style.space(2)

            Text {
              textFormat: Text.PlainText
              text: "HOTSPOT SSID (NAME)"
              color: Qt.darker(root.panelForeground, 1.4)
              font.family: root.panelFontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            TextField {
              id: hotspotSsidField
              maximumLength: 32
              width: parent.width
              text: root.hotspotDraftSsid
              font.family: root.panelFontFamily
              font.pixelSize: Style.font.bodySmall
              foreground: root.panelForeground
              horizontalPadding: Style.spacing.controlGap
              verticalPadding: Style.spacing.controlPaddingY
              placeholderText: "e.g. Omarchy-Hotspot"
              onTextChanged: root.hotspotDraftSsid = text
              onActiveFocusChanged: root.hotspotInputFocused = activeFocus
              Keys.onPressed: function(event) {
                if (root.isPasteKey(event)) { root.boundedPaste(hotspotSsidField, 32); event.accepted = true; return }
                if (event.key === Qt.Key_Tab || event.key === Qt.Key_Down) {
                  hotspotPasswordField.forceActiveFocus()
                  event.accepted = true
                } else if (event.key === Qt.Key_Escape) {
                  root.cancelHotspotEdit()
                  event.accepted = true
                }
              }
              // Swallow middle-click so Qt never pastes the primary selection itself.
              MouseArea { anchors.fill: parent; acceptedButtons: Qt.MiddleButton; onPressed: function(mouse) { mouse.accepted = true } }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(2)

            Text {
              textFormat: Text.PlainText
              text: "WPA2 PASSPHRASE (MIN 8 CHARS)"
              color: Qt.darker(root.panelForeground, 1.4)
              font.family: root.panelFontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Item {
              width: parent.width
              implicitHeight: hotspotPasswordField.implicitHeight

              TextField {
                id: hotspotPasswordField
                maximumLength: 63
                width: parent.width
                password: true
                revealed: root.hotspotPasswordVisible
                text: root.hotspotDraftPassword
                font.family: root.panelFontFamily
                font.pixelSize: Style.font.bodySmall
                foreground: root.panelForeground
                horizontalPadding: Style.spacing.controlGap
                trailingPadding: hotspotEditPwdEyeBtn.implicitWidth + Style.space(6)
                verticalPadding: Style.spacing.controlPaddingY
                placeholderText: "Min 8 characters"
                onTextChanged: root.hotspotDraftPassword = text
                onActiveFocusChanged: root.hotspotInputFocused = activeFocus
                Keys.onPressed: function(event) {
                  if (root.isPasteKey(event)) { root.boundedPaste(hotspotPasswordField, 63); event.accepted = true; return }
                  if (event.key === Qt.Key_Tab || event.key === Qt.Key_Down) {
                    hotspotSaveBtn.forceActiveFocus()
                    event.accepted = true
                  } else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Up) {
                    hotspotSsidField.forceActiveFocus()
                    event.accepted = true
                  } else if (event.key === Qt.Key_Escape) {
                    root.cancelHotspotEdit()
                    event.accepted = true
                  }
                }
                // Swallow middle-click so Qt never pastes the primary selection itself.
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.MiddleButton; onPressed: function(mouse) { mouse.accepted = true } }
              }

              Button {
                id: hotspotEditPwdEyeBtn
                anchors.right: hotspotPasswordField.right
                anchors.rightMargin: Style.space(4)
                anchors.verticalCenter: hotspotPasswordField.verticalCenter
                iconText: root.hotspotPasswordVisible ? "󰈈" : "󰈉"
                tooltipText: root.hotspotPasswordVisible ? "Hide passphrase" : "Show passphrase"
                fontSize: Style.font.caption
                foreground: root.panelForeground
                fontFamily: root.panelFontFamily
                horizontalPadding: Style.space(4)
                verticalPadding: Style.space(2)
                onClicked: root.hotspotPasswordVisible = !root.hotspotPasswordVisible
              }
            }
          }

          // Band selection row
          Row {
            id: hotspotBandRow
            width: parent.width
            spacing: Style.space(6)

            readonly property real cellWidth: (width - spacing) / 2
            readonly property bool isBandLocked: !root.hotspotEthernetConnected && root.hotspotWifiConnected && root.hotspotConnectedBand !== ""
            readonly property string lockedBandName: root.hotspotConnectedBand === "a" ? "5 GHz" : "2.4 GHz"

            Button {
              width: parent.cellWidth
              text: "2.4 GHz"
              tooltipText: hotspotBandRow.isBandLocked && root.hotspotConnectedBand !== "bg"
                ? "Locked: Single-radio card must mirror your active " + hotspotBandRow.lockedBandName + " Wi-Fi connection"
                : "2.4 GHz band (maximum compatibility)"
              fontSize: Style.font.bodySmall
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
              bordered: true
              enabled: !hotspotBandRow.isBandLocked || root.hotspotConnectedBand === "bg"
              opacity: enabled ? 1.0 : 0.45
              active: root.hotspotDraftBand === "bg"
              onClicked: {
                if (enabled) root.hotspotDraftBand = "bg"
              }
            }

            Button {
              width: parent.cellWidth
              text: "5 GHz"
              tooltipText: hotspotBandRow.isBandLocked && root.hotspotConnectedBand !== "a"
                ? "Locked: Single-radio card must mirror your active " + hotspotBandRow.lockedBandName + " Wi-Fi connection"
                : "5 GHz band (faster throughput)"
              fontSize: Style.font.bodySmall
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
              bordered: true
              enabled: !hotspotBandRow.isBandLocked || root.hotspotConnectedBand === "a"
              opacity: enabled ? 1.0 : 0.45
              active: root.hotspotDraftBand === "a"
              onClicked: {
                if (enabled) root.hotspotDraftBand = "a"
              }
            }
          }

          // Band lock constraint hint
          Row {
            visible: !root.hotspotEthernetConnected && root.hotspotWifiConnected && root.hotspotConnectedBand !== ""
            width: parent.width
            spacing: Style.space(6)

            Text {
              textFormat: Text.PlainText
              text: "󰤨"
              color: Commons.Color.accent
              font.family: root.panelFontFamily
              font.pixelSize: Style.font.caption
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              textFormat: Text.PlainText
              width: parent.width - Style.space(18)
              wrapMode: Text.WordWrap
              text: "Locked to " + (root.hotspotConnectedBand === "a" ? "5 GHz" : "2.4 GHz") + " · Single-radio repeaters must mirror your active Wi-Fi band."
              color: Qt.darker(root.panelForeground, 1.4)
              font.family: root.panelFontFamily
              font.pixelSize: Style.font.caption
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          // Save / Cancel row
          Row {
            width: parent.width
            spacing: Style.space(6)

            readonly property real cellWidth: (width - spacing) / 2

            Button {
              id: hotspotSaveBtn
              width: parent.cellWidth
              text: "Save & Apply"
              fontSize: Style.font.bodySmall
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
              bordered: true
              active: true
              hasCursor: root.cursorActive && !root.hotspotInputFocused && root.focusSection === "hotspot" && root.hotspotRow === 1 && root.hotspotActionIndex === 0
              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "hotspot"
                root.hotspotRow = 1
                root.hotspotActionIndex = 0
              }
              onClicked: root.saveHotspot()
            }

            Button {
              id: hotspotCancelBtn
              width: parent.cellWidth
              text: "Cancel"
              fontSize: Style.font.bodySmall
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
              bordered: true
              hasCursor: root.cursorActive && !root.hotspotInputFocused && root.focusSection === "hotspot" && root.hotspotRow === 1 && root.hotspotActionIndex === 1
              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "hotspot"
                root.hotspotRow = 1
                root.hotspotActionIndex = 1
              }
              onClicked: root.cancelHotspotEdit()
            }
          }
        }
      }

      // Tab 3: Wired connection (IPv4 configuration)
      Column {
        id: wiredSection
        visible: root.activeTab === "wired" && root.hasWired
        width: parent.width
        spacing: Style.space(8)

        Item {
          width: parent.width
          implicitHeight: Math.max(wiredHeader.implicitHeight, wiredNmtuiBtn.implicitHeight)

          PanelSectionHeader {
            id: wiredHeader
            text: "WIRED CONNECTION"
            foreground: root.panelForeground
            fontFamily: root.panelFontFamily
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Button {
            id: wiredNmtuiBtn
            text: "nmtui"
            iconText: "󰆍"
            tooltipText: "Open NetworkManager TUI (nmtui) [N]"
            fontSize: Style.font.caption
            foreground: root.panelForeground
            fontFamily: root.panelFontFamily
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(2)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            hasCursor: root.cursorActive && !root.wiredInputFocused && root.focusSection === "wired" && root.wiredRow === 0
            onHovered: function(isHovered) {
              if (!isHovered) return
              root.cursorActive = true
              root.focusSection = "wired"
              root.wiredRow = 0
            }
            onClicked: root.openNmtui()
          }
        }

        Column {
          visible: !root.hasWiredHardware
          width: parent.width
          spacing: Style.space(4)

          Text {
            textFormat: Text.PlainText
            width: parent.width
            text: "No Ethernet adapter detected"
            color: root.panelForeground
            font.family: root.panelFontFamily
            font.pixelSize: Style.font.bodySmall
            font.bold: true
          }

          Text {
            textFormat: Text.PlainText
            width: parent.width
            wrapMode: Text.WordWrap
            text: "Connect a wired adapter to configure IPv4 settings."
            color: Qt.darker(root.panelForeground, 1.4)
            font.family: root.panelFontFamily
            font.pixelSize: Style.font.caption
          }
        }

        Column {
          visible: root.hasWiredHardware
          width: parent.width
          spacing: Style.space(8)

          Text {
            textFormat: Text.PlainText
            text: (root.wiredConnectionName ? Model.displayText(root.wiredConnectionName, 48) : "Wired connection 1") +
                  (root.wiredDeviceName ? "  •  " + root.wiredDeviceName : "")
            color: Qt.darker(root.panelForeground, 1.4)
            font.family: root.panelFontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            visible: text !== ""
          }

          Text {
            textFormat: Text.PlainText
            text: "IPv4 CONFIGURATION"
            color: root.panelForeground
            font.family: root.panelFontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            opacity: 0.7
          }

        Row {
          id: wiredMethodRow
          width: parent.width
          spacing: Style.space(6)

          readonly property real cellWidth: (width - spacing) / 2

          Button {
            id: autoPill
            width: wiredMethodRow.cellWidth
            text: "<Automatic>"
            tooltipText: "IPv4 Automatic (DHCP)"
            fontSize: Style.font.bodySmall
            foreground: root.panelForeground
            fontFamily: root.panelFontFamily
            horizontalPadding: Style.spacing.controlPaddingX
            verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
            bordered: true
            active: root.wiredSelectedMethod === "auto"
            hasCursor: root.cursorActive && !root.wiredInputFocused && root.focusSection === "wired" && root.wiredRow === 1 && root.wiredIndex === 0
            onHovered: function(isHovered) {
              if (!isHovered) return
              root.cursorActive = true
              root.focusSection = "wired"
              root.wiredRow = 1
              root.wiredIndex = 0
            }
            onClicked: {
              root.wiredSelectedMethod = "auto"
            }
          }

          Button {
            id: manualPill
            width: wiredMethodRow.cellWidth
            text: "<Manual>"
            tooltipText: "IPv4 Manual (Static IP)"
            fontSize: Style.font.bodySmall
            foreground: root.panelForeground
            fontFamily: root.panelFontFamily
            horizontalPadding: Style.spacing.controlPaddingX
            verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
            bordered: true
            active: root.wiredSelectedMethod === "manual"
            hasCursor: root.cursorActive && !root.wiredInputFocused && root.focusSection === "wired" && root.wiredRow === 1 && root.wiredIndex === 1
            onHovered: function(isHovered) {
              if (!isHovered) return
              root.cursorActive = true
              root.focusSection = "wired"
              root.wiredRow = 1
              root.wiredIndex = 1
            }
            onClicked: {
              root.wiredSelectedMethod = "manual"
            }
          }
        }

        Column {
          id: manualFields
          visible: root.wiredSelectedMethod === "manual"
          width: parent.width
          spacing: Style.space(6)

          Column {
            width: parent.width
            spacing: Style.space(2)

            Text {
              textFormat: Text.PlainText
              text: "Addresses"
              color: root.panelForeground
              font.family: root.panelFontFamily
              font.pixelSize: Style.font.bodySmall
              opacity: 0.8
            }

            TextField {
              id: wiredAddrField
              maximumLength: 128
              width: parent.width
              placeholderText: "e.g. 192.168.1.50/24"
              text: root.wiredAddresses
              foreground: root.panelForeground
              onTextChanged: {
                if (text !== root.wiredAddresses) {
                  root.wiredAddresses = text
                  root.wiredFormDirty = true
                }
              }
              onActiveFocusChanged: root.wiredInputFocused = activeFocus
              onAccepted: wiredGwField.forceActiveFocus()
              Keys.onDownPressed: function(event) { wiredGwField.forceActiveFocus(); event.accepted = true }
              Keys.onTabPressed: function(event) { wiredGwField.forceActiveFocus(); event.accepted = true }
              Keys.onUpPressed: function(event) {
                root.wiredInputFocused = false
                root.focusSection = "wired"
                root.wiredRow = 1
                root.wiredIndex = 1
                keyCatcher.forceActiveFocus()
                event.accepted = true
              }
              Keys.onBacktabPressed: function(event) {
                root.wiredInputFocused = false
                root.focusSection = "wired"
                root.wiredRow = 1
                root.wiredIndex = 1
                keyCatcher.forceActiveFocus()
                event.accepted = true
              }
              Keys.onEscapePressed: function(event) {
                root.wiredInputFocused = false
                root.focusSection = "wired"
                root.wiredRow = 1
                root.wiredIndex = 1
                keyCatcher.forceActiveFocus()
                event.accepted = true
              }
              Keys.onPressed: function(event) {
                if (root.isPasteKey(event)) { root.boundedPaste(wiredAddrField, 128); event.accepted = true; return }
              }
              // Swallow middle-click so Qt never pastes the primary selection itself.
              MouseArea { anchors.fill: parent; acceptedButtons: Qt.MiddleButton; onPressed: function(mouse) { mouse.accepted = true } }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(2)

            Text {
              textFormat: Text.PlainText
              text: "Gateway"
              color: root.panelForeground
              font.family: root.panelFontFamily
              font.pixelSize: Style.font.bodySmall
              opacity: 0.8
            }

            TextField {
              id: wiredGwField
              maximumLength: 45
              width: parent.width
              placeholderText: "e.g. 192.168.1.1"
              text: root.wiredGateway
              foreground: root.panelForeground
              onTextChanged: {
                if (text !== root.wiredGateway) {
                  root.wiredGateway = text
                  root.wiredFormDirty = true
                }
              }
              onActiveFocusChanged: root.wiredInputFocused = activeFocus
              onAccepted: wiredDnsField.forceActiveFocus()
              Keys.onDownPressed: function(event) { wiredDnsField.forceActiveFocus(); event.accepted = true }
              Keys.onTabPressed: function(event) { wiredDnsField.forceActiveFocus(); event.accepted = true }
              Keys.onUpPressed: function(event) { wiredAddrField.forceActiveFocus(); event.accepted = true }
              Keys.onBacktabPressed: function(event) { wiredAddrField.forceActiveFocus(); event.accepted = true }
              Keys.onEscapePressed: function(event) {
                root.wiredInputFocused = false
                root.focusSection = "wired"
                root.wiredRow = 1
                root.wiredIndex = 1
                keyCatcher.forceActiveFocus()
                event.accepted = true
              }
              Keys.onPressed: function(event) {
                if (root.isPasteKey(event)) { root.boundedPaste(wiredGwField, 45); event.accepted = true; return }
              }
              // Swallow middle-click so Qt never pastes the primary selection itself.
              MouseArea { anchors.fill: parent; acceptedButtons: Qt.MiddleButton; onPressed: function(mouse) { mouse.accepted = true } }
            }
          }

          Column {
            width: parent.width
            spacing: Style.space(2)

            Text {
              textFormat: Text.PlainText
              text: "DNS servers"
              color: root.panelForeground
              font.family: root.panelFontFamily
              font.pixelSize: Style.font.bodySmall
              opacity: 0.8
            }

            TextField {
              id: wiredDnsField
              maximumLength: 128
              width: parent.width
              placeholderText: "e.g. 1.1.1.1, 8.8.8.8"
              text: root.wiredDns
              foreground: root.panelForeground
              onTextChanged: {
                if (text !== root.wiredDns) {
                  root.wiredDns = text
                  root.wiredFormDirty = true
                }
              }
              onActiveFocusChanged: root.wiredInputFocused = activeFocus
              onAccepted: root.applyWired("manual")
              Keys.onDownPressed: function(event) {
                root.wiredInputFocused = false
                root.focusSection = "wired"
                root.wiredRow = 2
                root.wiredActionIndex = 0
                keyCatcher.forceActiveFocus()
                event.accepted = true
              }
              Keys.onTabPressed: function(event) {
                root.wiredInputFocused = false
                root.focusSection = "wired"
                root.wiredRow = 2
                root.wiredActionIndex = 0
                keyCatcher.forceActiveFocus()
                event.accepted = true
              }
              Keys.onUpPressed: function(event) { wiredGwField.forceActiveFocus(); event.accepted = true }
              Keys.onBacktabPressed: function(event) { wiredGwField.forceActiveFocus(); event.accepted = true }
              Keys.onEscapePressed: function(event) {
                root.wiredInputFocused = false
                root.focusSection = "wired"
                root.wiredRow = 1
                root.wiredIndex = 1
                keyCatcher.forceActiveFocus()
                event.accepted = true
              }
              Keys.onPressed: function(event) {
                if (root.isPasteKey(event)) { root.boundedPaste(wiredDnsField, 128); event.accepted = true; return }
              }
              // Swallow middle-click so Qt never pastes the primary selection itself.
              MouseArea { anchors.fill: parent; acceptedButtons: Qt.MiddleButton; onPressed: function(mouse) { mouse.accepted = true } }
            }
          }

          Row {
            width: parent.width
            spacing: Style.space(8)

            Button {
              id: wiredApplyBtn
              text: root.wiredBusy ? "Applying..." : "Apply"
              iconText: root.wiredBusy ? "󰔟" : "󰄬"
              enabled: !root.wiredBusy && root.wiredAddresses.trim() !== ""
              fontSize: Style.font.bodySmall
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              bordered: true
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
              hasCursor: root.cursorActive && !root.wiredInputFocused && root.focusSection === "wired" && root.wiredRow === 2 && root.wiredActionIndex === 0
              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "wired"
                root.wiredRow = 2
                root.wiredActionIndex = 0
              }
              onClicked: root.applyWired("manual")
            }

            Button {
              id: wiredCancelBtn
              text: "Cancel"
              iconText: "󰅖"
              enabled: !root.wiredBusy
              fontSize: Style.font.bodySmall
              foreground: root.panelForeground
              fontFamily: root.panelFontFamily
              bordered: true
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
              hasCursor: root.cursorActive && !root.wiredInputFocused && root.focusSection === "wired" && root.wiredRow === 2 && root.wiredActionIndex === 1
              onHovered: function(isHovered) {
                if (!isHovered) return
                root.cursorActive = true
                root.focusSection = "wired"
                root.wiredRow = 2
                root.wiredActionIndex = 1
              }
              onClicked: root.resetWiredForm()
            }

            Text {
              id: wiredStatusLabel
              visible: text !== ""
              textFormat: Text.PlainText
              text: root.wiredStatusMsg
              color: root.wiredStatusIsError ? root.panelUrgent : root.panelForeground
              font.family: root.panelFontFamily
              font.pixelSize: Style.font.caption
              anchors.verticalCenter: parent.verticalCenter
              elide: Text.ElideRight
            }
          }
        }

        Text {
          textFormat: Text.PlainText
          visible: root.wiredSelectedMethod === "auto"
          text: root.wiredMethod === "auto" ? "Using DHCP automatically" : "Changed to Automatic. Click Apply to save."
          color: Qt.darker(root.panelForeground, 1.4)
          font.family: root.panelFontFamily
          font.pixelSize: Style.font.caption
        }

        Button {
          id: wiredAutoApplyBtn
          visible: root.wiredSelectedMethod === "auto" && root.wiredMethod !== "auto"
          text: root.wiredBusy ? "Applying..." : "Apply <Automatic>"
          iconText: "󰄬"
          enabled: !root.wiredBusy
          fontSize: Style.font.bodySmall
          foreground: root.panelForeground
          fontFamily: root.panelFontFamily
          bordered: true
          horizontalPadding: Style.spacing.controlPaddingX
          verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
          hasCursor: root.cursorActive && !root.wiredInputFocused && root.focusSection === "wired" && root.wiredRow === 2 && root.wiredSelectedMethod === "auto"
          onHovered: function(isHovered) {
            if (!isHovered) return
            root.cursorActive = true
            root.focusSection = "wired"
            root.wiredRow = 2
          }
          onClicked: root.applyWired("auto")
        }
        }
      }
    }
    }
  }

  // One Wi-Fi band pill. `active` (fill) is the band actually in use and
  // `selected` (bold) is the pinned choice; with Automatic on nothing is
  // pinned, so only the live band lights up and the two can no longer read as
  // a contradiction. They land on the same pill once a band is pinned.
  component BandPill: Button {
    id: pill
    required property string band
    required property int slot

    text: root.bandLabel(band)
    tooltipText: root.bandTooltip(band)
    fontSize: Style.font.bodySmall
    foreground: root.panelForeground
    fontFamily: root.panelFontFamily
    horizontalPadding: Style.spacing.controlPaddingX
    verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
    bordered: true

    active: root.bandCurrent === band
    selected: root.bandEffective === band
    hasCursor: root.cursorActive && root.focusSection === "band"
      && !root.bandAutoFocused && root.bandIndex === slot

    onClicked: root.setBand(band)

    onHovered: function(isHovered) {
      if (!isHovered) return
      root.cursorActive = true
      root.focusSection = "band"
      root.bandIndex = pill.slot
    }
  }

  // One DNS provider pill. The cursor + current visuals come entirely from
  // CursorSurface; this component just binds them to the panel's cursor
  // state and renders the label/tooltip/click target.
  component DnsProviderPill: Button {
    id: pill
    required property string provider
    required property int index

    text: provider
    fontSize: Style.font.bodySmall
    foreground: root.panelForeground
    fontFamily: root.panelFontFamily
    horizontalPadding: Style.spacing.controlPaddingX
    verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
    bordered: true

    // Map the panel's domain semantics onto Button's structural props:
    // `current DNS` is the pill's `active` fill; the keyboard cursor lights
    // up `hasCursor`.
    active: root.dnsProvider === provider
    hasCursor: root.cursorActive && root.focusSection === "dns" && root.dnsIndex === index

    onHovered: function(isHovered) {
      if (!isHovered) return
      root.cursorActive = true
      root.focusSection = "dns"
      root.dnsIndex = pill.index
    }
  }

  // A single Wi-Fi network entry. Collapses to a one-line pill normally;
  // expands inline to a passphrase prompt when the user picks a network that
  // requires credentials we do not have. Clicking a connected row
  // disconnects.
  component NetworkRow: CursorSurface {
    id: row
    required property var net
    required property int index

    readonly property bool isConnected: net && net.connected
    readonly property bool isKnown: !!(net && net.known)
    readonly property bool requiresCredentials: net ? root.requiresCredentials(net.security) : false
    readonly property bool isEnterprise: net
      ? (net.security === WifiSecurityType.Wpa2Eap || net.security === WifiSecurityType.WpaEap)
      : false
    readonly property bool canForget: root.canForgetNetwork(net)
    readonly property bool isSelected: root.focusSection === "wifi" && root.selectedIndex === index
    readonly property bool forgetFocused: isSelected && root.wifiActionFocused && canForget
    readonly property bool forgetVisible: canForget && (!requiresCredentials || forgetFocused || rightMouse.containsMouse)

    hasCursor: root.cursorActive && isSelected && !root.wifiActionFocused
    current: isConnected
    foreground: root.panelForeground
    fill: root.hoverFill
    currentFill: root.selectedFill
    // Gate on the matching *Kind/*Reason being non-empty so a hidden-SSID
    // row (ssid == "") doesn't match the "" defaults of actionSsid etc.
    readonly property bool isBusy: root.actionKind !== "" && root.actionSsid === (net ? net.ssid : "")
    readonly property bool isFailed: root.failureReason !== "" && root.failureSsid === (net ? net.ssid : "")
    readonly property bool isPasswordOpen: root.passwordSsid !== "" && root.passwordSsid === (net ? net.ssid : "")

    function submitCredentials() {
      if (!net || root.busy || root.passwordText.length === 0) return
      if (!isEnterprise) {
        root.connectWithPassphrase(net.ssid, root.passwordText)
        root.passwordText = ""
        return
      }
      if (root.identityText.length > 0 && Model.isValidServerDomain(root.domainText.trim())) {
        root.connectEnterprise(net.ssid, root.identityText, root.passwordText, "", root.domainText.trim())
      }
    }

    Connections {
      target: row.net ? root.networkForSsid(row.net.ssid) : null
      function onConnectionFailed(reason) {
        // Background auto-connect retries fire this too; only reprompt for
        // the connect started from this panel. Checked before
        // failNetworkAction, which clears the action state.
        var ours = root.actionKind === "connect" && root.actionSsid === (row.net.ssid || "")
        root.failNetworkAction(root.networkForSsid(row.net.ssid), reason)
        if (ours && root.shouldRepromptPassphrase(reason, row.requiresCredentials)) root.openPasswordPrompt(row.net.ssid)
      }
      function onConnectedChanged() {
        if (row.net) root.checkActionCompletion(root.networkForSsid(row.net.ssid))
      }
      function onKnownChanged() {
        if (row.net) root.checkActionCompletion(root.networkForSsid(row.net.ssid))
      }
      function onStateChangingChanged() {
        if (row.net) root.checkActionCompletion(root.networkForSsid(row.net.ssid))
      }
    }

    readonly property string statusText: {
      if (!net) return ""
      if (isPasswordOpen) return ""
      if (isBusy && root.actionKind === "connect") return "Connecting…"
      if (isBusy && root.actionKind === "disconnect") return "Disconnecting…"
      if (isBusy && root.actionKind === "forget") return "Forgetting…"
      if (isFailed) return root.failureReason || "Failed"
      if (isConnected) return "Connected"
      return ""
    }

    readonly property color statusColor: {
      if (isFailed) return root.panelUrgent
      if (isBusy) return root.panelForeground
      if (isConnected) return root.panelForeground
      return Qt.darker(root.panelForeground, 1.5)
    }

    implicitHeight: rowBody.implicitHeight + (isPasswordOpen ? passwordPanel.implicitHeight + Style.spacing.md : 0)

    MouseArea {
      id: rowMouse
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      height: rowBody.implicitHeight
      hoverEnabled: true
      acceptedButtons: Qt.LeftButton
      cursorShape: Qt.PointingHandCursor
      enabled: !root.busy

      // Move the cursor here when the mouse enters; mouse leaving doesn't
      // clear it (so the cursor stays where the mouse last was and
      // subsequent j/k pick up from this row).
      onContainsMouseChanged: if (containsMouse) { root.cursorActive = true; root.focusSection = "wifi"; root.selectedIndex = row.index; root.wifiActionFocused = false }

      onClicked: {
        if (!row.net) return
        // Resync cursor in case keyboard nav moved it away while the mouse
        // stayed parked on this row — the click target is unambiguously here.
        root.cursorActive = true
        root.focusSection = "wifi"
        root.selectedIndex = row.index
        root.wifiActionFocused = false
        if (row.isConnected) {
          root.disconnectRow(row.net.ssid)
          return
        }
        if (row.requiresCredentials && !row.isKnown) {
          root.openPasswordPrompt(row.net.ssid)
          return
        }
        root.connectDirectly(row.net.ssid)
      }
    }

    Item {
      id: rowBody
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      implicitHeight: Math.max(networkIcon.implicitHeight, networkInfo.implicitHeight, rightAction.implicitHeight) + Style.spacing.rowPaddingX

      Text {
        id: networkIcon
        textFormat: Text.PlainText
        text: row.net ? root.wifiIconFor(row.net.signal) : ""
        color: row.statusColor
        font.family: root.panelFontFamily
        font.pixelSize: Style.font.title
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
      }

      // The right edge shows a lock for networks that require credentials and
      // reveals Forget on hover. Known passwordless networks show Forget
      // directly rather than reserving an invisible or misleading target.
      Item {
        id: rightAction
        visible: row.requiresCredentials || row.canForget
        width: Style.space(22)
        implicitHeight: lockIndicator.implicitHeight
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter

        Text {
          id: lockIndicator
          textFormat: Text.PlainText
          visible: row.requiresCredentials || row.forgetVisible
          width: parent.width
          anchors.verticalCenter: parent.verticalCenter
          horizontalAlignment: Text.AlignHCenter
          text: row.forgetVisible ? "󰅙" : "󰌾"
          color: row.forgetVisible ? root.panelUrgent : Qt.darker(root.panelForeground, 1.4)
          font.family: root.panelFontFamily
          font.pixelSize: Style.font.subtitle
        }

        BorderSurface {
          anchors.fill: parent
          visible: row.forgetFocused
          color: Style.hoverFillFor(root.panelUrgent, root.panelUrgent)
          borderSpec: Border.controlSpec("hover-cursor", root.panelUrgent, root.panelUrgent)
          radius: Style.cornerRadius
          z: -1
        }

        MouseArea {
          id: rightMouse
          anchors.fill: parent
          hoverEnabled: true
          acceptedButtons: Qt.LeftButton
          enabled: row.canForget && !root.busy
          cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
          onContainsMouseChanged: if (containsMouse) { root.cursorActive = true; root.focusSection = "wifi"; root.selectedIndex = row.index; root.wifiActionFocused = true }
          onClicked: if (row.net) root.forget(row.net)
        }

        PanelToolTip {
          visible: rightMouse.containsMouse || row.forgetFocused
          text: "Forget network"
          fontFamily: root.panelFontFamily
        }
      }

      Column {
        id: networkInfo
        spacing: Style.space(1)
        anchors.left: networkIcon.right
        anchors.leftMargin: Style.space(10)
        anchors.right: rightAction.visible ? rightAction.left : parent.right
        anchors.rightMargin: rightAction.visible ? Style.space(8) : 0
        anchors.verticalCenter: parent.verticalCenter

        Text {
          textFormat: Text.PlainText
          text: row.net ? (Model.displayText(row.net.ssid) || "Hidden") : ""
          color: root.panelForeground
          font.family: root.panelFontFamily
          font.pixelSize: Style.font.body
          elide: Text.ElideRight
          width: parent.width
        }
        Text {
          textFormat: Text.PlainText
          // Signal strength is conveyed by the wifi-bars icon and the
          // right-edge glyph/buttons carry protection or forget affordances,
          // so the second line only carries action status (Connecting…,
          // Connected, Failed, etc.). Collapses to zero height when empty
          // so rows without status keep a tight one-line look.
          text: row.statusText
          visible: row.statusText !== ""
          height: visible ? implicitHeight : 0
          color: row.statusColor
          font.family: root.panelFontFamily
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
          width: parent.width
        }
      }
    }

    Timer {
      id: failureTimer
      interval: 2000
      running: row.isFailed && row.isPasswordOpen
      onTriggered: {
        root.failureSsid = ""
        root.failureReason = ""
        pwField.forceActiveFocus()
      }
    }

    // Inline passphrase prompt — shown when we hit a protected network we
    // don't have saved credentials for, or when a connect fails because the
    // saved passphrase is wrong. Submitting (Enter or the check button) fires
    // connect; Esc cancels back to the row.
    Item {
      id: passwordPanel
      visible: row.isPasswordOpen
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: rowMouse.bottom
      anchors.leftMargin: Style.space(10)
      anchors.rightMargin: Style.space(10)
      anchors.topMargin: Style.space(4)
      implicitHeight: (row.isEnterprise
        ? idField.implicitHeight + domainField.implicitHeight + Style.space(8)
        : 0) + pwField.implicitHeight + Style.spacing.rowGap
      height: implicitHeight

      TextField {
        id: idField
        maximumLength: 128
        visible: row.isEnterprise && !row.isBusy && !row.isFailed
        anchors.left: parent.left
        anchors.right: connectPwBtn.left
        anchors.top: parent.top
        anchors.rightMargin: Style.space(6)
        placeholderText: "Identity (username or user@realm)"
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        foreground: root.panelForeground
        horizontalPadding: Style.spacing.controlGap
        verticalPadding: Style.spacing.controlPaddingY
        enabled: !row.isBusy
        text: row.isPasswordOpen ? root.identityText : ""

        onAccepted: domainField.forceActiveFocus()
        onTextChanged: if (row.isPasswordOpen && text !== root.identityText) root.identityText = text
        Keys.onEscapePressed: root.cancelPasswordPrompt()
        Keys.onDownPressed: function(event) { domainField.forceActiveFocus(); event.accepted = true }
        Keys.onTabPressed: function(event) { domainField.forceActiveFocus(); event.accepted = true }

        onVisibleChanged: if (visible) Qt.callLater(forceActiveFocus)
        Component.onCompleted: if (visible) Qt.callLater(forceActiveFocus)
        Keys.onPressed: function(event) {
          if (root.isPasteKey(event)) { root.boundedPaste(idField, 128); event.accepted = true; return }
        }
        // Swallow middle-click so Qt never pastes the primary selection itself.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.MiddleButton; onPressed: function(mouse) { mouse.accepted = true } }
      }

      TextField {
        id: domainField
        maximumLength: 253
        visible: row.isEnterprise && !row.isBusy && !row.isFailed
        anchors.left: parent.left
        anchors.right: connectPwBtn.left
        anchors.top: idField.bottom
        anchors.topMargin: Style.space(4)
        anchors.rightMargin: Style.space(6)
        placeholderText: "Server domain, required (e.g. radius.example.com)"
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        foreground: root.panelForeground
        horizontalPadding: Style.spacing.controlGap
        verticalPadding: Style.spacing.controlPaddingY
        enabled: !row.isBusy
        text: row.isPasswordOpen ? root.domainText : ""

        onAccepted: pwField.forceActiveFocus()
        onTextChanged: if (row.isPasswordOpen && text !== root.domainText) root.domainText = text
        Keys.onEscapePressed: root.cancelPasswordPrompt()
        Keys.onDownPressed: function(event) { pwField.forceActiveFocus(); event.accepted = true }
        Keys.onTabPressed: function(event) { pwField.forceActiveFocus(); event.accepted = true }
        Keys.onUpPressed: function(event) { idField.forceActiveFocus(); event.accepted = true }
        Keys.onBacktabPressed: function(event) { idField.forceActiveFocus(); event.accepted = true }
        Keys.onPressed: function(event) {
          if (root.isPasteKey(event)) { root.boundedPaste(domainField, 253); event.accepted = true; return }
        }
        // Swallow middle-click so Qt never pastes the primary selection itself.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.MiddleButton; onPressed: function(mouse) { mouse.accepted = true } }
      }

      TextField {
        id: pwField
        maximumLength: 128
        visible: !row.isBusy && !row.isFailed
        anchors.left: parent.left
        anchors.right: connectPwBtn.left
        anchors.top: row.isEnterprise ? domainField.bottom : parent.top
        anchors.topMargin: row.isEnterprise ? Style.space(4) : 0
        anchors.rightMargin: Style.space(6)
        password: true
        placeholderText: "Passphrase"
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        foreground: root.panelForeground
        horizontalPadding: Style.spacing.controlGap
        verticalPadding: Style.spacing.controlPaddingY
        enabled: !row.isBusy
        text: row.isPasswordOpen ? root.passwordText : ""

        onAccepted: {
          if (row.isEnterprise && !Model.isValidServerDomain(root.domainText.trim())) {
            domainField.forceActiveFocus()
          } else {
            row.submitCredentials()
          }
        }
        onTextChanged: if (row.isPasswordOpen && text !== root.passwordText) root.passwordText = text
        Keys.onEscapePressed: root.cancelPasswordPrompt()
        Keys.onUpPressed: function(event) {
          if (row.isEnterprise) {
            domainField.forceActiveFocus()
            event.accepted = true
          }
        }
        Keys.onBacktabPressed: function(event) {
          if (row.isEnterprise) {
            domainField.forceActiveFocus()
            event.accepted = true
          }
        }

        onVisibleChanged: if (visible && !row.isEnterprise) Qt.callLater(forceActiveFocus)
        Component.onCompleted: if (visible && !row.isEnterprise) Qt.callLater(forceActiveFocus)
        Keys.onPressed: function(event) {
          if (root.isPasteKey(event)) { root.boundedPaste(pwField, 128); event.accepted = true; return }
        }
        // Swallow middle-click so Qt never pastes the primary selection itself.
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.MiddleButton; onPressed: function(mouse) { mouse.accepted = true } }
      }

      BorderSurface {
        id: statusMsgWrapper
        visible: row.isBusy || row.isFailed
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: Style.spacing.controlHeight
        color: Style.normalFillFor(root.panelForeground)
        borderSpec: Border.controlSpec("normal", root.panelForeground, Commons.Color.accent)
        radius: Style.cornerRadius

        Text {
          textFormat: Text.PlainText
          anchors.fill: parent
          horizontalAlignment: Text.AlignHCenter
          verticalAlignment: Text.AlignVCenter
          text: row.isFailed ? "Wrong password" : "Connecting..."
          color: row.isFailed ? root.panelUrgent : root.panelForeground
          font.family: root.panelFontFamily
          font.pixelSize: Style.font.bodySmall
        }
      }

      // 22×22 right-anchored to line up with lockIndicator above. Esc closes
      // the prompt (handled by pwField.Keys.onEscapePressed)
      // so there's no separate cancel button.
      PanelActionButton {
        id: connectPwBtn
        visible: !row.isBusy && !row.isFailed
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        enabled: row.net && pwField.text.length > 0 && (!row.isEnterprise || (idField.text.length > 0 && Model.isValidServerDomain(domainField.text.trim())))
        iconText: "󰄬"
        tooltipText: "Connect"
        foreground: root.panelForeground
        fontFamily: root.panelFontFamily
        onClicked: row.submitCredentials()
      }
    }
  }


  component DetailValue: InfoValue {
    property bool copyable: false
    property string tooltipText: "Copy to clipboard"

    Layout.fillWidth: true
    horizontalAlignment: Text.AlignRight

    MouseArea {
      id: valueMouse
      anchors.fill: parent
      enabled: copyable && parent.text !== ""
      hoverEnabled: enabled
      cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: root.copyToClipboard(parent.text)
    }

    PanelToolTip {
      visible: valueMouse.enabled && valueMouse.containsMouse
      text: tooltipText
      fontFamily: root.panelFontFamily
    }
  }

  component InfoLabel: Text {
    textFormat: Text.PlainText
    color: root.panelForeground
    opacity: 0.6
    font.family: root.panelFontFamily
    font.pixelSize: Style.font.bodySmall
  }

  component InfoValue: Text {
    textFormat: Text.PlainText
    color: root.panelForeground
    font.family: root.panelFontFamily
    font.pixelSize: Style.font.bodySmall
  }

  // Centered Hotspot / Repeater QR share overlay modal on WlrLayer.Overlay.
  // Floating crisp QR code, SSID title, "Scan to join this network",
  // and password reveal & copy options. Esc or clicking the scrim dismisses it.
  PanelWindow {
    id: hotspotQrWindow
    visible: root.hotspotQrOpen
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "omarchy-hotspot-qr"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    // Deep scrim backdrop: near-black regardless of theme for contrast
    Rectangle {
      anchors.fill: parent
      color: Qt.rgba(0, 0, 0, 0.78)

      MouseArea {
        anchors.fill: parent
        onClicked: root.dismissHotspotQr()
      }
    }

    Item {
      id: hotspotKeyCatcher
      anchors.fill: parent
      focus: true

      Keys.onEscapePressed: root.dismissHotspotQr()

      Item {
        anchors.centerIn: parent
        width: hotspotQrLayout.implicitWidth
        height: hotspotQrLayout.implicitHeight
        scale: Math.min(1,
          (hotspotKeyCatcher.width - Style.space(32)) / Math.max(1, width),
          (hotspotKeyCatcher.height - Style.space(32)) / Math.max(1, height))

        // Swallow clicks inside the card so only the scrim outside dismisses
        MouseArea {
          anchors.fill: parent
          onClicked: {}
        }

        ColumnLayout {
          id: hotspotQrLayout
          anchors.fill: parent
          spacing: Style.space(16)

          Text {
            textFormat: Text.PlainText
            text: (Model.displayText(root.hotspotSsid, 32) || (root.hotspotIsRepeater ? "Repeater" : "Hotspot")).toUpperCase()
            color: Qt.rgba(1, 1, 1, 0.55)
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
            font.letterSpacing: 2
            elide: Text.ElideRight
            Layout.maximumWidth: Style.space(320)
            Layout.alignment: Qt.AlignHCenter
            horizontalAlignment: Text.AlignHCenter
          }

          // Render every QR module as an integer-sized native rectangle
          Rectangle {
            id: hotspotQrCanvas
            readonly property int moduleSize: root.hotspotQrSize > 0
              ? Math.max(4, Math.floor(Style.space(240) / root.hotspotQrSize))
              : 0

            visible: root.hotspotQrShowingCode
            width: root.hotspotQrSize * moduleSize
            height: width
            color: "white"
            radius: Style.cornerRadius
            Layout.alignment: Qt.AlignHCenter

            Grid {
              anchors.fill: parent
              columns: root.hotspotQrSize

              Repeater {
                model: root.hotspotQrSize * root.hotspotQrSize

                Rectangle {
                  required property int index
                  readonly property int matrixRow: Math.floor(index / root.hotspotQrSize)
                  readonly property int matrixColumn: index % root.hotspotQrSize

                  width: hotspotQrCanvas.moduleSize
                  height: hotspotQrCanvas.moduleSize
                  color: (root.hotspotQrRows.length > matrixRow && root.hotspotQrRows[matrixRow].charAt(matrixColumn) === "1")
                    ? "#111111"
                    : "transparent"
                }
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            visible: root.hotspotQrLoading
            text: "Generating QR code…"
            color: Qt.rgba(1, 1, 1, 0.55)
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
          }

          Text {
            textFormat: Text.PlainText
            visible: !root.hotspotQrLoading && root.hotspotQrError !== ""
            text: root.hotspotQrError
            color: Commons.Color.urgent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.maximumWidth: Style.space(320)
            horizontalAlignment: Text.AlignHCenter
          }

          Text {
            textFormat: Text.PlainText
            visible: root.hotspotQrShowingCode
            text: root.hotspotIsRepeater ? "Scan to join repeater network" : "Scan to join this network"
            color: Qt.rgba(1, 1, 1, 0.55)
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
          }

          // Password reveal & copy row
          RowLayout {
            visible: root.hotspotQrShowingCode && root.hotspotPassword !== ""
            Layout.alignment: Qt.AlignHCenter
            spacing: Style.space(12)

            Text {
              textFormat: Text.PlainText
              text: root.hotspotOverlayPasswordVisible ? root.hotspotPassword : "Show password"
              color: "white"
              opacity: root.hotspotOverlayPasswordVisible ? 0.95 : 0.6
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.hotspotOverlayPasswordVisible = !root.hotspotOverlayPasswordVisible
              }
            }

            Text {
              textFormat: Text.PlainText
              text: "•"
              color: Qt.rgba(1, 1, 1, 0.3)
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              textFormat: Text.PlainText
              text: root.hotspotPasswordCopied ? "󰄬 Copied!" : "󰆏 Copy"
              color: root.hotspotPasswordCopied ? Commons.Color.accent : Qt.rgba(1, 1, 1, 0.75)
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.bold: root.hotspotPasswordCopied

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.copyHotspotPassword()
              }
            }
          }

          Text {
            textFormat: Text.PlainText
            visible: root.hotspotQrShowingCode && root.hotspotPassword === ""
            text: "Open network (no password)"
            color: Qt.rgba(1, 1, 1, 0.55)
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            Layout.alignment: Qt.AlignHCenter
            horizontalAlignment: Text.AlignHCenter
          }
        }
      }
    }
  }
}
