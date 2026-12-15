"""Mocked regression tests for Hotspot, Repeater, QR generation, and PEAP connect."""

import json
import os
import subprocess
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mock_harness import MockSandbox, load_model_exports

MODEL = load_model_exports()

FAKE_STAT_SH = """#!/usr/bin/env python3
import os, sys
fmt = None
args = sys.argv[1:]
paths = []
i = 0
while i < len(args):
    if args[i] == "-c" and i + 1 < len(args):
        fmt = args[i + 1]
        i += 2
    elif args[i].startswith("-c"):
        fmt = args[i][2:]
        i += 1
    elif args[i] == "--":
        i += 1
    else:
        paths.append(args[i])
        i += 1
for p in paths:
    if fmt == "%u":
        print("0")
    else:
        st = os.lstat(p)
        if fmt == "%a":
            print(oct(st.st_mode & 0o777)[2:])
        else:
            print(st.st_uid)
"""

FAKE_IW_SH = """#!/usr/bin/env python3
import json, os, sys
state = json.loads(open(os.environ["MOCK_STATE"]).read())
args = sys.argv[1:]
if args == ["list"]:
    print("Wiphy phy0\\n\\tSupported interface modes:\\n\\t\\t * managed\\n\\t\\t * AP\\n")
elif len(args) >= 3 and args[0] == "phy" and args[2] == "info":
    freq = state.get("phy_freq_line", "\\t\\t* 5180.0 MHz [36] (20.0 dBm)")
    print(f"Wiphy {args[1]}\\n\\tBand 2:\\n\\t\\tFrequencies:\\n{freq}\\n")
elif len(args) >= 3 and args[0] == "dev" and args[2] == "link":
    freq = state.get("sta_freq")
    if freq:
        print(f"Connected to aa:bb:cc:dd:ee:ff (on {args[1]})\\n\\tfreq: {freq}\\n")
elif len(args) >= 3 and args[0] == "dev" and args[2] == "info":
    vinfo = state.get("ap_dev_info", {}).get(args[1], {})
    if vinfo:
        print(f"Interface {args[1]}\\n\\tssid {vinfo.get('ssid', '')}\\n\\tchannel 36 ({vinfo.get('freq', 5180)} MHz), width: 80 MHz\\n")
elif len(args) >= 4 and args[0] == "dev" and args[2] == "station" and args[3] == "dump":
    print(state.get("station_dump", ""))
sys.exit(0)
"""

