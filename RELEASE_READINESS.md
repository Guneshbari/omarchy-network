# Release Readiness Report — `v1.3.0` (`community.network`)

- **Verdict**: `READY_WITH_DOCUMENTED_LIMITATIONS`
- **Repository**: `Guneshbari/omarchy-network`
- **Release branch**: `release/v1.3.0`
- **Target version**: `1.3.0` (`manifest.json`)
- **Base**: `main` at `770ee55e0cbe5291acd9191df943d3db6b9f2d1f`
- **Scope exclusion**: PR #3 / WireGuard / VPN support is excluded from `v1.3.0`.
- **Release state**: Preparation only. No `v1.3.0` tag, GitHub Release, or marketplace verification issue has been created.

---

## 1. Automated Verification

The GitHub Actions CI run associated with PR #5 completed successfully:

- [CI run #4](https://github.com/Guneshbari/omarchy-network/actions/runs/47383958317) — **success**
  - **Static Validation & Mocked Tests (Ubuntu)** — passed.
  - **Verify Pinned create_ap Checksum** — passed.
- The Ubuntu job installs the configured validation dependencies and runs the repository validator and regression suites, including ShellCheck.
- The checksum job verifies the pinned upstream `create_ap` source and the expected patched checksum.

The following local validation results were recorded during release preparation:

| Check | Command | Recorded outcome |
| --- | --- | --- |
| Omarchy plugin structure and manifest | `omarchy plugin validate .` | **PASS** — zero errors |
| QML lint | `qmllint -I /usr/share/omarchy/shell Panel.qml` | **PASS** — zero errors |
| Repository validator | `OMARCHY_PATH=/usr/share/omarchy bash scripts/validate.sh --require-runtime` | **PASS** — 13 passed, 0 warnings, 0 failures, 1 skipped |
| JavaScript syntax | `node --check Model.js` | **PASS** |
| Node unit tests | `node --test tests/model.test.js` | **PASS** — 13 tests |
| Python mocked regression tests | `python3 -m unittest discover -s tests -p "test_*.py" -v` | **PASS** — 18 tests |
| Embedded Bash syntax and installer parity | `bash -n` checks and installer parity validation | **PASS** |
| Pinned repeater source verification | `bash scripts/verify-create-ap.sh` | **PASS** — upstream and patched SHA-256 checks |

The local validator's one skipped check was ShellCheck because it was not installed on the local host at that time; ShellCheck is included in the successful Ubuntu CI job.

## 2. Manual Runtime Verification

The maintainer has confirmed that manual testing of the updated plugin has been completed. The PR validation checklist records completion of the live UI interactions, keyboard/Escape behavior, plugin lifecycle checks, shell restart/reload, removal/cleanup, and affected network behavior.

Manual testing is distinct from the Ubuntu mocked regression suite: the latter uses mocked system utilities and does not itself prove behavior on a live Omarchy host or physical network hardware.

**Evidence boundary:** this report records the maintainer's confirmation. It does not independently capture the test machine model, wireless chipset/driver, kernel, Omarchy build, access point/client matrix, or per-test logs. Those details should be added if a reproducible hardware test record is required.

## 3. Scope of Automated Regression Coverage

The offline test suites exercise:

- UUID-scoped NetworkManager profile selection, duplicate profile names, and connection-type validation.
- Ethernet DHCP/static IPv4 input and apply behavior.
- Hotspot profile query/update, activation/deactivation failures, and QR payload handling.
- Repeater helper execution, privilege boundaries, and cleanup paths.
- PEAP credential handling and protection against secret exposure in process arguments.
- Manifest validation, symlink checks, source safety scans, installer parity, and embedded shell syntax.

The tests use mocked `nmcli`, `ip`, `iw`, `pkexec`, `qrencode`, `stat`, and `uuidgen` commands with isolated test directories; they do not intentionally modify the host's network configuration.

## 4. Implemented Release Changes

1. **Profile identity and safe mutation** — wired and hotspot workflows use explicit NetworkManager UUIDs, validate profile type/mode, and fail safely for stale supplied UUIDs rather than silently selecting another same-named profile.
2. **Error propagation** — activation, profile modification, deactivation, and repeater stop failures are surfaced instead of being silently ignored.
3. **Credential and QR handling** — asynchronous panel lifecycle handling prevents cleared hotspot passwords from being restored; clipboard input is closed cleanly; Wi-Fi QR payload quoting is escaped.
4. **Process and subprocess hygiene** — wired/hotspot background queries have finite timeouts; overlapping clipboard operations are guarded; redundant NetworkManager and PolicyKit subprocess work is reduced.
5. **Validation and CI** — strict manifest/entry-point checks, symlink detection, embedded Bash syntax checks, installer parity, safety scans, Node/Python regression suites, and SHA-pinned GitHub Actions are included.
6. **Documentation and UI assets** — README, contributor guidance, changelog, audit/readiness documents, and sanitized screenshots reflect the current three-tab interface and release scope.

## 5. Remaining Documented Limitations

Manual testing is reported complete, but these constraints remain relevant to deployment and support:

- Wi-Fi AP/repeater capability depends on adapter, driver, regulatory domain, and channel concurrency support. In particular, 5 GHz channels marked `no-IR` cannot be used to initiate an AP.
- Real-world repeater throughput, stability, and simultaneous station/AP behavior vary by hardware and should not be generalized beyond the tested device.
- PolicyKit authentication depends on the host's installed agent and policy configuration.
- The CI environment is Ubuntu and intentionally does not start a second Quickshell/Omarchy desktop shell or emulate physical wireless hardware.

These are platform and environment constraints, not outstanding CI failures.

## 6. Release Sign-Off Sequence

1. Review the final PR diff and confirm all required reviews/branch-protection checks are satisfied.
2. Merge PR #5 into `main` only after the repository owner approves the merge.
3. After merge, create the annotated `v1.3.0` tag and publish the corresponding GitHub Release.
4. Submit the marketplace verification/update issue for `community.network`, referencing the release tag and validation evidence.

No merge, tag, GitHub Release, or marketplace submission is performed by this readiness update.
