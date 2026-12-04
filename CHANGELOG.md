# Changelog

All notable changes to `community.network` (`omarchy-network`) are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/).

## [1.3.0] - Unreleased (Release Preparation)

This minor release prepares `community.network` for Omarchy Plugin Marketplace update verification, consolidating security and compatibility fixes landed after `v1.2.0` alongside targeted reliability, validation, CI, testing, and documentation improvements. WireGuard/VPN integration remains intentionally out of scope for `v1.3.0`.

### Security & Compatibility (Consolidated Since `v1.2.0` + `v1.3.0` Hardening)
- Enforce mandatory PEAP server domain-suffix pinning (`802-1x.domain-suffix-match`) and stdin credential/identity delivery for WPA-Enterprise connections.
- Replace AUR `linux-wifi-hotspot` installation with standalone verified `/usr/local/bin/create_ap` (`scripts/install-repeater.sh` + `scripts/verify-create-ap.sh`) moving runtime state from `/tmp` to root-owned `/run/create_ap`, checking SHA-256 and `/proc/<pid>/cmdline` ownership, and alerting when insecure `wihotspot-gui`/`create-ap` Polkit rules exist.
- Single-line `pkexec bash -s create-ap-root <start|stop>` invocation so Polkit prompts never leak multi-line shell code or paths needlessly.
- Qt 6.12 / Omarchy 4.5+ & 4.6+ compatibility (`import qs.Commons as Commons`, `Commons.Color.*`).
- Bounded Wayland clipboard paste (`timeout 1 wl-paste | head -c 2048`), sanitized SSID `displayText`, enforced `Text.PlainText` rendering, and capped `TextField` `maximumLength`.
- Prevent late `hotspotProc` responses from restoring cleared plaintext hotspot PSKs after panel and QR overlay closure, and set `hotspotQrOpen` before `close()` in `summonHotspotQr()` so opening the QR overlay preserves the reveal/copy password row.
- Fix bash parameter-expansion quote escaping in `escape_wifi_qr` (`hotspotQrScript`) so double quotes inside SSIDs or passphrases are escaped properly in `WIFI:` QR payloads.
- Update `preview.png` and `screenshots/` assets (`panel.png`, `hotspot.png`, `hotspot_edit.png`, `hotspot_qr.png`, `wired.png`) to reflect the compact 3-tab UI; sanitize displayed IP addresses, SSIDs, and QR imagery in the latest screenshot update.

### Reliability & UI
- Organize panel into compact `Wi-Fi`, `Hotspot`, and `Wired` tabs with a persistent common `DNS PROVIDER` selector across Wi-Fi and Wired modes.
- Disambiguate duplicate profile names in `wiredQueryScript`, `wiredApplyScript`, `hotspotQueryScript`, `hotspotApplyScript`, and `hotspotQrScript` using explicit RFC 4122 UUIDs (`uuidgen`) and profile type/mode checks, and fail safely when a previously supplied UUID is stale or invalid instead of falling back to name lookup.
- Propagate errors cleanly instead of swallowing activation, profile-modify, `con down`, and Polkit `stop` failures with `|| true`.
- Fix `clipboardProc` stdin EOF completion (`stdinEnabled = false` after write) and guard against overlapping clipboard copies.
- Enforce explicit `timeout 10s` bounds on `wiredProc` and `hotspotProc` background queries.
- Remove unused dead property `headerHasDisconnect` from `Panel.qml` and consolidate redundant `nmcli` / Polkit `grep` / `awk` subprocesses in `Model.js`.

### Tooling, CI, Testing, and Documentation
- Upgrade `scripts/validate.sh` with strict Omarchy manifest schema & `Panel.qml` parity checks, symlink rejection, embedded `Model.js` `bash -n` checks, `scripts/install-repeater.sh` & `verify-create-ap.sh` checksum parity checks, Python `py_compile`, source safety scans, explicit `SKIPPED` accounting, and automated test execution.
- Add SHA-pinned GitHub Actions workflow (`.github/workflows/ci.yml`) clearly distinguishing Ubuntu static/mocked validation from host Omarchy runtime checks.
- Add offline unit and mocked system-tool regression tests (`tests/model.test.js`, `tests/test_manifest_and_validate.py`, `tests/test_wired.py`, `tests/test_hotspot.py`, `tests/mock_harness.py`).
- Add `BASELINE_AUDIT.md`, `RELEASE_READINESS.md`, and update `README.md` / `CONTRIBUTING.md` to match the current tabbed UI, dependencies, standalone repeater model, and recovery steps.
- Record successful PR CI and maintainer-confirmed manual smoke testing in `RELEASE_READINESS.md`; see [PR #5](https://github.com/Guneshbari/omarchy-network/pull/5) and [CI run](https://github.com/Guneshbari/omarchy-network/actions/runs/47383958317).

### Verification status
- GitHub Actions CI run #4: **PASS** — static validation/mocked regression tests and pinned `create_ap` checksum verification both succeeded.
- Maintainer-confirmed manual testing: **COMPLETE** for the affected UI, plugin lifecycle, shell reload, and network behavior; see the PR validation checklist.
- Known hardware/driver and host-policy constraints remain documented in `README.md` and `RELEASE_READINESS.md`.

## [1.2.0] - 2026-11

- Prior marketplace baseline release (`v1.2.0`, commit `41b85f8`).
