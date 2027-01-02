#!/usr/bin/env python3
"""Checks the repository against the product decisions in qa/decisions.yml.

  python3 qa/check.py              run every automated rule on the working tree
  python3 qa/check.py RULE...      run only these rules (ids from decisions.yml)
  python3 qa/check.py --list       show every rule and how it is checked
  python3 qa/check.py --private PATH...  look for private names in these files or folders
                                   (text and pictures), e.g. a review folder with its diff.patch

Exit status 1 when a rule fails. Each failure names the file and what is wrong.
Media rules (videos, OCR of pictures) live in qa/media.py; this file runs the static ones and
calls media.py for the pictures that are kept in the repository.

Every rule in decisions.yml needs `auto` (a function here or in media.py) or `review` (a
question for the reviewer, qa/review.md); a rule with neither fails the run.
"""
import fnmatch
import hashlib
import html
import json
import os
import re
import subprocess
import sys
import urllib.parse

import yaml

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)

import icons  # noqa: E402


def tracked():
    out = subprocess.run(['git', '-C', ROOT, 'ls-files', '-z'], capture_output=True, text=True, check=True).stdout
    return [p for p in out.split('\0') if p and os.path.isfile(os.path.join(ROOT, p))]


def text_of(path, limit=4_000_000):
    full = os.path.join(ROOT, path)
    if os.path.getsize(full) > limit:
        return None
    with open(full, 'rb') as f:
        data = f.read()
    if b'\0' in data[:8192]:
        return None
    try:
        return data.decode('utf-8')
    except UnicodeDecodeError:
        return None


# ---------------------------------------------------------------------------------------
# Rules. Each returns a list of problems (strings); empty means it passes.

def icons_match_canonical(files):
    return icons.check_same(ROOT, files)


def masked_icons_full_bleed(files):
    return icons.check_full_bleed(ROOT, files)


SOLAR_HIJRI = re.compile(r'Solar[ -]Hijri', re.I)
# Text people read: UI strings, store listings, website, metadata. Code comments are not checked.
USER_TEXT = ['web/src/i18n.ts', 'web/src/tourSpec.ts', 'web/index.html', 'site/**/*.html',
             'android/core/src/main/kotlin/org/gahshomar/shared/Strings.kt', 'android/*/src/main/res/values*/strings.xml',
             'android/app/src/main/res/xml/*.xml', 'ios/**/Strings.swift', 'ios/**/*.strings', 'ios/**/*.xcstrings',
             'kde/model/src/strings.rs', 'linux/common/src/i18n.rs', 'linux/data/*.xml', 'linux/data/*.desktop',
             'windows/**/*.resw', 'windows/**/Strings*.cs', 'windows/**/Package.appxmanifest',
             'garmin/resources*/strings/*.xml', 'kde/**/*.desktop',
             'kde/**/metadata.json', 'linux/**/metadata.json', 'README.md']


def matches(path, patterns):
    return any(fnmatch.fnmatch(path, p) or fnmatch.fnmatch(path, p.replace('**/', '')) for p in patterns)


def solar_hijri_only_secondary(files):
    bad = []
    for p in files:
        if not matches(p, USER_TEXT):
            continue
        t = text_of(p) or ''
        for m in SOLAR_HIJRI.finditer(t):
            before = t[max(0, m.start() - 12):m.start()]
            line_text = t[t.rfind('\n', 0, m.start()) + 1:t.find('\n', m.end())]
            if p.endswith('/keywords.txt') or re.search(r'Keywords=|<keyword>|"keywords"', line_text):
                continue  # search keywords: every name people may type is fine
            if not re.search(r'(Persian|شمسی)\s*\($', before):
                line = t.count('\n', 0, m.start()) + 1
                bad.append(f'{p}:{line}: "Solar Hijri" used as the name; say "Persian" (or "Persian (Solar Hijri)")')
    return bad


def private_hashes():
    with open(os.path.join(HERE, 'private-words.sha256')) as f:
        return {ln.split()[0] for ln in f if ln.strip() and not ln.startswith('#')}


def word_hash(w):
    return hashlib.sha256(('gahshomar-qa:' + w.lower()).encode('utf-8')).hexdigest()


WORD = re.compile(r"[^\W\d_]+", re.U)


def private_hits(text, hashes):
    found = set()
    for w in WORD.findall(text):
        for cand in (w, w.removesuffix('s')):
            if word_hash(cand) in hashes:
                found.add(cand)
    return found


def no_private_words(files):
    hashes = private_hashes()
    bad = []
    for p in files:
        if p == 'qa/private-words.sha256':
            continue
        t = text_of(p)
        if t is None:
            continue
        for i, line in enumerate(t.splitlines(), 1):
            if private_hits(line, hashes):
                bad.append(f'{p}:{i}: a private name (see qa/private-words.sha256); use a fixture name instead')
    import media  # OCR of the pictures kept in the repository
    pics = [p for p in files if p.lower().endswith(('.png', '.webp', '.jpg', '.jpeg'))
            and not re.search(r'/fonts/|/icons/|mipmap|AppIcon|/Assets/|device-art/|launcher_icon|icon[^/]*$', p)]
    bad += media.check_pictures_private([os.path.join(ROOT, p) for p in pics], hashes)
    return bad


def manifests_mit(files):
    bad = []
    lic = os.path.join(ROOT, 'LICENSE')
    if not os.path.exists(lic) or 'MIT License' not in open(lic).read():
        bad.append('LICENSE: missing or not MIT at the top of the repository')
    for p in files:
        t = text_of(p) or ''
        if p.endswith('Cargo.toml'):
            m = re.search(r'^license\s*=\s*"([^"]+)"', t, re.M)
            if m and m.group(1) != 'MIT':
                bad.append(f'{p}: license = "{m.group(1)}", should be MIT')
        elif p.endswith('package.json') and '/tests/' not in p:
            m = re.search(r'"license"\s*:\s*"([^"]+)"', t)
            if m and m.group(1) != 'MIT':
                bad.append(f'{p}: "license": "{m.group(1)}", should be MIT')
        elif p.endswith(('.metainfo.xml', '.appdata.xml')):
            m = re.search(r'<project_license>([^<]+)<', t)
            if m and not re.fullmatch(r'MIT( AND LicenseRef-proprietary=\S+/data/icons/LICENSE)?', m.group(1).strip()):
                bad.append(f'{p}: project_license {m.group(1)}, should be MIT (and the icon\'s own licence)')
    return bad


def icon_licence(files):
    """The icon's own licence, and every place that has to point to it."""
    notice = text_of('data/icons/LICENSE') or ''
    bad = [f'data/icons/LICENSE: should say "{w}"' for w in ('All rights reserved', 'its own icon') if w not in notice]
    for p in ('README.md', 'LICENSE', 'android/fdroid/org.gahshomar.gahshomar.yml',
              'linux/data/org.gahshomar.Gahshomar.metainfo.xml', 'linux/packaging/aur/PKGBUILD'):
        if 'data/icons/LICENSE' not in (text_of(p) or ''):
            bad.append(f'{p}: should point to data/icons/LICENSE, the licence of the app icon')
    return bad


NOTIFY = [
    ('android/**/AndroidManifest.xml', r'POST_NOTIFICATIONS'),
    ('ios/**/*.swift', r'UNUserNotificationCenter|requestAuthorization\(options'),
    ('windows/**/*.cs', r'AppNotificationManager|ToastNotification'),
    ('linux/**/*.rs', r'gio::Notification|send_notification\('),
    ('kde/**/*.rs', r'KNotification|send_notification\('),
    ('kde/**/*.qml', r'KNotification|Notification\s*\{'),
]


def no_notification_permission(files):
    bad = []
    for p in files:
        for pat, rx in NOTIFY:
            if matches(p, [pat]):
                t = text_of(p) or ''
                for m in re.finditer(rx, t):
                    line = t.count('\n', 0, m.start()) + 1
                    bad.append(f'{p}:{line}: {m.group(0)}: no in-app notifications (reminders come from the .ics export)')
    return bad


COMING_CALL = re.compile(r'\b(upcoming|comingUp|ComingUp|coming_up|Upcoming)\w*\s*\(([^()]|\([^()]*\))*?\b(\d{2,3})\b')
COMING_CONST = re.compile(r'\bCOMING_?(UP_)?DAYS\b\s*(:\s*\w+\s*)?=\s*(\d+)')
CODE_EXT = ('.rs', '.kt', '.swift', '.cs', '.ts', '.tsx', '.js', '.mjs', '.qml', '.mc', '.py')


# "The next one, however far" lookups (countdowns, search) are not Coming up lists:
# (end of the file's path, text on the line that may use a longer window).
COMING_ALLOW = [
    ('wear/Glances.kt', 'val next'),
    ('GahshomarKit/Spotlight.swift', 'book.upcoming'),
    ('linux/common/src/search.rs', 'book.upcoming'),
    ('GahshomarKit/Palette.cs', 'Everything('),
]


def coming_allowed(path, line):
    return any(path.endswith(name) and part in line for name, part in COMING_ALLOW)


def is_test(path):
    return bool(re.search(r'(^|/)(tests?|e2e|androidTest|UITests|\w*Tests?)(/|$)|[._-](test|spec)\.\w+$|Tests?\.\w+$', path))


def coming_up_60_days(files):
    bad = []
    for p in files:
        if not p.endswith(CODE_EXT) or is_test(p) or p.startswith('qa/'):
            continue
        t = text_of(p) or ''
        if p.endswith('.rs') and '#[cfg(test)]' in t:
            t = t[:t.index('#[cfg(test)]')]
        for rx, group in ((COMING_CALL, 3), (COMING_CONST, 3)):
            for m in rx.finditer(t):
                n = int(m.group(group))
                if re.search(r'(count|limit|max|take|rows|shown)\w*\s*[:=]?\s*$', t[max(0, m.start(group) - 24):m.start(group)], re.I):
                    continue  # how many items, not how many days
                if n != 60 and n in range(7, 400) and not coming_allowed(p, t.splitlines()[t.count('\n', 0, m.start())]):
                    line = t.count('\n', 0, m.start()) + 1
                    bad.append(f'{p}:{line}: Coming up looks {n} days ahead; it is 60 (use the core\'s COMING_UP_DAYS)')
    return bad


def garmin_permissions(files):
    p = 'garmin/manifest.xml'
    asked = re.findall(r'<iq:uses-permission\s+id="(\w+)"', text_of(p) or '') if p in files else []
    return [f'{p}: asks for the permission {n}; the watch app needs only the date on watch faces'
            for n in asked if n not in ('Background', 'ComplicationPublisher')] + garmin_new_day()


GARMIN_SRC = 'garmin/source/'
GARMIN_NIGHT = 'garmin/tools/ci-midnight.sh'


def garmin_new_day():
    """garmin-battery, the new day: the two views and the glance look at the day only between onShow and onHide, and
    garmin.yml lives through a midnight, in a job of its own, with the step that puts the clock right."""
    bad = []
    if 't.start(look, 30 * 1000, true);' not in (text_of(GARMIN_SRC + 'Day.mc') or ''):
        bad.append(f'{GARMIN_SRC}Day.mc: does not look at the day every 30 seconds')
    for view in ('MainView', 'ConvertView', 'GlanceView'):
        text = text_of(f'{GARMIN_SRC}{view}.mc') or ''

        def fun(name):
            m = re.search(r'\n    function ' + name + r'\([^\n]*\) as \w+ \{\n(.*?)\n    \}\n', text, re.S)
            return m.group(1) if m else ''
        if 'days.start(method(:look));' not in fun('onShow') or 'newDay(Cal.today());' not in fun('look'):
            bad.append(f'{GARMIN_SRC}{view}.mc: stays on the old day when it is open over midnight')
        if 'WatchUi.requestUpdate();' not in fun('newDay'):
            bad.append(f'{GARMIN_SRC}{view}.mc: does not ask for a drawing of the new day')
        if 'days.stop();' not in fun('onHide'):
            bad.append(f'{GARMIN_SRC}{view}.mc: its timer goes on when it is not on the screen')
    # After the clock was set, only its repair, and then the upload of that night's pictures.
    wf = '.github/workflows/garmin.yml'
    steps = ((yaml.safe_load(text_of(wf) or '') or {}).get('jobs', {}).get('midnight') or {}).get('steps') or []
    night = [i for i, s in enumerate(steps) if GARMIN_NIGHT in s.get('run', '')]
    after = [(s.get('run'), s.get('if'), (s.get('with') or {}).get('name')) for s in steps[night[0] + 1:]] if night else []
    if len(night) != 1 or steps[night[0]].get('continue-on-error') \
            or after != [(f'{WEB_CLOCK} restore', 'always()', None), (None, '${{ always() }}', 'garmin-midnight')]:
        bad.append(f'{wf}: does not live through a midnight at its end, with a step after it that always puts the clock right')
    script = text_of(GARMIN_NIGHT) or ''
    guard = script.find('if [ "${GITHUB_ACTIONS:-}" != true ] || [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ]; then')
    if not 0 < guard < script.find('"$clock" set'):
        bad.append(f'{GARMIN_NIGHT}: would set the clock of a computer that is not one of GitHub\'s runners')
    return bad


def site_pictures_current(files):
    tool = os.path.join(ROOT, 'site', 'tools', 'check_sync.py')
    if not os.path.exists(tool):
        return ['site/tools/check_sync.py is missing']
    r = subprocess.run([sys.executable, tool], capture_output=True, text=True)
    if r.returncode == 0:
        # Pictures still on their way from a running app build: say so, don't fail.
        print('\n'.join(ln for ln in r.stdout.splitlines() if ln.startswith('::warning::')))
        return []
    return [f'site pictures: {ln}' for ln in (r.stdout + r.stderr).strip().splitlines()[-20:]]


def videos_have_captions(files):
    # Videos are CI artifacts and release files, not repository files: media.py checks them
    # (decisions.yml workflow, `videos` job). Nothing to look at in the tree itself.
    return []


# Week-start choices are listed in the order of the week: Saturday, Sunday, Monday.
WEEK_SRC = ['**/*.ts', '**/*.tsx', '**/*.js', '**/*.swift', '**/*.kt', '**/*.cs', '**/*.rs', '**/*.qml', '**/*.py']
WEEK_BAD = [
    (re.compile(r'(?i)saturday[^\n]{0,40}?monday[^\n]{0,40}?sunday'), 'Saturday before Monday before Sunday'),
    (re.compile(r'\[\s*6\s*,\s*1\s*,\s*0\s*\]'), '[6, 1, 0]'),
    (re.compile('[\'"]\u0634\u0646\u0628\u0647[\'"][^\n]{0,8}?[\'"]\u062f\u0648\u0634\u0646\u0628\u0647'), 'Persian Saturday, Monday'),
]


def week_start_order(files):
    bad = []
    for p in files:
        if p.startswith('qa/') or not matches(p, WEEK_SRC):
            continue
        t = text_of(p) or ''
        for rx, what in WEEK_BAD:
            for m in rx.finditer(t):
                line = t.count('\n', 0, m.start()) + 1
                bad.append(f'{p}:{line}: {what}: list week starts as Saturday, Sunday, Monday')
    return bad


# Where an app is named in full, and the names that must be there. A platform joins the list when
# it takes the full name.
FULL_EN, FULL_FA = 'Gahshomar Persian Calendar', 'گاه‌شمار، تقویم شمسی'
FULL_NAME = {
    'web/index.html': [f'<title>{FULL_FA}</title>'],
    'web/public/manifest.webmanifest': [f'"name": "{FULL_EN}"'],
    'web/src/i18n.ts': [f"full: '{FULL_EN}'", f"full: '{FULL_FA}'"],
    'site/index.html': [f'<title>{FULL_EN}</title>', f"en: '{FULL_EN}', fa: '{FULL_FA}'",
                        '.replace(T[lang].name, FULL[lang])'],  # the platform pages' titles
    'site/privacy/index.html': [f'| {FULL_EN}</title>'],
    'site/support/index.html': [f'| {FULL_EN}</title>'],
    'site/code-signing/index.html': [f'| {FULL_EN}</title>'],
    'ios/GahshomarKit/Sources/GahshomarKit/Strings.swift': [f'fullName: "{FULL_EN}"', f'fullName: "{FULL_FA}"'],
    'ios/GahshomarMac/Commands.swift': ['.applicationName: t.fullName'],
    'windows/Gahshomar/Package.appxmanifest': [f'<DisplayName>{FULL_EN}</DisplayName>'],
    'linux/data/org.gahshomar.Gahshomar.metainfo.xml': ['<name>Gahshomar Persian Calendar</name>', '<name xml:lang="fa">گاه‌شمار، تقویم شمسی</name>'],
    'linux/common/src/i18n.rs': ['app_full: "Gahshomar Persian Calendar"', 'app_full: "گاه‌شمار، تقویم شمسی"'],
    'linux/gnome-shell/gahshomar@gahshomar.org/metadata.json': ['"name": "Gahshomar Persian Calendar"'],
}


def full_app_name(files):
    return [f'{p}: should name the app in full: {want}'
            for p, wants in FULL_NAME.items() if p in files for want in wants if want not in (text_of(p) or '')]


# Folders and file names that store texts, store art and films have had, here and in the collection outside.
STORE_FOLDERS = re.compile(r'(^|/)(fastlane|app[-_ ]?store[^/]*|ios/store|(iphone|ipad|watch|mac)-[\d.]+-inch|google-play|microsoft-store|garmin-store|store-pages|store-listing|youtube|garmin/store|windows/store|flathub/(en-US|fa-IR)|screenshots-(english|persian))/', re.I)
STORE_FILES = re.compile(r'(^|/)((title|(full|short)[-_]?description|description(-(en|fa))?|tagline[^/]*|title-and-tagline|summary-(en|fa)|captions-(en|fa)'
                         r'|screenshot_captions|search_terms|[^/]*promotional[-_]text|keywords|subtitle|whats_new|release_notes|name|youtube[^/]*)\.txt'
                         r'|(en-US|fa(-IR)?)/pictures\.json|([^/]*[-_])?hero([-_]?\d+x\d+)?\.(png|jpe?g|webp)|feature[-_]?graphic[^/]*|icon-\d+\.png|brand-colours\.txt|channel-picture[^/]*|[^/]*-thumbnail\.(png|jpe?g|webp))$', re.I)
FILMS = re.compile(r'\.(mp4|m4v|mov|webm|mkv|avi)$', re.I)


def store_materials_not_on_github(files):
    """The website's own pictures (site/, web/) are no store materials; a film is one anywhere."""
    bad = []
    for p in files:
        if FILMS.search(p) or not p.startswith(('site/', 'web/')) and (STORE_FOLDERS.search(p) or STORE_FILES.search(p)):
            bad.append(f'{p}: store texts, store art and promotional videos are kept outside this repository')
    return bad


# The occasions and their dates are the core's (core/src/occasions.rs). Two surfaces cannot call
# the core and carry a copy: the Garmin app and the GNOME extension (tables written from the core by
# its generators). Each copy must say what the core says. The website's countdown asks the core
# (site_date_from_core).
OCCASIONS_RS = 'core/src/occasions.rs'
OCC_DEF = re.compile(r'Def\s*\{\s*key:\s*"([a-z-]+)",\s*en:\s*"([^"]+)",.*?rule:\s*Rule::(?:Fixed\((\d+),\s*(\d+)\)|(EveOfLastWednesday))', re.S)
# Decided dates that a wrong "correction" in the core must not move (Mehregan: 10 Mehr, 2026-12-30).
OCC_DECIDED = {'nowruz': (1, 1), 'sizdah-bedar': (1, 13), 'mehregan': (7, 10), 'yalda': (9, 30)}
GARMIN_TABLES = 'garmin/source/CoreTables.mc'
GNOME_TABLES = 'linux/gnome-shell/gahshomar@gahshomar.org/tables.js'


def core_occasions():
    """key -> (English name, month, day); month and day 0 for the one that has no fixed date."""
    return {k: (en, int(m or 0), int(d or 0)) for k, en, m, d, _ in OCC_DEF.findall(text_of(OCCASIONS_RS) or '')}


