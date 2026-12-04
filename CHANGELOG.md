# Changelog

All notable changes to `community.network` (`omarchy-network`) are documented in this file.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/).

## [1.3.0] - 2026-12-04

This release consolidates security and compatibility improvements introduced since `v1.2.0`, alongside targeted reliability, user interface, validation, CI, testing, and documentation improvements. WireGuard/VPN integration remains intentionally out of scope for `v1.3.0`.

### Security & Compatibility

- Enforce mandatory PEAP server domain-suffix pinning through `802-1x.domain-suffix-match` and deliver WPA-Enterprise credentials and identities through standard input.
- Replace the AUR `linux-wifi-hotspot` installation with a standalone, verified `/usr/local/bin/create_ap` implementation using `scripts/install-repeater.sh` and `scripts/verify-create-ap.sh`.
- Move repeater runtime state from `/tmp` to root-owned `/run/create_ap`, verify the executable using SHA-256, validate process ownership through `/proc/<pid>/cmdline`, and detect potentially insecure `wihotspot-gui` and `create-ap` Polkit rules.
- Use a single-line `pkexec bash -s create-ap-root <start|stop>` invocation to avoid exposing multi-line shell commands and unnecessary filesystem paths in Polkit prompts.
- Maintain compatibility with Qt 6.12 and Omarchy 4.5+ / 4.6+ through `import qs.Commons as Commons` and `Commons.Color.*`.
- Bound Wayland clipboard input using `timeout 1 wl-paste | head -c 2048`, sanitize SSID display text, enforce `Text.PlainText` rendering, and cap `TextField` input length.
- Prevent late `hotspotProc` responses from restoring cleared plaintext hotspot passphrases after the panel or QR overlay closes.
- Set `hotspotQrOpen` before closing the hotspot editor in `summonHotspotQr()` so the reveal and copy password row remains available when opening the QR overlay.
- Correct Bash parameter-expansion escaping in `escape_wifi_qr` (`hotspotQrScript`) so double quotes in SSIDs and passphrases are safely escaped in `WIFI:` QR payloads.
- Update `preview.png` and screenshots under `screenshots/` (`panel.png`, `hotspot.png`, `hotspot_edit.png`, `hotspot_qr.png`, and `wired.png`) to reflect the current three-tab interface. Sanitize displayed IP addresses, SSIDs, and QR imagery in the updated assets.

### Added & Changed

- Organize the network manager panel into compact `Wi-Fi`, `Hotspot`, and `Wired` tabs.
- Add a persistent shared `DNS PROVIDER` selector across Wi-Fi and Wired modes.
- Disambiguate duplicate NetworkManager profile names in `wiredQueryScript`, `wiredApplyScript`, `hotspotQueryScript`, `hotspotApplyScript`, and `hotspotQrScript` using explicit RFC 4122 UUIDs generated with `uuidgen`.
- Validate connection profile types and wireless modes before applying changes. Fail safely when a previously supplied UUID is stale or invalid instead of silently falling back to profile-name lookup.
- Propagate activation, profile-modification, connection-down, and Polkit stop failures instead of suppressing them with `|| true`.
- Fix clipboard process completion by setting `stdinEnabled = false` after writing input, and prevent overlapping clipboard copy operations.
- Apply explicit `timeout 10s` bounds to `wiredProc` and `hotspotProc` background queries.
- Remove the unused `headerHasDisconnect` property from `Panel.qml`.
- Consolidate redundant `nmcli`, Polkit, `grep`, and `awk` subprocess operations in `Model.js`.

### Omarchy 4.6 Integration & Runtime Corrections

- Migrate plugin IPC endpoints to Omarchy's coordinated `ShellIpc` mechanism for both the current `community.network` target and the legacy `omarchy.network` compatibility target.
- Adopt the lazy panel-content lifecycle: key focus, content sizing, and connection-status animation now resolve through `panel.loadedContent` rather than assuming eagerly instantiated panel children.
- Add null-safe theme fallbacks so panel content can be inspected or instantiated without a Bar host, and remove direct unguarded references to Bar foreground, font-family, and urgent-color properties.
- Gate wired configuration controls and keyboard navigation on detected Ethernet hardware; clear stale wired device/profile identity when the query reports no active device.
- Make secret-bearing process stdin opt-in per invocation. Enable stdin only when credentials are queued, write once when the process starts, then close stdin and clear secret state on completion.
- Add regression assertions for lazy panel architecture, ShellIpc targets, null-safe theming, helper-plugin routing, native hotspot password fields, wired hardware gating, and secret stdin lifecycle.
- Add `omarchy.clonedFrom: omarchy.network` to the manifest while preserving the marketplace plugin ID `community.network` and version `1.3.0`.

### Tooling, CI & Testing

- Strengthen `scripts/validate.sh` with:
  - Strict Omarchy plugin manifest schema and semantic-version validation.
  - Plugin kind-to-entry-point validation.
  - `Panel.qml`, `moduleName`, `ipcTarget`, and `Model.js` consistency checks.
  - Symlink rejection and embedded Bash syntax checks.
  - Installer and `create_ap` checksum parity verification.
  - Python `py_compile` checks and source safety scans.
  - Explicit reporting of passed, failed, and skipped checks.
  - Automated test execution and optional strict host validation through `--require-runtime`.
- Add a GitHub Actions workflow in `.github/workflows/ci.yml` with SHA-pinned actions, read-only repository permissions, Ubuntu-based static and mocked validation, and independent `create_ap` checksum verification.
- Add offline unit and mocked system-tool regression tests:
  - `tests/model.test.js`
  - `tests/test_manifest_and_validate.py`
  - `tests/test_wired.py`
  - `tests/test_hotspot.py`
  - `tests/mock_harness.py`
- Add `BASELINE_AUDIT.md` and `RELEASE_READINESS.md`.
- Update `README.md` and `CONTRIBUTING.md` to document the current tabbed interface, dependencies, standalone repeater implementation, validation workflow, and recovery procedures.

### Validation

- GitHub Actions CI validates static project structure, shell and Python syntax, mocked network operations, regression tests, and the pinned `create_ap` checksum.
- Maintainer-confirmed manual smoke testing covers the affected user interface, plugin lifecycle, shell reload, and network behavior.
- Host-specific hardware, wireless-driver, and system-policy behavior may vary and is documented in `README.md` and `RELEASE_READINESS.md`.

For detailed test results, known limitations, and release validation records, see [`RELEASE_READINESS.md`](RELEASE_READINESS.md).

See [PR #5](https://github.com/Guneshbari/omarchy-network/pull/5) for the implementation and review history.

## [1.2.0] - 2026-11

- Prior marketplace baseline release (`v1.2.0`, commit `41b85f8`).
