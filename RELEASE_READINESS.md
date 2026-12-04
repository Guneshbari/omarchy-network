# Release Readiness Report — `v1.3.0` (`community.network`)

- **Verdict**: `READY_FOR_MARKETPLACE_UPDATE` — release documentation is synchronized, the published `v1.3.0` tag resolves to the final `main` commit, and both required CI jobs passed on that exact commit.
- **Repository**: `Guneshbari/omarchy-network`
- **Final release commit**: `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42` (Omarchy 4.6 integration, runtime fixes, and synchronized release documentation)
- **Merged PR**: [PR #5](https://github.com/Guneshbari/omarchy-network/pull/5)
- **PR status**: Merged
- **Target version**: `1.3.0` (`manifest.json`)
- **Original baseline**: `770ee55e0cbe5291acd9191df943d3db6b9f2d1f`
- **PR merge commit**: `54d1f017e0689bc02017211ca4c4f2fdcfeb9001`
- **Current remote tag target**: `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42` (verified from the supplied `git ls-remote` output)
- **Documentation follow-up**: README, CHANGELOG, and this release-readiness report are synchronized on `main`
- **Manifest version**: `1.3.0`
- **Remote `v1.3.0` tag**: Present; annotated tag object `c4d79f07f8cc8debed699b51405501accdfd1c2f`, peeled target `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42` (verified after final documentation updates).
- **GitHub Release**: Published — [Network Manager v1.3.0](https://github.com/Guneshbari/omarchy-network/releases/tag/v1.3.0)
- **Marketplace listing**: Existing `community.network` listing; verification/update draft prepared but not yet submitted
- **Scope exclusion**: PR #3 / WireGuard / VPN support is intentionally excluded from `v1.3.0`.

---

## 1. Release State and Repository Verification

The release implementation was merged into `main` through PR #5. The final release commit is `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42`. The annotated `v1.3.0` tag was force-aligned to that exact commit and independently confirmed by the supplied `git ls-remote` output. GitHub Actions run #27 passed both required jobs on this exact commit.

| Item | Verified state |
|---|---|
| PR #5 | Merged |
| PR merge commit | `54d1f017e0689bc02017211ca4c4f2fdcfeb9001` |
| Release code commit | `127100316ec19f353c934218d5921badc140e6f3` |
| Manifest version | `1.3.0` |
| Remote annotated tag object | `c4d79f07f8cc8debed699b51405501accdfd1c2f` |
| Remote tag target (`v1.3.0^{}`, peeled) | `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42` |
| Tag target matches final release commit | **Yes — verified** |
| CI on final release commit | **PASS** — run #27; both required jobs succeeded |
| GitHub Release | **Published** — [v1.3.0](https://github.com/Guneshbari/omarchy-network/releases/tag/v1.3.0) |
| Marketplace update draft | **Prepared; submission pending** |

The supplied `git ls-remote` output confirms that the remote annotated `v1.3.0` tag peels to `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42`. GitHub Actions run #27 completed successfully on that exact commit. Both the static validation/mock test job and pinned create_ap checksum job passed.

## 2. Automated Verification

### 2.1 Tag-triggered CI verification

**Final release commit CI run #27** — [View workflow run](https://github.com/Guneshbari/omarchy-network/actions/runs/47433374588)

- Commit: `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42`
- Event: Push to `main`
- Run ID: `47433374588`
- Overall conclusion: **SUCCESS**
- Status: Completed

| Job | Result |
|---|---|
| Static Validation & Mocked Tests (Ubuntu) | **PASS** |
| Verify Pinned create_ap Checksum | **PASS** |

Both required jobs passed in run #27 on final commit `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42`: `Static Validation & Mocked Tests (Ubuntu)` and `Verify Pinned create_ap Checksum`.

**Commit boundary:** Run #27 validates the final release commit, including the documentation updates. The remote `v1.3.0` tag points to that same commit.

### 2.2 Earlier CI history

The following earlier successful runs are retained as historical evidence, not as the latest verification:

- [CI run #12](https://github.com/Guneshbari/omarchy-network/actions/runs/47395642087) — push on merge commit `54d1f017e0689bc02017211ca4c4f2fdcfeb9001`; both jobs passed.
- [CI run #11](https://github.com/Guneshbari/omarchy-network/actions/runs/47395096212) — push on merge commit `54d1f017e0689bc02017211ca4c4f2fdcfeb9001`; both jobs passed.
- [CI run #10](https://github.com/Guneshbari/omarchy-network/actions/runs/47391109096) — pull-request validation on `c0bbaffca2c3610628646ddeb1d80c8f92647c8b`; both jobs passed.

### 2.3 Recorded local validation

The following local results were recorded during release preparation:

| Check | Command | Recorded outcome |
|---|---|---|
| Omarchy plugin structure and manifest | `omarchy plugin validate .` | **PASS** — zero errors |
| QML lint | `qmllint -I /usr/share/omarchy/shell Panel.qml` | **PASS** — zero errors |
| Repository validator | `OMARCHY_PATH=/usr/share/omarchy bash scripts/validate.sh --require-runtime` | **PASS** — 13 passed, 0 warnings, 0 failures, 1 skipped |
| JavaScript syntax | `node --check Model.js` | **PASS** |
| Node unit tests | `node --test tests/model.test.js` | **PASS** — 13 tests |
| Python mocked regression tests | `python3 -m unittest discover -s tests -p "test_*.py" -v` | **PASS** — 18 tests |
| Embedded Bash syntax and installer parity | `bash -n` checks and installer parity validation | **PASS** |
| Pinned repeater source verification | `bash scripts/verify-create-ap.sh` | **PASS** — upstream and patched SHA-256 checks |

The local validator's one skipped check was ShellCheck because it was not installed on the local host at that time. ShellCheck is installed and exercised by the successful Ubuntu CI job.

These are the final release verification results for commit `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42`; both required CI jobs passed.

## 3. Manual Runtime Verification

The maintainer has confirmed that manual testing of the updated plugin has been completed. The PR validation checklist records completion of:

- Live UI open/close and affected interactions.
- Keyboard navigation and Escape-key behavior.
- Plugin enable/disable behavior.
- Shell restart and reload behavior.
- Plugin removal and cleanup behavior.
- Affected network behavior on the test host.

Manual testing is distinct from the Ubuntu mocked regression suite. The mocked tests exercise application logic and simulated system commands; they do not independently establish behavior on every live Omarchy installation or physical wireless adapter.

**Evidence boundary:** This report records the maintainer's confirmation of manual testing. It does not independently capture the test machine model, wireless chipset and driver, kernel version, Omarchy build, access-point/client compatibility matrix, or per-test logs. Those details should be recorded if a reproducible hardware test record is required.

## 4. Scope of Automated Regression Coverage

The offline test suites exercise:

### NetworkManager profile handling
- UUID-scoped wired and hotspot profile selection.
- Duplicate connection profile names.
- Connection profile type and wireless mode validation.
- Safe handling of stale or invalid supplied UUIDs.

### Wired networking
- Ethernet DHCP configuration.
- Static IPv4 input validation.
- Wired profile query and apply behavior.
- Error handling during profile modification and activation.

### Hotspot and repeater behavior
- Hotspot profile query and update operations.
- Activation and deactivation failure handling.
- QR payload generation and escaping.
- Repeater helper execution and cleanup paths.
- Privilege boundaries for root-level repeater operations.

### Credential and process safety
- PEAP credential handling and protection against exposing credentials in process arguments.
- Clipboard process completion and overlapping-operation protection.
- Background query timeout handling.
- Prevention of stale asynchronous responses restoring cleared hotspot passwords.

### Repository validation
- Manifest and plugin entry-point validation.
- Symlink checks and source safety scans.
- Installer and checksum parity.
- Embedded shell syntax validation.
- Node and Python regression test execution.

The tests use mocked commands, including `nmcli`, `ip`, `iw`, `pkexec`, `qrencode`, `stat`, and `uuidgen`, with isolated test directories. They are designed to avoid intentionally modifying the host's network configuration.

## 5. Implemented Release Changes

### 5.1 Profile identity and safe configuration
Wired and hotspot workflows use explicit NetworkManager UUIDs to identify connection profiles. Profile types and wireless modes are validated before changes are applied. Stale or invalid supplied UUIDs fail safely instead of silently falling back to profile-name lookup.

### 5.2 Error propagation
Activation, profile modification, connection deactivation, and repeater stop failures are propagated instead of being silently suppressed.

### 5.3 Credential and QR handling
Asynchronous panel lifecycle handling prevents cleared hotspot passwords from being restored after the relevant interface is closed. Clipboard input is closed cleanly after writing, and Wi-Fi QR payload quoting handles special characters in SSIDs and passphrases. PEAP credentials and identities are delivered through standard input, with mandatory server domain-suffix matching.

### 5.4 Process and subprocess hygiene
Wired and hotspot background queries use finite timeouts. Overlapping clipboard operations are guarded, and redundant NetworkManager and PolicyKit subprocess operations have been reduced. Repeater runtime state is moved from `/tmp` to root-owned `/run/create_ap`, with executable checksum and process ownership verification.

### 5.5 Validation and CI
The repository includes strict manifest and entry-point checks, symlink detection, embedded Bash syntax checks, installer parity validation, source safety scans, and Node/Python regression suites. GitHub Actions uses SHA-pinned actions and read-only repository permissions, with separate Ubuntu static/mocked validation and pinned `create_ap` checksum verification.

### 5.6 Documentation and UI assets
The README and changelog cover the Omarchy 4.6 lazy panel lifecycle, current and legacy ShellIpc targets, null-safe theme fallback, Ethernet hardware gating, secret stdin lifecycle, and manifest clone metadata. `CONTRIBUTING.md` remains consistent with the current security and validation model. `BASELINE_AUDIT.md` remains a historical audit of the earlier `770ee55` baseline. Screenshots and preview assets reflect the three-tab interface; displayed IP addresses, SSIDs, and QR imagery have been sanitized in the updated assets.

## 6. Remaining Documented Limitations

### Wireless hardware and driver support
- Wi-Fi access-point and repeater capability depends on the wireless adapter, driver, regulatory domain, and channel concurrency support.
- Some 5 GHz channels marked `no-IR` cannot be used to initiate an access point.
- Real-world repeater throughput, stability, and simultaneous station/AP behavior vary by hardware.
- Results from one tested adapter should not be generalized to all wireless chipsets.

### PolicyKit and host configuration
- PolicyKit authentication depends on the host's installed authentication agent and policy configuration.
- Existing third-party or manually configured Polkit rules can affect repeater operations.
- Host-specific dependencies and permissions may differ across Omarchy installations.

### CI environment
- CI uses Ubuntu for static and mocked validation.
- It does not launch a second Quickshell/Omarchy desktop shell.
- It does not emulate physical wireless hardware, access-point concurrency, or real-world network conditions.

These are platform and environment constraints, not outstanding failures in the recorded CI runs.

## 7. Release Sign-Off and Publication

The implementation is merged, GitHub Release `v1.3.0` is published, the remote annotated tag peels to final commit `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42`, and both required CI jobs passed on that commit in run #27.

| Publication item | Current state |
|---|---|
| Release implementation merged | **Complete** |
| Annotated `v1.3.0` tag | **Complete; points to final tested commit** |
| CI for final release commit | **Passed (run #27)** |
| GitHub Release | **Published** — [v1.3.0](https://github.com/Guneshbari/omarchy-network/releases/tag/v1.3.0) |
| Marketplace verification/update draft | **Prepared; submission pending** |

Publication sequence:

1. Confirm the published GitHub Release remains attached to `v1.3.0` and retains the correct title and notes.
2. Update the prepared marketplace verification/update draft to reference final commit `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42` and the existing `v1.3.0` release, then submit it manually.
3. Record the marketplace issue URL and status here after the issue is created.

The GitHub Release is already published. Do not report the marketplace update as submitted until the issue is actually created.

## 8. Release Scope Confirmation

The `v1.3.0` release includes the security, compatibility, reliability, UI, validation, testing, and documentation changes merged through PR #5.

WireGuard/VPN integration from PR #3 remains intentionally excluded. It must continue to be developed and reviewed independently and must not be included in the `v1.3.0` release source.

**Final release acceptance criterion:** `manifest.json` and the marketplace submission both identify version `1.3.0`; both CI jobs pass on final commit `5f97f7b2e2f6c2e07633e988d35f8a7e81271d42`; the annotated `v1.3.0` tag peels to that exact commit; and the published GitHub Release remains attached to that tag. Marketplace update submission remains the only outstanding publication action.