def int_list(text, name):
    m = re.search(name + r'\s*=\s*\[([^\]]*)\]', text)
    return [int(x) for x in re.findall(r'-?\d+', m.group(1))] if m else None


def occasion_dates_match_the_core(files):
    if OCCASIONS_RS not in files:
        return []
    core = core_occasions()
    bad = [f'{OCCASIONS_RS}: {k} is decided to be on {m}/{d} (month/day); the core has {core.get(k, ("", "?", "?"))[1:]}'
           for k, (m, d) in OCC_DECIDED.items() if core.get(k, ('', 0, 0))[1:] != (m, d)]
    if 'chaharshanbe-suri' not in core or core['chaharshanbe-suri'][1:] != (0, 0):
        bad.append(f'{OCCASIONS_RS}: Chaharshanbe Suri is the eve of the last Wednesday of the year, not a fixed date')
    dates = [(m, d) for _, m, d in core.values()]
    if GARMIN_TABLES in files:
        t = text_of(GARMIN_TABLES) or ''
        months, days = int_list(t, 'OCC_MONTH'), int_list(t, 'OCC_DAY')
        if months is None or days is None or list(zip(months, days)) != dates:
            bad.append(f'{GARMIN_TABLES}: the occasions\' dates are not the core\'s; write it again with '
                       '`cargo run -p gahshomar-core --example garmin_table`')
    if GNOME_TABLES in files:
        t = text_of(GNOME_TABLES) or ''
        # {"d": 10, "key": "mehregan", "m": 7}, with the keys in any order
        got = {}
        for block in re.findall(r'\{[^{}]*"key"\s*:\s*"[a-z-]+"[^{}]*\}', t):
            key = re.search(r'"key"\s*:\s*"([a-z-]+)"', block).group(1)
            m, d = re.search(r'"m"\s*:\s*(\d+)', block), re.search(r'"d"\s*:\s*(\d+)', block)
            if m and d:
                got[key] = (int(m.group(1)), int(d.group(1)))
        if got != {k: (m, d) for k, (_, m, d) in core.items()}:
            bad.append(f'{GNOME_TABLES}: the occasions\' dates are not the core\'s; write it again with '
                       '`cargo run -p gahshomar-linux --example gnome_tables`')
    return bad


# A date typed into a search or given to an assistant is read by the core (core/src/typed.rs), so the
# same text is the same day everywhere. These are the surfaces that take one, and what each must call.
TYPED_READER = 'core/src/typed.rs'
TYPED_SURFACES = {
    'linux/common/src/search.rs': 'typed::typed_day',
    'kde/model/src/search.rs': 'typed::typed_day',
    'linux/cli/src/main.rs': 'typed::read_typed_date',
    'mcp/src/server.rs': 'read_typed_date',
    'windows/GahshomarKit/Palette.cs': 'GahshomarCore.ReadTypedDate',
}
# A guess of the calendar from the year, written again outside the core: "y < 1700 ? Persian : Gregorian".
OWN_GUESS = re.compile(r'(?:<=?|>=?)\s*1[6-9]\d\d\b[^\n;]{0,40}\b(?:Persian|Gregorian|PERSIAN|GREGORIAN)\b')


def typed_dates_read_by_the_core(files):
    bad = []
    # 1799 is the year of the first Gregorian day of the range (rule dates-only-in-range).
    if TYPED_READER in files and not re.search(r'FIRST_GREGORIAN_GUESS: i32 = 1799;', text_of(TYPED_READER) or ''):
        bad.append(f'{TYPED_READER}: a typed year before 1799 is read as Persian, 1799 and later as Gregorian (FIRST_GREGORIAN_GUESS)')
    for p, call in TYPED_SURFACES.items():
        if p not in files:
            continue
        t = text_of(p) or ''
        if p.endswith('.rs') and '#[cfg(test)]' in t:
            t = t[:t.index('#[cfg(test)]')]
        if call not in t:
            bad.append(f'{p}: reads a typed date without the core\'s reader ({call})')
        for m in OWN_GUESS.finditer(t):
            line = t.count('\n', 0, m.start()) + 1
            bad.append(f'{p}:{line}: guesses the calendar from the year itself; the core\'s reader does that (core/src/typed.rs)')
    return bad


# How far the dates are known, wherever Gahshomar says it: the same four facts, and not more than is known.
DATE_CLAIMS = ['core/README.md', 'core/src/day.rs', 'mcp/README.md', 'mcp/src/server.rs']
CLAIM_FACTS = [(r'1206 to 1498', 'the years that match the Calendar Center\'s table (1206 to 1498)'),
               (r'1502\b[^\n]{0,12}\(2123\)', 'the last year set by astronomy, 1502 (2123)'),
               (r'[Pp]rojections?', 'that later years are projections'),
               (r'1304\b[^\n]{0,12}\(1925\)', 'that dates before 1304 (1925) may differ by a day from documents of the time'),
               (r'1290 to 1303', 'that 1290 to 1303 use the months of the time')]
OVERCLAIM = re.compile(r'official\s+(astronomical\s+)?calendar\s+from\s+1178\s+to\s+3000|(exact|accurate|correct)\w*\s+(from\s+1178\s+)?(up\s+)?to\s+3000', re.I)
DAY_RS = 'core/src/day.rs'
RANGE_CONSTS = [r'MIN_PERSIAN_YEAR: i32 = 1178;', r'MAX_PERSIAN_YEAR: i32 = 3000;', r'MIN_UNIX_DAYS: i32 = -62_377;', r'MAX_UNIX_DAYS: i32 = 603_459;']


def dates_claimed_as_known(files):
    bad = []
    for p in DATE_CLAIMS:
        if p not in files:
            continue
        t = re.sub(r'\s*\n\s*(//[/!]?|\\)?\s*', ' ', text_of(p) or '')  # sentences run over lines of prose, comments and strings
        bad += [f'{p}: where it says how far the dates are known, it must say {what}' for rx, what in CLAIM_FACTS if not re.search(rx, t)]
    for p in files:
        if p.startswith('qa/') or not p.endswith(('.md', '.rs', '.html', '.txt', '.ts', '.tsx', '.swift', '.kt', '.cs', '.xml', '.json', '.mc', '.js')):
            continue
        t = text_of(p)
        if t and '3000' in t:
            flat = re.sub(r'\s*\n\s*(//[/!]?|\\)?\s*', ' ', t)
            if OVERCLAIM.search(flat):
                bad.append(f'{p}: claims more than is known about the dates up to 3000; years from 1503 (2124) on are projections')
    if DAY_RS in files:
        t = text_of(DAY_RS) or ''
        bad += [f'{DAY_RS}: the range is 1 Farvardin 1178 (1799-03-21) to the last day of 3000 (3622-03-20); expected `{c}`'
                for c in RANGE_CONSTS if c not in t]
    return bad


# 1290 to 1303: one table of month lengths, the same in the core and in the two copies the
# core's generators write. A digit is a month's length less 29, twelve to a year.
OLD_MONTHS = ('123222210101' '222232110101' '222322111011' '122322111011' '123222210101' '222232110101' '222322111011'
              '122322111011' '123222210011' '222232110101' '222322111011' '122322111011' '123222201011' '123231210101')
OLD_COPIES = [('garmin/source/CoreTables.mc', r'const OLD_FIRST_YEAR = 1290;\s*const OLD_LAST_YEAR = 1303;\s*const OLD_MONTHS = "(\d+)";'),
              ('linux/gnome-shell/gahshomar@gahshomar.org/tables.js', r'"oldFirstYear": 1290,\s*"oldLastYear": 1303,\s*"oldMonths": "(\d+)"')]
DOCUMENTS = 'core/tests/data/dated_documents.txt'
# Pairs the documents file must keep, and days the golden test must name.
OLD_PAIRS = ['1921-02-21 1299-12-03 G', '1921-02-26 1299-12-08 G', 'Tue 1304-01-11 w']
OLD_GOLDEN = ['persian(1298, 8, 4).unwrap(), "1919-10-28"', 'persian(1299, 12, 3).unwrap(), "1921-02-21"', 'persian(1302, 3, 32).unwrap(), "1923-06-22"',
              'persian(1303, 12, 30).unwrap(), "1925-03-20"', 'persian(1304, 1, 11).unwrap(), "1925-03-31"', 'dated_documents.txt']
OLD_SAID = [('core/README.md', r'4 Aban 1298'), ('core/README.md', r'differs? by (one|a) day'), ('core/src/format.rs', r'may differ by a day'),
            ('mcp/src/server.rs', r'differ by a day'), ('linux/cli/src/main.rs', r'date_note')]
# Where each app shows the core's sentence with a date before 1304: the selected day's panel, and
# the assistants' answers. The watches have none (the rule's exception).
OLD_SHOWN = [('web/src/DayPanel.tsx', r'f\.note\(sel\)'), ('kde/app/qml/DayColumn.qml', r'sel\.note'), ('kde/model/src/lib.rs', r'date_note\('),
             ('linux/gtk/src/side.rs', r'date_note\(sel'), ('windows/Gahshomar/Views/CalendarPage.xaml.cs', r'f\.DateNote\(M\.Selected\)'),
             ('android/app/src/main/kotlin/org/gahshomar/app/ui/CalendarParts.kt', r'\bDateNote\(s,'), ('android/app/src/main/kotlin/org/gahshomar/app/ui/Layouts.kt', r'\bDateNote\(s,'),
             ('android/app/src/main/kotlin/org/gahshomar/app/assistant/AssistantFunctions.kt', r'f\.note\(iso\)'),
             ('ios/Gahshomar/DayList.swift', r'model\.dateNote'), ('ios/Gahshomar/TabletView.swift', r'model\.dateNote'), ('ios/GahshomarMac/DayColumn.swift', r'model\.dateNote'),
             ('ios/Gahshomar/Intents.swift', r'f\.dateNote\(day\)'), ('linux/gnome-shell/gahshomar@gahshomar.org/extension.js', r'C\.dateNote\(u, lang\)'),
             ('linux/gnome-shell/gahshomar@gahshomar.org/tables.js', r'"oldDate": "[^"]*may differ by a day')]


def months_of_1290_to_1303_one_table(files):
    bad = []
    if DAY_RS in files:
        t = text_of(DAY_RS) or ''
        m = re.search(r'FIRST_RECONSTRUCTED_YEAR: i32 = 1290;.*?LAST_RECONSTRUCTED_YEAR: i32 = 1303;.*?RECONSTRUCTED_MONTHS: \[\[u8; 12\]; 14\] = \[(.*?)\n\];', t, re.S)
        rows = re.findall(r'\[([\d, ]+)\]', m.group(1)) if m else []
        table = ''.join(str(int(n) - 29) if 29 <= int(n) <= 32 else '?' for r in rows for n in r.split(','))
        if not m:
            bad.append(f'{DAY_RS}: no table of the months of 1290 to 1303 (RECONSTRUCTED_MONTHS, FIRST_RECONSTRUCTED_YEAR 1290, LAST_RECONSTRUCTED_YEAR 1303)')
        elif table != OLD_MONTHS:
            years = [1290 + i for i in range(14) if table[12 * i:12 * i + 12] != OLD_MONTHS[12 * i:12 * i + 12]]
            bad.append(f'{DAY_RS}: the months of {", ".join(map(str, years))} are not the decided ones (rule dates-1290-1303-as-written); '
                       'a change to the table is a new decision')
    for p, rx in OLD_COPIES:
        if p in files:
            m = re.search(rx, text_of(p) or '')
            if not m or m.group(1) != OLD_MONTHS:
                bad.append(f'{p}: its months of 1290 to 1303 are not the core\'s; run the generator (core/examples/garmin_table.rs, linux/common/examples/gnome_tables.rs)')
    if DAY_RS in files and DOCUMENTS not in files:
        bad.append(f'{DOCUMENTS}: the dated documents the table is tested against are missing')
    if DOCUMENTS in files:
        t = text_of(DOCUMENTS) or ''
        bad += [f'{DOCUMENTS}: the pair "{p}" is gone' for p in OLD_PAIRS if not re.search('^' + re.escape(p) + r'\b', t, re.M)]
        if DOCUMENTS.replace('.txt', '_not_matched.txt') not in files:
            bad.append(f'{DOCUMENTS}: the list of the pairs the core does not give (dated_documents_not_matched.txt) is missing')
    golden = 'core/tests/golden.rs'
    if golden in files:
        t = text_of(golden) or ''
        bad += [f'{golden}: no longer tests `{g}`' for g in OLD_GOLDEN if g not in t]
    for p, rx in OLD_SAID:
        if p in files and not re.search(rx, re.sub(r'\s*\n\s*(//[/!]?|\\)?\s*', ' ', text_of(p) or '')):
            bad.append(f'{p}: must say that a date of 1290 to 1303 may differ by a day (expected /{rx}/)')
    for p, rx in OLD_SHOWN:
        if p in files and not re.search(rx, text_of(p) or ''):
            bad.append(f'{p}: must show the core\'s sentence with a date before 1304, that a document of the time may differ by a day (expected /{rx}/)')
    return bad


# The website's front page asks the core for the date; it works nothing out itself.
SITE_OWN_DATES = [
    (re.compile(r'\bIntl\.|toLocale\w*String|-u-ca-|ca-persian'), "asks the browser for a date or a calendar; the date comes from the core (app/site-core.js)"),
    (re.compile(r'\bOCC\b|\bocc\s*:'), 'has a list of occasions of its own; their names and dates come from the core'),
]


def site_date_from_core(files):
    bad = []
    page = text_of('site/index.html') or ''
    for rx, what in SITE_OWN_DATES:
        for m in rx.finditer(page):
            bad.append(f'site/index.html:{page.count(chr(10), 0, m.start()) + 1}: {what}')
    if 'app/site-core.js' not in page:
        bad.append('site/index.html: does not load the core (app/site-core.js)')
    # The web app's build writes that file, under that name, from src/site.ts.
    build = text_of('web/vite.config.ts') or ''
    for want in ("'site-core.js'", "'src/site.ts'"):
        if want not in build:
            bad.append(f'web/vite.config.ts: should write the front page\'s part of the core: {want}')
    if 'web/src/site.ts' not in files:
        bad.append('web/src/site.ts is missing: the front page takes its date from it')
    return bad + web_new_day()


WEB_APP = 'web/src/App.tsx'
WEB_CLOCK = 'web/e2e/real-clock.sh'


def web_new_day():
    """site-date-from-core, the new day: the web app and the front page look at the day every 30 seconds and when
    they are shown again, and web.yml ends with the test on the real clock and the step that puts the clock right."""
    bad = []
    app, page = text_of(WEB_APP) or '', text_of('site/index.html') or ''
    if 'setInterval(check, 30000)' not in app or 'setInterval(tick, 30000)' not in page:
        bad.append(f'{WEB_APP}, site/index.html: one of them does not look at the day every 30 seconds')
    if "if (document.visibilityState === 'visible') check();" not in app or "document.addEventListener('visibilitychange', shown)" not in app \
            or "\n    addEventListener('pageshow', check)" not in app:
        bad.append(f'{WEB_APP}: does not look at the day when it is shown again (visibilitychange and pageshow)')
    if "document.addEventListener('visibilitychange', () => { if (!document.hidden) tick(); })" not in page:
        bad.append('site/index.html: does not look at the day when it is shown again (visibilitychange)')
    # Nothing that needs the right time may come after the clock was set: an upload, a download, another test.
    wf = '.github/workflows/web.yml'
    steps = ((yaml.safe_load(text_of(wf) or '') or {}).get('jobs', {}).get('build') or {}).get('steps') or []
    last = [(s.get('run'), s.get('if')) for s in steps[-2:]]
    if last != [('npm run e2e:clock', None), (WEB_CLOCK + ' restore', 'always()')]:
        bad.append(f'{wf}: does not end with the test on the real clock and the step that always puts the clock right')
    script = text_of(WEB_CLOCK) or ''
    guard = script.find('if [ "${GITHUB_ACTIONS:-}" != true ] || [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ]; then')
    if not 0 < guard < script.find('sudo '):
        bad.append(f'{WEB_CLOCK}: would set the clock of a computer that is not one of GitHub\'s runners')
    return bad


# The one address that people can write to (decided 2027-01-02), and the only way it may stand on the
# page: as a link to itself, kept left to right, so that it reads rightly inside the Persian text.
SUPPORT_EMAIL = 'dingoes.host-0n@icloud.com'
SUPPORT_LINK = f'<a href="mailto:{SUPPORT_EMAIL}" dir="ltr">{SUPPORT_EMAIL}</a>'
# An email address, a mail or phone link, or a phone number (eight digits or more, with the usual signs between them).
CONTACT = re.compile(r'[\w.+-]+@[\w-]+\.[\w.-]+|mailto:|tel:|\+?[0-9۰-۹][0-9۰-۹ ().-]{6,}[0-9۰-۹]', re.I)


def support_page(files):
    p = 'site/support/index.html'
    page = text_of(p) if p in files else None
    if page is None:
        return [f'{p} is missing']
    bad = []
    # Only what a visitor reads or follows: the style sheet's code points and sizes are no phone numbers.
    body = re.sub(r'(?s)<style>.*?</style>', '', page)
    # Read as a browser does, so that an address written with &#64; or %40 is seen too.
    for m in CONTACT.finditer(urllib.parse.unquote(html.unescape(body.replace(SUPPORT_LINK, '')))):
        bad.append(f'{p}: "{m.group(0)}": the Support page gives no phone number, and no email address but SUPPORT_LINK (qa/check.py)')
    for lang in ('en', 'fa'):
        m = re.search(rf'(?s)<section lang="{lang}"[^>]*>(.*?)</section>', body)
        if not m:
            bad.append(f'{p}: no part in {"English" if lang == "en" else "Persian"} (<section lang="{lang}">)')
            continue
        for href, what in (('https://github.com/Gahshomar/gahshomar/issues', 'where a problem is reported'), ('../privacy/', 'the privacy page')):
            if f'href="{href}"' not in m.group(1):
                bad.append(f'{p}: the {"English" if lang == "en" else "Persian"} part does not link to {what} ({href})')
        # Email first: it needs no GitHub account and is not public.
        if SUPPORT_LINK not in re.split(r'(?i)github|گیت‌هاب', m.group(1))[0]:
            bad.append(f'{p}: the {"English" if lang == "en" else "Persian"} part does not name the email address (SUPPORT_LINK) before GitHub')
    if "'support'" not in (text_of('site/tools/build_site.py') or ''):
        bad.append('site/tools/build_site.py: does not copy the Support page into the built site')
    if 'href="support/"' not in (text_of('site/index.html') or ''):
        bad.append('site/index.html: the footer does not lead to the Support page')
    return bad


# "Clear All" of the pinned dates is beside their title and is no row of the list (decided 2026-12-30).
# What the code has to say for that, and what the UI tests have to look at. Whether it is so on screen
# is the tests' to see (checkClearAllBesideTitle, in ios.yml).
PINNED_ROWS = 'ios/Gahshomar/PinnedRows.swift'
PINNED_TAB = 'ios/Gahshomar/PinnedView.swift'
PINNED_BOARD = 'ios/Gahshomar/TabletView.swift'
PINNED_MAC = 'ios/GahshomarMac/PinnedTable.swift'
PINNED_TESTS = ['ios/GahshomarUITests/GahshomarUITests.swift', 'ios/GahshomarUITests/LayoutChecks.swift']
PINNED_WALKS = ['qa/howto/iphone.swift']


