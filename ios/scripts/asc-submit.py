#!/usr/bin/env python3
"""Puts the iPhone app (with its widgets and Apple Watch app) up for App Store review through Apple's
App Store Connect API. Run by .github/workflows/ios-submit.yml on pushes to master; ios-release.yml
only brings builds to TestFlight.

Usage: asc-submit.py status [--submission FILE | --version V]
           Reads and prints everything a submission needs, and ends with what still blocks it.
           Changes nothing: safe at any time.
       asc-submit.py plan [--submission FILE]
           Says what a push to master leads to, and asks Apple nothing: with no submission file only
           `status` runs; with one the version is prepared; and when the file says something else
           than at the commit named in BEFORE (the one master was at before the push), the version is
           handed in as well. Only what the file says counts: an empty line more, other line ends
           or `manual` written out are no change. A file that cannot be read stops the run here.
           When MASTER names the commit master is at now, and its ios/appstore or this script is
           not the one checked out, nothing is prepared or handed in: a newer change has its own
           run. If the push had changed the file, that is an error, because no other run hands the
           version in.
       asc-submit.py prepare [--submission FILE] [--pictures FOLDER]... [--dry-run]
           Makes Apple's version (or renames the one still open), attaches the build, and sets the
           release type, category, age rating, free price, availability, URLs, texts and pictures.
           It sends only what differs, so a second run sends nothing. A version that Apple has
           already (in review or later) is left as it is. Pictures that it sent earlier and that
           no version shows any more are taken out of the app's library at Apple.
       asc-submit.py submit [--submission FILE] [--dry-run]
           Hands the version to App Review, and only when everything is as the file says: see below.
           SINCE is the time of the commit the run is for (`git show -s --format=%cI HEAD`), and
           MASTER the commit master is at now, as for `plan`: a version is handed in only while
           the run's commit is still master's word on the listing.
       --dry-run prints every request that would change something, and sends none of them.

The submission file (ios/appstore/submit.txt unless another is named) is what a person decides:
    line 1  the App Store version, like 6.0.0
    line 2  the number of a build of that version that is in TestFlight
    line 3  manual or after-approval: what happens once Apple approves. Without it, manual.
    line 4  attempt 2, or a higher number, and only to hand the same version and build in once more
            (after a rejection that needed no new build, or a run that was cancelled): it makes the
            file say something new. Without it, attempt 1.
Merging a change to it is the decision to hand that version in, so `submit` goes by it to the
letter and refuses when Apple's version has another build attached, when the build is not valid or
has expired, when the release type at Apple is not the file's, or when `status` still lists
anything that blocks. Nothing is handed in twice and no review is ever cancelled, so that running a
workflow again is harmless:
  - a version that is in review or further is left as it is, and `submit` says so;
  - a version that Apple gave back (taken out of review on Apple's website, or rejected) is not
    handed in again by the run that handed it in: among Apple's review submissions there is then
    one of this version that was sent after SINCE. A new change to the file is a new commit, and
    hands it in.
The time is the commit's own, as git has it: a commit that GitHub makes when it merges has GitHub's
clock. One pushed straight from a computer whose clock runs ahead could be dated after its own
submission, and its run, started again, would then not see that submission as its own.

What goes to Apple comes from this repository (decided 2026-12-30, rule store-materials-not-on-github):
  - ios/appstore/settings.json: the name, category, URLs, age rating answers and price.
  - ios/appstore/<language>/: subtitle.txt, keywords.txt, promotional_text.txt, description.txt and,
    from an app's second version on, whats_new.txt. English (en-US) only: Apple's App Store has no
    Persian listing, so a `fa` folder is refused, not skipped in silence.
  - the folders given with --pictures, which ios/scripts/appstore-pictures.py fills in the workflow:
    <device>/1-....png ..., shown in the order of their names; their size in pixels says which
    device they are for. Finished pictures are not kept in the repository.

It never writes the copyright line (it names a person, so it is typed on Apple's website), the
review contact details or the App Privacy answers, and of the contact details it prints only
whether each is there.

Reads the same secrets as asc-key.py and never prints them. Every request is one that Apple
documents; the comment beside each names its page under
https://developer.apple.com/documentation/appstoreconnectapi/ (checked against version 4.6.1 of
Apple's OpenAPI file, December 2026).
"""
import argparse, datetime, hashlib, importlib.util, json, os, pathlib, re, struct, subprocess, sys, tempfile, time, urllib.parse

HERE = pathlib.Path(__file__).parent
spec = importlib.util.spec_from_file_location('asc_sign', HERE / 'asc-sign.py')
sign = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sign)
asc, Problem = sign.asc, sign.Problem

# What the App Store page says, and the file that names the version to hand in. A change in this
# folder is no change to an app: ios.yml and macos.yml, which test the apps on Macs, leave it out
# (rule ci-runs-what-changed).
LISTING = HERE.parent / 'appstore'
SETTINGS = LISTING / 'settings.json'
SUBMISSION = LISTING / 'submit.txt'
PLATFORM = 'IOS'
# States in which Apple lets a version's texts and pictures change (developer.apple.com/help/app-store-connect,
# "Manage your App Store assets"), the one where it sits in a submission that was not sent yet, and
# the ones where Apple has it.
EDITABLE = {'PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY'}
DRAFT = {'READY_FOR_REVIEW'}
WITH_APPLE = {'WAITING_FOR_REVIEW', 'IN_REVIEW', 'ACCEPTED', 'PENDING_DEVELOPER_RELEASE', 'PENDING_APPLE_RELEASE',
              'PROCESSING_FOR_DISTRIBUTION', 'PROCESSING_FOR_APP_STORE'}
# On the App Store, or was: nothing of such a version is changed or handed in again.
DONE = {'READY_FOR_DISTRIBUTION', 'READY_FOR_SALE', 'PREORDER_READY_FOR_SALE', 'REPLACED_WITH_NEW_VERSION', 'REMOVED_FROM_SALE',
        'DEVELOPER_REMOVED_FROM_SALE', 'PENDING_CONTRACT'}
RELEASES = {'manual': 'MANUAL', 'after-approval': 'AFTER_APPROVAL'}
VERSION = re.compile(r'\d+(\.\d+){1,2}')
# text -> (which of Apple's two records holds it, its name there, the most Apple takes, counted in). Each
# but the name, which is in the settings, is a file <language>/<text>.txt of the listing.
# Limits: developer.apple.com/help/app-store-connect/reference/app-information/ (app-information and
# platform-version-information).
TEXTS = {'name': ('names', 'name', 30, 'characters'),
         'subtitle': ('names', 'subtitle', 30, 'characters'),
         'keywords': ('texts', 'keywords', 100, 'bytes'),
         'promotional_text': ('texts', 'promotionalText', 170, 'characters'),
         'description': ('texts', 'description', 4000, 'characters'),
         'whats_new': ('texts', 'whatsNew', 4000, 'characters')}
LANGUAGE = re.compile(r'[a-z]{2,3}(-[A-Z][A-Za-z]{1,3})?')
PICTURES = ('.png', '.jpg', '.jpeg')
# The App Store pages an iPhone app's version has (AppAssetLibraryPlacementPlatform); the Mac's is another version.
PAGES = ('IPHONE_APP_STORE', 'IPAD_APP_STORE', 'WATCH_APP_STORE')
NEW = 'not-made-yet-'
# The name this script gives a picture in the app's asset library: its file name, its size and the
# start of its content's SHA-256. By it a later run knows the pictures it sent, and which are the same.
OURS = re.compile(r'\S+\.(png|jpe?g) \d+x\d+ [0-9a-f]{12}', re.I)
UNFINISHED = ('AWAITING_UPLOAD', 'FAILED')  # a picture of a run that was cut off, or one Apple could not use
WAIT = min(float(os.environ.get('ASC_WAIT', 5)), 5)  # seconds between two looks at a picture Apple is working on; 0 in the tests


def q(path, params):
    return path + '?' + urllib.parse.urlencode(params, safe='[],')


