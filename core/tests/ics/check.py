"""Independent checks of Gahshomar's .ics exports with Python parsers and a real
CalDAV server:

- icalendar (the most used Python library) parses every file;
- ical (strict RFC 5545 model, used by Home Assistant) parses every file;
- vobject (the parser inside Radicale) parses every file and validates it;
- Radicale, a real CalDAV server, imports each file as a calendar, and its
  own time-range search finds each event on the right day.

    python check.py <fixtures-dir>
"""

import json
import os
import socket
import subprocess
import sys
import tempfile
import time
import urllib.request
from datetime import date, datetime, timedelta
from pathlib import Path

import icalendar
import vobject
from ical.calendar_stream import IcsCalendarStream


def check_icalendar(text: str, info: dict, events: dict) -> None:
    cal = icalendar.Calendar.from_ical(text)
    assert str(cal["VERSION"]) == "2.0"
    vevents = cal.walk("VEVENT")
    assert len(vevents) == info["dates"], (len(vevents), info["dates"])
    for ve in vevents:
        start, end = ve.decoded("DTSTART"), ve.decoded("DTEND")
        assert type(start) is date and type(end) is date, "all-day"
        assert end - start == timedelta(days=1)
        ev_id = str(ve["UID"]).rsplit("-", 1)[0]
        assert str(ve["SUMMARY"]).startswith(events[ev_id]["title"]), ve["SUMMARY"]
        alarms = ve.walk("VALARM")
        want = 1 if info["includeReminders"] and events[ev_id]["alarm"] >= 0 else 0
        assert len(alarms) == want
        for a in alarms:
            trig = a.decoded("TRIGGER")
            fire = datetime.combine(start, datetime.min.time()) + trig
            assert fire == datetime.combine(start - timedelta(days=events[ev_id]["alarm"]), datetime.min.time()) + timedelta(hours=9)


def check_ical_strict(text: str, info: dict) -> None:
    cal = IcsCalendarStream.calendar_from_ics(text)
    assert len(cal.events) == info["dates"]
    for ev in cal.events:
        assert isinstance(ev.dtstart, date) and not isinstance(ev.dtstart, datetime)
        assert ev.summary


def check_vobject(text: str, info: dict) -> None:
    cal = vobject.readOne(text)
    cal.validate(raiseException=True)
    assert len(cal.vevent_list) == info["dates"]


def free_port() -> int:
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def caldav(method: str, url: str, body: bytes | None = None, headers: dict | None = None) -> tuple[int, str]:
    req = urllib.request.Request(url, data=body, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read().decode("utf-8")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")


def check_radicale(fixtures: Path, manifest: dict) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        port = free_port()
        config = Path(tmp) / "config"
        config.write_text(
            f"[server]\nhosts = 127.0.0.1:{port}\n[auth]\ntype = none\n"
            f"[storage]\nfilesystem_folder = {tmp}/collections\n[logging]\nlevel = error\n"
        )
        proc = subprocess.Popen([sys.executable, "-m", "radicale", "--config", str(config)])
        try:
            base = f"http://127.0.0.1:{port}"
            for _ in range(100):
                try:
                    caldav("OPTIONS", base + "/")
                    break
                except OSError:
                    time.sleep(0.1)
            status, msg = caldav("MKCOL", base + "/tester/")
            assert status == 201, (status, msg)
            for info in manifest["files"]:
                coll = f"{base}/tester/{info['file'].removesuffix('.ics')}/"
                body = (fixtures / info["file"]).read_bytes()
                status, msg = caldav("PUT", coll, body, {"Content-Type": "text/calendar; charset=utf-8"})
                assert status in (201, 204), (info["file"], status, msg)
                # Radicale splits the calendar into one item per UID.
                status, listing = caldav("PROPFIND", coll, b"", {"Depth": "1"})
                assert status == 207, status
                responses = listing.count("<response>")
                assert responses - 1 == info["dates"], (info["file"], responses, listing[:600])
                # Its own time-range search finds each event on its day, and only there.
                text = body.decode("utf-8")
                cal = icalendar.Calendar.from_ical(text)
                checked = 0
                for ve in cal.walk("VEVENT")[:: max(1, info["dates"] // 25)]:
                    day = ve.decoded("DTSTART")
                    for d, expect in ((day, True), (day + timedelta(days=1), False)):
                        q = (
                            '<?xml version="1.0" encoding="utf-8"?>'
                            '<C:calendar-query xmlns:D="DAV:" xmlns:C="urn:ietf:params:xml:ns:caldav">'
                            "<D:prop><D:getetag/><C:calendar-data/></D:prop><C:filter><C:comp-filter name=\"VCALENDAR\">"
                            f'<C:comp-filter name="VEVENT"><C:time-range start="{d:%Y%m%d}T000000Z" '
                            f'end="{d:%Y%m%d}T235959Z"/></C:comp-filter></C:comp-filter></C:filter></C:calendar-query>'
                        ).encode()
                        status, res = caldav("REPORT", coll, q, {"Depth": "1", "Content-Type": "application/xml"})
                        assert status == 207, (status, res)
                        uid = str(ve["UID"])
                        assert (uid in res) == expect, (info["file"], uid, d, expect)
                    checked += 1
                assert checked >= 20
        finally:
            proc.terminate()
            proc.wait(timeout=10)


def main() -> None:
    fixtures = Path(sys.argv[1])
    manifest = json.loads((fixtures / "manifest.json").read_text("utf-8"))
    events = {e["id"]: e for e in manifest["events"]}
    total = 0
    for info in manifest["files"]:
        text = (fixtures / info["file"]).read_text("utf-8")
        check_icalendar(text, info, events)
        check_ical_strict(text, info)
        check_vobject(text, info)
        total += info["dates"]
    check_radicale(fixtures, manifest)
    print(f"icalendar + ical + vobject + Radicale: {len(manifest['files'])} files, {total} events: ok")


if __name__ == "__main__":
    os.environ.setdefault("PYTHONIOENCODING", "utf-8")
    main()