def clear_all_beside_title(files):
    if PINNED_TAB not in files:
        return []
    bad = []
    src = {p: text_of(p) or '' for p in [PINNED_ROWS, PINNED_TAB, PINNED_BOARD, PINNED_MAC, *PINNED_TESTS, *PINNED_WALKS] if p in files}
    if 'clearAll' in src.get(PINNED_ROWS, ''):
        bad.append(f'{PINNED_ROWS}: "Clear All" is among the rows of the pinned dates; it is beside their title (PinnedTitleBar)')
    tab = src[PINNED_TAB]
    bar = re.search(r'struct PinnedTitleBar: View \{.*?\n\}\n', tab, re.S)
    if not bar or not re.search(r'Text\(t\.pinnedTitle\).*Button\(t\.clearAll\).*accessibilityIdentifier\("clearAll"\)', bar.group(0), re.S):
        bad.append(f'{PINNED_TAB}: no PinnedTitleBar with the title of the pinned dates and, after it, the button clearAll')
    phone = re.search(r'struct PinnedView: View \{.*?\n\}\n', tab, re.S)
    if not phone or not re.search(r'PinnedTitleBar\(.*\bPinnedRows\(', phone.group(0), re.S):
        bad.append(f'{PINNED_TAB}: the iPhone\'s Pinned tab does not have PinnedTitleBar over its rows')
    if PINNED_BOARD in src and 'PinnedTitleBar(' not in src[PINNED_BOARD]:
        bad.append(f'{PINNED_BOARD}: the iPad\'s pinned dates do not have PinnedTitleBar over their rows')
    if PINNED_MAC in src and not re.search(r'Text\(t\.pinnedTitle\).*?Spacer\(\)\s*Button\(t\.clearAll\)', src[PINNED_MAC], re.S):
        bad.append(f'{PINNED_MAC}: "Clear All" is not beside the title of the Mac\'s pinned dates')
    tests = ''.join(src.get(p, '') for p in PINNED_TESTS)
    if 'func checkClearAllBesideTitle(' not in tests:
        bad.append(f'{PINNED_TESTS[1]}: no checkClearAllBesideTitle, which looks where "Clear All" is with the list at rest')
    for test, call in (('testLayouts', 'checkClearAllBesideTitle("layout-'), ('testPins', 'checkClearAllBesideTitle("pins")'),
                       ('checkPinsInALongList', 'checkClearAllBesideTitle("pins-long")')):
        body = re.search(r'\n    func ' + test + r'\(.*?\n    \}\n', tests, re.S)
        if not body or call not in body.group(0):
            bad.append(f'{test}: does not look where "Clear All" is ({call}...)')
    for p in [*PINNED_TESTS, *PINNED_WALKS]:
        for i, line in enumerate(src.get(p, '').splitlines(), 1):
            if re.search(r'scrollPins\(to: el\("clearAll"\)\)', line):
                bad.append(f'{p}:{i}: scrolls the pinned dates to reach "Clear All", which is not among them')
    return bad


LOCK_VIEWS = 'ios/GahshomarWidgets/Views/WidgetViews.swift'
LOCK_LINE = 'ios/GahshomarKit/Sources/GahshomarKit/Shared.swift'
LOCK_KIT_TESTS = 'ios/GahshomarKit/Tests/GahshomarKitTests/AppModelTests.swift'
LOCK_UI_TESTS = 'ios/GahshomarUITests/GahshomarUITests.swift'


def lock_line_between_dates(files):
    """glance-persian-only, the iPhone's line above the Lock Screen's clock: the text comes from
    LockLine.text, which gives each part its direction, its four combinations of languages are
    tested, and the UI test reads the "|" without the characters that are not drawn."""
    if LOCK_VIEWS not in files:
        return []
    bad = []
    src = {p: text_of(p) or '' for p in [LOCK_VIEWS, LOCK_LINE, LOCK_KIT_TESTS, LOCK_UI_TESTS] if p in files}
    views = src[LOCK_VIEWS]
    inline = re.search(r'case \.accessoryInline:.*?\n\s*case ', views, re.S)
    if not inline or 'LockLine.text(' not in inline.group(0):
        bad.append(f'{LOCK_VIEWS}: the line above the Lock Screen\'s clock is not made by LockLine.text')
    for i, line in enumerate(views.splitlines(), 1):
        if '"| ' in line:
            bad.append(f'{LOCK_VIEWS}:{i}: a "| " of its own: with a Persian date it ends up after both dates; LockLine.text puts it between them')
    kit = src.get(LOCK_LINE, '')
    if not re.search(r'enum LockLine \{.*?static func text\(_ date: String, rtl: Bool, systemRTL: Bool\) -> String', kit, re.S) or '"| "' not in kit:
        bad.append(f'{LOCK_LINE}: no LockLine.text(_:rtl:systemRTL:) with the "| "')
    tests = src.get(LOCK_KIT_TESTS, '')
    for rtl in ('false', 'true'):
        for system in ('false', 'true'):
            if not re.search(rf'LockLine\.text\(\w+, rtl: {rtl}, systemRTL: {system}\) == "', tests):
                bad.append(f'{LOCK_KIT_TESTS}: no test of the exact line for rtl: {rtl}, systemRTL: {system}')
    body = re.search(r'\n    func testWidgets\(.*?\n    \}\n', src.get(LOCK_UI_TESTS, ''), re.S)
    if not body or not re.search(r'XCTAssertEqual\(LockLine\.visible\(texts\[0\]\), LockLine\.visible\("\| " \+ date\)', body.group(0)):
        bad.append('testWidgets: does not compare what is read of the line (LockLine.visible) with "| " and the date')
    return bad


AGENT_REGISTRY = {'windows/Gahshomar/Package.appxmanifest': ['windows.ai.mcpServer'],
                  'site/index.html': ['agent registry', 'فهرست عامل'],
                  'mcp/README.md': []}


def windows_no_agent_registry(files):
    """The package registers no MCP server with Windows, the website does not say it does, and the
    document says how the command is added by hand."""
    bad = []
    for path, words in AGENT_REGISTRY.items():
        text = text_of(os.path.join(ROOT, path)) if os.path.exists(os.path.join(ROOT, path)) else None
        if text is None:
            bad.append(f'{path} is missing')
            continue
        bad += [f'{path}: "{w}": the agent registry is not used' for w in words if w.lower() in text.lower()]
    readme = text_of(os.path.join(ROOT, 'mcp/README.md')) if os.path.exists(os.path.join(ROOT, 'mcp/README.md')) else ''
    if '"command": "gahshomar", "args": ["mcp"]' not in readme or 'not used yet' not in readme:
        bad.append('mcp/README.md: does not say how gahshomar mcp is added by hand on Windows, or that the registry is not used yet')
    return bad


WEB_OFFLINE = {'web/package.json': ['"vite-plugin-pwa"'],
               'web/vite.config.ts': ['VitePWA(', 'skipWaiting: true', 'clientsClaim: true', 'cleanupOutdatedCaches: true', 'manifest: false'],
               'web/src/main.tsx': ["serviceWorker.register('./sw.js')"],
               'web/e2e/offline.spec.ts': ['setOffline(true)', 'controllerchange']}
# Words of a bar or a question about an update, which the app does not show.
WEB_UPDATE_WORDS = re.compile(r'update available|new version|needRefresh|به‌روزرسانی|نسخهٔ تازه', re.I)
WEB_FIXED_LABEL = re.compile(r'\b(aria-label|aria-description|aria|title|placeholder|alt)="([^"]*[A-Za-z][^"]*)"')


def web_offline_by_workbox(files):
    """The web app's worker comes from vite-plugin-pwa, takes over by itself, is registered beside
    the page, has its offline and update tests, and the app has no words about an update."""
    bad = []
    for path, words in WEB_OFFLINE.items():
        full = os.path.join(ROOT, path)
        text = text_of(full) if os.path.exists(full) else None
        if text is None:
            bad.append(f'{path} is missing')
            continue
        bad += [f'{path}: no {w}' for w in words if w not in text]
    src = os.path.join(ROOT, 'web/src')
    for name in sorted(os.listdir(src)) if os.path.isdir(src) else []:
        if name.endswith(('.ts', '.tsx')):
            m = WEB_UPDATE_WORDS.search(text_of(os.path.join(src, name)))
            if m:
                bad.append(f'web/src/{name}: "{m.group(0)}": the app shows nothing about an update')
    return bad


def web_labels_from_strings(files):
    """No aria-label, title, placeholder or alt in the web app's code is fixed text."""
    bad = []
    src = os.path.join(ROOT, 'web/src')
    for name in sorted(os.listdir(src)) if os.path.isdir(src) else []:
        if name.endswith('.tsx'):
            for n, line in enumerate(text_of(os.path.join(src, name)).splitlines(), 1):
                bad += [f'web/src/{name}:{n}: {m.group(1)}="{m.group(2)}" is fixed text, not from i18n.ts' for m in WEB_FIXED_LABEL.finditer(line)]
    return bad


WIDGET_VIEWS = 'ios/GahshomarWidgets/Views/WidgetViews.swift'
WIDGET_TIMELINE = ['DayTimeline.days()', 'entries: days.map', 'policy: .after(again)', 'let again = DayTimeline.nextReload()\n        #else\n        let again = days[1].date',
                   'ControlCenter.shared.reloadAllControls()']


def widgets_timeline_week_ahead(files):
    """The widgets' provider gives the days of DayTimeline (today and seven more), still asks for a
    new timeline at midnight (on the iPhone and iPad more often that night) and reloads the control then; the kit's default is seven days ahead."""
    bad = []
    path = os.path.join(ROOT, WIDGET_VIEWS)
    text = text_of(path) if os.path.exists(path) else ''
    body = re.search(r'struct DayProvider: TimelineProvider \{.*?\n\}\n', text, re.S)
    if not body:
        return [f'{WIDGET_VIEWS}: no DayProvider']
    bad += [f'{WIDGET_VIEWS}: DayProvider has no {w}' for w in WIDGET_TIMELINE if w not in body.group(0)]
    kit = os.path.join(ROOT, 'ios/GahshomarKit/Sources/GahshomarKit/DayTimeline.swift')
    if not os.path.exists(kit) or 'ahead: Int = 7' not in text_of(kit):
        bad.append('ios/GahshomarKit/Sources/GahshomarKit/DayTimeline.swift: days() does not look 7 days ahead by default')
    return bad


DAY_TIMELINE = 'ios/GahshomarKit/Sources/GahshomarKit/DayTimeline.swift'
IOS_APP = 'ios/Gahshomar/GahshomarApp.swift'
MIDNIGHT_TEST = 'ios/GahshomarUITests/MidnightTest.swift'
MIDNIGHT_SCRIPT = 'ios/scripts/midnight-test.sh'


def control_turns_after_midnight(files):
    """The three ways to the Control Center control's new day without a server, and the test that lives
    through a midnight, on both iOS versions, with a step after it that always runs and puts the Mac's
    clock right if the test's own end did not. The script also fails when the control had the new day only
    once Control Center was opened (what it does is tested in qa/test_qa.py)."""
    def read(path):
        return (text_of(os.path.join(ROOT, path)) or '') if os.path.exists(os.path.join(ROOT, path)) else ''
    bad = []
    m = re.search(r'reloadMinutes = \[([\d, ]+)\]', read(DAY_TIMELINE))
    minutes = [int(x) for x in m.group(1).split(',')] if m else []
    if len(minutes) < 3 or minutes[0] != 0 or any(b - a < 5 for a, b in zip(minutes, minutes[1:])):
        bad.append(f'{DAY_TIMELINE}: reloadMinutes is not the day\'s start and a few later moments, five minutes or more apart')
    app = read(IOS_APP)
    if not re.search(r'UIApplication\.significantTimeChangeNotification\)\) \{ _ in\n\s*MidnightRefresh\.reload\(\)', app):
        bad.append(f'{IOS_APP}: a new day does not reload the control while the app is open or when it comes back')
    if not re.search(r'\.backgroundTask\(\.appRefresh\(MidnightRefresh\.id\)\) \{\n\s*MidnightRefresh\.schedule\(\)\n\s*MidnightRefresh\.reload\(\)', app):
        bad.append(f'{IOS_APP}: the background refresh does not ask for the next night and reload the control')
    if 'func testMidnight()' not in read(MIDNIGHT_TEST) or 'XCTAssertTrue(left.isEmpty' not in read(MIDNIGHT_TEST):
        bad.append(f'{MIDNIGHT_TEST}: no testMidnight that fails when a surface stays on the old day')
    if 'print("MIDNIGHT: opening Control Center on ' not in read(MIDNIGHT_TEST):
        bad.append(f'{MIDNIGHT_TEST}: does not say when it opens Control Center, which {MIDNIGHT_SCRIPT} compares with')
    swift = read(MIDNIGHT_TEST)
    places = [swift.find(s) for s in ('guard closing == "closed" else {\n            XCTFail(', '// Before: each of them says the old day.',
                                      'while Date() < midnight', 'guard over == "closed" else {\n            XCTFail(', 'print("MIDNIGHT: first look on ')]
    if -1 in places or places != sorted(places) or 'TEST_RUNNER_MIDNIGHT_APP=$APP ' not in read(MIDNIGHT_SCRIPT):
        bad.append(f'{MIDNIGHT_TEST}: does not fail when the Mac still has, or has again, a process of the app')
    script = read(MIDNIGHT_SCRIPT)
    if '\ntrap restore EXIT\n' not in script.partition('sudo date "$(date -v-')[0] or 'sudo date -u' not in script or re.search(r'^[^#\n]*\bsntp\b', script, re.M):
        bad.append(f'{MIDNIGHT_SCRIPT}: does not put the Mac\'s clock right at its end, without a time server')
    if '\nsys.exit(failed)\nPY\n' not in script or not script.endswith('\nif [ "$status" = 0 ]; then status=$turned; fi\nexit "$status"\n'):
        bad.append(f'{MIDNIGHT_SCRIPT}: passes when the control turns only once Control Center is opened')
    jobs = (yaml.safe_load(read('.github/workflows/ios.yml')) or {}).get('jobs') or {}
    for job, only in (('ios', "matrix.suite == 'ui-system'"), ('newest', "matrix.system == 'only'")):
        steps = (jobs.get(job) or {}).get('steps') or []
        at = [i for i, s in enumerate(steps) if re.search(re.escape(MIDNIGHT_SCRIPT) + ' (?!restore)', str(s.get('run'))) and s.get('if') == only]
        tests = [i for i, s in enumerate(steps) if '$SYSTEM_TESTS' in str(s.get('run'))]
        if len(at) != 1 or not tests or at[0] < tests[-1]:
            bad.append(f'.github/workflows/ios.yml: job {job} does not go over midnight once, after the tests that place the control')
        elif (steps[at[0] + 1:] or [{}])[0].get('run') != MIDNIGHT_SCRIPT + ' restore' or steps[at[0] + 1].get('if') != 'always() && ' + only:
            bad.append(f'.github/workflows/ios.yml: job {job} has no step right after midnight that always runs and puts the Mac\'s clock right')
    return bad


WATCH_APP = 'ios/GahshomarWatch/WatchApp.swift'
WATCH_WIDGETS = 'ios/GahshomarWatchWidgets/Complications.swift'
WATCH_MIDNIGHT = 'ios/GahshomarWatchUITests/MidnightTest.swift'
WATCH_UI_TEST = 'ios/GahshomarWatchUITests/WatchUITests.swift'
WATCH_NEW_DAY = {
    WATCH_APP: [('.NSCalendarDayChanged', 'does not hear of a new day'), ('.NSSystemTimeZoneDidChange', 'does not hear of a new time zone'),
                ('.NSSystemClockDidChange', 'does not hear of a changed clock'), ('.onReceive(Self.notices) { _ in lookAtTheClock() }', 'does nothing when it hears of a new day'),
                ('if p == .active { lookAtTheClock() }', 'does not read the day again when it comes to the front'),
                ('TimelineView(.explicit(DayTimeline.starts()))', 'does not give the start of today and the coming midnights to watchOS (Always On)'),
                ('DayTimeline.shown(at: moment.date, ', 'does not draw the day of the moment it is drawn for'),
                ('.onChange(of: today) { _, _ in date = nil }', 'leaves the converter on the old day'),
                ('model.refreshToday()\n', 'does not read the day again'), ('WidgetCenter.shared.reloadAllTimelines()', 'does not ask the complications to reload')],
    DAY_TIMELINE: [('return [cal.startOfDay(for: now)] + days(', 'gives the watch app only midnights to come, and it shows tomorrow')],
    WATCH_UI_TEST: [('func testWatchOnTheClock()', 'no start of the watch app without the fixed day')],
    WATCH_WIDGETS: [('entries: days.map {', 'the complications do not have the days of DayTimeline'), ('.after(days[1].date)', 'the complications do not ask again at midnight')],
    WATCH_MIDNIGHT: [('func testMidnight()', 'no testMidnight'), ('after: midnight), app.state == .runningForeground {', 'an app that was put away passes for an open one'),
                     ('let waited = state == .runningBackground || state == .runningBackgroundSuspended', 'an app that was started anew passes for one in the background'),
                     ('XCTAssertNotEqual(eve, .runningForeground', 'an app still in front just before midnight passes for one in the background'),
                     ('if away && waited {', 'an app that left the front only after midnight passes for one in the background'),
                     ('XCTFail(app.state == .runningForeground ?', 'an open app on the old day does not fail'),
                     ('XCTFail("shown again after midnight', 'an old day after the background does not fail'), ('XCTFail("the time zone changed', 'an old time zone does not fail')],
}


def apple_watch_turns_at_midnight(files):
    """What turns the Apple Watch app and its complications to the new day, no timer of its own, and the test that
    lives through two midnights in job `watch` of ios.yml, last, with a step after it that puts the clock right."""
    bad = []
    for path, words in WATCH_NEW_DAY.items():
        text = read_or_none(path) or ''
        bad += [f'{path}: {wrong}' for word, wrong in words if word not in text]
    if re.search(r'\bTimer\b|\.periodic\(|\.everyMinute|Task\.sleep', read_or_none(WATCH_APP) or ''):
        bad.append(f'{WATCH_APP}: looks at the clock again and again, which costs battery')
    wf = '.github/workflows/ios.yml'
    steps = (((yaml.safe_load(read_or_none(wf) or '') or {}).get('jobs') or {}).get('ios') or {}).get('steps') or []
    at = [i for i, s in enumerate(steps) if f'{MIDNIGHT_SCRIPT} watch ' in str(s.get('run'))]
    after = steps[at[0] + 1] if len(at) == 1 and at[0] + 1 < len(steps) else {}
    if after.get('run') != f'{MIDNIGHT_SCRIPT} restore' or after.get('if') != "always() && matrix.suite == 'watch'" \
            or any('simulator.sh watch' in str(s.get('run')) or 'watch-sync-test.sh' in str(s.get('run')) for s in steps[at[0]:]):
        bad.append(f'{wf}: job watch does not go over midnight once, after its other tests, with a step right after it that always puts the clock right')
    return bad


WINDOWS_HOST = 'windows/Gahshomar/AppHost.cs'
WINDOWS_APP = 'windows/Gahshomar/App.xaml.cs'
WINDOWS_GLANCES = 'windows/Gahshomar/Glance/Glances.cs'
WINDOWS_SHELL = 'windows/Gahshomar.UITests/ShellTests.cs'
WINDOWS_TRAY = 'windows/Gahshomar/Glance/TrayIcon.cs'
WINDOWS_MIDNIGHT = 'windows/Gahshomar.UITests/MidnightTests.cs'
WINDOWS_CLOCK = '.github/scripts/windows-clock/clock.ps1'
WINDOWS_DRIVERS = {'board': 'Board.cs', 'palette': 'CommandPalette.cs'}