FAKE_NMCLI_HOTSPOT_SH = """#!/usr/bin/env python3
import json, os, sys

state_path = os.environ["MOCK_STATE"]
state = json.loads(open(state_path).read())
stdin_data = "" if sys.stdin.isatty() else sys.stdin.read()
with open(os.environ["MOCK_LOG"], "a") as lf:
    lf.write(json.dumps({"tool": "nmcli", "args": sys.argv[1:], "stdin": stdin_data}) + "\\n")

args = sys.argv[1:]
terse = False
fields = None
get_values = None
i = 0
while i < len(args):
    a = args[i]
    if a in ("-t", "--terse"):
        terse = True
        i += 1
    elif a in ("-s", "--show-secrets"):
        i += 1
    elif a == "-f" and i + 1 < len(args):
        fields = args[i + 1].split(",")
        i += 2
    elif a == "-g" and i + 1 < len(args):
        get_values = args[i + 1].split(",")
        i += 2
    else:
        break

rest = args[i:]
conns = state.setdefault("connections", [])

def find_conn(kind, val):
    for c in conns:
        if kind == "uuid" and c["uuid"] == val:
            return c
        if kind == "id" and c["id"] == val:
            return c
    return None

def prop(c, key):
    return {
        "connection.id": c.get("id", ""),
        "connection.uuid": c.get("uuid", ""),
        "connection.type": c.get("type", ""),
        "802-11-wireless.mode": c.get("mode", ""),
        "802-11-wireless.ssid": c.get("ssid", ""),
        "802-11-wireless.band": c.get("band", "bg"),
        "802-11-wireless-security.psk": c.get("psk", ""),
    }.get(key, "")

if rest[:2] == ["radio", "wifi"]:
    print(state.get("wifi_radio", "enabled"))
    sys.exit(0)

if rest[:2] == ["device", "status"] or rest[:2] == ["dev", "status"]:
    for dev, typ, st in state.get("devices", []):
        vals = []
        for f in (fields or ["DEVICE", "TYPE", "STATE"]):
            vals.append({"DEVICE": dev, "TYPE": typ, "STATE": st}.get(f, ""))
        print(":".join(vals) if terse else " ".join(vals))
    sys.exit(0)

if rest[:2] in (["connection", "show"], ["con", "show"]):
    sub = rest[2:]
    if not sub or sub == ["--active"]:
        for c in conns:
            if sub == ["--active"] and not c.get("active"):
                continue
            vals = []
            for f in (fields or ["NAME", "UUID", "TYPE", "DEVICE"]):
                if f == "UUID":
                    vals.append(c["uuid"])
                elif f == "TYPE":
                    vals.append(c["type"])
                elif f == "NAME":
                    vals.append(c["id"])
                elif f == "ACTIVE":
                    vals.append("yes" if c.get("active") else "no")
                elif f == "DEVICE":
                    vals.append(c.get("device", ""))
            print(":".join(vals) if terse else " ".join(vals))
        sys.exit(0)
    if len(sub) >= 2 and sub[0] in ("uuid", "id"):
        c = find_conn(sub[0], sub[1])
        if not c:
            sys.exit(10)
        if get_values:
            for k in get_values:
                print(prop(c, k))
        sys.exit(0)

if rest[:2] in (["connection", "add"], ["con", "add"]):
    kv = {}
    j = 2
    while j + 1 < len(rest):
        kv[rest[j]] = rest[j + 1]
        j += 2
    c = {
        "uuid": kv.get("connection.uuid", state.get("next_uuid", "55555555-6666-4777-8888-999999999999")),
        "id": kv.get("con-name", "Hotspot"),
        "type": "802-11-wireless" if kv.get("type") == "wifi" else kv.get("type", ""),
        "mode": kv.get("802-11-wireless.mode", "infrastructure"),
        "ssid": kv.get("ssid", ""),
        "band": kv.get("802-11-wireless.band", "bg"),
        "domain": kv.get("802-1x.domain-suffix-match", ""),
        "identity": kv.get("802-1x.identity", ""),
        "psk": "",
        "active": False,
    }
    conns.append(c)
    open(state_path, "w").write(json.dumps(state))
    sys.exit(0)

if rest[:2] in (["connection", "modify"], ["con", "modify"]):
    if state.get("fail_modify"):
        print("Error: Cannot modify connection.", file=sys.stderr)
        sys.exit(1)
    c = find_conn(rest[2], rest[3])
    if not c:
        sys.exit(10)
    j = 4
    while j + 1 < len(rest):
        k, v = rest[j], rest[j + 1]
        if k == "802-11-wireless.ssid":
            c["ssid"] = v
        elif k == "802-11-wireless.band":
            c["band"] = v
        j += 2
    open(state_path, "w").write(json.dumps(state))
    sys.exit(0)

if rest[:2] in (["connection", "edit"], ["con", "edit"]):
    c = find_conn(rest[2], rest[3])
    if not c:
        sys.exit(10)
    for line in stdin_data.splitlines():
        if line.startswith("set 802-11-wireless-security.psk "):
            c["psk"] = line[len("set 802-11-wireless-security.psk "):]
        elif line.startswith("set 802-1x.identity "):
            c["identity"] = line[len("set 802-1x.identity "):]
        elif line.startswith("set 802-1x.password "):
            c["peap_password"] = line[len("set 802-1x.password "):]
    open(state_path, "w").write(json.dumps(state))
    sys.exit(0)

if rest[:2] in (["connection", "up"], ["con", "up"]):
    if state.get("fail_up"):
        print("Error: Connection activation failed.", file=sys.stderr)
        sys.exit(4)
    c = find_conn(rest[2], rest[3])
    if not c:
        sys.exit(10)
    c["active"] = True
    open(state_path, "w").write(json.dumps(state))
    sys.exit(0)

if rest[:2] in (["connection", "down"], ["con", "down"]):
    if state.get("fail_down"):
        print("Error: Deactivating connection failed.", file=sys.stderr)
        sys.exit(4)
    c = find_conn(rest[2], rest[3])
    if not c:
        sys.exit(10)
    c["active"] = False
    open(state_path, "w").write(json.dumps(state))
    sys.exit(0)

if rest[:2] in (["connection", "delete"], ["con", "delete"]):
    state["connections"] = [c for c in conns if c[rest[2]] != rest[3]]
    open(state_path, "w").write(json.dumps(state))
    sys.exit(0)

sys.exit(1)
"""

