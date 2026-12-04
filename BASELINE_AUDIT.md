# Baseline Release-Readiness Audit (`v1.2.0` -> `v1.3.0`)

- **Repository**: `Guneshbari/omarchy-network`
- **Plugin ID**: `community.network`
- **Base branch & commit audited**: `main` at `770ee55` (`770ee55e0cbe5291acd9191df943d3db6b9f2d1f`)
- **Prior release tag compared**: `v1.2.0` (`41b85f8`)
- **Audit environment**: Omarchy `4.6.0.r8813.g12955d1-1`, Qt `6.12.1-1` (`qt6-base`, `qt6-declarative`), `quickshell 0.3.2.r7.g2b4501a-15`, `networkmanager 1.58.1-3`, `qmllint 1.0`, `node v26.14.0`, `Python 3.14.10`, `jq-1.8.2`
- **Scope exclusion**: WireGuard / PR #3 / VPN features are explicitly excluded from `v1.3.0`.

---

## 1. Tracked Source Inventory (Baseline `770ee55`)

| File | Kind | Role / Notes |
| --- | --- | --- |
| `manifest.json` | Manifest JSON | Plugin metadata (`schemaVersion: 1`, `id: community.network`, `version: 1.2.0`, `kinds: ["bar-widget"]`, `entryPoints.barWidget: Panel.qml`, `barWidget.defaultSection: "right"`). |
| `Panel.qml` | QML UI & controller | 4,467 lines. Main bar widget & dropdown panel (`Wi-Fi`, `Hotspot`, `Wired` tabs, global DNS bar, header actions, speed/throughput/ping details, QR overlay window). |
| `Model.js` | JavaScript logic & embedded bash helpers | 1,370 lines. Pure parsers/formatters + embedded shell scripts (`wiredQueryScript`, `wiredApplyScript`, `hotspotQueryScript`, `hotspotApplyScript`, `hotspotQrScript`, `enterpriseConnectScript`, `createApRootHelper`, `installRepeaterScript`). Dual QML import + CommonJS `module.exports`. |
| `scripts/validate.sh` | Bash validator | Pre-PR validation script (`check_required_files`, `check_manifest`, `check_omarchy`, `check_qml`, `check_js`, `check_tracked_safety`). |
| `scripts/install-repeater.sh` | Bash installer | Standalone verified `create_ap` installer (pinned upstream commit `63c2168626a0b13015913d52d5dbd5e1d91a7fb6`, SHA-256 checked, patched `/tmp/create_ap.` -> `/run/create_ap/create_ap.`, verified patched SHA `71f675c9...`). |
| `scripts/verify-create-ap.sh` | Bash checksum verifier | Downloads pinned upstream `create_ap`, verifies upstream SHA-256 and post-patch SHA-256 against `Model.js`. |
| `README.md` | Documentation | User installation, keybindings, dependencies, security model, troubleshooting. |
| `CONTRIBUTING.md` | Security & dev policy | Authoritative threat model and shell/QML rules (unsandboxed process, no secrets in argv, root-owned `/run/create_ap`, no `pkill`/`killall`, single Quickshell instance, finite timeouts). |
| `.github/pull_request_template.md` | PR checklist | Manual verification & security checklist for PR authors. |
| `.gitignore` | Git ignore rules | `*~`, `*.swp`, `*.swo`, `.DS_Store`. |
| `LICENSE` | License | MIT License. |
| `preview.png` | Asset | Marketplace / README preview image. |
| `screenshots/panel.png` | Screenshot | Panel screenshot. |
| `screenshots/hotspot_edit.png` | Screenshot | Hotspot settings edit screenshot. |
| `screenshots/hotspot_qr.png` | Screenshot | Hotspot QR overlay screenshot. |

---

## 2. Release History Analysis (`v1.2.0` -> `770ee55`)

Fourteen commits landed on `main` after tag `v1.2.0` (`41b85f8`):

