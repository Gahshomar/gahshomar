#!/usr/bin/env python3
"""Prints the id of an available simulator for the device matrix.

Usage: ios-simulator.py "<name part>[,<name part>...]" oldest|newest [iOS|watchOS]
The first name part that matches any device wins; among its devices, the one on the oldest or
newest installed runtime of that platform. Prints the chosen device to stderr so the CI log shows it."""
import json
import subprocess
import sys

parts, which = sys.argv[1].split(","), sys.argv[2]
platform = sys.argv[3] if len(sys.argv) > 3 else "iOS"
listing = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))


def version(runtime):
    # com.apple.CoreSimulator.SimRuntime.iOS-18-2 -> (18, 2)
    return tuple(int(x) for x in runtime.rsplit(".", 1)[-1].split("-")[1:])


devices = [(version(rt), d) for rt, ds in listing["devices"].items() if f".{platform}-" in rt for d in ds]
for part in parts:
    found = [(v, d) for v, d in devices if part in d["name"]]
    if found:
        found.sort(key=lambda vd: (vd[0], vd[1]["name"]))
        v, d = found[0] if which == "oldest" else found[-1]
        print(f"{d['name']} on {platform} {'.'.join(map(str, v))}", file=sys.stderr)
        print(d["udid"])
        sys.exit(0)
sys.exit(f"no simulator matches {parts}")