FAKE_PKEXEC_SH = """#!/usr/bin/env python3
import json, os, sys
state_path = os.environ["MOCK_STATE"]
state = json.loads(open(state_path).read())
stdin_data = sys.stdin.read()
conf_snapshot = {}
if "--config" in sys.argv:
    idx = sys.argv.index("--config")
    if idx + 1 < len(sys.argv):
        cfg = sys.argv[idx + 1]
        conf_snapshot = {
            "mode": oct(os.stat(cfg).st_mode & 0o777),
            "dir_mode": oct(os.stat(os.path.dirname(cfg)).st_mode & 0o777),
            "content": open(cfg).read(),
        }
with open(os.environ["MOCK_LOG"], "a") as lf:
    lf.write(json.dumps({"tool": "pkexec", "args": sys.argv[1:], "stdin_len": len(stdin_data), "conf": conf_snapshot}) + "\\n")
if state.get("fail_pkexec"):
    print("Error executing command as another user: Not authorized", file=sys.stderr)
    sys.exit(126)
sys.exit(0)
"""

FAKE_QRENCODE_SH = """#!/usr/bin/env python3
import json, os, sys
payload = sys.stdin.read()
with open(os.environ["MOCK_LOG"], "a") as lf:
    lf.write(json.dumps({"tool": "qrencode", "args": sys.argv[1:], "payload": payload}) + "\\n")
print("########  ######")
print("##    ##      ##")
print("##    ##  ######")
print("########  ##    ")
print("          ######")
print("######    ##  ##")
print("######  ########")
print("######  ########")
"""


