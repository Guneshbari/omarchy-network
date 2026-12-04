# Release Readiness Report — `v1.3.0` (`community.network`)

- **Verdict**: `READY_WITH_DOCUMENTED_LIMITATIONS`
- **Repository**: `Guneshbari/omarchy-network`
- **Release branch**: `release/v1.3.0` (branched cleanly from `origin/main` at `770ee55e0cbe5291acd9191df943d3db6b9f2d1f`; `main` unmodified)
- **Target version**: `1.3.0` (`manifest.json` updated from `1.2.0` -> `1.3.0`; no git commits, tags, or releases created automatically)
- **Scope exclusion**: PR #3 / WireGuard / VPN support is excluded from `v1.3.0`.

---

## 1. Checks Run & Observed Results

| Check | Command | Outcome | Notes / Exact Scope |
| --- | --- | --- | --- |
| Comprehensive repository validator | `OMARCHY_PATH=/usr/share/omarchy bash scripts/validate.sh --require-runtime` | **PASSED** (`13 passed, 0 warnings, 0 failures, 1 skipped`) | `shellcheck` skipped locally (binary not installed on host; enabled in Ubuntu CI). |
| Omarchy plugin marketplace validation | `omarchy plugin validate .` | **PASS** (exit `0`, zero errors) | Executed on Omarchy `4.6.0.r8813.g12955d1-1`. |
| Qt 6.12 QML linter | `qmllint -I /usr/share/omarchy/shell Panel.qml` | **PASS** (exit `0`, zero errors) | Verified against `qt6-declarative 6.12.1-1` and installed Omarchy shell modules. |
| JavaScript syntax & embedded scripts | `node --check Model.js` + `bash -n` (9 embedded scripts) + parity check | **PASS** | Verified `Model.installRepeaterScript` parity with `scripts/install-repeater.sh` & `scripts/verify-create-ap.sh`. |
| Upstream `create_ap` supply-chain pin | `bash scripts/verify-create-ap.sh` | **PASS** | Upstream SHA `6ff2bde7...` and patched `/run/create_ap` SHA `71f675c9...` verified. |
| Node unit & invariant suite | `node --test tests/model.test.js` | **PASS** (`13 passed, 0 failed`) | Covers parsers, sanitizers, sorting, throughput/ping metrics, QR matrix, and secret-not-in-argv invariants. |
| Python mocked regression suite | `python3 -m unittest discover -s tests -p "test_*.py" -v` | **PASS** (`18 tests, OK`) | Uses mocked `nmcli`, `ip`, `iw`, `pkexec`, `qrencode`, `stat`, `uuidgen` + isolated sysfs/run dirs; zero host networking touched. |
| Git base integrity check | `git rev-parse main && git rev-parse origin/main` | **PASS** | Both remain untouched at `770ee55e0cbe5291acd9191df943d3db6b9f2d1f`. |

---

## 2. Remediations Implemented on `release/v1.3.0`

1. **Duplicate Profile Disambiguation, Stale-UUID Fail-Safe & Error Propagation (`Model.js`, `Panel.qml`)**:
   - Threaded explicit RFC 4122 UUIDs across `wiredQueryScript`, `wiredApplyScript`, `hotspotQueryScript`, `hotspotApplyScript`, `hotspotQrScript`, and `Panel.qml` (`wiredConnectionUuid`, `hotspotUuid`), validating profile type (`ethernet`) and wireless mode (`ap`) before mutating or activating, and failing safely when a previously supplied UUID becomes stale or invalid instead of falling back to name lookup.
   - Removed silent `|| true` failure swallowing on `wiredApplyScript` activation and `hotspotApplyScript` profile updates, `con down`, and Polkit `create-ap-root stop`.
2. **QR Quote Escaping Fix (`Model.js`)**:
   - Fixed bash parameter expansion in `escape_wifi_qr` (`hotspotQrScript`) so `"` characters in SSIDs or passphrases are escaped cleanly in `WIFI:T:WPA;...;;` QR payloads.
3. **Panel Lifecycle, Clipboard EOF, QR Overlay & Timeouts (`Panel.qml`)**:
   - Prevented in-flight `hotspotProc` responses arriving after closure from restoring cleared `hotspotPassword` state (`root.opened || root.hotspotQrOpen`), and set `root.hotspotQrOpen = true` before `root.close()` inside `summonHotspotQr()` so opening the QR overlay preserves `hotspotPassword` and displays the reveal/copy controls.
   - Updated `clipboardProc` / `copyToClipboard` to reject overlapping runs and clear `stdinEnabled = false` after writing so `wl-copy` receives EOF cleanly.
   - Bounded `wiredProc` and `hotspotProc` with `timeout 10s`.
   - Removed unused dead property `headerHasDisconnect`.
   - Updated `preview.png` and `screenshots/` (`panel.png`, `hotspot.png`, `hotspot_edit.png`, `wired.png`) to match the compact tabbed UI.
4. **Performance & Subprocess Hygiene (`Model.js`)**:
   - Consolidated `wiredQueryScript` property reads into one `nmcli -g` query, reduced Polkit action scanning to `grep -lZE`, and replaced awk `"cat " ...` shell interpolation with direct awk file `getline`.
5. **Marketplace Validation, CI, Tests, & Documentation**:
   - Hardened `scripts/validate.sh` with strict Omarchy manifest/entryPoint/`Panel.qml` parity checks, symlink rejection, installer parity, source safety scans, and explicit `SKIPPED` counters.
   - Added SHA-pinned `.github/workflows/ci.yml` (`ubuntu-latest`), offline mocked regression suites under `tests/`, `BASELINE_AUDIT.md`, `CHANGELOG.md`, updated `README.md`, and `manifest.json` (`1.3.0`).

---

## 3. Documented Verification Limits (Why `READY_WITH_DOCUMENTED_LIMITATIONS`)

The following real-system checks were **not** performed in this automated verification pass (consistent with `CONTRIBUTING.md` single-shell-instance and non-destructive testing rules) and should be smoke-tested manually on an Omarchy host before tagging `v1.3.0`:
- Live desktop reload (`omarchy restart shell`) verifying the updated `community.network` plugin (`~/.config/omarchy/plugins/community.network/` or branch checkout) opens cleanly in `quickshell` with zero runtime QML warnings in shell logs.
- Interactive GUI PolicyKit authentication dialog for `create-ap-root start` and `stop`.
- Real physical Wi-Fi radio repeater / AP broadcast, DHCP lease assignment to an external client, and 5 GHz `no-IR` hardware behavior.
- Real `nmcli` live Ethernet DHCP <-> Static switch and Enterprise PEAP association against physical infrastructure.
- Execution of `.github/workflows/ci.yml` on GitHub Actions `ubuntu-latest` (including `shellcheck`, which was skipped locally because `shellcheck` is not installed on this workstation).

---

## 4. Recommended Release Sign-Off Sequence

1. Review working tree diff (`git status` / `git diff`).
2. Sync local test copy or deploy `release/v1.3.0` to test live `omarchy restart shell` panel open/close, Ethernet apply, Hotspot toggle/QR, and Wi-Fi connect on target hardware.
3. Commit changes on `release/v1.3.0`, open PR to `main`, confirm `.github/workflows/ci.yml` passes cleanly on GitHub.
4. After merging to `main`, create annotated tag `v1.3.0` and publish GitHub release / marketplace update.
