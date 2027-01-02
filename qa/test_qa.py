"""Tests that the decision checks catch the mistakes they exist for.  python3 -m pytest qa"""
import importlib.util
import json
import os
import shutil
import re
import subprocess
import sys
import time

import numpy as np
import pytest
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import check  # noqa: E402
import icons  # noqa: E402
import media  # noqa: E402
import review_folder  # noqa: E402

VAZIR = '/usr/share/fonts/truetype/vazirmatn/Vazirmatn-Medium.ttf'


def letter_in_circle(path):
    """The made-up watch icon that slipped through once: a letter in a ring."""
    im = Image.new('RGB', (500, 500), 'black')
    d = ImageDraw.Draw(im)
    d.ellipse((30, 30, 470, 470), outline='white', width=24)
    try:
        f = ImageFont.truetype(VAZIR, 220)
    except OSError:
        f = ImageFont.load_default()
    d.text((250, 260), 'ش', font=f, fill='white', anchor='mm')
    im.save(path)


def test_real_icons_pass():
    files = [p for p in check.tracked() if p.startswith(('web/public/', 'ios/', 'android/'))]
    assert icons.check_same(ROOT, files) == []


def test_made_up_icon_fails(tmp_path):
    os.makedirs(tmp_path / 'garmin/resources/drawables')
    letter_in_circle(tmp_path / 'garmin/resources/drawables/launcher_icon.png')
    os.makedirs(tmp_path / 'data/icons/hicolor/256x256/apps')
    os.makedirs(tmp_path / 'data/icons/hicolor/scalable/apps')
    shutil.copy(os.path.join(ROOT, icons.REF_PNG), tmp_path / icons.REF_PNG)
    shutil.copy(os.path.join(ROOT, icons.REF_SVG), tmp_path / icons.REF_SVG)
    out = icons.check_same(str(tmp_path), ['garmin/resources/drawables/launcher_icon.png'])
    assert out and 'not the Gahshomar icon' in out[0]


def test_icon_without_its_marks_fails(tmp_path):
    for p in (icons.REF_PNG, icons.REF_SVG, 'garmin/resources/drawables/launcher_icon.png'):
        os.makedirs(os.path.dirname(tmp_path / p), exist_ok=True)
    shutil.copy(os.path.join(ROOT, icons.REF_PNG), tmp_path / icons.REF_PNG)
    shutil.copy(os.path.join(ROOT, icons.REF_SVG), tmp_path / icons.REF_SVG)
    grey = Image.open(os.path.join(ROOT, 'garmin/resources/drawables/launcher_icon.png')).convert('LA').convert('RGBA')
    grey.save(tmp_path / 'garmin/resources/drawables/launcher_icon.png')
    out = icons.check_same(str(tmp_path), ['garmin/resources/drawables/launcher_icon.png'])
    assert out and 'New Year mark' in out[0]


def test_icon_with_margin_fails_full_bleed(tmp_path):
    os.makedirs(tmp_path / 'web/public')
    src = Image.open(os.path.join(ROOT, icons.REF_PNG)).convert('RGBA')
    tile = Image.new('RGBA', (256, 256), 'white')
    tile.alpha_composite(src)
    tile.convert('RGB').save(tmp_path / 'web/public/apple-touch-icon.png')
    out = icons.check_full_bleed(str(tmp_path), ['web/public/apple-touch-icon.png'])
    assert out and 'corner' in out[0]


def test_private_words_are_found_without_being_written_here():
    hashes = check.private_hashes()
    assert hashes
    assert not check.private_hits("Sara's birthday, Yalda night", hashes)


def test_every_rule_is_checked_or_reviewed():
    for r in check.load_rules():
        assert r.get('auto') or r.get('review'), r['id']
        if r.get('auto'):
            assert r['auto'] in check.CHECKS, r['id']


needs_media = pytest.mark.skipif(not (shutil.which('ffmpeg') and shutil.which('tesseract') and os.path.exists(VAZIR)),
                                 reason='needs ffmpeg, tesseract and fonts-vazirmatn')


def make_video(path, seconds=24):
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-f', 'lavfi', '-i', f'testsrc2=size=480x800:rate=10:duration={seconds}',
                    '-pix_fmt', 'yuv420p', path], check=True)


def test_short_name_in_a_page_title_fails(tmp_path, monkeypatch):
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    (tmp_path / 'web').mkdir()
    page = tmp_path / 'web' / 'index.html'
    page.write_text('<title>گاه‌شمار</title>', encoding='utf-8')
    assert len(check.full_app_name(['web/index.html'])) == 1
    page.write_text('<title>گاه‌شمار، تقویم شمسی</title>', encoding='utf-8')
    assert check.full_app_name(['web/index.html']) == []


def test_occasion_copies_must_say_what_the_core_says(tmp_path, monkeypatch):
    real = check.text_of(check.OCCASIONS_RS)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    for p in (check.OCCASIONS_RS, check.GARMIN_TABLES, check.GNOME_TABLES):
        os.makedirs(os.path.dirname(tmp_path / p), exist_ok=True)
    (tmp_path / check.OCCASIONS_RS).write_text(real)
    core = check.core_occasions()
    assert core['mehregan'] == ('Mehregan', 7, 10) and core['chaharshanbe-suri'][1:] == (0, 0) and len(core) == 13
    months, days = [m for _, m, _ in core.values()], [d for _, _, d in core.values()]
    garmin = f'const OCC_MONTH = {months};\nconst OCC_DAY = {days};\n'
    gnome = json.dumps({'occasions': [{'key': k, 'm': m, 'd': d} for k, (_, m, d) in core.items()]}, indent=2, sort_keys=True)
    files = [check.OCCASIONS_RS, check.GARMIN_TABLES, check.GNOME_TABLES]

    def problems(g=garmin, n=gnome, c=real):
        for p, t in ((check.OCCASIONS_RS, c), (check.GARMIN_TABLES, g), (check.GNOME_TABLES, n)):
            (tmp_path / p).write_text(t)
        return check.occasion_dates_match_the_core(files)

    assert problems() == []
    # Mehregan left on 16 Mehr in one copy: that copy fails, and only it.
    bad = problems(g=garmin.replace('10, 20, 30', '16, 20, 30'))
    assert len(bad) == 1 and bad[0].startswith(check.GARMIN_TABLES), bad
    bad = problems(n=gnome.replace('"d": 10,\n      "key": "mehregan"', '"d": 16,\n      "key": "mehregan"'))
    assert len(bad) == 1 and bad[0].startswith(check.GNOME_TABLES), bad
    # The core itself moved back to 16 Mehr: the decision fails, and so does every copy.
    bad = problems(c=real.replace('Rule::Fixed(7, 10)', 'Rule::Fixed(7, 16)'))
    assert any('mehregan is decided to be on 7/10' in b for b in bad) and len(bad) == 3, bad