def shown(body):
    """A request's body for the log: long texts and lists cut short."""
    def cut(v):
        if isinstance(v, str) and len(v) > 70:
            return f'{v[:60]}… ({len(v)} characters)'
        if isinstance(v, dict):
            return {k: cut(x) for k, x in v.items()}
        if isinstance(v, list):
            return [cut(x) for x in v[:3]] + [f'… {len(v)} in all'] if len(v) > 12 else [cut(x) for x in v]
        return v
    return '' if body is None else ' ' + json.dumps(cut(body), ensure_ascii=False)


class Store(sign.Api):
    """Apple's API, with every change counted and printed, and in a dry run printed only."""

    def __init__(self, s, folder, dry=False):
        super().__init__(s, folder)
        self.dry, self.changes = dry, 0

    def call(self, method, path, body=None, ok=(200, 201, 204)):
        if method == 'GET':
            # What a dry run did not make cannot be read either.
            return {} if NEW in path else super().call(method, path, body, ok)
        self.changes += 1
        print(f'{"Would send" if self.dry else "Sending"} {method} {path}{shown(body)}', flush=True)
        if not self.dry:
            return super().call(method, path, body, ok)
        data = (body or {}).get('data')
        data = data if isinstance(data, dict) else {}
        return {'data': {'type': data.get('type'), 'id': data.get('id') or f'{NEW}{self.changes}',
                         'attributes': dict(data.get('attributes') or {}), 'relationships': data.get('relationships') or {}}}

    def rows(self, path, pages=50):
        """(every row of a list, what came included with them); follows Apple's `next` links."""
        rows, included = [], []
        while path and pages:
            answer = self.call('GET', path)
            data = answer.get('data') or []
            rows += data if isinstance(data, list) else [data]
            included += answer.get('included') or []
            following = urllib.parse.urlsplit((answer.get('links') or {}).get('next') or '')
            path, pages = following.path + '?' + following.query if following.path else None, pages - 1
        return rows, included

    def one(self, path):
        """A single thing that may not be there yet."""
        return self.call('GET', path, ok=(200, 404)).get('data') or None

    def change(self, kind, id, attributes=None, **related):
        data = {'type': kind, 'id': id}
        if attributes:
            data['attributes'] = attributes
        if related:
            data['relationships'] = {name: {'data': {'type': r[0], 'id': r[1]}} for name, r in related.items()}
        return self.call('PATCH', f'/v1/{kind}/{id}', {'data': data})

    def put(self, kind, row, want, **parent):
        """Makes the thing, or changes only what differs in it. Sends nothing when it is as wanted."""
        if row is None:
            return self.make(kind, want, **parent)
        differs = {k: v for k, v in want.items() if a(row).get(k) != v}
        if differs:
            self.change(kind, row['id'], differs)
        return row


def a(row):
    return (row or {}).get('attributes') or {}


def state(version):
    return a(version).get('appVersionState') or a(version).get('appStoreState') or 'unknown'


def related(row, name):
    """The id a row points to under `name`, when Apple sent it."""
    return (((row or {}).get('relationships') or {}).get(name) or {}).get('data') or {}


# ---- The submission file and the listing folder ---------------------------------------------------

def parse_submission(text, name):
    """(version, build, release type, attempt) that the submission file's text says, or a Problem
    that names the line. Nothing in it is guessed: this file is what hands an app to Apple's reviewers."""
    lines = [line.strip() for line in text.replace('\r\n', '\n').split('\n')]
    while lines and not lines[-1]:
        lines.pop()
    said = lambda line: json.dumps(line[:40], ensure_ascii=False)
    if not 2 <= len(lines) <= 4:
        raise Problem(f'{name} has {len(lines)} lines. It has the version on its first line, the build number on its second and, '
                      'if there are more, manual or after-approval on its third and `attempt 2` (or a higher number) on its fourth.')
    bad = []
    if not VERSION.fullmatch(lines[0]):
        bad.append(f'{name}, line 1: a version is two or three numbers with dots, like 6.0.0, not {said(lines[0])}.')
    if not re.fullmatch(r'[1-9]\d*', lines[1]):
        bad.append(f'{name}, line 2: a build is a number, like 12, not {said(lines[1])}.')
    if len(lines) >= 3 and lines[2] not in RELEASES:
        bad.append(f'{name}, line 3: the release type is manual or after-approval, not {said(lines[2])}.')
    attempt = re.fullmatch(r'attempt ([1-9]\d*)', lines[3]) if len(lines) == 4 else None
    if len(lines) == 4 and not attempt:
        bad.append(f'{name}, line 4: to hand the same version and build in once more it says `attempt 2`, or a higher number, not {said(lines[3])}.')
    if bad:
        raise Problem('\n'.join(bad))
    # MANUAL: approval does not put the app on the App Store by itself; the owner releases it.
    return lines[0], lines[1], RELEASES[lines[2] if len(lines) >= 3 else 'manual'], int(attempt.group(1)) if attempt else 1


def read_decision(path):
    """All four that the submission file says."""
    path = pathlib.Path(path)
    try:
        text = path.read_text(encoding='utf-8')
    except (OSError, UnicodeDecodeError):
        raise Problem(f'There is no {path.name} that can be read. ios/appstore/README.md says what it holds.')
    return parse_submission(text, path.name)


def read_submission(path):
    """(version, build, release type) from the submission file. Its fourth line, the attempt, only
    makes one change to the file differ from another (`plan`), so nothing else reads it."""
    return read_decision(path)[:3]


def text_field(path):
    name = path.stem.lower().replace('-', '_')
    return name if path.suffix.lower() == '.txt' and name in TEXTS and name != 'name' else None


def too_long(texts):
    """Every text that Apple would refuse for its length, as sentences. `texts` is {language: {field: text}}."""
    bad = []
    for language, fields in texts.items():
        for field, text in fields.items():
            _, _, most, unit = TEXTS[field]
            size = len(text.encode()) if unit == 'bytes' else len(text)
            if size > most:
                bad.append(f'{language} {field}: {size} {unit}, and Apple takes {most}.')
            elif not text:
                bad.append(f'{language} {field}: the file is empty.')
        if len(fields.get('name', 'ok')) < 2:
            bad.append(f'{language} name: Apple wants at least 2 characters.')
        short = [k for k in fields.get('keywords', '').split(',') if 0 < len(k.strip()) < 3]
        if short:
            bad.append(f'{language} keywords: Apple wants each longer than two characters: {", ".join(short)}.')
    return bad


def in_order(path):
    return [int(part) if part.isdigit() else part for part in re.split(r'(\d+)', path.name.lower())]


def read_listing(folder, primary):
    """{language: {field: text}} from <folder>/<language>/<field>.txt. A folder or a text file that
    is not known is an error, and so is a listing in which nothing is found: a misspelt name would
    otherwise leave Apple with the old text, and nobody would see it."""
    root = pathlib.Path(folder)
    if not root.is_dir():
        raise Problem(f'There is no listing folder {root.name}.')
    names = ', '.join(f'{f}.txt' for f in TEXTS if f != 'name')
    texts = {}
    for d in sorted(d for d in root.iterdir() if d.is_dir()):
        if not LANGUAGE.fullmatch(d.name):
            raise Problem(f'{root.name}/{d.name} is no language of the listing: a folder there is named like en-US.')
        if d.name.split('-')[0] == 'fa':
            raise Problem("The listing has a Persian folder, but Apple's App Store has no Persian listing "
                          '(developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations). '
                          'Take the folder out: Persian text cannot be sent.')
        unknown = sorted(f.name for f in d.iterdir() if f.suffix.lower() == '.txt' and not text_field(f))
        if unknown:
            raise Problem(f'{root.name}/{d.name}/{unknown[0]} is no text of the listing. Those are {names}.')
        texts[d.name] = {text_field(f): f.read_text(encoding='utf-8').replace('\r\n', '\n').strip()
                         for f in sorted(d.iterdir()) if f.is_file() and text_field(f)}
        if not texts[d.name]:
            raise Problem(f'{root.name}/{d.name} holds none of the listing\'s texts ({names}).')
    if primary not in texts:
        raise Problem(f'{root.name} has no folder {primary}, the language of the app\'s App Store page, with the listing\'s texts ({names})'
                      + (f': only {", ".join(texts)}.' if texts else ': nothing in it is a listing.'))
    bad = too_long(texts)
    if bad:
        raise Problem('\n'.join(bad))
    return texts


