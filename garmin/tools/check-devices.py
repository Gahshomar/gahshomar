#!/usr/bin/env python3
"""Prints what Garmin's device files say about every watch in the manifest, and fails
when the app cannot run on one of them.

    check-devices.py [--manifest manifest.xml] [--devices DIR] [--resources DIR] [--out FILE]
    check-devices.py --self-test

One row per product id: display name, screen shape, resolution, Connect IQ versions,
the memory limit of each app type, touch screen and buttons. Read from
DIR/<id>/compiler.json and simulator.json (DIR is ~/.Garmin/ConnectIQ/Devices).

A watch fails when it is not round, when its glance gets less than 64 KB (the Persian
fonts need that) or it has no glance at all, or when there is no
resources-round-WxW folder for its screen (260 is the size of the base resources).
What the files do not say is printed as "unknown"; for the shape, the resolution and
the glance's memory that fails too.
"""
import contextlib
import io
import json
import os
import re
import sys
import tempfile

GLANCE_BYTES = 65536
BASE_SIZE = 260
UNKNOWN = "unknown"
SHAPES = ("semiround", "semioctagon", "rectangle", "round", "tall", "square")


def load(path):
    try:
        with open(path, encoding="utf-8-sig") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return None
    return data if isinstance(data, dict) else None


def find(data, *keys):
    """The first of these keys anywhere in the JSON, nearest the top first."""
    level = [data]
    while level:
        for key in keys:
            for node in level:
                if isinstance(node, dict) and node.get(key) is not None:
                    return node[key]
        deeper = []
        for node in level:
            if isinstance(node, dict):
                deeper.extend(node.values())
            elif isinstance(node, list):
                deeper.extend(node)
        level = [n for n in deeper if isinstance(n, (dict, list))]
    return None


def shape_of(compiler, simulator):
    # simulator.json has it in "display", beside isTouch (tools/sim-button.py).
    display = (simulator or {}).get("display")
    for data in (display if isinstance(display, dict) else {}, simulator, compiler):
        value = find(data or {}, "shape", "displayShape", "screenShape")
        if isinstance(value, str) and value.strip():
            return value.strip().lower()
    # "round-454x454"
    family = find(compiler or {}, "deviceFamily")
    if isinstance(family, str) and family.split("-")[0].lower() in SHAPES:
        return family.split("-")[0].lower()
    # displayType is the kind of panel (amoled, mip) in the files seen so far.
    kind = find(compiler or {}, "displayType")
    if isinstance(kind, str) and kind.strip().lower() in SHAPES:
        return kind.strip().lower()
    return UNKNOWN


def resolution_of(compiler, simulator):
    for data in (compiler, simulator):
        r = find(data or {}, "resolution")
        if isinstance(r, dict) and isinstance(r.get("width"), int) and isinstance(r.get("height"), int):
            return r["width"], r["height"]
    family = find(compiler or {}, "deviceFamily")
    m = re.search(r"(\d+)x(\d+)", family) if isinstance(family, str) else None
    if m:
        return int(m.group(1)), int(m.group(2))
    loc = find(simulator or {}, "display")
    loc = loc.get("location") if isinstance(loc, dict) else None
    if isinstance(loc, dict) and isinstance(loc.get("width"), int) and isinstance(loc.get("height"), int):
        return loc["width"], loc["height"]
    return None


def plain(name):
    # watchApp, watch-app and WATCH_APP are the same type.
    return re.sub(r"[^a-z0-9]", "", str(name).lower())


def app_types(compiler):
    """[(type, memory limit or None)], or None when the file lists no app types."""
    types = find(compiler or {}, "appTypes")
    out = []
    if isinstance(types, dict):
        types = [dict(v, type=k) if isinstance(v, dict) else {"type": k, "memoryLimit": v} for k, v in types.items()]
    if not isinstance(types, list):
        return None
    for t in types:
        if not isinstance(t, dict):
            continue
        name = t.get("type") or t.get("appType") or t.get("name") or t.get("id")
        limit = t.get("memoryLimit")
        if limit is None:
            limit = t.get("memory")
        if isinstance(limit, str) and limit.isdigit():
            limit = int(limit)
        if name is not None:
            out.append((str(name), limit if isinstance(limit, int) and not isinstance(limit, bool) else None))
    return out


def versions(compiler):
    parts = find(compiler or {}, "partNumbers")
    found = set()
    for p in parts if isinstance(parts, list) else []:
        if isinstance(p, dict) and isinstance(p.get("connectIQVersion"), str):
            found.add(p["connectIQVersion"])
    if not found:
        v = find(compiler or {}, "connectIQVersion", "ciqVersion")
        if isinstance(v, str):
            found.add(v)

    def order(v):
        return [int(n) for n in re.findall(r"\d+", v)]
    return sorted(found, key=order)


def controls(simulator):
    if simulator is None:
        return UNKNOWN, UNKNOWN
    touch = find(simulator, "isTouch")
    keys = find(simulator, "keys")
    ids = [str(k.get("id")) for k in keys if isinstance(k, dict) and k.get("id")] if isinstance(keys, list) else None
    return (UNKNOWN if touch is None else ("yes" if touch else "no"),
            UNKNOWN if ids is None else (" ".join(ids) or "none"))


