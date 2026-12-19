#!/usr/bin/env python3
"""The live web app on real devices in BrowserStack (open source plan), for the device matrix.

Usage: browserstack-web.py <url> <out dir>
Needs BROWSERSTACK_USERNAME and BROWSERSTACK_ACCESS_KEY. On each device it opens the app as a
first visit (English, the tour showing), then in Persian with the tour done, and on tablets also
turned sideways; it fails if the month grid does not show. Screenshots land in <out>/<device>-*.png,
and BrowserStack's own video of each session is downloaded to <out>/<device>.mp4.
"""
import base64
import json
import os
import sys
import time
import urllib.request

from selenium import webdriver
from selenium.webdriver.common.options import ArgOptions

URL, OUT = sys.argv[1], sys.argv[2]
USER, KEY = os.environ["BROWSERSTACK_USERNAME"], os.environ["BROWSERSTACK_ACCESS_KEY"]
HUB = f"https://{USER}:{KEY}@hub-cloud.browserstack.com/wd/hub"
BUILD = f"device matrix {os.environ.get('GITHUB_RUN_ID', 'local')}"

# Real devices: oldest and newest supported iOS, the biggest iPhone, an iPad, Android phones with
# Chrome and Samsung Internet. tablet = also checked sideways.
DEVICES = [
    {"name": "iphone-se-ios17", "deviceName": "iPhone SE 2022", "osVersion": "17", "browserName": "safari"},
    {"name": "iphone-16-ios18", "deviceName": "iPhone 16", "osVersion": "18", "browserName": "safari"},
    {"name": "iphone-16-pro-max-ios18", "deviceName": "iPhone 16 Pro Max", "osVersion": "18", "browserName": "safari"},
    {"name": "ipad-air-ios18", "deviceName": "iPad Air 13 2025", "osVersion": "18", "browserName": "safari", "tablet": True},
    {"name": "galaxy-s24-chrome", "deviceName": "Samsung Galaxy S24", "osVersion": "14.0", "browserName": "chrome"},
    {"name": "galaxy-a-samsung-internet", "deviceName": "Samsung Galaxy A54", "osVersion": "13.0", "browserName": "samsung"},
    {"name": "galaxy-tab-chrome", "deviceName": "Samsung Galaxy Tab S9", "osVersion": "13.0", "browserName": "chrome", "tablet": True},
]

STATE = {"v": 2, "events": [], "prefs": {"lang": "fa"}}


def shot(driver, path):
    with open(path, "wb") as f:
        f.write(base64.b64decode(driver.get_screenshot_as_base64()))


def grid_shows(driver):
    for _ in range(20):
        if driver.execute_script("return !!document.querySelector('#grid, [role=grid]')"):
            return True
        time.sleep(1)
    return False


def video(session_id, path):
    req = urllib.request.Request(f"https://api.browserstack.com/automate/sessions/{session_id}.json")
    req.add_header("Authorization", "Basic " + base64.b64encode(f"{USER}:{KEY}".encode()).decode())
    for _ in range(30):  # the video is ready a little after the session ends
        info = json.load(urllib.request.urlopen(req))["automation_session"]
        if info.get("video_url"):
            try:
                urllib.request.urlretrieve(info["video_url"], path)
                return
            except Exception:
                pass
        time.sleep(10)
    print(f"no video for {session_id}", file=sys.stderr)


def run(dev):
    opts = ArgOptions()
    opts.set_capability("browserName", dev["browserName"])
    opts.set_capability("bstack:options", {
        "deviceName": dev["deviceName"], "osVersion": dev["osVersion"], "realMobile": "true",
        "projectName": "Gahshomar", "buildName": BUILD, "sessionName": dev["name"],
        "video": "true", "debug": "true",
    })
    driver = webdriver.Remote(command_executor=HUB, options=opts)
    problems = []
    try:
        driver.get(URL)
        if not grid_shows(driver):
            problems.append("first visit: no month grid")
        time.sleep(2)
        shot(driver, f"{OUT}/{dev['name']}-first-visit.png")
        driver.execute_script(
            "localStorage.setItem('gahshomar.webapp.v1', arguments[0]);"
            "localStorage.setItem('gahshomar.webapp.tour', 'done');", json.dumps(STATE))
        driver.get(URL)
        if not grid_shows(driver):
            problems.append("fa: no month grid")
        time.sleep(2)
        shot(driver, f"{OUT}/{dev['name']}-fa.png")
        if dev.get("tablet"):
            try:
                driver.orientation = "LANDSCAPE"
                time.sleep(3)
                if not grid_shows(driver):
                    problems.append("fa landscape: no month grid")
                shot(driver, f"{OUT}/{dev['name']}-fa-landscape.png")
            except Exception as e:  # some device and browser pairs cannot be turned
                print(f"{dev['name']}: cannot turn ({e})", file=sys.stderr)
        status = "failed" if problems else "passed"
        driver.execute_script("browserstack_executor: " + json.dumps(
            {"action": "setSessionStatus", "arguments": {"status": status, "reason": "; ".join(problems)}}))
    finally:
        sid = driver.session_id
        driver.quit()
    video(sid, f"{OUT}/{dev['name']}.mp4")
    return problems


os.makedirs(OUT, exist_ok=True)
failed = {}
for dev in DEVICES:
    try:
        p = run(dev)
    except Exception as e:
        p = [f"session failed: {e}"]
    print(f"{dev['name']}: {'ok' if not p else '; '.join(p)}")
    if p:
        failed[dev["name"]] = p
sys.exit(1 if failed else 0)