def read_pictures(folders):
    """{device folder: (which --pictures it came from, [pictures in order])}. Of two folders of one
    name the later one counts; a folder given with --pictures that holds no pictures is an error."""
    sets = {}
    for rank, folder in enumerate(folders or []):
        root = pathlib.Path(folder)
        if not root.is_dir():
            raise Problem(f'There is no folder of pictures {root.name}.')
        found = {d.name: (rank, sorted((f for f in d.iterdir() if f.suffix.lower() in PICTURES), key=in_order))
                 for d in sorted(root.iterdir()) if d.is_dir()}
        found = {name: files for name, files in found.items() if files[1]}
        if not found:
            raise Problem(f'{root.name} holds no pictures: they are in a folder for each device, like {root.name}/iphone-6.9-inch/1-calendar.png.')
        sets.update(found)
    return sets


def picture_size(path):
    """(width, height) of a PNG or JPEG, from its first bytes. Apple takes no picture with transparency."""
    data = path.read_bytes()
    if data[:8] == b'\x89PNG\r\n\x1a\n':
        if data[25] in (4, 6) or b'tRNS' in data[:max(data.find(b'IDAT'), 0)]:
            raise Problem(f'{path.parent.name}/{path.name} has transparency, which Apple refuses. Save it without an alpha channel.')
        return struct.unpack('>II', data[16:24])
    at = 2 if data[:2] == b'\xff\xd8' else len(data)
    while at + 9 < len(data):
        marker, length = data[at + 1], struct.unpack('>H', data[at + 2:at + 4])[0]
        if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
            height, width = struct.unpack('>HH', data[at + 5:at + 9])
            return width, height
        at += 2 + length
    raise Problem(f'{path.parent.name}/{path.name} is not a PNG or JPEG picture.')


# ---- Reading what Apple has -----------------------------------------------------------------------

def reference(api):
    """Apple's own list of picture sizes and of the places pictures go. Read each time: Apple adds
    devices to it without notice, and asks not to keep a copy."""
    rows, _ = api.rows('/v1/appAssetLibraryRefData')  # doc: get-v1-appassetlibraryrefdata, discovering-asset-specifications
    return a(rows[0]) if rows else {}


def places(ref):
    """{placement group: its display class} for the App Store pages of an iPhone app."""
    return {g['placementProfileGroupId']: g.get('displayClassId') for g in ref.get('placementProfileGroups') or []
            if g.get('platform') in PAGES}


def groups_for(ref, size):
    """The placement groups that take a screenshot of this size in pixels: (for this app, for any app)."""
    sizes = {s['specId'] for s in ref.get('imageSpecs') or []
             if (s['dimensions']['minWidth'], s['dimensions']['minHeight']) == tuple(size)
             and (s['dimensions']['maxWidth'], s['dimensions']['maxHeight']) == tuple(size)}
    kind = next((t for t in ref.get('placementTypes') or [] if t['placementTypeId'] == 'APP_SCREENSHOT'), {})
    every = [m['placementGroupId'] for m in kind.get('specMappings') or [] if sizes & set(m.get('specs') or [])]
    return [g for g in every if g in places(ref)], every


def most_pictures(ref, group):
    for feature in ref.get('features') or []:
        if feature.get('featureId') == 'APP_STORE_VERSIONS':
            for policy in feature.get('placementPolicies') or []:
                if policy.get('placementType') == 'APP_SCREENSHOT':
                    for limit in policy.get('groupLimits') or []:
                        if group in (limit.get('groupIds') or []):
                            return limit['maxCount']
    return 10


def placed(api, localization, group=None):
    """A language's screenshots in the order shown: [(placement, its picture's row or None)]."""
    params = {'filter[placementType]': 'APP_SCREENSHOT', 'include': 'image', 'sort': 'placementGroupPosition', 'limit': 200}
    if group:
        params['filter[placementGroup]'] = group
    # doc: get-v1-appstoreversionlocalizations-_id_-placements, placing-assets-on-your-app-store-surfaces
    rows, included = api.rows(q(f'/v1/appStoreVersionLocalizations/{localization}/placements', params))
    images = {i['id']: i for i in included if i.get('type') == 'appAssetLibraryImages'}
    return [(p, images.get(related(p, 'image').get('id'))) for p in rows]


def price_now(api, app):
    """The app's price today in its base country, or None when it has none yet."""
    schedule = api.one(f'/v1/apps/{app}/appPriceSchedule')  # doc: get-v1-apps-_id_-apppriceschedule
    if not schedule:
        return None
    # doc: get-v1-apppriceschedules-_id_-manualprices
    prices, included = api.rows(q(f'/v1/appPriceSchedules/{schedule["id"]}/manualPrices', {'include': 'appPricePoint', 'limit': 200}))
    points = {p['id']: p for p in included if p.get('type') == 'appPricePoints'}
    today = time.strftime('%Y-%m-%d')
    for p in prices:
        if (a(p).get('startDate') or '') <= today and (not a(p).get('endDate') or a(p)['endDate'] > today):
            point = points.get(related(p, 'appPricePoint').get('id'))
            return float(a(point)['customerPrice']) if point else None
    return None


def look_app(api):
    """What Apple has for the app as a whole. Changes nothing."""
    s = {'app': api.call('GET', f'/v1/apps/{sign.app_id(api)}')['data']}  # doc: get-v1-apps, get-v1-apps-_id_
    app = s['app']['id']
    s['versions'], _ = api.rows(q(f'/v1/apps/{app}/appStoreVersions', {'limit': 200}))  # doc: get-v1-apps-_id_-appstoreversions
    # doc: get-v1-builds
    s['builds'], included = api.rows(q('/v1/builds', {'filter[app]': app, 'filter[preReleaseVersion.platform]': PLATFORM,
                                                     'include': 'preReleaseVersion', 'sort': '-uploadedDate', 'limit': 20}), pages=1)
    s['trains'] = {t['id']: a(t).get('version') for t in included}
    infos, _ = api.rows(q(f'/v1/apps/{app}/appInfos', {'include': 'primaryCategory', 'limit': 50}))  # doc: get-v1-apps-_id_-appinfos
    # A released app has two: the one on the App Store, and the one that can be changed.
    s['info'] = info = next((i for i in infos if a(i).get('state') not in ('READY_FOR_DISTRIBUTION', 'REPLACED_WITH_NEW_INFO')), infos[0] if infos else None)
    s['age'] = api.one(f'/v1/appInfos/{info["id"]}/ageRatingDeclaration') if info else None  # doc: get-v1-appinfos-_id_-ageratingdeclaration
    # doc: get-v1-appinfos-_id_-appinfolocalizations
    s['names'] = api.rows(q(f'/v1/appInfos/{info["id"]}/appInfoLocalizations', {'limit': 200}))[0] if info else []
    s['price'] = price_now(api, app)
    s['availability'] = api.one(f'/v1/apps/{app}/appAvailabilityV2')  # doc: get-v1-apps-_id_-appavailabilityv2
    # doc: get-v2-appavailabilities-_id_-territoryavailabilities
    s['territories'] = api.rows(q(f'/v2/appAvailabilities/{s["availability"]["id"]}/territoryAvailabilities', {'limit': 200}))[0] if s['availability'] else []
    # doc: get-v1-reviewsubmissions. Every one there ever was, with the version it held: `submit` looks
    # among them for one that this run's change was handed in with already. The ones Apple is done
    # with (COMPLETE) stop nothing.
    s['sent'], _ = api.rows(q('/v1/reviewSubmissions', {'filter[app]': app, 'filter[platform]': PLATFORM,
                                                        'include': 'appStoreVersionForReview', 'limit': 200}))
    s['submissions'] = [r for r in s['sent'] if a(r).get('state') != 'COMPLETE']
    s['ref'] = reference(api)
    return s


def look_version(api, s, version):
    """What Apple has for one version, added to `s`. Changes nothing."""
    s['version'] = version
    if not version:
        s.update(texts=[], shots={}, build=None, review=None)
        return s
    v = version['id']
    # doc: get-v1-appstoreversions-_id_-appstoreversionlocalizations
    s['texts'], _ = api.rows(q(f'/v1/appStoreVersions/{v}/appStoreVersionLocalizations', {'limit': 200}))
    s['shots'] = {a(t).get('locale'): placed(api, t['id']) for t in s['texts']}
    s['build'] = api.one(f'/v1/appStoreVersions/{v}/build')  # doc: get-v1-appstoreversions-_id_-build
    s['review'] = api.one(f'/v1/appStoreVersions/{v}/appStoreReviewDetail')  # doc: get-v1-appstoreversions-_id_-appstorereviewdetail
    return s


