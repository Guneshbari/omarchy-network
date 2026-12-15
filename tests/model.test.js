"use strict";

const { describe, it } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const Model = require("../Model.js");

const REPO_ROOT = path.resolve(__dirname, "..");

describe("Network and band parsers", () => {
  it("parses connected status lines and handles defaults", () => {
    assert.deepEqual(Model.parseNetworkStatus("wifi\tHomeNet\t84\t5180\r\n"), {
      kind: "wifi",
      label: "HomeNet",
      signalStrength: 84,
      frequency: "5180",
    });

    assert.deepEqual(Model.parseNetworkStatus(""), {
      kind: "disconnected",
      label: "",
      signalStrength: -1,
      frequency: "",
    });
  });

  it("parses key-value lines and band status", () => {
    const raw = [
      "iface\twlan0",
      "type\twifi",
      "band\t5",
      "selected\tauto",
      "available\t2.4 5 6",
    ].join("\n");

    const kv = Model.parseKeyValue(raw);
    assert.equal(kv.iface, "wlan0");
    assert.equal(kv.available, "2.4 5 6");

    assert.deepEqual(Model.parseBandStatus(raw), {
      band: "5",
      selected: "auto",
      available: ["2.4", "5", "6"],
    });
    assert.equal(Model.bandSectionTitle("auto", "5"), "WI-FI BAND: 5GHZ");
    assert.equal(Model.bandSectionTitle("5", "5"), "WI-FI BAND");
    assert.equal(Model.bandLabel("auto"), "Auto");
    assert.equal(Model.bandLabel("2.4"), "2.4ghz");
    assert.equal(Model.bandTooltip("auto"), "Let Wi-Fi pick the band");
    assert.equal(Model.bandTooltip("5"), "Stay on 5ghz");
  });

  it("formats header speed, frequency, and ethernet header details", () => {
    assert.equal(Model.formatHeaderSpeed(1000), "1gbit");
    assert.equal(Model.formatHeaderSpeed(2500), "2.5gbit");
    assert.equal(Model.formatHeaderSpeed(100), "100mbit");
    assert.equal(Model.formatHeaderSpeed(-1), "");

    assert.equal(Model.formatHeaderFreq(2437), "2.4ghz");
    assert.equal(Model.formatHeaderFreq(5180), "5ghz");
    assert.equal(Model.formatHeaderFreq(6115), "6ghz");
    assert.equal(Model.formatHeaderFreq(0), "");

    assert.equal(Model.headerDetail({ type: "ethernet", speed: 1000 }), "1gbit");
    assert.equal(Model.headerDetail({ type: "wifi", speed: 866 }), "");
  });
});

describe("SSID decoding and display sanitization", () => {
  it("decodes iw hex escapes cleanly and preserves invalid escapes verbatim", () => {
    assert.equal(Model.decodeIwSsid("Coffee\\x20Shop"), "Coffee Shop");
    assert.equal(Model.decodeIwSsid("Net\\xe2\\x98\\x85"), "Net★");
    assert.equal(Model.decodeIwSsid("Ctrl\\x00Name"), "Ctrl\\x00Name");
    assert.equal(Model.decodeIwSsid("Bad\\xzzEscape"), "Bad\\xzzEscape");
  });

  it("strips control and bidi override characters in displayText", () => {
    const dirty = "Corp\u0007Net\u202Eevil\u007F";
    assert.equal(Model.displayText(dirty), "CorpNetevil");
  });
});