def windows_turns_at_midnight(files):
    """The Windows app looks at the day every 20 seconds, windows.yml must pass the test on the real clock, and a
    step that always runs puts the clock right after every test that sets it. When the app ends, the Jump List is
    saved without the day's number before the windows close, and a test looks at it after Quit and a new start."""
    bad = []
    host = read_or_none(WINDOWS_HOST) or ''
    if 'timer.Interval = TimeSpan.FromSeconds(20);' not in host or 'timer.Tick += (_, _) => { if (Model.RefreshToday()) Changed?.Invoke(); };' not in host \
            or '\n        timer.Start();' not in host:
        bad.append(f'{WINDOWS_HOST}: the running app does not look at the day every 20 seconds')
    if 'Glances.WindowShown();' not in (read_or_none(WINDOWS_APP) or ''):
        bad.append(f'{WINDOWS_APP}: a window that is opened again does not get the badge of its new taskbar button')
    app, glances, shell = (read_or_none(f) or '' for f in (WINDOWS_APP, WINDOWS_GLANCES, WINDOWS_SHELL))
    if 'Glances.End().ContinueWith(_ => Queue.TryEnqueue(Leave), TaskScheduler.Default);' not in app or len(re.findall(r'\bExit\(\);', app)) != 1 \
            or not re.search(r'void Leave\(\)\s*\{[^}]*\bWindow\?\.Close\(\);\s*Exit\(\);\s*\}', app):
        bad.append(f'{WINDOWS_APP}: ends before the Jump List is saved without the day\'s number')
    if 'SystemEvents.SessionEnded += (_, _) => End().Wait()' not in glances:
        bad.append(f'{WINDOWS_GLANCES}: the day\'s number stays in the Jump List when Windows signs out')
    if 'Task.WhenAny(last.Value, Task.Delay(Limit))' not in glances:
        bad.append(f'{WINDOWS_GLANCES}: saving the Jump List could keep the app from ending')
    if 'i.Args == GoToday ? i with { Logo = Plain } : i' not in glances or glances.count('if (ended) return;') != 2 or glances.count('await saving.WaitAsync();') != 2:
        bad.append(f'{WINDOWS_GLANCES}: does not save the plain icon last, so the day\'s number may stay in the Jump List after Quit')
    if not all(w in shell for w in ('public void JumpListAfterQuit(', 'Assert.True(after == plain, $"after Quit', 'HasDay(app, "started again after Quit")', 'Assert.True(after == plain, $"after Windows said')):
        bad.append(f'{WINDOWS_SHELL}: does not look at the Jump List after Quit, after a new start and after signing out')
    tray = read_or_none(WINDOWS_TRAY) or ''
    if not (re.search(r'if \(failed \|\| icon\.ToolTipText != tip\)\s*\{\s*icon\.TrayIcon\.TryRemove\(\);\s*icon\.ToolTipText = "";\s*\}', tray)
            and re.search(r'icon\.ForceCreate\(false\);\s*icon\.ToolTipText = tip;', tray) and tray.count('ToolTipText = ') == 2):
        bad.append(f'{WINDOWS_TRAY}: does not add the icon anew, without a tooltip, for a new day, so Windows keeps the old day in its name')
    if '.Click +=' in tray or any(f'{item}.Command = new Command(' not in tray for item in ('open', 'add', 'quit')):
        bad.append(f'{WINDOWS_TRAY}: an entry of the icon\'s menu has no Command; H.NotifyIcon never raises Click there, so Quit would do nothing')
    test = read_or_none(WINDOWS_MIDNIGHT) or ''
    if '&& OthersIn(s, day) is []' not in test or 'Where(x => x != DayWords.Persian(lang, d))' not in test:
        bad.append(f'{WINDOWS_MIDNIGHT}: another day in the name of the notification-area icon does not fail the test')
    if 'InlineData("en", false), InlineData("fa", true)' not in test or 'new App(lang, today: null,' not in test:
        bad.append(f'{WINDOWS_MIDNIGHT}: does not run on the computer\'s own clock with the window open and closed')
    if any(f'Cross("{what}", untouched, ' not in test for what in ('midnight', 'a jump of 8 hours', 'a change of the time zone')):
        bad.append(f'{WINDOWS_MIDNIGHT}: leaves out midnight, the jump of eight hours or the change of the time zone')
    if 'Must(Wait([tray], now, ' not in test or 'Must(Wait(places, now, ' not in test or 'Assert.Fail(' not in test:
        bad.append(f'{WINDOWS_MIDNIGHT}: a place still on the old day does not fail the test')
    if 'if (withBadge) Must(Wait([badge], second, ' not in test:
        bad.append(f'{WINDOWS_MIDNIGHT}: a badge that is gone when the window is opened again does not fail the test')
    script = read_or_none(WINDOWS_CLOCK) or ''
    guard = script.find("if ($env:GITHUB_ACTIONS -ne 'true' -or $env:RUNNER_ENVIRONMENT -ne 'github-hosted') {")
    if not 0 < guard < script.find('exit 2') < script.find('tzutil /s'):
        bad.append(f'{WINDOWS_CLOCK}: would set the clock of a computer that is not one of GitHub\'s runners')

    def steps(workflow, job):
        return ((yaml.safe_load(read_or_none(f'.github/workflows/{workflow}') or '') or {}).get('jobs', {}).get(job) or {}).get('steps') or []

    def put_back(step):
        return step.get('run') == WINDOWS_CLOCK + ' restore' and step.get('if') == 'always()' and not step.get('continue-on-error')
    build = steps('windows.yml', 'build')
    at = [i for i, s in enumerate(build) if '--filter-class "*.MidnightTests"' in str(s.get('run'))]
    if len(at) != 1 or build[at[0]].get('continue-on-error') or build[at[0]].get('if') or 'GAHSHOMAR_MIDNIGHT' not in (build[at[0]].get('env') or {}):
        bad.append('.github/workflows/windows.yml: job build has no required step for the new day on the real clock')
    elif not put_back((build[at[0] + 1:] or [{}])[0]):
        bad.append('.github/workflows/windows.yml: no step right after the new day that always puts the clock right')
    for job, driver in WINDOWS_DRIVERS.items():
        of = steps('windows-widgets.yml', job)
        at = [i for i, s in enumerate(of) if 'driver/WidgetsBoard.exe ' + {'board': 'run', 'palette': 'palette'}[job] in str(s.get('run'))]
        if 'OverMidnight(En, closed: false)' not in (read_or_none(f'.github/scripts/widgets-board/{driver}') or ''):
            bad.append(f'.github/scripts/widgets-board/{driver}: does not go over midnight')
        if len(at) != 1 or not put_back((of[at[0] + 1:] or [{}])[0]):
            bad.append(f'.github/workflows/windows-widgets.yml: job {job} has no step right after its test that always puts the clock right')
    return bad


def windows_needs_no_runtime(files):
    """Every Windows build of the Rust code has the C runtime inside, and both build scripts look at what they made."""
    import tomllib
    bad = []
    targets = tomllib.loads(read_or_none('.cargo/config.toml') or '').get('target', {})
    flags = targets.get('cfg(all(windows, target_env = "msvc"))', {}).get('rustflags', [])
    if 'target-feature=+crt-static' not in flags:
        bad.append('.cargo/config.toml: a Windows build does not put the C runtime in, so it needs VCRUNTIME140.dll')
    for f in ('windows/scripts/build-core.sh', 'windows/scripts/package.sh'):
        if not re.search(r'(?m)^ *python (windows/)?scripts/needs_no_runtime\.py "', read_or_none(f) or ''):
            bad.append(f'{f}: does not check that what it built needs no Visual C++ runtime')
    for f in ('windows/scripts/build-core.sh', 'windows/scripts/package.sh', '.github/workflows/windows.yml', '.github/workflows/windows-release.yml'):
        text = re.sub(r'(?m)#.*$', '', read_or_none(f) or '')
        if 'RUSTFLAGS' in text:
            bad.append(f'{f}: sets RUSTFLAGS, which replaces the flags of .cargo/config.toml')
    return bad


MAC_APP = 'ios/GahshomarMac/GahshomarMacApp.swift'
MAC_MIDNIGHT = 'ios/GahshomarMacUITests/MidnightTest.swift'
MAC_NEW_DAY = {
    MAC_APP: [('nc.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { _ in Task { @MainActor in self.refresh() } }', 'does not hear of a new day'),
              ('for name in [NSNotification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange] {', 'does not hear of a new time zone or a changed clock'),
              ('{ @MainActor in self.refresh(widgets: true) }', 'leaves the desktop widgets in the old time zone'),
              ('NSWorkspace.didWakeNotification', 'does not read the day again on waking'),
              ('Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in Task { @MainActor in self.refresh() } }', 'does not look at the clock every minute'),
              ('        m.refreshToday()\n        DockTile.update(m)\n', 'does not read the day again and draw it in the Dock'),
              ('guard widgets || m.today != widgetsDay else { return }', 'does not ask the desktop widgets to reload on a new day'),
              ('category: "midnight").notice("app \\(m.today, privacy: .public)")\n        WidgetCenter.shared.reloadAllTimelines()', 'does not ask the desktop widgets to reload')],
    MAC_MIDNIGHT: [('func testMidnight()', 'no testMidnight'), ('passMidnight("clock-1"', 'no midnight with the window open'), ('passMidnight("clock-2"', 'no midnight with the window closed'),
                   ('say("MIDNIGHT asks for zone")', 'no other time zone'),
                   ('else { XCTFail(late) }', 'a place on the old day does not fail'), ('XCTAssertTrue(hasTodaysMark(iso)', 'a month that marks the old day does not fail')],
}


def mac_turns_at_midnight(files):
    """What turns the Mac app to the new day and its desktop widgets with it, and the test that lives through two
    midnights in job `ui` of macos.yml, after its other tests, with a step after it that puts the clock right."""
    bad = []
    for path, words in MAC_NEW_DAY.items():
        text = read_or_none(path) or ''
        bad += [f'{path}: {wrong}' for word, wrong in words if word not in text]
    if '-GahshomarToday' in (read_or_none(MAC_MIDNIGHT) or ''):
        bad.append(f'{MAC_MIDNIGHT}: the app has a fixed day, so the clock does not count')
    wf = '.github/workflows/macos.yml'
    steps = (((yaml.safe_load(read_or_none(wf) or '') or {}).get('jobs') or {}).get('mac') or {}).get('steps') or []
    runs = [str(s.get('run')) for s in steps]
    at = [i for i, r in enumerate(runs) if f'{MIDNIGHT_SCRIPT} mac ' in r]
    after = steps[at[0] + 1] if len(at) == 1 and at[0] + 1 < len(steps) else {}
    if after.get('run') != f'{MIDNIGHT_SCRIPT} restore' or after.get('if') != "always() && matrix.suite == 'ui'" \
            or any('xcodebuild test' in r for r in runs[at[0]:]):
        bad.append(f'{wf}: job ui does not go over midnight once, after its other tests, with a step right after it that always puts the clock right')
    # The clock is on the tests' day by then: without the real time, "right" would be that day.
    day = next((r for r in runs if 'sudo date ' in r), '')
    if not 0 <= day.find('> "$RUNNER_TEMP/gahshomar-real-time"') < day.find('sudo date '):
        bad.append(f'{wf}: does not keep the real time before it sets the Mac\'s clock')
    return bad


LINUX_CLOCK = 'linux/common/src/clock.rs'
KDE_CLOCK = 'kde/app/src/bridge.rs'
LINUX_NEW_DAY = 'linux/tests/new-day.py'
LINUX_NEW_DAY_HOST = 'linux/tests/new-day.sh'
GNOME_EXTENSION = 'linux/gnome-shell/gahshomar@gahshomar.org/extension.js'
# The places each workflow's job `new-day` has to look at.
LINUX_PLACES = {'linux.yml': 'service signal search panel tray gtk gnome-shell stopped', 'kde.yml': 'service kde plasma stopped'}


def linux_turns_at_midnight(files):
    """The Linux apps never take the time zone from jiff's memory nor, in a Flatpak, from their start; an open menu of
    the GNOME extension follows today; and the job `new-day` of linux.yml and kde.yml passes the test on the real
    clock, with a step right after it that always puts the clock right."""
    bad = []
    clock = read_or_none(LINUX_CLOCK) or ''
    if 'reset_system_time_zone_cache();\n    jiff::ZonedDateTime::now()' not in clock or clock.count('ZonedDateTime::now()') != 1:
        bad.append(f'{LINUX_CLOCK}: reads the time without clearing jiff\'s memory of the time zone first')
    bad += [f'{f}: in a Flatpak it keeps the time zone it was started with' for f in (LINUX_CLOCK, KDE_CLOCK)
            if not re.search(r'read_to_string\((root\.join\()?"/?run/host/monitor/timezone"\)', read_or_none(f) or '')]
    bad += [f'{f}: reads the date past {LINUX_CLOCK}' for f in files
            if f.startswith('linux/') and f.endswith('.rs') and f != LINUX_CLOCK and re.search(r'\bjiff::|\bZonedDateTime\b', read_or_none(f) or '')]
    menu = read_or_none(GNOME_EXTENSION) or ''
    if 'if (this._sel === old) {\n            this._sel = t;' not in menu or "['EventsChanged', 'DayChanged'].map(" not in menu:
        bad.append(f'{GNOME_EXTENSION}: a menu left open stays on the old day')
    test = read_or_none(LINUX_NEW_DAY) or ''
    if any(what not in test for what in ("phase('midnight', ", "phase('eight hours on at once', ", "phase(f'time zone {HOME_ZONE} to {AWAY}', ", "phase(f'time zone {AWAY} to {HOME_ZONE}', ")):
        bad.append(f'{LINUX_NEW_DAY}: leaves out midnight, the eight hours or the change of the time zone')
    if any(not re.search(r'say\(f.*: ' + word + r'.*, bad=True\)', test) for word in ('STALE', 'NOT CHECKED: {error}')) or 'sys.exit(1 if failed else 0)' not in test:
        bad.append(f'{LINUX_NEW_DAY}: a place on the old day, or one that could not be looked at, does not fail the test')
    host = read_or_none(LINUX_NEW_DAY_HOST) or ''
    if '/web/e2e/real-clock.sh\n' not in host or re.search(r'\bdate -|timedatectl', host):
        bad.append(f'{LINUX_NEW_DAY_HOST}: sets the clock itself, past {WEB_CLOCK}, which refuses anywhere but on GitHub\'s runners')
    for workflow, places in LINUX_PLACES.items():
        wf = f'.github/workflows/{workflow}'
        job = (yaml.safe_load(read_or_none(wf) or '') or {}).get('jobs', {}).get('new-day') or {}
        steps = job.get('steps') or []
        at = [i for i, s in enumerate(steps) if LINUX_NEW_DAY_HOST + ' ' in str(s.get('run'))]
        if job.get('if') or job.get('continue-on-error') or len(at) != 1 or steps[at[0]].get('if') or steps[at[0]].get('continue-on-error') \
                or not str(steps[at[0]].get('run')).strip().endswith(f'{LINUX_NEW_DAY} /out /src/new-day-apps {places}'):
            bad.append(f'{wf}: no required job new-day that looks at {places}')
        elif [(s.get('run'), s.get('if')) for s in steps[at[0] + 1:at[0] + 2]] != [(WEB_CLOCK + ' restore', 'always()')]:
            bad.append(f'{wf}: no step right after the new day that always puts the clock right')
    return bad


GARMIN_MANIFEST = 'garmin/manifest.xml'
GARMIN_PRODUCT = re.compile(r'<iq:product id="([^"]+)"')
# The website says the number three times in each language (the card, the page's lede and its button).
SITE_WATCH_COUNT = {'English': (re.compile(r'([0-9۰-۹]+) Garmin watches'), '0123456789'),
                    'Persian': (re.compile(r'([0-9۰-۹]+) مدل ساعت گارمین'), '۰۱۲۳۴۵۶۷۸۹')}


def read_or_none(path):
    return text_of(path) if os.path.exists(os.path.join(ROOT, path)) else None


def site_garmin_watch_count(files):
    """The number of Garmin watches on the website is one number in all its places, in Latin digits
    in English and Persian digits in Persian, and never more than the manifest has products. It may
    be less: the website counts the watches of the package that is public in the store."""
    manifest, page = read_or_none(GARMIN_MANIFEST), read_or_none('site/index.html')
    if manifest is None or page is None:
        return [f'{p} is missing' for p, t in ((GARMIN_MANIFEST, manifest), ('site/index.html', page)) if t is None]
    n = len(GARMIN_PRODUCT.findall(manifest))
    bad = []
    said = set()
    for language, (rx, digits) in SITE_WATCH_COUNT.items():
        found = rx.findall(page)
        if len(found) != 3:
            bad.append(f'site/index.html: the number of Garmin watches stands {len(found)} times in {language}, not 3')
        for f in found:
            if any(d not in digits for d in f):
                bad.append(f'site/index.html: "{f}" Garmin watches in {language} is not in {language} digits')
                continue
            value = int(''.join(str(digits.index(d)) for d in f))
            said.add(value)
            if value > n:
                bad.append(f'site/index.html: "{f}" Garmin watches in {language}; {GARMIN_MANIFEST} has only {n}')
    if len(said) > 1:
        bad.append(f'site/index.html: the number of Garmin watches is not the same everywhere: {sorted(said)}')
    return bad


GARMIN_ENGLISH = {'garmin/monkey.jungle': r'^base\.excludeAnnotations *= *(?=[^\n]*\bdefaultFa\b)(?![^\n]*\bdefaultEn\b)',
                  'garmin/source/Store.mc': r'\(:defaultEn\)\s*function defaultLang\(\) as String \{\s*return "en";\s*\}'}


def garmin_starts_in_english(files):
    """The watch app's only language for Garmin is English, and the build that ships is the one
    whose first language is English."""
    bad = []
    manifest = read_or_none(GARMIN_MANIFEST)
    if manifest is None:
        bad.append(f'{GARMIN_MANIFEST} is missing')
    elif re.findall(r'<iq:language>\s*(\w+)\s*</iq:language>', manifest) != ['eng']:
        bad.append(f'{GARMIN_MANIFEST}: its languages are not just eng; Garmin has no Persian, and Persian is chosen in the app')
    for path, rx in GARMIN_ENGLISH.items():
        text = read_or_none(path)
        if text is None:
            bad.append(f'{path} is missing')
        elif not re.search(rx, text, re.M):
            bad.append(f'{path}: the app that ships does not start in English (defaultFa left out of the build, defaultLang "en")')
    return bad


GARMIN_WATCH_GATES = {'.github/workflows/garmin.yml': ['python3 garmin/tools/check-devices.py',
                                                        '! git diff --quiet "$BEFORE" HEAD -- garmin/manifest.xml; then all=true',
                                                        "devices=$(grep -oP 'product id=\"\\K[^\"]+' garmin/manifest.xml",
                                                        "comm -23 - <(grep -v '^#' garmin/tested-watches.txt | sort)",
                                                        "needs.plan.outputs.tested == 'true'"],
                      'garmin/tools/check-devices.py': ['GLANCE_BYTES = 65536', 'elif shape != "round":', 'elif glance[0] < GLANCE_BYTES:']}


def garmin_watches_checked_in_ci(files):
    """The manifest asks for Connect IQ 4.2 or newer and has no Instinct 3 Solar; CI still asks
    Garmin's device files about every watch and runs every watch when the list changes."""
    bad = []
    manifest = read_or_none(GARMIN_MANIFEST)
    if manifest is None:
        bad.append(f'{GARMIN_MANIFEST} is missing')
    else:
        api = re.search(r'minApiLevel="(\d+)\.(\d+)', manifest)
        if not api or (int(api.group(1)), int(api.group(2))) < (4, 2):
            bad.append(f'{GARMIN_MANIFEST}: minApiLevel is not 4.2 or newer')
        bad += [f'{GARMIN_MANIFEST}: {d}: Instinct 3 Solar is left out (a sub-window, 32 KB for glances)'
                for d in GARMIN_PRODUCT.findall(manifest) if d.startswith('instinct3solar')]
    for path, words in GARMIN_WATCH_GATES.items():
        text = read_or_none(path)
        if text is None:
            bad.append(f'{path} is missing')
            continue
        bad += [f'{path}: no {w}' for w in words if w not in text]
    return bad


APP_KT = 'android/app/src/main/kotlin/org/gahshomar/app/'
APP_TESTS = 'android/app/src/test/kotlin/org/gahshomar/app/'
WEAR_KT = 'android/wear/src/main/kotlin/org/gahshomar/wear/WearApp.kt'
WEAR_DAY_TEST = 'android/wear/src/test/kotlin/org/gahshomar/wear/DayChangeTest.kt'


