# Network Manager with Wi-Fi Repeater & Hotspot for Omarchy

A compact, keyboard-driven Network bar widget and management popup for the [Omarchy](https://omarchy.org/) Linux desktop shell (compatible with Omarchy 4.5+ / 4.6+ and Qt 6.12). Organizes **Wi-Fi** (including Enterprise PEAP), **Hotspot / Repeater**, and **Wired Ethernet** IPv4 configuration into tabs underneath a persistent global **DNS Provider** selector. The Omarchy 4.6 integration uses the shell's lazy panel-content lifecycle and `ShellIpc` routing, with compatibility retained for the legacy `omarchy.network` IPC target.

![Network Manager Preview](preview.png)

<details>
<summary><b>📸 See additional screenshots</b></summary>

### Network Panel (Wi-Fi Tab)
![Network Panel](screenshots/panel.png)

### Hotspot / Repeater Tab
![Hotspot Tab](screenshots/hotspot.png)

### Hotspot SSID, Password & Band Configuration
![Hotspot Configuration](screenshots/hotspot_edit.png)

### Wired Ethernet IPv4 Configuration Tab
![Wired Ethernet Tab](screenshots/wired.png)

### Centered Hotspot / Repeater QR Code Sharing
![Hotspot QR Sharing Modal](screenshots/hotspot_qr.png)

</details>

---

## Highlights

- **Compact 3-Tab Layout + Persistent Global DNS**:
  - Dedicated **Wi-Fi**, **Hotspot**, and **Wired** tabs keep the popup narrow and well organized.
  - Persistent **DNS PROVIDER** bar (**DHCP**, **Cloudflare**, **Google**, **Custom**) stays fixed at the top for both Wi-Fi and Wired connections.
- **Simultaneous Wi-Fi Repeater & Standalone Hotspot AP**:
  - Share an active Wi-Fi link as a secondary virtual AP (repeater chaining) or bridge an active Wired uplink using a standalone verified `create_ap` build installed to `/usr/local/bin/create_ap`.
  - Falls back automatically to native NetworkManager AP (`shared`) mode when no upstream Wi-Fi/Ethernet repeater session is needed.
  - Live connected client counter and details (`dnsmasq.leases`, `/proc/net/arp`, `ip -4 neigh`, and `iw station dump`), plus regulatory `no-IR` firmware detection on 5 GHz channels.
  - Preconfigured alert warning if an insecure `linux-wifi-hotspot` / `create-ap` passwordless Polkit policy is detected.
- **Standalone Repeater Installer (`scripts/install-repeater.sh`)**:
  - One-click **Install Repeater** button fetches `create_ap` from pinned upstream commit `63c2168626a0b13015913d52d5dbd5e1d91a7fb6`, checks its upstream SHA-256, patches `/tmp/create_ap.` state paths to root-owned `/run/create_ap/create_ap.`, verifies the resulting SHA-256 against `Model.js`, installs `/usr/local/bin/create_ap` (`0755`, `root:root`), and offers to remove `linux-wifi-hotspot` if installed (avoiding `wihotspot-gui` and its passwordless Polkit policy).
- **Centered QR Code Sharing Overlay**:
  - High-contrast scannable QR overlay on `WlrLayer.Overlay` with inline **Show/Hide** password reveal and **Copy Password** (`wl-copy --sensitive`).
- **Wired Ethernet IPv4 Configuration**:
  - UUID-pinned Ethernet profile detection and live `reapply` (no unnecessary link drops) supporting **`<Automatic>` (DHCP)** and **`<Manual>` (Static IP / CIDR / Gateway / DNS)** plus quick `nmtui` launch (`n` / `N`).
- **Wi-Fi Management & Enterprise PEAP (802.1X)**:
  - Band pinning (`Auto`, `2.4 GHz`, `5 GHz`), throughput deltas (`KB/s`, `MB/s`), router/internet ping latency & packet-loss metrics, and mandatory server domain-suffix pinning (`802-1x.domain-suffix-match`) for PEAP.
- **Full Keyboard Accessibility**:
  - Navigate headers, DNS selector, tabs, and rows with Arrow keys or Vim bindings (`h`/`j`/`k`/`l`), `Tab`/`Shift+Tab`, `Enter`, and `Escape`.

---

## Installation

Install and enable the plugin via the Omarchy CLI:

```bash
omarchy plugin add https://github.com/Guneshbari/omarchy-network.git --enable
```

Add the widget to `~/.config/omarchy/shell.json`:

```json
{
  "bar": {
    "sections": {
      "right": [
        { "id": "community.network" }
      ]
    }
  }
}
```

Reload the shell:

```bash
omarchy restart shell
```

---

## Keyboard Navigation & IPC

| Key(s) | Context | Action |
|---|---|---|
| `Down` / `j` | Header / Panel | Move focus down across header actions, DNS bar, tab strip, and active tab content |
| `Up` / `k` | Header / Panel | Move focus back up toward previous controls |
| `Left` / `Right` or `h` / `l` | Header / DNS / Tab Strip / Buttons | Cycle header buttons, DNS providers, tabs, band pills, or action buttons |
| `Enter` / `Space` | Focused control | Activate focused button, switch tab, or toggle switch |
| `Tab` / `Down` | Form Fields | Advance to next input field or form action |
| `Shift+Tab` / `Up` | Form Fields | Return to previous input field |
| `Escape` | Form / Password Prompt / QR Modal | Cancel prompt or close modal |
| `Ctrl+V` / `Shift+Insert` | Editable fields | Bounded Wayland paste (`timeout 1 wl-paste | head -c 2048`) |
| `n` / `N` | Panel | Launch `nmtui` in a floating terminal |
| `h` / `H` | Panel | Toggle Wi-Fi Hotspot / Repeater on or off |
| `r` / `R` | Panel | Refresh network state and rescan Wi-Fi |
| `w` / `W` | Panel | Toggle Wi-Fi radio on or off |

### Global Shortcut & IPC Targets

Map `SUPER + CTRL + W` in `~/.config/hypr/bindings.lua`:

```lua
hl.unbind("SUPER + CTRL + W")
o.bind("SUPER + CTRL + W", "Network", "omarchy-shell shell toggle community.network")
```

Supported IPC commands:
- `omarchy-shell shell toggle community.network` — Toggle panel open/close
- `omarchy-shell community.network showHotspotQr` — Open centered Hotspot QR overlay
- `omarchy-shell community.network speedTest` — Open `omarchy.speedtest` overlay
- `omarchy-shell community.network toggleNetwork` — Toggle Wi-Fi radio on/off

---

## Dependencies

### Required Core Runtime

| Package / Binary | Purpose |
|---|---|
| `networkmanager` (`nmcli`, optional `nmtui`) | Wi-Fi profiles, 802.1X PEAP connections, native AP mode, Ethernet IPv4 settings |
| `iw` | Radio capability checks, operating band/frequency queries, AP station dumps |
| `jq` | Structured JSON serialization for wired and hotspot query helpers |
| `iproute2` (`ip`, `ss`) | Physical uplink detection, neighbor table lookup, DHCP UDP/67 listener verification |
| `util-linux` (`uuidgen`) | Deterministic RFC 4122 UUID generation for new Wi-Fi/Wired/Hotspot profiles |
| `coreutils` (`timeout`, `stat`, `sha256sum`) & `bash` | Bounded query execution, root-ownership checks, checksum verification |

### Feature-Specific / Optional Dependencies

| Package / Binary | Feature | Purpose & Privilege Scope |
|---|---|---|
| `qrencode` | Hotspot QR Overlay | Encodes escaped `WIFI:` payloads from stdin into scannable ASCII matrices |
| `wl-clipboard` (`wl-copy`, `wl-paste`) | Clipboard Copy & Paste | Copies sensitive passphrases (`--sensitive`) and bounds Wayland paste (`1s` / `2 KiB`) |
| `polkit` (`pkexec`), `sudo`, `curl`, `hostapd`, `dnsmasq`, `iptables`, `procps-ng` | Simultaneous Wi-Fi / Wired Repeater | Required by `scripts/install-repeater.sh` and `/usr/local/bin/create_ap` (`pkexec bash -s create-ap-root <start\|stop>`) |

---

## Security & Privilege Model

- **No Secrets in `argv`**: Wi-Fi PSKs, Enterprise PEAP passwords/identities, and Hotspot passphrases arrive via `stdin` (into `nmcli connection edit` or `qrencode`) or `0600` files inside `0700` temporary directories (`trap`-cleaned on exit). Passwords never appear in process arguments (`/proc/<pid>/cmdline`). When both the panel and QR overlay are closed, in-memory `hotspotPassword` state is cleared even if an in-flight background query finishes afterwards.
- **Root-Only Repeater State (`/run/create_ap`)**: Privileged hotspot operations use a single-line PolicyKit prompt (`pkexec bash -s create-ap-root start|stop`). `createApRootHelper` verifies that `/usr/local/bin` and `/usr/local/bin/create_ap` are regular root-owned non-group/world-writable files whose SHA-256 matches `Model.createApPatchedSha256` (`71f675c926e70211f814154068f56189917a7e967ed7f3db8153cb67c17c5ea2`), keeping all PID and runtime files in root-owned `/run/create_ap` instead of `/tmp`.
- **Supply-Chain Pinning**: Run `bash scripts/verify-create-ap.sh` anytime to independently re-download commit `63c2168626a0b13015913d52d5dbd5e1d91a7fb6`, apply the `/tmp` -> `/run/create_ap` transform, confirm the diff, and verify checksum agreement with `Model.js`.
- **UUID-Scoped Profile Mutation**: Wired and Hotspot queries and updates operate on validated profile UUIDs and verify `connection.type` / `802-11-wireless.mode` so duplicate profile names cannot mutate an unrelated connection.
- **Strict Input & Display Sanitization**: SSIDs shown in the UI strip C0/C1 control and bidi-override characters (`Model.displayText`), QML fields enforce `maximumLength` and `Text.PlainText`, and IPv4/CIDR/gateway/DNS/PEAP domain inputs are strictly validated in both QML and Bash.

---

## Validation & CI Scope

Run full local release/PR checks on an Omarchy system:

```bash
OMARCHY_PATH=/usr/share/omarchy bash scripts/validate.sh --require-runtime
```

What automated validation covers vs what requires live host hardware:
- **Covered offline / in GitHub CI (`ubuntu-latest`)**: `manifest.json` schema and `Panel.qml` parity, symlink checks, `node --check Model.js`, `bash -n` on all `.sh` files and all 9 embedded `Model.js` bash helpers, `scripts/install-repeater.sh` / `verify-create-ap.sh` parity, ShellCheck, `py_compile`, secret/path scans, Node unit tests (`tests/model.test.js`), and mocked Wired/Hotspot/PEAP regression suites (`tests/test_*.py`).
- **Covered locally on Omarchy host**: `omarchy plugin validate .` and `qmllint -I "$OMARCHY_PATH/shell" Panel.qml`.
- **Not automated in CI**: Live `quickshell` visual interaction, actual Polkit GUI authentication, real physical Wi-Fi adapter AP/STA channel concurrency, DHCP client association, and hardware regulatory `no-IR` behavior.

---

## Troubleshooting & Recovery

- **Inspect last repeater failure log**: Look at `~/.local/state/omarchy-network/hotspot-last.log` (saved on failure with `0600` permissions inside `0700` state directory).
- **Check why `create_ap` hash mismatch or warning appears**: Re-run **Install Repeater** in the panel or run `bash scripts/install-repeater.sh` and `bash scripts/verify-create-ap.sh`.
- **Hardware 5 GHz repeater restriction**: Many wireless drivers mark 5 GHz channels `no-IR` for AP initiation. Connect your upstream Wi-Fi to a 2.4 GHz channel (or use a Wired uplink) to start the repeater.
- **Recover from an orphaned hotspot AP or remove standalone `create_ap`**:
  ```bash
  sudo /usr/local/bin/create_ap --list-running
  sudo rm -f /usr/local/bin/create_ap
  ```

---

## Uninstallation

```bash
omarchy plugin disable community.network
omarchy plugin remove community.network
```

If you used `"omarchy.network"` previously, restore `"id": "omarchy.network"` in `~/.config/omarchy/shell.json` and run:

```bash
omarchy restart shell
```

---

## License

[MIT](LICENSE) © 2026 Gunesh Bari