class HotspotAndEnterpriseTests(unittest.TestCase):
    def _install_common_mocks(self, sb: MockSandbox, state: dict):
        sb.write_state(state)
        sb.write_exe("stat", FAKE_STAT_SH)
        sb.write_exe("iw", FAKE_IW_SH)
        sb.write_exe("nmcli", FAKE_NMCLI_HOTSPOT_SH)
        sb.write_exe("pkexec", FAKE_PKEXEC_SH)
        sb.write_exe("qrencode", FAKE_QRENCODE_SH)
        sb.write_exe("uuidgen", "#!/bin/sh\necho 77777777-8888-4999-8aaa-bbbbbbbbbbbb\n")
        sb.write_exe("ip", "#!/bin/sh\nexit 0\n")
        sb.write_exe("ss", "#!/bin/sh\nexit 0\n")
        sb.write_exe("resolvectl", "#!/bin/sh\nexit 0\n")

    def test_hotspot_query_uses_ap_uuid_detects_polkit_and_reads_leases(self):
        with MockSandbox() as sb:
            (sb.local_bin_dir / "create_ap").write_text(f"#!/bin/sh\n# {sb.run_dir}/create_ap.\n", encoding="utf-8")
            (sb.polkit_dir / "org.opensuse.policykit.wihotspot.policy").write_text(
                '<action id="org.opensuse.policykit.wihotspot-gui"><defaults><allow_active>yes</allow_active></defaults></action>',
                encoding="utf-8",
            )
            # ActiveNM Hotspot disambiguated from station profile with the same name
            u_sta = "11111111-1111-4111-8111-111111111111"
            u_ap = "22222222-2222-4222-8222-222222222222"
            lease_dir = sb.run_dir / "create_ap.wlan0.conf.abc123"
            lease_dir.mkdir()
            (lease_dir / "dnsmasq.leases").write_text("1700000000 02:11:22:33:44:55 192.168.12.42 my-phone *\n", encoding="utf-8")

            self._install_common_mocks(
                sb,
                {
                    "devices": [("wlan0", "wifi", "connected")],
                    "sta_freq": "5180",
                    "connections": [
                        {
                            "uuid": u_sta,
                            "id": "Hotspot",
                            "type": "802-11-wireless",
                            "mode": "infrastructure",
                            "ssid": "WrongCafe",
                            "psk": "WrongPass123",
                            "active": False,
                        },
                        {
                            "uuid": u_ap,
                            "id": "Hotspot",
                            "type": "802-11-wireless",
                            "mode": "ap",
                            "ssid": "RealHotspot",
                            "band": "a",
                            "psk": "RealSecret99",
                            "active": True,
                        },
                    ],
                },
            )
            res = sb.run_bash_script(MODEL["hotspotQueryScript"])
            self.assertEqual(res.returncode, 0, msg=res.stderr)
            payload = json.loads(res.stdout)
            self.assertEqual(payload["uuid"], u_ap)
            self.assertEqual(payload["ssid"], "RealHotspot")
            self.assertEqual(payload["password"], "RealSecret99")
            self.assertTrue(payload["active"])
            self.assertTrue(payload["hasAp"])
            self.assertTrue(payload["hasCreateAp"])
            self.assertTrue(payload["insecureWihotspot"])
            self.assertTrue(payload["repeaterCapable"])
            self.assertEqual(payload["clients"], 1)
            self.assertEqual(payload["clientList"][0]["name"], "my-phone")

    def test_hotspot_apply_validates_secret_keeps_it_out_of_argv_and_disambiguates_uuid(self):
        with MockSandbox() as sb:
            u_sta = "11111111-1111-4111-8111-111111111111"
            u_ap = "22222222-2222-4222-8222-222222222222"
            self._install_common_mocks(
                sb,
                {
                    "devices": [("wlan0", "wifi", "disconnected")],
                    "connections": [
                        {
                            "uuid": u_sta,
                            "id": "Hotspot",
                            "type": "802-11-wireless",
                            "mode": "infrastructure",
                            "ssid": "Cafe",
                            "psk": "OriginalCafe",
                        },
                        {
                            "uuid": u_ap,
                            "id": "Hotspot",
                            "type": "802-11-wireless",
                            "mode": "ap",
                            "ssid": "OldAP",
                            "psk": "OldAPSecret",
                        },
                    ],
                },
            )

            short_pwd = sb.run_bash_script(
                MODEL["hotspotApplyScript"],
                args=["save", "Hotspot", "MyHotspot", "bg", u_ap],
                stdin_text="short\n",
            )
            self.assertNotEqual(short_pwd.returncode, 0)
            self.assertIn("8-63", short_pwd.stderr)

            wrong_type = sb.run_bash_script(
                MODEL["hotspotApplyScript"],
                args=["save", "Hotspot", "MyHotspot", "bg", u_sta],
                stdin_text="SuperSecret42!\n",
            )
            self.assertNotEqual(wrong_type.returncode, 0)
            self.assertIn("not an AP hotspot", wrong_type.stderr)

            secret = "SuperSecret42!"
            ok = sb.run_bash_script(
                MODEL["hotspotApplyScript"],
                args=["save", "Hotspot", "MyHotspot", "a", u_ap],
                stdin_text=secret + "\n",
            )
            self.assertEqual(ok.returncode, 0, msg=ok.stderr)

            calls = sb.read_calls()
            for c in calls:
                for arg in c["args"]:
                    self.assertNotIn(secret, arg)

            st = sb.read_state()
            conns = {c["uuid"]: c for c in st["connections"]}
            self.assertEqual(conns[u_sta]["psk"], "OriginalCafe")
            self.assertEqual(conns[u_ap]["ssid"], "MyHotspot")
            self.assertEqual(conns[u_ap]["psk"], secret)

    def test_hotspot_apply_propagates_modify_down_and_polkit_stop_errors(self):
        with MockSandbox() as sb:
            u_ap = "22222222-2222-4222-8222-222222222222"
            self._install_common_mocks(
                sb,
                {
                    "devices": [("wlan0", "wifi", "disconnected")],
                    "fail_modify": True,
                    "connections": [
                        {
                            "uuid": u_ap,
                            "id": "Hotspot",
                            "type": "802-11-wireless",
                            "mode": "ap",
                            "ssid": "MyAP",
                            "psk": "ValidPass123",
                            "active": True,
                        }
                    ],
                },
            )
            res = sb.run_bash_script(
                MODEL["hotspotApplyScript"],
                args=["save", "Hotspot", "MyAP", "bg", u_ap],
                stdin_text="ValidPass123\n",
            )
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("Failed to update hotspot connection", res.stderr)

            # Active NM hotspot con down failure must fail non-zero instead of masking via || true
            sb.write_state(
                {
                    "devices": [("wlan0", "wifi", "disconnected")],
                    "fail_down": True,
                    "connections": [
                        {
                            "uuid": u_ap,
                            "id": "Hotspot",
                            "type": "802-11-wireless",
                            "mode": "ap",
                            "ssid": "MyAP",
                            "psk": "ValidPass123",
                            "active": True,
                        }
                    ],
                }
            )
            stop_res = sb.run_bash_script(
                MODEL["hotspotApplyScript"],
                args=["stop", "Hotspot", "MyAP", "bg", u_ap],
                stdin_text="\n",
            )
            self.assertNotEqual(stop_res.returncode, 0)
            self.assertIn("Failed to stop hotspot", stop_res.stderr)

    def test_hotspot_apply_single_line_pkexec_stop_cancels_cleanly_when_denied(self):
        with MockSandbox() as sb:
            # Start a harmless dummy sleep symlinked/tagged or use a helper process dir?
            # Create_ap PID check inspects /proc/<pid>/cmdline containing "create_ap".
            proc = subprocess.Popen(["bash", "-c", "exec -a create_ap sleep 5"])
            try:
                inst = sb.run_dir / "create_ap.wlan0.conf.t1"
                inst.mkdir()
                (inst / "pid").write_text(f"{proc.pid}\n", encoding="utf-8")
                self._install_common_mocks(
                    sb,
                    {
                        "fail_pkexec": True,
                        "connections": [],
                    },
                )
                res = sb.run_bash_script(
                    MODEL["hotspotApplyScript"],
                    args=["stop", "Hotspot", "MyAP", "bg", ""],
                    stdin_text="\n",
                )
                self.assertNotEqual(res.returncode, 0)
                self.assertIn("polkit authorization denied", res.stderr)
                pk_calls = [c for c in sb.read_calls() if c["tool"] == "pkexec"]
                self.assertEqual(pk_calls[0]["args"], ["bash", "-s", "create-ap-root", "stop"])
            finally:
                proc.terminate()
                proc.wait(timeout=3)

    def test_hotspot_qr_escapes_special_chars_and_keeps_password_in_stdin(self):
        with MockSandbox() as sb:
            self._install_common_mocks(sb, {"connections": []})
            secret = 'p;a,s:s\\w"d!'
            res = sb.run_bash_script(
                MODEL["hotspotQrScript"],
                args=["Cafe;Net:1", ""],
                stdin_text=secret + "\n",
            )
            self.assertEqual(res.returncode, 0, msg=res.stderr)
            calls = [c for c in sb.read_calls() if c["tool"] == "qrencode"]
            self.assertEqual(len(calls), 1)
            for arg in calls[0]["args"]:
                self.assertNotIn(secret, arg)
            self.assertEqual(calls[0]["payload"], 'WIFI:T:WPA;S:Cafe\\;Net\\:1;P:p\\;a\\,s\\:s\\\\w\\"d!;;')
            lines = [ln for ln in res.stdout.strip().splitlines() if ln]
            self.assertEqual(len(lines), 8)
            self.assertTrue(all(len(ln) == 8 and set(ln) <= {"0", "1"} for ln in lines))

    def test_hotspot_apply_and_qr_fail_safely_on_stale_uuid_without_fallback(self):
        with MockSandbox() as sb:
            u_other_ap = "33333333-3333-4333-8333-333333333333"
            u_stale = "deadbeef-1111-4111-8111-111111111111"
            self._install_common_mocks(
                sb,
                {
                    "devices": [("wlan0", "wifi", "disconnected")],
                    "connections": [
                        {
                            "uuid": u_other_ap,
                            "id": "Hotspot",
                            "type": "802-11-wireless",
                            "mode": "ap",
                            "ssid": "DoNotTouch",
                            "psk": "KeepOriginal99",
                            "active": False,
                        }
                    ],
                },
            )
            stale_apply = sb.run_bash_script(
                MODEL["hotspotApplyScript"],
                args=["save", "Hotspot", "Hijack", "bg", u_stale],
                stdin_text="NewPassword123\n",
            )
            self.assertNotEqual(stale_apply.returncode, 0)
            self.assertIn("no longer exists", stale_apply.stderr)

            bad_apply = sb.run_bash_script(
                MODEL["hotspotApplyScript"],
                args=["save", "Hotspot", "Hijack", "bg", "invalid-uuid"],
                stdin_text="NewPassword123\n",
            )
            self.assertNotEqual(bad_apply.returncode, 0)
            self.assertIn("Invalid hotspot profile UUID", bad_apply.stderr)

            stale_qr = sb.run_bash_script(
                MODEL["hotspotQrScript"],
                args=["", u_stale],
                stdin_text="\n",
            )
            self.assertNotEqual(stale_qr.returncode, 0)
            self.assertIn("no longer exists", stale_qr.stderr)

            st = sb.read_state()
            self.assertEqual(len(st["connections"]), 1)
            self.assertEqual(st["connections"][0]["ssid"], "DoNotTouch")
            self.assertEqual(st["connections"][0]["psk"], "KeepOriginal99")

    def test_enterprise_connect_enforces_domain_and_hides_credentials_from_argv(self):
        with MockSandbox() as sb:
            u_new = "66666666-7777-4888-8999-aaaaaaaaaaaa"
            self._install_common_mocks(sb, {"next_uuid": u_new, "connections": []})
            sb.write_exe("uuidgen", f"#!/bin/sh\necho {u_new}\n")

            bad_domain = sb.run_bash_script(
                MODEL["enterpriseConnectScript"],
                args=["CorpWiFi", "", "intranet"],
                stdin_text="MyPeapSecret\nalice@corp.example\n",
                rewrite_paths=False,
            )
            self.assertNotEqual(bad_domain.returncode, 0)

            ok = sb.run_bash_script(
                MODEL["enterpriseConnectScript"],
                args=["CorpWiFi", "", "radius.corp.example"],
                stdin_text="MyPeapSecret\nalice@corp.example\n",
                rewrite_paths=False,
            )
            self.assertEqual(ok.returncode, 0, msg=ok.stderr)
            for c in sb.read_calls():
                for arg in c["args"]:
                    self.assertNotIn("MyPeapSecret", arg)
                    self.assertNotIn("alice@corp.example", arg)
            st = sb.read_state()
            self.assertEqual(st["connections"][0]["identity"], "alice@corp.example")
            self.assertEqual(st["connections"][0]["peap_password"], "MyPeapSecret")
            self.assertEqual(st["connections"][0]["domain"], "radius.corp.example")

    def test_hotspot_start_builds_validated_config_on_privileged_side(self):
        import base64
        import hashlib

        with MockSandbox() as sb:
            u_ap = "77777777-8888-4999-8aaa-bbbbbbbbbbbb"
            secret = r"Pass\Word!123"
            self._install_common_mocks(
                sb,
                {
                    "devices": [("wlan0", "wifi", "connected")],
                    "iw_freq": {"wlan0": "2437"},
                    "connections": [
                        {
                            "uuid": u_ap,
                            "id": "Hotspot",
                            "type": "802-11-wireless",
                            "mode": "ap",
                            "ssid": r"Cafe\Net",
                            "psk": secret,
                            "band": "bg",
                            "active": False,
                        }
                    ],
                },
            )
            fake_create_ap = sb.local_bin_dir / "create_ap"
            fake_create_ap.write_text(
                "#!/usr/bin/env python3\n"
                f"# {sb.run_dir}/create_ap.\n"
                "import json, os, sys\n"
                "cfg_path = sys.argv[sys.argv.index('--config') + 1] if '--config' in sys.argv else ''\n"
                "cfg_text = open(cfg_path, encoding='utf-8').read() if cfg_path else ''\n"
                "cfg_mode = oct(os.stat(cfg_path).st_mode & 0o777) if cfg_path else ''\n"
                "with open(os.environ['MOCK_LOG'], 'a', encoding='utf-8') as lf:\n"
                "    lf.write(json.dumps({'tool': 'create_ap', 'args': sys.argv[1:], 'cfg_path': cfg_path, 'cfg_mode': cfg_mode, 'cfg_text': cfg_text}) + '\\n')\n",
                encoding="utf-8",
            )
            fake_create_ap.chmod(0o755)
            fake_sha = hashlib.sha256(fake_create_ap.read_bytes()).hexdigest()

            # 1) Verify unprivileged hotspotApplyScript toggle->start never creates/passes a user config file
            #    and keeps passphrase out of pkexec argv.
            apply_res = sb.run_bash_script(
                MODEL["hotspotApplyScript"],
                args=["toggle", "Hotspot", r"Cafe\Net", "bg", u_ap],
                stdin_text=secret + "\n",
            )
            pk_calls = [c for c in sb.read_calls() if c["tool"] == "pkexec"]
            self.assertEqual(len(pk_calls), 1, msg=apply_res.stderr)
            self.assertNotIn("--config", pk_calls[0]["args"])
            self.assertEqual(
                pk_calls[0]["args"],
                ["bash", "-s", "create-ap-root", "start", "wlan0", "wlan0", "192.168.12.1", "1.1.1.1,8.8.8.8", "1", "[SHORT-GI-20]", "default", r"Cafe\Net"],
            )
            for arg in pk_calls[0]["args"]:
                self.assertNotIn(secret, arg)

            # 2) Verify privileged createApRootHelper validates inputs, rejects tampered args/flags,
            #    and builds a 0600 root-only config inside rundir with hardcoded destination keys.
            sb.write_exe(
                "stat",
                "#!/usr/bin/env python3\n"
                "import os, sys\n"
                "fmt = sys.argv[sys.argv.index('-c') + 1]\n"
                "path = sys.argv[-1]\n"
                "st = os.stat(path)\n"
                "print(0 if fmt == '%u' else oct(st.st_mode & 0o777)[2:].zfill(3))\n",
            )
            helper_src = (
                MODEL["createApRootHelper"]
                .replace("export PATH=/usr/sbin:/usr/bin:/sbin:/bin", f"export PATH={sb.bin_dir}:/usr/sbin:/usr/bin:/sbin:/bin")
                .replace(f'PINNED_SHA="{MODEL["createApPatchedSha256"]}"', f'PINNED_SHA="{fake_sha}"')
                .replace("/usr/local/bin/create_ap", str(fake_create_ap))
                .replace("/usr/local/bin", str(sb.local_bin_dir))
                .replace("/run/create_ap", str(sb.run_dir))
            )
            pwd_b64 = base64.b64encode(secret.encode("ascii")).decode("ascii")

            bad_flag = sb.run_bash_script(
                f"CREATE_AP_PWD_B64={pwd_b64}\n" + helper_src,
                args=["create-ap-root", "start", "--config", "/tmp/evil.conf"],
                rewrite_paths=False,
            )
            self.assertNotEqual(bad_flag.returncode, 0)

            bad_dns = sb.run_bash_script(
                f"CREATE_AP_PWD_B64={pwd_b64}\n" + helper_src,
                args=["create-ap-root", "start", "wlan0", "eth0", "192.168.12.1", "1.1.1.1,", "1", "[HT40+]", "bg", "MyAP"],
                rewrite_paths=False,
            )
            self.assertNotEqual(bad_dns.returncode, 0)

            ok = sb.run_bash_script(
                f"CREATE_AP_PWD_B64={pwd_b64}\n" + helper_src,
                args=["create-ap-root", "start", "wlan0", "eth0", "192.168.12.1", "1.1.1.1,8.8.8.8", "1", "[HT40+]", "2.4", r"Cafe\Net"],
                rewrite_paths=False,
            )
            self.assertEqual(ok.returncode, 0, msg=ok.stderr)
            cap_calls = [c for c in sb.read_calls() if c["tool"] == "create_ap"]
            self.assertEqual(len(cap_calls), 1)
            self.assertTrue(cap_calls[0]["cfg_path"].startswith(str(sb.run_dir) + "/ap.conf."))
            self.assertEqual(cap_calls[0]["cfg_mode"], "0o600")
            cfg_lines = cap_calls[0]["cfg_text"].splitlines()
            self.assertIn("DAEMON_PIDFILE=", cfg_lines)
            self.assertIn("DAEMON_LOGFILE=/dev/null", cfg_lines)
            self.assertIn("DNS_LOGFILE=", cfg_lines)
            self.assertIn("ADDN_HOSTS=", cfg_lines)
            self.assertIn("DHCP_HOSTS=", cfg_lines)
            self.assertIn("MAC_FILTER_ACCEPT=/etc/hostapd/hostapd.accept", cfg_lines)
            self.assertIn(r"SSID=Cafe\\Net", cfg_lines)
            self.assertIn(r"PASSPHRASE=Pass\\Word!123", cfg_lines)


if __name__ == "__main__":
    unittest.main()