def has_words(table):
    """The problems of a table of path -> words that the file must have."""
    bad = []
    for path, words in table.items():
        text = read_or_none(path)
        if text is None:
            bad.append(f'{path} is missing')
            continue
        bad += [f'{path}: no {w}' for w in words if w not in text]
    return bad


# The sweep runs all its checks at every text size: the line that calls them has no condition before it.
LONG_NAME_TESTS = {APP_TESTS + 'LayoutSweepTest.kt': ['longNameWhole(unmerged', 'listOf(1f, 1.3f, 2f)', '\n            problems += check(frame, unmerged, lang)'],
                   APP_TESTS + 'PinnedTabTest.kt': ['aLongEventNameShowsWholeFa', 'aLongEventNameShowsWholeEn'],
                   APP_TESTS + 'MonthGridTest.kt': ['check(Lang.FA, 2f)', 'check(Lang.EN, 2f)']}


def android_long_names_whole(files):
    """The Pinned tab shortens no text with "…"; the grid of months draws its names with one
    style and no "…"; the sweep and the grid's test look at a long name and at the largest text."""
    bad = []
    pinned = read_or_none(APP_KT + 'ui/Pinned.kt')
    if pinned is None:
        bad.append(f'{APP_KT}ui/Pinned.kt is missing')
    else:
        bad += [f'{APP_KT}ui/Pinned.kt:{n}: shortens a text; names and dates on the Pinned tab wrap'
                for n, line in enumerate(pinned.splitlines(), 1) if 'TextOverflow.' in line]
    parts = read_or_none(APP_KT + 'ui/CalendarParts.kt') or ''
    grid = re.search(r'\nfun MonthGrid12\(.*?\n\}\n', parts, re.S)
    if not grid:
        bad.append(f'{APP_KT}ui/CalendarParts.kt: no MonthGrid12')
    else:
        if 'Ellipsis' in grid.group(0):
            bad.append(f'{APP_KT}ui/CalendarParts.kt: MonthGrid12 shortens a month name with "…"')
        if not re.search(r'Text\(\s*names\[m - 1\], maxLines = 1, softWrap = false, style = style,', grid.group(0)):
            bad.append(f'{APP_KT}ui/CalendarParts.kt: MonthGrid12 does not draw every name on one line with the one common style')
    return bad + has_words(LONG_NAME_TESTS)


WEAR_DAY_ACTIONS = ['Intent.ACTION_DATE_CHANGED', 'Intent.ACTION_TIME_CHANGED', 'Intent.ACTION_TIMEZONE_CHANGED']
WEAR_DAY_TESTS = {WEAR_DAY_TEST: ['fun openOverMidnightEn()', 'fun openOverMidnightFa()', 'fun stoppedOverMidnightEn()',
                                  'fun stoppedOverMidnightFa()', 'fun theSystemSaysTheDayChanged()', 'fun nothingRunsWhileStopped()']}


def wear_reads_the_day_again(files):
    """The watch's activity reads the day on resume, at midnight and on a changed clock, stops
    both when it leaves the screen, and has its tests."""
    text = read_or_none(WEAR_KT)
    body = re.search(r'\nclass WearActivity\b.*?\n\}\n', text or '', re.S)
    if not body:
        return [f'{WEAR_KT}: no WearActivity']
    bad = []

    def fun(name):
        m = re.search(r'\n    (?:override |private )?fun ' + name + r'\(\) \{\n(.*?)\n    \}\n', body.group(0), re.S)
        return m.group(1) if m else ''
    read = fun('readDay')
    if 'day = today()' not in read or 'postDelayed(atMidnight, millisToMidnight())' not in read:
        bad.append(f'{WEAR_KT}: readDay() does not read today() and wait for the next midnight')
    if 'readDay()' not in fun('onResume'):
        bad.append(f'{WEAR_KT}: onResume() does not read the day again')
    start = fun('onStart')
    bad += [f'{WEAR_KT}: onStart() does not listen for {a}' for a in WEAR_DAY_ACTIONS if a not in start]
    stop = fun('onStop')
    if 'unregisterReceiver(clockChanged)' not in stop or 'removeCallbacks(atMidnight)' not in stop:
        bad.append(f'{WEAR_KT}: onStop() leaves the receiver or the midnight timer running')
    return bad + has_words(WEAR_DAY_TESTS)


APP_LANGUAGE = APP_KT + 'AppLanguage.kt'
APP_LANGUAGE_WORDS = {APP_KT + 'GahshomarApplication.kt': ['AppLanguage.toSystem(this)', 'AppLanguage.fromSystem(this)', 'override fun onConfigurationChanged('],
                      APP_KT + 'MainActivity.kt': ['AppLanguage.fromSystem(base)', 'state.reloadPrefs()', 'override fun onConfigurationChanged(', 'AppLanguage.fromSystem(this)'],
                      APP_KT + 'ui/Dialogs.kt': ['s.updatePrefs(p.withLang(l))'],
                      'android/core/src/main/kotlin/org/gahshomar/shared/Store.kt': ['fun Prefs.withLang(lang: Lang)'],
                      'android/app/src/main/AndroidManifest.xml': ['android:localeConfig="@xml/locales_config"', '|locale|layoutDirection"'],
                      'android/app/src/main/res/xml/locales_config.xml': ['android:name="en"', 'android:name="fa"'],
                      # The launcher lays widgets out in the phone's language, not in the app's own.
                      APP_KT + 'glance/Widgets.kt': ['val flip = f.rtl != AppLanguage.phoneRtl(ctx)'],
                      APP_TESTS + 'WidgetScreenshots.kt': ['class WidgetsInTheAppsLanguage', 'fun persianOnAnEnglishPhone()', 'fun englishOnAPersianPhone()'],
                      APP_TESTS + 'AppLanguageTest.kt': ['fun aChoiceInTheSystemIsTakenOverLikeOneInTheApp()', 'fun aChangeInTheAppReachesTheSystem()',
                                                         'fun systemDefaultKeepsTheChoiceAndShowsIt()', '@Config(sdk = [31])',
                                                         'fun androidLeavesTheWindowOpenForALanguage()', 'fun theAppsOwnLanguageComingBackChangesNothing()']}


def android_language_with_system(files):
    """Android's per-app language is read and written in AppLanguage alone, behind a check of
    the Android version; the app, its window and the setting go through it; it has its tests.
    Widgets take the phone's reading direction from there too: the app's own resources are in
    the app's language."""
    bad = []
    text = read_or_none(APP_LANGUAGE)
    if text is None:
        bad.append(f'{APP_LANGUAGE} is missing')
    else:
        for name in ('fromSystem', 'toSystem'):
            if not re.search(r'fun ' + name + r'\([^\n]*\) \{\n\s*if \(Build\.VERSION\.SDK_INT < 33\) return\n', text):
                bad.append(f'{APP_LANGUAGE}: {name}() does not leave at once below Android 13')
        if not re.search(r'fun phoneRtl\([^\n]*\): Boolean \{\n\s*val phone = if \(Build\.VERSION\.SDK_INT >= 33\) [^\n]*\.systemLocales\b[^\n]* else null\n', text):
            bad.append(f'{APP_LANGUAGE}: phoneRtl() does not ask Android 13 and later for the phone\'s own languages')
        for name in re.findall(r'\n    fun (\w+)\(', text):
            if name not in ('fromSystem', 'toSystem', 'phoneRtl'):
                bad.append(f'{APP_LANGUAGE}: {name}() is open to callers without the check of the Android version')
    top = os.path.join(ROOT, 'android/app/src/main')
    for folder, _, names in sorted(os.walk(top)):
        for name in sorted(names):
            path = os.path.relpath(os.path.join(folder, name), ROOT)
            if name.endswith('.kt') and path != APP_LANGUAGE and re.search(r'\bLocaleManager\b|applicationLocales', text_of(path) or ''):
                bad.append(f'{path}: uses Android\'s per-app language itself; AppLanguage does that, behind its check of the version')
            if '/glance/' in path and re.search(r'configuration\s*\.\s*(layoutDirection|locales?\b|getLayoutDirection)', text_of(path) or ''):
                bad.append(f'{path}: reads the phone\'s direction or language from the app\'s own resources, which are in the app\'s language; AppLanguage.phoneRtl() tells it')
    return bad + has_words(APP_LANGUAGE_WORDS)


APP_MAIN = 'android/app/src/main/'
RELEASED_WIDGETS = 'android/homescreen/src/androidTest/kotlin/org/gahshomar/homescreen/ReleasedWidgetsTest.kt'
COVER_XML = {APP_MAIN + 'res/xml/widget_cover.xml': ['android:minWidth="352dp"', 'android:minHeight="339dp"', 'android:widgetCategory="keyguard"'],
             APP_MAIN + 'res/xml/samsung_cover.xml': ['<samsung-appwidget-provider display="sub_screen"'],
             # The home screen's widget keeps its own minimum.
             APP_MAIN + 'res/xml/widget_coming.xml': ['android:minWidth="250dp"', 'android:minHeight="110dp"', 'home_screen'],
             APP_KT + 'glance/Widgets.kt': ['class CoverWidgetReceiver', 'ActivityOptions.makeBasic().setLaunchDisplayId(Display.DEFAULT_DISPLAY)',
                                            'if (size.height < COVER_HEIGHT.dp) ComingUpUi(context, options) else CoverDate(context, options)'],
             APP_TESTS + 'WidgetScreenshots.kt': ['class CoverWidgetTest', 'fun offeredToTheCoverScreenOnly()', 'fun layoutsEn()', 'fun layoutsEnDark()',
                                                  'fun layoutsFa()', 'fun layoutsFaDark()', 'A Gregorian date in $name', 'it.second == android.view.Display.DEFAULT_DISPLAY',
                                                  'class NothingComingUpTest', 'the full stop is not at the left end of the Persian sentence'],
             # Rule released-build-is-tested: CI's `released` job puts it on a screen from the minified APK, in both languages.
             RELEASED_WIDGETS: ['Spot(key, "CoverWidgetReceiver", 361, 399)', '@Test fun cover() = cover("cover", ', '@Test fun coverInPersian() = cover("cover-fa", '],
             'android/scripts/released-widgets.sh': ['run cover cover\n', 'run coverInPersian cover-fa\n', 'run cover after-update-cover']}


def android_cover_screen_widget(files):
    """The manifest offers a widget of its own to a Flip's outer screen, as Samsung's guide asks
    (a second meta-data entry, display "sub_screen", for the lock screen, from 352 x 339 dp), and
    not the home screen's; its taps name the main screen; low, it is the 4 x 2 layout; it has its tests,
    and like every widget of the manifest it is placed from the released build."""
    bad = []
    manifest = read_or_none(APP_MAIN + 'AndroidManifest.xml') or ''
    receivers = {m.group(1): m.group(0) for m in re.finditer(r'<receiver android:name="\.glance\.(\w+)".*?</receiver>', manifest, re.S)}
    cover = receivers.get('CoverWidgetReceiver')
    if cover is None:
        bad.append(f'{APP_MAIN}AndroidManifest.xml: no receiver .glance.CoverWidgetReceiver')
    else:
        for name, xml in (('android.appwidget.provider', 'widget_cover'), ('com.samsung.android.appwidget.provider', 'samsung_cover')):
            if f'<meta-data android:name="{name}" android:resource="@xml/{xml}" />' not in cover:
                bad.append(f'{APP_MAIN}AndroidManifest.xml: CoverWidgetReceiver has no meta-data {name} with @xml/{xml}')
    for name, text in receivers.items():
        if name != 'CoverWidgetReceiver' and 'com.samsung.android.appwidget.provider' in text:
            bad.append(f'{APP_MAIN}AndroidManifest.xml: {name} is offered to the outer screen; only the cover widget is')
    released = read_or_none(RELEASED_WIDGETS) or ''
    bad += [f'{RELEASED_WIDGETS}: {name} is never placed from the released APK (rule released-build-is-tested)' for name in receivers if f'"{name}"' not in released]
    # Every tap of the cover widget goes through open(), with the main screen's options.
    widgets = read_or_none(APP_KT + 'glance/Widgets.kt') or ''
    part = re.search(r'\nprivate fun CoverUi\(.*?\n/\*\* How an item is drawn', widgets, re.S)
    if part and 'actionStartActivity(' in part.group(0):
        bad.append(f'{APP_KT}glance/Widgets.kt: the cover widget starts the app without the main screen\'s options')
    return bad + has_words(COVER_XML)


APP_START = APP_KT + 'GahshomarApplication.kt'
WIDGET_STEADY_MS = 3000  # a new installation's first widgets lost the date within 3 s
WIDGETS_STAY = {APP_KT + 'Surfaces.kt': ['fun settleWidgetWork(context: Context)',
                                         'const val WORK_RESCHEDULE_RECEIVER = "androidx.work.impl.background.systemalarm.RescheduleReceiver"',
                                         'ComponentName(context, WORK_RESCHEDULE_RECEIVER)',
                                         'pm.setComponentEnabledSetting(receiver, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)'],
                APP_TESTS + 'WidgetWorkTest.kt': ['fun theReceiverIsWorkManagersAndOffUntilSwitchedOn()', 'fun theAppsStartSwitchesItOn()'],
                # Every widget the test places is one that notes a lost date, and what it notes fails the test.
                RELEASED_WIDGETS: ['private inner class Watched(context: Context) : AppWidgetHostView(context)', 'if (before && !loaded(this)) {',
                                   '): AppWidgetHostView = Watched(context)', 'Thread.sleep(STEADY)', '+ lost }',
                                   '@Test fun loadedAndWorking() = home {\n        loadedForGood(', '\n        loadedForGood(90_000) { said(cover).any { it in plus } }'],
                'android/scripts/released-widgets.sh': ['open_app\nrun loadedAndWorking new\n', 'run loadedAndWorking after-update\n']}


def android_widgets_stay_loaded(files):
    """The app switches WorkManager's reschedule receiver on as the first thing of its start, so
    that placing the first widget changes nothing in the package (Android puts every widget's
    first layout back when it does); and the released build's test watches its widgets after they
    showed today's date, long enough, and fails when one loses it."""
    bad = []
    start = read_or_none(APP_START)
    if start is None:
        bad.append(f'{APP_START} is missing')
    else:
        body = re.search(r'override fun onCreate\(\) \{\n(.*?)\n    \}', start, re.S)
        lines = [line.strip() for line in (body.group(1) if body else '').split('\n') if line.strip() and not line.strip().startswith('//')]
        if 'runCatching { Surfaces.settleWidgetWork(this) }' not in lines:
            bad.append(f'{APP_START}: onCreate() does not call Surfaces.settleWidgetWork(this), in runCatching')
        elif lines[:2] != ['super.onCreate()', 'runCatching { Surfaces.settleWidgetWork(this) }']:
            bad.append(f'{APP_START}: onCreate() does something before Surfaces.settleWidgetWork(this); a widget may be drawn by then')
    released = read_or_none(RELEASED_WIDGETS) or ''
    steady = re.search(r'const val STEADY = ([\d_]+)L', released)
    if not steady:
        bad.append(f'{RELEASED_WIDGETS}: no const val STEADY, the time the widgets are watched')
    elif int(steady.group(1).replace('_', '')) < WIDGET_STEADY_MS:
        bad.append(f'{RELEASED_WIDGETS}: the widgets are watched for {steady.group(1)} ms, under {WIDGET_STEADY_MS}: they lost the date up to 3 s after they were placed')
    return bad + has_words(WIDGETS_STAY)


APP_MANIFEST = 'android/app/src/main/AndroidManifest.xml'
ANDROID_WORKFLOW = '.github/workflows/android.yml'
PHONE_MIDNIGHT = 'android/scripts/phone-midnight.py'
WIDGETS_KT = APP_KT + 'glance/Widgets.kt'
APP_RULES = 'android/app/proguard-rules.pro'
NEW_DAY = {
    APP_KT + 'Surfaces.kt': ['am.setWindow(AlarmManager.RTC, at, 10 * 60_000L, alarm(0))', 'am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, alarm(1))',
                             '        readWidgetsAgain()\n        redrawEach(ctx, TodayWidget(), TodayWidgetReceiver::class.java)',
                             '        redrawEach(ctx, CoverWidget(), CoverWidgetReceiver::class.java)\n', 'getAppWidgetIds(ComponentName(ctx, receiver))',
                             '        delay(1000)\n        readWidgetsAgain()\n',
                             'Surfaces.scheduleMidnight(context)\n', 'if (intent.action == null) Surfaces.turnToToday(context)', 'else Surfaces.refresh(context)'],
    APP_START: ['Surfaces.scheduleMidnight(this)\n        if (Surfaces.drawnDay(this) == null) Surfaces.keepDrawnDay(this, today()) else Surfaces.turnToToday(this)'],
    APP_RULES: ['-keep class * extends androidx.glance.appwidget.GlanceAppWidget'],
    WIDGETS_KT: ['    redraws.intValue\n    return Data(context)\n'],
    APP_KT + 'TodayTileService.kt': ['Intent.ACTION_TIME_TICK', 'clock?.let(::unregisterReceiver)'],
    APP_TESTS + 'NewDayTest.kt': ['fun twoAlarmsForTheNextMidnight', 'fun aStartAfterMidnightDrawsTheDay', 'fun aWidgetJustDrawnTurnsToo', 'fun theTileTurnsWhileThePanelIsOpen'],
    RELEASED_WIDGETS: ['@Test fun watchTheDay()'],
}
NEW_DAY_ACTIONS = ['TIME_SET', 'TIMEZONE_CHANGED', 'BOOT_COMPLETED']


def android_turns_at_midnight(files):
    """The two alarms, neither exact; every widget reads the day through data(), which a running
    composition follows; the tile follows an open panel; and the released job lives through midnights."""
    bad = has_words(NEW_DAY)
    direct = len(re.findall(r'(?<!class )\bData\(context\)', read_or_none(WIDGETS_KT) or ''))
    if direct > 1:
        bad.append(f'{WIDGETS_KT}: a widget reads Data(context) itself, not data(context): drawn a moment before midnight it stays on yesterday')
    manifest = read_or_none(APP_MANIFEST) or ''
    receiver = re.search(r'<receiver android:name="\.DayChangeReceiver".*?</receiver>', manifest, re.S)
    bad += [f'{APP_MANIFEST}: DayChangeReceiver does not hear {a}' for a in NEW_DAY_ACTIONS if f'android.intent.action.{a}"' not in (receiver.group(0) if receiver else '')]
    if re.search(r'permission\.(SCHEDULE|USE)_EXACT_ALARM', manifest):
        bad.append(f'{APP_MANIFEST}: asks for the permission for exact alarms')
    jobs = (yaml.safe_load(read_or_none(ANDROID_WORKFLOW) or '') or {}).get('jobs') or {}
    scripts = [str((s.get('with') or {}).get('script')) for s in (jobs.get('released') or {}).get('steps') or []]
    if not any('scripts/released-widgets.sh' in s.partition('python3 scripts/phone-midnight.py ../out/gahshomar-android.apk')[0] and 'phone-midnight.py' in s for s in scripts):
        bad.append(f'{ANDROID_WORKFLOW}: job released does not go over midnight with the released APK after the widgets\' own test')
    script = read_or_none(PHONE_MIDNIGHT) or ''
    _, ends, last = script.rpartition('\n    finally:\n')
    if not ends or 'set-timezone {zone}' not in last or 'set-time {int(time.time())' not in last or 'signal.SIGTERM' not in script:
        bad.append(f'{PHONE_MIDNIGHT}: does not put the clock and the time zone back however it ends')
    return bad


WEAR_GRADLE = 'android/wear/build.gradle.kts'
WEAR_MIN = 33  # Wear OS 4
WEAR_MATRIX = '.github/workflows/devices.yml'
WEAR_TEXTS = ['README.md', 'TESTING.md', 'android/README.md', 'site/index.html', 'site/privacy/index.html', WEAR_MATRIX, '.github/workflows/android.yml']