def versions_of(s):
    return [v for v in s['versions'] if a(v).get('platform') == PLATFORM]


def first_version(s):
    """Is the version looked at the only one the iPhone app has ever had at Apple?"""
    return all(v['id'] == s['version']['id'] for v in versions_of(s))


def look(api, want=None):
    s = look_app(api)
    mine = versions_of(s)
    version = (next((v for v in mine if a(v).get('versionString') == want), None) if want
               else next((v for v in mine if state(v) in EDITABLE | DRAFT | WITH_APPLE), None))
    return look_version(api, s, version)


def shot_counts(s, language):
    """{display class: how many screenshots} of one language."""
    classes, counts = places(s['ref']), {}
    for placement, _ in s['shots'].get(language) or []:
        group = a(placement).get('placementGroup')
        name = classes.get(group) or group
        counts[name] = counts.get(name, 0) + 1
    return counts


CONTACT = (('contactFirstName', 'first name'), ('contactLastName', 'last name'), ('contactPhone', 'phone'), ('contactEmail', 'email'))


def blocks(s, questions):
    """(what still stops a submission, what to know besides), as sentences."""
    stop, notes = [], []
    v, app = s['version'], a(s['app'])
    if not v:
        return ['there is no App Store version for the iPhone app yet: run `prepare`'], notes
    if state(v) not in EDITABLE | DRAFT:
        stop.append(f'version {a(v).get("versionString")} is {state(v)}, which cannot be submitted')
    build = s['build']
    if not build:
        stop.append('no build is attached to the version')
    else:
        if a(build).get('processingState') != 'VALID':
            stop.append(f'the build is {a(build).get("processingState")}, not VALID')
        if a(build).get('expired'):
            stop.append('the build has expired: upload a new one (ios/testflight-version.txt)')
        if a(build).get('usesNonExemptEncryption') is None:
            stop.append('the build has no export compliance answer')
        elif a(build)['usesNonExemptEncryption']:
            notes.append('the build says it uses encryption that is not exempt: Apple asks for documents')
    if not a(v).get('copyright'):
        stop.append('the version has no copyright line: type it on App Store Connect (the version\'s page, General > Copyright). '
                    'Nothing here writes it, because it names a person')
    if state(v) in EDITABLE | DRAFT | WITH_APPLE and a(v).get('releaseType') != 'MANUAL':
        notes.append(f'version {a(v).get("versionString")} has the release type {a(v).get("releaseType")}: once Apple approves it, '
                     'it goes on the App Store by itself. `prepare` sets what the third line of ios/appstore/submit.txt says '
                     '(manual without one), and `submit` refuses a version whose release type is not the file\'s')
    primary = app.get('primaryLocale')
    if not s['texts']:
        stop.append('the version has no listing text in any language')
    for t in s['texts']:
        missing = [n for n in ('description', 'keywords', 'supportUrl') if not a(t).get(n)]
        # Apple takes no "What's New" for an app's first version, and asks for one from the second on.
        if not first_version(s) and not a(t).get('whatsNew'):
            missing.append(f'"What\'s New" text, which Apple asks for from an app\'s second version on '
                           f'(ios/appstore/{a(t).get("locale")}/whats_new.txt)')
        if missing:
            stop.append(f'{a(t).get("locale")}: no {", ".join(missing)}')
    name = next((a(n) for n in s['names'] if a(n).get('locale') == primary), {})
    stop += [f'{primary}: no {label}' for key, label in (('name', 'name'), ('privacyPolicyUrl', 'privacy policy URL')) if not name.get(key)]
    counts = shot_counts(s, primary)
    # developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications
    if not any(c.startswith('IPHONE') for c in counts):
        stop.append(f'{primary}: no iPhone screenshots')
    elif 'IPHONE_DYNAMIC_ISLAND_MEDIUM_DISPLAY' not in counts:
        notes.append(f"{primary}: no iPhone screenshot in the 6.3-inch size (1206 x 2622 or 1179 x 2556), which Apple's page "
                     'names as the required one; it also says larger ones are scaled down, so Apple decides when you submit')
    if not any(c.startswith('IPAD') for c in counts):
        stop.append(f'{primary}: no iPad screenshots (the app runs on iPad)')
    elif 'IPAD_13_DISPLAY' not in counts:
        notes.append(f"{primary}: no iPad screenshot in the 13-inch size, which Apple's page names as the required one")
    if not any(c.startswith('WATCH') for c in counts):
        stop.append(f'{primary}: no Apple Watch screenshots (the app has a watch app)')
    if not s['info'] or not related(s['info'], 'primaryCategory').get('id'):
        stop.append('no primary category')
    if not s['age']:
        stop.append('no age rating')
    else:
        unanswered = [k for k in questions if a(s['age']).get(k) is None]
        if unanswered:
            stop.append(f'age rating: {len(unanswered)} questions have no answer ({", ".join(unanswered[:4])}{", ..." if len(unanswered) > 4 else ""})')
    if not app.get('contentRightsDeclaration'):
        stop.append('the content rights question has no answer')
    if s['price'] is None:
        stop.append('the app has no price (free is a price too)')
    if not s['availability']:
        stop.append('no countries or regions are chosen (availability)')
    elif not any(a(t).get('available') for t in s['territories']):
        stop.append('the app is available in no country or region')
    waiting = [t for t in s['territories'] if any('TRADER_STATUS' in c for c in a(t).get('contentStatuses') or [])]
    if waiting:
        notes.append(f'{len(waiting)} countries of the European Union wait for the trader status of the Digital Services Act: '
                     'App Store Connect > Business > Agreements > Compliance. The API cannot give it.')
    if not s['review']:
        stop.append('no review contact details')
    else:
        missing = [label for key, label in CONTACT if not a(s['review']).get(key)]
        if missing:
            stop.append(f'the review contact details lack: {", ".join(missing)}')
    stuck = [a(r).get('state') for r in s['submissions'] if a(r).get('state') == 'UNRESOLVED_ISSUES']
    if stuck:
        stop.append('an earlier submission has unresolved issues: answer App Review in App Store Connect first')
    notes.append("App Privacy answers: Apple's API has no way to read or publish them. They are on App Store Connect > "
                 'App Privacy, and Apple refuses the submission while they are not published.')
    return stop, notes


def yes(value):
    return 'yes' if value else 'no'


def start(text):
    """A listing text for the log: enough of it to know which one Apple has, and how long it is."""
    if not text:
        return 'none'
    line = text.split('\n')[0]
    return f'"{line}"' if line == text and len(text) <= 60 else f'"{line[:60]}…" ({len(text)} characters)'