def test_a_surface_that_guesses_the_calendar_itself_fails(tmp_path, monkeypatch):
    assert check.typed_dates_read_by_the_core(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    p = 'kde/model/src/search.rs'
    os.makedirs(os.path.dirname(tmp_path / p))
    (tmp_path / p).write_text('fn parse_date(q: &str) {\n    let cal = if y < 1700 { CalendarKind::Persian } else { CalendarKind::Gregorian };\n}\n')
    bad = check.typed_dates_read_by_the_core([p])
    assert len(bad) == 2 and "without the core's reader" in bad[0] and f'{p}:2: guesses the calendar' in bad[1], bad
    # The core's reader, and a year in a test, pass.
    (tmp_path / p).write_text('fn parse_date(q: &str) { gahshomar_core::typed::typed_day(q, None) }\n'
                              '#[cfg(test)]\nmod tests { fn t() { assert!(y < 1799, "Persian"); } }\n')
    assert check.typed_dates_read_by_the_core([p]) == []
    cs = 'windows/GahshomarKit/Palette.cs'
    os.makedirs(os.path.dirname(tmp_path / cs))
    (tmp_path / cs).write_text('var cal = y < 1700 ? CalendarKind.Persian : CalendarKind.Gregorian;\n')
    assert len(check.typed_dates_read_by_the_core([cs])) == 2
    core = check.TYPED_READER
    os.makedirs(os.path.dirname(tmp_path / core))
    # Any other border than the year the Gregorian days begin in: the one the searches had, and
    # the one that sent the first day of the range, typed back, to the Persian year 1799.
    for year in (1700, 1800):
        (tmp_path / core).write_text(f'pub const FIRST_GREGORIAN_GUESS: i32 = {year};\n')
        assert len(check.typed_dates_read_by_the_core([core])) == 1
    (tmp_path / core).write_text('pub const FIRST_GREGORIAN_GUESS: i32 = 1799;\n')
    assert check.typed_dates_read_by_the_core([core]) == []


def test_what_is_said_about_the_dates_is_what_is_known(tmp_path, monkeypatch):
    assert check.dates_claimed_as_known(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    readme, day = 'core/README.md', check.DAY_RS
    os.makedirs(tmp_path / 'core/src')
    # The sentence the README had: more than is known, and none of the four facts.
    (tmp_path / readme).write_text("Calendar arithmetic is ICU4X's, whose Persian calendar follows\nthe official astronomical calendar from 1178 to 3000 AP.\n")
    bad = check.dates_claimed_as_known([readme])
    assert len(bad) == 6 and any('claims more than is known' in b for b in bad), bad
    (tmp_path / readme).write_text('The years 1206 to 1498 match the table. Years up to 1502 AP\n(2123) are set by astronomy; later years are\n'
                                   'projections. Dates before 1304\n(1925) may differ by a day; 1290 to 1303 use the months of the time.\n')
    assert check.dates_claimed_as_known([readme]) == []
    # The same in a doc comment and in a string that runs over lines.
    (tmp_path / day).write_text('//! 1206 to 1498 match. Through 1502 AP\n//! (2123) astronomy; then projections. Before 1304 AP\n//! (1925) a day may differ; 1290 to\n//! 1303 as written.\n'
                                + '\n'.join(c for c in check.RANGE_CONSTS) + '\n')
    assert check.dates_claimed_as_known([day]) == []
    (tmp_path / day).write_text((tmp_path / day).read_text().replace('-62_377', '-100_000'))
    bad = check.dates_claimed_as_known([day])
    assert len(bad) == 1 and 'MIN_UNIX_DAYS' in bad[0], bad


def test_the_months_of_1290_to_1303_are_one_table(tmp_path, monkeypatch):
    """Rule dates-1290-1303-as-written: the core's table is the decided one, the Garmin app and the
    GNOME extension carry the same, the documents it is tested against stay, and the texts say it."""
    assert check.months_of_1290_to_1303_one_table(check.tracked()) == []
    assert len(check.OLD_MONTHS) == 14 * 12
    # Every year is as long as the time from its Nowruz to the next: 366 days in 1292, 1296 and 1300.
    lengths = [sum(int(c) + 29 for c in check.OLD_MONTHS[12 * i:12 * i + 12]) for i in range(14)]
    assert lengths == [366 if 1290 + i in (1292, 1296, 1300) else 365 for i in range(14)]
    real = {p: check.text_of(p) for p in [check.DAY_RS, check.DOCUMENTS, 'core/tests/golden.rs', 'core/README.md'] + [p for p, _ in check.OLD_COPIES]}
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    for p, t in real.items():
        os.makedirs(os.path.dirname(tmp_path / p), exist_ok=True)
        (tmp_path / p).write_text(t)
    files = list(real) + [check.DOCUMENTS.replace('.txt', '_not_matched.txt')]
    assert check.months_of_1290_to_1303_one_table(files) == []
    day = tmp_path / check.DAY_RS
    # One month of 1299 a day longer, as if today's months were put back: a new decision, not an edit.
    row = '[31, 31, 31, 31, 32, 31, 30, 30, 29, 30, 29, 30], // 1299'
    assert row in real[check.DAY_RS]
    day.write_text(real[check.DAY_RS].replace(row, '[31, 31, 31, 31, 31, 31, 30, 30, 30, 30, 30, 29], // 1299'))
    bad = check.months_of_1290_to_1303_one_table(files)
    assert len(bad) == 1 and 'the months of 1299 are not the decided ones' in bad[0], bad
    day.write_text(real[check.DAY_RS].replace('RECONSTRUCTED_MONTHS: [[u8; 12]; 14]', 'MONTHS: [[u8; 12]; 14]'))
    assert ['no table of the months' in b for b in check.months_of_1290_to_1303_one_table(files)] == [True]
    day.write_text(real[check.DAY_RS])
    # A copy that was not written again by its generator.
    for p, _ in check.OLD_COPIES:
        (tmp_path / p).write_text(real[p].replace(check.OLD_MONTHS, check.OLD_MONTHS[:-1] + '2'))
        bad = check.months_of_1290_to_1303_one_table(files)
        assert len(bad) == 1 and bad[0].startswith(p) and 'run the generator' in bad[0], bad
        (tmp_path / p).write_text(real[p])
    # The coup's date leaves the documents; the golden test stops asking for 4 Aban 1298; the README stops saying it.
    (tmp_path / check.DOCUMENTS).write_text(real[check.DOCUMENTS].replace('1921-02-21 1299-12-03 G', '1921-02-22 1299-12-03 G'))
    assert ['"1921-02-21 1299-12-03 G" is gone' in b for b in check.months_of_1290_to_1303_one_table(files)] == [True]
    (tmp_path / check.DOCUMENTS).write_text(real[check.DOCUMENTS])
    assert any('not give' in b for b in check.months_of_1290_to_1303_one_table(list(real)))
    assert any('are missing' in b for b in check.months_of_1290_to_1303_one_table([check.DAY_RS]))
    (tmp_path / 'core/tests/golden.rs').write_text(real['core/tests/golden.rs'].replace('"1919-10-28"', '"1919-10-27"'))
    assert ['1919-10-28' in b for b in check.months_of_1290_to_1303_one_table(files)] == [True]
    (tmp_path / 'core/tests/golden.rs').write_text(real['core/tests/golden.rs'])
    (tmp_path / 'core/README.md').write_text(real['core/README.md'].replace('4 Aban 1298', '4 Aban'))
    assert ['core/README.md: must say' in b for b in check.months_of_1290_to_1303_one_table(files)] == [True]


def test_every_app_shows_the_note_of_old_dates(tmp_path, monkeypatch):
    """Rule dates-1290-1303-as-written: the day panel of every app, and each assistant's answer, has the
    core's sentence for a date before 1304. It was once in the web and KDE apps only."""
    shown = [p for p, _ in check.OLD_SHOWN]
    assert set(shown) <= set(check.tracked())
    # Every app with a day panel is on the list; the watches are not.
    for app in ('web/', 'kde/', 'linux/gtk/', 'windows/', 'android/app/', 'ios/Gahshomar/', 'ios/GahshomarMac/', 'linux/gnome-shell/'):
        assert any(p.startswith(app) for p in shown), app
    assert not any('Watch' in p or 'wear' in p or p.startswith('garmin/') for p in shown)
    real = {p: check.text_of(p) for p in shown}
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    for p, text in real.items():
        os.makedirs(os.path.dirname(tmp_path / p), exist_ok=True)
        (tmp_path / p).write_text(text)
    assert check.months_of_1290_to_1303_one_table(shown) == []
    for p, rx in check.OLD_SHOWN:
        (tmp_path / p).write_text(re.sub(rx, 'gone', real[p]))
        bad = check.months_of_1290_to_1303_one_table(shown)
        assert len(bad) == 1 and bad[0].startswith(p + ': must show'), (p, bad)
        (tmp_path / p).write_text(real[p])


def test_front_page_with_its_own_dates_fails(tmp_path, monkeypatch):
    """The front page once worked the date out with the browser's calendar and knew five occasions."""
    assert check.site_date_from_core(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    monkeypatch.setattr(check, 'web_new_day', lambda: [])  # the next test's
    for d in ('site', 'web/src'):
        os.makedirs(tmp_path / d)
    (tmp_path / 'web/src/site.ts').write_text('export {};\n')
    (tmp_path / 'web/vite.config.ts').write_text("input: { 'site-core': 'src/site.ts' }, entryFileNames: () => 'site-core.js'\n")
    files = ['site/index.html', 'web/vite.config.ts', 'web/src/site.ts']
    page = tmp_path / 'site/index.html'
    page.write_text("<script>\nconst m = await import(new URL('app/site-core.js', document.baseURI).href);\n</script>\n")
    assert check.site_date_from_core(files) == []
    for own, what in (("new Intl.DateTimeFormat('en-u-ca-persian-nu-latn')", 'asks the browser'), ("now.toLocaleDateString('fa-IR')", 'asks the browser'),
                      ('const OCC = [[9, 30, 0], [1, 1, 2]];', 'occasions of its own'), ("occ: ['Yalda night', 'Nowruz'],", 'occasions of its own')):
        page.write_text("<script>\nimport('app/site-core.js');\n" + own + '\n</script>\n')
        bad = check.site_date_from_core(files)
        assert bad and all(b.startswith('site/index.html:3: ') and what in b for b in bad), (own, bad)
    page.write_text('<script>render(lang);</script>\n')
    assert ['does not load the core' in b for b in check.site_date_from_core(files)] == [True]
    # The build must write the file the page asks for, under that name.
    page.write_text("<script>import('app/site-core.js');</script>\n")
    (tmp_path / 'web/vite.config.ts').write_text("build: { target: 'es2022' },\n")
    assert len(check.site_date_from_core(files)) == 2
    assert any('web/src/site.ts is missing' in b for b in check.site_date_from_core(files[:2]))


def test_web_turns_to_the_new_day(tmp_path, monkeypatch):
    """Rule site-date-from-core, issue #379: the web app waited up to 30 seconds after it was shown again."""
    wf = '.github/workflows/web.yml'
    for f in (check.WEB_APP, 'site/index.html', wf, check.WEB_CLOCK):
        os.makedirs(os.path.dirname(tmp_path / f), exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.web_new_day() == []

    def broken(f, old, new):
        text = (tmp_path / f).read_text(encoding='utf-8')
        assert text.count(old) == 1, (f, old)
        (tmp_path / f).write_text(text.replace(old, new), encoding='utf-8')
        said = check.web_new_day()
        (tmp_path / f).write_text(text, encoding='utf-8')
        assert len(said) == 1, said
        return said[0]

    assert 'every 30 seconds' in broken(check.WEB_APP, 'setInterval(check, 30000)', '0')
    assert 'every 30 seconds' in broken('site/index.html', 'setInterval(tick, 30000);', '')
    for line in ("document.addEventListener('visibilitychange', shown);", "    addEventListener('pageshow', check);"):
        assert 'App.tsx: does not look at the day when it is shown again' in broken(check.WEB_APP, line, '')
    assert 'index.html: does not look' in broken('site/index.html', "document.addEventListener('visibilitychange'", "document.addEventListener('x'")
    assert 'does not end with' in broken(wf, 'run: npm run e2e:clock', 'run: true')
    assert 'does not end with' in broken(wf, '        if: always()\n        run: web/e2e/real-clock.sh restore', '        run: web/e2e/real-clock.sh restore')
    assert 'does not end with' in broken(wf, 'run: web/e2e/real-clock.sh restore\n', 'run: web/e2e/real-clock.sh restore\n      - uses: actions/upload-artifact@v4\n')
    assert 'not one of GitHub' in broken(check.WEB_CLOCK, '|| [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ]', '')


def test_the_runners_clock_is_right_after_the_web_test(tmp_path):
    """web/e2e/real-clock.sh with stand-ins: `sudo` only writes down what it would do, and no other is in its PATH,
    so this changes no clock. It refuses without GitHub's two variables, stops network time before the first time it
    sets the clock, and puts back the right time, the zone and network time."""
    script, calls = os.path.join(ROOT, check.WEB_CLOCK), tmp_path / 'calls'
    bin_ = tmp_path / 'bin'
    bin_.mkdir()
    for tool in ('bash', 'awk', 'date', 'rm'):
        os.symlink(shutil.which(tool), bin_ / tool)
    for name, text in {'sudo': 'echo "$*" >> "$CALLS"; [ "$1" != "${FAILS:-}" ]',
                       'timedatectl': 'case "$*" in "show -p Timezone --value") echo Europe/Oslo ;; "show -p NTP --value") echo "${NTP:-yes}" ;; *) exit 9 ;; esac'}.items():
        (bin_ / name).write_text(f'#!{shutil.which("bash")}\n{text}\n')
        (bin_ / name).chmod(0o755)
    github = {'GITHUB_ACTIONS': 'true', 'RUNNER_ENVIRONMENT': 'github-hosted'}

    def run(*args, env=github, **more):
        calls.write_text('')
        r = subprocess.run([shutil.which('bash'), script, *args], capture_output=True, text=True,
                           env={'PATH': str(bin_), 'RUNNER_TEMP': str(tmp_path), 'CALLS': str(calls), **env, **more})
        return r.returncode, r.stdout, calls.read_text().splitlines()

    for env in ({}, {'GITHUB_ACTIONS': 'true'}, {**github, 'RUNNER_ENVIRONMENT': 'self-hosted'}):
        for args in (('now',), ('set', '2026-12-29T23:59:00Z', 'Etc/UTC'), ('zone', 'Asia/Tokyo'), ('restore',)):
            assert run(*args, env=env) == (2, '', []), (env, args)
    code, out, did = run('restore')
    assert code == 0 and 'Nothing to do' in out and did == []
    for ntp in ('yes', 'no'):
        first = ['timedatectl set-timezone Etc/UTC', 'date -u -s 2026-12-29T23:59:00Z']
        assert run('set', '2026-12-29T23:59:00Z', 'Etc/UTC', NTP=ntp)[2] == ['timedatectl set-ntp false', *first]
        assert run('set', '2026-12-29T23:59:00Z', 'Etc/UTC')[2] == first
        assert run('zone', 'Asia/Tokyo')[2] == ['timedatectl set-timezone Asia/Tokyo']
        assert abs(float(run('now')[1]) - time.time()) < 5
        # A step that fails keeps what is needed to try again, and does not keep the others from running.
        code, out, did = run('restore', FAILS='date')
        assert code == 1 and '::error' in out and did[1] == 'timedatectl set-timezone Europe/Oslo'
        code, out, did = run('restore')
        assert code == 0 and did[1:] == ['timedatectl set-timezone Europe/Oslo'] + ['timedatectl set-ntp true'] * (ntp == 'yes')
        assert did[0].startswith('date -u -s @') and abs(float(did[0].split('@')[1]) - time.time()) < 5
        assert 'Nothing to do' in run('restore')[1]


def test_support_page_is_checked(tmp_path, monkeypatch):
    assert check.support_page(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    for d in ('site/support', 'site/tools'):
        os.makedirs(tmp_path / d)
    files = ['site/support/index.html', 'site/index.html', 'site/tools/build_site.py']
    assert check.support_page(files[1:]) == ['site/support/index.html is missing']
    part = '<section lang="{}">' + check.SUPPORT_LINK + ' <a href="https://github.com/Gahshomar/gahshomar/issues">x</a> <a href="../privacy/">y</a> {}</section>'
    # the fonts' code points and sizes in the style sheet are no phone numbers
    style = '<style>@font-face{unicode-range:U+0600-06FF,U+0750-077F,U+1EE00-1EE03}h1{font:800 32px/1.25 x}</style>'

    def write(en='Last updated 30 December 2026.', fa='آخرین به‌روزرسانی: ۹ دی ۱۴۰۵.', build="for d in ('privacy', 'support', 'code-signing'):",
              foot='<a href="support/">Support</a>'):
        (tmp_path / files[0]).write_text(style + part.format('en', en) + part.format('fa', fa), encoding='utf-8')
        (tmp_path / files[1]).write_text(foot)
        (tmp_path / files[2]).write_text(build)
        return check.support_page(files)

    assert write() == []
    other = 'help@example.org'
    for contact in (f'Write to {other}.', check.SUPPORT_LINK.replace(check.SUPPORT_EMAIL, other), check.SUPPORT_LINK.replace('mailto:' + check.SUPPORT_EMAIL, 'mailto:' + other),
                    check.SUPPORT_LINK.replace('" dir', f'?cc={other}" dir'),  # somebody else gets it too
                    f'Write to {check.SUPPORT_EMAIL}.', check.SUPPORT_LINK.replace(' dir="ltr"', ''),  # no link, or one that Persian text turns round
                    'Write to help&#64;example.org.', '<a href="MAILTO:help%40example.org">Mail</a>',
                    '<a href="mailto:x">Mail</a>', 'Call +41 44 123 45 67.', '<a href="tel:1">Call</a>', 'Call 021-5550-1234'):
        assert any('no email address but' in b for b in write(en=contact)), contact
    assert any('no phone number' in b for b in write(fa='تلفن ۰۲۱-۵۵۵۰-۱۲۳۴'))
    assert any('does not copy the Support page' in b for b in write(build="for d in ('privacy', 'code-signing'):"))
    assert any('footer' in b for b in write(foot='<a href="privacy/">Privacy</a>'))
    # the address is missing in one language, or comes after GitHub
    assert write() == []
    for spoiled in (part.replace(check.SUPPORT_LINK, ''), part.replace(check.SUPPORT_LINK, '').replace('{}</section>', check.SUPPORT_LINK + '{}</section>'),
                    part.replace(check.SUPPORT_LINK, 'گیت‌هاب ' + check.SUPPORT_LINK), part.replace(check.SUPPORT_LINK, 'GitHub ' + check.SUPPORT_LINK)):
        (tmp_path / files[0]).write_text(part.format('en', '') + spoiled.format('fa', ''), encoding='utf-8')
        bad = check.support_page(files)
        assert len(bad) == 1 and 'Persian part does not name the email address' in bad[0], bad
    # one language alone, or a part without the way to report a problem
    assert write() == []
    (tmp_path / files[0]).write_text(part.format('en', ''), encoding='utf-8')
    assert any('no part in Persian' in b for b in check.support_page(files))
    (tmp_path / files[0]).write_text(part.format('en', '') + '<section lang="fa" dir="rtl">' + check.SUPPORT_LINK + '<a href="../privacy/">y</a></section>', encoding='utf-8')
    assert ['Persian part does not link to where a problem is reported' in b for b in check.support_page(files)] == [True]


def test_week_start_order_is_checked(tmp_path, monkeypatch):
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    (tmp_path / 'web').mkdir()
    (tmp_path / 'web' / 'bad.ts').write_text("wk: ['Saturday', 'Monday', 'Sunday'], fa: ['شنبه', 'دوشنبه', 'یکشنبه']; [6, 1, 0]\n")
    (tmp_path / 'web' / 'good.ts').write_text("wk: ['Saturday', 'Sunday', 'Monday'], fa: ['شنبه', 'یکشنبه', 'دوشنبه']; [6, 0, 1]\n")
    bad = check.week_start_order(['web/bad.ts', 'web/good.ts'])
    assert len(bad) == 3 and all(b.startswith('web/bad.ts') for b in bad)


@needs_media
def test_caption_band_roundtrip(tmp_path):
    raw, steps = str(tmp_path / 'raw.mp4'), str(tmp_path / 'steps.json')
    make_video(raw)
    json.dump([{'t': 0, 'text': 'امروز در هر دو تقویم'}, {'t': 8, 'text': 'رفتن به ماه بعد'},
               {'t': 16, 'text': 'سنجاق کردن یک روز'}], open(steps, 'w'), ensure_ascii=False)
    out = str(tmp_path / 'flow-fa.mp4')
    subprocess.run([sys.executable, os.path.join(HERE, 'caption_video.py'), raw, steps, out], check=True)
    assert media.check_video(out) == []


@needs_media
def test_uncaptioned_video_fails(tmp_path):
    raw = str(tmp_path / 'flow-en.mp4')
    make_video(raw)
    out = media.check_video(raw)
    assert any('caption band' in o for o in out)


@needs_media
def test_english_captions_on_persian_video_fail(tmp_path):
    raw, steps = str(tmp_path / 'raw.mp4'), str(tmp_path / 'steps.json')
    make_video(raw)
    json.dump([{'t': 0, 'text': 'Today in both calendars'}, {'t': 8, 'text': 'Next month'},
               {'t': 16, 'text': 'Pin a day'}], open(steps, 'w'))
    out = str(tmp_path / 'flow-fa.mp4')
    subprocess.run([sys.executable, os.path.join(HERE, 'caption_video.py'), raw, steps, out, '--lang', 'en'], check=True)
    assert any('English captions' in o for o in media.check_video(out))


def test_band_found_over_dark_picture_and_long_caption():
    import caption_video
    if not any(os.path.exists(p) for p in caption_video.FONTS['en']):
        pytest.skip('no Latin font')
    w, h = 540, 1200
    for text in ('Light mode again', 'Settings: Afghan month names (Azar becomes Qaws); then back'):
        bh = max(56, round(h * 0.09)) // 2 * 2
        frame = Image.new('RGB', (w, h + bh), (16, 16, 18))  # dark-mode app picture
        frame.paste(caption_video.render(text, w, bh, 'en', None), (0, h))
        frame = frame.resize((media.WIDTH, round(media.WIDTH * (h + bh) / w)))
        assert media.find_band(frame), text


def test_ci_paths_member_list_is_not_a_build_change():
    import ci_paths
    a = '[workspace]\nmembers = ["core", "ffi"]\ndefault-members = ["core"]\n[profile.release]\nlto = true\n'
    b = a.replace('"ffi"]', '"ffi", "mcp"]').replace('["core"]', '["core", "mcp"]')
    assert ci_paths._without_members(a) == ci_paths._without_members(b)
    assert ci_paths._without_members(a) != ci_paths._without_members(a.replace('lto = true', 'lto = false'))


def test_ci_paths_dependency_in_a_folder_is_covered():
    import ci_paths
    assert ci_paths._covered('core/**', ['core/**'])
    assert ci_paths._covered('linux/common/**', ['linux/**'])
    assert ci_paths._covered('garmin/source/Store.mc', ['garmin/**'])
    assert not ci_paths._covered('garmin/source/Store.mc', ['ios/**'])


def test_ci_paths_last_matching_pattern_decides():
    import ci_paths
    paths = ['ios/**', '!ios/Gahshomar/**', 'ios/Gahshomar/Intents.swift']
    assert ci_paths._covered('ios/GahshomarKit/**', paths)
    assert not ci_paths._covered('ios/Gahshomar/RootView.swift', paths)
    assert ci_paths._covered('ios/Gahshomar/Intents.swift', paths)


def test_mac_runners_start_only_for_the_app_that_changed():
    import ci_paths
    import yaml
    paths = {wf: yaml.safe_load(open(os.path.join(ROOT, '.github/workflows', wf)))[True]['push']['paths']
             for wf in ('ios.yml', 'macos.yml')}
    for path, ios, mac in [
        ('ios/Gahshomar/RootView.swift', True, False),
        ('ios/GahshomarUITests/LayoutChecks.swift', True, False),
        ('ios/GahshomarWatch/ComplicationViews.swift', True, False),
        ('ios/GahshomarMac/MainView.swift', False, True),
        ('ios/mac.yml', False, True),
        ('ios/scripts/mac-captions.py', False, True),
        ('ios/scripts/xcresult-shots.py', False, True),
        ('ios/scripts/record.sh', True, False),
        ('ios/scripts/build-core.sh', True, True),
        ('ios/scripts/adhoc-sign.sh', False, False),
        ('ios/GahshomarKit/Sources/GahshomarKit/Prefs.swift', True, True),
        ('ios/GahshomarWidgets/Views/Month.swift', True, True),
        ('ios/Gahshomar/Intents.swift', True, True),
        ('ios/Gahshomar/fa.lproj/Localizable.strings', True, True),
        # A version number for TestFlight changes nothing these two test.
        ('ios/testflight-version.txt', False, False),
        ('ios/mac-testflight-version.txt', False, False),
        ('android/app/build.gradle.kts', False, False),
    ]:
        assert ci_paths._covered(path, paths['ios.yml']) == ios, path
        assert ci_paths._covered(path, paths['macos.yml']) == mac, path


def test_website_pictures_wait_only_for_a_build_that_can_still_bring_them(monkeypatch):
    import datetime
    import runpy
    import subprocess
    script = runpy.run_path(os.path.join(ROOT, 'site/tools/check_sync.py'), run_name='test')
    head = subprocess.run(['git', '-C', ROOT, 'rev-parse', 'HEAD'], capture_output=True, text=True).stdout.strip()

    def run(status, conclusion=None, minutes=0):
        at = datetime.datetime.now(datetime.timezone.utc) - datetime.timedelta(minutes=minutes)
        return {'status': status, 'conclusion': conclusion, 'head_sha': head, 'html_url': 'run',
                'updated_at': at.strftime('%Y-%m-%dT%H:%M:%SZ')}

    def waiting(*args, no_machine=False):
        return script['waiting'](*args, no_machine=lambda run: no_machine)

    assert waiting([run('queued')], head, 30)
    assert waiting([run('in_progress'), run('completed', 'failure', 90)], head, 30)
    assert waiting([run('completed', 'success', 5)], head, 30)
    # Finished, and the pictures are still old: that fails, whatever else runs.
    assert not waiting([run('completed', 'success', 5)], head, 0)
    assert not waiting([run('completed', 'success', 90)], head, 30)
    assert not waiting([run('in_progress'), run('completed', 'success', 90)], head, 30)
    assert not waiting([run('completed', 'failure', 90)], head, 30)
    assert not waiting([run('completed', 'cancelled', 90)], head, 30)
    # GitHub had no machine for it: its jobs can be started again, for a day.
    assert waiting([run('completed', 'failure', 90)], head, 30, no_machine=True)
    assert not waiting([run('completed', 'failure', 25 * 60)], head, 30, no_machine=True)
    assert not waiting([run('completed', 'success', 90)], head, 30, no_machine=True)

    monkeypatch.setenv('GITHUB_REPOSITORY', 'o/r')

    def no_machine(*jobs):
        answer = json.dumps({'jobs': [{'conclusion': c, 'runner_name': m} for c, m in jobs]})
        monkeypatch.setattr(subprocess, 'run', lambda *a, **k: subprocess.CompletedProcess(a, 0, answer, ''))
        return script['no_machine']({'id': 1})

    assert no_machine(('success', 'Mac 1'), ('cancelled', None))
    assert not no_machine(('failure', 'Mac 1'), ('cancelled', None))
    assert not no_machine(('cancelled', 'Mac 1'))
    assert not no_machine()


def test_automatic_branch_ci_only_runs_on_master():
    from pathlib import Path
    import yaml

    for workflow in (Path(ROOT) / '.github/workflows').glob('*.y*ml'):
        events = yaml.safe_load(workflow.read_text())[True]  # PyYAML parses on as True
        assert not {'pull_request', 'pull_request_target', 'merge_group', 'workflow_dispatch', 'repository_dispatch'}.intersection(events), workflow
        for event in ('push', 'workflow_run'):
            if event in events:
                trigger = events[event] or {}
                if event == 'push' and trigger.get('tags') and 'branches' not in trigger:
                    continue
                assert trigger.get('branches') == ['master'], workflow


def test_clear_all_is_beside_the_title_of_the_pinned_dates(tmp_path, monkeypatch):
    """Rule clear-all-beside-title: the button is over the rows on the iPhone, as on the iPad and the Mac,
    and the UI tests look where it is before anything is scrolled."""
    files = [check.PINNED_ROWS, check.PINNED_TAB, check.PINNED_BOARD, check.PINNED_MAC, *check.PINNED_TESTS, *check.PINNED_WALKS]
    assert check.clear_all_beside_title(check.tracked()) == []
    for f in files:
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.clear_all_beside_title(files) == []
    assert check.clear_all_beside_title(['web/index.html']) == []  # a tree without the app has nothing to say

    def broken(f, old, new):
        """The check's words about the tree with `old` in `f` turned into `new`."""
        path = tmp_path / f
        text = path.read_text(encoding='utf-8')
        assert old in text, f'{f} no longer has {old!r}: this test must follow the code'
        path.write_text(text.replace(old, new), encoding='utf-8')
        said = check.clear_all_beside_title(files)
        path.write_text(text, encoding='utf-8')
        return said

    # As it was until 2026-12-30: the button as the last row of the iPhone's list.
    said = broken(check.PINNED_ROWS, 'var identifier: String?', 'var clearAll: String?\n    var identifier: String?')
    assert len(said) == 1 and 'among the rows' in said[0], said
    said = broken(check.PINNED_TAB, 'PinnedTitleBar(font: .headline)', 'Spacer()')
    assert len(said) == 1 and "the iPhone's Pinned tab does not have PinnedTitleBar" in said[0], said
    said = broken(check.PINNED_TAB, '.accessibilityIdentifier("clearAll")', '')
    assert len(said) == 1 and 'no PinnedTitleBar with the title' in said[0], said
    said = broken(check.PINNED_BOARD, 'PinnedTitleBar()', 'Spacer()')
    assert len(said) == 1 and said[0].startswith(check.PINNED_BOARD), said
    said = broken(check.PINNED_MAC, 'Button(t.clearAll)', 'Button(t.done)')
    assert len(said) == 1 and said[0].startswith(check.PINNED_MAC), said
    # A test that no longer looks, and one that scrolls the rows for the button as before.
    said = broken(check.PINNED_TESTS[0], 'checkClearAllBesideTitle("pins")', 'settle()')
    assert said == ['testPins: does not look where "Clear All" is (checkClearAllBesideTitle("pins")...)'], said
    said = broken(check.PINNED_TESTS[1], 'checkClearAllBesideTitle("layout-', 'print("layout-')
    assert len(said) == 1 and said[0].startswith('testLayouts:'), said
    said = broken(check.PINNED_WALKS[0], '        el("clearAll").tap()\n        openCalendarTab()\n        el("today").tap()\n        sleep(2)\n        walk.take("start")',
                  '        scrollPins(to: el("clearAll"))\n        el("clearAll").tap()')
    assert len(said) == 1 and said[0].startswith('qa/howto/iphone.swift:') and 'scrolls the pinned dates' in said[0], said


def test_lock_line_between_dates(tmp_path, monkeypatch):
    """Rule glance-persian-only, the line above the iPhone's Lock Screen clock: the "|" comes from
    LockLine.text, all four combinations of languages are tested, and the UI test reads the "|" itself."""
    files = [check.LOCK_VIEWS, check.LOCK_LINE, check.LOCK_KIT_TESTS, check.LOCK_UI_TESTS]
    assert check.lock_line_between_dates(check.tracked()) == []
    for f in files:
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.lock_line_between_dates(files) == []
    assert check.lock_line_between_dates(['web/index.html']) == []  # a tree without the app has nothing to say

    def broken(f, old, new):
        """The check's words about the tree with `old` in `f` turned into `new`."""
        path = tmp_path / f
        text = path.read_text(encoding='utf-8')
        assert old in text, f'{f} no longer has {old!r}: this test must follow the code'
        path.write_text(text.replace(old, new), encoding='utf-8')
        said = check.lock_line_between_dates(files)
        path.write_text(text, encoding='utf-8')
        return said

    # As it was until 2026-12-31: the "|" put before the date in the view.
    call = 'LockLine.text(f.long(entry.iso, .persian), rtl: data.lang.isRTL, systemRTL: systemRTL)'
    said = broken(check.LOCK_VIEWS, call, '"| " + f.long(entry.iso, .persian)')
    assert len(said) == 2 and 'not made by LockLine.text' in said[0] and 'a "| " of its own' in said[1], said
    said = broken(check.LOCK_LINE, 'public static func text(_ date: String, rtl: Bool, systemRTL: Bool)', 'public static func text(_ date: String)')
    assert len(said) == 1 and said[0].startswith(check.LOCK_LINE), said
    # One combination no longer tested: an iPhone from right to left with the app in English.
    said = broken(check.LOCK_KIT_TESTS, 'LockLine.text(en, rtl: false, systemRTL: true) ==', 'LockLine.text(en, rtl: false, systemRTL: false) ==')
    assert said == [f'{check.LOCK_KIT_TESTS}: no test of the exact line for rtl: false, systemRTL: true'], said
    # A UI test that an invisible character with any "|" would satisfy.
    said = broken(check.LOCK_UI_TESTS, 'XCTAssertEqual(LockLine.visible(texts[0]), LockLine.visible("| " + date),', 'XCTAssertTrue(texts[0].contains("|"),')
    assert len(said) == 1 and said[0].startswith('testWidgets:'), said


def test_only_test_search_repeats(tmp_path, monkeypatch):
    """Rule only-test-search-repeats: testSearch alone may repeat its search, a limited number of times, while
    the app is not at fault, each time with a warning in the log; the usual ways to repeat another test are found."""
    ui, wf, play, pad = check.IOS_UI_TESTS, '.github/workflows/ios.yml', 'web/playwright.config.ts', 'ios/GahshomarMacUITests/MacUITests.swift'
    night = check.MIDNIGHT_SCRIPT
    tree = [ui, wf, play, pad, night]
    assert check.only_test_search_repeats(check.tracked()) == []
    for f in tree:
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.only_test_search_repeats(tree) == []
    assert check.only_test_search_repeats(['web/index.html']) == []  # a tree without the app has nothing to say

    def broken(f, old, new):
        """The check's words about the tree with the first `old` in `f` turned into `new`."""
        path = tmp_path / f
        text = path.read_text(encoding='utf-8')
        assert old in text, f'{f} no longer has {old!r}: this test must follow the code'
        path.write_text(text.replace(old, new, 1), encoding='utf-8')
        said = check.only_test_search_repeats(tree)
        path.write_text(text, encoding='utf-8')
        assert len(said) == 1, said
        return said[0]

    # A runner that repeats.
    only = '"${only[@]}" -resultBundlePath ios/TestResults.xcresult\n'
    assert 'runs failed tests again' in broken(wf, only, '-retry-tests-on-failure ' + only)
    for retries in ('2', 'process.env.CI ? 2 : 0', '\n    process.env.CI ? 2 : 0', 'Number(process.env.RETRIES)'):
        assert 'runs failed tests again' in broken(play, 'retries: 0', 'retries: ' + retries), retries
    # The workflows: a second start, a loop, a step after a failure, tests that may fail.
    again = 'xcodebuild test-without-building -project ios/Gahshomar.xcodeproj -scheme Gahshomar'
    assert 'more than once' in broken(wf, only, only.rstrip() + ' || ' + again + '\n')
    assert 'more than once' in broken(wf, '! grep -q "^Test Case .* started" test.log && ', '')
    once = check.NONE_STARTED
    for loop in ('for i in 1 2 3; do run && break; done', 'for i in $(seq 3); do run && break; done', 'until run; do sleep 5; done',
                 'for i in a b; do\n            run\n          done', 'n=0\n          while [ $n -lt 3 ]; do run && n=3; n=$((n+1)); done'):
        assert 'a loop starts the same tests again' in broken(wf, once, loop), loop
    assert 'only after a failure' in broken(wf, "if: matrix.suite == 'ui-system'\n", "if: failure() && matrix.suite == 'ui-system'\n")
    assert 'its tests may fail' in broken(wf, "if: matrix.suite == 'ui-system'\n", "if: matrix.suite == 'ui-system'\n        continue-on-error: true\n")
    assert 'its tests may fail' in broken(wf, '    timeout-minutes: 95\n', '    timeout-minutes: 95\n    continue-on-error: true\n')
    # The midnight test: once more only when no test began and there is time.
    second = '    status=0\n    limited $((LIMIT - used)) over_midnight "$@" || status=$?\n'
    for old, new in ((second, second * 2), (second, ''), ('if ! begun && [ "$status" != 124 ]; then', 'if [ "$status" != 0 ]; then'),
                     (' && [ "$at" -lt "$LATEST" ]', ''), ('if [ "$status" = 0 ]; then status=1; fi\n', 'true\n')):
        assert 'just once more' in broken(night, old, new), new
    # The UI tests, of the iPhone and of the Mac.
    pins = '    func testPins() {\n'
    assert 'outside testSearch' in broken(ui, pins, pins + '        bringBack()\n')
    assert 'opens the app again and again' in broken(ui, pins, pins + '        for _ in 1...3 {\n            if el("x").exists { break }\n            launch(.en)\n        }\n')
    assert 'opens the app again and again' in broken(ui, pins, pins + '        while !el("x").exists { app.terminate(); launch(.en) }\n')
    assert 'a helper to repeat with' in broken(ui, pins, '    func withRetry(_ body: () -> Bool) {}\n' + pins)
    for f in (ui, pad):
        assert 'runs its tests itself' in broken(f, '    override func setUpWithError()', '    override func invokeTest() { super.invokeTest() }\n    override func setUpWithError()')
    # testSearch itself.
    assert 'not limited' in broken(ui, 'let most = 4', 'let most = 40')
    assert 'not limited' in broken(ui, 'guard repeats < most, ', 'guard ')
    assert 'without reading anew' in broken(ui, 'guard appAsked() else { return false }', '')
    assert 'has not answered' in broken(ui, 'line.contains("write=waiting") || ', '')
    assert 'did not ask for' in broken(ui, 'line.contains("asked=1 ") && ', '')
    assert 'did not ask for' in broken(ui, '                guard appAsked() else { return }\n', '')
    # A line that cannot be read is not known: no older reading stands in for it, in any of these ways.
    old, unread = 'an older reading stands in', '                index = nil\n'
    assert old in broken(ui, unread, '')
    assert old in broken(ui, unread, '                index = lastLine\n')
    assert old in broken(ui, unread, unread + '                index = lastLine\n')
    assert old in broken(ui, 'var index: String?\n', 'var index = "not read"\n')
    assert old in broken(ui, 'guard let line = index else { return false }', 'let line = index ?? lastLine')
    assert old in broken(ui, 'index ?? "not known"', 'index ?? lastLine')
    assert old in broken(ui, '            index = now\n', '            index = now\n            lastLine = now\n            let kept = index\n')
    since = 'a write from before the search'
    assert since in broken(ui, 'let before = callBefore, call > before {', 'let before = callBefore, call >= before {')
    assert since in broken(ui, 'callBefore = callNumber(index)\n', 'callBefore = callNumber(index) ?? callBefore\n')
    assert since in broken(ui, 'readIndex()\n            callBefore', 'callBefore')
    assert 'no longer runs' in broken(ui, 'if ended() { return }', '')
    assert 'its number and its reason' in broken(ui, '::warning title=testSearch repeats its search::', '')
    assert 'its number and its reason' in broken(ui, '"\\(trouble). The app asked', '"The app asked')
    assert 'without a field' in broken(ui, '::warning title=testSearch opened the search again::', '')
    assert 'bringBack does not ask just once more' in broken(ui, '::warning title=The simulator did not bring the app back::', '')
    assert 'without asking mayRepeat' in broken(ui, 'guard mayRepeat() else { return nil }', '_ = mayRepeat()')
    assert 'a wrong date' in broken(ui, 'if let wrong = wrongDate(words) {', 'if let wrong = Optional(event) {')
    assert 'the deleted event' in broken(ui, 'find(title, shown: false)', 'find(title, shown: 1 == 2)')
    assert "the app's index first" in broken(ui, '        waitForIndex(atMost: 5 * 60)\n', '')
    assert "its event's title too" in broken(pad, '"Violin exam"', '"Viola exam"')


def test_starts_of_tests_in_a_shell_script():
    """What rule only-test-search-repeats takes for a start of tests, and for a loop that repeats them."""
    def says(script):
        lines, loops = check.test_starts(script)
        return len(lines), len(loops)
    assert says('xcodebuild build-for-testing -scheme A -quiet\n# xcodebuild test\n') == (0, 0)
    assert says('xcodebuild \\\n  test -scheme A\n') == (1, 0)
    # The same tests in two languages are two tests, and so are two devices.
    assert says('for lang in en fa; do\n  L=$lang xcodebuild test -scheme A || status=1\ndone\n') == (1, 0)
    assert says('for try in one two; do\n  xcodebuild test -scheme A && break\ndone\n') == (1, 1)
    # A loop that waits for something else is none of the rule's business.
    assert says('for _ in $(seq 60); do\n  ready && break\n  sleep 3\ndone\nnpm test\n') == (1, 0)
    assert says('go() {\n  npx playwright test\n}\ngo || go\n') == (2, 0)

def test_ios_jobs_share_the_phone_tests_without_losing_one():
    """ios.yml runs the phone's UI tests in two jobs on each iOS: SYSTEM_TESTS in a job of their own, the
    rest in the job that the website's pictures come from. Every test still runs
    once on each device, every recording is captioned, and each job builds the app for itself."""
    import re
    import yaml
    wf = yaml.safe_load(open(os.path.join(ROOT, '.github/workflows/ios.yml'), encoding='utf-8'))
    jobs = wf['jobs']
    system = wf['env']['SYSTEM_TESTS'].split()
    swift = open(os.path.join(ROOT, 'ios/GahshomarUITests/GahshomarUITests.swift'), encoding='utf-8').read()
    tests = re.findall(r'^    func (test\w+)\(', swift, re.M)
    assert 'name.contains("testMidnight") != midnightRun' in swift  # the other jobs leave it out: it needs the Mac's clock set
    assert system == ['testSearch', 'testControlCenter', 'testLockScreen', 'testQuickActions', 'testShortcuts', 'testAddToCalendar',
                      'testSettings', 'testKeptAfterReopening']
    assert set(system) <= set(tests), 'SYSTEM_TESTS names a test that the UI tests do not have'

    def picked(run):
        """What a job's test step does with SYSTEM_TESTS: 'skip', 'only' or 'all'."""
        how = {m for m in ('skip', 'only') if f'for t in $SYSTEM_TESTS; do {m}+=("-{m}-testing:GahshomarUITests/GahshomarUITests/$t")' in run}
        assert len(how) <= 1 and ('SYSTEM_TESTS' in run) == bool(how), run
        if how:
            assert f'"${{{min(how)}[@]}}"' in run.split('xcodebuild test-without-building')[1], 'the list is made but not given to xcodebuild'
        return min(how) if how else 'all'

    # The jobs on iOS 26 and older: one simulator and one test step each.
    ios = jobs['ios']
    assert ios['strategy']['matrix']['suite'] == ['ui', 'ui-system', 'ipad', 'layout', 'small', 'watch']
    step = {}
    for s in ios['steps']:
        suites = re.findall(r"matrix\.suite == '([a-z-]+)'", str(s.get('if', '')))
        if len(suites) == 1 and 'xcodebuild test-without-building' in s.get('run', '') and 'testWatchSync' not in s['run']:
            step.setdefault(suites[0], s['run'])
    sim = {suite: re.search(r'SIM=\$\(ios/scripts/simulator\.sh ?([\w-]*)\)', step[suite]).group(1) for suite in ('ui', 'ui-system', 'small')}
    assert sim == {'ui': '', 'ui-system': '', 'small': 'small-oldest'}  # the same iPhone for both halves
    assert [picked(step[suite]) for suite in ('ui', 'ui-system', 'small')] == ['skip', 'only', 'all']
    assert '-only-testing' not in step['ui'] and '-skip-testing' not in step['ui-system']
    assert '-skip-testing:GahshomarUITests/GahshomarUITests/testLayouts' in step['small'] and '-only-testing' not in step['small']
    # Both halves are filmed and keep their results; the logic tests and the website's pictures stay in `ui`.
    for suite, film in (('ui', 'iphone-ui-tests'), ('ui-system', 'iphone-system-ui-tests')):
        assert f'record.sh start "$SIM" ios/videos/{film}.mp4' in step[suite]
    kept = next(s for s in ios['steps'] if s.get('name') == 'Upload test results')['if']
    assert '"ui", "ui-system", "ipad", "small"' in kept

    # The newest iOS: the same halves on the same simulator, and the iPad. No job waits for another's build.
    assert 'newest-build' not in jobs and 'needs' not in jobs['newest'] and 'needs' not in ios
    legs = {leg['device']: leg for leg in jobs['newest']['strategy']['matrix']['include']}
    assert {d: (leg['sim'], leg['system']) for d, leg in legs.items()} == {
        'iphone': ('newest', 'skip'), 'iphone-system': ('newest', 'only'), 'ipad': ('newest-ipad', '')}
    assert legs['iphone']['only'] == legs['iphone-system']['only'] == ''
    assert sorted(legs['ipad']['only'].split()) == sorted(t for t in tests if t.startswith('testTablet'))
    runs = '\n'.join(s.get('run', '') for s in jobs['newest']['steps'])
    assert 'xcodebuild build-for-testing' in runs and 'download-artifact' not in str(jobs['newest']['steps'])
    for how in ('skip', 'only'):
        assert f'if [ "$SYSTEM" = {how} ]; then pick+=("-{how}-testing:GahshomarUITests/GahshomarUITests/$t"); fi' in runs
    assert '"${pick[@]}"' in runs

    # No picture that the website takes comes from a test that left `ui`.
    wanted = set(re.findall(r'^[a-z-]+ ([a-z-]+-(?:fa|en)-(?:light|dark))$', '\n'.join(s.get('run', '') for s in ios['steps']), re.M))
    assert 'main-fa-light' in wanted and len(wanted) == 8, wanted
    wanted |= {'editor-edit-en-dark'} | {f'widgets-{lang}-{mode}' for lang in ('en', 'fa') for mode in ('light', 'dark')}  # site/tools/cutouts.py
    bodies = dict(zip(tests, re.split(r'^    func test\w+\(', swift, flags=re.M)[1:]))
    for name in sorted(wanted):
        takers = {t for t, body in bodies.items() for snap in re.findall(r'snap\("([a-z-]+-)\\\(', body) if name.startswith(snap)
                  and re.fullmatch(r'(en|fa)-(light|dark)', name[len(snap):])}
        assert takers and not takers & set(system), f'{name}.png is taken by {takers}: not in the job `ui` whose artifact is read'

    # Every job that films has its recordings cut and captioned, and the clips end in the one artifact.
    filming = {suite for suite in ios['strategy']['matrix']['suite']
               if any('record.sh start' in s.get('run', '') and f"matrix.suite == '{suite}'" in str(s.get('if', '')) for s in ios['steps'])}
    assert filming == {'ui', 'ui-system', 'ipad', 'small', 'watch'}
    assert set(jobs['videos']['strategy']['matrix']['recordings']) == filming | {f'newest-{d}' for d in legs}
    assert jobs['videos']['timeout-minutes'] <= 20
    merge = jobs['ios-videos']['steps'][0]
    assert merge['uses'].startswith('actions/upload-artifact/merge@') and merge['with']['name'] == 'ios-videos'
    assert merge['with']['pattern'] == 'ios-videos-*' and jobs['ios-videos']['needs'] == 'videos'
    # A `videos` job at its time limit ends as cancelled: the others' clips are merged all the same.
    assert jobs['ios-videos']['if'] == "${{ !cancelled() && needs.videos.result != 'skipped' }}"


def test_persian_caption_retries_at_original_size(monkeypatch):
    def read(img, langs, psm):
        assert langs == 'fas+eng'
        return 'تاریخ‌های سنجاق‌شده' if img.width == 240 and psm == 13 else ''

    monkeypatch.setattr(media, 'ocr', read)
    assert media.read_band(Image.new('L', (240, 28)), 'fas+eng') == 'تاریخ‌های سنجاق‌شده'


def test_ios_clips_separate_launches_and_languages():
    import runpy
    clips = runpy.run_path(os.path.join(ROOT, 'ios/scripts/caption_recordings.py'))['clips']
    steps = [
        {'wall': 101, 'test': 'testTour', 'lang': 'fa', 'text': 'امروز'},
        {'wall': 103, 'test': 'testTour', 'lang': 'fa', 'text': 'ماه بعد'},
        {'wall': 106, 'end': True},
        {'wall': 110, 'test': 'testTour', 'lang': 'en', 'text': 'Today'},
    ]
    assert clips(steps, 100, 30) == [
        ('testTour', 'fa', 1, 6, [{'t': 0, 'text': 'امروز'}, {'t': 2, 'text': 'ماه بعد'}]),
        ('testTour', 'en', 10, 18, [{'t': 0, 'text': 'Today'}]),
    ]


RECORDER = """#!%s
import signal, struct, sys, time
film, how = sys.argv[-1], %r
def end(*_):
    if how == 'hangs':
        return
    if how == 'whole':
        time.sleep(1)  # the index comes a moment after the signal
        with open(film, 'r+b') as f:
            f.seek(8); f.write(struct.pack('>I', 16)); f.seek(0, 2)
            f.write(struct.pack('>I4s', 8, b'moov'))
    print('Wrote video to:', film, flush=True)
    sys.exit()
signal.signal(signal.SIGINT, end)
open(film, 'wb').write(struct.pack('>I4s', 8, b'ftyp') + struct.pack('>I4s', 0, b'mdat') + b'12345678')
print('Recording started', flush=True)
while how != 'gone':
    time.sleep(0.1)
"""


@pytest.mark.parametrize('how, said', [
    ('whole', None), ('unfinished', 'no index'), ('hangs', 'was killed'), ('gone', 'no longer running')])
def test_ios_recording_is_waited_for_and_checked(tmp_path, how, said):
    """ios/scripts/record.sh with a stand-in for simctl: the film is whole when `stop` returns, or the log says
    that it is not (ios.yml run 53288002769), and the step that recorded does not fail for it."""
    (tmp_path / 'xcrun').write_text(RECORDER % (sys.executable, how))
    (tmp_path / 'log').write_text('#!/bin/sh\necho "the Mac said: $*"\n')
    for name in ('xcrun', 'log'):
        (tmp_path / name).chmod(0o755)
    env = dict(os.environ, PATH=f'{tmp_path}:{os.environ["PATH"]}', RUNNER_TEMP=str(tmp_path), RECORD_WAIT='3')
    film = tmp_path / 'films' / 'x.mp4'
    script = os.path.join(ROOT, 'ios/scripts/record.sh')
    subprocess.run(['bash', script, 'start', 'SIM', str(film)], env=env, check=True)
    pid = int((tmp_path / 'gahshomar-record.pid').read_text().split()[0])
    if how == 'gone':
        time.sleep(1)
    r = subprocess.run(['bash', script, 'stop'], env=env, capture_output=True, text=True)
    assert r.returncode == 0, r.stderr
    with pytest.raises(ProcessLookupError):
        for _ in range(20):  # a killed one is gone a moment later
            os.kill(pid, 0)
            time.sleep(0.1)
    if said is None:
        assert film.read_bytes().endswith(b'moov') and 'is a whole film' in r.stdout and '::warning' not in r.stdout
    else:
        assert '::warning title=Recording not whole::' in r.stdout and said in r.stdout and 'the Mac said: show --start' in r.stdout
    # Ending it once more, as the trap of the watch's step does, does nothing.
    assert subprocess.run(['bash', script, 'stop'], env=env, capture_output=True, text=True).stdout == ''


@pytest.mark.parametrize('result', [0, 65])
def test_ios_stall_is_sampled_while_it_lasts(tmp_path, result):
    """ios/scripts/sample-stalls.sh: passes the tests' output on, samples the app when XCTest says that it is not
    idle, and leaves xcodebuild's result as it is (the step sets pipefail)."""
    import yaml
    (tmp_path / 'pgrep').write_text('#!/bin/sh\necho 4711\n')
    (tmp_path / 'sample').write_text('#!/bin/sh\necho "threads of $1" > "$5"\n')
    for name in ('pgrep', 'sample'):
        (tmp_path / name).chmod(0o755)
    env = dict(os.environ, PATH=f'{tmp_path}:{os.environ["PATH"]}')
    script, out = os.path.join(ROOT, 'ios/scripts/sample-stalls.sh'), tmp_path / 'stalls'
    lines = ['Test Case started', '  t = 70.1s  App event loop idle notification not received, will attempt to continue.', r'a \n b', 'end']
    r = subprocess.run(['bash', '-c', 'set -eo pipefail; (printf "%s\\n" "$@"; exit $RESULT) | "$SCRIPT" "$OUT"', 'x', *lines],
                       env=dict(env, RESULT=str(result), SCRIPT=script, OUT=str(out)), capture_output=True, text=True)
    assert r.returncode == result
    said = r.stdout.splitlines()
    assert [x for x in said if x in lines] == lines and 'threads of 4711' in said
    assert [p.name for p in out.iterdir()] == ['stall-1.txt']
    step = next(s['run'] for s in yaml.safe_load(check.text_of('.github/workflows/ios.yml'))['jobs']['ios']['steps'] if 'SEResults' in s.get('run', ''))
    assert step.index('set -o pipefail') < step.index('xcodebuild') < step.index('2>&1 | ios/scripts/sample-stalls.sh ios/stalls')


def test_ios_recording_that_cannot_be_read_fails_after_the_others(tmp_path, monkeypatch, capsys):
    import runpy
    main = runpy.run_path(os.path.join(ROOT, 'ios/scripts/caption_recordings.py'))['main']
    for name in ('a', 'b'):
        (tmp_path / f'{name}.mp4').write_bytes(b'')
        (tmp_path / f'{name}.start').write_text('100')
        (tmp_path / f'{name}.steps.jsonl').write_text('{"wall": 101, "test": "testTour", "lang": "en", "text": "Today"}\n')
    ran = []

    def run(cmd, **kw):
        if cmd[0] == 'ffprobe':
            if cmd[-1].endswith('a.mp4'):
                raise subprocess.CalledProcessError(1, cmd, stderr='moov atom not found\n')
            return subprocess.CompletedProcess(cmd, 0, stdout='{"streams": [{}], "format": {"duration": "30"}}')
        ran.append(cmd)
    monkeypatch.setattr(subprocess, 'run', run)
    with pytest.raises(SystemExit, match='cannot be read: a.mp4'):
        main(str(tmp_path), str(tmp_path / 'out'))
    assert any('b-tour-en.mp4' in str(c) for c in ran)
    assert '::error title=Recording cannot be read::a.mp4: moov atom not found' in capsys.readouterr().out


def test_ios_clip_uses_video_track_time(monkeypatch):
    import runpy
    from types import SimpleNamespace
    timeline = runpy.run_path(os.path.join(ROOT, 'ios/scripts/caption_recordings.py'))['timeline']
    info = {'streams': [{'tags': {'creation_time': '2026-12-20T06:35:24Z'}}], 'format': {'duration': '855'}}
    monkeypatch.setattr(subprocess, 'run', lambda *a, **kw: SimpleNamespace(stdout=json.dumps(info)))
    assert timeline('video.mp4', 1797748532.36) == (1797748524, 855)
    info['streams'] = [{}]
    assert timeline('video.mp4', 1797748532.36) == (1797748532.36, 855)


CHECKS_TXT = """== commit abc
== qa/local-ci.sh -> exit 0
PASS      core: tests
SKIPPED   kde: app build, UI sweep, applet (needs Qt 6 (KF6)) [kde.yml]
CI ONLY   linux packages: AUR + Flatpak build (Arch and Flathub containers) [linux-packages.yml]
"""


def test_review_folder_names_every_workflow_left_to_ci(tmp_path):
    m = {'release': 'x', 'builder': 'x', 'touched': ['kde'], 'claims': ['It works'],
         'pending': ['linux-packages.yml on master']}
    assert [p for p in review_folder.manifest_problems(m, tmp_path, CHECKS_TXT) if 'kde.yml' in p]
    m['pending'].append('kde.yml: films')
    assert review_folder.manifest_problems(m, tmp_path, CHECKS_TXT) == []


def test_review_folder_finds_files_a_claim_names(tmp_path):
    (tmp_path / 'shots').mkdir()
    (tmp_path / 'shots' / 'gnome-fa-date.png').write_bytes(b'x')
    m = {'release': 'x', 'builder': 'x', 'touched': ['gnome'], 'claims': ['Dates (shots/gnome-*-date.png).']}
    assert review_folder.manifest_problems(m, tmp_path, '') == []
    m['claims'].append('The website keeps site/shots/x.png')
    assert review_folder.manifest_problems(m, tmp_path, '') == []
    m['claims'].append('Films (videos/gnome-en.mp4)')
    assert len(review_folder.manifest_problems(m, tmp_path, '')) == 1


@pytest.fixture
def review_repo(tmp_path, monkeypatch):
    """A repository with one change on top of origin/master, and its review folder."""
    repo, folder = tmp_path / 'repo', tmp_path / 'folder'
    (repo / 'web').mkdir(parents=True)
    (repo / 'qa').mkdir()
    (folder / 'shots').mkdir(parents=True)
    monkeypatch.setattr(review_folder, 'ROOT', str(repo))

    def commit(path, text):
        (repo / path).write_text(text)
        review_folder.git('add', '-A')
        review_folder.git('-c', 'user.name=t', '-c', 'user.email=t@example.org', '-c', 'commit.gpgsign=false',
                          'commit', '-qm', 'x')
        return review_folder.git('rev-parse', 'HEAD').strip()
    review_folder.git('init', '-q')
    base = commit('web/a.txt', 'one')
    review_folder.git('update-ref', 'refs/remotes/origin/master', base)
    (folder / 'shots' / 'a.png').write_bytes(b'x')

    def write(sha, **extra):
        m = {'release': 'x', 'builder': 'x', 'touched': ['web'], 'claims': ['It works'], 'commit': sha, 'base': base,
             'evidence_commit': sha, **extra}
        (folder / 'manifest.json').write_text(json.dumps(m))
        (folder / 'diff.patch').write_text(review_folder.git('diff', base, sha))
        (folder / 'checks.txt').write_text(f'== commit {sha}\n== files {review_folder.fingerprint(folder)}\n== qa/local-ci.sh -> exit 0\n== qa/check.py --private -> exit 0\n')
        return m
    return commit, write, str(folder)


def test_review_folder_of_another_commit_or_failed_check_is_a_problem(review_repo):
    commit, write, folder = review_repo
    write(commit('web/a.txt', 'two'))
    assert review_folder.problems(folder) == []
    checks = review_folder.read(folder, 'checks.txt')
    with open(os.path.join(folder, 'checks.txt'), 'w') as f:
        f.write(checks.replace('--private -> exit 0', '--private -> exit 1'))
    assert review_folder.problems(folder) == ['checks.txt: qa/check.py --private failed (exit 1)']
    with open(os.path.join(folder, 'checks.txt'), 'w') as f:
        f.write(checks)
    with open(os.path.join(folder, 'shots', 'late.png'), 'wb') as f:
        f.write(b'y')
    assert any('changed after the checks' in p for p in review_folder.problems(folder))
    commit('web/a.txt', 'three')
    assert any('not made on this commit' in p for p in review_folder.problems(folder))


def test_review_folder_evidence_must_not_be_older_than_the_app_edit(review_repo):
    commit, write, folder = review_repo
    first = commit('web/a.txt', 'two')
    write(commit('qa/notes.txt', 'n'), evidence_commit=first)
    assert review_folder.problems(folder) == []
    write(commit('web/a.txt', 'three'), evidence_commit=first)
    assert any('out of date: web/a.txt' in p for p in review_folder.problems(folder))
    write(commit('web/a.txt', 'one'), evidence_commit=first)  # back to master's version
    assert any('out of date: web/a.txt' in p for p in review_folder.problems(folder))
    write(review_folder.git('rev-parse', 'HEAD').strip())
    m = json.loads(review_folder.read(folder, 'manifest.json'))
    del m['evidence_commit']
    with open(os.path.join(folder, 'manifest.json'), 'w') as f:
        json.dump(m, f)
    assert any('`evidence_commit` is missing' in p for p in review_folder.problems(folder))


def test_a_testflight_version_leaves_the_evidence_as_it_was():
    for path in ('ios/testflight-version.txt', 'ios/mac-testflight-version.txt'):
        assert not review_folder.is_app_file(path)
    assert review_folder.is_app_file('ios/GahshomarMac/MainView.swift')
    assert review_folder.is_app_file('ios/mac.yml')


def test_short_recheck_only_when_the_folder_alone_was_at_fault(review_repo):
    commit, write, folder = review_repo
    first = commit('web/a.txt', 'two')
    m = write(first)
    with open(os.path.join(folder, 'files.json'), 'w') as f:
        json.dump({'claims': m['claims'], 'files': review_folder.evidence(folder)}, f)
    verdict = {'verdict': 'block', 'commit': first, 'findings': [
        {'severity': 'block', 'about': 'folder'}, {'severity': 'note', 'about': 'change'}]}
    assert review_folder.short_recheck(folder, m, verdict)[0]
    with open(os.path.join(folder, 'shots', 'b.png'), 'wb') as f:
        f.write(b'y')
    m['claims'].append('It is fast')
    assert review_folder.changed_since_review(folder, m, verdict) == [os.path.join('shots', 'b.png'), 'claim: It is fast']
    unmarked = {**verdict, 'findings': [{'severity': 'block'}]}
    assert not review_folder.short_recheck(folder, m, unmarked)[0]
    # An edit outside the app keeps the recheck short, but the reviewer is shown it.
    m = write(commit('qa/tool.py', 'n'))
    assert review_folder.short_recheck(folder, m, verdict)[0]
    assert any(x.startswith('edit: ') and x.endswith(' qa/tool.py')
               for x in review_folder.changed_since_review(folder, m, verdict))
    m = write(commit('web/a.txt', 'three'))
    assert not review_folder.short_recheck(folder, m, verdict)[0]


def test_store_materials_stay_off_github():
    bad = ['fastlane/metadata/android/en-US/title.txt', 'garmin/store/hero.png', 'site/promo.mp4', 'a/super_hero.png',
           'microsoft-store/en-US/title.txt', 'app-store/mac/1-calendar.png', 'google-play/icon-512.png', 'store/hero-1440x720.png',
           'art/feature-graphic.png', 'store/description-en.txt', 'x.m4v', 'x.MP4', 'flathub/fa-IR/2-dark.png', 'v/gahshomar-web-en-thumbnail.png']
    fine = ['linux/data/screenshots/1-calendar-en.png', 'garmin/source/Store.mc', 'site/shots/w/pc-fa-l.webp',
            'windows/Gahshomar/Assets/StoreLogo.scale-100.png', 'site/hero.png']
    assert [m.split(':')[0] for m in check.store_materials_not_on_github(bad + fine)] == bad
    assert check.store_materials_not_on_github(check.tracked()) == []
    # The App Store page of the iPhone app was here until 2027-01-02 (issue #397): none of its files comes back.
    gone = ['ios/appstore/settings.json', 'ios/appstore/submit.txt', 'ios/appstore/README.md', 'ios/appstore/en-US/subtitle.txt',
            'ios/appstore/en-US/keywords.txt', 'ios/appstore/en-US/promotional_text.txt', 'ios/appstore/en-US/description.txt',
            'ios/appstore/en-US/whats_new.txt', 'ios/appstore/en-US/pictures.json', 'ios/appstore/en-US/1-calendar.png',
            'ios/appstore/en-US/preview.mp4', 'ios/appstore/fa/description.txt',
            # nor in another folder
            'appstore/mac/settings.json', 'ios/AppStore/en-US/name.txt', 'ios/app-store/en-US/description.txt', 'ios/en-US/description.txt',
            'ios/en-US/keywords.txt', 'android/en-US/whats_new.txt',
            'ios/app_store/en-US/a.txt', 'ios/appstore-listing/settings.json', 'ios/store/1-calendar.png', 'ios/en-US/pictures.json',
            'ios/en-US/name.txt', 'ios/en-US/release_notes.txt', 'ios/iphone-6.9-inch/1-calendar.png']
    assert [m.split(':')[0] for m in check.store_materials_not_on_github(gone)] == gone
    assert check.store_materials_not_on_github(['ios/GahshomarKit/Sources/GahshomarKit/AppModel.swift', 'ios/scripts/asc-sign.py', 'ios/scripts/asc-key.py']) == []


def test_a_package_or_website_that_names_the_agent_registry_fails(tmp_path, monkeypatch):
    assert check.windows_no_agent_registry(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    files = {'windows/Gahshomar/Package.appxmanifest': '<Package></Package>',
             'site/index.html': "['Windows', 'The command gahshomar mcp comes with the app.']",
             'mcp/README.md': '{ "mcpServers": { "gahshomar": { "command": "gahshomar", "args": ["mcp"] } } }\nThe registry is not used yet.\n'}
    for path, text in files.items():
        os.makedirs(os.path.dirname(tmp_path / path), exist_ok=True)
        (tmp_path / path).write_text(text)
    assert check.windows_no_agent_registry([]) == []
    (tmp_path / 'windows/Gahshomar/Package.appxmanifest').write_text('<uap3:AppExtension Name="com.microsoft.windows.ai.mcpServer"/>')
    (tmp_path / 'site/index.html').write_text("['Windows', 'Through the on-device agent registry.'] ['ویندوز', 'از راه فهرست عامل‌های روی دستگاه.']")
    (tmp_path / 'mcp/README.md').write_text('On Windows, use the registry.\n')
    bad = check.windows_no_agent_registry([])
    assert len(bad) == 4 and 'Package.appxmanifest' in bad[0] and 'mcp/README.md' in bad[3], bad




def test_a_web_app_without_its_worker_or_with_an_update_bar_fails(tmp_path, monkeypatch):
    assert check.web_offline_by_workbox(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    for path, words in check.WEB_OFFLINE.items():
        os.makedirs(os.path.dirname(tmp_path / path), exist_ok=True)
        (tmp_path / path).write_text('\n'.join(words))
    assert check.web_offline_by_workbox([]) == []
    (tmp_path / 'web/vite.config.ts').write_text('VitePWA( manifest: false, clientsClaim: true, cleanupOutdatedCaches: true')
    (tmp_path / 'web/src/App.tsx').write_text('<div>Update available</div>')
    os.remove(tmp_path / 'web/e2e/offline.spec.ts')
    bad = check.web_offline_by_workbox([])
    assert len(bad) == 3 and 'skipWaiting' in bad[0] and 'offline.spec.ts is missing' in bad[1] and 'App.tsx' in bad[2], bad


def test_a_fixed_english_label_in_the_web_app_fails(tmp_path, monkeypatch):
    assert check.web_labels_from_strings(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    os.makedirs(tmp_path / 'web/src')
    (tmp_path / 'web/src/A.tsx').write_text('<button id="prevBtn" className="rb" aria-label={t.prevMonth} title={f.num(5)} />\n')
    assert check.web_labels_from_strings([]) == []
    (tmp_path / 'web/src/A.tsx').write_text('<button aria-label="Next month" />\n<Drop aria="Year" />\n<input placeholder="Year" />\n')
    bad = check.web_labels_from_strings([])
    assert len(bad) == 3 and 'A.tsx:1' in bad[0] and 'aria="Year"' in bad[1], bad



def test_a_widget_timeline_of_one_day_fails(tmp_path, monkeypatch):
    assert check.widgets_timeline_week_ahead(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    os.makedirs(tmp_path / 'ios/GahshomarWidgets/Views')
    os.makedirs(tmp_path / 'ios/GahshomarKit/Sources/GahshomarKit')
    (tmp_path / 'ios/GahshomarKit/Sources/GahshomarKit/DayTimeline.swift').write_text('days(from now: Date = Date(), ahead: Int = 7, in zone')
    provider = 'struct DayProvider: TimelineProvider {\n%s\n}\n'
    (tmp_path / check.WIDGET_VIEWS).write_text(provider % '\n'.join(check.WIDGET_TIMELINE))
    assert check.widgets_timeline_week_ahead([]) == []
    # As it was before issue #344 (one day) and before issue #378 (one reload a night).
    (tmp_path / check.WIDGET_VIEWS).write_text(provider % 'completion(Timeline(entries: [entry(Date())], policy: .after(midnight)))')
    (tmp_path / 'ios/GahshomarKit/Sources/GahshomarKit/DayTimeline.swift').write_text('ahead: Int = 1')
    bad = check.widgets_timeline_week_ahead([])
    assert len(bad) == 6 and 'DayTimeline.days()' in bad[0] and 'nextReload()' in bad[3] and '7 days ahead' in bad[5], bad


def test_a_control_with_fewer_ways_to_the_new_day_fails(tmp_path, monkeypatch):
    assert check.control_turns_after_midnight(check.tracked()) == []
    wf = '.github/workflows/ios.yml'
    for f in (check.DAY_TIMELINE, check.IOS_APP, check.MIDNIGHT_TEST, check.MIDNIGHT_SCRIPT, wf):
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.control_turns_after_midnight([]) == []

    def broken(f, old, new):
        path = tmp_path / f
        text = path.read_text(encoding='utf-8')
        assert old in text, f'{f} no longer has {old!r}: this test must follow the code'
        path.write_text(text.replace(old, new, 1), encoding='utf-8')
        said = check.control_turns_after_midnight([])
        path.write_text(text, encoding='utf-8')
        assert len(said) == 1, said
        return said[0]
    for minutes in ('0', '0, 2, 4', '10, 30, 120'):
        assert 'reloadMinutes' in broken(check.DAY_TIMELINE, '[0, 10, 30, 120, 360]', f'[{minutes}]'), minutes
    assert 'comes back' in broken(check.IOS_APP, 'significantTimeChangeNotification', 'didBecomeActiveNotification')
    assert 'next night' in broken(check.IOS_APP, '            MidnightRefresh.schedule()\n            MidnightRefresh.reload()\n', '            MidnightRefresh.reload()\n')
    assert 'stays on the old day' in broken(check.MIDNIGHT_TEST, 'XCTAssertTrue(left.isEmpty', 'print(left.isEmpty')
    for old, new in (('guard closing == "closed"', 'guard closing != ""'), ('guard over == "closed"', 'guard over != ""')):
        assert 'a process of the app' in broken(check.MIDNIGHT_TEST, old, new)
    assert 'a process of the app' in broken(check.MIDNIGHT_SCRIPT, 'TEST_RUNNER_MIDNIGHT_APP=$APP ', '')
    assert 'when it opens Control Center' in broken(check.MIDNIGHT_TEST, 'MIDNIGHT: opening Control Center on', 'MIDNIGHT: now')
    assert 'clock right' in broken(check.MIDNIGHT_SCRIPT, 'trap restore EXIT\n', '')
    assert 'clock right' in broken(check.MIDNIGHT_SCRIPT, '  sudo systemsetup -setusingnetworktime on', '  sudo sntp -sS time.apple.com; sudo systemsetup -setusingnetworktime on')
    assert 'only once Control Center' in broken(check.MIDNIGHT_SCRIPT, 'sys.exit(failed)\n', '')
    assert 'only once Control Center' in broken(check.MIDNIGHT_SCRIPT, 'then status=$turned; fi', 'then true; fi')
    assert 'job ios' in broken(wf, 'ios/scripts/midnight-test.sh iPhone', 'true')
    assert 'job newest' in broken(wf, 'ios/scripts/midnight-test.sh newest', 'true')
    assert 'job ios has no step' in broken(wf, "if: always() && matrix.suite == 'ui-system'", "if: matrix.suite == 'ui-system'")
    assert 'job newest has no step' in broken(wf, "if: always() && matrix.system == 'only'", "if: matrix.system == 'only'")
    assert 'job ios has no step' in broken(wf, 'run: ios/scripts/midnight-test.sh restore', 'run: true')


def test_an_apple_watch_that_stays_on_the_old_day_fails(tmp_path, monkeypatch):
    assert check.apple_watch_turns_at_midnight(check.tracked()) == []
    wf = '.github/workflows/ios.yml'
    for f in (*check.WATCH_NEW_DAY, wf):
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.apple_watch_turns_at_midnight([]) == []

    def broken(f, old, new):
        path = tmp_path / f
        text = path.read_text(encoding='utf-8')
        assert old in text, f'{f} no longer has {old!r}: this test must follow the code'
        path.write_text(text.replace(old, new), encoding='utf-8')
        said = check.apple_watch_turns_at_midnight([])
        path.write_text(text, encoding='utf-8')
        assert len(said) == 1 and said[0].startswith(f), said
        return said[0]
    for f, words in check.WATCH_NEW_DAY.items():
        for word, wrong in words:
            assert wrong in broken(f, word, '')
    assert 'battery' in broken(check.WATCH_APP, 'private func lookAtTheClock() {', 'private func lookAtTheClock() { // Timer')
    for old, new in (('midnight-test.sh watch ', 'midnight-test.sh iPad '), ("always() && matrix.suite == 'watch'", "matrix.suite == 'watch'")):
        assert 'job watch' in broken(wf, old, new)


def test_windows_turns_to_the_new_day(tmp_path, monkeypatch):
    """Rule windows-turns-at-midnight, issue #379."""
    wf, widgets = '.github/workflows/windows.yml', '.github/workflows/windows-widgets.yml'
    drivers = [f'.github/scripts/widgets-board/{f}' for f in check.WINDOWS_DRIVERS.values()]
    for f in (check.WINDOWS_HOST, check.WINDOWS_APP, check.WINDOWS_TRAY, check.WINDOWS_GLANCES, check.WINDOWS_SHELL, check.WINDOWS_MIDNIGHT, check.WINDOWS_CLOCK, wf, widgets, *drivers):
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.windows_turns_at_midnight([]) == []

    def broken(f, old, new):
        path = tmp_path / f
        text = path.read_text(encoding='utf-8')
        assert old in text, f'{f} no longer has {old!r}: this test must follow the code'
        path.write_text(text.replace(old, new, 1), encoding='utf-8')
        said = check.windows_turns_at_midnight([])
        path.write_text(text, encoding='utf-8')
        assert len(said) == 1, said
        return said[0]

    for old, new in (('FromSeconds(20)', 'FromMinutes(20)'), ('if (Model.RefreshToday()) Changed?.Invoke();', ''), ('        timer.Start();', '')):
        assert 'every 20 seconds' in broken(check.WINDOWS_HOST, old, new)
    assert 'badge' in broken(check.WINDOWS_APP, 'Glances.WindowShown();', 'Glances.Update();')
    # Issue #396: after Quit the Jump List has no number, and it is saved before the process ends.
    saved = 'Glances.End().ContinueWith(_ => Queue.TryEnqueue(Leave), TaskScheduler.Default);'
    for old, new in ((saved, 'Leave();'), (saved, 'Glances.End(); Leave();'), (saved, saved + ' Exit();'), ('        Window?.Close();\n        Exit();', '        Exit();')):
        assert 'before the Jump List is saved' in broken(check.WINDOWS_APP, old, new)
    assert 'signs out' in broken(check.WINDOWS_GLANCES, 'End().Wait()', 'End()')
    assert 'from ending' in broken(check.WINDOWS_GLANCES, 'Task.WhenAny(last.Value, Task.Delay(Limit))', 'last.Value')
    for old, new in (('if (ended) return;', ''), ('i with { Logo = Plain }', 'i'), ('await saving.WaitAsync();', '')):
        assert 'plain icon last' in broken(check.WINDOWS_GLANCES, old, new)
    for old in ('Assert.True(after == plain, $"after Quit', 'HasDay(app, "started again after Quit")', 'Assert.True(after == plain, $"after Windows said'):
        assert 'after Quit, after a new start' in broken(check.WINDOWS_SHELL, old, '_ = (1 == 1, "')
    assert 'keeps the old day' in broken(check.WINDOWS_TRAY, 'icon.TrayIcon.TryRemove();', '')
    assert 'keeps the old day' in broken(check.WINDOWS_TRAY, 'icon.ToolTipText = "";', 'icon.ToolTipText = tip;')
    for item in ('open', 'add', 'quit'):
        assert 'would do nothing' in broken(check.WINDOWS_TRAY, f'{item}.Command = new Command(() => ', f'{item}.Click += ((_, _) => ')
    assert 'another day' in broken(check.WINDOWS_MIDNIGHT, ' && OthersIn(s, day) is []', '')
    assert 'own clock' in broken(check.WINDOWS_MIDNIGHT, 'today: null, ', '')
    assert 'own clock' in broken(check.WINDOWS_MIDNIGHT, ', InlineData("fa", true)', '')
    assert 'leaves out' in broken(check.WINDOWS_MIDNIGHT, 'Cross("a jump of 8 hours"', 'Leave("a jump of 8 hours"')
    assert 'does not fail' in broken(check.WINDOWS_MIDNIGHT, 'Must(Wait([tray], now, ', '_ = (Wait([tray], now, ')
    assert 'badge that is gone' in broken(check.WINDOWS_MIDNIGHT, 'if (withBadge) Must(Wait([badge], ', 'if (withBadge) _ = (Wait([badge], ')
    assert 'not one of GitHub' in broken(check.WINDOWS_CLOCK, " -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted'", '')
    step = '      - name: The new day on the real clock\n'
    restore = '        if: always()\n        shell: pwsh\n        run: .github/scripts/windows-clock/clock.ps1 restore\n'
    assert 'no required step' in broken(wf, step, step + '        continue-on-error: true\n')
    assert 'no required step' in broken(wf, step, step + '        if: failure()\n')
    assert 'always puts' in broken(wf, restore, restore.replace('        if: always()\n', ''))
    assert 'always puts' in broken(wf, '      - name: Put the clock and the time zone back\n', '      - uses: actions/upload-artifact@v4\n      - name: Put the clock and the time zone back\n')
    assert 'job board' in broken(widgets, '        if: always()\n        run: .github/scripts/windows-clock/clock.ps1 restore\n', '')
    for f in drivers:
        assert 'does not go over midnight' in broken(f, 'OverMidnight(En, closed: false)', 'Settle(0)')


def test_windows_needs_no_runtime(tmp_path, monkeypatch):
    """Rule windows-needs-no-runtime, issue #396: the app ended at its start on a Windows without VCRUNTIME140.dll."""
    config, build, pack, wf = '.cargo/config.toml', 'windows/scripts/build-core.sh', 'windows/scripts/package.sh', '.github/workflows/windows.yml'
    for f in (config, build, pack, wf, '.github/workflows/windows-release.yml'):
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.windows_needs_no_runtime([]) == []
    for f, old, new, said in ((config, '+crt-static', '-crt-static', 'does not put the C runtime in'),
                              (config, 'cfg(all(windows, target_env = "msvc"))', 'x86_64-pc-windows-msvc', 'does not put the C runtime in'),
                              (build, '  python windows/scripts/needs_no_runtime.py', '  # python', 'does not check'),
                              (pack, 'python scripts/needs_no_runtime.py', 'true', 'does not check'),
                              (wf, '\nenv:\n', '\nenv:\n  RUSTFLAGS: "-D warnings"\n', 'sets RUSTFLAGS')):
        text = (tmp_path / f).read_text(encoding='utf-8')
        assert old in text
        (tmp_path / f).write_text(text.replace(old, new, 1), encoding='utf-8')
        found = check.windows_needs_no_runtime([])
        (tmp_path / f).write_text(text, encoding='utf-8')
        assert len(found) == 1 and said in found[0], found


def test_linux_turns_to_the_new_day(tmp_path, monkeypatch):
    """Rule linux-turns-at-midnight, issue #379: after a change of the time zone the Linux apps kept the old zone's day
    for up to five minutes, and a menu of the GNOME extension left open stayed on yesterday."""
    linux, kde = '.github/workflows/linux.yml', '.github/workflows/kde.yml'
    for f in (check.LINUX_CLOCK, check.KDE_CLOCK, check.LINUX_NEW_DAY, check.LINUX_NEW_DAY_HOST, check.GNOME_EXTENSION, 'linux/cli/src/tray.rs', linux, kde):
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    rust = [check.LINUX_CLOCK, 'linux/cli/src/tray.rs']
    assert check.linux_turns_at_midnight(rust) == []

    def broken(f, old, new):
        path = tmp_path / f
        text = path.read_text(encoding='utf-8')
        assert old in text, f'{f} no longer has {old!r}: this test must follow the code'
        path.write_text(text.replace(old, new, 1), encoding='utf-8')
        said = check.linux_turns_at_midnight(rust)
        path.write_text(text, encoding='utf-8')
        assert len(said) == 1, said
        return said[0]

    assert 'memory' in broken(check.LINUX_CLOCK, 'jiff::tz::reset_system_time_zone_cache();', '')
    assert 'memory' in broken(check.LINUX_CLOCK, 'let now = now();', 'let now = jiff::ZonedDateTime::now();')
    assert 'tray.rs: reads the date past' in broken('linux/cli/src/tray.rs', 'clock::today()', 'jiff::ZonedDateTime::now()')
    for f in (check.LINUX_CLOCK, check.KDE_CLOCK):
        assert 'Flatpak' in broken(f, 'run/host/monitor/timezone', 'etc/timezone')
    assert 'menu left open' in broken(check.GNOME_EXTENSION, 'this._sel = t;', '')
    assert 'menu left open' in broken(check.GNOME_EXTENSION, "'EventsChanged', 'DayChanged'", "'EventsChanged'")
    assert 'leaves out' in broken(check.LINUX_NEW_DAY, "phase('eight hours on at once'", "print('eight hours on at once'")
    for old in ("{differs(seen, want)}', bad=True)", "NOT CHECKED: {error}', bad=True)"):
        assert 'does not fail' in broken(check.LINUX_NEW_DAY, old, old.replace(', bad=True', ''))
    assert 'past web/e2e' in broken(check.LINUX_NEW_DAY_HOST, '"$CLOCK" set "$time" Etc/UTC', 'sudo date -u -s "$time"')
    restore = '        if: always()\n        run: web/e2e/real-clock.sh restore\n'
    for wf, places in ((linux, ' gtk gnome-shell stopped'), (kde, ' kde plasma stopped')):
        assert 'no required job' in broken(wf, places, '')
        assert 'no required job' in broken(wf, '    name: The new day on a real clock\n', '    name: The new day on a real clock\n    continue-on-error: true\n')
        assert 'always puts' in broken(wf, restore, restore.replace('        if: always()\n', ''))
        assert 'always puts' in broken(wf, '      - name: Put the clock back\n', '      - uses: actions/upload-artifact@v4\n      - name: Put the clock back\n')


def test_what_the_linux_new_day_test_says(monkeypatch, capsys):
    """linux/tests/new-day.py with places made up here: one that turned, one still on the old day, one that cannot be
    read. Only the first passes, each of the others is said and fails the test."""
    spec = importlib.util.spec_from_file_location('new_day', os.path.join(ROOT, check.LINUX_NEW_DAY))
    new_day = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(new_day)

    class Place:
        limit, alone = 0.1, 0.1

        def __init__(self, *days):
            self.days = list(days)

        def read(self):
            day = self.days.pop(0) if len(self.days) > 1 else self.days[0]
            if day is None:
                raise RuntimeError('it ended')
            return {'iso': day}

    monkeypatch.setattr(new_day, 'clock', type('Clock', (), {'held': lambda self: True})(), raising=False)
    old, new = {'iso': '2026-12-29', 'long': 'Tuesday'}, {'iso': '2026-12-30', 'long': 'Wednesday'}
    places = {'tray': Place('2026-12-29', '2026-12-30'), 'gtk': Place('2026-12-29'), 'panel': Place('2026-12-29', None), 'kde': Place(None)}
    new_day.phase('midnight', places, old, new, lambda _: new_day.time.monotonic())
    said = capsys.readouterr().out
    assert 'NEW DAY: midnight: the tray icon: Wednesday, 0.0 s late' in said
    assert "the GTK app: STALE after 0 s: iso is '2026-12-29', not '2026-12-30'" in said
    assert 'midnight: gahshomar panel --watch: NOT CHECKED: it ended' in said
    assert 'midnight, before: the KDE app: NOT CHECKED: it ended' in said and 'midnight: the KDE app' not in said
    assert len(new_day.failed) == 3 and said.count('late') == 1
    # A clock that something else sets makes the whole part worth nothing.
    monkeypatch.setattr(new_day.clock.__class__, 'held', lambda self: False)
    new_day.phase('again', {'tray': Place('2026-12-29', '2026-12-30')}, old, new, lambda _: new_day.time.monotonic())
    said = capsys.readouterr().out
    assert 'NOT CHECKED: something else set the clock' in said and 'late' not in said and len(new_day.failed) == 4


def test_the_linux_new_day_test_sets_the_clock_only_through_the_script(tmp_path):
    """linux/tests/new-day.sh with stand-ins for Docker and for the script that sets the clock: it starts nothing where
    that script refuses, passes on each time the container asks for, and fails when the test in it does."""
    for f in (check.LINUX_NEW_DAY_HOST, check.WEB_CLOCK, 'bin/docker'):
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
    shutil.copy(os.path.join(ROOT, check.LINUX_NEW_DAY_HOST), tmp_path / check.LINUX_NEW_DAY_HOST)
    calls, out = tmp_path / 'calls', tmp_path / 'out'
    out.mkdir()
    (tmp_path / check.WEB_CLOCK).write_text('#!/usr/bin/env bash\necho "clock $*" >> "$CALLS"; exit "${REFUSES:-0}"\n')
    (tmp_path / 'bin/docker').write_text('''#!/usr/bin/env bash
echo "docker $*" >> "$CALLS"
for t in 2026-12-29T23:58:45Z 2026-12-31T00:30:05Z; do
  echo "$t" > "$OUT/clock/ask.part"; mv "$OUT/clock/ask.part" "$OUT/clock/ask"
  for _ in $(seq 100); do [ -e "$OUT/clock/done" ] && break; sleep 0.05; done
  rm "$OUT/clock/done" || exit 9
done
echo "midnight: the tray icon: 1.0 s late" > "$OUT/new-day.txt"
exit "${FAILS:-0}"
''')
    for f in (check.WEB_CLOCK, 'bin/docker'):
        (tmp_path / f).chmod(0o755)

    def run(**env):
        calls.write_text('')
        r = subprocess.run([tmp_path / check.LINUX_NEW_DAY_HOST, 'box', out, 'new-day.py', 'tray'], capture_output=True, text=True, timeout=60,
                           env={**os.environ, 'PATH': f'{tmp_path}/bin:{os.environ["PATH"]}', 'CALLS': str(calls), 'OUT': str(out),
                                'GITHUB_STEP_SUMMARY': str(tmp_path / 'summary'), **env})
        return r.returncode, calls.read_text().splitlines()

    assert run(REFUSES='2') == (2, ['clock now'])
    asked = ['clock now', 'docker exec box new-day.py tray', 'clock set 2026-12-29T23:58:45Z Etc/UTC', 'clock set 2026-12-31T00:30:05Z Etc/UTC']
    assert run() == (0, asked)
    assert run(FAILS='1') == (1, asked)
    assert '- midnight: the tray icon: 1.0 s late' in (tmp_path / 'summary').read_text()


@pytest.mark.skipif(not shutil.which('pwsh'), reason='needs PowerShell, which GitHub\'s runners have')
def test_the_windows_clock_is_right_after_the_tests(tmp_path):
    """clock.ps1 with stand-ins for everything that touches the computer, which only write down what they were asked.
    It refuses without GitHub's two variables, stops what corrects the clock before it sets it the first time, and
    puts back the zone, the right time and the services, each also when another fails."""
    import datetime
    calls = tmp_path / 'calls'
    (tmp_path / 'stand-ins.ps1').write_text(r'''
function global:tzutil { "tzutil $args" | Add-Content $env:CALLS; $global:LASTEXITCODE = 0
  if ($args[0] -eq '/g') { 'Romance Standard Time' } elseif ($env:FAILS -eq 'tzutil') { $global:LASTEXITCODE = 1 } }
function global:Set-Date($to) { "Set-Date $($to.ToUniversalTime().ToString('s'))" | Add-Content $env:CALLS; if ($env:FAILS -eq 'Set-Date') { throw 'no' } }
function global:Get-Service { [pscustomobject]@{ Name = 'vmictimesync'; StartType = 'Automatic'; Status = 'Stopped' }
  [pscustomobject]@{ Name = 'w32time'; StartType = 'Manual'; Status = 'Running' } }
function global:Set-Service($name, $StartupType) { "Set-Service $name $StartupType" | Add-Content $env:CALLS }
function global:Stop-Service($name, [switch]$Force) { "Stop-Service $name" | Add-Content $env:CALLS }
function global:Start-Service($name) { "Start-Service $name" | Add-Content $env:CALLS }
$rest = @($args | Select-Object -Skip 1)
& $args[0] @rest
exit $LASTEXITCODE
''')
    github = {'GITHUB_ACTIONS': 'true', 'RUNNER_ENVIRONMENT': 'github-hosted'}

    def run(*args, env=github, **more):
        calls.write_text('')
        clean = {k: v for k, v in os.environ.items() if k not in github}
        r = subprocess.run(['pwsh', '-NoProfile', '-File', str(tmp_path / 'stand-ins.ps1'), os.path.join(ROOT, check.WINDOWS_CLOCK), *args],
                           capture_output=True, text=True, env={**clean, 'RUNNER_TEMP': str(tmp_path), 'CALLS': str(calls), **env, **more})
        return r.returncode, r.stdout, calls.read_text().splitlines()

    for env in ({}, {'GITHUB_ACTIONS': 'true'}, {**github, 'RUNNER_ENVIRONMENT': 'self-hosted'}):
        for args in (('set', '2026-12-17T23:59:30Z', 'UTC'), ('zone', 'UTC'), ('restore',)):
            assert run(*args, env=env) == (2, '', []), (env, args)
    code, out, did = run('restore')
    assert code == 0 and 'Nothing to do' in out and did == []
    first = ['tzutil /s UTC', 'Set-Date 2026-12-17T23:59:30']
    assert run('set', '2026-12-17T23:59:30Z', 'UTC')[2] == ['tzutil /g', 'Set-Service vmictimesync Disabled', 'Stop-Service vmictimesync',
                                                            'Set-Service w32time Disabled', 'Stop-Service w32time', *first]
    assert run('set', '2026-12-17T23:59:30Z', 'UTC')[2] == first
    assert run('zone', 'Dateline Standard Time')[2] == ['tzutil /s Dateline Standard Time']
    services = ['Set-Service vmictimesync Automatic', 'Set-Service w32time Manual', 'Start-Service w32time']
    for fails in ('tzutil', 'Set-Date', ''):
        code, out, did = run('restore', FAILS=fails)
        assert code == (1 if fails else 0) and ('::error' in out) == bool(fails), out
        assert did[0] == 'tzutil /s Romance Standard Time' and did[2:] == services, did
        right = datetime.datetime.strptime(did[1], 'Set-Date %Y-%m-%dT%H:%M:%S').replace(tzinfo=datetime.timezone.utc).timestamp()
        assert abs(right - time.time()) < 10
    assert 'Nothing to do' in run('restore')[1]


def test_a_mac_app_that_stays_on_the_old_day_fails(tmp_path, monkeypatch):
    assert check.mac_turns_at_midnight(check.tracked()) == []
    wf = '.github/workflows/macos.yml'
    for f in (*check.MAC_NEW_DAY, wf):
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.mac_turns_at_midnight([]) == []

    def broken(f, old, new):
        path = tmp_path / f
        text = path.read_text(encoding='utf-8')
        assert old in text, f'{f} no longer has {old!r}: this test must follow the code'
        path.write_text(text.replace(old, new), encoding='utf-8')
        said = check.mac_turns_at_midnight([])
        path.write_text(text, encoding='utf-8')
        assert len(said) == 1 and said[0].startswith(f), said
        return said[0]
    for f, words in check.MAC_NEW_DAY.items():
        for word, wrong in words:
            assert wrong in broken(f, word, '')
    assert 'fixed day' in broken(check.MAC_MIDNIGHT, '"-GahshomarReset", "YES"', '"-GahshomarToday", "2026-12-18"')
    for old, new in (('midnight-test.sh mac ', 'midnight-test.sh iPhone '), ("always() && matrix.suite == 'ui'", "matrix.suite == 'ui'"),
                     ('      - name: Captions on the videos\n', '      - run: xcodebuild test-without-building\n      - name: Captions on the videos\n')):
        assert 'job ui' in broken(wf, old, new)
    assert 'real time' in broken(wf, '> "$RUNNER_TEMP/gahshomar-real-time"', '')


def test_the_macs_clock_is_right_after_the_midnight_test(tmp_path):
    """ios/scripts/midnight-test.sh with stand-ins for everything that touches the Mac (`sudo` only writes down what
    it was asked), however the test ends: each time the real time is set, network time is on and nothing runs on."""
    import datetime
    import signal
    import subprocess
    import time
    script = os.path.join(ROOT, check.MIDNIGHT_SCRIPT)
    real = {name: shutil.which(name) for name in ('date', 'sleep')}
    tools = {
        'sudo': 'echo "$*" >> "$CALLS"; case "$*" in "$SUDO_FAILS"*) exit 1;; esac',
        'date': f'case "$*" in -v-1d*) echo 123123402026.00;; -v-2d*) echo 123023502026.00;; +%H%M) echo "$AT";; +%z) if grep -q settimezone "$CALLS"; then echo -1000; else echo +0000; fi;; *) exec {real["date"]} "$@";; esac',
        'sleep': f'exec {real["sleep"]} 0.05',  # the script counts its sleeps: a second passes faster here
        'log': f'echo "no simulator: $1" >> "$CALLS-log"; exec {real["sleep"]} 60',  # the Mac's own log
        'pgrep': 'exit 1',  # no app here, whatever else this computer runs
        'xcrun': f'''case "$*" in
            *"list devices"*) echo '{{"devices": {{"com.apple.CoreSimulator.SimRuntime.iOS-26-2": [{{"name": "iPhone 16", "udid": "SIM"}}], "com.apple.CoreSimulator.SimRuntime.watchOS-26-2": [{{"name": "Apple Watch Series 10 (46mm)", "udid": "WATCH"}}]}}}}';;
            *"log stream"*) echo "$IOS_LOG"; exec {real["sleep"]} 60;;
            *"shutdown all"*) echo >> "$CALLS-shutdown";;
            *" launch "*) echo "$*" > "$RUNNER_TEMP/launched"; exec {real["sleep"]} 60;;  # it may hang
            *"erase all"*) touch "$RUNNER_TEMP/erased"; exit ${{ERASE:-0}};;
            esac''',
        'xcodebuild': r'''[ -d "$TEST_RUNNER_MIDNIGHT_APP" ] || exit 9
            bundle=$(sed -n 's/.*-resultBundlePath \([^ ]*\).*/\1/p' <<< "$*"); [ ! -e "$bundle" ] || exit 64; mkdir "$bundle"  # as xcodebuild does
            echo >> "$STARTED-times"; [ "$(wc -l < "$STARTED-times")" -gt "$NONE" ] || { echo 'Testing failed: the runner crashed'; exit $NONE_ENDS; }  # no test begins
            echo "Test Case '-[x testMidnight]' started."
            ''' + f'case $XCODEBUILD in asks|steps) ;; *) echo $$ > "$STARTED.new"; mv "$STARTED.new" "$STARTED";; esac; echo "${{SAYS:-MIDNIGHT: stand-in}}"; case $XCODEBUILD in hangs) exec {real["sleep"]} 60;; asks) cd "$TEST_RUNNER_MIDNIGHT_APP"; echo "$*" > "$STARTED-with"; touch away; while [ ! -e away.done ]; do {real["sleep"]} 0.05; done; touch clock; while [ ! -e clock.done ]; do {real["sleep"]} 0.05; done; touch zone; while [ ! -e zone.done ]; do {real["sleep"]} 0.05; done; [ "$THEN" != hangs ] || {{ echo $$ > "$STARTED"; exec {real["sleep"]} 60; }};; steps) echo "$*" > "$STARTED-with"; for a in clock-1 clock-2 zone; do echo "    t =     1.50s MIDNIGHT asks for $a"; while [ ! -e "$TEST_RUNNER_MIDNIGHT_APP/$a.done" ]; do {real["sleep"]} 0.05; done; done; {real["sleep"]} 0.5; [ "$THEN" != hangs ] || {{ echo $$ > "$STARTED.new"; mv "$STARTED.new" "$STARTED"; exec {real["sleep"]} 60; }};; stubborn) trap "" TERM; while :; do {real["sleep"]} 0.1; done;; *) for _ in {{1..200}}; do [ ! -e "$TEST_RUNNER_MIDNIGHT_APP/app" ] || break; {real["sleep"]} 0.05; done; exit $XCODEBUILD;; esac',  # a real test also runs longer than the first look for the app
    }
    (tmp_path / 'bin').mkdir()
    for name, body in tools.items():
        (tmp_path / 'bin' / name).write_text('#!/bin/bash\n' + body + '\n')
        (tmp_path / 'bin' / name).chmod(0o755)

    class Mac:
        kind = 'iPhone'

        def __init__(self, name, xcodebuild, sudo_fails='-', limit='2000'):
            self.dir = tmp_path / name
            self.dir.mkdir()
            self.calls, self.started, self.state = self.dir / 'calls', self.dir / 'started', self.dir / 'gahshomar-midnight-clock'
            self.env = {**os.environ, 'PATH': f'{tmp_path}/bin:{os.environ["PATH"]}', 'RUNNER_TEMP': str(self.dir), 'TMPDIR': str(self.dir), 'CALLS': str(self.calls),
                        'STARTED': str(self.started), 'XCODEBUILD': xcodebuild, 'SUDO_FAILS': sudo_fails, 'MIDNIGHT_LIMIT': limit, 'GITHUB_STEP_SUMMARY': '', 'GITHUB_ACTIONS': 'true', 'THEN': '',
                        'NONE': '0', 'NONE_ENDS': '65', 'AT': '2345'}

        def start(self, *before):
            return subprocess.Popen([*before, script, self.kind, str(self.dir), '-scheme', 'x', '-resultBundlePath', str(self.dir / 'r.xcresult')], env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

        def ends(self):
            p = self.start()
            out = p.communicate(timeout=60)[0]
            return p.returncode, out

        def always_step(self, **env):
            p = subprocess.run([script, 'restore'], env={**self.env, **env}, capture_output=True, text=True, timeout=60)
            assert p.returncode == 0, p.stdout + p.stderr
            return p.stdout

        def until_xcodebuild_runs(self):
            end = time.monotonic() + 30
            while not self.started.exists():
                assert time.monotonic() < end, 'the stand-in for xcodebuild did not start'
                time.sleep(0.05)

        def is_right(self, times=1):
            calls = self.calls.read_text().splitlines()
            assert calls[:2] == ['systemsetup -setusingnetworktime off', 'date 123123402026.00'], calls
            assert [c.split()[0] for c in calls[2:]] == ['date', 'systemsetup'] * times and calls[-1].endswith('networktime on'), calls
            at = datetime.datetime.strptime(calls[-2], 'date -u %m%d%H%M%Y.%S').replace(tzinfo=datetime.timezone.utc)
            assert abs((datetime.datetime.now(datetime.timezone.utc) - at).total_seconds()) < 30, calls
            assert not self.state.exists()
            watched = self.dir / 'gahshomar-midnight-clock-app/app'
            if watched.exists():  # nobody looks for the app any more
                at = watched.stat().st_mtime_ns
                time.sleep(0.3)
                assert watched.stat().st_mtime_ns == at
            if self.started.exists():
                with pytest.raises(ProcessLookupError):
                    for _ in range(100):  # one that lost its parent is cleared away a moment later
                        os.kill(int(self.started.read_text()), 0)
                        time.sleep(0.05)
            before = len(calls)
            assert 'Nothing to do' in self.always_step() and len(self.calls.read_text().splitlines()) == before

    passes = Mac('passes', '0')
    code, out = passes.ends()
    assert "== The app's process" in out and (passes.dir / 'gahshomar-midnight-clock-app/app').read_text().startswith('never-seen '), out
    assert code == 0 and 'MIDNIGHT: stand-in' in out and '::warning' not in out, out
    passes.is_right()

    fails = Mac('fails', '65')
    assert fails.ends()[0] == 65
    fails.is_right()

    # The test passes, but the control turned only once Control Center was opened. The test's own failure comes first.
    late = {'SAYS': 'MIDNIGHT: first look on 2027-01-01 at 00:02:03\nMIDNIGHT: opening Control Center on 2027-01-01 at 00:02:08.500',
            'IOS_LOG': '\n'.join(f'{at}.100 Df GahshomarWidgets[71:1f] [org.gahshomar.Gahshomar:midnight] control {at[:10]}' for at in ('2026-12-31 23:52:00', '2027-01-01 00:02:11'))}
    for xcodebuild, ends in (('0', 1), ('65', 65)):
        mac = Mac(f'late-{xcodebuild}', xcodebuild)
        mac.env.update(late)
        code, out = mac.ends()
        assert code == ends and '::error title=MIDNIGHT: the control did NOT turn by itself' in out, out
        mac.is_right()

    # No test began (NONE: at so many starts): once more, with the clock as it is, and only with enough time before
    # midnight. A test that began and failed is not started again.
    def none_began(kind, name, xcodebuild, **env):
        mac = Mac(f'none-{kind}-{name}', xcodebuild)
        mac.kind = kind
        mac.env.update(env)
        if kind == 'mac':
            (mac.dir / 'gahshomar-real-time').write_text(f'{time.time()} {time.clock_gettime(time.CLOCK_MONOTONIC_RAW)}\n')
        code, out = mac.ends()
        return mac, code, out, len((mac.dir / 'started-times').read_text())
    line = 'MIDNIGHT: no test began at the first start, so xcodebuild was started once more, at '
    for kind, in_time, late, xcodebuild, said in (
            ('iPhone', '2346', '2347', '0', 'MIDNIGHT: stand-in'),
            ('watch', '2355', '2356', 'asks', 'MIDNIGHT: open and untouched: the new day was seen\nMIDNIGHT: shown again after midnight: the new day was seen'),
            ('mac', '2304', '2305', 'steps', '\n'.join(f'    t =     1.00s MIDNIGHT: {p} is on' for p in (
                'window open: the window', 'window open: the menu bar', 'window open: the Dock', 'window closed: the menu bar', 'window closed: the Dock', 'another time zone: the menu bar')))):
        mac, code, out, starts = none_began(kind, 'then-passes', xcodebuild, NONE='1', AT=in_time, SAYS=said)
        assert (code, starts) == (0, 2) and line in out.partition('== Result')[2] and '::error' not in out, out
        sets = [c for c in mac.calls.read_text().splitlines() if c.startswith('date ') and not c.startswith('date -u') and '2358' not in c]
        assert len(sets) == 1 and not mac.state.exists(), sets
        for ends in ('65', '0'):  # xcodebuild may also pass without a test
            mac, code, out, starts = none_began(kind, f'twice-{ends}', xcodebuild, NONE='2', NONE_ENDS=ends, AT=in_time)
            assert (code, starts) == (int(ends) or 1, 2) and line in out and 'nothing was tested::No test began, at neither of two starts' in out, out
            assert not mac.state.exists()
        for at in (late, '0005'):
            mac, code, out, starts = none_began(kind, f'at-{at}', xcodebuild, NONE='1', AT=at)
            assert (code, starts) == (65, 1) and f'nothing was tested::No test began, and at {at} it was too late for a second start' in out and line not in out, out
            assert not mac.state.exists()
    _, code, out, starts = none_began('iPhone', 'but-failed', '65')
    assert (code, starts) == (65, 1) and line not in out and 'nothing was tested' not in out, out

    for how in ('hangs', 'stubborn'):  # the second does not end when it is asked to
        hangs = Mac(how, how, limit='30')
        code, out = hangs.ends()
        assert code == 124 and 'MIDNIGHT: stopped' in out, out
        hangs.is_right()

    # The clock cannot be set: network time is switched on all the same, and the next step tries again.
    no_date = Mac('no-date', '0', sudo_fails='date -u')
    code, out = no_date.ends()
    assert code == 0 and "::warning title=MIDNIGHT: the Mac's clock is not right" in out, out
    assert no_date.calls.read_text().endswith('networktime on\n') and no_date.state.exists()
    no_date.always_step(SUDO_FAILS='-')
    no_date.is_right(times=2)

    # Killed by GitHub: the script with the step's shell, or the shell alone, which leaves the script running.
    killed = Mac('killed', 'hangs')
    p = killed.start()
    killed.until_xcodebuild_runs()
    p.send_signal(signal.SIGKILL)
    p.wait()
    assert 'date -u' not in killed.calls.read_text() and killed.state.exists()
    killed.always_step()
    killed.is_right()

    orphan = Mac('orphan', 'hangs')
    p = orphan.start('bash', '-c', '"$@"; exit $?', 'step')
    orphan.until_xcodebuild_runs()
    p.send_signal(signal.SIGKILL)
    p.wait()
    assert 'still running' in orphan.always_step()
    orphan.is_right()

    # The Apple Watch's: it starts a day earlier, and its test asks for a second midnight and another time zone,
    # which is the Mac's own again at the end, also when GitHub killed the script.
    # A test that passes without having looked at the two midnights fails. What the iPhone sent before is erased.
    parts = ['MIDNIGHT: open and untouched: the new day was seen 1 s after midnight', 'MIDNIGHT: shown again after midnight: the new day was seen 1 s later']
    warned = '::warning title=MIDNIGHT: the background is not checked::x'
    for name, said, fine in (('none', [], 0), ('one', parts[:1], 0), ('other', parts[1:], 0), ('warned', [parts[0], warned], 1)):
        watch = Mac(f'watch-says-{name}', 'asks')
        watch.kind = 'watch'
        watch.env['SAYS'] = '\n'.join(said)
        code, out = watch.ends()
        assert (code == 0) == bool(fine) and ('nothing was tested' in out) == (not fine), out
    full = Mac('watch-not-erased', 'asks')
    full.kind = 'watch'
    full.env['ERASE'] = '1'
    code, out = full.ends()
    assert code == 1 and 'simulators not erased' in out and not full.calls.exists(), out
    for then in ('', 'hangs'):
        watch = Mac(f'watch-{then}', 'asks')
        watch.kind = 'watch'
        watch.env.update(THEN=then, SAYS='\n'.join(parts))
        if then:
            p = watch.start()
            watch.until_xcodebuild_runs()
            p.send_signal(signal.SIGKILL)
            p.wait()
            watch.always_step()
        else:
            code, out = watch.ends()
            assert code == 0 and 'not covered: the complications' in out and '::warning' not in out and 'background refresh' not in out, out
        with_ = (watch.dir / 'started-with').read_text()
        assert 'platform=watchOS Simulator,id=WATCH' in with_ and '-only-testing:GahshomarWatchUITests/WatchUITests/testMidnight' in with_
        assert (watch.dir / 'launched').read_text() == 'simctl launch WATCH com.apple.NanoSettings\n'
        calls = watch.calls.read_text().splitlines()
        assert calls[:2] == ['systemsetup -setusingnetworktime off', 'date 123023502026.00'] and '2358' in calls[2], calls
        assert calls[3] == 'systemsetup -settimezone Pacific/Honolulu' and calls[4].startswith('date -u '), calls
        assert sorted(c.split()[0] for c in calls[5:]) == ['ln', 'systemsetup'] and f'ln -sfn {os.readlink("/etc/localtime")} /etc/localtime' in calls, calls
        assert not watch.state.exists() and not (watch.dir / 'gahshomar-midnight-clock-zone').exists()
        assert (watch.dir / 'erased').exists() and not (orphan.dir / 'erased').exists()

    # The Mac app's, without a simulator. macos.yml has set the clock to the tests' day before, so the right time comes
    # from what it wrote down then: here, a real time of 1000 seconds ago on the steady clock of now.
    places = ('window open: the window is on', 'window open: the menu bar is on', 'window open: the Dock is on', 'window closed: the menu bar is on',
              'window closed: the Dock is on', 'another time zone: the menu bar is on')
    steps = [f'    t =    12.34s MIDNIGHT: {p} 2026-12-17, seen 1 s later' for p in places]
    unchecked = [f'    t =    12.34s ::warning title=MIDNIGHT: {w} is not checked::x' for w in ('the Dock', 'the time zone')]

    def mac_app(name, said, then=''):
        mac = Mac(name, 'steps')
        mac.kind = 'mac'
        mac.env.update(THEN=then, SAYS='\n'.join(said))
        (mac.dir / 'gahshomar-real-time').write_text(f'{time.time() - 1000} {time.clock_gettime(time.CLOCK_MONOTONIC_RAW)}\n')
        return mac
    for name, said, fine in (('all', steps, True), ('warned', [steps[0], steps[1], steps[3], *unchecked], True), ('nothing', [], False),
                             *((f'without-{i}', steps[:i] + steps[i + 1:], False) for i in range(len(steps)))):
        mac = mac_app(f'mac-{name}', said)
        code, out = mac.ends()
        assert (code == 0) == fine and ('nothing was tested' in out) == (not fine), out
        assert ('\n::warning title=MIDNIGHT: the Dock is not checked' in out) == (name == 'warned'), out
    mac = mac_app('mac-killed', steps, then='hangs')
    p = mac.start()
    mac.until_xcodebuild_runs()
    p.send_signal(signal.SIGKILL)
    p.wait()
    mac.always_step()
    for m in (mac, mac_app('mac-ends', steps)):
        if not m.calls.exists():
            assert m.ends()[0] == 0
        calls = m.calls.read_text().splitlines()
        assert calls[:2] == ['systemsetup -setusingnetworktime off', 'date 123023502026.00'] and '2358' in calls[2] and '2358' in calls[3], calls
        assert calls[4] == 'systemsetup -settimezone Pacific/Honolulu' and f'ln -sfn {os.readlink("/etc/localtime")} /etc/localtime' in calls, calls
        at = datetime.datetime.strptime(calls[5], 'date -u %m%d%H%M%Y.%S').replace(tzinfo=datetime.timezone.utc)
        assert abs((datetime.datetime.now(datetime.timezone.utc) - at).total_seconds() - 1000) < 30, calls
        assert not m.state.exists() and not (m.dir / 'gahshomar-midnight-clock-zone').exists()
        with_ = (m.dir / 'started-with').read_text()
        assert '-destination platform=macOS ' in with_ and '-only-testing:GahshomarMacUITests/MacUITests/testMidnight' in with_
        assert 'no simulator: stream' in (m.dir / 'calls-log').read_text()
        assert not (m.dir / 'calls-shutdown').exists() and (passes.dir / 'calls-shutdown').exists()
    unknown = Mac('mac-unknown', 'steps')
    unknown.kind = 'mac'
    code, out = unknown.ends()
    assert code == 1 and 'the real time is not known' in out and not unknown.calls.exists(), out

    # Nowhere but at GitHub.
    home = Mac('home', '0')
    home.env['GITHUB_ACTIONS'] = ''
    code, out = home.ends()
    assert code == 2 and "only on GitHub's Macs" in out and not home.calls.exists(), out

    # Asked to end, as GitHub does first.
    asked = Mac('asked', 'hangs')
    p = asked.start()
    asked.until_xcodebuild_runs()
    p.send_signal(signal.SIGINT)
    p.communicate(timeout=60)
    assert p.returncode == 1
    asked.is_right()


def test_the_app_is_closed_for_certain_before_midnight(tmp_path):
    """The part of ios/scripts/midnight-test.sh that watches the app's process and ends it, with a real process that
    has the app's path. It says "closed" only of an app that it saw running and that is gone, and never takes that
    back once the app ran again. A list of processes that cannot be read is not a closed app."""
    import re
    import signal
    import subprocess
    import time
    script = open(os.path.join(ROOT, check.MIDNIGHT_SCRIPT), encoding='utf-8').read()
    watch = re.search(r"^APP_PROCESS=.*$", script, re.M).group(0) + '\n' + re.search(r'^watch_app\(\) \{\n.*?^\}$', script, re.M | re.S).group(0)
    pattern = re.search(r"^APP_PROCESS='(.*)'$", script, re.M).group(1)
    bundle = '/Users/runner/Library/Developer/CoreSimulator/Devices/A/data/Containers/Bundle/Application/B/Gahshomar.app'
    assert re.search(pattern, bundle + '/Gahshomar -GahshomarReset YES') and re.search(pattern, bundle + '/Gahshomar')
    assert not re.search(pattern, bundle + '/PlugIns/GahshomarWidgets.appex/GahshomarWidgets')
    (tmp_path / 'bin').mkdir()
    sleep = shutil.which('sleep')
    tools = {
        'sleep': f'exec {sleep} 0.02',
        # Only this test's own process can be found and ended here.
        'pgrep': '[ ! -e "$APP/unreadable" ] || { echo >> "$APP/refused"; exit 3; }; pid=$(cat "$APP/pid" 2> /dev/null) || exit 1; ps -o args= -p "$pid" | grep -qE "$2" && echo "$pid"',
        'xcrun': 'echo "$*" >> "$APP/calls"; if [ "$CLOSES" = simctl ]; then kill -TERM "$(cat "$APP/pid")"; fi',
    }
    for name, body in tools.items():
        (tmp_path / 'bin' / name).write_text('#!/bin/bash\n' + body + '\n')
        (tmp_path / 'bin' / name).chmod(0o755)
    stubborn = "trap '' TERM; while :; do /bin/sleep 0.05; done"

    class Watched:
        def __init__(self, name, closes='simctl'):
            self.dir, self.apps = tmp_path / name, []
            self.dir.mkdir()
            self.log = open(self.dir / 'log', 'w+', encoding='utf-8')
            self.p = subprocess.Popen(['bash', '-c', watch + '\nwatch_app'], stdout=self.log, stderr=subprocess.STDOUT, start_new_session=True,
                                      env={**os.environ, 'PATH': f'{tmp_path}/bin:{os.environ["PATH"]}', 'APP': str(self.dir), 'SIM': 'SIM', 'CLOSES': closes})

        def __enter__(self):
            return self

        def __exit__(self, *_):
            os.killpg(self.p.pid, signal.SIGKILL)
            self.p.wait()
            for app in self.apps:
                app.kill()
                app.wait()
            self.log.close()

        def opens(self, name='Gahshomar', body=f'exec -a "$0" {sleep} 60'):
            app = subprocess.Popen([f'{bundle}/{name}', '-c', body, f'{bundle}/{name}'], executable=shutil.which('bash'))
            self.apps.append(app)
            (self.dir / 'pid').write_text(str(app.pid))
            return app

        def says(self, word):
            end, said = time.monotonic() + 20, ''
            while said != word:
                assert time.monotonic() < end, f'{word!r} was not said, but {said!r}'
                said = (self.dir / 'app').read_text().split()[0] if (self.dir / 'app').exists() else ''
                time.sleep(0.02)

        def stays(self, word):
            at = (self.dir / 'app').stat().st_mtime_ns
            end = time.monotonic() + 20
            for _ in range(10):  # ten more looks
                while (now := (self.dir / 'app').stat().st_mtime_ns) == at:
                    assert time.monotonic() < end, 'it stopped looking'
                    time.sleep(0.01)
                at = now
                assert (self.dir / 'app').read_text().split()[0] == word

        def told(self):
            self.log.flush()
            return (self.dir / 'log').read_text()

    # XCTest closed it: nothing is done from outside. Then it runs again, and is gone again.
    with Watched('by-xctest') as w:
        w.says('never-seen')
        app = w.opens()
        w.says('running')
        app.kill()
        app.wait()
        w.says('gone')
        app = w.opens()
        w.says('running')
        app.kill()
        app.wait()
        (w.dir / 'close').write_text('close')
        w.says('closed')
        w.stays('closed')
        assert not (w.dir / 'calls').exists() and 'kill' not in w.told()
        app = w.opens()
        w.says('again')
        app.kill()
        app.wait()
        w.stays('again')

    for closes, body, last in (('simctl', None, 'simctl terminate'), ('no', None, 'it still runs: kill '), ('no', stubborn, 'kill -KILL')):
        with Watched(f'by-{last[-4:]}-{closes}', closes) as w:
            app = w.opens(**({'body': body} if body else {}))
            w.says('running')
            (w.dir / 'close').write_text('close')
            w.says('closed')
            app.wait(timeout=10)
            assert (w.dir / 'calls').read_text() == 'simctl terminate SIM org.gahshomar.Gahshomar\n'
            steps = [l for l in w.told().splitlines() if 'still runs' in l]
            assert last in steps[-1] and len(steps) == {'simctl terminate': 1, 'it still runs: kill ': 2, 'kill -KILL': 3}[last], steps

    # Never seen, or only its widgets: not closed, and the log says what there is.
    with Watched('widgets') as w:
        w.opens('PlugIns/GahshomarWidgets.appex/GahshomarWidgets')
        (w.dir / 'close').write_text('close')
        w.says('never-seen')
        w.stays('never-seen')
        assert 'never seen running' in w.told() and not (w.dir / 'calls').exists()

    # The list cannot be read: what was said last grows old.
    with Watched('unreadable') as w:
        w.opens()
        w.says('running')
        (w.dir / 'unreadable').write_text('')
        (w.dir / 'close').write_text('close')

        def refused(times):
            end = time.monotonic() + 20
            while not (w.dir / 'refused').exists() or len((w.dir / 'refused').read_text()) < times:
                assert time.monotonic() < end, 'it stopped looking'
                time.sleep(0.02)
        refused(1)
        before = (w.dir / 'app').read_text()
        refused(12)
        assert (w.dir / 'app').read_text() == before and before.startswith('running')


def test_what_the_midnight_test_says_turned_the_control(tmp_path):
    """The last part of ios/scripts/midnight-test.sh reads the two logs and says which way the control turned. Only a
    control that had the new day too late fails; a log with a gap is a warning."""
    import re
    import subprocess
    script = open(os.path.join(ROOT, check.MIDNIGHT_SCRIPT), encoding='utf-8').read()
    report = re.search(r"<<'PY' \|\| turned=\$\?\n(.*?)\nPY\n", script, re.S).group(1)
    first_look = 'MIDNIGHT: control before, at 23:53:10: Thursday (2026-12-31)\nMIDNIGHT: first look on 2027-01-01 at 00:02:03\n'
    opening = first_look + 'MIDNIGHT: opening Control Center on 2027-01-01 at 00:02:08.500\n'
    page = tmp_path / 'page.md'

    def says(*lines, test=opening):
        ours = '{} Df GahshomarWidgets[71:1f] [org.gahshomar.Gahshomar:midnight] {}\n'
        ios = '{} Df chronod[66:4f] [com.apple.chrono:controlSession] [org.gahshomar.control:-] {}\n'
        (tmp_path / 'ios.log').write_text('Filtering the log data\n' + ''.join(
            l if isinstance(l, str) else (ours if re.match('control|timeline', l[1]) else ios).format(*l) for l in lines))
        (tmp_path / 'test.log').write_text(test)
        page.write_text('')
        p = subprocess.run([sys.executable, '-c', report, tmp_path / 'ios.log', tmp_path / 'test.log'], capture_output=True, text=True,
                           env={**os.environ, 'GITHUB_STEP_SUMMARY': str(page)})
        assert p.stderr == '' and 'not covered: the background refresh' in p.stdout, p.stdout + p.stderr
        return p.returncode, p.stdout
    old, opened = ('2026-12-31 23:52:00.100', 'control 2026-12-31'), ('2027-01-01 00:02:10.880', 'Visibility did change: VisibleSettled')
    timeline, control = 'timeline 2027-01-01', 'control 2027-01-01'

    code, out = says(old, ('2027-01-01 00:00:02.100', timeline), ('2027-01-01 00:00:03.200', control), ('2027-01-01 00:02:09.000', control))
    assert code == 0 and "at 00:00:02.100; the control was given the new day at 00:00:03.200; Control Center opened at 00:02:08.500" in out and "path: a widget's timeline" in out, out
    assert 'at least one of the two controls' in out
    code, out = says(old, ('2027-01-01 00:00:02.100', control), ('2027-01-01 00:00:05.100', timeline))  # shown, though the log ends early
    assert code == 0 and 'path: iOS, before any widget asked' in out and '::' not in out and page.read_text() == '', out

    # After the first look, while the test was still going to the Home Screen: Control Center was not open yet.
    between = (old, ('2027-01-01 00:02:04.000', timeline), ('2027-01-01 00:02:04.100', control), opened)
    code, out = says(*between)
    assert code == 0 and "path: a widget's timeline" in out and '::' not in out, out
    for at, ends in (('00:02:08.499', 0), ('00:02:08.501', 1)):
        assert says(old, (f'2027-01-01 {at}', control), opened)[0] == ends, at
    # Without that line the first look counts, to the second.
    code, out = says(*between, test=first_look)
    assert code == 1 and 'first look (the test did not say when it opened Control Center) at 00:02:03' in out, out
    for at, ends in (('00:02:03.900', 0), ('00:02:04.000', 1)):
        assert says(old, (f'2027-01-01 {at}', control), opened, test=first_look)[0] == ends, at

    # Late, never, and never with no line of ours at all: the log is whole, so the control is what is wrong.
    for lines, when in (((old, ('2027-01-01 00:00:02.100', timeline), opened, ('2027-01-01 00:02:11.100', control)), 'only at 00:02:11'),
                        ((old, ('2027-01-01 00:00:02.100', timeline), opened), 'at no time that it wrote down. '),
                        ((('2026-12-31 23:52:00.100', 'Reload'), opened), 'wrote no line at all, while iOS did')):
        code, out = says(*lines)
        assert code == 1 and '::error title=MIDNIGHT: the control did NOT turn by itself::NOT SHOWN' in out and when in out and '::warning' not in out, out
        assert 'did NOT turn by itself' in page.read_text()

    # A gap in the log: nobody knows.
    for lines, gap in (((), 'no line from before midnight'),
                       ((opened, ('2027-01-01 00:02:11.100', control)), 'no line from before midnight'),
                       ((old,), 'before Control Center was opened (00:02:08.500)'),
                       ((old, ('2027-01-01 00:00:02.100', timeline)), 'before Control Center was opened (00:02:08.500)'),
                       ((old, '=== Messages dropped during live streaming (use `log show` to see what they were)\n', opened), 'Messages dropped')):
        code, out = says(*lines)
        assert code == 0 and '::warning title=MIDNIGHT: not known' in out and 'NOT KNOWN' in out and gap in out and '::error' not in out, out
        assert 'not known' in page.read_text()

    # The test did not get to its first look: it has said why itself.
    code, out = says(old, test='MIDNIGHT: control before\n')
    assert code == 0 and 'NOT' not in out, out


def garmin_files(tmp_path, files):
    for path, text in files.items():
        os.makedirs(os.path.dirname(tmp_path / path), exist_ok=True)
        (tmp_path / path).write_text(text)


def test_a_website_with_another_number_of_garmin_watches_fails(tmp_path, monkeypatch):
    assert check.site_garmin_watch_count(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    manifest = '<iq:products>\n' + ''.join(f'<iq:product id="w{i}"/>\n' for i in range(12)) + '</iq:products>\n'
    page = "'for 12 Garmin watches: a' 'for 12 Garmin watches: b' 'for 12 Garmin watches.' 'برای ۱۲ مدل ساعت گارمین: ا' 'برای ۱۲ مدل ساعت گارمین: ب' 'برای ۱۲ مدل ساعت گارمین.'"
    garmin_files(tmp_path, {check.GARMIN_MANIFEST: manifest, 'site/index.html': page})
    assert check.site_garmin_watch_count([]) == []
    # One watch more in the manifest: the website may be behind (the store's package counts).
    garmin_files(tmp_path, {check.GARMIN_MANIFEST: manifest.replace('</iq:products>', '<iq:product id="w12"/>\n</iq:products>')})
    assert check.site_garmin_watch_count([]) == []
    # One watch fewer: all six places say more than the manifest has.
    garmin_files(tmp_path, {check.GARMIN_MANIFEST: manifest.replace('<iq:product id="w11"/>\n', '')})
    bad = check.site_garmin_watch_count([])
    assert len(bad) == 6 and all('has only 11' in b for b in bad), bad
    # Latin digits in Persian, one English place left behind, and one place gone.
    garmin_files(tmp_path, {check.GARMIN_MANIFEST: manifest,
                            'site/index.html': page.replace('۱۲ مدل ساعت گارمین.', '12 مدل ساعت گارمین.').replace('12 Garmin watches: a', '11 Garmin watches: a')
                                                   .replace('for 12 Garmin watches: b', 'for many Garmin watches: b')})
    bad = check.site_garmin_watch_count([])
    assert len(bad) == 3 and '2 times in English' in bad[0] and 'not in Persian digits' in bad[1] and 'not the same everywhere: [11, 12]' in bad[2], bad
    os.remove(tmp_path / 'site/index.html')
    assert check.site_garmin_watch_count([]) == ['site/index.html is missing']


def test_a_garmin_app_that_starts_in_persian_fails(tmp_path, monkeypatch):
    assert check.garmin_starts_in_english(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    store = '(:defaultEn)\n    function defaultLang() as String {\n        return "en";\n    }\n(:defaultFa)\n    function defaultLang() as String {\n        return "fa";\n    }\n'
    garmin_files(tmp_path, {check.GARMIN_MANIFEST: '<iq:languages>\n<iq:language>eng</iq:language>\n</iq:languages>\n',
                            'garmin/monkey.jungle': 'project.manifest = manifest.xml\nbase.excludeAnnotations = defaultFa;trace;pictureDay\n',
                            'garmin/source/Store.mc': store})
    assert check.garmin_starts_in_english([]) == []
    garmin_files(tmp_path, {check.GARMIN_MANIFEST: '<iq:language>eng</iq:language><iq:language>ara</iq:language>',
                            'garmin/monkey.jungle': 'base.excludeAnnotations = defaultEn;trace;pictureDay\n',
                            'garmin/source/Store.mc': store.replace('return "en"', 'return "fa"')})
    bad = check.garmin_starts_in_english([])
    assert len(bad) == 3 and 'manifest.xml' in bad[0] and 'monkey.jungle' in bad[1] and 'Store.mc' in bad[2], bad
    garmin_files(tmp_path, {'garmin/monkey.jungle': 'base.excludeAnnotations = trace;pictureDay\n'})
    assert 'monkey.jungle' in check.garmin_starts_in_english([])[1]


def test_a_garmin_watch_list_without_its_gates_fails(tmp_path, monkeypatch):
    assert check.garmin_watches_checked_in_ci(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    files = {path: '\n'.join(words) for path, words in check.GARMIN_WATCH_GATES.items()}
    files[check.GARMIN_MANIFEST] = '<iq:application minApiLevel="4.2.0">\n<iq:product id="instinct3amoled45mm"/>\n<iq:product id="fr965"/>\n'
    garmin_files(tmp_path, files)
    assert check.garmin_watches_checked_in_ci([]) == []
    garmin_files(tmp_path, {check.GARMIN_MANIFEST: '<iq:application minApiLevel="3.4.0">\n<iq:product id="instinct3solar45mm"/>\n',
                            '.github/workflows/garmin.yml': "devices=$(grep -oP 'product id=\"\\K[^\"]+' garmin/manifest.xml | awk\n",
                            'garmin/tools/check-devices.py': 'GLANCE_BYTES = 32768\nelif shape != "round":\nelif glance[0] < GLANCE_BYTES:\n'})
    bad = check.garmin_watches_checked_in_ci([])
    assert len(bad) == 7 and 'minApiLevel' in bad[0] and 'instinct3solar45mm' in bad[1] and 'check-devices.py' in bad[2] and 'all=true' in bad[3], bad
    # The store package waits for watches that have not passed on master.
    assert 'tested-watches.txt' in bad[4] and "needs.plan.outputs.tested == 'true'" in bad[5] and '65536' in bad[6], bad


def test_garmin_turns_to_the_new_day(tmp_path, monkeypatch):
    """Rule garmin-battery, issue #379: the app and the glance stayed on yesterday while they were open."""
    wf, night = '.github/workflows/garmin.yml', check.GARMIN_NIGHT
    views = [f'{check.GARMIN_SRC}{v}.mc' for v in ('MainView', 'ConvertView', 'GlanceView')]
    garmin_files(tmp_path, {f: check.text_of(f) for f in (wf, night, check.GARMIN_SRC + 'Day.mc', *views)})
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.garmin_new_day() == []

    def broken(f, old, new):
        text = (tmp_path / f).read_text(encoding='utf-8')
        assert text.count(old) == 1, (f, old)
        (tmp_path / f).write_text(text.replace(old, new), encoding='utf-8')
        said = check.garmin_new_day()
        (tmp_path / f).write_text(text, encoding='utf-8')
        assert len(said) == 1, said
        return said[0]

    assert 'every 30 seconds' in broken(check.GARMIN_SRC + 'Day.mc', '30 * 1000', '3600 * 1000')
    for view in views:
        assert f'{view}: stays on the old day' in broken(view, 'days.start(method(:look));', '')
        assert f'{view}: stays on the old day' in broken(view, 'newDay(Cal.today());', '')
        text = check.text_of(view)
        new_day = text[text.index('    function newDay('):]
        new_day = new_day[:new_day.index('\n    }\n')]
        assert f'{view}: does not ask for a drawing' in broken(view, new_day, new_day.replace('WatchUi.requestUpdate();', ''))
        assert f'{view}: its timer goes on' in broken(view, 'days.stop();', '')
    at_end = 'does not live through a midnight at its end'
    assert at_end in broken(wf, night + ' /tmp/key.der midnight fr965', 'true')
    assert at_end in broken(wf, 'if: always()\n        run: web/e2e/real-clock.sh restore', 'run: web/e2e/real-clock.sh restore')
    assert at_end in broken(wf, 'run: web/e2e/real-clock.sh restore\n', 'run: web/e2e/real-clock.sh restore\n      - run: garmin/tools/ci-test.sh fr965 /tmp/key.der\n')
    assert at_end in broken(wf, 'name: The new day on a real clock (app, glance, watch face)\n', 'name: The new day\n        continue-on-error: true\n')
    assert 'not one of GitHub' in broken(night, '|| [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ]', '')


# What stands in for the runner in the next test: a clock in a file that only `sleep` and `sudo date` move, and a
# simulator whose lines come when that clock reaches their time. $SAYS is the log of the program that is open.
NIGHT_STAND_INS = {
    'date': 'case " $* " in *" -d "*) exec "$DATE" "$@" ;; esac; exec "$DATE" -u -d "@$(<clock)" "$@"',
    'sudo': 'echo "$*" >> calls; if [ "$1 $2 $3" = "date -u -s" ]; then "$DATE" -u -d "$4" +%s > clock; fi',
    'timedatectl': 'case "$*" in *Timezone*) echo Etc/UTC ;; *) echo yes ;; esac',
    'simulator': 'rm -f asked',
    'monkeyc': 'true', 'pkill': 'true', 'find': 'true', 'import': 'true',
    'stdbuf': 'shift; exec "$@"',
    'python3': 'echo key 5 5 0',
    'say': 'echo "$*" >> "$(<says)"',
    'drew': '[ "${CRASH:-}" != "$1 ${2%% *}" ] || { say "Error: Unexpected Type Error"; say "Encountered app crash."; }; next=; [ "$1" != today ] || case $2 in 29*) next=" next=1" ;; *) next=" next=${LEFT:-0}" ;; esac; say "shown=$1 $2$next at=${3:-$("$DATE" -u -d "@$(($(<clock) + ${OFF:-0}))" +%T)}"',
    'wake': '[ "${CRASH:-}" != wake ] || { say "Background: Error: Unexpected Type Error"; exit; }; [ "${WAKE:-}" = never ] || { say "Background: published=${PUBLISHES:-30 Azar 1405}"; say "Background: wake=2026-12-22 00:01"; say "Background: midnight=woke"; }',
    'monkeydo': """readlink /proc/$$/fd/1 > says
view=$(basename "$1" .prg)
case $view in
  face) [ "${CRASH:-}" != face ] || say "Error: Unexpected Type Error"; [ "${CRASH:-}" = face ] || say "face=${FACE:-30 Azar 1405}"; rm -f view; : > started; exit ;;
  app) view=today; say "published=29 Azar 1405"; say "wake=2026-12-21 ${WAKES_AT:-00:01}" ;;
esac
echo "$view" > view; drew "$view" "29 Azar 1405"; : > started
""",
    'sleep': """if [ "$1" = 6 ]; then until [ -e started ]; do "$SLEEP" 0.01; done; rm started; fi  # the script waits this long for monkeydo
was=$(<clock); now=$((was + ($1 == 1 ? 5 : $1)));  # fewer looks than in real life
midnight=1797811200; echo "$now" > clock
passed() { [ "$was" -lt $((midnight + $1)) ] && [ "$now" -ge $((midnight + $1)) ]; }
[ -f view ] || exit 0
view=$(<view)
if passed 17; then
  case " ${STALE:-} " in *" $view "*) ;; *)
    [ "${BY_ITSELF:-}" = "$view" ] || say "turned=30 Azar 1405 at=00:00:17"
    [ "${FROZEN:-}" = "$view" ] || drew "$view" "30 Azar 1405" 00:00:17 ;;
  esac
fi
if passed 62 && [ "$view" = today ] && [ -z "${WAKE:-}" ]; then wake; fi
""",
    'xdotool': """case "$*" in
  *"--name .") echo 1; [ -f asked ] && [ "${MENU:-}" != shut ] && echo 7 ;;
  search*) echo 1 ;;
  "getwindowname 1") echo CIQ Simulator ;;
  "getwindowname 7") echo Background Events ;;
  getwindowgeometry*) printf 'X=100\\nY=100\\nWIDTH=200\\nHEIGHT=100\\n' ;;
  *" 5 5 click 1") echo convert > view; drew convert "29 Azar 1405" ;;
  *" 170 157 click 1") : > asked ;;
  *"mousemove 230 165 click 1") rm -f asked; wake ;;
esac""",
}


def test_what_the_garmin_midnight_test_says(tmp_path):
    """garmin/tools/ci-midnight.sh with stand-ins for the clock, the simulator and everything else that it starts: no
    clock is changed here. Without GitHub's two variables it does nothing."""
    bin_, home = tmp_path / 'bin', tmp_path / 'repo'
    bin_.mkdir()
    for tool in ('bash', 'awk', 'basename', 'cat', 'dirname', 'grep', 'head', 'mkdir', 'mktemp', 'readlink', 'rm', 'sed', 'tail', 'tee'):
        os.symlink(shutil.which(tool), bin_ / tool)
    for name, text in NIGHT_STAND_INS.items():
        (bin_ / name).write_text(f'#!{shutil.which("bash")}\ncd "$WORLD" || exit 9\n{text}\n')
        (bin_ / name).chmod(0o755)
    for f in (check.GARMIN_NIGHT, check.WEB_CLOCK, check.GARMIN_MANIFEST, 'garmin/tools/complication-face/manifest.in.xml'):
        os.makedirs(os.path.dirname(home / f), exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), home / f)
    world, out = tmp_path / 'world', tmp_path / 'out'

    def run(**more):
        for d in (world, out):
            shutil.rmtree(d, ignore_errors=True)
            d.mkdir()
        (world / 'clock').write_text('1798900000')
        env = {'PATH': str(bin_), 'DATE': shutil.which('date'), 'SLEEP': shutil.which('sleep'), 'WORLD': str(world), 'RUNNER_TEMP': str(tmp_path), 'TMPDIR': str(world), 'LC_ALL': 'C.UTF-8',
               'GITHUB_ACTIONS': 'true', 'RUNNER_ENVIRONMENT': 'github-hosted', **more}
        r = subprocess.run([shutil.which('bash'), str(home / check.GARMIN_NIGHT), 'key', str(out), 'fr965'], capture_output=True, text=True, env=env)
        calls = (world / 'calls').read_text().splitlines() if (world / 'calls').exists() else []
        if r.returncode != 2:
            # However it ends, the clock is right again and no build file stays behind.
            assert calls[-3].startswith('date -u -s @1798900') and calls[-1] == 'timedatectl set-ntp true', calls
            assert not list(home.glob('garmin/*.jungle')) and not (tmp_path / 'gahshomar-real-clock').exists()
        return r.returncode, [l.removeprefix('::error title=NEW DAY on Garmin::') for l in r.stdout.splitlines() if l.startswith('::error')], r.stdout, calls

    for github in ({'GITHUB_ACTIONS': ''}, {'RUNNER_ENVIRONMENT': 'self-hosted'}):
        assert run(**github)[::3] == (2, []), github
    code, bad, said, calls = run()
    assert code == 0 and bad == [], said
    assert [c for c in calls if c.startswith('date -u -s 2')] == ['date -u -s 2026-12-20T23:58:15Z'] * 3
    for line in ('today: before midnight 29 Azar 1405 23:58:', 'today: after midnight 30 Azar 1405, 17 seconds late', 'which came by itself',
                 'the watch face shows 30 Azar 1405', 'converter: after midnight 30 Azar 1405, 17', 'glance: after midnight 30 Azar 1405, 17'):
        assert line in said, said

    def one(**more):
        code, bad, said, _ = run(**more)
        assert code == 1 and len(bad) == 1, (more, said)
        return bad[0]
    # Each place on yesterday is said by its name; the others are still looked at.
    for view, name in (('today', 'today'), ('convert', 'converter'), ('glance', 'glance')):
        assert one(STALE=view).startswith(f'{name}: the date is stale: 29 Azar 1405 23:58:')
    # A drawing that the app did not ask for does not pass.
    assert one(BY_ITSELF='glance').startswith('glance: the date is stale')
    assert one(FROZEN='convert') == 'converter: the new day was seen but not drawn (by the app or the simulator)'
    # A crash is said as one, whenever it comes: in the first drawing, in the new day's, in the wake-up, and in the watch face.
    for when, name, who in (('glance 29', 'glance', 'the app crashed'), ('convert 30', 'converter', 'the app crashed'), ('wake', 'faces', 'the app crashed: Background'), ('face', 'faces', "the test's watch face crashed")):
        assert one(CRASH=when).startswith(f'{name}: {who}: Error: Unexpected Type Error (see fr965-'), when
    assert one(LEFT='1') == 'today: the days left to the next occasion did not go from 1 to 0'
    assert one(PUBLISHES='29 Azar 1405') == 'faces: the date is stale: the wake-up published 29 Azar 1405'
    assert one(FACE='29 Azar 1405') == 'faces: the date is stale: the watch face shows 29 Azar 1405'
    assert one(FACE='no complication') == 'faces: the simulator did not give the watch face a date: no complication'
    assert one(WAKES_AT='03:01') == 'faces: the app did not ask for a wake-up at 00:01'
    # The wake-up from the simulator's menu, and a menu that does nothing.
    code, bad, said, _ = run(WAKE='menu')
    assert code == 0 and "from the simulator's menu" in said, said
    assert one(WAKE='never').startswith('faces: the simulator did not wake the app')
    assert one(WAKE='menu', MENU='shut').startswith('faces: the simulator did not open its window')
    # A simulator with a clock of its own.
    code, bad, said, _ = run(OFF='3600')
    assert code == 1 and "today: the simulator did not take this computer's clock: 29 Azar 1405 00:58:" in bad[0], said


def test_the_garmin_device_check_knows_a_bad_watch():
    # Its own cases: invented device files in the layouts Garmin uses, good and bad.
    done = subprocess.run([sys.executable, os.path.join(check.ROOT, 'garmin/tools/check-devices.py'), '--self-test'],
                          capture_output=True, text=True)
    assert done.returncode == 0, done.stdout + done.stderr


def kotlin_files(tmp_path, table, more=None):
    garmin_files(tmp_path, {**{path: '\n'.join(words) for path, words in table.items()}, **(more or {})})


def test_a_shortened_name_on_androids_pinned_tab_or_month_grid_fails(tmp_path, monkeypatch):
    assert check.android_long_names_whole(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    grid = '@Composable\nfun MonthGrid12(f: Fmt) {\n    Text(\n        names[m - 1], maxLines = 1, softWrap = false, style = style,\n    )\n}\n'
    kotlin_files(tmp_path, check.LONG_NAME_TESTS, {check.APP_KT + 'ui/Pinned.kt': 'Text(t, style = small)\n',
                                                   check.APP_KT + 'ui/CalendarParts.kt': grid})
    assert check.android_long_names_whole([]) == []
    # The name on one line ending in "…" again, the months each in the usual style, and the sweep without the largest text.
    garmin_files(tmp_path, {check.APP_KT + 'ui/Pinned.kt': 'Row {\nText(t, maxLines = 1, overflow = TextOverflow.Ellipsis)\n',
                            check.APP_KT + 'ui/CalendarParts.kt': grid.replace('softWrap = false, style = style', 'overflow = TextOverflow.Ellipsis, style = labelLarge'),
                            check.APP_TESTS + 'LayoutSweepTest.kt': 'longNameWhole(unmerged\nlistOf(1f, 1.3f)\n            problems += check(frame, unmerged, lang)'})
    bad = check.android_long_names_whole([])
    assert len(bad) == 4 and 'Pinned.kt:2' in bad[0] and '"…"' in bad[1] and 'one common style' in bad[2] and '2f' in bad[3], bad
    # The sweep's checks only for some text sizes again.
    garmin_files(tmp_path, {check.APP_TESTS + 'LayoutSweepTest.kt': 'longNameWhole(unmerged\nlistOf(1f, 1.3f, 2f)\n            if (scale < 2f) problems += check(frame, unmerged, lang)'})
    assert 'problems += check(frame, unmerged, lang)' in check.android_long_names_whole([])[-1]
    os.remove(tmp_path / (check.APP_TESTS + 'MonthGridTest.kt'))
    assert check.android_long_names_whole([])[-1] == check.APP_TESTS + 'MonthGridTest.kt is missing'


def test_a_watch_app_that_keeps_yesterday_fails(tmp_path, monkeypatch):
    assert check.wear_reads_the_day_again(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    activity = ('\nclass WearActivity : ComponentActivity() {\n'
                '    private fun readDay() {\n        day = today()\n        handler.postDelayed(atMidnight, millisToMidnight())\n    }\n\n'
                '    override fun onStart() {\n        ' + '; '.join(f'addAction({a})' for a in check.WEAR_DAY_ACTIONS) + '\n        readDay()\n    }\n\n'
                '    override fun onResume() {\n        super.onResume()\n        readDay()\n    }\n\n'
                '    override fun onStop() {\n        unregisterReceiver(clockChanged)\n        handler.removeCallbacks(atMidnight)\n    }\n}\n')
    kotlin_files(tmp_path, check.WEAR_DAY_TESTS, {check.WEAR_KT: activity})
    assert check.wear_reads_the_day_again([]) == []
    # As it was: the day read once, when the activity is made.
    garmin_files(tmp_path, {check.WEAR_KT: '\nclass WearActivity : ComponentActivity() {\n    override fun onResume() {\n        super.onResume()\n        pullPhoneState(this)\n    }\n}\n'})
    bad = check.wear_reads_the_day_again([])
    assert len(bad) == 6 and 'midnight' in bad[0] and 'onResume()' in bad[1] and 'ACTION_DATE_CHANGED' in bad[2] and 'onStop()' in bad[5], bad
    # A timer that is never stopped, and the tests gone.
    garmin_files(tmp_path, {check.WEAR_KT: activity.replace('        handler.removeCallbacks(atMidnight)\n', '')})
    os.remove(tmp_path / check.WEAR_DAY_TEST)
    bad = check.wear_reads_the_day_again([])
    assert len(bad) == 2 and 'onStop()' in bad[0] and bad[1] == check.WEAR_DAY_TEST + ' is missing', bad
    garmin_files(tmp_path, {check.WEAR_KT: 'fun WearApp() {}\n'})
    assert check.wear_reads_the_day_again([]) == [check.WEAR_KT + ': no WearActivity']


def test_androids_app_language_outside_its_version_check_fails(tmp_path, monkeypatch):
    assert check.android_language_with_system(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    language = ('object AppLanguage {\n'
                '    fun fromSystem(context: Context, store: Store = Store.get(context)) {\n        if (Build.VERSION.SDK_INT < 33) return\n        val lm = context.getSystemService(LocaleManager::class.java)\n    }\n\n'
                '    fun toSystem(context: Context, store: Store = Store.get(context)) {\n        if (Build.VERSION.SDK_INT < 33) return\n    }\n\n'
                '    fun phoneRtl(context: Context): Boolean {\n        val phone = if (Build.VERSION.SDK_INT >= 33) runCatching { context.getSystemService(LocaleManager::class.java)?.systemLocales?.get(0) }.getOrNull() else null\n        return phone != null\n    }\n\n'
                '    private fun write(lm: LocaleManager, lang: Lang) {\n    }\n}\n')
    kotlin_files(tmp_path, check.APP_LANGUAGE_WORDS, {check.APP_LANGUAGE: language})
    assert check.android_language_with_system([]) == []
    # A widget that takes the phone's direction from the app's own resources, and the phone's direction read from them on every Android.
    widgets = check.APP_KT + 'glance/Widgets.kt'
    garmin_files(tmp_path, {widgets: 'val flip = f.rtl != (ctx.resources.configuration.layoutDirection == View.LAYOUT_DIRECTION_RTL)\n',
                            check.APP_LANGUAGE: language.replace('if (Build.VERSION.SDK_INT >= 33) runCatching { context.getSystemService(LocaleManager::class.java)?.systemLocales?.get(0) }.getOrNull() else null', 'null')})
    bad = check.android_language_with_system([])
    assert len(bad) == 3 and 'phoneRtl()' in bad[0] and 'Widgets.kt: reads' in bad[1] and 'AppLanguage.phoneRtl(ctx)' in bad[2], bad
    kotlin_files(tmp_path, check.APP_LANGUAGE_WORDS, {check.APP_LANGUAGE: language})
    assert check.android_language_with_system([]) == []
    # No check of the version in one, a way round it, the system's language used elsewhere, and the setting with its own copy.
    garmin_files(tmp_path, {check.APP_LANGUAGE: language.replace('        if (Build.VERSION.SDK_INT < 33) return\n    }', '    }').replace('private fun write', 'fun write'),
                            check.APP_KT + 'ui/Settings.kt': 'getSystemService(LocaleManager::class.java).applicationLocales = list\n',
                            check.APP_KT + 'ui/Dialogs.kt': 's.updatePrefs(p.copy(lang = l))\n'})
    bad = check.android_language_with_system([])
    assert len(bad) == 4 and 'toSystem()' in bad[0] and 'write()' in bad[1] and 'Settings.kt' in bad[2] and 'withLang' in bad[3], bad
    os.remove(tmp_path / check.APP_LANGUAGE)
    assert check.android_language_with_system([])[0] == check.APP_LANGUAGE + ' is missing'


COVER_MANIFEST = ('<receiver android:name=".glance.ComingUpWidgetReceiver" android:exported="true">\n'
                  '    <meta-data android:name="android.appwidget.provider" android:resource="@xml/widget_coming" />\n</receiver>\n'
                  '<receiver android:name=".glance.CoverWidgetReceiver" android:exported="true">\n'
                  '    <meta-data android:name="android.appwidget.provider" android:resource="@xml/widget_cover" />\n'
                  '    <meta-data android:name="com.samsung.android.appwidget.provider" android:resource="@xml/samsung_cover" />\n</receiver>\n')


def test_a_cover_screen_widget_not_as_samsung_asks_fails(tmp_path, monkeypatch):
    assert check.android_cover_screen_widget(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    manifest = check.APP_MAIN + 'AndroidManifest.xml'
    released = '\n'.join(check.COVER_XML[check.RELEASED_WIDGETS]) + '\nSpot("coming", "ComingUpWidgetReceiver", 340, 170)\n'
    kotlin_files(tmp_path, check.COVER_XML, {manifest: COVER_MANIFEST, check.RELEASED_WIDGETS: released})
    assert check.android_cover_screen_widget([]) == []
    # A widget of the manifest that the released build's test never places.
    garmin_files(tmp_path, {check.RELEASED_WIDGETS: released.replace('"CoverWidgetReceiver"', '"TodayWidgetReceiver"')})
    bad = check.android_cover_screen_widget([])
    assert len(bad) == 2 and 'CoverWidgetReceiver is never placed from the released APK' in bad[0] and 'no Spot(key' in bad[1], bad
    garmin_files(tmp_path, {check.RELEASED_WIDGETS: released})
    # One receiver for both screens, whose minimum is then the outer screen's.
    samsung = '    <meta-data android:name="com.samsung.android.appwidget.provider" android:resource="@xml/samsung_cover" />\n'
    garmin_files(tmp_path, {manifest: COVER_MANIFEST.split('<receiver android:name=".glance.CoverWidgetReceiver"')[0].replace('</receiver>', samsung + '</receiver>'),
                            check.APP_MAIN + 'res/xml/widget_coming.xml': 'android:minWidth="352dp"\nandroid:minHeight="339dp"\nhome_screen|keyguard'})
    bad = check.android_cover_screen_widget([])
    assert len(bad) == 4 and 'no receiver .glance.CoverWidgetReceiver' in bad[0] and 'ComingUpWidgetReceiver is offered' in bad[1] and '250dp' in bad[2] and '110dp' in bad[3], bad
    # Without Samsung's entry, and with a tap that names no screen.
    kotlin_files(tmp_path, check.COVER_XML, {manifest: COVER_MANIFEST.replace(samsung, ''), check.RELEASED_WIDGETS: released})
    widgets = check.APP_KT + 'glance/Widgets.kt'
    garmin_files(tmp_path, {widgets: (tmp_path / widgets).read_text() + '\nprivate fun CoverUi(context: Context) {\n    clickable(actionStartActivity(openIntent(context, ACTION_TODAY)))\n}\n/** How an item is drawn'})
    bad = check.android_cover_screen_widget([])
    assert len(bad) == 2 and 'com.samsung.android.appwidget.provider with @xml/samsung_cover' in bad[0] and 'without the main screen' in bad[1], bad
    os.remove(tmp_path / (check.APP_MAIN + 'res/xml/samsung_cover.xml'))
    assert check.android_cover_screen_widget([])[-1] == check.APP_MAIN + 'res/xml/samsung_cover.xml is missing'


def test_a_watch_app_for_wear_os_3_fails(tmp_path, monkeypatch):
    assert check.wear_os_4_minimum(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    matrix = '          - { name: wear-small-round-wearos4, kind: wear, api: 33, image: \'33\' }\n          - { name: wear-large-round-wearos5, kind: wear, api: 34, image: \'34\' }\n'
    garmin_files(tmp_path, {check.WEAR_GRADLE: 'android {\n    defaultConfig {\n        minSdk = 33\n        targetSdk = 36\n    }\n}\n', check.WEAR_MATRIX: matrix,
                            'android/wear/src/main/kotlin/org/gahshomar/wear/WearApp.kt': 'if (Build.VERSION.SDK_INT >= 34) newer()\n',
                            'android/wear/src/test/kotlin/org/gahshomar/wear/WearTest.kt': '@Config(sdk = [35])\n',
                            'site/index.html': 'Today’s Persian date on a Wear OS watch\n'})
    assert check.wear_os_4_minimum([]) == []
    # As it was: Wear OS 3, with code and a test for it, a matrix that says so, and a text that names it.
    garmin_files(tmp_path, {check.WEAR_GRADLE: 'android {\n    defaultConfig {\n        minSdk = 30\n    }\n}\n',
                            check.WEAR_MATRIX: '          # Oldest supported is Wear OS 3 (API 30)\n          - { name: wear-wearos3, kind: wear, api: 30, image: \'30\' }\n',
                            'android/wear/src/main/kotlin/org/gahshomar/wear/WearApp.kt': 'if (Build.VERSION.SDK_INT >= 31) newer()\n',
                            'android/wear/src/test/kotlin/org/gahshomar/wear/WearTest.kt': '@Config(sdk = [30])\n',
                            'site/index.html': 'For Wear OS 3 and later\n'})
    bad = check.wear_os_4_minimum([])
    assert len(bad) == 8, bad
    assert 'minSdk is 30' in bad[0] and 'WearApp.kt:1' in bad[1] and 'WearTest.kt:1' in bad[2] and 'no watch with api: 33' in bad[3] and 'api: 30' in bad[4], bad
    assert bad[5].startswith('site/index.html:1') and bad[6].startswith(check.WEAR_MATRIX + ':1') and bad[7].startswith(check.WEAR_MATRIX + ':2'), bad
    os.remove(tmp_path / check.WEAR_GRADLE)
    assert check.wear_os_4_minimum([]) == [check.WEAR_GRADLE + ' is missing']


def _workflows():
    import copy
    from pathlib import Path
    import yaml
    return copy.deepcopy({p.name: yaml.safe_load(p.read_text()) for p in (Path(ROOT) / '.github/workflows').glob('*.yml')})


def test_a_windows_package_for_the_store_needs_the_widget_tests():
    """Issue #396: the Widgets board and the Command Palette test may fail without master being red."""
    assert check.windows_widgets_needed(_workflows()) == []

    def problems(change):
        workflows = _workflows()
        change(workflows)
        return check.windows_widgets_needed(workflows)

    def store(w):
        return w['windows.yml']['jobs']['store-package']
    # As it was: the job that builds gave its package the Store's name before the widgets were tested.
    def as_it_was(w):
        step = next(s for s in w['windows.yml']['jobs']['build']['steps'] if (s.get('with') or {}).get('name') == 'windows-store-unchecked')
        step['with']['name'] = 'windows-store'
    bad = problems(as_it_was)
    assert len(bad) == 1 and 'job build names a package windows-store' in bad[0], bad
    for spoil in (lambda w: store(w)['steps'][-1].pop('if'), lambda w: store(w)['steps'][-1].update({'if': 'always()'}),
                  lambda w: store(w)['steps'].pop(1), lambda w: store(w).update({'needs': ['build', 'widgets-board']})):
        bad = problems(spoil)
        assert len(bad) == 1 and 'job store-package names a package' in bad[0], bad
    bad = problems(lambda w: w['windows.yml']['jobs'].pop('store-package'))
    assert len(bad) == 1 and 'no job store-package' in bad[0], bad
    # The gate finds the two jobs by their names; they may fail; and the release asks.
    for spoil in ({'name': 'The board'}, {'if': 'false'}, {'strategy': {'matrix': {'os': [1]}}}):
        bad = problems(lambda w: w['windows-widgets.yml']['jobs']['board'].update(spoil))
        assert len(bad) == 1 and 'widgets-board / board' in bad[0], bad
    bad = problems(lambda w: w['windows-widgets.yml']['jobs']['palette'].pop('continue-on-error'))
    assert len(bad) == 1 and 'makes master red' in bad[0], bad
    bad = problems(lambda w: w['windows-release.yml']['jobs']['tested']['permissions'].pop('issues'))
    assert len(bad) == 1 and 'does not ask' in bad[0], bad


def test_the_maintainers_yes_is_for_one_commit_and_links_to_the_answer():
    here = 'https://github.com/Gahshomar/gahshomar'
    yes = {'commit': 'c' * 40, 'failed': {'Widgets board': {here + '/actions/runs/7': 'did not pass'}}, 'answer': here + '/issues/396#issuecomment-1', 'on': '2027-01-05'}

    def said(*entries):
        return check.released_anyway(json.dumps(entries))
    assert said() == [] and said(yes) == [] and said(yes, yes | {'commit': 'd' * 40}) == []
    for spoil, words in (({'commit': 'c' * 9}, 'not for one commit'), ({'commit': 'master'}, 'not for one commit'), ({'failed': {}}, 'does not name the tests'),
                         ({'failed': {'build': {here + '/actions/runs/7': 'did not pass'}}}, 'does not name the tests'), ({'failed': {'Widgets board': {}}}, 'does not name the tests'),
                         ({'failed': {'Widgets board': [here + '/actions/runs/7']}}, 'what came of it'), ({'failed': {'Widgets board': {here + '/actions/runs/7': 'whatever'}}}, 'what came of it'),
                         ({'answer': here + '/issues/396'}, 'no link'), ({'answer': ''}, 'no link'), ({'on': 'soon'}, 'no day'), ({'always': True}, 'not exactly')):
        bad = said(yes | spoil)
        assert len(bad) == 1 and words in bad[0], bad
    assert all('not for one commit' in b for b in said(yes, yes)) and said(yes, yes)
    for text in ('', '{}', '[1]', 'yes'):
        assert 'not a JSON list' in check.released_anyway(text)[0]


def test_a_job_that_releases_without_waiting_for_the_tests_fails():
    assert check.release_needs_passing_tests(check.tracked()) == []
    assert check.release_jobs_wait(_workflows()) == []
    gate = {'name': 'The tests of this app passed on master', 'env': {'GH_TOKEN': '${{ github.token }}'},
            'run': 'python3 .github/scripts/release_gate.py ios.yml'}

    def problems(change):
        workflows = _workflows()
        change(workflows)
        return check.release_jobs_wait(workflows)

    def jobs(workflows, name):
        return workflows[name]['jobs']

    # As it was before 2027-01-01: the TestFlight upload waited for nothing but the key.
    def as_it_was(w):
        del jobs(w, 'ios-release.yml')['tested']
        jobs(w, 'ios-release.yml')['key'].pop('needs')
        jobs(w, 'ios-release.yml')['release']['needs'] = 'key'
    bad = problems(as_it_was)
    assert len(bad) == 2 and 'ios-release.yml: job key can sign, upload or publish and names a secret before the gate' in bad[0], bad
    assert 'job release' in bad[1] and 'python3 .github/scripts/release_gate.py ios.yml' in bad[1], bad
    # The gate is there, and the upload runs whatever it said.
    bad = problems(lambda w: jobs(w, 'mac-release.yml')['release'].update({'if': 'always()'}))
    assert len(bad) == 1 and 'mac-release.yml: job release' in bad[0], bad
    # It asks about another app's tests, may fail, has a condition, or cannot read the runs.
    bad = problems(lambda w: jobs(w, 'mac-release.yml')['tested']['steps'][-1].update({'run': gate['run']}))
    assert len(bad) == 2 and all('macos.yml' in b for b in bad), bad  # key and release
    for spoil in ({'if': "github.ref == 'refs/heads/master'"}, {'continue-on-error': True}):
        bad = problems(lambda w: jobs(w, 'windows-release.yml')['tested']['steps'][-1].update(spoil))
        assert len(bad) == 1 and 'windows-release.yml: job store' in bad[0], bad
    bad = problems(lambda w: jobs(w, 'windows-release.yml')['tested'].pop('permissions'))
    assert len(bad) == 1 and 'job store' in bad[0], bad
    # As it was: the Garmin store package waited for the watch definitions only, and a red one did not stop it.
    def garmin_as_it_was(w):
        jobs(w, 'garmin.yml')['store'].update({'needs': ['devices', 'plan'], 'if': "${{ !cancelled() && needs.devices.result != 'failure' && needs.plan.outputs.tested == 'true' }}"})
    bad = problems(garmin_as_it_was)
    assert 'releases without waiting for tables, build, midnight, more-models, all-models' in bad[0], bad
    assert any("does not ask for needs.build.result == 'success'" in b for b in bad) and 'another result than success' in bad[-1], bad
    cond = jobs(_workflows(), 'garmin.yml')['store']['if']
    for spoiled in (cond.replace("needs.more-models.result == 'success'", "needs.more-models.result != 'failure'"),
                    cond.replace("needs.build.result == 'success'", "(needs.build.result == 'success' || needs.build.result == 'skipped')"),
                    cond.replace('!cancelled()', 'always()')):
        assert spoiled != cond
        bad = problems(lambda w: jobs(w, 'garmin.yml')['store'].update({'if': spoiled}))
        assert bad and all('garmin.yml: job store' in b for b in bad), bad
    # As it was: the Android pre-release did not wait for the films, whose checks are tests too.
    bad = problems(lambda w: jobs(w, 'android.yml')['release'].update({'needs': ['build', 'emulator', 'oldest', 'released', 'watch']}))
    assert bad == ['.github/workflows/android.yml: job release releases without waiting for flow-apks, videos (`needs`)'], bad
    bad = problems(lambda w: jobs(w, 'windows.yml')['release'].update({'needs': ['build', 'captions']}))
    assert len(bad) == 1 and 'widgets-board, cli-films' in bad[0], bad
    # Only the job that tests nothing is left out.
    assert problems(lambda w: jobs(w, 'windows.yml')['release'].update({'needs': ['build', 'widgets-board', 'cli-films', 'captions', 'store-package']})) == []
    # A new job with a secret that nobody has looked at, as a Linux store upload would be.
    def linux(w):
        jobs(w, 'linux-packages.yml')['publish'] = {'runs-on': 'ubuntu-latest', 'steps': [{'run': 'upload', 'env': {'TOKEN': '${{ secrets.FLATHUB_TOKEN }}'}}]}
    bad = problems(linux)
    assert len(bad) == 1 and 'linux-packages.yml: job publish names a secret' in bad[0] and 'NO_RELEASE' in bad[0], bad
    bad = problems(lambda w: w['web.yml'].update({'permissions': {'contents': 'write'}}))
    assert len(bad) == 1 and 'web.yml: every job may write' in bad[0], bad
    # A job that the tables name and that is gone.
    bad = problems(lambda w: jobs(w, 'garmin.yml').pop('devices'))
    assert 'qa/check.py names job devices of garmin.yml, which is not there' in bad, bad


def test_a_release_waits_for_mac_jobs_that_are_queued_again(tmp_path, monkeypatch):
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    shutil.copytree(os.path.join(ROOT, '.github'), tmp_path / '.github')
    (tmp_path / 'qa').mkdir()
    shutil.copy(os.path.join(ROOT, check.RELEASED_ANYWAY), tmp_path / check.RELEASED_ANYWAY)
    files = [os.path.relpath(os.path.join(d, f), tmp_path) for d, _, fs in os.walk(tmp_path / '.github') for f in fs]
    assert check.release_needs_passing_tests(files) == []
    requeue = tmp_path / '.github/workflows/requeue.yml'
    requeue.write_text(requeue.read_text().replace("['iOS app', 'Mac app']", "['iOS app']"))
    assert check.release_needs_passing_tests(files) == ['.github/workflows/requeue.yml does not queue the Mac jobs of macos.yml again, and a release waits for them']
    os.remove(tmp_path / check.RELEASE_GATE)
    assert check.RELEASE_GATE + ' is missing' in check.release_needs_passing_tests(files)


def test_a_licence_or_an_advisory_that_nobody_allowed_fails(tmp_path, monkeypatch):
    assert check.dependencies_checked(check.tracked()) == []
    core = open(os.path.join(ROOT, check.WORKFLOW_DIR, 'core.yml')).read()
    deny = open(os.path.join(ROOT, check.DENY_TOML)).read()
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    garmin_files(tmp_path, {check.WORKFLOW_DIR + '/core.yml': core, check.DENY_TOML: deny})
    assert check.dependencies_checked([]) == []
    # As it was before 2027-01-01: nothing read Cargo.lock for licences or security problems.
    garmin_files(tmp_path, {check.WORKFLOW_DIR + '/core.yml': core.replace('tool: cargo-deny@0.22.3', 'tool: cargo-deny').replace('      - run: cargo deny check advisories licenses sources\n', '')})
    os.remove(tmp_path / check.DENY_TOML)
    bad = check.dependencies_checked([])
    assert len(bad) == 3 and 'one named version' in bad[0] and 'does not run' in bad[1] and bad[2] == 'deny.toml is missing', bad
    # A list that lets in what an MIT program cannot pass on, or looks away.
    spoiled = (deny.replace('    "Unlicense",\n', '    "Unlicense",\n    "GPL-3.0-or-later",\n    "MPL-2.0",\n')
               .replace('{ allow = ["MPL-2.0"], crate = "uniffi_udl" },', '{ allow = ["MPL-2.0"], crate = "uniffi_udl" },\n    { allow = ["MPL-2.0", "LGPL-2.1-only"], crate = "some-crate" },')
               .replace('ignore = []', 'ignore = [\n    "RUSTSEC-2026-0001",\n    { id = "RUSTSEC-2026-0002", reason = "not now" },\n    { id = "RUSTSEC-2026-0003", reason = "only the tests use it (2027-01-01)" },\n]')
               .replace('yanked = "deny"', 'yanked = "warn"').replace('unknown-git = "deny"', 'unknown-git = "allow"'))
    assert spoiled.count('GPL') == 2 and 'RUSTSEC-2026-0003' in spoiled and 'warn' in spoiled and 'unknown-git = "allow"' in spoiled
    garmin_files(tmp_path, {check.WORKFLOW_DIR + '/core.yml': core, check.DENY_TOML: spoiled})
    bad = check.dependencies_checked([])
    assert len(bad) == 8, bad
    assert 'allows GPL-3.0-or-later' in bad[0] and 'allows LGPL-2.1-only' in bad[1] and 'MPL-2.0 is allowed for every crate' in bad[2], bad
    assert 'some-crate, which is not UniFFI' in bad[3] and 'RUSTSEC-2026-0001 has no reason' in bad[4] and 'RUSTSEC-2026-0002 has no reason' in bad[5], bad
    assert 'yanked' in bad[6] and 'elsewhere than crates.io' in bad[7], bad


def _write(root, files):
    for path, text in files.items():
        os.makedirs(os.path.dirname(root / path), exist_ok=True)
        (root / path).write_text(text, encoding='utf-8')
    return list(files)


def test_a_workflow_without_a_row_in_testing_md_fails(tmp_path, monkeypatch):
    assert check.testing_lists_every_workflow(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    _write(tmp_path, {'.github/workflows/core.yml': 'name: Rust core\n', '.github/workflows/garmin.yml': 'name: Garmin\n',
                      'TESTING.md': '| Workflow | Runs when |\n|---|---|\n| `core.yml` (Rust core) | always |\n| `garmin.yml` (Garmin) | always |\n'
                                    '| `publish.yml` (in gahshomar.github.io) | every 10 min |\n'})
    assert check.testing_lists_every_workflow([]) == []
    _write(tmp_path, {'.github/workflows/new-release.yml': 'name: New\n',
                      'TESTING.md': '| `core.yml` (Rust core) | always |\n| `old.yml` (Old) | never |\n| `core.yml` (again) | always |\n'})
    bad = check.testing_lists_every_workflow([])
    assert len(bad) == 4, bad
    assert 'two rows' in bad[0] and 'garmin.yml' in bad[1] and 'new-release.yml' in bad[2] and 'old.yml' in bad[3], bad


LANG_FILES = {'core/src/format.rs': 'pub enum Lang {\n    #[default]\n    Fa,\n    En,\n}\n',
              'web/src/i18n.ts': "export const LANGS: { code: Lang }[] = [\n  { code: 'fa', name: 'فارسی' },\n  { code: 'en', name: 'English' },\n];\n",
              'android/app/src/main/res/xml/locales_config.xml': '<locale-config xmlns:android="a">\n<locale android:name="en" />\n<locale android:name="fa" />\n</locale-config>\n',
              'ios/project.yml': '        CFBundleLocalizations: [en, fa]\n', 'ios/mac.yml': '        CFBundleLocalizations: [en, fa]\n',
              'windows/GahshomarKit/Strings.cs': 'public enum AppLang { Fa, En }\n',
              'android/app/src/main/res/values-fa/strings.xml': '<resources/>', 'android/app/src/main/res/values-night/colors.xml': '<resources/>',
              'android/app/src/main/res/values-v31/colors.xml': '<resources/>', 'ios/Gahshomar/fa.lproj/Localizable.strings': '',
              'ios/Gahshomar/en.lproj/Localizable.strings': '', 'web/src/i18n.test.ts': '',
              'site/index.html': '<p>Bug reports and code are welcome.</p> گزارش اشکال و کد شما خوشایند است.', 'README.md': 'Found a problem? Open an issue.\n'}


def test_a_third_language_or_a_call_for_translations_fails(tmp_path, monkeypatch):
    assert check.persian_and_english_only(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    files = _write(tmp_path, LANG_FILES)
    assert check.persian_and_english_only(files) == []
    files = _write(tmp_path, {**LANG_FILES,
                              'core/src/format.rs': 'pub enum Lang {\n    #[default]\n    Fa,\n    En,\n    De,\n}\n',
                              'web/src/i18n.ts': "export const LANGS: { code: Lang }[] = [\n  { code: 'fa' },\n  { code: 'en' },\n  { code: 'ar' },\n];\n",
                              'android/app/src/main/res/xml/locales_config.xml': '<locale-config>\n<locale android:name="en" />\n<locale android:name="fa" />\n<locale android:name="tr" />\n</locale-config>\n',
                              'ios/project.yml': '        CFBundleLocalizations: [en, fa, de]\n',
                              'windows/GahshomarKit/Strings.cs': 'public enum AppLang { Fa, En, Ku }\n',
                              'android/app/src/main/res/values-de/strings.xml': '<resources/>',
                              'ios/Gahshomar/ar.lproj/Localizable.strings': '', 'linux/po/de.po': '', 'kde/translations/gahshomar_de.ts': '',
                              'site/index.html': '<p>Translations, bug reports and code are welcome.</p>\n<p>ترجمه، گزارش اشکال و کد شما خوشایند است.</p>',
                              'README.md': 'Help us translate Gahshomar.\n'})
    bad = check.persian_and_english_only(files)
    assert len(bad) == 12, bad
    for word in ['core/src/format.rs', 'web/src/i18n.ts', 'locales_config.xml', 'ios/project.yml', 'Strings.cs', 'values-de', 'ar.lproj',
                 'de.po', 'gahshomar_de.ts', 'site/index.html:1', 'site/index.html:2', 'README.md:1']:
        assert any(word in b for b in bad), (word, bad)


def test_a_snap_package_fails(tmp_path, monkeypatch):
    assert check.no_snap_package(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    files = _write(tmp_path, {'web/e2e/visual.spec.ts-snapshots/a.png': '', '.github/workflows/linux.yml': 'run: cargo test # snapshots\n'})
    assert check.no_snap_package(files) == []
    files = _write(tmp_path, {'snap/snapcraft.yaml': 'name: gahshomar\n', 'linux/packaging/snapcraft.yaml': '',
                              '.github/workflows/linux-packages.yml': 'run: snapcraft upload gahshomar.snap\n'})
    bad = check.no_snap_package(files)
    assert len(bad) == 3, bad


def test_a_crate_that_could_be_published_fails(tmp_path, monkeypatch):
    assert check.crates_not_published(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    files = _write(tmp_path, {'Cargo.toml': '[workspace]\nmembers = ["core"]\n', 'core/Cargo.toml': '[package]\nname = "gahshomar-core"\npublish = false\n',
                              '.github/workflows/core.yml': 'run: cargo test\n'})
    assert check.crates_not_published(files) == []
    files = _write(tmp_path, {'core/Cargo.toml': '[package]\nname = "gahshomar-core"\n', 'mcp/Cargo.toml': '[package]\nname = "gahshomar-mcp"\npublish = ["crates-io"]\n',
                              '.github/workflows/core.yml': 'run: cargo publish -p gahshomar-core\nenv: { CARGO_REGISTRY_TOKEN: x }\n'})
    bad = check.crates_not_published(files)
    assert len(bad) == 4 and 'gahshomar-core' in bad[0] and 'gahshomar-mcp' in bad[1] and 'core.yml:1' in bad[2], bad


def test_a_page_or_build_for_bazaar_or_myket_fails(tmp_path, monkeypatch):
    assert check.no_bazaar_or_myket(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    files = _write(tmp_path, {'site/index.html': 'Join the test on Google Play. در بازار کار امروز', 'android/app/build.gradle.kts': 'flavorDimensions += "store"\n'})
    assert check.no_bazaar_or_myket(files) == []
    files = _write(tmp_path, {'site/index.html': 'Get it from Cafe Bazaar\nیا از کافه‌بازار و مایکت\n',
                              'android/app/build.gradle.kts': 'create("myket") { }\nimplementation("com.farsitel.bazaar:billing:1")\n'})
    bad = check.no_bazaar_or_myket(files)
    assert len(bad) == 4, bad


def test_an_assistant_with_one_action_more_or_less_fails(tmp_path, monkeypatch):
    assert check.assistant_actions_fixed(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    swift = ''.join(f'struct {n}: AppIntent {{\n}}\n' for n in sorted(check.SIRI_ACTIONS)) + ''.join(f'        AppShortcut(intent: {n}(), phrases: [])\n' for n in sorted(check.SIRI_ACTIONS))
    kotlin = ''.join(f'    @AppFunctionDeclaration(isDescribedByKDoc = true)\n    suspend fun {n}(): Day = a\n' for n in sorted(check.ANDROID_FUNCTIONS))
    rust = ''.join(f'    #[tool(\n        description = "x (y)",\n        annotations(read_only_hint = true)\n    )]\n    pub fn {n}(&self) {{}}\n' for n in sorted(check.MCP_TOOLS))
    _write(tmp_path, {check.SIRI_FILE: swift, check.ANDROID_FUNCTIONS_FILE: kotlin, check.MCP_FILE: rust})
    assert check.assistant_actions_fixed([]) == []
    _write(tmp_path, {check.SIRI_FILE: swift + 'struct AddEventIntent: AppIntent {\n}\n',
                      check.ANDROID_FUNCTIONS_FILE: kotlin.replace('suspend fun addYearlyEvent(', 'suspend fun removeEvent('),
                      check.MCP_FILE: rust.replace('    pub fn export_ics(&self) {}\n', '    pub fn export_ics(&self) {}\n').replace('pub fn occasions(', 'fn occasions(')})
    bad = check.assistant_actions_fixed([])
    assert len(bad) == 4, bad
    assert 'AddEventIntent' in bad[0] and 'removeEvent' in bad[1] and 'addYearlyEvent' in bad[2] and 'occasions' in bad[3], bad


def test_a_panel_with_a_fifth_form_or_a_pattern_fails(tmp_path, monkeypatch):
    assert check.linux_panel_fixed_forms(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    good = {check.PANEL_RS: 'pub enum PanelStyle {\n    /// "27 Azar 1405".\n    Date,\n    Weekday,\n    #[default]\n    Short,\n    Numeric,\n}\n',
            check.PANEL_JS: "export const PANEL_STYLES = ['date', 'weekday', 'short', 'numeric'];\n",
            'linux/cli/src/main.rs': 'Panel { format: PanelFormat, style: Option<String> }\n'}
    _write(tmp_path, good)
    assert check.linux_panel_fixed_forms([]) == []
    _write(tmp_path, {check.PANEL_RS: 'pub enum PanelStyle {\n    #[default]\n    Date,\n    Weekday,\n    Short,\n    Numeric,\n    Custom,\n}\n',
                      check.PANEL_JS: "export const PANEL_STYLES = ['date', 'weekday', 'short', 'numeric', 'custom'];\n",
                      'linux/cli/src/main.rs': '/// A pattern as strftime reads it\n#[arg(long)] pattern: Option<String>,\n'})
    bad = check.linux_panel_fixed_forms([])
    assert len(bad) == 4 and 'custom' in bad[0] and 'short form' in bad[1] and 'PANEL_STYLES' in bad[2] and 'main.rs:1' in bad[3], bad


def test_version_5s_bus_name_or_settings_coming_back_fails(tmp_path, monkeypatch):
    assert check.version_5_bus_name_gone(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    files = _write(tmp_path, {'linux/cli/src/service.rs': 'pub const NAME: &str = "org.gahshomar.Gahshomar.Service";\n',
                              'qa/decisions.yml': 'org.gahshomar.Api is dropped\n'})
    assert check.version_5_bus_name_gone(files) == []
    files = _write(tmp_path, {'linux/cli/src/service.rs': 'pub const OLD: &str = "org.gahshomar.Api";\n',
                              'linux/data/org.gahshomar.Gahshomar.gschema.xml': '<key type="s" name="persian-date-format"/>\n',
                              'linux/common/src/prefs.rs': '// read the old persian-date-format once\n'})
    bad = check.version_5_bus_name_gone(files)
    assert len(bad) == 4, bad


def test_a_privacy_page_that_leaves_an_app_out_fails(tmp_path, monkeypatch):
    assert check.privacy_covers_every_app(check.tracked()) == []
    page = check.text_of(check.PRIVACY_PAGE)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    _write(tmp_path, {check.PRIVACY_PAGE: page})
    assert check.privacy_covers_every_app([]) == []
    _write(tmp_path, {check.PRIVACY_PAGE: page.replace('Mac, Garmin, Windows and Linux apps', 'Garmin and Windows apps').replace('دستیار', 'یاور')})
    bad = check.privacy_covers_every_app([])
    assert len(bad) == 3 and '"Mac"' in bad[0] and '"Linux"' in bad[1] and 'fa part' in bad[2], bad


APP_ONCREATE = ('class GahshomarApplication : Application() {\n    override fun onCreate() {\n        super.onCreate()\n'
                '        // Before anything draws a widget.\n        runCatching { Surfaces.settleWidgetWork(this) }\n'
                '        Store.get(this).onChange { Surfaces.refresh(this) }\n    }\n}\n')


def test_a_widget_that_may_go_back_to_loading_fails(tmp_path, monkeypatch):
    assert check.android_widgets_stay_loaded(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    released = '\n'.join(check.WIDGETS_STAY[check.RELEASED_WIDGETS]) + '\n        const val STEADY = 6_000L\n'
    kotlin_files(tmp_path, check.WIDGETS_STAY, {check.APP_START: APP_ONCREATE, check.RELEASED_WIDGETS: released})
    assert check.android_widgets_stay_loaded([]) == []
    # As it was: nothing at the app's start, and a test that looks once and is content.
    garmin_files(tmp_path, {check.APP_START: APP_ONCREATE.replace('        runCatching { Surfaces.settleWidgetWork(this) }\n', ''),
                            check.RELEASED_WIDGETS: '@Test fun loadedAndWorking() = home {\n        waitFor(90_000) { views.values.all(::loaded) }\n        Thread.sleep(1500)\n'})
    bad = check.android_widgets_stay_loaded([])
    assert len(bad) == 2 + len(check.WIDGETS_STAY[check.RELEASED_WIDGETS]) and 'does not call Surfaces.settleWidgetWork' in bad[0] and 'no const val STEADY' in bad[1], bad
    # Switched on after the widgets were asked to draw, and watched for less long than they took to lose the date.
    late = APP_ONCREATE.replace('        runCatching { Surfaces.settleWidgetWork(this) }\n', '').replace('    }\n}', '        runCatching { Surfaces.settleWidgetWork(this) }\n    }\n}')
    garmin_files(tmp_path, {check.APP_START: late, check.RELEASED_WIDGETS: released.replace('6_000L', '1_500L')})
    bad = check.android_widgets_stay_loaded([])
    assert len(bad) == 2 and 'does something before' in bad[0] and '1_500 ms' in bad[1], bad
    # The losses noted and never asked for, the receiver under another name, and the app not opened before its widgets.
    surfaces = check.APP_KT + 'Surfaces.kt'
    garmin_files(tmp_path, {check.APP_START: APP_ONCREATE, check.RELEASED_WIDGETS: released.replace('+ lost }', '}'),
                            surfaces: (tmp_path / surfaces).read_text().replace('systemalarm.RescheduleReceiver', 'RescheduleReceiver'),
                            'android/scripts/released-widgets.sh': 'run loadedAndWorking new\nrun loadedAndWorking after-update\n'})
    bad = check.android_widgets_stay_loaded([])
    assert len(bad) == 3 and 'WORK_RESCHEDULE_RECEIVER' in bad[0] and '+ lost }' in bad[1] and 'open_app' in bad[2], bad
    os.remove(tmp_path / (check.APP_TESTS + 'WidgetWorkTest.kt'))
    assert check.APP_TESTS + 'WidgetWorkTest.kt is missing' in check.android_widgets_stay_loaded([])
    os.remove(tmp_path / check.APP_START)
    assert check.android_widgets_stay_loaded([])[0] == check.APP_START + ' is missing'


def test_an_android_place_that_may_stay_on_yesterday_fails(tmp_path, monkeypatch):
    assert check.android_turns_at_midnight(check.tracked()) == []
    wf = check.ANDROID_WORKFLOW
    for f in (*check.NEW_DAY, check.APP_MANIFEST, check.PHONE_MIDNIGHT, wf):
        (tmp_path / f).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(os.path.join(ROOT, f), tmp_path / f)
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    assert check.android_turns_at_midnight([]) == []

    def broken(f, old, new):
        path = tmp_path / f
        text = path.read_text(encoding='utf-8')
        assert old in text, f'{f} no longer has {old!r}: this test must follow the code'
        path.write_text(text.replace(old, new, 1), encoding='utf-8')
        said = check.android_turns_at_midnight([])
        path.write_text(text, encoding='utf-8')
        assert len(said) == 1, said
        return said[0]
    surfaces, tile = check.APP_KT + 'Surfaces.kt', check.APP_KT + 'TodayTileService.kt'
    # As it was: one alarm with an hour's room, a widget that skips the day when it was just drawn, a tile that is not asked again.
    assert 'setWindow' in broken(surfaces, 'am.setWindow(AlarmManager.RTC, at, 10 * 60_000L, alarm(0))', 'am.set(AlarmManager.RTC, at, alarm(0))')
    assert 'setAndAllowWhileIdle' in broken(surfaces, '        am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm(1))\n', '')
    assert 'readWidgetsAgain' in broken(surfaces, '        readWidgetsAgain()\n', '')
    # A start after midnight sets the alarms for the next night, and would leave the widgets on yesterday.
    assert 'turnToToday(this)' in broken(check.APP_START, ' else Surfaces.turnToToday(this)', '')
    assert 'GlanceAppWidget' in broken(check.APP_RULES, '-keep class * extends androidx.glance.appwidget.GlanceAppWidget', '')
    assert 'CoverWidget()' in broken(surfaces, 'redrawEach(ctx, CoverWidget(), CoverWidgetReceiver::class.java)', 'runCatching { CoverWidget().updateAll(ctx) }')
    assert 'delay(1000)' in broken(surfaces, '        delay(1000)\n        readWidgetsAgain()\n', '')
    assert 'redraws.intValue' in broken(check.WIDGETS_KT, '    redraws.intValue\n', '')
    assert 'not data(context)' in broken(check.WIDGETS_KT, 'val d = data(context)', 'val d = Data(context)')
    assert 'TIME_TICK' in broken(tile, 'Intent.ACTION_TIME_TICK, ', '')
    assert 'does not hear TIMEZONE_CHANGED' in broken(check.APP_MANIFEST, 'android.intent.action.TIMEZONE_CHANGED', 'android.intent.action.DATE_CHANGED')
    assert 'exact alarms' in broken(check.APP_MANIFEST, '<application', '<uses-permission android:name="android.permission.USE_EXACT_ALARM" />\n    <application')
    assert 'job released' in broken(wf, 'python3 scripts/phone-midnight.py', 'true')
    for line in ("f'cmd alarm set-timezone {zone}',\n", '    finally:\n', 'signal.SIGTERM'):
        assert 'back however it ends' in broken(check.PHONE_MIDNIGHT, line, ''), line


def test_the_phones_midnight_test_is_right_on_every_day_of_the_year():
    """scripts/phone-midnight.py went red on right widgets from two days before an occasion on, and in the
    weeks without one. Here with the texts that the places had on a device, for each day of two years."""
    spec = importlib.util.spec_from_file_location('phone_midnight', os.path.join(ROOT, 'android/scripts/phone-midnight.py'))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    core = check.text_of('core/src/occasions.rs')
    fixed = re.findall(r'en: "([^"]+)", fa: "[^"]+", rule: Rule::Fixed\((\d+), (\d+)\)', core)
    assert {(int(a), int(b)): name for name, a, b in fixed} == m.OCCASIONS
    assert set(re.findall(r'en: "([^"]+)"', core)) == {*m.OCCASIONS.values(), m.SURI}
    assert f'COMING_UP_DAYS: u32 = {m.AHEAD};' in check.text_of('core/src/events.rs')
    for year, iso in re.findall(r'on\((\d+), key\), "([\d-]+)"', core):  # the core's own dates of Chaharshanbe Suri
        day = m.dt.date.fromisoformat(iso)
        assert m.occasion(day) == m.SURI and m.persian(day).endswith(year)
        assert all(m.occasion(day + n * m.DAY) != m.SURI for n in range(-20, 21) if n)
    for y, iso in re.findall(r'\((1[34]\d\d), "(20\d\d-\d\d-\d\d)"\)', check.text_of('core/tests/golden.rs')):
        assert m.persian(m.dt.date.fromisoformat(iso)) == f'1 Farvardin {y}'

    def says(place, day, up):
        """The texts as a device had them on 29 and 30 January 2027; [up]: [(name, its day, days left)]."""
        date = f'{day:%A} {m.persian(day)}'
        long, short = ((lambda n: {0: 'Today', 1: 'Tomorrow'}.get(n, form.format(n))) for form in ('in {} days', '{}d'))
        dm = lambda d: m.persian(d).rsplit(' ', 1)[0]
        if place == 'cover':
            return ['Coming up (cover screen)', date, 'New yearly event'] + [f'{n} · {dm(d)} · {long(k)}' for n, d, k in up[:4]]
        if place == 'coming':
            return ['Coming up', date, 'Coming up', 'New yearly event'] + [f'{n} · {dm(d)} · {short(k)}' for n, d, k in up[:3]]
        if place == 'month':
            if day.day % 3 == 0 and up:  # no room for the list, as in most months of six weeks: the first one is under the date
                return ['Month', date, f'{up[0][0]}\xa0· {long(up[0][2])}', 'Persian', 'Previous month', 'Next month', 'Today', 'M', '28', '30']
            return ['Month', date, 'Previous month', 'Next month', 'Today', 'M', '28', '30'] + (['Coming up'] if up else []) + [t for n, _, k in up[:2] for t in (n, short(k))]
        return ['January', '30', f'TODAY: {day:%A %B} {day.day}, {day.year}', '31', m.persian(day)] + [
            t for n, d, k in up for t in (n, f'{d:%B} {d.day} · {d:%a} {dm(d)} · Occasion' if k else 'Occasion', long(k))] + ['Persian', 'Calendar']
    first, none = m.dt.date(2027, 1, 1), 0
    for day in (first + n * m.DAY for n in range(731)):
        up = [(m.occasion(day + n * m.DAY), day + n * m.DAY, n) for n in range(61) if m.occasion(day + n * m.DAY)]
        none += not up
        for place in ('cover', 'coming', 'month', 'app'):
            right = says(place, day, up)
            assert m.wrong(place, right, day) is None, (day, place)
            assert m.wrong(place, right, day + m.DAY), (day, place)
            if place in ('cover', 'coming'):  # R8 had made one class of three widgets: the right day, in the wrong widget
                assert m.wrong(place, [t for t in right if t != 'New yearly event'], day), (day, place)
            # The new date over a list that is still yesterday's: one day too many is left, or an event is over.
            old = says(place, day, [(n, d, k + 1) for n, d, k in up])
            assert bool(m.wrong(place, old, day)) == bool(up), (day, place)
            if up:
                assert m.wrong(place, says(place, day, up[1:]), day), (day, place)
    assert none > 60  # five weeks a year have nothing near enough


def test_an_extension_or_applet_that_needs_the_app_on_path_fails(tmp_path, monkeypatch):
    assert check.outside_parts_reach_the_app_by_dbus(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    gnome, cinnamon, plasma = list(check.OUTSIDE_PARTS)
    xml = '<method name="OpenApp">\n<method name="Settings">\n<signal name="SettingsChanged">\n'
    workflow = 'linux/tests/extension-settings.sh\nlinux/tests/cinnamon-open.sh\nlinux/tests/cinnamon.sh\nlinux/tests/gnome-shell.sh\n'
    settings = ("// prefs.json\nexport const APP_NAMES = ['org.example.App', 'org.example.App.Kde'];\nsubscribe('SettingsChanged');\nAPP_NAMES.map(name => watch(name, () => this._ask(null, true)));\n"
                "_ask(otherwise = null, start = false) {\nbus.call(NAME, 'Settings', start ? Gio.DBusCallFlags.NONE : Gio.DBusCallFlags.NO_AUTO_START);\n")
    gtk, kde = list(check.APP_BUS_NAMES)
    good = {check.GNOME_SETTINGS: settings, gtk: 'pub const APP_ID: &str = "org.example.App";\n', kde: 'static const auto kBus = QStringLiteral("org.example.App.Kde");\n',
            f'{gnome}/extension.js': "super._init(0.5, 'Gahshomar');\nthis._app?.launch_action(name, 0, -1);\nstyle_class: 'gahshomar-label'\n",
            check.CINNAMON_OPEN: "call(...SERVICE, 'OpenApp', iso);\napp.launch_action(action, context);\n",
            f'{cinnamon}/applet.js': "const APPLET_NAME = 'org.gahshomar.Gahshomar.Applet';\nOpen.launch(what, context, failed);\n",
            check.PLASMA_SERVICE: 'DBus.SessionBus.asyncCall({ service: service, member: "OpenApp", arguments: [arg] })\n',
            f'{plasma}/contents/ui/main.qml': 'onTriggered: svc.openApp("--new")\n',
            check.SERVICE_XML: xml, check.LINUX_WORKFLOW: workflow, check.KDE_WORKFLOW: 'tests/applet-open.sh\n'}
    garmin_files(tmp_path, good)
    assert check.outside_parts_reach_the_app_by_dbus([]) == []
    # As they were: the applet ran the command, the extension read the file itself, the service had no Settings.
    garmin_files(tmp_path, {f'{cinnamon}/applet.js': "Gio.Subprocess.new(['gahshomar', 'open', what], Gio.SubprocessFlags.NONE);\n",
                            f'{gnome}/extension.js': "GLib.build_filenamev([GLib.get_user_config_dir(), 'gahshomar', 'prefs.json']);\n",
                            check.GNOME_SETTINGS: "bus.call(NAME, PATH, IFACE, 'Settings', null, null, Gio.DBusCallFlags.NONE);\n",
                            check.SERVICE_XML: '<method name="OpenApp">\n', check.LINUX_WORKFLOW: 'linux/tests/cinnamon.sh\nlinux/tests/gnome-shell.sh\n'})
    os.remove(tmp_path / check.CINNAMON_OPEN)
    bad = check.outside_parts_reach_the_app_by_dbus([])
    assert len(bad) == 11, bad
    assert 'extension.js:1' in bad[0] and 'reads the settings file itself' in bad[0] and 'applet.js:1' in bad[1] and 'runs the gahshomar command' in bad[1], bad
    assert "no 'SettingsChanged'" in bad[2] and 'can start the service' in bad[3] and 'when org.example.App (' in bad[4] and 'when org.example.App.Kde (' in bad[5] and bad[6] == check.CINNAMON_OPEN + ' is missing', bad
    assert 'no <method name="Settings">' in bad[7] and 'SettingsChanged' in bad[8] and 'extension-settings.sh' in bad[9] and 'cinnamon-open.sh' in bad[10], bad
    # The service started for the settings at login too; the KDE app under another name, which the extension does not know.
    garmin_files(tmp_path, {**good, check.GNOME_SETTINGS: settings + 'this._ask(null, true);\n', kde: 'kBus = QStringLiteral("org.example.App.Qt");\n'})
    bad = check.outside_parts_reach_the_app_by_dbus([])
    assert len(bad) == 2 and 'without the app running' in bad[0] and 'when org.example.App.Qt (' in bad[1], bad
    # The Plasma widget as it was: the KDE app's command, by the data engine that runs commands.
    garmin_files(tmp_path, {**good, check.PLASMA_SERVICE: 'runner.connectSource("gahshomar-kde" + arg)\nengine: "executable"\n', check.KDE_WORKFLOW: 'tests/krunner-smoke.sh\n'})
    bad = check.outside_parts_reach_the_app_by_dbus([])
    assert len(bad) == 4 and 'Service.qml:1: the Plasma widget runs' in bad[0] and 'Service.qml:2' in bad[1] and 'no OpenApp' in bad[2] and 'applet-open.sh' in bad[3], bad
    # A command in a sentence, or the app's name in a style class, is no command run.
    assert not check.RUNS_THE_COMMAND.search("// without a `gahshomar` command on PATH") and not check.RUNS_THE_COMMAND.search("style_class: 'gahshomar-label'")
    assert check.RUNS_THE_COMMAND.search('Util.spawnCommandLine("gahshomar open --new")') and check.RUNS_THE_COMMAND.search("GLib.spawn_async(null, ['gahshomar'], null)")


def test_a_flatpak_without_krunner_search_fails(tmp_path, monkeypatch):
    assert check.flatpak_has_krunner_search(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    name = 'org.gahshomar.Gahshomar.KRunner'
    install = [f'install -Dm644 -t /app/share/krunner/dbusplugins {check.KRUNNER_PLUGIN}', f"sed 's|@BINDIR@|/app/bin|' {check.KRUNNER_SERVICE} > /app/share/dbus-1/services/{name}.service"]
    garmin_files(tmp_path, {check.KDE_FLATPAK: json.dumps({'build-commands': install}), check.FLATPAK_MANIFEST: '{"id": "org.gahshomar.Gahshomar"}',
                            check.KRUNNER_PLUGIN: f'[Desktop Entry]\nX-Plasma-DBusRunner-Service={name}\n', check.KRUNNER_SERVICE: f'[D-BUS Service]\nName={name}\n',
                            check.PACKAGES_WORKFLOW: 'run: kde/flatpak/krunner-smoke.sh\n'})
    assert check.flatpak_has_krunner_search([]) == []
    # As it was: only the program was installed; and a bus name that Flatpak would not export.
    garmin_files(tmp_path, {check.KDE_FLATPAK: '{"build-commands": ["install -Dm755 gahshomar-kde /app/bin/gahshomar-kde"]}',
                            check.KRUNNER_SERVICE: '[D-BUS Service]\nName=org.kde.Gahshomar\n', check.PACKAGES_WORKFLOW: ''})
    bad = check.flatpak_has_krunner_search([])
    assert len(bad) == 4 and 'dbusplugins' in bad[0] and 'dbus-1/services' in bad[1] and bad[2].startswith(check.KRUNNER_SERVICE) and 'krunner-smoke.sh' in bad[3], bad


def test_the_persian_name_without_its_half_space_fails(tmp_path, monkeypatch):
    assert check.persian_name_with_half_space(check.tracked()) == []
    monkeypatch.setattr(check, 'ROOT', str(tmp_path))
    right = 'گاه\u200cشمار'
    wrong = right.replace('\u200c', '')
    garmin_files(tmp_path, {'kde/metadata.json': f'{{\n"Name[fa]": "{wrong}"\n}}\n', 'site/index.html': f'<b>{right}</b>\n'})
    bad = check.persian_name_with_half_space(['kde/metadata.json', 'site/index.html'])
    assert len(bad) == 1 and bad[0].startswith('kde/metadata.json:2:'), bad
