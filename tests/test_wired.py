"""Mocked regression tests for Ethernet detection and Wired IPv4 configuration."""

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from mock_harness import MockSandbox, load_model_exports

MODEL = load_model_exports()

FAKE_IP_SH = """#!/usr/bin/env python3
import json, os, sys
state = json.loads(open(os.environ["MOCK_STATE"]).read())
args = sys.argv[1:]
if args[:4] == ["-4", "route", "show", "default"]:
    if state.get("default_route_dev"):
        print(f"default via 192.168.1.1 dev {state['default_route_dev']} proto dhcp")
elif args[:4] == ["-4", "-o", "addr", "show"]:
    dev = args[5] if len(args) > 5 and args[4] == "dev" else ""
    ip_addr = state.get("iface_addrs", {}).get(dev)
    if ip_addr:
        print(f"2: {dev}    inet {ip_addr}/24 brd 192.168.1.255 scope global {dev}")
sys.exit(0)
"""

FAKE_UUIDGEN_SH = """#!/usr/bin/env python3
import json, os
state = json.loads(open(os.environ["MOCK_STATE"]).read())
print(state.get("next_uuid", "11111111-2222-4333-8444-555555555555"))
"""

FAKE_NMCLI_SH = """#!/usr/bin/env python3
import json, os, sys

state_path = os.environ["MOCK_STATE"]
state = json.loads(open(state_path).read())
log_entry = {"tool": "nmcli", "args": sys.argv[1:]}
with open(os.environ["MOCK_LOG"], "a") as lf:
    lf.write(json.dumps(log_entry) + "\\n")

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

def find_conn(selector_kind, selector_val):
    for c in conns:
        if selector_kind == "uuid" and c["uuid"] == selector_val:
            return c
        if selector_kind == "id" and c["id"] == selector_val:
            return c
    return None

def get_prop(c, key):
    mapping = {
        "connection.id": c.get("id", ""),
        "connection.uuid": c.get("uuid", ""),
        "connection.type": c.get("type", ""),
        "connection.interface-name": c.get("device", ""),
        "ipv4.method": c.get("ipv4_method", "auto"),
        "ipv4.addresses": c.get("ipv4_addresses", ""),
        "ipv4.gateway": c.get("ipv4_gateway", ""),
        "ipv4.dns": c.get("ipv4_dns", ""),
    }
    return mapping.get(key, "")

if rest[:2] == ["connection", "show"]:
    sub = rest[2:]
    if sub == ["--active"] or not sub:
        active_only = sub == ["--active"]
        for c in conns:
            if active_only and not c.get("active"):
                continue
            vals = []
            for f in (fields or ["NAME", "UUID", "TYPE", "DEVICE"]):
                if f == "UUID":
                    vals.append(c["uuid"])
                elif f == "TYPE":
                    vals.append(c["type"])
                elif f == "DEVICE":
                    vals.append(c.get("active_device", ""))
                elif f == "NAME":
                    vals.append(c["id"])
                elif f == "ACTIVE":
                    vals.append("yes" if c.get("active") else "no")
            print(":".join(vals) if terse else " ".join(vals))
        sys.exit(0)
    if len(sub) >= 2 and sub[0] in ("uuid", "id"):
        c = find_conn(sub[0], sub[1])
        if not c:
            print(f"Error: {sub[1]} - no such connection profile.", file=sys.stderr)
            sys.exit(10)
        if get_values:
            for k in get_values:
                print(get_prop(c, k))
        else:
            print(f"connection.id: {c['id']}")
        sys.exit(0)

if rest[:2] == ["connection", "add"]:
    if state.get("fail_add"):
        print("Error: Failed to add connection.", file=sys.stderr)
        sys.exit(1)
    kv = {}
    j = 2
    while j + 1 < len(rest):
        kv[rest[j]] = rest[j + 1]
        j += 2
    new_c = {
        "uuid": kv.get("connection.uuid", state.get("next_uuid", "11111111-2222-4333-8444-555555555555")),
        "id": kv.get("con-name", "Wired connection 1"),
        "type": "802-3-ethernet" if kv.get("type") == "ethernet" else kv.get("type", ""),
        "device": kv.get("ifname", ""),
        "active": False,
        "active_device": "",
        "ipv4_method": "auto",
        "ipv4_addresses": "",
        "ipv4_gateway": "",
        "ipv4_dns": "",
    }
    conns.append(new_c)
    open(state_path, "w").write(json.dumps(state))
    sys.exit(0)

if rest[:2] == ["connection", "modify"]:
    c = find_conn(rest[2], rest[3])
    if not c:
        print("Error: unknown connection", file=sys.stderr)
        sys.exit(10)
    if state.get("fail_modify"):
        print("Error: Permission denied modifying connection.", file=sys.stderr)
        sys.exit(1)
    j = 4
    while j + 1 < len(rest):
        k, v = rest[j], rest[j + 1]
        c[k.replace(".", "_")] = v
        j += 2
    open(state_path, "w").write(json.dumps(state))
    sys.exit(0)

if rest[:2] == ["device", "reapply"]:
    if state.get("fail_reapply"):
        print("Error: reapply not supported.", file=sys.stderr)
        sys.exit(1)
    state["reapplied"] = rest[2]
    open(state_path, "w").write(json.dumps(state))
    sys.exit(0)

if rest[:2] == ["connection", "up"]:
    if state.get("fail_up"):
        print("Error: Connection activation failed: IP configuration could not be reserved.", file=sys.stderr)
        sys.exit(4)
    c = find_conn(rest[2], rest[3])
    if not c:
        sys.exit(10)
    c["active"] = True
    if "ifname" in rest:
        c["active_device"] = rest[rest.index("ifname") + 1]
    open(state_path, "w").write(json.dumps(state))
    sys.exit(0)

if rest[:2] == ["device", "status"]:
    for dev, st in state.get("device_status", {}).items():
        print(f"{dev}:{st}")
    sys.exit(0)

sys.exit(1)
"""