def report(s, questions):
    """Prints what `look` found. Of people it prints nothing: the contact details only as yes or no."""
    app, v = a(s['app']), s['version']
    print(f'App: {app.get("name")} ({app.get("bundleId")}), primary language {app.get("primaryLocale")}')
    print(f'Content rights: {app.get("contentRightsDeclaration") or "not answered"}')
    print('Versions:')
    for x in s['versions']:
        print(f'  {a(x).get("platform")} {a(x).get("versionString")}: {state(x)}, release {a(x).get("releaseType")}')
    print('Newest builds of the iPhone app (version, build, state, export compliance, expires):')
    for b in s['builds']:
        train = s['trains'].get(related(b, 'preReleaseVersion').get('id'), '?')
        encryption = {None: 'not answered', False: 'no encryption to declare', True: 'uses encryption'}[a(b).get('usesNonExemptEncryption')]
        print(f'  {train} ({a(b).get("version")}): {a(b).get("processingState")}{", expired" if a(b).get("expired") else ""}, '
              f'{encryption}, {(a(b).get("expirationDate") or "")[:10]}')
    category = related(s['info'], 'primaryCategory').get('id')
    print(f'Category: {category or "none"}. Age rating: {a(s["info"]).get("appStoreAgeRating") or "none yet"}, '
          f'{sum(a(s["age"]).get(k) is not None for k in questions)} of {len(questions)} questions answered.')
    print(f'Price: {"none" if s["price"] is None else "free" if s["price"] == 0 else s["price"]}. '
          f'Available in {sum(bool(a(t).get("available")) for t in s["territories"])} of {len(s["territories"])} countries and regions.')
    for n in s['names']:
        print(f'  {a(n).get("locale")}: name {start(a(n).get("name"))}, subtitle {start(a(n).get("subtitle"))}, '
              f'privacy policy URL {a(n).get("privacyPolicyUrl") or "none"}')
    for r in s['submissions']:
        print(f'Review submission: {a(r).get("state")}')
    if v:
        print(f'Version {a(v).get("versionString")}: {state(v)}, release {a(v).get("releaseType")}, copyright line {yes(a(v).get("copyright"))}')
        build = s['build']
        print(f'  build: {a(build).get("version") if build else "none attached"}')
        for t in s['texts']:
            for n in ('description', 'keywords', 'promotionalText', 'whatsNew'):
                print(f'  {a(t).get("locale")} {n}: {start(a(t).get(n))}')
            print(f'  {a(t).get("locale")} support URL: {a(t).get("supportUrl") or "none"}, marketing URL: {a(t).get("marketingUrl") or "none"}')
            counts = shot_counts(s, a(t).get('locale'))
            print(f'  {a(t).get("locale")} screenshots: ' + (', '.join(f'{k} {n}' for k, n in sorted(counts.items())) or 'none'))
        review = a(s['review'])
        print('  review contact details: ' + (', '.join(f'{label} {yes(review.get(key))}' for key, label in CONTACT)
                                              + f'; notes {yes(review.get("notes"))}; needs a sign-in {yes(review.get("demoAccountRequired"))}'
                                              if s['review'] else 'none'))
    stop, notes = blocks(s, questions)
    for n in notes:
        print(f'Note: {n}')
    if v and state(v) in WITH_APPLE | DONE:
        print(f'Nothing to submit: Apple has version {a(v).get("versionString")} ({state(v)}).')
    else:
        print('blocks submission: ' + ('nothing that the API shows' if not stop else ''))
        for line in stop:
            print(f'  - {line}')
    return stop


# ---- Changing it ----------------------------------------------------------------------------------

def settings():
    return json.loads(SETTINGS.read_text(encoding='utf-8'))


def upload_picture(api, library, path, name):
    """One picture into the app's asset library; its id."""
    size = path.stat().st_size
    # doc: post-v1-appassetlibraryimages, uploading-and-managing-image-assets
    new = api.make('appAssetLibraryImages', {'fileName': path.name, 'fileSize': size, 'category': 'APP_SCREENSHOTS_AND_PREVIEWS',
                                             'referenceName': name}, assetLibrary=('appAssetLibraries', library))
    if api.dry:
        print(f'Would send the file {path.parent.name}/{path.name} ({size} bytes) in the parts Apple asks for')
    else:
        operations = a(new).get('uploadOperations') or []
        if sum(o['length'] for o in operations) != size:
            raise Problem(f'Apple did not ask for the whole of {path.name}.')
        with open(path, 'rb') as f:
            for o in operations:
                f.seek(o['offset'])
                sign.send(o, f.read(o['length']))
    # The asset library has no checksum to send, unlike the screenshot sets it replaces.
    api.change('appAssetLibraryImages', new['id'], {'uploaded': True})  # doc: patch-v1-appassetlibraryimages-_id_
    for _ in range(0 if api.dry else 60):
        now = api.call('GET', f'/v1/appAssetLibraryImages/{new["id"]}')['data']  # doc: get-v1-appassetlibraryimages-_id_
        if a(now).get('state') == 'FAILED':
            why = '; '.join(f'{d.get("code", "")} {d.get("description", "")}' for d in a(now).get('stateDetails') or [])
            raise Problem(f'Apple could not use {path.parent.name}/{path.name}: {why or "no reason given"}')
        if a(now).get('state') not in ('AWAITING_UPLOAD', 'UPLOAD_COMPLETE'):
            return new['id']
        time.sleep(WAIT)
    if not api.dry:
        raise Problem(f'Apple is still working on {path.name}. Run this again later: what is done stays done.')
    return new['id']


def place_pictures(api, app, ref, localizations, devices):
    """Each folder's pictures as the screenshots of its device, in every language, in the order of
    their names. A picture goes up once and is then placed wherever it is shown; one that Apple
    already has, by name, size and content, is not sent again. Screenshots of devices that there
    is no folder for stay as they are."""
    if not devices:
        return
    pictures = {language: devices for language in localizations}
    library = api.one(f'/v1/apps/{app}/assetLibrary')  # doc: get-v1-apps-_id_-assetlibrary
    if not library:
        raise Problem('Apple shows no asset library for the app, so pictures cannot be sent.')
    # doc: get-v1-appassetlibraries-_id_-images. With each picture come the places it is shown in, in any version.
    have, _ = api.rows(q(f'/v1/appAssetLibraries/{library["id"]}/images', {'filter[category]': 'APP_SCREENSHOTS_AND_PREVIEWS', 'include': 'placements',
                                                                           'limit[placements]': 50, 'limit': 200}))
    sent, groups, removed, gone = {}, {}, set(), set()
    for language, sets in pictures.items():
        if language not in localizations:
            continue
        for folder, (rank, files) in sets.items():
            sizes = {f: picture_size(f) for f in files}
            said = ', '.join(f'{w} x {h}' for w, h in sorted(set(sizes.values())))
            fits = [groups_for(ref, size) for size in sizes.values()]
            mine = [g for g in fits[0][0] if all(g in own for own, _ in fits)]
            if folder.upper() in mine:
                mine = [folder.upper()]
            if not mine and all(every for _, every in fits):
                print(f"{folder}: {said} is not a size of the iPhone app's page (it is for {', '.join(fits[0][1])}): left out.")
                continue
            if len(mine) != 1:
                raise Problem(f'{folder}: {said} pixels is ' + (
                    'no App Store screenshot size of one device '
                    '(developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications).'
                    if not mine else f'right for more than one device. Name the folder as the one meant: {", ".join(mine)}.'))
            if len(files) > most_pictures(ref, mine[0]):
                raise Problem(f'{folder}: {len(files)} pictures, and Apple shows {most_pictures(ref, mine[0])} at most.')
            other, _, others = groups.get((language, mine[0]), (None, None, -1))
            if others == rank:
                raise Problem(f'{folder} and {other} are for the same device ({mine[0]}).')
            if others < rank:  # a later listing folder's pictures replace an earlier one's
                groups[language, mine[0]] = (folder, sizes, rank)
    for (language, group), (folder, sizes, _) in groups.items():
        wanted = []
        for f, (width, height) in sizes.items():
            name = f'{f.name} {width}x{height} {hashlib.sha256(f.read_bytes()).hexdigest()[:12]}'  # as OURS
            if name not in sent:
                same = [i for i in have if a(i).get('referenceName') == name]
                good = [i for i in same if a(i).get('state') not in UNFINISHED + ('ARCHIVED',)]
                for i in ([] if good else same):
                    if a(i).get('state') in UNFINISHED:  # left by a run that was cut off
                        api.call('DELETE', f'/v1/appAssetLibraryImages/{i["id"]}', ok=(204, 404))  # doc: delete-v1-appassetlibraryimages-_id_
                        gone.add(i['id'])
                sent[name] = good[0]['id'] if good else upload_picture(api, library['id'], f, name)
            wanted.append(sent[name])
        localization = localizations[language]
        now = placed(api, localization, group)
        if [related(p, 'image').get('id') for p, _ in now] == wanted:
            continue
        keep = {}
        for p, _ in now:
            image = related(p, 'image').get('id')
            if image in wanted and image not in keep:
                keep[image] = p['id']
            else:
                api.call('DELETE', f'/v1/appAssetLibraryPlacements/{p["id"]}', ok=(204, 404))  # doc: delete-v1-appassetlibraryplacements-_id_
                removed.add(p['id'])
        for image in wanted:
            if image not in keep:
                # doc: post-v1-appassetlibraryplacements
                keep[image] = api.make('appAssetLibraryPlacements', {'placementType': 'APP_SCREENSHOT', 'placementGroup': group},
                                       image=('appAssetLibraryImages', image),
                                       appStoreVersionLocalization=('appStoreVersionLocalizations', localization))['id']
        if len(wanted) > 1:
            # doc: post-v1-appassetlibraryplacementorderingrequests
            api.make('appAssetLibraryPlacementOrderingRequests', {'placementGroup': group},
                     orderedPlacements=[('appAssetLibraryPlacements', keep[i]) for i in wanted],
                     appStoreVersionLocalization=('appStoreVersionLocalizations', localization))
    forget_pictures(api, have, set(sent.values()) | gone, removed)


