#!/usr/bin/env python3
"""Prints where to press a watch button in the Connect IQ simulator window.

    sim-button.py DEVICE BUTTON   (BUTTON: enter, esc, up, down, menu)

Output: "key X Y HOLD" for a button on the watch image, or "swipe X Y DY" for a
touch screen without that button (DY < 0 swipes up); menu on a touch screen
without a menu button is a long press on the screen. Coordinates are relative
to the simulator window, whose menu bar sits above the watch image.
"""
import json
import os
import sys

MENU_BAR = 24
device, button = sys.argv[1], sys.argv[2]
sim = json.load(open(os.path.expanduser(f"~/.Garmin/ConnectIQ/Devices/{device}/simulator.json")))
keys = [k for k in sim.get("keys", []) if k.get("id") == button]
if keys:
    loc = keys[0]["location"]
    print("key", loc["x"] + loc["width"] // 2, loc["y"] + loc["height"] // 2 + MENU_BAR,
          1 if keys[0].get("isHold") else 0)
    sys.exit(0)
d = sim["display"]["location"]
cx, cy = d["x"] + d["width"] // 2, d["y"] + d["height"] // 2 + MENU_BAR
if sim["display"].get("isTouch") and button in ("up", "down"):
    # Swipe up = next page (down), swipe down = previous page (up).
    print("swipe", cx, cy, -d["height"] // 3 if button == "down" else d["height"] // 3)
    sys.exit(0)
if sim["display"].get("isTouch") and button == "menu":
    # Touch watches without a menu button (vivoactive6) open the menu with a long
    # press on the screen.
    print("key", cx, cy, 1)
    sys.exit(0)
sys.exit(f"{device}: no {button} button (keys: {[k.get('id') for k in sim.get('keys', [])]})")
