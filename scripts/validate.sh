#!/usr/bin/env bash
# ==============================================================================
# scripts/validate.sh
# Release-readiness & pre-PR validator for community.network (omarchy-network)
#
# Validates:
#   - Required repository files and absence of symlinks
#   - Official Omarchy manifest.json schema, metadata agreement, and entryPoints
#   - Omarchy CLI plugin validation & QML linting (with explicit SKIP tracking
#     when Omarchy runtime tools are unavailable outside an Omarchy host)
#   - JavaScript syntax, embedded bash scripts in Model.js, and installer parity
#   - Shell syntax (bash -n) and Python compilation (py_compile)
#   - Secret, credential, hardcoded path, and unsafe process-kill scans
#   - Offline mocked unit/regression test suites under tests/
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$REPO_ROOT"

PASSED_COUNT=0
WARN_COUNT=0
FAILED_COUNT=0
SKIPPED_COUNT=0

REQUIRE_RUNTIME="${VALIDATE_REQUIRE_RUNTIME:-0}"
SKIP_TESTS="${SKIP_TESTS:-0}"

for arg in "$@"; do
  case "$arg" in
    --require-runtime) REQUIRE_RUNTIME=1 ;;
    --skip-tests) SKIP_TESTS=1 ;;
    --help|-h)
      echo "Usage: $0 [--require-runtime] [--skip-tests]"
      exit 0
      ;;
    *)
      echo "Unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

pass() {
  echo "[PASS] $1"
  PASSED_COUNT=$((PASSED_COUNT + 1))
}

warn() {
  echo "[WARN] $1"
  WARN_COUNT=$((WARN_COUNT + 1))
}

skip() {
  echo "[SKIP] $1"
  SKIPPED_COUNT=$((SKIPPED_COUNT + 1))
}

fail() {
  echo "[FAIL] $1"
  [[ -n "${2:-}" ]] && echo "       Remediation: $2"
  FAILED_COUNT=$((FAILED_COUNT + 1))
}

resolve_omarchy_path() {
  if [[ -n "${OMARCHY_PATH:-}" ]]; then
    printf "%s" "$OMARCHY_PATH"
  elif [[ -d "/usr/share/omarchy/shell" ]]; then
    printf "%s" "/usr/share/omarchy"
  fi
}

check_environment() {
  if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
    warn "Execution environment: Running as root is not recommended; validation does not require elevated privileges."
  fi
}