def wear_os_4_minimum(files):
    """The watch app's minimum is Wear OS 4 (API 33); no code of it asks for an older Android; the
    device matrix runs a watch of that version and none older; and no text names Wear OS 3."""
    bad = []
    gradle = read_or_none(WEAR_GRADLE)
    if gradle is None:
        return [f'{WEAR_GRADLE} is missing']
    found = re.findall(r'\bminSdk\s*=\s*(\d+)', gradle)
    if found != [str(WEAR_MIN)]:
        bad.append(f'{WEAR_GRADLE}: minSdk is {", ".join(found) or "not set"}, not {WEAR_MIN} (Wear OS 4)')
    top = os.path.join(ROOT, 'android/wear/src')
    for folder, _, names in sorted(os.walk(top)):
        for name in sorted(names):
            path = os.path.relpath(os.path.join(folder, name), ROOT)
            for n, line in enumerate((text_of(path) or '').splitlines(), 1):
                asked = [int(v) for v in re.findall(r'SDK_INT\s*[<>]=?\s*(\d+)', line) + re.findall(r'@RequiresApi\((?:api\s*=\s*)?(\d+)\)', line)]
                if any(v <= WEAR_MIN for v in asked):
                    bad.append(f'{path}:{n}: asks whether Android is {min(asked)}, which it always is: the watch app\'s minimum is {WEAR_MIN}')
                tested = [int(v) for group in re.findall(r'@Config\([^)]*sdk = \[([\d, ]+)\]', line) for v in group.split(',')]
                if any(v < WEAR_MIN for v in tested):
                    bad.append(f'{path}:{n}: a test on Android {min(tested)}, older than the watch app\'s minimum ({WEAR_MIN})')
    matrix = read_or_none(WEAR_MATRIX) or ''
    apis = [int(a) for a in re.findall(r'kind: wear, api: (\d+)', matrix)]
    if WEAR_MIN not in apis:
        bad.append(f'{WEAR_MATRIX}: no watch with api: {WEAR_MIN}, so the minimum is never run')
    bad += [f'{WEAR_MATRIX}: a watch with api: {a}, older than the minimum' for a in apis if a < WEAR_MIN]
    for path in WEAR_TEXTS:
        for n, line in enumerate((read_or_none(path) or '').splitlines(), 1):
            if re.search(r'Wear\s?OS\s?[123۱۲۳]\b|wearos[-_ ]?[123]\b', line, re.I):
                bad.append(f'{path}:{n}: names a Wear OS older than 4, the oldest the watch app runs on')
    return bad


# The parts a desktop installs outside the app, which may be a Flatpak: its command is not on PATH
# and its files are under ~/.var/app.
PLASMA_APPLET = 'kde/plasmoid/org.gahshomar.gahshomar.applet'
OUTSIDE_PARTS = {'linux/gnome-shell/gahshomar@gahshomar.org': 'the GNOME extension',
                 'linux/cinnamon/gahshomar@gahshomar.org': 'the Cinnamon applet',
                 PLASMA_APPLET: 'the Plasma widget'}
# The last two: the Plasma widget's command, and the data engine that runs commands for it.
RUNS_THE_COMMAND = re.compile(r"""\[\s*['"`]gahshomar['"`]\s*[,\]]|['"`]gahshomar (?:open|service|panel|applet)\b|['"`]gahshomar-kde\b|engine:\s*['"]executable['"]""")
PLASMA_SERVICE = PLASMA_APPLET + '/contents/ui/Service.qml'
KDE_WORKFLOW = '.github/workflows/kde.yml'
GNOME_SETTINGS = 'linux/gnome-shell/gahshomar@gahshomar.org/settings.js'
CINNAMON_OPEN = 'linux/cinnamon/gahshomar@gahshomar.org/open.js'
# Where the GTK app and the KDE app say the name they own on the session bus (a Flatpak's is the same).
APP_BUS_NAMES = {'linux/gtk/src/main.rs': re.compile(r'APP_ID: &str = "([^"]+)"'),
                 'kde/app/src/start.cpp': re.compile(r'kBus = QStringLiteral\("([^"]+)"\)')}
SERVICE_XML = 'linux/dbus/org.gahshomar.Gahshomar.Service1.xml'
LINUX_WORKFLOW = '.github/workflows/linux.yml'


def outside_parts_reach_the_app_by_dbus(files):
    """The GNOME extension, the Cinnamon applet and the Plasma widget never run the app's command; the extension
    reads the settings file only in settings.js, which asks the service (Settings, SettingsChanged)
    and starts it only when the GTK or the KDE app's own name comes on the bus; the applet opens the app through OpenApp and the launcher's actions, the
    widget through OpenApp; the service publishes them; and CI runs the tests with the app as a Flatpak has it."""
    bad = []
    for folder, what in OUTSIDE_PARTS.items():
        top = os.path.join(ROOT, folder)
        if not os.path.isdir(top):
            bad.append(f'{folder} is missing')
            continue
        for path in sorted(os.path.relpath(os.path.join(d, name), ROOT) for d, _, names in os.walk(top) for name in names):
            if not path.endswith(('.js', '.qml')):
                continue
            for n, line in enumerate((text_of(path) or '').splitlines(), 1):
                if RUNS_THE_COMMAND.search(line) and not line.lstrip().startswith('//'):
                    bad.append(f'{path}:{n}: {what} runs the gahshomar command, which a Flatpak does not put on PATH: use the D-Bus service or the launcher\'s actions')
                if 'prefs.json' in line and path != GNOME_SETTINGS and not line.lstrip().startswith('//'):
                    bad.append(f'{path}:{n}: {what} reads the settings file itself; a Flatpak keeps it elsewhere: the settings come through settings.js')
    settings = read_or_none(GNOME_SETTINGS)
    if settings is None:
        bad.append(f'{GNOME_SETTINGS} is missing')
    else:
        bad += [f'{GNOME_SETTINGS}: no {w}, so the top bar does not follow the settings of an app that is a Flatpak'
                for w in ("'Settings'", "'SettingsChanged'") if w not in settings]
        starting = 'start ? Gio.DBusCallFlags.NONE : Gio.DBusCallFlags.NO_AUTO_START'
        if 'DBusCallFlags.NONE' in settings.replace(starting, '') or 'start = false' not in settings or len(re.findall(r'_ask\([^()]*, true\)', settings)) > 1:
            bad.append(f'{GNOME_SETTINGS}: a call that can start the service without the app running; the top bar must not start a program at login for its settings')
        watched = re.search(r'APP_NAMES = \[(.*?)\]', settings, re.S)
        for path, pattern in APP_BUS_NAMES.items():
            name = pattern.search(read_or_none(path) or '')
            if not name:
                bad.append(f'{path}: no bus name of the app found')
            elif not watched or f"'{name.group(1)}'" not in watched.group(1) or not re.search(r'APP_NAMES\.map\(.*?_ask\(null, true\)', settings, re.S):
                bad.append(f'{GNOME_SETTINGS}: does not start the service when {name.group(1)} ({path}) opens, so a setting changed in it does not show')
    opening = read_or_none(CINNAMON_OPEN)
    if opening is None:
        bad.append(f'{CINNAMON_OPEN} is missing')
    else:
        bad += [f'{CINNAMON_OPEN}: no {w}, so the applet cannot open an app that is a Flatpak' for w in ("'OpenApp'", 'launch_action') if w not in opening]
    if 'member: "OpenApp"' not in (read_or_none(PLASMA_SERVICE) or ''):
        bad.append(f'{PLASMA_SERVICE}: no OpenApp, so the Plasma widget cannot open an app that is a Flatpak')
    xml = read_or_none(SERVICE_XML) or ''
    bad += [f'{SERVICE_XML}: the service has no {w}' for w in ('<method name="Settings">', '<signal name="SettingsChanged">', '<method name="OpenApp">') if w not in xml]
    workflow = read_or_none(LINUX_WORKFLOW) or ''
    bad += [f'{LINUX_WORKFLOW}: does not run {t}' for t in ('linux/tests/extension-settings.sh', 'linux/tests/cinnamon-open.sh', 'linux/tests/cinnamon.sh', 'linux/tests/gnome-shell.sh')
            if t not in workflow]
    if 'tests/applet-open.sh' not in (read_or_none(KDE_WORKFLOW) or ''):
        bad.append(f'{KDE_WORKFLOW}: does not run tests/applet-open.sh')
    return bad


KDE_FLATPAK = 'kde/flatpak/gahshomar-kde.json'
FLATPAK_MANIFEST = 'linux/packaging/flatpak/org.gahshomar.Gahshomar.json'
KRUNNER_PLUGIN = 'kde/data/org.gahshomar.Gahshomar.KRunner.desktop'
KRUNNER_SERVICE = 'kde/data/org.gahshomar.Gahshomar.KRunner.service.in'
PACKAGES_WORKFLOW = '.github/workflows/linux-packages.yml'


def flatpak_has_krunner_search(files):
    """The Flatpak installs KRunner's plugin file and the D-Bus service that starts it, where Flatpak
    exports them from; both carry a name below the app id, the only ones Flatpak exports and lets the
    app own; and CI checks the installed Flatpak (kde/flatpak/krunner-smoke.sh)."""
    bad = []
    try:
        commands = '\n'.join(json.loads(read_or_none(KDE_FLATPAK) or '{}').get('build-commands', []))
        app_id = json.loads(read_or_none(FLATPAK_MANIFEST) or '{}').get('id', '')
    except ValueError as e:
        return [f'{KDE_FLATPAK} or {FLATPAK_MANIFEST}: does not parse: {e}']
    for source, place in ((KRUNNER_PLUGIN, '/app/share/krunner/dbusplugins'), (KRUNNER_SERVICE, '/app/share/dbus-1/services')):
        if not any(source in c and place in c for c in commands.splitlines()):
            bad.append(f'{KDE_FLATPAK}: does not install {source} into {place}, so Plasma\'s search finds nothing of the Flatpak')
    for path, key in ((KRUNNER_PLUGIN, 'X-Plasma-DBusRunner-Service'), (KRUNNER_SERVICE, 'Name')):
        m = re.search(rf'^{key}=(.*)$', read_or_none(path) or '', re.M)
        if not m or not app_id or not m.group(1).startswith(app_id + '.') or not os.path.basename(path).startswith(m.group(1) + '.'):
            bad.append(f'{path}: {key} must be the file\'s own name and start with the app id, or Flatpak does not export it')
    if 'kde/flatpak/krunner-smoke.sh' not in (read_or_none(PACKAGES_WORKFLOW) or ''):
        bad.append(f'{PACKAGES_WORKFLOW}: does not run kde/flatpak/krunner-smoke.sh')
    return bad


# The Persian name without its half-space (U+200C). Written in two parts, so that this file has it nowhere.
NAME_RUN_TOGETHER = '\u06af\u0627\u0647' + '\u0634\u0645\u0627\u0631'


def persian_name_with_half_space(files):
    """The name is written with the half-space everywhere: interface, metadata, documents and tests."""
    return [f'{p}:{n}: the Persian name without its half-space (U+200C); it is گاه\u200cشمار'
            for p in files for n, line in enumerate((text_of(p) or '').splitlines(), 1) if NAME_RUN_TOGETHER in line]


def ci_runs_what_changed(files):
    import ci_paths
    return ci_paths.missing()


# ---- A release needs passing tests (rule release-needs-passing-tests) ----------------------------
WORKFLOW_DIR = '.github/workflows'
RELEASE_GATE = '.github/scripts/release_gate.py'
# Release workflows that a version file or a tag starts: the app's own test workflow, which
# release_gate.py asks about before anything is signed or uploaded.
RELEASE_TESTS = {'ios-release.yml': 'ios.yml', 'mac-release.yml': 'macos.yml',
                 'windows-release.yml': 'windows.yml'}
# Jobs that publish from the run that tests: they wait for every other job of the run, except the
# ones named here with the reason.
SAME_RUN = {('android.yml', 'release'): {'reproducible': 'runs on tags and weekly only, so a master run has none; play waits for it'},
            ('android.yml', 'play'): {},
            ('garmin.yml', 'store'): {},
            ('windows.yml', 'release'): {'store-package': 'it tests nothing: it names the package for the Store, and is started again after the maintainer\'s yes'}}
# A needed job that may be skipped, and the `if` words that say when.
MAY_BE_SKIPPED = {('garmin.yml', 'store', 'all-models'): "(needs.all-models.result == 'skipped' && needs.plan.outputs.all != 'true')"}
# Jobs that name a secret, an environment or the right to write, and release nothing.
NO_RELEASE = {
    ('android.yml', 'build'): 'signs the APKs that the jobs of the same run then test (rule released-build-is-tested); they leave the run through release and play only',
    ('devices.yml', 'firebase'): 'a test: it sends the test APKs to Firebase Test Lab',
    ('garmin.yml', 'devices'): 'logs in to Garmin for the watch definitions the tests need',
    ('ios-release.yml', 'arrived'): 'runs only when `key` said ok, which waits for `tested`; it waits for Apple and revokes the certificate',
    ('mac-release.yml', 'arrived'): 'runs only when `key` said ok, which waits for `tested`; it waits for Apple and revokes the certificates',
    ('site.yml', 'pictures'): 'commits the website\'s pictures, and starts for an app only after a green run of its tests',
}
# The maintainer's answers that let one commit out although a test that may fail did not pass.
RELEASED_ANYWAY = 'qa/windows-released-anyway.json'
# Test workflows with Mac jobs that a release waits for.
REQUEUED = ['ios.yml', 'macos.yml']
ANY_RESULT = re.compile(r'\b(always|cancelled|failure)\(\)')


def _needs(job):
    needs = job.get('needs') or []
    return [needs] if isinstance(needs, str) else list(needs)


def _releases(job):
    """Does the job name a secret or an environment, or may it write to the repository?"""
    text = yaml.safe_dump(job)
    return ('secrets.' in text or 'environment' in job or (job.get('permissions') or {}).get('contents') == 'write'
            or 'softprops/action-gh-release' in text)


def _asks_the_gate(job, tests):
    """'' when the job runs release_gate.py for `tests` before any step that names a secret; else what is wrong."""
    for step in job.get('steps') or []:
        text = yaml.safe_dump(step)
        if re.search(r'python3 %s %s\b' % (re.escape(RELEASE_GATE), re.escape(tests)), str(step.get('run') or '')):
            if (job.get('permissions') or {}).get('actions') != 'read':
                return 'runs the gate without `actions: read`, so it cannot read the runs'
            if step.get('if') or step.get('continue-on-error') or job.get('continue-on-error'):
                return 'runs the gate under a condition, or lets it fail'
            return ''
        if 'secrets.' in text:
            return 'names a secret before the gate'
    return 'does not run the gate'


def release_jobs_wait(workflows):
    """The problems of {file name: parsed workflow}: every job that can release waits for the tests."""
    bad = []
    for name, workflow in sorted(workflows.items()):
        jobs = workflow.get('jobs') or {}
        tests = RELEASE_TESTS.get(name)
        if (workflow.get('permissions') or {}).get('contents') == 'write':
            bad.append(f'{WORKFLOW_DIR}/{name}: every job may write to the repository; give that to the one job that needs it')

        def waits(j, seen=()):
            """Does job j run the gate, or run only after a job that does?"""
            job = jobs.get(j)
            if job is None or j in seen:
                return False
            if tests and not _asks_the_gate(job, tests):
                return True
            return not ANY_RESULT.search(str(job.get('if') or '')) and any(waits(n, (*seen, j)) for n in _needs(job))
        for j, job in jobs.items():
            where = f'{WORKFLOW_DIR}/{name}: job {j}'
            if (name, j) in SAME_RUN:
                others = [o for o in jobs if o != j and (name, o) not in SAME_RUN and o not in SAME_RUN[(name, j)]]
                missing = [o for o in others if o not in _needs(job)]
                if missing:
                    bad.append(f'{where} releases without waiting for {", ".join(missing)} (`needs`)')
                cond = str(job.get('if') or '')
                if ANY_RESULT.search(cond):
                    # With a status function a failed or skipped job no longer stops this one: each result is named.
                    if re.search(r'\b(always|failure)\(\)', cond):
                        bad.append(f'{where}: its `if` has always() or failure(), so it runs after a failed test')
                    bad += [f"{where}: its `if` has a status function and does not ask for needs.{o}.result == 'success'"
                            for o in others if f"needs.{o}.result == 'success'" not in cond]
                    skips = [words for (w, job_, _), words in MAY_BE_SKIPPED.items() if (w, job_) == (name, j)]
                    rest = cond
                    for words in skips:
                        rest = rest.replace(words, '')
                    if re.search(r"\.result\s*!=|\.result\s*==\s*'(?!success')", rest) or rest.count('||') > len(skips):
                        bad.append(f'{where}: its `if` lets a job through with another result than success')
            elif _releases(job) and (name, j) not in NO_RELEASE:
                if not tests:
                    bad.append(f'{where} names a secret, an environment or the right to write, and qa/check.py does not know it: '
                               'make it wait for the tests (RELEASE_TESTS or SAME_RUN) or say why it releases nothing (NO_RELEASE)')
                elif not waits(j):
                    bad.append(f'{where} can sign, upload or publish and {_asks_the_gate(job, tests)}, nor does it wait (`needs`, '
                               f'without always()) for a job that does: python3 {RELEASE_GATE} {tests}')
    for name, j in [*SAME_RUN, *NO_RELEASE]:
        if j not in (workflows.get(name, {}).get('jobs') or {}):
            bad.append(f'qa/check.py names job {j} of {name}, which is not there')
    for name in RELEASE_TESTS:
        if name not in workflows or RELEASE_TESTS[name] not in workflows:
            bad.append(f'qa/check.py names {name} and {RELEASE_TESTS[name]}, and one is not there')
    return bad


def _gate():
    import importlib.util
    spec = importlib.util.spec_from_file_location('release_gate', os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), RELEASE_GATE))
    gate = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(gate)
    return gate


def windows_widgets_needed(workflows):
    """The Widgets board and the Command Palette test may fail without master being red, and a release needs them:
    the gate knows the two jobs by their names, asks the maintainer, and only a package it has let through is
    called windows-store."""
    bad = []
    gate = _gate()
    windows, widgets, release = (workflows.get(n) or {} for n in ('windows.yml', gate.ALONE['windows.yml'], 'windows-release.yml'))
    jobs = windows.get('jobs') or {}
    for name in gate.BESIDE['windows.yml']:
        caller, job = name.split(' / ')
        called = (widgets.get('jobs') or {}).get(job)
        if (jobs.get(caller) or {}).get('uses') != f'./{WORKFLOW_DIR}/{gate.ALONE["windows.yml"]}' or not called or 'name' in called or 'name' in jobs[caller] \
                or 'strategy' in called or called.get('if'):
            bad.append(f'{RELEASE_GATE}: looks for the job "{name}" in a run of windows.yml, and there is none of that name in every run')
        elif called.get('continue-on-error') is not True:
            bad.append(f'{WORKFLOW_DIR}/{gate.ALONE["windows.yml"]}: a failure of job {job} makes master red')
    for name, workflow in (('windows.yml', windows), ('windows-release.yml', release)):
        for j, job in (workflow.get('jobs') or {}).items():
            steps = job.get('steps') or []
            for at, step in enumerate(steps):
                if not str(step.get('uses') or '').startswith('actions/upload-artifact') or (step.get('with') or {}).get('name') != 'windows-store':
                    continue
                if name == 'windows-release.yml':
                    continue  # the whole job waits for the gate (release_jobs_wait)
                asks = [s for s in steps[:at] if f'python3 {RELEASE_GATE} windows.yml --store-package "$GITHUB_RUN_ID"' == s.get('run')]
                if len(asks) != 1 or asks[0].get('if') or 'id' not in asks[0] or step.get('if') != f"steps.{asks[0]['id']}.outputs.checked == 'true'" \
                        or set(_needs(job)) != set(jobs) - {j, 'release'}:
                    bad.append(f'{WORKFLOW_DIR}/{name}: job {j} names a package windows-store, the one for the Store, without the gate\'s word that the widget tests passed')
    if not any((s.get('with') or {}).get('name') == 'windows-store' for s in (jobs.get('store-package') or {}).get('steps') or []):
        bad.append(f'{WORKFLOW_DIR}/windows.yml: no job store-package that names the checked package windows-store')
    tested = (release.get('jobs') or {}).get('tested') or {}
    if not any('windows.yml --ask "$GITHUB_REF_NAME"' in str(s.get('run')) for s in tested.get('steps') or []) or (tested.get('permissions') or {}).get('issues') != 'write':
        bad.append(f'{WORKFLOW_DIR}/windows-release.yml: does not ask the maintainer when a widget test did not pass')
    return bad