def look(device, devices_dir, resources_dir):
    """(the row's cells, the reasons this watch fails)."""
    compiler = load(os.path.join(devices_dir, device, "compiler.json"))
    simulator = load(os.path.join(devices_dir, device, "simulator.json"))
    if compiler is None:
        bad = ["no compiler.json that can be read"]
        return [device] + [UNKNOWN] * (len(HEAD) - 2) + ["FAIL: " + bad[0]], bad
    bad = []
    name = find(compiler, "displayName", "deviceName")
    shape = shape_of(compiler, simulator)
    if shape == UNKNOWN:
        bad.append("its screen shape is unknown")
    elif shape != "round":
        bad.append(f"its screen is {shape}, not round")
    res = resolution_of(compiler, simulator)
    if res is None:
        bad.append("its resolution is unknown")
    elif res != (BASE_SIZE, BASE_SIZE) and not os.path.isdir(os.path.join(resources_dir, f"resources-round-{res[0]}x{res[1]}")):
        bad.append(f"no resources-round-{res[0]}x{res[1]} folder for its {res[0]} x {res[1]} screen")
    types = app_types(compiler)
    glance = [limit for t, limit in types or [] if plain(t) == "glance"]
    if not glance:
        bad.append("it has no glance app type")
    elif glance[0] is None:
        bad.append("the memory limit of its glance is unknown")
    elif glance[0] < GLANCE_BYTES:
        bad.append(f"its glance gets {glance[0]} bytes, less than {GLANCE_BYTES} (64 KB)")
    touch, buttons = controls(simulator)
    memory = ", ".join(f"{t} {UNKNOWN if limit is None else limit}" for t, limit in types) if types else UNKNOWN
    cells = [device, name if isinstance(name, str) else UNKNOWN, shape,
             UNKNOWN if res is None else f"{res[0]}x{res[1]}",
             " ".join(versions(compiler)) or UNKNOWN, memory, touch, buttons,
             "ok" if not bad else "FAIL: " + "; ".join(bad)]
    return cells, bad


HEAD = ["id", "name", "shape", "resolution", "Connect IQ", "memory limits (bytes)", "touch", "buttons", "result"]


def table(rows):
    widths = [max(len(r[i]) for r in rows) for i in range(len(HEAD))]
    return "\n".join("  ".join(c.ljust(w) for c, w in zip(r, widths)).rstrip() for r in rows) + "\n"


def products(manifest):
    with open(manifest, encoding="utf-8") as f:
        return re.findall(r'<iq:product\s+id="([^"]+)"', f.read())


def check(manifest, devices_dir, resources_dir, out):
    ids = products(manifest)
    if not ids:
        print(f"::error::{manifest}: no products")
        return 1
    # Once, so that the log shows what the files really look like.
    for part in ("compiler.json", "simulator.json"):
        first = load(os.path.join(devices_dir, ids[0], part))
        print(f"{ids[0]}/{part} top-level keys: {sorted(first) if first is not None else 'not found'}")
        for key in ("display", "appTypes", "partNumbers"):
            if first is not None and key in first:
                print(f"  {key}: {json.dumps(first[key])[:400]}")
    rows, failed = [HEAD], 0
    for device in ids:
        cells, bad = look(device, devices_dir, resources_dir)
        rows.append(cells)
        for reason in bad:
            print(f"::error::{device}: {reason}")
        failed += 1 if bad else 0
    text = table(rows)
    print(text, end="")
    if out:
        with open(out, "w", encoding="utf-8") as f:
            f.write(text)
    print(f"{len(ids)} watches, {failed} failed")
    return 1 if failed else 0


