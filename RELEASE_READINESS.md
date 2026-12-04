# Release Readiness Report — `v1.3.0` (`community.network`)

- **Verdict**: `DOCUMENTATION_FOLLOW_UP_IN_PROGRESS` — the GitHub Release is published and the current code commit passed CI; documentation corrections are being committed on `main`. Re-run CI and realign `v1.3.0` to the final documentation commit before updating the marketplace submission.
- **Repository**: `Guneshbari/omarchy-network`
- **Release code commit**: `127100316ec19f353c934218d5921badc140e6f3` (Omarchy 4.6 integration and runtime fixes)
- **Merged PR**: [PR #5](https://github.com/Guneshbari/omarchy-network/pull/5)
- **PR status**: Merged
- **Target version**: `1.3.0` (`manifest.json`)
- **Original baseline**: `770ee55e0cbe5291acd9191df943d3db6b9f2d1f`
- **PR merge commit**: `54d1f017e0689bc02017211ca4c4f2fdcfeb9001`
- **Current remote tag target**: `127100316ec19f353c934218d5921badc140e6f3` (verified from `git ls-remote`; tag currently predates the documentation-only follow-up commits)
- **Documentation follow-up**: README and CHANGELOG updates are being committed on `main`; this report is being synchronized in the same follow-up
- **Manifest version**: `1.3.0`
- **Remote `v1.3.0` tag**: Present; annotated tag object `40192051b2fc5620e7ad821322e3f662fba3dc15`, peeled target `127100316ec19f353c934218d5921badc140e6f3` (last verified before the documentation follow-up commits).
- **GitHub Release**: Published — [Network Manager v1.3.0](https://github.com/Guneshbari/omarchy-network/releases/tag/v1.3.0)
- **Marketplace listing**: Existing `community.network` listing; verification/update draft prepared but not yet submitted
- **Scope exclusion**: PR #3 / WireGuard / VPN support is intentionally excluded from `v1.3.0`.

---

## 1. Release State and Repository Verification

The release implementation was merged into `main` through PR #5. The Omarchy 4.6 follow-up is at commit `127100316ec19f353c934218d5921badc140e6f3`. The annotated `v1.3.0` tag was force-aligned to that commit and independently confirmed by `git ls-remote`. Subsequent documentation-only corrections are now being added to `main`; therefore the tag will need one final alignment after those corrections and their CI run.

| Item | Verified state |
|---|---|
| PR #5 | Merged |
| PR merge commit | `54d1f017e0689bc02017211ca4c4f2fdcfeb9001` |
| Release code commit | `127100316ec19f353c934218d5921badc140e6f3` |
| Manifest version | `1.3.0` |
| Remote annotated tag object (last verified) | `40192051b2fc5620e7ad821322e3f662fba3dc15` |
| Remote tag target (`v1.3.0^{}`, peeled; last verified) | `127100316ec19f353c934218d5921badc140e6f3` |
| Tag target matches current `main` after documentation follow-up | **Pending final retag** |
| CI on code commit `1271003` | **PASS** — runs #21 and #22; both jobs succeeded |
| GitHub Release | **Published** — [v1.3.0](https://github.com/Guneshbari/omarchy-network/releases/tag/v1.3.0) |
| Marketplace update draft | **Prepared; submission pending** |

The remote annotated tag currently resolves to `127100316ec19f353c934218d5921badc140e6f3`, as shown by the latest supplied `git ls-remote` output. GitHub Actions runs #21 and #22 both completed successfully on that code commit, with both validation and checksum jobs passing. README and CHANGELOG corrections are now additional documentation-only commits on `main`; they are not covered by those earlier CI runs. Once this report is committed, run CI on the new `main` HEAD, then move the annotated `v1.3.0` tag to that exact tested commit.

## 2. Automated Verification

### 2.1 Tag-triggered CI verification

**Latest verified code-commit runs #22 and #21** — [Run #22](https://github.com/Guneshbari/omarchy-network/actions/runs/47429834145) · [Run #21](https://github.com/Guneshbari/omarchy-network/actions/runs/47424758345)

- Commit: `127100316ec19f353c934218d5921badc140e6f3`
- Event: Push to `main` (documentation follow-up commits are later than these runs)
- Run IDs: `47429834145` and `47424758345`
- Overall conclusion: **SUCCESS**
- Status: Completed

| Job | Result |
|---|---|
| Static Validation & Mocked Tests (Ubuntu) | **PASS** |
| Verify Pinned create_ap Checksum | **PASS** |

Both jobs passed in each of runs #21 and #22: `Static Validation & Mocked Tests (Ubuntu)` and `Verify Pinned create_ap Checksum`. These runs validate code commit `127100316ec19f353c934218d5921badc140e6f3`, not the later README, CHANGELOG, and readiness-report documentation commits.

**Commit boundary:** Runs #21 and #22 validate `127100316...`. Later documentation commits must receive a fresh CI run before the tag is moved. Do not describe runs #21/#22 as testing commits created after those runs.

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

These are historical release-preparation results; they do not establish that the current documentation-only commits have been tested locally or by CI.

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
The README and changelog now cover the Omarchy 4.6 lazy panel lifecycle, current and legacy ShellIpc targets, null-safe theme fallback, Ethernet hardware gating, secret stdin lifecycle, and manifest clone metadata. `CONTRIBUTING.md` remains consistent with the current security and validation model. `BASELINE_AUDIT.md` is a historical audit of the earlier `770ee55` baseline and should remain unchanged as a historical record. Screenshots and preview assets reflect the three-tab interface; displayed IP addresses, SSIDs, and QR imagery have been sanitized in the updated assets.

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

The implementation is merged, GitHub Release `v1.3.0` is published, and the code commit `127100316...` passed both CI jobs in runs #21 and #22. Documentation-only follow-up commits are being finalized and still require CI and final tag alignment.

| Publication item | Current state |
|---|---|
| Release implementation merged | **Complete** |
| Annotated `v1.3.0` tag | **Currently points to code commit; final documentation retag pending** |
| CI for code commit `1271003` | **Passed (runs #21 and #22)** |
| GitHub Release | **Published** — [v1.3.0](https://github.com/Guneshbari/omarchy-network/releases/tag/v1.3.0) |
| Marketplace verification/update draft | **Prepared; submission pending** |

Publication sequence:

1. Wait for the current documentation-head CI run to complete and confirm both jobs pass.
2. Recreate the annotated `v1.3.0` tag at that exact tested `main` commit, force-update the remote tag, and verify that `refs/tags/v1.3.0^{}` equals the tested commit SHA.
3. Confirm the already-published GitHub Release remains attached to `v1.3.0` and retains the correct title and notes.
4. Update the prepared marketplace verification/update draft to reference the final commit SHA and existing `v1.3.0` release, then submit it manually.
5. Record the final tag object/peeled SHA and marketplace issue URL/status here after verification.

The GitHub Release is already published. Do not report the marketplace update as submitted until the issue is actually created.

## 8. Release Scope Confirmation

The `v1.3.0` release includes the security, compatibility, reliability, UI, validation, testing, and documentation changes merged through PR #5.

WireGuard/VPN integration from PR #3 remains intentionally excluded. It must continue to be developed and reviewed independently and must not be included in the `v1.3.0` release source.

**Final release acceptance criterion:** `manifest.json` and the marketplace submission both identify version `1.3.0`; both CI jobs pass on the final `main` commit; the annotated `v1.3.0` tag peels to that exact commit; the published GitHub Release remains attached to that tag; and the marketplace verification/update issue references the same final commit.