| Commit | Summary | Release Relevance |
| --- | --- | --- |
| `e5cafa7` | Finalize v1.2.0 release metadata & initial docs | Baseline v1.2.0 release point |
| `cdf53c9` | Enforce mandatory server domain constraint (`802-1x.domain-suffix-match`) on WPA-Enterprise PEAP | Security hardening already on `main` |
| `f0e131b` | Add `CONTRIBUTING.md` security & development policy | Governance already on `main` |
| `00e224e` | Add `.github/pull_request_template.md` | Contributor workflow already on `main` |
| `b000dae` | Add `scripts/validate.sh` pre-PR validator | Early validator baseline |
| `0544110` | Harden ethernet detection (`ethDetectFunction`), UI method switching, and validation script | Reliability fix already on `main` |
| `78c61f1` | Harden dnsmasq lease inspection, `PlainText` rendering, enable 802.11n | Security/performance fix already on `main` |
| `d829757` | Install verified standalone `create_ap` (avoiding `linux-wifi-hotspot` Polkit nopasswd rule) + `verify-create-ap.sh` | Critical security fix already on `main` |
| `a9210ea` | Bounded Wayland clipboard paste (`pasteProc` 1s/2KiB), SSID `displayText` control-char sanitization, enterprise identity via stdin | Security hardening already on `main` |
| `ecaa08f` | Move `create_ap` runtime state from `/tmp` to `/run/create_ap` + `createApRootHelper` ownership/PID verification | Critical security fix already on `main` |
| `c1be90a` / `ca623b2` | Cap `TextField` input with `maximumLength` (PR #4) | Input safety fix already on `main` |
| `17bd9c2` | Organize panel into compact `Wi-Fi` / `Hotspot` / `Wired` tabs, global fixed `DNS PROVIDER`, standalone `scripts/install-repeater.sh` | UX & launcher escaping fix already on `main` |
| `770ee55` | Single-line Polkit `pkexec bash -s` prompt (prevent script body shown in Polkit prompt) + Qt 6.12 `Commons.Color.*` qualification | Compatibility & Polkit UX fix already on `main` |

**Baseline Tool Verification on `770ee55`**:
- `omarchy plugin validate .`: exited `0` (passed).
- `qmllint -I /usr/share/omarchy/shell Panel.qml`: exited `0` (zero errors).
- `OMARCHY_PATH=/usr/share/omarchy bash scripts/validate.sh`: 6 passed, 0 warnings, 0 failures.

---

## 3. External Dependencies & Executables

- **Core Shell / Omarchy runtime**: `quickshell`, `omarchy-shell`, `omarchy-network-status`, `omarchy-network-band`, `omarchy-dns`, `omarchy-launch-tui`, `omarchy-launch-floating-terminal-with-presentation`.
- **System / Network tools**:
  - **Required / expected**: `nmcli` (`networkmanager`), `jq`, `iw`, `ip` (`iproute2`), `ss` (`iproute2`), `uuidgen` (`util-linux`), `timeout` (`coreutils`), `bash`.
  - **Optional / feature-specific**:
    - `qrencode` (Hotspot Wi-Fi QR code overlay)
    - `wl-copy` & `wl-paste` (`wl-clipboard`, bounded clipboard paste and sensitive password copy)
    - `pkexec` (`polkit`), `hostapd`, `dnsmasq`, `iptables`, `curl`, `sha256sum`, `sudo`, `pacman` (Repeater / `create_ap` standalone installation & privileged execution via `/usr/local/bin/create_ap`).
    - `nmtui` (`networkmanager`, advanced wired editor button).

---

## 4. Prioritized Audit Findings

### F-01 [High — Reliability / Wrong-Profile Mutation]: Duplicate Profile Name Ambiguity in Wired & Hotspot Scripts (`Model.js`, `Panel.qml`)
- **Location**: `Model.js` `wiredQueryScript` (lines 549–581), `wiredApplyScript` (lines 585–671), `hotspotQueryScript` (lines 724–746), `hotspotApplyScript` (lines 870–990, 1185), `hotspotQrScript` (lines 1197–1216); `Panel.qml` `wiredConnectionUuid` / `hotspotUuid` handling.
- **Detail**:
  1. `wiredQueryScript` finds `con_uuid` accurately by active/device match, resolves `con`, and then runs `nmcli connection show id "$con"` without returning `uuid`. If multiple profiles share `"Wired connection 1"`, `wiredQueryScript` and `wiredApplyScript` (`nmcli connection modify uuid` after `nmcli -g connection.uuid connection show id "$con" | head -n 1`) can inspect or modify a different profile than the active or interface-bound one. Creation in `wiredApplyScript` also omits an explicit UUID and `connection.type` verification.
  2. `hotspotQueryScript` finds `uuid` for `802-11-wireless.mode == "ap"`, resolves `con`, and reverts to `nmcli connection show id "$con"`. `hotspotApplyScript` uses `id "$con"` everywhere (`nmcli connection show id`, `con modify id`, `con down id`, `con up id`) and `NAME,ACTIVE` match on `$con`, risking modifying or bringing down a non-AP station profile that happens to share the name `"Hotspot"`. `hotspotQrScript` also resolves `con` by UUID then reverts to `id "$con"`.
- **Remediation**: Thread `uuid` cleanly from query JSON -> `Panel.qml` -> apply/QR scripts (falling back safely to AP/ethernet UUID resolution + `uuidgen` on creation when empty or mismatched), validate UUID syntax & `connection.type`/`802-11-wireless.mode`, and operate on `uuid "$con_uuid"` consistently.

### F-02 [Medium — Reliability]: Silently Swallowed Errors (`|| true`) in Wired Activation and Hotspot Apply/Stop (`Model.js`)
- **Location**: `Model.js` lines 663, 668 (`wiredApplyScript`), 924, 966, 968 (`hotspotApplyScript`).
- **Detail**:
  1. `wiredApplyScript` ignores exit status on `nmcli connection up uuid "$uuid" ... >/dev/null 2>&1 || true`, allowing the UI to display `"Applied"` even when bringing up the updated connection fails.
  2. `hotspotApplyScript` swallows `nmcli con modify ... || true`, `pkexec ... stop || true`, and `nmcli con down ... || true`. If Polkit authorization is cancelled/denied on `stop`, or `nmcli con modify` / `con down` fails when active, the script exits `0` and misleads the user.
- **Remediation**: Capture error output via `nm_error` and propagate failures with non-zero exit codes whenever modifying a profile, activating a wired profile, stopping `create_ap`, or tearing down an active NM AP profile fails.

### F-03 [Medium — Security / Lifecycle Race]: Late `hotspotProc` Response Can Repopulate Cleared Password After Panel Close (`Panel.qml`)
- **Location**: `Panel.qml` lines 578–583 (`onOpenedChanged`) vs lines 1233–1270 (`updateHotspot`).
- **Detail**: When the panel closes (`!hotspotQrOpen`), `onOpenedChanged` clears `root.hotspotPassword = ""` and `root.hotspotDraftPassword = ""`. However, an in-flight `hotspotProc` started before close can finish afterwards and unconditionally assign `root.hotspotPassword = data.password || ""` (and `root.hotspotDraftPassword = root.hotspotPassword` while `!hotspotEditing`), re-hydrating the plaintext hotspot PSK in memory while both panel and QR overlay are closed.
- **Remediation**: Gate retaining `data.password` in `updateHotspot` on `root.opened || root.hotspotQrOpen` (otherwise store `""`).

### F-04 [Medium — Reliability]: `clipboardProc` Leaves Stdin Open and Lacks Overlap Guard (`Panel.qml`)
- **Location**: `Panel.qml` lines 723–734 (`clipboardProc`) and 823–828 (`copyToClipboard`).
- **Detail**: `clipboardProc` writes `textToCopy` in `onStarted` without clearing `stdinEnabled = false` to send EOF to `wl-copy`, and `copyToClipboard` unconditionally sets `clipboardProc.running = true` without checking `clipboardProc.running` or resetting `clipboardProc.stdinEnabled = true`. Under Quickshell `Process`, keeping stdin open can stall EOF-driven clipboard copies.
- **Remediation**: Reset `stdinEnabled = true` in `copyToClipboard` (with `if (!value || clipboardProc.running) return`), set `stdinEnabled = false` after `write(textToCopy)`, and reset `stdinEnabled = false` / `textToCopy = ""` cleanly on `onExited`.

### F-05 [Medium — Reliability]: Unbounded Process Execution in `wiredProc` & `hotspotProc` (`Panel.qml`)
- **Location**: `Panel.qml` lines 1117–1122 (`refreshWired`), 1272–1277 (`refreshHotspot`), 1690–1697 (`wiredProc`), 1723–1730 (`hotspotProc`).
- **Detail**: `CONTRIBUTING.md` requires finite timeouts on background commands so one wedged `nmcli`/`iw` call does not leave `.running === true` permanently blocking refreshes. Both query processes run `["bash", "-c", ...]` with no timeout wrapper.
- **Remediation**: Wrap `wiredProc` and `hotspotProc` commands with `["timeout", "10s", "bash", "-c", ...]`.

### F-06 [Low — Validation / Manifest Enforcement Gaps]: `scripts/validate.sh` and Missing CI/Tests (`scripts/validate.sh`)
- **Location**: `scripts/validate.sh` (lines 1–236).
- **Detail**:
  1. `manifest.json` validation does not check `schemaVersion` integer `=== 1`, semver `version`, required string metadata (`name`, `author`, `license`, `description`), `id` regex (`^[A-Za-z0-9][A-Za-z0-9._-]*$`), `omarchy.*` reservation, `kind -> entryPoint` required mapping, `barWidget.defaultSection` allowed values, or symlinks inside the plugin directory.
  2. Does not syntax-check shell scripts (`bash -n` on `scripts/*.sh` or extracted scripts in `Model.js`), does not verify `scripts/install-repeater.sh` parity (`+x` mode & content parity with `Model.installRepeaterScript`), does not scan untracked non-ignored files for secrets/`pkill`/`killall`, and treats missing optional tools as warnings without an explicit `SKIPPED` counter.
  3. Zero automated regression tests (`tests/`) and no `.github/workflows/ci.yml`.
- **Remediation**: Upgrade `scripts/validate.sh`, add `tests/` with mocked system tools, and add `.github/workflows/ci.yml`.

### F-07 [Low — Performance & Subprocess Hygiene]: Redundant Subprocess Spawns & Awk Shell Interpolation (`Model.js`)
- **Location**: `Model.js` lines 570–573 (`wiredQueryScript`), 681–684 (`hotspotQueryScript`), 757–759 (`hotspotQueryScript`).
- **Detail**:
  1. `wiredQueryScript` invokes 4 sequential `nmcli -g` commands instead of one combined `nmcli -g ipv4.method,ipv4.addresses,ipv4.gateway,ipv4.dns connection show uuid "$con_uuid"`.
  2. `hotspotQueryScript` runs two `grep` calls per `.policy` file inside `/usr/share/polkit-1/actions/*.policy` instead of a single `grep -lZE ... | while IFS= read -r -d ""`.
  3. `hotspotQueryScript` passes `$lease_files` into an awk `cmd = "cat " leasefiles ...` command string rather than reading validated lease paths directly with awk `getline`.
- **Remediation**: Consolidate the `nmcli` and `grep` invocations and iterate lease files natively inside `awk` `BEGIN` (using bash `shopt -s nullglob` to expand both `/run/create_ap/.../dnsmasq.leases` and `/var/lib/NetworkManager/dnsmasq-*.leases` safely).

### F-08 [Medium — Correctness]: Unescaped Double Quote in `hotspotQrScript` (`Model.js`)
- **Location**: `Model.js` line 1223 (`escape_wifi_qr`).
- **Detail**: `value=${value//"/"\\"}` treated `"` as bash quoting rather than a literal double-quote pattern inside parameter expansion, leaving `"` unescaped in `WIFI:T:WPA;...;;` QR payloads when an SSID or passphrase contained a double quote.
- **Remediation**: Fix parameter expansion escaping to `value=${value//\"/\\\"}` (`'  value=${value//\\"/\\\\\\"}; '`) and verify with mocked `qrencode` payload assertions.

### F-09 [Low — Dead Code]: Unused Property `headerHasDisconnect` (`Panel.qml`)
- **Location**: `Panel.qml` line 199.
- **Detail**: `readonly property bool headerHasDisconnect: false` has zero readers anywhere in `Panel.qml`.
- **Remediation**: Remove the unused property cleanly.

### F-10 [Medium — Documentation Drift]: Stale `README.md` References vs Current Standalone Repeater & Tabbed UI (`README.md`)
- **Location**: `README.md` lines 24–33, 55–85, 118–159.
- **Detail**:
  1. `README.md` still directs users to the old `linux-wifi-hotspot` AUR snapshot/PKGBUILD installation method (`09f15942...`), contradicting the `v1.2.0`+ standalone `scripts/install-repeater.sh` implementation (`63c21686...`, `/usr/local/bin/create_ap`, `/run/create_ap`).
  2. Omits documentation for the compact 3-tab layout (`Wi-Fi`, `Hotspot`, `Wired`), common fixed `DNS PROVIDER` selector, `Left`/`Right` tab switching, additional runtime commands (`uuidgen`, `timeout`, `ss`, `iw`, `iproute2`, `hostapd`, `dnsmasq`, `sudo`, `pkexec`), and troubleshooting / verification boundaries.
- **Remediation**: Rewrite outdated sections in `README.md` and create `CHANGELOG.md` and `RELEASE_READINESS.md`.

---

## 5. Risk Classification & Remediation Plan

| Priority | Finding(s) | Risk if Unfixed | Planned Remediation |
| --- | --- | --- | --- |
| P0 | F-01, F-02 | Applying/toggling wrong NM profile when duplicate names exist; false success UI on failed activate/stop | Pass & verify `uuid` across query/UI/apply scripts; propagate errors cleanly; cover in mocked tests |
| P1 | F-03, F-04, F-05 | Stale plaintext PSK retained after close; `wl-copy` hang/overlap; wedged query blocking poll | Gate password hydration on `opened \|\| hotspotQrOpen`; close stdin in `clipboardProc`; wrap query procs in `timeout 10s` |
| P1 | F-06 | Broken manifest fields, shell syntax bugs, or secret leaks missed pre-release; no automated CI | Harden `scripts/validate.sh` with strict schema/lint/parity/safety checks + mocked tests + GitHub Actions CI |
| P2 | F-07, F-08, F-09, F-10 | Minor polling overhead, unescaped `"` in QR payload, minor dead property, stale AUR instructions confusing users | Consolidate `nmcli`/`grep`/awk lease reading, fix `escape_wifi_qr` `"` escaping, drop `headerHasDisconnect`, update `README.md` + `CHANGELOG.md` + `RELEASE_READINESS.md`, bump `manifest.json` to `1.3.0` |