def add_fake_nic(sb: MockSandbox, name: str, physical=True, wireless=False, operstate="up", carrier="1", devtype="1"):
    nic = sb.sysnet_dir / name
    nic.mkdir(parents=True, exist_ok=True)
    if physical:
        (nic / "device").mkdir(exist_ok=True)
    if wireless:
        (nic / "wireless").mkdir(exist_ok=True)
    (nic / "type").write_text(devtype + "\n", encoding="utf-8")
    (nic / "operstate").write_text(operstate + "\n", encoding="utf-8")
    (nic / "carrier").write_text(carrier + "\n", encoding="utf-8")


class WiredScriptTests(unittest.TestCase):
    def _setup_sandbox(self, sb: MockSandbox, state: dict):
        sb.write_state(state)
        sb.write_exe("ip", FAKE_IP_SH)
        sb.write_exe("nmcli", FAKE_NMCLI_SH)
        sb.write_exe("uuidgen", FAKE_UUIDGEN_SH)

    def test_eth_detect_ignores_virtual_interfaces_and_prefers_default_route(self):
        with MockSandbox() as sb:
            add_fake_nic(sb, "wg0", physical=False, operstate="unknown", carrier="1")
            add_fake_nic(sb, "docker0", physical=False, operstate="up")
            add_fake_nic(sb, "wlan0", physical=True, wireless=True, operstate="up")
            add_fake_nic(sb, "eth0", physical=True, operstate="up")
            add_fake_nic(sb, "eth1", physical=True, operstate="up")
            self._setup_sandbox(
                sb,
                {
                    "default_route_dev": "eth1",
                    "iface_addrs": {"eth0": "10.0.0.5", "eth1": "192.168.1.50", "wg0": "10.9.0.2"},
                },
            )
            res = sb.run_bash_script(MODEL["ethDetectFunction"] + "\ndetect_eth\n")
            self.assertEqual(res.returncode, 0)
            self.assertEqual(res.stdout.strip(), "eth1")

    def test_wired_query_disambiguates_duplicate_names_and_returns_uuid(self):
        with MockSandbox() as sb:
            add_fake_nic(sb, "enp3s0", physical=True, operstate="up")
            u_stale = "aaaaaaaa-0000-4000-8000-000000000001"
            u_live = "bbbbbbbb-0000-4000-8000-000000000002"
            self._setup_sandbox(
                sb,
                {
                    "default_route_dev": "enp3s0",
                    "iface_addrs": {"enp3s0": "192.168.10.20"},
                    "connections": [
                        {
                            "uuid": u_stale,
                            "id": "Wired connection 1",
                            "type": "802-3-ethernet",
                            "device": "enp9s0",
                            "active": False,
                            "ipv4_method": "manual",
                            "ipv4_addresses": "10.0.0.10/24",
                            "ipv4_gateway": "10.0.0.1",
                            "ipv4_dns": "9.9.9.9",
                        },
                        {
                            "uuid": u_live,
                            "id": "Wired connection 1",
                            "type": "802-3-ethernet",
                            "device": "enp3s0",
                            "active": True,
                            "active_device": "enp3s0",
                            "ipv4_method": "manual",
                            "ipv4_addresses": "192.168.10.20/24",
                            "ipv4_gateway": "192.168.10.1",
                            "ipv4_dns": "1.1.1.1",
                        },
                    ],
                },
            )
            res = sb.run_bash_script(MODEL["wiredQueryScript"])
            self.assertEqual(res.returncode, 0, msg=res.stderr)
            payload = json.loads(res.stdout)
            self.assertEqual(payload["uuid"], u_live)
            self.assertEqual(payload["device"], "enp3s0")
            self.assertEqual(payload["addresses"], "192.168.10.20/24")
            self.assertEqual(payload["gateway"], "192.168.10.1")
            self.assertEqual(payload["dns"], "1.1.1.1")

    def test_wired_query_returns_empty_json_without_nic(self):
        with MockSandbox() as sb:
            self._setup_sandbox(sb, {"connections": []})
            res = sb.run_bash_script(MODEL["wiredQueryScript"])
            self.assertEqual(res.returncode, 0, msg=res.stderr)
            self.assertEqual(json.loads(res.stdout), {})

    def test_wired_apply_rejects_invalid_ip_cidr_and_gateway(self):
        with MockSandbox() as sb:
            self._setup_sandbox(sb, {"connections": []})
            bad_cases = [
                (["Wired connection 1", "manual", "", "", ""], "IP address is required"),
                (["Wired connection 1", "manual", "999.1.1.1/24", "", ""], "Invalid IPv4"),
                (["Wired connection 1", "manual", "192.168.1.5/33", "", ""], "Invalid IPv4"),
                (["Wired connection 1", "manual", "192.168.1.5/24", "bad.gw", ""], "Invalid Gateway"),
                (["Wired connection 1", "manual", "192.168.1.5/24", "192.168.1.1", "8.8.8"], "Invalid DNS"),
            ]
            for args, expected in bad_cases:
                with self.subTest(args=args):
                    res = sb.run_bash_script(MODEL["wiredApplyScript"], args=args)
                    self.assertNotEqual(res.returncode, 0)
                    self.assertIn(expected, res.stderr)

    def test_wired_apply_creates_with_uuid_and_rejects_wrong_type_uuid(self):
        with MockSandbox() as sb:
            add_fake_nic(sb, "enp3s0", physical=True, operstate="down", carrier="0")
            new_u = "33333333-4444-4555-8666-777777777777"
            wifi_u = "99999999-4444-4555-8666-777777777777"
            self._setup_sandbox(
                sb,
                {
                    "next_uuid": new_u,
                    "device_status": {"enp3s0": "disconnected"},
                    "connections": [
                        {"uuid": wifi_u, "id": "Wired connection 1", "type": "802-11-wireless", "active": False}
                    ],
                },
            )

            # Passing a Wi-Fi UUID must be refused.
            bad = sb.run_bash_script(
                MODEL["wiredApplyScript"],
                args=["Wired connection 1", "manual", "192.168.5.10", "192.168.5.1", "1.1.1.1", wifi_u],
            )
            self.assertNotEqual(bad.returncode, 0)
            self.assertIn("not an Ethernet", bad.stderr)

            # Without matching ethernet connection, creates with uuidgen and appends /24 cleanly.
            ok = sb.run_bash_script(
                MODEL["wiredApplyScript"],
                args=["Wired connection 1", "manual", "192.168.5.10", "192.168.5.1", "1.1.1.1", ""],
            )
            self.assertEqual(ok.returncode, 0, msg=ok.stderr)
            st = sb.read_state()
            eth = [c for c in st["connections"] if c["type"] == "802-3-ethernet"]
            self.assertEqual(len(eth), 1)
            self.assertEqual(eth[0]["uuid"], new_u)
            self.assertEqual(eth[0]["ipv4_addresses"], "192.168.5.10/24")
            self.assertTrue(eth[0]["active"])

    def test_wired_apply_propagates_activation_failure_instead_of_swallowing(self):
        with MockSandbox() as sb:
            add_fake_nic(sb, "enp3s0", physical=True, operstate="up")
            u_live = "44444444-4444-4555-8666-777777777777"
            self._setup_sandbox(
                sb,
                {
                    "default_route_dev": "enp3s0",
                    "iface_addrs": {"enp3s0": "192.168.1.5"},
                    "fail_reapply": True,
                    "fail_up": True,
                    "connections": [
                        {
                            "uuid": u_live,
                            "id": "Office",
                            "type": "802-3-ethernet",
                            "active": True,
                            "active_device": "enp3s0",
                        }
                    ],
                },
            )
            res = sb.run_bash_script(
                MODEL["wiredApplyScript"],
                args=["Office", "auto", "", "", "", u_live],
            )
            self.assertNotEqual(res.returncode, 0)
            self.assertIn("Failed to activate wired connection", res.stderr)

    def test_wired_apply_fails_safely_on_stale_or_invalid_uuid(self):
        with MockSandbox() as sb:
            add_fake_nic(sb, "enp3s0", physical=True, operstate="up")
            u_other = "12121212-3434-4567-89ab-cccccccccccc"
            u_stale = "deadbeef-0000-4000-8000-000000000000"
            self._setup_sandbox(
                sb,
                {
                    "connections": [
                        {
                            "uuid": u_other,
                            "id": "Wired connection 1",
                            "type": "802-3-ethernet",
                            "ipv4_method": "auto",
                            "ipv4_addresses": "",
                            "active": False,
                        }
                    ]
                },
            )
            stale_res = sb.run_bash_script(
                MODEL["wiredApplyScript"],
                args=["Wired connection 1", "manual", "192.0.2.50/24", "", "", u_stale],
            )
            self.assertNotEqual(stale_res.returncode, 0)
            self.assertIn("no longer exists", stale_res.stderr)

            bad_res = sb.run_bash_script(
                MODEL["wiredApplyScript"],
                args=["Wired connection 1", "manual", "192.0.2.50/24", "", "", "not-a-uuid"],
            )
            self.assertNotEqual(bad_res.returncode, 0)
            self.assertIn("Invalid wired connection UUID", bad_res.stderr)

            # Confirm the other same-named profile was never touched.
            st = sb.read_state()
            self.assertEqual(len(st["connections"]), 1)
            self.assertEqual(st["connections"][0]["uuid"], u_other)
            self.assertEqual(st["connections"][0]["ipv4_method"], "auto")


if __name__ == "__main__":
    unittest.main()