describe("Wi-Fi row mapping, sorting, and failure reasons", () => {
  it("prioritizes connected then known then descending signal and caps rows at MAX_WIFI_ROWS", () => {
    const raw = [];
    for (let i = 0; i < 165; i++) {
      raw.push({
        name: `Net-${i}`,
        signalStrength: i / 200,
        connected: i === 5,
        known: i === 5 || i === 10,
        security: 1,
      });
    }

    const rows = Model.sortWifiRows(raw.map((n) => Model.wifiRow(n)));

    assert.equal(rows.length, Model.MAX_WIFI_ROWS);
    assert.equal(rows[0].ssid, "Net-5");
    assert.equal(rows[0].connected, true);
    assert.equal(rows[1].ssid, "Net-10");
    assert.equal(rows[1].known, true);
    assert.equal(rows[1].signal, 5);
    assert.ok(rows[2].signal >= rows[3].signal);
  });

  it("maps failure reasons and passphrase reprompting accurately", () => {
    const reasons = {
      NoSecrets: 1,
      WifiAuthTimeout: 2,
      WifiNetworkLost: 3,
      WifiClientDisconnected: 4,
      WifiClientFailed: 5,
    };

    assert.equal(Model.requiresCredentials(1, 0, 99), true);
    assert.equal(Model.requiresCredentials(0, 0, 99), false);
    assert.equal(Model.networkFailureReason(reasons.NoSecrets, true, reasons), "Passphrase required");
    assert.equal(Model.networkFailureReason(reasons.WifiAuthTimeout, true, reasons), "Wrong password");
    assert.equal(Model.networkFailureReason(reasons.WifiAuthTimeout, false, reasons), "Failed to connect");
    assert.equal(Model.shouldRepromptPassphrase(reasons.WifiAuthTimeout, true, reasons), true);
    assert.equal(Model.shouldRepromptPassphrase(reasons.WifiNetworkLost, true, reasons), false);
  });

  it("validates enterprise server domains strictly", () => {
    assert.equal(Model.isValidServerDomain("radius.university.edu"), true);
    assert.equal(Model.isValidServerDomain("auth-01.corp.example.com"), true);
    assert.equal(Model.isValidServerDomain("localhost"), false);
    assert.equal(Model.isValidServerDomain(".example.com"), false);
    assert.equal(Model.isValidServerDomain("bad host.com"), false);
    assert.equal(Model.isValidServerDomain(""), false);
  });
});

describe("Throughput, ping telemetry, and QR matrix parsing", () => {
  it("computes delta rates safely and ignores first sample", () => {
    const t0 = Model.throughputState(
      { prevIface: "", prevSampleTime: 0, prevRxBytes: 0, prevTxBytes: 0 },
      { iface: "wlan0", rx_bytes: 1000, tx_bytes: 500 },
      1000
    );
    assert.equal(t0.downloadRate, 0);
    assert.equal(t0.uploadRate, 0);

    const t1 = Model.throughputState(
      t0,
      { iface: "wlan0", rx_bytes: 3048, tx_bytes: 1524 },
      1002
    );
    assert.equal(t1.downloadRate, 1024);
    assert.equal(t1.uploadRate, 512);
    assert.equal(Model.formatBytes(1536), "1.5 KB");
    assert.equal(Model.formatRate(1024), "1.0 KB/s");
  });

  it("tracks rolling ping window and packet loss percentage", () => {
    let s = Model.pingLatencyState({ pingIface: "wlan0", routerPingSamples: [], internetPingSamples: [] }, { iface: "wlan0", internet_ping_ms: "24.6" }, 5, 3);
    s = Model.pingLatencyState(s, { iface: "wlan0", internet_ping_ms: "-1" }, 5, 3);
    s = Model.pingLatencyState(s, { iface: "wlan0", internet_ping_ms: "26.0" }, 5, 3);

    assert.equal(s.internetPingPacketLoss, 33);
    assert.equal(Math.round(s.internetPingLatency * 10) / 10, 25.3);
    assert.equal(Model.formatPacketLoss(s.internetPingPacketLoss), "33%");
    assert.equal(Model.formatPingLatency(s.internetPingLatency), "25 ms");
  });

  it("validates binary QR matrix output", () => {
    assert.deepEqual(Model.parseQrMatrix("101\n010\n101\n"), {
      rows: ["101", "010", "101"],
      size: 3,
    });
    assert.deepEqual(Model.parseQrMatrix("101\n01\n"), { rows: [], size: 0 });
    assert.deepEqual(Model.parseQrMatrix("102\n010\n101\n"), { rows: [], size: 0 });
  });
});

