#!/usr/bin/env python3
"""Checks that the app did what ci-shots.sh pressed, tapped and dragged.

    check-walk.py WALK.txt APP.log

WALK.txt holds one line per press: "page 0" (Today), "page 1" (Coming up), "page convert",
and in the converter "up", "down", "start", "menu", "tap PART" or "drag PART up|down"
(PART: 0 to 7, or "year" for either part of the Gregorian year), and in the settings
"set NAME VALUE" (NAME: faces, occasions, afghan or lang) for the one setting a press or a tap
changed, and what it became.
APP.log has what the app printed (Walk in Ui.mc, in the walk-through build): "page=1",
"input=tap part=5 persian=[1405, 10, 3] gregorian=[2026, 12, 24]" and, after a change in the
settings, all of them: "setting faces=true occasions=false afghan=false lang=en".
"""
import re
import sys


NAMES = ("faces", "occasions", "afghan", "lang")


def check(walk, log):
    """The first thing that went wrong, or None."""
    done = []
    shown = None
    for m in re.finditer(r"page=(\w+)|input=(\w+) part=(\d) persian=\[([\d, ]+)\] gregorian=\[([\d, ]+)\]"
                         r"|setting faces=(\w+) occasions=(\w+) afghan=(\w+) lang=(\w+)", log):
        if m[1]:
            # A page also reports when it is shown again, such as after the settings.
            if m[1] != shown:
                done.append(("page", m[1], None))
            shown = m[1]
        elif m[6]:
            done.append(("set", dict(zip(NAMES, m.group(6, 7, 8, 9))), None))
        else:
            done.append((m[2], int(m[3]), [[int(v) for v in m[k].split(",")] for k in (4, 5)]))
    i, part, dates = 0, 0, None
    # A fresh install: everything on but the Afghan names; the language is the build's.
    settings = {"faces": "true", "occasions": "true", "afghan": "false", "lang": None}
    for n, line in enumerate(walk, 1):
        want = line.split()
        where = f"press {n} ({line})"
        if i >= len(done):
            return f"{where}: the app did not react"
        kind, now, last = done[i]
        i += 1
        if want[0] == "page":
            if (kind, now) != ("page", want[1]):
                return f"{where}: the app got {kind} {now}"
            part, dates = 0, None  # the converter opens on the first part
            continue
        if want[0] == "set":
            if kind != "set":
                return f"{where}: the app got {kind}"
            # That setting has the new value, and no other one changed.
            for name in NAMES:
                old = want[2] if name == want[1] else settings[name]
                if old is not None and now[name] != old:
                    return f"{where}: {name} is {now[name]}"
            settings = now
            continue
        if kind == "set":
            return f"{where}: the app changed a setting"
        if want[0] == "drag":
            # A moving finger reports every step; a short one may arrive as a swipe.
            if kind not in ("drag", "swipe"):
                return f"{where}: the app got {kind}"
            steps = [last]
            while i < len(done) and done[i][0] in ("drag", "swipe"):
                _, now, last = done[i]
                steps.append(last)
                i += 1
            expected = [6, 7] if want[1] == "year" else [int(want[1])]
        elif kind != want[0]:
            return f"{where}: the app got {kind}"
        else:
            expected = [(part + 1) % 8] if kind == "start" else [int(want[1])] if kind == "tap" else [part]
        if now not in expected:
            return f"{where}: part {now} is selected, not {expected}"
        if dates:
            if want[0] in ("start", "tap", "menu"):
                if last != dates:
                    return f"{where}: the date changed"
            elif last == dates:
                return f"{where}: the date did not change"
            cal, k = divmod(now, 4)
            field = [2, 1, 0, 0][k]
            old, new = dates[cal][field], last[cal][field]
            if want[0] in ("up", "down"):
                step = (1 if want[0] == "up" else -1) * (10 if k == 2 else 1)
                around = field > 0 and 1 in (old, new)
                if new - old != step and not around:
                    return f"{where}: {dates[cal]} became {last[cal]}"
            elif want[0] == "drag":
                # Every step goes the finger's way; months go round, so by less than half a year.
                for before, after in zip([dates] + steps, steps):
                    moved = after[cal][field] - before[cal][field]
                    if field == 1:
                        moved = (moved + 6) % 12 - 6
                    if moved == 0 or (moved > 0) != (want[2] == "up"):
                        return f"{where}: {before[cal]} became {after[cal]}"
        part, dates = now, last
    if i != len(done):
        return f"the app reacted {len(done) - i} times more than it was pressed"
    return None


if __name__ == "__main__":
    with open(sys.argv[1]) as f:
        presses = [line.strip() for line in f if line.strip()]
    with open(sys.argv[2], errors="replace") as f:
        wrong = check(presses, f.read())
    if wrong:
        sys.exit(f"{sys.argv[2]}: {wrong}")
    print(f"{sys.argv[2]}: all {len(presses)} presses did the right thing")
