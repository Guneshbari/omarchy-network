"""Isolated mock harness for executing Model.js bash helpers safely offline."""

import json
import os
import stat
import subprocess
import tempfile
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent


def load_model_exports():
    raw = subprocess.check_output(
        ["node", "-e", "console.log(JSON.stringify(require('./Model.js')))"],
        cwd=REPO_ROOT,
        text=True,
    )
    return json.loads(raw)


class MockSandbox:
    def __init__(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="omarchy-net-test-")
        self.root = Path(self._tmp.name)
        self.bin_dir = self.root / "bin"
        self.sysnet_dir = self.root / "sys_class_net"
        self.run_dir = self.root / "run_create_ap"
        self.polkit_dir = self.root / "polkit_actions"
        self.nm_leases_dir = self.root / "nm_leases"
        self.local_bin_dir = self.root / "local_bin"
        self.proc_fake_dir = self.root / "proc_fake"
        self.state_dir = self.root / "xdg_state"
        self.calls_log = self.root / "calls.jsonl"

        for d in (
            self.bin_dir,
            self.sysnet_dir,
            self.run_dir,
            self.polkit_dir,
            self.nm_leases_dir,
            self.local_bin_dir,
            self.proc_fake_dir,
            self.state_dir,
        ):
            d.mkdir(parents=True, exist_ok=True)
        self.calls_log.write_text("", encoding="utf-8")

    def close(self):
        self._tmp.cleanup()

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        self.close()

    def write_exe(self, name, content):
        path = self.bin_dir / name
        path.write_text(content, encoding="utf-8")
        path.chmod(path.stat().st_mode | stat.S_IXUSR | stat.S_IXGRP | stat.S_IXOTH)
        return path

    def write_state(self, state):
        p = self.root / "state.json"
        p.write_text(json.dumps(state), encoding="utf-8")
        return p

    def read_state(self):
        return json.loads((self.root / "state.json").read_text(encoding="utf-8"))

    def read_calls(self):
        rows = []
        for line in self.calls_log.read_text(encoding="utf-8").splitlines():
            if line.strip():
                rows.append(json.loads(line))
        return rows

    def rewrite_script(self, script):
        replacements = [
            ("/sys/class/net", str(self.sysnet_dir)),
            ("/run/create_ap", str(self.run_dir)),
            ("/usr/local/bin/create_ap", str(self.local_bin_dir / "create_ap")),
            ("/usr/local/bin", str(self.local_bin_dir)),
            ("/usr/share/polkit-1/actions", str(self.polkit_dir)),
            ("/var/lib/NetworkManager", str(self.nm_leases_dir)),
        ]
        out = script
        for old, new in replacements:
            out = out.replace(old, new)
        return out

    def run_bash_script(self, script, args=None, stdin_text=None, rewrite_paths=True):
        body = self.rewrite_script(script) if rewrite_paths else script
        cmd = ["bash", "-c", body, "test-runner"] + list(args or [])
        env = {
            "PATH": f"{self.bin_dir}:/usr/bin:/bin",
            "HOME": str(self.root / "home"),
            "XDG_STATE_HOME": str(self.state_dir),
            "LC_ALL": "C",
            "MOCK_STATE": str(self.root / "state.json"),
            "MOCK_LOG": str(self.calls_log),
        }
        (self.root / "home").mkdir(exist_ok=True)
        return subprocess.run(
            cmd,
            input=stdin_text,
            text=True,
            capture_output=True,
            env=env,
            timeout=10,
        )
