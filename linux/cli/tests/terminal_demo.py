#!/usr/bin/env python3
"""Films the `gahshomar` command in a real terminal window, for the visual review.

  python3 linux/cli/tests/terminal_demo.py BIN LANG OUT.mp4

Opens the system's own terminal (Terminal on macOS, Windows Terminal or the console on Windows,
a VTE terminal (xfce4-terminal) on Linux under the current X display), runs a few
commands in it one after another while ffmpeg records the screen, and writes the recording
(OUT.mp4) and its captions, one per command in LANG, each from when its output is on screen (fa or en), as OUT.steps.json. The caption
band is added on Linux (qa/caption_video.py, which needs Vazirmatn and raqm). The date is pinned to
Friday 27 Azar 1405 (18 December 2026) with GAHSHOMAR_TODAY, as in the other apps' films.
"""
import json
import os
import platform
import shutil
import subprocess
import sys
import tempfile
import threading
import time

TODAY = '2026-12-18'
# (command after `gahshomar`, caption in English, caption in Persian)
STEPS = [
    ('today', "Today's date in both calendars", 'تاریخ امروز به شمسی و میلادی'),
    ('month', 'This month in the Persian calendar, today marked', 'این ماه در گاه‌شمار شمسی، امروز نشان‌دار'),
    ('upcoming', 'Your yearly events and occasions in the next 60 days', 'رویدادهای سالانه و مناسبت‌های ۶۰ روز آینده'),
    ('convert 1405-01-01', 'A Persian date in the Gregorian calendar', 'تبدیل تاریخ شمسی به میلادی'),
    ('panel --style numeric', 'The date for a menu bar or status line', 'تاریخ برای نوار منو یا خط وضعیت'),
]
# GAHSHOMAR_DEMO_ONLY=today,upcoming films only those.
if os.environ.get('GAHSHOMAR_DEMO_ONLY'):
    STEPS = [s for s in STEPS if s[0].split()[0] in os.environ['GAHSHOMAR_DEMO_ONLY'].split(',')]
PAUSE = 4.0