def forget_pictures(api, have, settled, removed):
    """Takes out of the app's asset library the pictures that this script sent earlier and that are
    shown nowhere any more: a picture's name there ends with a mark of its content, so every picture
    that is drawn again goes up as a new one, and the watch's are new with every run of the tests
    (their clock is the simulator's: `simctl status_bar` cannot set a watch's). A picture that any
    version still shows, one that somebody else put there, and one whose places Apple does not list
    in full are left alone.
    have: the library's pictures as they were before this run. settled: the ones this run shows or
    has taken out already. removed: the places this run took pictures out of."""
    for image in have:
        places = ((image.get('relationships') or {}).get('placements') or {})
        listed, total = places.get('data'), ((places.get('meta') or {}).get('paging') or {}).get('total')
        if (image['id'] in settled or not OURS.fullmatch(a(image).get('referenceName') or '') or not isinstance(listed, list)
                or (total is not None and total != len(listed)) or {p['id'] for p in listed} - removed):
            continue
        try:
            api.call('DELETE', f'/v1/appAssetLibraryImages/{image["id"]}', ok=(204, 404))  # doc: delete-v1-appassetlibraryimages-_id_
        except Problem as why:  # tidying up: no reason to stop what was asked for
            print(f'Apple keeps {a(image).get("referenceName")} in the library: {why}')


def set_price_free(api, app, base):
    # doc: get-v1-apps-_id_-apppricepoints
    points, _ = api.rows(q(f'/v1/apps/{app}/appPricePoints', {'filter[territory]': base, 'limit': 200}))
    free = next((p for p in points if float(a(p).get('customerPrice') or 1) == 0), None)
    if not free:
        raise Problem(f'Apple lists no free price for {base}.')
    # doc: post-v1-apppriceschedules
    api.call('POST', '/v1/appPriceSchedules', {
        'data': {'type': 'appPriceSchedules', 'relationships': {
            'app': {'data': {'type': 'apps', 'id': app}},
            'baseTerritory': {'data': {'type': 'territories', 'id': base}},
            'manualPrices': {'data': [{'type': 'appPrices', 'id': '${free}'}]}}},
        'included': [{'type': 'appPrices', 'id': '${free}', 'attributes': {'startDate': None},
                      'relationships': {'appPricePoint': {'data': {'type': 'appPricePoints', 'id': free['id']}}}}]})


def make_available_everywhere(api, app):
    territories, _ = api.rows(q('/v1/territories', {'limit': 200}))  # doc: get-v1-territories
    ids = [t['id'] for t in territories]
    # doc: post-v2-appavailabilities
    api.call('POST', '/v2/appAvailabilities', {
        'data': {'type': 'appAvailabilities', 'attributes': {'availableInNewTerritories': True}, 'relationships': {
            'app': {'data': {'type': 'apps', 'id': app}},
            'territoryAvailabilities': {'data': [{'type': 'territoryAvailabilities', 'id': '${' + t + '}'} for t in ids]}}},
        'included': [{'type': 'territoryAvailabilities', 'id': '${' + t + '}', 'attributes': {'available': True},
                      'relationships': {'territory': {'data': {'type': 'territories', 'id': t}}}} for t in ids]})


def with_apple(version):
    """What to say of a version that is in review or further, where nothing is changed or sent."""
    return (f'Version {a(version).get("versionString")} is with Apple already: {state(version)}.' if state(version) in WITH_APPLE else
            f'Version {a(version).get("versionString")} is {state(version)}: it has been through review.')


def prepare(api, o):
    cfg = settings()
    o.version, o.build, o.release = read_submission(o.submission)
    s = look_app(api)
    app, primary = s['app']['id'], a(s['app']).get('primaryLocale')
    texts = read_listing(o.listing, primary)
    bad = too_long({primary: {'name': cfg['name']}})
    if bad:
        raise Problem('\n'.join(bad))
    pictures = read_pictures(o.pictures)
    mine = versions_of(s)
    version = next((v for v in mine if a(v).get('versionString') == o.version), None)
    if version and state(version) in WITH_APPLE | DONE:
        # Not an error: every push that changes the listing comes here, also while Apple reviews.
        print(f'{with_apple(version)} Nothing is changed: what is in ios/appstore goes to the next version.')
        return

    # doc: get-v1-builds
    builds, _ = api.rows(q('/v1/builds', {'filter[app]': app, 'filter[version]': o.build, 'filter[preReleaseVersion.version]': o.version,
                                         'filter[preReleaseVersion.platform]': PLATFORM, 'limit': 10}))
    if not builds:
        raise Problem(f'Apple has no build {o.build} of version {o.version} of the iPhone app. `status` lists the builds it has.')
    build = builds[0]
    if a(build).get('processingState') != 'VALID' or a(build).get('expired'):
        raise Problem(f'Build {o.build} cannot be submitted: it is {a(build).get("processingState")}{", and expired" if a(build).get("expired") else ""}.')

    if version and state(version) not in EDITABLE | DRAFT:
        raise Problem(f'Version {o.version} is {state(version)}: it cannot be changed.')
    # The copyright line is not among them: what Apple has stays.
    want = {'versionString': o.version, 'releaseType': o.release}
    # Apple keeps one version open at a time, and a new app record comes with one: that one is used.
    version = version or next((v for v in mine if state(v) in EDITABLE | DRAFT), None)
    if version:
        api.put('appStoreVersions', version, want)  # doc: patch-v1-appstoreversions-_id_
        attached = api.one(f'/v1/appStoreVersions/{version["id"]}/build')  # doc: get-v1-appstoreversions-_id_-build
        if not attached or attached['id'] != build['id']:
            # doc: patch-v1-appstoreversions-_id_-relationships-build
            api.call('PATCH', f'/v1/appStoreVersions/{version["id"]}/relationships/build', {'data': {'type': 'builds', 'id': build['id']}})
    else:
        # doc: post-v1-appstoreversions
        version = api.make('appStoreVersions', {'platform': PLATFORM, **want}, app=('apps', app), build=('builds', build['id']))
        if api.dry:
            print('A dry run cannot see what Apple fills in when it makes the version, so the requests below are the most there can be.')
    if a(build).get('usesNonExemptEncryption') is None and cfg.get('usesNonExemptEncryption') is False:
        # The apps' Info.plist says the same (ITSAppUsesNonExemptEncryption in ios/project.yml). doc: patch-v1-builds-_id_
        api.change('builds', build['id'], {'usesNonExemptEncryption': False})

    info = s['info']
    if not info:
        raise Problem('Apple shows no app information record for the app.')
    if related(info, 'primaryCategory').get('id') != cfg['primaryCategory']:
        api.change('appInfos', info['id'], primaryCategory=('appCategories', cfg['primaryCategory']))  # doc: patch-v1-appinfos-_id_
    if s['age']:
        api.put('ageRatingDeclarations', s['age'], cfg['ageRating'])  # doc: patch-v1-ageratingdeclarations-_id_
    if not a(s['app']).get('contentRightsDeclaration'):
        api.change('apps', app, {'contentRightsDeclaration': cfg['contentRightsDeclaration']})  # doc: patch-v1-apps-_id_
    if cfg['price'] == 'free' and s['price'] != 0:
        set_price_free(api, app, cfg['baseTerritory'])

    look_version(api, s, version)
    first = first_version(s)  # Apple takes no "What's New" for an app's first version
    names = {a(n).get('locale'): n for n in s['names']}
    listed = {a(t).get('locale'): t for t in s['texts']}
    localizations = {}
    for language in texts:
        fields = {'names': {'name': cfg['name'], 'privacyPolicyUrl': cfg['privacyPolicyUrl']},
                  'texts': {'supportUrl': cfg['supportUrl'], 'marketingUrl': cfg['marketingUrl']}}
        for field, text in (texts.get(language) or {}).items():
            where, name, _, _ = TEXTS[field]
            if field == 'whats_new' and first:
                print(f"{language}: \"What's New\" is left out, because this is the app's first version.")
                continue
            fields[where][name] = text
        # doc: post-v1-appstoreversionlocalizations, patch-v1-appstoreversionlocalizations-_id_
        localizations[language] = api.put('appStoreVersionLocalizations', listed.get(language), {'locale': language, **fields['texts']},
                                          appStoreVersion=('appStoreVersions', version['id']))['id']
        if language not in names and not api.dry:  # with a new language Apple may make the record of its name itself
            names = {a(n).get('locale'): n for n in api.rows(q(f'/v1/appInfos/{info["id"]}/appInfoLocalizations', {'limit': 200}))[0]}
        # doc: post-v1-appinfolocalizations, patch-v1-appinfolocalizations-_id_
        api.put('appInfoLocalizations', names.get(language), {'locale': language, **fields['names']}, appInfo=('appInfos', info['id']))
    place_pictures(api, app, s['ref'], localizations, pictures)
    # Last, so that everything else is done if Apple refuses this one. Never changed once it exists.
    if not s['availability'] and cfg.get('availability'):
        make_available_everywhere(api, app)

    if api.dry:
        print(f'Dry run: {api.changes} requests would be sent. Nothing was changed.')
        return
    print(f'{api.changes} changes sent.' if api.changes else 'Nothing to change: Apple has all of it already.')
    report(look(api, o.version), cfg['ageRating'])