check_required_files_and_symlinks() {
  local missing=()
  local file
  for file in "manifest.json" "Panel.qml" "Model.js" "README.md" "LICENSE" "scripts/install-repeater.sh" "scripts/verify-create-ap.sh"; do
    [[ ! -f "$file" ]] && missing+=("$file")
  done

  if [[ ${#missing[@]} -gt 0 ]]; then
    fail "Required files: Missing required file(s): ${missing[*]}" "Ensure all required plugin files exist at the repository root."
  else
    pass "Required files: Core plugin files, documentation, license, and scripts exist."
  fi

  if [[ ! -x "scripts/install-repeater.sh" ]]; then
    fail "Executable permissions: scripts/install-repeater.sh is not executable." "Run chmod +x scripts/install-repeater.sh."
  else
    pass "Executable permissions: scripts/install-repeater.sh is executable."
  fi

  local symlinks
  symlinks=$(find . -maxdepth 5 -not -path './.git' -not -path './.git/*' -type l 2>/dev/null | paste -sd, - || true)
  if [[ -n "$symlinks" ]]; then
    fail "Plugin structure: Symlink(s) detected in repository ($symlinks)." "Omarchy plugin packaging forbids symlinks inside plugin directories."
  else
    pass "Plugin structure: No symlinks present in repository workspace."
  fi
}

check_manifest() {
  if [[ ! -f "manifest.json" ]]; then
    fail "Manifest schema: manifest.json does not exist."
    return
  fi

  if ! command -v python3 >/dev/null 2>&1; then
    if command -v jq >/dev/null 2>&1 && jq . manifest.json >/dev/null 2>&1; then
      warn "Manifest schema: python3 not found; only basic jq syntax check ran."
      return
    fi
    fail "Manifest schema: Neither python3 nor jq available to validate manifest.json."
    return
  fi

  local py_out
  if py_out=$(python3 - <<'PY' 2>&1
import json
import os
import re
import sys

errors = []
try:
    with open("manifest.json", "r", encoding="utf-8") as fh:
        data = json.load(fh)
except Exception as exc:
    print(f"Invalid JSON syntax in manifest.json: {exc}")
    sys.exit(1)

if not isinstance(data, dict):
    print("manifest.json root must be a JSON object")
    sys.exit(1)

sv = data.get("schemaVersion")
if not (isinstance(sv, int) and not isinstance(sv, bool) and sv == 1):
    errors.append(f"schemaVersion must be integer 1 (got {sv!r})")

pid = data.get("id")
if not isinstance(pid, str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]*", pid) or ".." in pid:
    errors.append(f"invalid id {pid!r} (must match ^[A-Za-z0-9][A-Za-z0-9._-]*$ without '..')")
elif pid.startswith("omarchy."):
    errors.append(f"id {pid!r} uses reserved 'omarchy.*' namespace")

version = data.get("version")
semver_re = r"^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(?:-[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?(?:\+[0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*)?$"
if not isinstance(version, str) or not re.fullmatch(semver_re, version):
    errors.append(f"version {version!r} is not valid Semantic Versioning (MAJOR.MINOR.PATCH)")

for field in ("name", "author", "license", "description"):
    val = data.get(field)
    if not isinstance(val, str) or not val.strip():
        errors.append(f"required string metadata field '{field}' is missing or empty")

kind_to_ep = {
    "bar": "bar",
    "bar-widget": "barWidget",
    "menu": "menu",
    "overlay": "overlay",
    "panel": "panel",
    "service": "service",
}
valid_ep_keys = set(kind_to_ep.values())

kinds = data.get("kinds")
if not isinstance(kinds, list) or len(kinds) == 0:
    errors.append("kinds must be a non-empty array")
    kinds = []
else:
    seen_kinds = set()
    for k in kinds:
        if not isinstance(k, str) or k not in kind_to_ep:
            errors.append(f"unsupported kind {k!r}; allowed: {sorted(kind_to_ep)}")
        elif k in seen_kinds:
            errors.append(f"duplicate kind {k!r}")
        seen_kinds.add(k)

eps = data.get("entryPoints")
repo_real = os.path.realpath(".")
if not isinstance(eps, dict) or len(eps) == 0:
    errors.append("entryPoints must be a non-empty object")
    eps = {}
else:
    for ep_key, ep_path in eps.items():
        if ep_key not in valid_ep_keys:
            errors.append(f"unexpected entryPoints key {ep_key!r}")
            continue
        if not isinstance(ep_path, str) or not ep_path.strip():
            errors.append(f"entryPoints.{ep_key} must be a non-empty relative file path")
            continue
        if "\n" in ep_path or "\r" in ep_path or "\\" in ep_path or ep_path.startswith("/") or ".." in ep_path.split("/"):
            errors.append(f"entryPoints.{ep_key} has unsafe path {ep_path!r}")
            continue
        full = os.path.join(repo_real, ep_path)
        full_real = os.path.realpath(full)
        if not (full_real == repo_real or full_real.startswith(repo_real + os.sep)):
            errors.append(f"entryPoints.{ep_key} escapes repository root: {ep_path!r}")
        elif os.path.islink(full):
            errors.append(f"entryPoints.{ep_key} must not be a symlink: {ep_path!r}")
        elif not os.path.isfile(full):
            errors.append(f"entryPoints.{ep_key} references nonexistent file: {ep_path!r}")

for k in kinds:
    req_ep = kind_to_ep.get(k)
    if req_ep and req_ep not in eps:
        errors.append(f"kind {k!r} requires entryPoints.{req_ep}")

if "bar-widget" in kinds:
    bw = data.get("barWidget")
    if bw is not None:
        if not isinstance(bw, dict):
            errors.append("barWidget must be a JSON object")
        else:
            ds = bw.get("defaultSection")
            allowed_sections = {"left", "centerBegin", "center", "centerEnd", "tray", "right"}
            if ds is not None and (not isinstance(ds, str) or ds not in allowed_sections):
                errors.append(f"barWidget.defaultSection {ds!r} must be one of {sorted(allowed_sections)}")
            de = bw.get("defaultEnabled")
            if de is not None and not isinstance(de, bool):
                errors.append("barWidget.defaultEnabled must be a boolean")

# Verify display/entry-point agreement against Panel.qml
panel_path = eps.get("barWidget") if isinstance(eps, dict) else None
if isinstance(panel_path, str) and os.path.isfile(panel_path):
    with open(panel_path, "r", encoding="utf-8") as pfh:
        panel_src = pfh.read()
    if isinstance(pid, str):
        m_mod = re.search(r'^\s*moduleName\s*:\s*"([^"]+)"', panel_src, re.M)
        m_ipc = re.search(r'^\s*ipcTarget\s*:\s*"([^"]+)"', panel_src, re.M)
        if not m_mod or m_mod.group(1) != pid:
            errors.append(f"Panel.qml moduleName ({m_mod.group(1) if m_mod else 'missing'}) disagrees with manifest.id ({pid!r})")
        if not m_ipc or m_ipc.group(1) != pid:
            errors.append(f"Panel.qml ipcTarget ({m_ipc.group(1) if m_ipc else 'missing'}) disagrees with manifest.id ({pid!r})")
    if 'import "Model.js" as Model' not in panel_src:
        errors.append("Panel.qml missing expected 'import \"Model.js\" as Model'")

if errors:
    for err in errors:
        print(err)
    sys.exit(1)
PY
  ); then
    pass "Manifest schema: manifest.json passes strict Omarchy schema, semver, entryPoint, and Panel.qml parity checks."
  else
    fail "Manifest schema: Validation failed." "Fix the reported manifest or entry-point mismatch."
    [[ -n "$py_out" ]] && echo "$py_out" | sed 's/^/       /'
  fi
}

check_omarchy() {
  if ! command -v omarchy >/dev/null 2>&1; then
    if [[ "$REQUIRE_RUNTIME" == "1" ]]; then
      fail "Omarchy plugin validation: 'omarchy' CLI not found in PATH (--require-runtime enabled)." "Run on an Omarchy system or install Omarchy CLI."
    else
      skip "Omarchy plugin validation: 'omarchy' CLI not found in PATH (Omarchy runtime check skipped)."
    fi
    return
  fi

  local omarchy_out
  if omarchy_out=$(omarchy plugin validate . 2>&1); then
    pass "Omarchy plugin validation: 'omarchy plugin validate .' passed with zero errors."
  else
    fail "Omarchy plugin validation: 'omarchy plugin validate .' failed." "Resolve manifest or plugin errors reported by omarchy."
    [[ -n "$omarchy_out" ]] && echo "$omarchy_out" | sed 's/^/       /'
  fi
}

check_qml() {
  local omarchy_dir
  omarchy_dir="$(resolve_omarchy_path || true)"

  if ! command -v qmllint >/dev/null 2>&1; then
    if [[ "$REQUIRE_RUNTIME" == "1" ]]; then
      fail "QML validation: 'qmllint' not found in PATH (--require-runtime enabled)." "Install Qt declarative tools (qmllint)."
    else
      skip "QML validation: 'qmllint' not found in PATH (QML lint check skipped)."
    fi
    return
  fi

  if [[ -z "$omarchy_dir" || ! -d "${omarchy_dir}/shell" ]]; then
    if [[ "$REQUIRE_RUNTIME" == "1" ]]; then
      fail "QML validation: OMARCHY_PATH/shell unavailable (--require-runtime enabled)." "Set OMARCHY_PATH to your Omarchy installation directory."
    else
      skip "QML validation: OMARCHY_PATH/shell unavailable (Omarchy module-aware qmllint skipped)."
    fi
    return
  fi

  local qml_files=()
  local f
  while IFS= read -r f; do
    [[ -n "$f" ]] && qml_files+=("$f")
  done < <(find . -maxdepth 4 -not -path './.git/*' -name '*.qml' | sort)

  if [[ ${#qml_files[@]} -eq 0 ]]; then
    fail "QML validation: No .qml files found."
    return
  fi

  local qmllint_out
  if qmllint_out=$(qmllint -I "${omarchy_dir}/shell" "${qml_files[@]}" 2>&1); then
    pass "QML validation: 'qmllint -I \"${omarchy_dir}/shell\"' passed with zero errors across ${#qml_files[@]} file(s)."
  else
    fail "QML validation: 'qmllint' reported errors." "Fix QML syntax, binding, or Qt 6.12 qualification errors."
    [[ -n "$qmllint_out" ]] && echo "$qmllint_out" | sed 's/^/       /'
  fi
}

check_js_and_embedded_scripts() {
  if ! command -v node >/dev/null 2>&1; then
    fail "JavaScript validation: 'node' executable not found in PATH." "Install Node.js to validate Model.js and embedded scripts."
    return
  fi

  local node_out
  if node_out=$(node --check Model.js 2>&1); then
    pass "JavaScript syntax: 'node --check Model.js' passed."
  else
    fail "JavaScript syntax: 'node --check Model.js' reported syntax errors."
    [[ -n "$node_out" ]] && echo "$node_out" | sed 's/^/       /'
    return
  fi

  local embedded_out
  if embedded_out=$(node - <<'NODE' 2>&1
const assert = require("assert");
const fs = require("fs");
const { execFileSync } = require("child_process");
const Model = require("./Model.js");

const scriptKeys = [
  "ethDetectFunction",
  "createApRootHelper",
  "enterpriseConnectScript",
  "wiredQueryScript",
  "wiredApplyScript",
  "hotspotQueryScript",
  "hotspotApplyScript",
  "hotspotQrScript",
  "installRepeaterScript"
];

for (const key of scriptKeys) {
  const src = Model[key];
  assert.strictEqual(typeof src, "string", `${key} must be exported as a string`);
  assert.ok(src.length > 0, `${key} must be non-empty`);
  execFileSync("bash", ["-n"], { input: src, encoding: "utf8" });
}

const installerRaw = fs.readFileSync("scripts/install-repeater.sh", "utf8");
const installerBody = installerRaw.replace(/^#!\/usr\/bin\/env bash\r?\n/, "");
assert.strictEqual(
  installerBody,
  Model.installRepeaterScript,
  "scripts/install-repeater.sh has drifted from Model.installRepeaterScript"
);

const verifyRaw = fs.readFileSync("scripts/verify-create-ap.sh", "utf8");
assert.ok(
  verifyRaw.includes("createApPatchedSha256"),
  "scripts/verify-create-ap.sh must read Model.createApPatchedSha256"
);
const mInstallerUpstream = Model.installRepeaterScript.match(/^UPSTREAM_SHA="([0-9a-f]{64})"/m);
const mVerifyUpstream = verifyRaw.match(/^UPSTREAM_SHA="([0-9a-f]{64})"/m);
assert.ok(mInstallerUpstream && mVerifyUpstream, "missing UPSTREAM_SHA in installer or verify script");
assert.strictEqual(
  mVerifyUpstream[1],
  mInstallerUpstream[1],
  "UPSTREAM_SHA in scripts/verify-create-ap.sh disagrees with Model.installRepeaterScript"
);
NODE
  ); then
    pass "Embedded script & installer parity: 9 Model.js bash scripts pass 'bash -n' and match scripts/install-repeater.sh & verify-create-ap.sh."
  else
    fail "Embedded script & installer parity: Parity or bash syntax check failed." "Keep Model.installRepeaterScript, scripts/install-repeater.sh, and SHA constants synchronized."
    [[ -n "$embedded_out" ]] && echo "$embedded_out" | sed 's/^/       /'
  fi
}

check_shell_and_python() {
  local sh_files=()
  local py_files=()
  local f

  while IFS= read -r f; do
    [[ -n "$f" ]] && sh_files+=("$f")
  done < <(find . -maxdepth 4 -not -path './.git/*' -name '*.sh' | sort)

  while IFS= read -r f; do
    [[ -n "$f" ]] && py_files+=("$f")
  done < <(find . -maxdepth 4 -not -path './.git/*' -name '*.py' | sort)

  if [[ ${#sh_files[@]} -gt 0 ]]; then
    local sh_err=0
    for f in "${sh_files[@]}"; do
      if ! bash -n "$f" 2>&1; then
        sh_err=1
      fi
    done
    if [[ $sh_err -eq 0 ]]; then
      pass "Shell syntax: 'bash -n' passed on ${#sh_files[@]} script(s)."
    else
      fail "Shell syntax: 'bash -n' failed on one or more .sh scripts."
    fi

    if command -v shellcheck >/dev/null 2>&1; then
      local sc_out
      if sc_out=$(shellcheck -S error "${sh_files[@]}" 2>&1); then
        pass "ShellCheck: Zero error-level findings across ${#sh_files[@]} script(s)."
      else
        fail "ShellCheck: Error-level findings in shell scripts."
        echo "$sc_out" | sed 's/^/       /'
      fi
    else
      skip "ShellCheck: 'shellcheck' binary not found in PATH."
    fi
  fi

  if [[ ${#py_files[@]} -gt 0 ]]; then
    if command -v python3 >/dev/null 2>&1; then
      local pyc_out
      if pyc_out=$(python3 -m py_compile "${py_files[@]}" 2>&1); then
        pass "Python compilation: 'python3 -m py_compile' passed on ${#py_files[@]} file(s)."
      else
        fail "Python compilation: Syntax error in Python test/helper files."
        [[ -n "$pyc_out" ]] && echo "$pyc_out" | sed 's/^/       /'
      fi
    else
      fail "Python compilation: python3 not available for ${#py_files[@]} Python file(s)."
    fi
  fi
}

check_source_safety() {
  local scan_files=()
  local f

  if command -v git >/dev/null 2>&1 && git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    while IFS= read -r f; do
      [[ -n "$f" ]] && scan_files+=("$f")
    done < <(git ls-files; git ls-files --others --exclude-standard)
  else
    while IFS= read -r f; do
      [[ -n "$f" ]] && scan_files+=("${f#./}")
    done < <(find . -maxdepth 4 -not -path './.git/*' -type f | sort)
  fi

  local found_issue=false
  local file

  for file in "${scan_files[@]}"; do
    [[ ! -f "$file" ]] && continue

    # 1. Private key PEM headers across non-binary files
    if [[ ! "$file" =~ \.(png|jpg|jpeg|gif|ico|bin|pdf)$ ]]; then
      local key_lines=""
      key_lines=$(grep -nE -- '-----BEGIN (RSA |EC |OPENSSH |DSA |PGP )?PRIVATE KEY-----' "$file" 2>/dev/null | cut -d: -f1 | paste -sd, - || true)
      if [[ -n "$key_lines" ]]; then
        fail "Secret scan: Private key PEM header detected in $file (line $key_lines)." "Remove private key material immediately."
        found_issue=true
      fi
    fi

    # 2. High-confidence tokens & hardcoded local home paths in source files
    if [[ "$file" =~ \.(qml|js|sh|bash|py|json|yml|yaml)$ && "$file" != "scripts/validate.sh" ]]; then
      local token_lines=""
      token_lines=$(grep -nE '(ghp_[A-Za-z0-9]{36}|glpat-[A-Za-z0-9\-]{20,}|AKIA[0-9A-Z]{16}|sk_live_[0-9a-zA-Z]{24,})' "$file" 2>/dev/null | cut -d: -f1 | paste -sd, - || true)
      if [[ -n "$token_lines" ]]; then
        fail "Secret scan: High-confidence credential pattern detected in $file (line $token_lines)." "Remove hardcoded credentials from source code."
        found_issue=true
      fi

      local home_lines=""
      home_lines=$(grep -nE '(/home/[A-Za-z0-9._-]+|/Users/[A-Za-z0-9._-]+)' "$file" 2>/dev/null | cut -d: -f1 | paste -sd, - || true)
      if [[ -n "$home_lines" ]]; then
        fail "Portability scan: Hardcoded workstation home path detected in $file (line $home_lines)." "Use XDG variables or relative plugin paths instead of personal paths."
        found_issue=true
      fi

      # 3. Broad process kill scan in runtime plugin code/scripts
      if [[ "$file" != tests/* ]]; then
        local kill_lines=""
        kill_lines=$(grep -nE '\b(pkill|killall)\b' "$file" 2>/dev/null | cut -d: -f1 | paste -sd, - || true)
        if [[ -n "$kill_lines" ]]; then
          warn "Process safety: Broad process termination (pkill/killall) found in $file (line $kill_lines)."
        fi
      fi
    fi
  done

  if ! $found_issue; then
    pass "Source safety scan: No private keys, hardcoded tokens, or personal home paths in ${#scan_files[@]} tracked/untracked workspace file(s)."
  fi
}

check_tests() {
  if [[ "$SKIP_TESTS" == "1" ]]; then
    skip "Regression tests: Skipped via --skip-tests / SKIP_TESTS=1."
    return
  fi

  if [[ ! -d "tests" ]]; then
    warn "Regression tests: tests/ directory does not exist."
    return
  fi

  local js_tests=()
  local py_tests=()
  local f
  while IFS= read -r f; do [[ -n "$f" ]] && js_tests+=("$f"); done < <(find tests -maxdepth 2 -name '*.test.js' | sort)
  while IFS= read -r f; do [[ -n "$f" ]] && py_tests+=("$f"); done < <(find tests -maxdepth 2 -name 'test_*.py' | sort)

  if [[ ${#js_tests[@]} -gt 0 ]]; then
    local js_out
    if js_out=$(node --test "${js_tests[@]}" 2>&1); then
      pass "Node regression tests: 'node --test ${js_tests[*]}' passed."
    else
      fail "Node regression tests: Failed."
      echo "$js_out" | sed 's/^/       /'
    fi
  fi

  if [[ ${#py_tests[@]} -gt 0 ]]; then
    local py_out
    if py_out=$(python3 -m unittest discover -s tests -p 'test_*.py' -v 2>&1); then
      pass "Python mocked regression tests: 'unittest discover -s tests' passed."
    else
      fail "Python mocked regression tests: Failed."
      echo "$py_out" | sed 's/^/       /'
    fi
  fi
}

main() {
  echo "======================================================================"
  echo "  community.network Release & Pre-PR Validator"
  echo "======================================================================"
  echo "Repository: $REPO_ROOT"
  echo ""

  check_environment
  check_required_files_and_symlinks
  check_manifest
  check_omarchy
  check_qml
  check_js_and_embedded_scripts
  check_shell_and_python
  check_source_safety
  check_tests

  echo ""
  echo "----------------------------------------------------------------------"
  echo "Validation Summary: $PASSED_COUNT passed, $WARN_COUNT warnings, $FAILED_COUNT failures, $SKIPPED_COUNT skipped"
  echo "----------------------------------------------------------------------"

  if [[ $FAILED_COUNT -gt 0 ]]; then
    echo "Result: FAILED - Resolve the reported failures before proceeding."
    exit 1
  else
    echo "Result: PASSED - Static checks and regression tests completed without failure (skipped=$SKIPPED_COUNT)."
    exit 0
  fi
}

main "$@"