def main():
    binary, lang, out = os.path.abspath(sys.argv[1]), sys.argv[2], os.path.abspath(sys.argv[3])
    work = tempfile.mkdtemp(prefix='gahshomar-term-')
    stamps = os.path.join(work, 'stamps.txt')
    done = os.path.join(work, 'done')
    raw = os.path.join(work, 'raw.mp4')
    system = platform.system()

    if system == 'Windows':
        script = os.path.join(work, 'demo.cmd')
        lines = ['@echo off', 'chcp 65001 > nul', 'mode con: cols=96 lines=34', f'set GAHSHOMAR_TODAY={TODAY}', 'cls',
                 'ping -n 3 127.0.0.1 > nul']
        for cmd, _, _ in STEPS:
            lines += [f'echo ^> gahshomar --lang {lang} {cmd}', f'"{binary}" --lang {lang} {cmd}',
                      f'"{sys.executable}" -c "import time; print(time.time())" >> "{stamps}"',
                      'echo.', f'ping -n {int(PAUSE) + 1} 127.0.0.1 > nul']
        lines += [f'echo done> "{done}"', 'ping -n 3 127.0.0.1 > nul']
        with open(script, 'w', encoding='utf-8') as f:
            f.write('\r\n'.join(lines) + '\r\n')
        grab = ['-f', 'gdigrab', '-framerate', '10', '-draw_mouse', '0', '-i', 'desktop']
        # Windows Terminal where there is one (as on Windows 11), else the console host;
        # maximized, so the film shows the terminal and nothing behind it.
        # GAHSHOMAR_DEMO_CONSOLE=1 films the old console window all the same.
        wt = None if os.environ.get('GAHSHOMAR_DEMO_CONSOLE') else shutil.which('wt')
        # A readable size, only on CI: on someone's own PC their terminal settings stay as they are.
        if wt and os.environ.get('GITHUB_ACTIONS'):
            local = os.environ['LOCALAPPDATA']
            # With no profile listed here, the terminal shows an error box over the film from its
            # second start on ("All profiles were hidden in your settings").
            profile = '{0caa0dad-35be-5f56-a8ff-afceeeaa6101}'
            settings = {'defaultProfile': profile, 'profiles': {
                'defaults': {'font': {'size': 18}},
                'list': [{'guid': profile, 'name': 'Command Prompt', 'commandline': 'cmd.exe', 'hidden': False}]}}
            # Installed as a package, or unpacked from its zip.
            for state in (os.path.join(local, 'Packages', 'Microsoft.WindowsTerminal_8wekyb3d8bbwe', 'LocalState'),
                          os.path.join(local, 'Microsoft', 'Windows Terminal')):
                os.makedirs(state, exist_ok=True)
                with open(os.path.join(state, 'settings.json'), 'w', encoding='utf-8') as f:
                    json.dump(settings, f)
        start_terminal = (lambda: subprocess.Popen([wt, '-w', 'new', '--maximized', 'cmd.exe', '/c', script])) if wt \
            else (lambda: subprocess.Popen(['cmd.exe', '/c', 'start', '/max', 'conhost.exe', 'cmd.exe', '/c', script]))
    elif system == 'Darwin':
        script = os.path.join(work, 'demo.command')
        # The window fills the screen with a readable font, so the film shows the terminal and
        # nothing behind it (Terminal scripting itself needs no permission).
        fill = ('tell application "Terminal" to tell front window\n'
                'set font size of current settings to 15\n'
                'set zoomed to true\nend tell')
        lines = ['#!/bin/bash', f'export GAHSHOMAR_TODAY={TODAY}', f"osascript -e '{fill}' || true", 'clear', 'sleep 2']
        for cmd, _, _ in STEPS:
            lines += [f'printf "\\033[1m$ gahshomar --lang {lang} {cmd}\\033[0m\\n"',
                      f'"{binary}" --lang {lang} {cmd}',
                      f'python3 -c "import time; print(time.time())" >> "{stamps}"', 'echo', f'sleep {PAUSE}']
        lines += [f'touch "{done}"', 'sleep 2', 'exit']
        with open(script, 'w', encoding='utf-8') as f:
            f.write('\n'.join(lines) + '\n')
        os.chmod(script, 0o755)
        screen = subprocess.run(['ffmpeg', '-f', 'avfoundation', '-list_devices', 'true', '-i', ''],
                                capture_output=True, text=True).stderr
        idx = next((l.split('[')[2].split(']')[0] for l in screen.splitlines() if 'Capture screen 0' in l), '1')
        grab = ['-f', 'avfoundation', '-framerate', '10', '-capture_cursor', '0', '-i', f'{idx}:none']
        start_terminal = lambda: subprocess.Popen(['open', '-a', 'Terminal', script])
    else:
        # Linux: an X display (Xvfb in CI and locally), a VTE terminal like GNOME's (it shapes
        # and orders Persian text).
        script = os.path.join(work, 'demo.sh')
        lines = ['#!/bin/bash', f'export GAHSHOMAR_TODAY={TODAY}', 'clear', 'sleep 2']
        for cmd, _, _ in STEPS:
            lines += [f'printf "\\033[1m$ gahshomar --lang {lang} {cmd}\\033[0m\\n"',
                      f'"{binary}" --lang {lang} {cmd}',
                      f'"{sys.executable}" -c "import time; print(time.time())" >> "{stamps}"', 'echo', f'sleep {PAUSE}']
        lines += [f'touch "{done}"', 'sleep 2']
        with open(script, 'w', encoding='utf-8') as f:
            f.write('\n'.join(lines) + '\n')
        os.chmod(script, 0o755)
        display = os.environ.get('DISPLAY', ':0')
        grab = ['-f', 'x11grab', '-framerate', '10', '-video_size', os.environ.get('GAHSHOMAR_SCREEN', '1280x800'),
                '-i', display]
        # Colours set for each film (light grey on black, or black on white with
        # GAHSHOMAR_TERM_LIGHT), in the terminal's settings store (xfconf).
        light = bool(os.environ.get('GAHSHOMAR_TERM_LIGHT'))
        fg, bg = ('#1e1e1e', '#ffffff') if light else ('#e6e6e6', '#000000')
        for prop, kind, value in [('/color-foreground', 'string', fg), ('/color-background', 'string', bg),
                                  ('/color-cursor', 'string', fg), ('/color-bold', 'string', fg),
                                  ('/color-bold-use-default', 'bool', 'false'),
                                  ('/misc-default-geometry', 'string', '128x42')]:
            subprocess.run(['xfconf-query', '-c', 'xfce4-terminal', '-p', prop, '-n', '-t', kind, '-s', value], check=True)
        env = dict(os.environ)
        start_terminal = lambda: subprocess.Popen(env=env, args=['xfce4-terminal', '--disable-server', '--geometry=128x42+0+0',
                                                   '--hide-menubar', '--hide-toolbar', '--hide-scrollbar',
                                                   '-x', script])

    rec = subprocess.Popen(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-nostats', '-progress', 'pipe:1', '-y', *grab,
                            '-vf', 'scale=trunc(iw/2)*2:trunc(ih/2)*2', '-c:v', 'libx264', '-preset', 'veryfast', '-tune', 'zerolatency',
                            '-pix_fmt', 'yuv420p', '-crf', '28', raw], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
    # When the recording's first frame was taken: from ffmpeg's progress (frames so far at 10 a
    # second; zerolatency, so the count is not held back by the encoder's lookahead).
    first = {}

    def watch():
        for line in rec.stdout:
            if line.startswith('frame=') and 'at' not in first:
                n = int(line.split('=')[1] or 0)
                if n > 0:
                    first['at'] = time.time() - n / 10.0
    threading.Thread(target=watch, daemon=True).start()
    while 'at' not in first and rec.poll() is None:
        time.sleep(0.1)
    if 'at' not in first:
        raise SystemExit('the screen recording did not start')
    time.sleep(1.5)
    rec_start = first['at']
    start_terminal()
    deadline = time.time() + 120
    while not os.path.exists(done) and time.time() < deadline:
        time.sleep(0.5)
    time.sleep(1.5)
    rec.stdin.write('q')
    rec.stdin.flush()
    rec.wait(30)
    if not os.path.exists(done):
        raise SystemExit('the terminal did not finish the commands')

    with open(stamps, encoding='utf-8') as f:
        marks = [l.strip() for l in f if l.strip()]
    times = [float(m) - rec_start for m in marks]
    if len(times) != len(STEPS):
        raise SystemExit(f'{len(times)} of {len(STEPS)} commands ran')
    steps = [{'t': max(0.0, t), 'text': (fa if lang == 'fa' else en)} for t, (_, en, fa) in zip(times, STEPS)]
    # Start on the first command's output, not on an empty terminal opening.
    start = max(0.0, times[0] + 0.2)
    steps = [{'t': max(0.0, s['t'] - start), 'text': s['text']} for s in steps]
    os.makedirs(os.path.dirname(out), exist_ok=True)
    # The films run on a fixed day (GAHSHOMAR_TODAY): leave out the system clock in the taskbar
    # (Windows) or the menu bar (macOS), which shows the real date.
    crop = {'Windows': ['-vf', 'crop=iw:ih-60:0:0,scale=trunc(iw/2)*2:trunc(ih/2)*2'],
            'Darwin': ['-vf', 'crop=iw:ih-30:0:30,scale=trunc(iw/2)*2:trunc(ih/2)*2']}.get(system, [])
    subprocess.run(['ffmpeg', '-hide_banner', '-loglevel', 'error', '-y', '-ss', f'{start:.2f}', '-i', raw, *crop,
                    '-c:v', 'libx264', '-preset', 'veryfast', '-pix_fmt', 'yuv420p', '-crf', '28', out], check=True)
    with open(out[:-4] + '.steps.json', 'w', encoding='utf-8') as f:
        json.dump(steps, f, ensure_ascii=False)
    print(f'{out}: {len(steps)} commands')


if __name__ == '__main__':
    main()