def wrong_release(version, have, want):
    """Why a version whose release type at Apple is `have` is not submitted when the submission file
    says `want`; None when they are the same. With any type but MANUAL, Apple's approval puts the app
    on the App Store with no further step by the owner (AFTER_APPROVAL at once, SCHEDULED on a set day)."""
    if have == want:
        return None
    if want == 'MANUAL':
        return (f'Apple has version {version} with the release type {have}: once approved, it would go on the App Store by itself, '
                'and the submission file says manual. `prepare` sets what the file says'
                + (': if after approval is meant, write after-approval on its third line.' if have == 'AFTER_APPROVAL' else '.'))
    return (f'the submission file says release {want}, but Apple has version {version} with the release type {have}. '
            '`prepare` sets what the file says.')


def other_items(api, draft, version):
    """What a submission that was put together but never sent holds besides this version, as
    sentences, and whether the version is in it already. Such a submission may have been started on
    Apple's website with something else in it, which would go to review along with the app."""
    # doc: get-v1-reviewsubmissions-_id_-items
    items, _ = api.rows(q(f'/v1/reviewSubmissions/{draft["id"]}/items', {'include': 'appStoreVersion', 'limit': 200}))
    others, there = [], False
    for item in items:
        if a(item).get('state') == 'REMOVED':
            continue
        if related(item, 'appStoreVersion').get('id') == version['id']:
            there = True
            continue
        kinds = [name for name in (item.get('relationships') or {}) if related(item, name).get('id')]
        others.append(f'{" and ".join(kinds) or "something that is not this version"} ({a(item).get("state") or "no state"})')
    return others, there


def moment(text):
    """A time as Apple or git writes it (2026-12-30T10:00:00+01:00, ...00.000Z, ...+0000); None when it is none."""
    text = re.sub(r'([+-]\d\d)(\d\d)$', r'\1:\2', re.sub(r'[Zz]$', '+00:00', (text or '').strip()))
    try:
        at = datetime.datetime.fromisoformat(text)
    except ValueError:
        return None
    return at if at.tzinfo else None


def handed_in_since(s, version, since):
    """The review submissions with this version in them that were sent at `since` or later, newest
    first. One whose time or version Apple does not say counts, so that in doubt nothing is sent twice."""
    found = []
    for r in s['sent']:
        if a(r).get('state') == 'READY_FOR_REVIEW':  # put together and never sent
            continue
        held = ((r.get('relationships') or {}).get('appStoreVersionForReview') or {})
        if 'data' in held and (held['data'] or {}).get('id') != version['id']:
            continue
        sent = moment(a(r).get('submittedDate'))
        if sent is None or sent >= since:
            found.append((sent or since, r))
    return [r for _, r in sorted(found, key=lambda pair: pair[0], reverse=True)]


def submit(api, o):
    o.version, o.build, o.release = read_submission(o.submission)
    # The time of the commit this run is for (SINCE; ios-submit.yml takes it from git). It is what
    # tells a run that is started again from a new change to the file: see below.
    since = moment(os.environ.get('SINCE'))
    if since is None and not api.dry:
        raise Problem(f'Not submitted. The time of the commit that names version {o.version} is not given, or is no time (SINCE): '
                      'without it nobody can tell whether this change was handed in already.')
    # Asked once more at the moment of handing in (`plan` asked when the run began): the job may have
    # waited for an approval, or been started again alone, long after the rest of its run.
    master, folder = os.environ.get('MASTER', ''), pathlib.Path(o.submission).resolve().parent
    if master and stale(folder, master):
        raise Problem(f'Not submitted. Master no longer has in {folder.name}, or as {pathlib.Path(__file__).name}, what this run\'s commit has: '
                      f'a newer change was merged since. If version {o.version} is still to be handed in, merge a new change to '
                      f'{pathlib.Path(o.submission).name}: ios/appstore/README.md says how (a fourth line `attempt 2`).')
    s = look(api, o.version)
    version = s['version']
    if not version:
        raise Problem(f'Not submitted. Apple has no version {o.version} of the iPhone app: `prepare` makes it.')
    # In review or further: said, and nothing sent. A workflow that runs again never hands a version
    # in twice, and nothing here ever takes one back from review.
    if state(version) in WITH_APPLE | DONE:
        print(f'{with_apple(version)} Nothing sent.')
        return
    # Apple no longer has it: it was taken out of review on Apple's website, or rejected. If it went
    # to review after this run's commit, then this change to the file was handed in already, and the
    # run was started again. Handing it in once more is a new change to the file.
    earlier = handed_in_since(s, version, since) if since else []
    if earlier:
        sent = a(earlier[0]).get('submittedDate')
        print(f'Version {o.version} was handed in for this change to {pathlib.Path(o.submission).name} already, '
              + (f'on {sent[:10]}' if moment(sent) else 'in a submission that Apple gives no time for, so that it counts')
              + f' (that submission is {a(earlier[0]).get("state")} now, and the version {state(version)}). Nothing sent. '
              'To hand it in once more, merge a new change to the file: ios/appstore/README.md says how.')
        return
    # Said and checked before anything is sent, in a dry run too. What counts is what Apple has, not
    # what `prepare` was last asked for: it may have been changed since, on Apple's website.
    release, build = a(version).get('releaseType'), s['build']
    print(f'Version {o.version}: {state(version)}, release {release}, build {a(build).get("version") if build else "none"}.')
    why = []
    if build and a(build).get('version') != o.build:
        why.append(f'Apple has build {a(build).get("version")} attached to version {o.version}, and the submission file names build {o.build}: '
                   '`prepare` attaches the build that the file names.')
    wrong = wrong_release(o.version, release, o.release)
    if wrong:
        why.append(wrong[0].upper() + wrong[1:])
    stop, _ = blocks(s, settings()['ageRating'])
    if stop:
        why += [f'Version {o.version} still lacks:'] + [f'- {line}' for line in stop]
    busy = [a(r).get('state') for r in s['submissions'] if a(r).get('state') != 'READY_FOR_REVIEW']
    if busy:
        why.append(f'Apple still has an earlier submission of the iPhone app ({", ".join(busy)}).')
    drafts = [r for r in s['submissions'] if a(r).get('state') == 'READY_FOR_REVIEW']
    if len(drafts) > 1:
        why.append(f'Apple has {len(drafts)} submissions of the iPhone app that were put together and never sent: '
                   'remove them on App Store Connect (the app\'s page, App Review).')
    # A single submission that was put together but never sent is used again, when it holds nothing else.
    draft, there = (drafts[0] if len(drafts) == 1 else None), False
    if draft:
        others, there = other_items(api, draft, version)
        print(f'A submission that was never sent is there already ({draft["id"]}); it holds '
              + ('this version' if there else 'not this version') + ''.join(f', and {x}' for x in others) + '.')
        if others:
            why.append('The submission that was never sent holds more than this version (' + '; '.join(others) + '), and it would '
                       'all go to review together: remove it on App Store Connect (the app\'s page, App Review).')
    if why:  # all said at once, so that one more run can put all of it right
        raise Problem('\n'.join(['Not submitted.'] + why))
    if not draft:
        draft = api.make('reviewSubmissions', {'platform': PLATFORM}, app=('apps', s['app']['id']))  # doc: post-v1-reviewsubmissions
    if not there:
        # doc: post-v1-reviewsubmissionitems. The version's pictures go to review with it.
        api.call('POST', '/v1/reviewSubmissionItems', {'data': {'type': 'reviewSubmissionItems', 'relationships': {
            'reviewSubmission': {'data': {'type': 'reviewSubmissions', 'id': draft['id']}},
            'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': version['id']}}}}})
    sent = api.change('reviewSubmissions', draft['id'], {'submitted': True})  # doc: patch-v1-reviewsubmissions-_id_
    if api.dry:
        print(f'Dry run: {api.changes} requests would be sent. Nothing was submitted.')
        return
    now = api.call('GET', f'/v1/appStoreVersions/{version["id"]}')['data']  # doc: get-v1-appstoreversions-_id_
    print(f'Submitted. Review submission: {a(sent.get("data")).get("state")}. Version {o.version}: {state(now)}, '
          f'release {a(now).get("releaseType")}, build {o.build}.')


