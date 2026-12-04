# Release Readiness Report — `v1.3.0` (`community.network`)

- **Verdict**: `READY_WITH_DOCUMENTED_LIMITATIONS`
- **Repository**: `Guneshbari/omarchy-network`
- **Release source**: `main`
- **Merged PR**: [PR #5](https://github.com/Guneshbari/omarchy-network/pull/5)
- **PR status**: Merged
- **Target version**: `1.3.0` (`manifest.json`)
- **Original baseline**: `770ee55e0cbe5291acd9191df943d3db6b9f2d1f`
- **PR merge commit**: `54d1f017e0689bc02017211ca4c4f2fdcfeb9001`
- **Current main commit**: `54d1f017e0689bc02017211ca4c4f2fdcfeb9001`
- **Current release tag**: `v1.3.0`
- **Tag type**: Annotated Git tag
- **Tag object SHA**: `f1d1b64180b1a6c0511b930a854911e49f265009`
- **Tagged commit**: `54d1f017e0689bc02017211ca4c4f2fdcfeb9001`
- **Manifest version**: `1.3.0`
- **Scope exclusion**: PR #3 / WireGuard / VPN support is intentionally excluded from `v1.3.0`.
- **Release state**: PR #5 has been merged, the `v1.3.0` annotated tag has been pushed, and the tag points to the current `main` commit. GitHub Release publication and marketplace verification submission remain pending.

---

## 1. Release State and Repository Verification

The release implementation was merged into `main` through PR #5.

GitHub repository data confirms:

| Item | Verified state |
|---|---|
| PR #5 | Merged |
| PR merge commit | `54d1f017e0689bc02017211ca4c4f2fdcfeb9001` |
| Current `main` | `54d1f017e0689bc02017211ca4c4f2fdcfeb9001` |
| Annotated tag | `v1.3.0` exists on remote |
| Tag target commit | `54d1f017e0689bc02017211ca4c4f2fdcfeb9001` |
| Manifest version | `1.3.0` |
| GitHub Release | Not published |
| Marketplace verification issue | Pending |

The annotated tag was created with the message:

`Release v1.3.0`

The tag object resolves to the merge commit listed above. The tag object SHA and the underlying commit SHA are different because the tag is annotated.

**Tag verification:** The current remote `v1.3.0` tag points to the same commit as `main`. The tag has not yet been associated with a published GitHub Release.

## 2. Automated Verification

### 2.1 Latest GitHub Actions results

The latest GitHub Actions workflow runs associated with the merged release commit completed successfully.

**CI run #12**

- [View CI run #12](https://github.com/Guneshbari/omarchy-network/actions/runs/47395642087)
- Commit: `54d1f017e0689bc02017211ca4c4f2fdcfeb9001`
- Event: Push
- Overall conclusion: **SUCCESS**

Jobs:

| Job | Result |
|---|---|
| Static Validation & Mocked Tests (Ubuntu) | **PASS** |
| Verify Pinned create_ap Checksum | **PASS** |

**CI run #11**

- [View CI run #11](https://github.com/Guneshbari/omarchy-network/actions/runs/47395096212)
- Commit: `54d1f017e0689bc02017211ca4c4f2fdcfeb9001`
- Event: Push
- Overall conclusion: **SUCCESS**

Jobs:

| Job | Result |
|---|---|
| Static Validation & Mocked Tests (Ubuntu) | **PASS** |
| Verify Pinned create_ap Checksum | **PASS** |

**CI run #10**

- [View CI run #10](https://github.com/Guneshbari/omarchy-network/actions/runs/47391109096)
- Commit: `c0bbaffca2c3610628646ddeb1d80c8f92647c8b`
- Event: Pull request
- Overall conclusion: **SUCCESS**

Both jobs passed on the documentation-updated PR revision before it was merged.

The Ubuntu validation job installs the configured validation dependencies and runs the repository validator and regression suites, including ShellCheck.

The checksum verification job checks the pinned upstream `create_ap` source and the expected patched SHA-256 checksum.

### 2.2 Recorded local validation

The following local validation results were recorded during release preparation:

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

The local validator's one skipped check was ShellCheck because it was not installed on the local host at that time. ShellCheck is included in the successful Ubuntu CI job.

These local results are recorded from release preparation. The latest GitHub Actions results independently confirm that the merged release commit passed the configured CI workflow.

## 3. Manual Runtime Verification

The maintainer has confirmed that manual testing of the updated plugin has been completed.

The PR validation checklist records completion of the following areas:

- Live UI open/close and affected interactions.
- Keyboard navigation and Escape-key behavior.
- Plugin enable/disable behavior.
- Shell restart and reload behavior.
- Plugin removal and cleanup behavior.
- Affected network behavior on the test host.

Manual testing is distinct from the Ubuntu mocked regression suite. The mocked tests exercise application logic and simulated system commands; they do not independently establish behavior on every live Omarchy installation or physical wireless adapter.

**Evidence boundary:** This report records the maintainer's confirmation of manual testing. It does not independently capture the test machine model, wireless chipset and driver, kernel version, Omarchy build, access-point/client compatibility matrix, or per-test logs. Those details should be recorded if a reproducible hardware test record is required.

## 4. Scope of Automated Regression Coverage

The offline test suites exercise the following areas.

### NetworkManager profile handling

- UUID-scoped wired and hotspot profile selection.
- Handling of duplicate connection profile names.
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

- PEAP credential handling.
- Protection against exposing sensitive credentials in process arguments.
- Clipboard process completion and overlapping-operation protection.
- Background query timeout handling.
- Prevention of stale asynchronous responses restoring cleared hotspot passwords.

### Repository validation

- Manifest and plugin entry-point validation.
- Symlink checks and source safety scans.
- Installer and checksum parity.
- Embedded shell syntax validation.
- Node and Python regression test execution.

The tests use mocked commands, including `nmcli`, `ip`, `iw`, `pkexec`, `qrencode`, `stat`, and `uuidgen`, with isolated test directories.

They are designed to avoid intentionally modifying the host's network configuration.

## 5. Implemented Release Changes

The following implementation areas form the functional scope of `v1.3.0`.

### 5.1 Profile Identity and Safe Configuration

Wired and hotspot workflows use explicit NetworkManager UUIDs to identify connection profiles. Profile types and wireless modes are validated before changes are applied.

When a supplied UUID is stale or invalid, the operation fails safely instead of silently falling back to a profile-name lookup that could select another connection.

### 5.2 Error Propagation

Activation, profile modification, connection deactivation, and repeater stop failures are propagated instead of being silently suppressed.

This makes failures visible to the application and improves the reliability of configuration operations.

### 5.3 Credential and QR Handling

Asynchronous panel lifecycle handling prevents cleared hotspot passwords from being restored after the relevant interface is closed.

Clipboard input is closed cleanly after writing, and Wi-Fi QR payload quoting is escaped to handle special characters in SSIDs and passphrases.

PEAP credentials and identities are delivered through standard input, with mandatory server domain-suffix matching.

### 5.4 Process and Subprocess Hygiene

Wired and hotspot background queries use finite timeouts.

Overlapping clipboard operations are guarded, and redundant NetworkManager and PolicyKit subprocess operations have been reduced.

Repeater runtime state is moved from `/tmp` to root-owned `/run/create_ap`, with executable checksum and process ownership verification.

### 5.5 Validation and CI

The repository includes strict manifest and entry-point checks, symlink detection, embedded Bash syntax checks, installer parity validation, source safety scans, and Node/Python regression suites.

GitHub Actions uses SHA-pinned actions and read-only repository permissions, with separate Ubuntu static/mocked validation and pinned `create_ap` checksum verification.

### 5.6 Documentation and UI Assets

The README, contributor guidance, changelog, baseline audit, and release readiness documentation have been updated as part of the release work.

Screenshots and preview assets reflect the current three-tab interface. Displayed IP addresses, SSIDs, and QR imagery have been sanitized in the updated assets.

## 6. Remaining Documented Limitations

Manual testing is reported complete, but the following environment-dependent constraints remain relevant to deployment and support.

### Wireless hardware and driver support

- Wi-Fi access-point and repeater capability depends on the wireless adapter, driver, regulatory domain, and channel concurrency support.
- Some 5 GHz channels marked `no-IR` cannot be used to initiate an access point.
- Real-world repeater throughput, stability, and simultaneous station/AP behavior vary by hardware.
- Results from one tested adapter should not be generalized to all wireless chipsets.

### PolicyKit and host configuration

- PolicyKit authentication depends on the host's installed authentication agent and policy configuration.
- Existing third-party or manually configured Polkit rules can affect the security and behavior of repeater operations.
- Host-specific dependencies and permissions may differ across Omarchy installations.

### CI environment

- The CI environment uses Ubuntu for static and mocked validation.
- It does not launch a second Quickshell/Omarchy desktop shell.
- It does not emulate physical wireless hardware, access-point concurrency, or real-world network conditions.

These are platform and environment constraints rather than outstanding CI failures. They should remain documented for users and maintainers.

## 7. Release Sign-Off and Publication

The implementation has been merged, the current tag has been pushed, and the latest CI workflow runs have passed.

The remaining publication tasks are:

1. **Finalize documentation** — ensure `CHANGELOG.md` and this report contain the verified release state and final validation evidence.
2. **Confirm tagged source** — ensure the finalized documentation is included in the source commit intended for the `v1.3.0` tag.
3. **Publish the GitHub Release** — create `Network Manager v1.3.0` using the verified tag and finalized changelog notes.
4. **Submit the marketplace update** — open the marketplace verification/update issue for `community.network`, referencing the repository, release tag, implementation scope, and validation evidence.

If either release document is changed after the current tag was created, the documentation commit will be newer than the tagged source. If the requirement is that the tag itself contains these exact final documents, the tag must be recreated against the updated, tested commit before publishing the GitHub Release.

The GitHub Release and marketplace submission must not be treated as complete until their respective publication and submission steps have actually succeeded.

## 8. Release Scope Confirmation

The `v1.3.0` release includes the security, compatibility, reliability, UI, validation, testing, and documentation changes merged through PR #5.

WireGuard/VPN integration from PR #3 remains intentionally excluded. It must continue to be developed and reviewed independently and must not be included in the `v1.3.0` release source.

**Final release acceptance criterion:** The `v1.3.0` tag must identify the exact commit containing the finalized release source and documentation, with successful CI verification recorded against that commit.