def self_test():
    """Invented files in the shapes the real ones may have."""
    root = tempfile.mkdtemp()
    devices, resources = os.path.join(root, "Devices"), os.path.join(root, "garmin")
    os.makedirs(os.path.join(resources, "resources-round-454x454"))
    os.makedirs(os.path.join(resources, "resources-round-176x176"))

    def device(name, compiler=None, simulator=None):
        os.makedirs(os.path.join(devices, name))
        for part, data in (("compiler.json", compiler), ("simulator.json", simulator)):
            if data is not None:
                with open(os.path.join(devices, name, part), "w", encoding="utf-8") as f:
                    json.dump(data, f)

    memory = [{"type": "background", "memoryLimit": 65536}, {"type": "glance", "memoryLimit": 65536},
              {"type": "watchApp", "memoryLimit": 786432}]
    # The shape the workflow has always read, with the screen's shape in simulator.json.
    device("good", {"deviceId": "good", "displayName": "Good 1", "displayType": "amoled", "appTypes": memory,
                    "resolution": {"width": 454, "height": 454},
                    "partNumbers": [{"connectIQVersion": "5.1.0"}, {"connectIQVersion": "5.0.0"}, {"connectIQVersion": "5.1.0"}]},
           {"display": {"shape": "round", "isTouch": True, "location": {"x": 1, "y": 2, "width": 454, "height": 454}},
            "keys": [{"id": "enter"}, {"id": "esc"}]})
    # Only compiler.json, the shape in deviceFamily, the base size, other spellings of the types.
    device("family", {"displayName": "Family", "deviceFamily": "round-260x260", "resolution": {"width": 260, "height": 260},
                      "appTypes": [{"appType": "watch-app", "memoryLimit": 524288}, {"appType": "Glance", "memoryLimit": "1048576"}]})
    # Everything one level down.
    device("nested", {"device": {"displayName": "Nested", "shape": "round", "resolution": {"width": 454, "height": 454},
                                 "appTypes": {"glance": {"memoryLimit": 65536}, "watchFace": 131072}}})
    device("square", {"deviceFamily": "rectangle-240x400", "resolution": {"width": 240, "height": 400}, "appTypes": memory})
    device("semi", {"deviceFamily": "semiround-215x180", "resolution": {"width": 215, "height": 180}, "appTypes": memory})
    device("small-glance", {"appTypes": [{"type": "glance", "memoryLimit": 32768}], "resolution": {"width": 176, "height": 176}},
           {"display": {"shape": "round", "isTouch": False}, "keys": []})
    device("no-glance", {"deviceFamily": "round-454x454", "appTypes": [{"type": "watchApp", "memoryLimit": 786432}]})
    device("no-folder", {"deviceFamily": "round-300x300", "appTypes": memory, "resolution": {"width": 300, "height": 300}})
    device("no-shape", {"displayType": "mip", "resolution": {"width": 454, "height": 454}, "appTypes": memory})
    device("no-limit", {"deviceFamily": "round-454x454", "appTypes": [{"type": "glance"}]})
    device("empty", {})
    device("not-json")
    with open(os.path.join(devices, "not-json", "compiler.json"), "w", encoding="utf-8") as f:
        f.write("[1, 2")
    want = {
        "good": [], "family": [], "nested": [],
        "square": ["its screen is rectangle, not round", "no resources-round-240x400 folder for its 240 x 400 screen"],
        "semi": ["its screen is semiround, not round", "no resources-round-215x180 folder for its 215 x 180 screen"],
        "small-glance": ["its glance gets 32768 bytes, less than 65536 (64 KB)"],
        "no-glance": ["it has no glance app type"],
        "no-folder": ["no resources-round-300x300 folder for its 300 x 300 screen"],
        "no-shape": ["its screen shape is unknown"],
        "no-limit": ["the memory limit of its glance is unknown"],
        "empty": ["its screen shape is unknown", "its resolution is unknown", "it has no glance app type"],
        "not-json": ["no compiler.json that can be read"],
        "missing": ["no compiler.json that can be read"],
    }
    wrong = 0
    for name, reasons in want.items():
        got = look(name, devices, resources)[1]
        if got != reasons:
            wrong += 1
            print(f"self-test: {name}: expected {reasons}, got {got}")
    cells = look("good", devices, resources)[0]
    expected = ["good", "Good 1", "round", "454x454", "5.0.0 5.1.0",
                "background 65536, glance 65536, watchApp 786432", "yes", "enter esc", "ok"]
    if cells != expected:
        wrong += 1
        print(f"self-test: the row of good is {cells}")
    cells = look("family", devices, resources)[0]
    if cells[5:8] != ["watch-app 524288, Glance 1048576", UNKNOWN, UNKNOWN]:
        wrong += 1
        print(f"self-test: the row of family is {cells}")
    # The whole run: the table in a file, and the exit code.
    manifest, out = os.path.join(root, "manifest.xml"), os.path.join(root, "devices.txt")
    for ids, code in ((["good", "family", "nested"], 0), (["good", "small-glance"], 1), ([], 1)):
        with open(manifest, "w", encoding="utf-8") as f:
            f.write("<iq:products>\n" + "".join(f'    <iq:product id="{i}"/>\n' for i in ids) + "</iq:products>\n")
        if os.path.exists(out):
            os.remove(out)
        with contextlib.redirect_stdout(io.StringIO()):
            got = check(manifest, devices, resources, out)
        lines = open(out, encoding="utf-8").read().splitlines() if os.path.exists(out) else []
        if got != code or len(lines) != (len(ids) + 1 if ids else 0):
            wrong += 1
            print(f"self-test: {ids}: exit code {got}, {len(lines)} lines in the file")
    print("self-test failed" if wrong else "self-test passed")
    return 1 if wrong else 0


def main(argv):
    if "--self-test" in argv:
        return self_test()
    here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    opts = {"--manifest": os.path.join(here, "manifest.xml"),
            "--devices": os.path.expanduser("~/.Garmin/ConnectIQ/Devices"),
            "--resources": here, "--out": ""}
    args = list(argv)
    while args:
        key = args.pop(0)
        if key not in opts or not args:
            sys.exit(__doc__)
        opts[key] = args.pop(0)
    return check(opts["--manifest"], opts["--devices"], opts["--resources"], opts["--out"])


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