def released_anyway(text):
    """Each answer is for one exact commit, the tests and runs it was asked about, and links to the answer."""
    gate = _gate()
    try:
        entries = json.loads(text)
        assert isinstance(entries, list) and all(isinstance(e, dict) for e in entries)
    except (ValueError, AssertionError):
        return [f'{RELEASED_ANYWAY}: is not a JSON list of answers']
    bad = []
    repo = r'https://github\.com/Gahshomar/gahshomar'
    for n, e in enumerate(entries, 1):
        where = f'{RELEASED_ANYWAY}: answer {n}'
        failed = e.get('failed')
        if set(e) != {'commit', 'failed', 'answer', 'on'}:
            bad.append(f'{where} has not exactly commit, failed, answer and on')
            continue
        if not re.fullmatch(r'[0-9a-f]{40}', str(e['commit'])) or [x.get('commit') for x in entries].count(e['commit']) != 1:
            bad.append(f'{where} is not for one commit, by all its 40 characters')
        if not isinstance(failed, dict) or not failed or not set(failed) <= set(gate.BESIDE['windows.yml'].values()) \
                or not all(isinstance(u, dict) and u and all(re.fullmatch(repo + r'/actions/runs/\d+', x) and what in gate.NOT_PASSED for x, what in u.items())
                           for u in failed.values()):
            bad.append(f'{where} does not name the tests that failed, each with the addresses of its runs and what came of it there')
        if not re.fullmatch(repo + r'/issues/\d+#issuecomment-\d+', str(e['answer'])):
            bad.append(f'{where} has no link to the maintainer\'s comment')
        if not re.fullmatch(r'\d{4}-\d\d-\d\d', str(e['on'])):
            bad.append(f'{where} has no day')
    return bad


def release_needs_passing_tests(files):
    workflows = {}
    for path in files:
        if path.startswith(WORKFLOW_DIR + '/') and path.endswith(('.yml', '.yaml')):
            workflows[os.path.basename(path)] = yaml.safe_load(text_of(path) or '') or {}
    bad = release_jobs_wait(workflows)
    if read_or_none(RELEASE_GATE) is None:
        bad.append(f'{RELEASE_GATE} is missing')
    bad += windows_widgets_needed(workflows) + released_anyway(read_or_none(RELEASED_ANYWAY) or '')
    requeue = ((workflows.get('requeue.yml') or {}).get(True) or {}).get('workflow_run', {}).get('workflows') or []
    for name in REQUEUED:
        # A release waits for a job that GitHub had no Mac for: requeue.yml queues it again.
        if (workflows.get(name) or {}).get('name') not in requeue:
            bad.append(f'{WORKFLOW_DIR}/requeue.yml does not queue the Mac jobs of {name} again, and a release waits for them')
    return bad


# ---- Dependencies (rule dependencies-checked) ----------------------------------------------------
COPYLEFT = re.compile(r'\b(A?GPL|LGPL|EUPL|SSPL|OSL|CC-BY-(NC|SA))', re.I)
DENY_TOML = 'deny.toml'


def dependencies_checked(files):
    import tomllib
    bad = []
    core = read_or_none(WORKFLOW_DIR + '/core.yml') or ''
    if not re.search(r'tool: cargo-deny@\d+\.\d+\.\d+\b', core):
        bad.append(f'{WORKFLOW_DIR}/core.yml does not install cargo-deny at one named version')
    if 'cargo deny check advisories licenses sources' not in core:
        bad.append(f'{WORKFLOW_DIR}/core.yml does not run `cargo deny check advisories licenses sources`')
    text = read_or_none(DENY_TOML)
    if text is None:
        return bad + [f'{DENY_TOML} is missing']
    deny = tomllib.loads(text)
    licences = deny.get('licenses', {})
    allowed = list(licences.get('allow', [])) + [a for e in licences.get('exceptions', []) for a in e.get('allow', [])]
    bad += [f'{DENY_TOML}: allows {a}, which an MIT program cannot pass on as MIT' for a in allowed if COPYLEFT.search(a)]
    if 'MPL-2.0' in licences.get('allow', []):
        bad.append(f'{DENY_TOML}: MPL-2.0 is allowed for every crate; it is an exception for the UniFFI crates only')
    bad += [f'{DENY_TOML}: MPL-2.0 is allowed for {e.get("crate")}, which is not UniFFI'
            for e in licences.get('exceptions', []) if 'MPL-2.0' in e.get('allow', []) and not str(e.get('crate', '')).startswith('uniffi')]
    advisories = deny.get('advisories', {})
    for entry in advisories.get('ignore', []):
        if not isinstance(entry, dict) or not re.search(r'\b20\d\d-\d\d-\d\d\b', str(entry.get('reason', ''))):
            bad.append(f'{DENY_TOML}: the ignored advisory {entry.get("id") if isinstance(entry, dict) else entry} has no reason with its date')
    if advisories.get('yanked') != 'deny':
        bad.append(f'{DENY_TOML}: a yanked crate does not fail the check (advisories.yanked)')
    sources = deny.get('sources', {})
    if sources.get('unknown-registry') != 'deny' or sources.get('unknown-git') != 'deny' or sources.get('allow-git'):
        bad.append(f'{DENY_TOML}: crates may come from elsewhere than crates.io')
    return bad


# ---- Every workflow has its row in TESTING.md (rule testing-lists-every-workflow) ---------------
TESTING_MD = 'TESTING.md'
TESTING_ROW = re.compile(r'^\| `([\w.-]+\.ya?ml)`([^|]*)\|', re.M)
ELSEWHERE = 'in gahshomar.github.io'


def testing_lists_every_workflow(files):
    text = read_or_none(TESTING_MD)
    if text is None:
        return [f'{TESTING_MD} is missing']
    rows = {}
    bad = []
    for name, rest in TESTING_ROW.findall(text):
        if name in rows:
            bad.append(f'{TESTING_MD}: {name} has two rows')
        rows[name] = rest
    folder = os.path.join(ROOT, WORKFLOW_DIR)
    here = sorted(f for f in os.listdir(folder) if f.endswith(('.yml', '.yaml'))) if os.path.isdir(folder) else []
    bad += [f'{TESTING_MD}: no row for {WORKFLOW_DIR}/{name}' for name in here if name not in rows]
    bad += [f'{TESTING_MD}: the row of {name} names a workflow that is not in {WORKFLOW_DIR}'
            for name, rest in rows.items() if name not in here and ELSEWHERE not in rest]
    return bad


# ---- Persian and English only (rule persian-and-english-only) -----------------------------------
LANGS = {'fa', 'en'}
LANG_LISTS = {'core/src/format.rs': (r'pub enum Lang \{(.*?)\}', r'^\s*([A-Z]\w*),'),
              'web/src/i18n.ts': (r'export const LANGS\b.*?= \[(.*?)\n\];', r"\bcode: '([\w-]+)'"),
              'android/app/src/main/res/xml/locales_config.xml': (r'<locale-config\b(.*?)</locale-config>', r'android:name="([\w-]+)"'),
              'ios/project.yml': (r'(.*)', r'CFBundleLocalizations: \[([^\]]*)\]'),
              'ios/mac.yml': (r'(.*)', r'CFBundleLocalizations: \[([^\]]*)\]'),
              'windows/GahshomarKit/Strings.cs': (r'public enum AppLang \{(.*?)\}', r'\b([A-Z]\w*)\b')}
LANG_FOLDER = re.compile(r'(?:^|/)(?:res/values-([a-z]{2,3})(?:-r[A-Z]{2})?|([A-Za-z-]+)\.lproj)/')
CATALOGUE = re.compile(r'\.(po|pot|mo|xliff|xlf|resw|arb)$|(^|/)(crowdin\.ya?ml|\.weblate|\.tx/config|weblate\.ya?ml|LINGUAS)$|^(?!web/).*/(translations|locales?)/[^/]+\.(ts|json|ya?ml)$')
TRANSLATORS_ASKED = re.compile(r'\btranslat(ions?|ors?|e|ing)\b[^.\n<]{0,80}\b(welcome|wanted|needed)\b|\bhelp (us )?translat|ترجمه[^.\n<]{0,60}(خوشایند|استقبال)', re.I)
LANG_TEXTS = ['site/**/*.html', 'README.md', '**/README.md', '**/README.*.md', 'CONTRIBUTING.md']


def persian_and_english_only(files):
    bad = []
    for path, (block, item) in LANG_LISTS.items():
        text = read_or_none(path)
        if text is None:
            bad.append(f'{path} is missing')
            continue
        found = set()
        for b in re.findall(block, text, re.S):
            for hit in re.findall(item, b, re.M):
                found |= {w.strip().lower() for w in hit.split(',') if w.strip()}
        if found != LANGS:
            bad.append(f'{path}: the languages are {sorted(found)}; version 6 has Persian and English only')
    for f in files:
        m = LANG_FOLDER.search(f)
        if m and (m.group(1) or m.group(2)).lower() not in LANGS | {'base'}:
            bad.append(f'{f}: texts in another language than Persian and English')
        elif CATALOGUE.search(f):
            bad.append(f'{f}: a translation file; version 6 has Persian and English only, written in the code')
        elif matches(f, LANG_TEXTS):
            text = text_of(f) or ''
            for i, line in enumerate(text.splitlines(), 1):
                if TRANSLATORS_ASKED.search(line):
                    bad.append(f'{f}:{i}: asks for translations; version 6 has Persian and English only')
    return bad


# ---- Where Gahshomar is not published (rules no-snap-store, no-crates-io, no-bazaar-or-myket) ---
SNAP_FILE = re.compile(r'(^|/)(snapcraft\.ya?ml|\.snapcraft\.ya?ml)$|(^|/)snap/|\.snap$')
SNAP_WORDS = re.compile(r'\bsnapcraft\b|\bsnap (install|pack|store)\b|snapcraft\.io', re.I)
PUBLISH_PLACES = ['.github/**', 'linux/packaging/**', 'kde/flatpak/**', 'qa/local-ci.sh']


def no_snap_package(files):
    bad = [f'{f}: a Snap package file; Gahshomar is not published in the Snap Store' for f in files if SNAP_FILE.search(f)]
    for f in files:
        if matches(f, PUBLISH_PLACES):
            for i, line in enumerate((text_of(f) or '').splitlines(), 1):
                if SNAP_WORDS.search(line):
                    bad.append(f'{f}:{i}: builds or publishes a Snap package; Gahshomar is not published in the Snap Store')
    return bad


CRATES_PUBLISH = re.compile(r'\bcargo\s+publish\b|CARGO_REGISTRY_TOKEN|\bcargo\s+release\b|crates-io-token|katyo/publish-crates', re.I)


def crates_not_published(files):
    import tomllib
    bad = []
    for f in files:
        if os.path.basename(f) == 'Cargo.toml':
            try:
                package = tomllib.loads(text_of(f) or '').get('package')
            except tomllib.TOMLDecodeError as e:
                bad.append(f'{f}: cannot be read ({e})')
                continue
            if package is not None and package.get('publish') is not False:
                bad.append(f'{f}: the crate {package.get("name")} lacks `publish = false`; no crate goes to crates.io')
        elif f.startswith('.github/') or f == 'qa/local-ci.sh':
            for i, line in enumerate((text_of(f) or '').splitlines(), 1):
                if CRATES_PUBLISH.search(line):
                    bad.append(f'{f}:{i}: publishes a crate; no crate goes to crates.io')
    return bad


IRAN_STORES = re.compile(r'cafe[\s-]?bazaar|\bbazaar\b|\bmyket\b|com\.farsitel\.bazaar|ir\.mservices\.market|کافه[\s\u200c]?بازار|مایکت', re.I)
STORE_PLACES = ['android/**', 'site/**', '.github/**', 'README.md', 'TESTING.md']
STORE_SKIP = ('.png', '.webp', '.jpg', '.jar', '.ttf', '.otf', '.woff2', '.keystore', '.jks')


def no_bazaar_or_myket(files):
    bad = []
    for f in files:
        if matches(f, STORE_PLACES) and not f.endswith(STORE_SKIP):
            for i, line in enumerate((text_of(f) or '').splitlines(), 1):
                m = IRAN_STORES.search(line)
                if m:
                    bad.append(f'{f}:{i}: "{m.group(0)}": the Android app is not published in Cafe Bazaar or Myket')
    return bad


# ---- The assistants' actions (rule assistants-keep-their-actions) -------------------------------
SIRI_FILE = 'ios/Gahshomar/Intents.swift'
SIRI_ACTIONS = {'TodayPersianDateIntent', 'ToPersianIntent', 'FromPersianIntent', 'DaysUntilEventIntent'}
ANDROID_FUNCTIONS_FILE = 'android/app/src/main/kotlin/org/gahshomar/app/assistant/AssistantFunctions.kt'
ANDROID_FUNCTIONS = {'convertDate', 'today', 'nextOccurrence', 'comingUp', 'addYearlyEvent'}
MCP_FILE = 'mcp/src/server.rs'
MCP_TOOLS = {'today_date', 'convert_date', 'days_between', 'add_days', 'next_occurrence', 'occasions', 'upcoming', 'export_ics'}
ACTION_LISTS = [(SIRI_FILE, r'\bstruct (\w+)\s*:\s*AppIntent\b', SIRI_ACTIONS, 'Siri and Shortcuts actions'),
                (SIRI_FILE, r'\bAppShortcut\(\s*intent:\s*(\w+)\(', SIRI_ACTIONS, 'shortcuts offered to Siri'),
                (ANDROID_FUNCTIONS_FILE, r'@AppFunctionDeclaration\b[^\n]*\n\s*(?:suspend\s+)?fun (\w+)\(', ANDROID_FUNCTIONS, "functions for Android's assistants"),
                (MCP_FILE, r'#\[tool\((?:[^()]|\([^()]*\))*\)\]\s*pub fn (\w+)\(', MCP_TOOLS, 'MCP tools')]


def assistant_actions_fixed(files):
    bad = []
    for path, pattern, decided, what in ACTION_LISTS:
        text = read_or_none(path)
        if text is None:
            bad.append(f'{path} is missing')
            continue
        found = set(re.findall(pattern, text))
        if found - decided:
            bad.append(f'{path}: new {what}: {", ".join(sorted(found - decided))}; the assistants keep the actions they have')
        if decided - found:
            bad.append(f'{path}: {what} that are gone: {", ".join(sorted(decided - found))}; the assistants keep the actions they have')
    return bad


# ---- The Linux panel's date forms (rule linux-panel-fixed-forms) --------------------------------
PANEL_RS = 'linux/common/src/panel.rs'
PANEL_JS = 'linux/gnome-shell/gahshomar@gahshomar.org/cal.js'
PANEL_FORMS = ['date', 'weekday', 'short', 'numeric']
PANEL_READERS = ['linux/cli/src/main.rs', 'linux/common/src/prefs.rs', PANEL_RS, PANEL_JS, 'linux/gnome-shell/gahshomar@gahshomar.org/extension.js',
                 'linux/gtk/src/dialogs.rs']
FREE_PATTERN = re.compile(r'strftime|strptime|date[_-]?pattern|["\']panelFormat["\']|--pattern\b', re.I)


def linux_panel_fixed_forms(files):
    bad = []
    rs = read_or_none(PANEL_RS)
    enum = re.search(r'pub enum PanelStyle \{(.*?)\n\}', rs or '', re.S)
    if enum is None:
        bad.append(f'{PANEL_RS}: PanelStyle is missing')
    else:
        forms = [v.lower() for v in re.findall(r'^\s*([A-Z]\w*),', enum.group(1), re.M)]
        if forms != PANEL_FORMS:
            bad.append(f'{PANEL_RS}: the panel writes the date as {forms}; the forms are {PANEL_FORMS} and no other')
        if not re.search(r'#\[default\]\s*Short,', enum.group(1)):
            bad.append(f'{PANEL_RS}: the panel does not start with the short form (day and month)')
    js = re.search(r'export const PANEL_STYLES = \[([^\]]*)\]', read_or_none(PANEL_JS) or '')
    if js is None or re.findall(r"'(\w+)'", js.group(1)) != PANEL_FORMS:
        bad.append(f'{PANEL_JS}: PANEL_STYLES is not {PANEL_FORMS}')
    for path in PANEL_READERS:
        for i, line in enumerate((read_or_none(path) or '').splitlines(), 1):
            if FREE_PATTERN.search(line):
                bad.append(f'{path}:{i}: a date pattern of the user\'s own; the panel has fixed forms only')
    return bad


# ---- Version 5's bus name and settings (rule version-5-bus-name-dropped) ------------------------
V5_WORDS = re.compile(r'org\.gahshomar\.Api\b|org/gahshomar/Api\b|\bGahshomarApi\b|\b(persian|afghan|gregorian)-date-format\b')
V5_SCHEMA = re.compile(r'\.gschema\.xml$')
V5_SKIP = ('qa/decisions.yml', 'qa/check.py', 'qa/test_qa.py')


def version_5_bus_name_gone(files):
    bad = [f'{f}: a GSettings schema; version 6 keeps its settings in its own files and reads none of version 5' for f in files if V5_SCHEMA.search(f)]
    for f in files:
        if f in V5_SKIP or os.path.getsize(os.path.join(ROOT, f)) > 1_000_000:
            continue
        text = text_of(f)
        if text and V5_WORDS.search(text):
            for i, line in enumerate(text.splitlines(), 1):
                m = V5_WORDS.search(line)
                if m:
                    bad.append(f'{f}:{i}: "{m.group(0)}" is version 5\'s; version 6 neither offers nor reads it')
    return bad



# ---- The privacy page names every app (rule privacy-covers-every-app) ----------------------------
PRIVACY_PAGE = 'site/privacy/index.html'
PRIVACY_NAMES = {'en': ['web app', 'Android', 'Wear OS', 'iPhone', 'iPad', 'Apple Watch', 'Mac', 'Garmin', 'Windows', 'Linux',
                        '<code>gahshomar</code> command', 'gahshomar mcp', 'assistant'],
                 'fa': ['برنامهٔ وب', 'اندروید', 'Wear OS', 'آیفون', 'آیپد', 'اپل واچ', 'مک', 'گارمین', 'ویندوز', 'لینوکس',
                        'فرمان <code dir="ltr">gahshomar</code>', 'gahshomar mcp', 'دستیار']}


def privacy_covers_every_app(files):
    text = read_or_none(PRIVACY_PAGE)
    if text is None:
        return [f'{PRIVACY_PAGE} is missing']
    bad = []
    for lang, names in PRIVACY_NAMES.items():
        m = re.search(r'<section lang="%s"[^>]*>(.*?)</section>' % lang, text, re.S)
        if m is None:
            bad.append(f'{PRIVACY_PAGE}: no {lang} part')
            continue
        scope = re.search(r'<p class="dim">(.*?)</p>', m.group(1), re.S)
        for name in names:
            if name not in m.group(1):
                bad.append(f'{PRIVACY_PAGE}: the {lang} part does not speak of "{name}"')
            elif name != 'gahshomar mcp' and (scope is None or name not in scope.group(1)):
                bad.append(f'{PRIVACY_PAGE}: the first line of the {lang} part does not name "{name}"')
    return bad