def status(api, o):
    if o.submission and pathlib.Path(o.submission).is_file():
        o.version = read_submission(o.submission)[0]
    s = look(api, o.version)
    if o.version and not s['version']:
        s = look(api)
        if s['version']:
            print(f'Apple has no version {o.version} of the iPhone app yet. This is the one that is open, '
                  f'{a(s["version"]).get("versionString")}, which `prepare` would rename:')
    report(s, settings()['ageRating'])


def at_commit(path, commit):
    """The file's bytes at a commit; None when it was not there; False when the commit is not known here."""
    folder = str(path.resolve().parent)
    known = re.fullmatch(r'[0-9a-f]{40}', commit or '') and set(commit) != {'0'} and subprocess.run(
        ['git', 'cat-file', '-e', f'{commit}^{{commit}}'], cwd=folder, capture_output=True).returncode == 0
    if not known:
        return False
    shown = subprocess.run(['git', 'show', f'{commit}:./{path.name}'], cwd=folder, capture_output=True)
    return shown.stdout if shown.returncode == 0 else None


def said_at(path, commit):
    """What the submission file said at a commit, as `parse_submission` reads it; None when it was not
    there or could not be read; False when the commit is not known here."""
    data = at_commit(path, commit)
    if data is None or data is False:
        return data
    try:
        return parse_submission(data.decode('utf-8'), path.name)
    except (Problem, UnicodeDecodeError):
        return None


def name_at(path, commit):
    """The name git has for a file, or for all that a folder holds, at a commit; None when it or the commit is not there."""
    path = pathlib.Path(path).resolve()
    folder, name = (path, '') if path.is_dir() else (path.parent, path.name)
    known = subprocess.run(['git', 'rev-parse', '--verify', '--quiet', f'{commit}:./{name}'], cwd=str(folder), capture_output=True, text=True)
    return known.stdout.strip() or None if known.returncode == 0 else None


def top(folder):
    """The repository a folder is in, or None."""
    found = subprocess.run(['git', 'rev-parse', '--show-toplevel'], cwd=str(folder), capture_output=True, text=True)
    return found.stdout.strip() or None if found.returncode == 0 else None


def stale(folder, master):
    """Is the listing folder, or this script, another at the commit master is at now than in this run's checkout?"""
    if not re.fullmatch(r'[0-9a-f]{40}', master) or name_at(folder, master) != name_at(folder, 'HEAD'):
        return True
    # The script too, when it is in the same repository as the listing (in the tests it need not be):
    # an old run started again would otherwise hand a version in by an older script's rules.
    script = pathlib.Path(__file__).resolve()
    return top(folder) is not None and top(folder) == top(script.parent) and name_at(script, master) != name_at(script, 'HEAD')


def plan(o):
    """What this push leads to, for ios-submit.yml: the step outputs `prepare` and `submit`."""
    path = pathlib.Path(o.submission)
    prepare = submit = False
    now = read_decision(path) if path.is_file() else None
    # What the file said at the commit master was at before the push (BEFORE: github.event.before),
    # from the environment: nothing that comes from outside is put into a command line. The push
    # changed the file when it now says another version, build, release type or attempt; spaces, line
    # ends or a `manual` written out change nothing, so tidying the file hands nothing in.
    before = said_at(path, os.environ.get('BEFORE', '')) if now else None
    changed = now is not None and before is not False and before != now
    # The commit master is at now (MASTER), when the workflow gives it. A run started again later, or
    # one that waited behind another, would otherwise put an older listing back over a newer one,
    # or hand in what an older file said.
    master, folder = os.environ.get('MASTER', ''), path.resolve().parent
    if master and stale(folder, master):
        why = (f'master no longer has in {folder.name}, or as {pathlib.Path(__file__).name}, what this run\'s commit has: '
               'a newer change was merged before this run got here, or this is an old run started again')
        if changed:
            # Red, and said plainly: the newer change's run sees the file unchanged and only prepares.
            raise Problem(f'Not handed in. This push changed {path.name} (version {now[0]}, build {now[1]}), but this run hands nothing in: {why}.\n'
                          f'If version {now[0]} is still to be handed in, merge a new change to {path.name}: '
                          'ios/appstore/README.md says how (a fourth line `attempt 2`).')
        print(f'::warning title=Nothing prepared::{why[0].upper()}{why[1:]}. Nothing is prepared from here; the newest change\'s run prepares.')
    elif now is None:
        print(f'There is no {path.name}: only `status` runs, which changes nothing. ios/appstore/README.md says how a version is handed in.')
    else:
        version, build, release, attempt = now
        prepare = True
        print(f'{path.name}: version {version}, build {build}, release {release}{f", attempt {attempt}" if attempt > 1 else ""}.')
        if before is False:
            print(f'::warning title=Not handed in::The commit before this push is not known here, so nobody can tell whether the push '
                  f'changed {path.name}. Version {version} is prepared and not handed in. To hand it in, merge a change to the file.')
        elif not changed:
            print(f'This push did not change what {path.name} says: version {version} is prepared at Apple, and not handed in.')
        else:
            submit = True
            print(f'This push changed what {path.name} says: version {version} is prepared at Apple and then handed to App Review with build {build}.')
    lines = f'prepare={str(prepare).lower()}\nsubmit={str(submit).lower()}\n'
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a', encoding='utf-8') as f:
            f.write(lines)
    else:
        print(lines, end='')


def main(args):
    def version(text):
        if not VERSION.fullmatch(text):
            raise argparse.ArgumentTypeError('a version is two or three numbers with dots, like 6.0.0')
        return text
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    commands = parser.add_subparsers(dest='command', required=True)
    c = commands.add_parser('status')
    c.add_argument('--version', type=version)
    c.add_argument('--submission')
    c = commands.add_parser('plan')
    c.add_argument('--submission', default=SUBMISSION)
    c = commands.add_parser('prepare')
    c.add_argument('--submission', default=SUBMISSION)
    c.add_argument('--listing', default=LISTING)
    c.add_argument('--pictures', action='append')
    c.add_argument('--dry-run', action='store_true')
    c = commands.add_parser('submit')
    c.add_argument('--submission', default=SUBMISSION)
    c.add_argument('--dry-run', action='store_true')
    o = parser.parse_args(args)
    with tempfile.TemporaryDirectory() as d:
        try:
            if o.command == 'plan':  # asks Apple nothing, and needs no key
                plan(o)
            else:
                {'status': status, 'prepare': prepare, 'submit': submit}[o.command](
                    Store(asc.secrets(os.environ), d, getattr(o, 'dry_run', False)), o)
        except Problem as p:
            for line in str(p).splitlines():
                print(f'::error::{line}')
            return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
