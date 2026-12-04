"""Regression tests for manifest validation and scripts/validate.sh."""

import json
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent


class ManifestAndValidatorTests(unittest.TestCase):
    def _copy_plugin_subset(self, dst: Path):
        for rel in (
            "manifest.json",
            "Panel.qml",
            "Model.js",
            "README.md",
            "LICENSE",
        ):
            shutil.copy2(REPO_ROOT / rel, dst / rel)
        scripts_dir = dst / "scripts"
        scripts_dir.mkdir(parents=True, exist_ok=True)
        for rel in ("validate.sh", "install-repeater.sh", "verify-create-ap.sh"):
            shutil.copy2(REPO_ROOT / "scripts" / rel, scripts_dir / rel)
        (scripts_dir / "validate.sh").chmod(0o755)
        (scripts_dir / "install-repeater.sh").chmod(0o755)
        (scripts_dir / "verify-create-ap.sh").chmod(0o755)

    def _run_validator(self, cwd: Path, extra_env=None, args=None):
        env = os.environ.copy()
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            ["bash", str(cwd / "scripts" / "validate.sh")] + list(args or ["--skip-tests"]),
            cwd=cwd,
            env=env,
            text=True,
            capture_output=True,
            timeout=30,
        )

    def test_valid_repository_passes_skip_tests(self):
        with tempfile.TemporaryDirectory(prefix="omarchy-val-") as tmp:
            dst = Path(tmp)
            self._copy_plugin_subset(dst)
            res = self._run_validator(dst)
            self.assertEqual(res.returncode, 0, msg=res.stdout + "\n" + res.stderr)
            self.assertIn("0 failures", res.stdout)

    def test_missing_omarchy_runtime_marks_skipped_not_passed(self):
        with tempfile.TemporaryDirectory(prefix="omarchy-val-") as tmp, tempfile.TemporaryDirectory(prefix="omarchy-bin-") as bin_tmp:
            dst = Path(tmp)
            self._copy_plugin_subset(dst)
            fake_bin = Path(bin_tmp)
            for tool in ("bash", "find", "grep", "cut", "paste", "sort", "node", "python3", "tr", "head", "cat", "tee", "dirname", "env"):
                found = shutil.which(tool)
                if found:
                    os.symlink(found, fake_bin / tool)
            res = self._run_validator(
                dst,
                extra_env={"PATH": str(fake_bin), "OMARCHY_PATH": ""},
            )
            self.assertEqual(res.returncode, 0, msg=res.stdout)
            self.assertIn("[SKIP] Omarchy plugin validation", res.stdout)
            self.assertNotIn("2 passed\n", res.stdout)

            strict = self._run_validator(
                dst,
                extra_env={"PATH": str(fake_bin), "OMARCHY_PATH": ""},
                args=["--skip-tests", "--require-runtime"],
            )
            self.assertNotEqual(strict.returncode, 0)
            self.assertIn("[FAIL] Omarchy plugin validation", strict.stdout)

    def test_manifest_rejects_bad_schema_versions_and_types(self):
        bad_mutations = [
            ("wrong schemaVersion", lambda m: m.update({"schemaVersion": 2})),
            ("bool schemaVersion", lambda m: m.update({"schemaVersion": True})),
            ("invalid semver", lambda m: m.update({"version": "v1.3"})),
            ("reserved omarchy id", lambda m: m.update({"id": "omarchy.network"})),
            ("missing author", lambda m: m.pop("author")),
            ("missing license", lambda m: m.pop("license")),
            ("missing description", lambda m: m.pop("description")),
            ("nonexistent entryPoint", lambda m: m["entryPoints"].update({"barWidget": "Missing.qml"})),
            ("escaping entryPoint", lambda m: m["entryPoints"].update({"barWidget": "../Panel.qml"})),
            ("invalid barWidget section", lambda m: m["barWidget"].update({"defaultSection": "bottom"})),
            ("mismatch kind and entryPoint", lambda m: m.update({"kinds": ["panel"]})),
        ]
        for label, mutate in bad_mutations:
            with self.subTest(case=label), tempfile.TemporaryDirectory(prefix="omarchy-val-") as tmp:
                dst = Path(tmp)
                self._copy_plugin_subset(dst)
                data = json.loads((dst / "manifest.json").read_text(encoding="utf-8"))
                mutate(data)
                (dst / "manifest.json").write_text(json.dumps(data, indent=2), encoding="utf-8")
                res = self._run_validator(dst)
                self.assertNotEqual(res.returncode, 0, msg=f"{label} unexpectedly passed:\n{res.stdout}")
                self.assertIn("[FAIL] Manifest schema", res.stdout)

    def test_panel_manifest_id_disagreement_fails(self):
        with tempfile.TemporaryDirectory(prefix="omarchy-val-") as tmp:
            dst = Path(tmp)
            self._copy_plugin_subset(dst)
            panel = (dst / "Panel.qml").read_text(encoding="utf-8")
            (dst / "Panel.qml").write_text(
                panel.replace('moduleName: "community.network"', 'moduleName: "other.plugin"'),
                encoding="utf-8",
            )
            res = self._run_validator(dst)
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("disagrees with manifest.id", res.stdout)

    def test_symlink_in_repository_fails(self):
        with tempfile.TemporaryDirectory(prefix="omarchy-val-") as tmp:
            dst = Path(tmp)
            self._copy_plugin_subset(dst)
            os.symlink("Panel.qml", dst / "Link.qml")
            res = self._run_validator(dst)
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("Symlink(s) detected", res.stdout)

    def test_installer_parity_drift_fails(self):
        with tempfile.TemporaryDirectory(prefix="omarchy-val-") as tmp:
            dst = Path(tmp)
            self._copy_plugin_subset(dst)
            with open(dst / "scripts" / "install-repeater.sh", "a", encoding="utf-8") as fh:
                fh.write("# drift\n")
            res = self._run_validator(dst)
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("Embedded script & installer parity", res.stdout)

    def test_manifest_preserves_community_id_and_clone_source(self):
        data = json.loads((REPO_ROOT / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(data.get("id"), "community.network")
        self.assertEqual(data.get("version"), "1.3.0")
        self.assertEqual(data.get("omarchy", {}).get("clonedFrom"), "omarchy.network")


if __name__ == "__main__":
    unittest.main()