# ---- One test may repeat, and says so (rule only-test-search-repeats) ----------------------------
# This reads texts. It finds the usual ways to repeat a test, and does not prove that there is no other.
IOS_UI_TESTS = 'ios/GahshomarUITests/GahshomarUITests.swift'
# What tells a test runner to run failed tests again: xcodebuild, Xcode's test plans, Playwright, pytest,
# Gradle, an action. A number of retries has to be a plain 0: `process.env.CI ? 2 : 0` is not.
RUN_AGAIN = re.compile(r'-retry-tests-on-failure|-run-tests-until-failure|-test-iterations|testRepetitionMode'
                       r'|\bretries["\']?\s*[:=](?!\s*["\']?0["\']?\s*(?:[,;})#\n]|//|$))|--retries[= ](?!0\b)|--reruns\b|\bmaxRetries\b'
                       r'|org\.gradle\.test-retry|\buses:\s*\S*retry')
RUNNER_FILES = ['.github/*', '*.yml', '*.yaml', '*.sh', '*.xctestplan', '*.kts', '*.toml', '*package.json', '*.config.ts', '*.config.js', '*.config.mjs', '*.spec.ts']
# What starts tests, in a shell line.
STARTS_TESTS = re.compile(r'\bxcodebuild\s(?:[^|;&]*\s)?test(?:-without-building)?(?=\s|$)|\b(?:swift|cargo|dotnet|playwright) test\b|\bcargo nextest\b'
                          r'|-m pytest\b|^\s*pytest\b|\bnpm (?:run )?(?:test|e2e)\b|\bgradlew\b.*\b(?:connected|test)\w*'
                          r'|\b(?:watch-sync-test|record-flows|midnight-test)\.sh\b(?! restore\b)')
# A Mac that started no test may be asked once more (ios.yml, job newest).
NONE_STARTED = 'run || { ! grep -q "^Test Case .* started" test.log && echo "No test started: trying once more" && run; } || ok=1'
# The same in ios/scripts/midnight-test.sh, which has to look at the time as well: the midnight does not wait.
MIDNIGHT_ONCE_MORE = ('begun() { grep -q "^Test Case .* started" "$work/test.log"; }\n', 'if ! begun && [ "$status" != 124 ]; then\n  at=$(date +%H%M)\n',
                      '  if [ "$at" -ge "$START" ] && [ "$at" -lt "$LATEST" ]; then', '  echo "::error title=MIDNIGHT: nothing was tested::$why"\n  if [ "$status" = 0 ]; then status=1; fi\n')
# Test steps that may fail, and why: (workflow, step).
MAY_FAIL = {('windows.yml', 'Pictures of every step for the how-to video'): 'material for a film, not a check of the app'}
# Steps that start the same tests twice, and why.
MAY_START_TWICE = {('windows.yml', 'Update the app and check that it kept everything'): 'once before the update and once after it'}


def _shell(script):
    """The script without comments, each command that goes over several lines in one."""
    lines = [l for l in script.splitlines() if not l.lstrip().startswith('#')]
    return re.sub(r'\\\n\s*', ' ', '\n'.join(lines)) + '\n'


def test_starts(script):
    """(the lines that start tests, what is wrong with its loops). A function that starts tests counts where it is called."""
    text, called = _shell(script).replace(NONE_STARTED, 'run'), []
    for m in list(re.finditer(r'^([ \t]*)(?:function )?(\w+) ?\(\) ?\{(?:\n.*?\n\1\}|.*\})[ \t]*$', text, re.M | re.S)):
        if any(STARTS_TESTS.search(l) for l in m.group(0).splitlines()):
            called.append(m.group(2))
            text = text.replace(m.group(0), '')
    call = re.compile(r'(?:^|[;&|{!]|\b(?:do|then|else|if|until|while)\b)\s*(?:%s)(?=\s|;|$)' % '|'.join(called)) if called else None

    def starts(line):
        return len(STARTS_TESTS.findall(line)) + (len(call.findall(line)) if call else 0)

    lines, loops, bad = [], [], []
    for line in text.splitlines():
        lines += [line.strip()] * starts(line)
        for part in re.split(r';|(?<=\bdo)\s', line):
            part = part.strip()
            head = re.match(r'(for|while|until)\b(.*)', part)
            if head and not part.endswith(':'):  # `for x in y:` is Python's
                loops.append([part, ''])
            elif re.match(r'done\b', part) and loops:
                head, body = loops.pop()
                if loops:
                    loops[-1][1] += body
                if not any(starts(l) for l in (head + '\n' + body).splitlines()):
                    continue
                each = re.match(r'for (\w+) in (.*)', head)
                numbers = each and re.fullmatch(r'[\d\s]+|.*\bseq\b.*|\{\d+\.\.\d+\}', each.group(2).strip())
                if not each or numbers or not re.search(r'\$\{?%s\b' % each.group(1), body) or re.search(r'\bbreak\b|\bexit 0\b', body):
                    bad.append(head)
                continue
            if loops and not head:
                loops[-1][1] += part + '\n'
    return lines, bad


def workflow_repeats(name, workflow):
    """What in a parsed workflow starts tests again or lets them fail."""
    bad = []
    for job_name, job in ((workflow or {}).get('jobs') or {}).items():
        tests = False
        for i, step in enumerate(job.get('steps') or [], 1):
            script = step.get('run') or (step.get('with') or {}).get('script') or ''
            lines, loops = test_starts(str(script))
            where = f'.github/workflows/{name}: job {job_name}, step "{step.get("name") or i}"'
            bad += [f'{where}: a loop starts the same tests again ({head})' for head in loops]
            if not lines:
                continue
            tests = True
            twice = sum('xcodebuild' in l or not STARTS_TESTS.search(l) for l in lines) > 1 or len(set(lines)) < len(lines)
            if twice and (name, step.get('name')) not in MAY_START_TWICE:
                bad.append(f'{where}: starts tests more than once')
            condition = str(step.get('if') or '')
            if re.search(r"\bfailure\(\)|== *'failure'", condition) and 'success()' not in condition:
                bad.append(f'{where}: starts tests only after a failure')
            if step.get('continue-on-error') and (name, step.get('name')) not in MAY_FAIL:
                bad.append(f'{where}: its tests may fail (continue-on-error)')
        if tests and job.get('continue-on-error'):
            bad.append(f'.github/workflows/{name}: job {job_name}: its tests may fail (continue-on-error)')
    return bad


def ui_test_repeats(f, swift):
    """The ways of repeating a test in a UI test file that a text can show. `openApp`, `bringBack` and testSearch are left out by the caller."""
    bad = []
    code = re.sub(r'(?m)^\s*//.*$', '', swift)
    for m in re.finditer(r'override func (?:invokeTest|performTest|run|perform)\b|\bdefaultTestSuite\b', code):
        bad.append(f'{f}: {m.group(0).strip()}: runs its tests itself')
    for m in re.finditer(r'\bfunc (\w*(?:retry|retries|attempt|repeat|relaunch|untilpass)\w*)', code, re.I):
        bad.append(f'{f}: {m.group(1)}: a helper to repeat with, outside testSearch')
    for m in re.finditer(r'(?m)^[ \t]*(for \w+ in [^\n{]*\.\.[.<][^\n{]*|while\b[^\n{]*|repeat )\{', code):
        depth, end = 1, m.end()
        while depth and end < len(code):
            depth += {'{': 1, '}': -1}.get(code[end], 0)
            end += 1
        if re.search(r'\blaunch\(|\bopenApp\(|\.activate\(\)', code[m.end():end]):
            bad.append(f'{f}: "{m.group(1).strip()}": a loop opens the app again and again')
    return bad


def only_test_search_repeats(files):
    bad = []
    for f in files:
        if f == 'qa/decisions.yml' or not matches(f, RUNNER_FILES):
            continue
        text = text_of(f) or ''
        for m in RUN_AGAIN.finditer(text):
            line = text.count('\n', 0, m.start()) + 1
            bad.append(f'{f}:{line}: runs failed tests again; only testSearch may repeat, inside itself')
        if re.fullmatch(r'\.github/workflows/[^/]+\.ya?ml', f):
            bad += workflow_repeats(os.path.basename(f), yaml.safe_load(text))
        elif f.endswith('.sh'):
            lines, loops = test_starts(text)
            bad += [f'{f}: a loop starts the same tests again ({head})' for head in loops]
            if len(set(lines)) < len(lines):
                bad.append(f'{f}: starts the same tests more than once')
            if f == MIDNIGHT_SCRIPT:
                starts = [m.start() for m in re.finditer(r'\bover_midnight (?!\()|\bover_midnight$', text, re.M)]
                places = [text.find(s) for s in MIDNIGHT_ONCE_MORE]
                if len(starts) != 2 or -1 in places or sorted([*places, *starts]) != [places[0], starts[0], places[1], places[2], starts[1], places[3]]:
                    bad.append(f'{f}: does not start xcodebuild just once more, only when no test began and there is time before midnight')
    for f in files:
        if f != IOS_UI_TESTS and re.fullmatch(r'ios/\w*UITests/\w+\.swift', f):
            bad += ui_test_repeats(f, text_of(f) or '')
    if IOS_UI_TESTS not in files:
        return bad
    swift = text_of(IOS_UI_TESTS) or ''
    m = re.search(r'\n    func testSearch\(\) \{\n.*?\n    \}\n', swift, re.S)
    if not m:
        return bad + [f'{IOS_UI_TESTS}: no testSearch']
    body, rest = m.group(0), swift[:m.start()] + swift[m.end():]
    for name in ('openApp(_ app: XCUIApplication)', 'bringBack()'):
        own = re.search(r'\n    func %s \{\n.*?\n    \}\n' % re.escape(name), rest, re.S)
        # Once more, with a warning, and then the test fails.
        if not own or 'for attempt in 1...2 {' not in own.group(0) or 'print("::warning title=' not in own.group(0) or 'XCTFail(' not in own.group(0):
            bad.append(f'{IOS_UI_TESTS}: {name.partition("(")[0]} does not ask just once more, with a warning')
        elif name == 'bringBack()' and not 0 < own.group(0).find('if ended() { return }') < own.group(0).find('app.activate()'):
            bad.append(f'{IOS_UI_TESTS}: bringBack starts an app anew that no longer runs')
        rest = rest.replace(own.group(0), '\n') if own else rest
    bad += ui_test_repeats(IOS_UI_TESTS, rest)
    for name in ('mayRepeat(', 'bringBack()'):
        if name in rest:
            bad.append(f'{IOS_UI_TESTS}: {name.rstrip("()")} is used outside testSearch, the only test that may repeat')

    def part(head):
        found = re.search(r'\n        func %s.*?\n        \}\n' % re.escape(head), body, re.S)
        return found.group(0) if found else ''
    may, find, asked, has, search = part('mayRepeat() -> Bool {'), part('find('), part('appAsked() -> Bool {'), part('indexHasEvent() -> Bool {'), part('search(')
    most = re.search(r'let most = (\d+)\n', body)
    if not most or int(most.group(1)) > 4 or not re.search(r'guard repeats < most, Date\(\)\.timeIntervalSince\(began\) < 20 \* 60 else', may) \
            or body.count('repeats += 1') != 1 or 'repeats += 1' not in may:
        bad.append('testSearch: its repeats are not limited to four within 20 minutes')
    if not 0 < may.find('bringBack()') < may.find('guard appAsked() else { return false }') < may.find('repeats += 1') or 'readIndex()' not in asked:
        bad.append('testSearch: repeats without reading anew that the app asked for the write')
    # What cannot be read is not known. Only the reading itself sets `index`, and to nothing else when there is no line.
    read, given = part('readIndex() {'), re.findall(r'(?<![\w.])index = ([^\n]*)', body)
    if given != ['nil', 'now'] or not re.search(r'guard line\.exists else \{\n\s*index = nil\n\s*print\("[^"\n]*not known"\)\n\s*return\n', read) \
            or read.count('let now = line.label\n') != 1 or '        var index: String?\n' not in body \
            or re.search(r'\bindex \?\? (?!"not known")', body) or re.search(r'\b(?:let|var) \w+(?:: String\??)? = index\b(?! (?:else )?\{|,)', body) \
            or 'guard let line = index else { return false }' not in has:
        bad.append('testSearch: an older reading stands in for a line of the app that cannot be read')
    if 'if let line = index, let call = callNumber(line), let before = callBefore, call > before {' not in asked \
            or re.findall(r'callBefore(?:: Int\?)? = ([^\n]*)', body.replace('before = callBefore', '')) != ['0', 'callNumber(index)'] \
            or not 0 < search.find('readIndex()\n            callBefore = callNumber(index)\n') < search.find('.press(.home)'):
        bad.append('testSearch: takes a write from before the search for one asked since')
    if 'line.contains("write=waiting") || line.contains("write=ok")' not in asked or 'line.contains("asked=1 ")' not in asked \
            or 'XCTFail("the app is at fault: Gahshomar did not write its event' not in asked:
        bad.append('testSearch: does not tell an app that did not write from a search that has not answered')
    wait = part('waitForIndex(')
    if 'line.contains("asked=1 ") && ' not in has or not 0 < wait.find('guard appAsked() else { return }') < wait.find('if indexHasEvent() {'):
        bad.append('testSearch: takes an entry for proof that the app did not ask for')
    said = may.partition('repeats += 1')[2]
    if not re.search(r'print\("::warning title=[^"]*repeat \\\(repeats\) of \\\(most\)', said) or '\\(trouble)' not in said:
        bad.append('testSearch: a repeat is not a warning in the log with its number and its reason')
    if 'for i in 1...6 {' not in search or not re.search(r'print\("::warning title=testSearch opened the search again::', search):
        bad.append('testSearch: opening a search without a field again is not limited, or is not a warning in the log')
    if body.count('mayRepeat() else') != 1 or 'guard mayRepeat() else { return nil }' not in find or body.count('while true {') != 2:
        bad.append('testSearch: the search repeats without asking mayRepeat')
    if not 0 < find.find('wrongDate(words)') < find.find('mayRepeat()'):
        bad.append('testSearch: a wrong date is not told apart before a repeat')
    if 'find(title, shown: false)' not in body or 'XCTAssertFalse(gone.exists' not in body:
        bad.append('testSearch: the deleted event is searched for with repeats, or is not checked')
    if not 0 < body.find('\n        waitForIndex(atMost:') < body.find('= find(title)'):
        bad.append('testSearch: does not wait for the app\'s index first')
    title = re.search(r'let word = "(\w+)", title = "\1 ', body)
    others = [f for f in files if f != IOS_UI_TESTS and re.fullmatch(r'ios/\w*UITests/\w+\.swift', f)]
    if not title or any(title.group(1) in text for text in [rest, *[text_of(f) or '' for f in others]]):
        bad.append('testSearch: another test has its event\'s title too')
    return bad


CHECKS = {f.__name__: f for f in [ci_runs_what_changed, release_needs_passing_tests, dependencies_checked, icons_match_canonical, masked_icons_full_bleed, solar_hijri_only_secondary,
                                  no_private_words, manifests_mit, icon_licence, no_notification_permission,
                                  coming_up_60_days, garmin_permissions, site_pictures_current, videos_have_captions, week_start_order, full_app_name,
                                  store_materials_not_on_github, site_date_from_core, support_page,
                                  occasion_dates_match_the_core, typed_dates_read_by_the_core, dates_claimed_as_known,
                                  months_of_1290_to_1303_one_table, clear_all_beside_title,
                                  lock_line_between_dates, windows_no_agent_registry,
                                  web_offline_by_workbox, web_labels_from_strings, widgets_timeline_week_ahead, control_turns_after_midnight, apple_watch_turns_at_midnight,
                                  windows_turns_at_midnight, windows_needs_no_runtime, mac_turns_at_midnight, linux_turns_at_midnight,
                                  site_garmin_watch_count, garmin_starts_in_english, garmin_watches_checked_in_ci,
                                  android_long_names_whole, wear_reads_the_day_again, android_language_with_system,
                                  android_cover_screen_widget, wear_os_4_minimum,
                                  testing_lists_every_workflow, persian_and_english_only, no_snap_package,
                                  crates_not_published, no_bazaar_or_myket, assistant_actions_fixed,
                                  linux_panel_fixed_forms, version_5_bus_name_gone, privacy_covers_every_app,
                                  android_widgets_stay_loaded, android_turns_at_midnight, only_test_search_repeats,
                                  outside_parts_reach_the_app_by_dbus, flatpak_has_krunner_search,
                                  persian_name_with_half_space]}

# Rules that need the full git history or a slow tool; CI runs them, `--quick` skips them.
SLOW = {'site_pictures_current'}
# Rules about master as a whole, not about one change: on a pull request they warn
# (site.yml and the sync audit fix them on master); on master they fail.
WARN_ON_PR = {'site_pictures_current'}


def load_rules():
    with open(os.path.join(HERE, 'decisions.yml')) as f:
        return yaml.safe_load(f)['rules']


def main(argv):
    rules = load_rules()
    problems = []
    seen = set()
    for r in rules:
        if r['id'] in seen:
            problems.append(f'decisions.yml: rule {r["id"]} is listed twice')
        seen.add(r['id'])
        if not r.get('auto') and not r.get('review'):
            problems.append(f'decisions.yml: rule {r["id"]} has neither `auto` nor `review`')
        if r.get('auto') and r['auto'] not in CHECKS:
            problems.append(f'decisions.yml: rule {r["id"]} names unknown check {r["auto"]}')
    if argv and argv[0] == '--private':
        import media
        hashes = private_hashes()
        bad = []
        if len(argv) < 2:
            bad.append('--private needs at least one file or folder')
        for root in argv[1:]:
            if not os.path.exists(root):
                bad.append(f'{root}: no such file or folder, so nothing was checked')
                continue
            paths = [root] if os.path.isfile(root) else [os.path.join(d, f) for d, _, fs in os.walk(root) for f in fs]
            for p in paths:
                try:
                    t = open(p, encoding='utf-8').read()
                except UnicodeDecodeError:
                    raw = open(p, 'rb').read(2_000_000)
                    if b'\0' in raw[:8192]:
                        continue  # binary; pictures are read below
                    t = raw.decode('latin-1')  # text that is not UTF-8: read it anyway
                except OSError:
                    continue
                for i, line in enumerate(t.splitlines(), 1):
                    if private_hits(line, hashes):
                        bad.append(f'{p}:{i}: a private name; remove it (old git history can print one in a diff)')
            bad += media.check_pictures_private([root], hashes)
        bad += problems  # decisions.yml's own problems, found above
        print('\n'.join(bad) if bad else 'no private names')
        return 1 if bad else 0
    if '--list' in argv:
        for r in rules:
            how = ' + '.join(x for x in (f'auto:{r["auto"]}' if r.get('auto') else '', 'review' if r.get('review') else '') if x)
            print(f'{r["id"]:32} {how}')
        return 0
    quick = '--quick' in argv
    only = [a for a in argv if not a.startswith('--')]
    files = tracked()
    for r in rules:
        if not r.get('auto') or r['auto'] not in CHECKS:
            continue
        if only and r['id'] not in only:
            continue
        if quick and r['auto'] in SLOW:
            continue
        if r['auto'] == 'videos_have_captions':
            print(f'{r["id"]:32} not here: videos are release files; run qa/media.py videos DIR')
            continue
        out = CHECKS[r['auto']](files)
        if out and r['auto'] in WARN_ON_PR and os.environ.get('GITHUB_EVENT_NAME') == 'pull_request':
            print(f'{r["id"]:32} WARN ({len(out)}): fails on master, not on this pull request')
            print('\n'.join(f'  {o}' for o in out))
            continue
        status = 'ok' if not out else f'FAIL ({len(out)})'
        print(f'{r["id"]:32} {status}', flush=True)
        problems += [f'[{r["id"]}] {o}' for o in out]
    if problems:
        print('\n' + '\n'.join(problems))
        print(f'\n{len(problems)} problem(s). The rules are in qa/decisions.yml.')
        return 1
    print('\nAll automated decision checks pass.')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