describe("Embedded script security and regression invariants", () => {
  it("never passes secrets on command line arguments in embedded scripts", () => {
    assert.match(Model.enterpriseConnectScript, /IFS= read -r pw/);
    assert.match(Model.enterpriseConnectScript, /IFS= read -r identity/);
    assert.match(Model.enterpriseConnectScript, /nmcli connection edit uuid "\$u"/);

    assert.match(Model.hotspotApplyScript, /IFS= read -r pwd/);
    assert.match(Model.hotspotApplyScript, /nmcli connection edit uuid "\$con_uuid"/);
    assert.match(Model.hotspotApplyScript, /pkexec bash -s create-ap-root start "\$dev" "\$uplink" "\$gw" "\$dhcp_dns" "\$hostapd_n" "\$ht_capab" "\$freq_band" "\$ssid"/);
    assert.doesNotMatch(Model.hotspotApplyScript, /--config "\$cap_conf"/);
    assert.doesNotMatch(Model.hotspotApplyScript, /pkexec bash -c/);

    assert.match(Model.hotspotQrScript, /IFS= read -r pwd/);
    assert.match(Model.createApRootHelper, /rundir=\/run\/create_ap/);
    assert.match(Model.createApRootHelper, /build_root_config/);
    assert.match(Model.createApRootHelper, /DAEMON_PIDFILE=/);
    assert.match(Model.createApRootHelper, /DAEMON_LOGFILE=\/dev\/null/);
    assert.doesNotMatch(Model.createApRootHelper, /\/tmp\/create_ap\./);
  });

  it("matches Panel.qml Qt 6.12 Commons.Color qualification and keeps no dead headerHasDisconnect", () => {
    const qml = fs.readFileSync(path.join(REPO_ROOT, "Panel.qml"), "utf8");
    assert.match(qml, /^import qs\.Commons as Commons/m);
    assert.doesNotMatch(qml, /(^|[^A-Za-z0-9_.])Color\./m);
    assert.doesNotMatch(qml, /headerHasDisconnect/);
    assert.match(qml, /stdinEnabled = false/);
  });

  it("enforces Omarchy 4.6 Panel.qml architecture, ShellIpc, theming, and EOF lifecycle regressions (REG-01..08)", () => {
    const qml = fs.readFileSync(path.join(REPO_ROOT, "Panel.qml"), "utf8");

    // REG-01: Lazy KeyboardPanel content loader
    assert.match(qml, /focusTarget:\s*panel\.loadedContent/);
    assert.match(qml, /contentHeight:\s*panel\.fittedContentHeight\(panel\.loadedContentHeight\)/);
    assert.match(qml, /content:\s*PanelKeyCatcher\s*\{[\s\S]*?property alias heroMeta:\s*heroMeta/);

    // REG-02: Null-safe bar helpers and zero unguarded UI bar references
    assert.match(qml, /readonly property color panelForeground:\s*root\.bar \? root\.bar\.foreground : Commons\.Color\.foreground/);
    assert.match(qml, /readonly property string panelFontFamily:\s*root\.bar \? root\.bar\.fontFamily : Style\.font\.family/);
    assert.match(qml, /readonly property color panelUrgent:\s*root\.bar \? root\.bar\.urgent : Commons\.Color\.urgent/);
    const nonHelperLines = qml
      .split(/\r?\n/)
      .filter((line) => !/readonly property .*root\.bar \? root\.bar\./.test(line))
      .join("\n");
    assert.doesNotMatch(nonHelperLines, /root\.bar\.(foreground|fontFamily|urgent)\b/);

    // REG-03: ShellIpc migration instead of raw IpcHandler
    assert.match(qml, /ShellIpc\s*\{\s*target:\s*"community\.network"/);
    assert.match(qml, /ShellIpc\s*\{\s*target:\s*"omarchy\.network"/);
    assert.doesNotMatch(qml, /\bIpcHandler\s*\{/);

    // REG-05: Summoned helper plugins preserved
    assert.match(qml, /root\.bar\.shell\.summon\("omarchy\.wifiqr"/);
    assert.match(qml, /root\.bar\.shell\.summon\("omarchy\.speedtest"/);

    // REG-06: Native hotspot TextField controls and themed urgent error color
    const hotspotSsidMatch = qml.match(/id:\s*hotspotSsidField[\s\S]*?id:\s*hotspotPasswordField[\s\S]*?hotspotBandRow/);
    assert.ok(hotspotSsidMatch, "Expected hotspot form fields block in Panel.qml");
    assert.doesNotMatch(hotspotSsidMatch[0], /background:\s*Rectangle\s*\{/);
    assert.doesNotMatch(hotspotSsidMatch[0], /echoMode:/);
    assert.match(hotspotSsidMatch[0], /password:\s*true/);
    assert.match(hotspotSsidMatch[0], /revealed:\s*root\.hotspotPasswordVisible/);
    assert.doesNotMatch(qml, /#ff6b6b/i);

    // REG-07: Hardware-gated wired controls and truthful empty state
    assert.match(qml, /readonly property bool hasWiredHardware:\s*wiredDeviceName !== "" \|\| !!wiredDevice/);
    assert.match(qml, /No Ethernet adapter detected/);

    // REG-08: Explicit stdinEnabled enable/write/EOF close lifecycle on secret processes
    for (const procId of ["enterpriseConnect", "hotspotApplyProc", "hotspotQrProc"]) {
      const re = new RegExp(`id:\\s*${procId}[\\s\\S]*?\\n\\s{2}\\}`, "m");
      const block = qml.match(re);
      assert.ok(block, `Expected Process block for ${procId}`);
      assert.match(block[0], /stdinEnabled:\s*false/);
      assert.match(block[0], /if \(stdinEnabled\) \{[\s\S]*?write\([\s\S]*?stdinEnabled = false/);
      assert.match(qml, new RegExp(`${procId}\\.stdinEnabled = true`));
    }
  });

  it("includes Wi-Fi rescan refresh button and hotspot edit passphrase visibility toggle", () => {
    const qml = fs.readFileSync(path.join(REPO_ROOT, "Panel.qml"), "utf8");

    // Wi-Fi refresh button and rescan lifecycle
    const refreshMatch = qml.match(/id:\s*wifiRefreshBtn[\s\S]*?onClicked:\s*root\.refresh\(true\)/);
    assert.ok(refreshMatch, "Expected wifiRefreshBtn calling root.refresh(true)");
    assert.match(refreshMatch[0], /iconSpinning:\s*root\.scanning/);
    assert.match(qml, /if \(t === "r" \|\| t === "R"\) root\.refresh\(true\)/);
    assert.match(qml, /if \(!scanRestart\.running && !scanDone\.running && !wifiRescanProc\.running\) \{\s*scanning = false\s*\}/);
    assert.match(qml, /id:\s*wifiRescanProc\b/);
    assert.match(qml, /wifiRescanProc\.command = [\s\S]*?\["nmcli",\s*"device",\s*"wifi",\s*"rescan"/);

    // Hotspot edit passphrase visibility toggle
    const hotspotEditPwdMatch = qml.match(/id:\s*hotspotPasswordField[\s\S]*?id:\s*hotspotEditPwdEyeBtn[\s\S]*?hotspotBandRow/);
    assert.ok(hotspotEditPwdMatch, "Expected hotspotEditPwdEyeBtn next to hotspotPasswordField");
    assert.match(hotspotEditPwdMatch[0], /trailingPadding:/);
    assert.match(hotspotEditPwdMatch[0], /onClicked:\s*root\.hotspotPasswordVisible = !root\.hotspotPasswordVisible/);
  });
});
