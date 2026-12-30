#!/usr/bin/env python3
"""Puts the iPhone app (with its widgets and Apple Watch app) up for App Store review through Apple's
App Store Connect API. Run by hand from .github/workflows/ios-submit.yml; ios-release.yml only
brings builds to TestFlight.

Usage: asc-submit.py status [--version V]
           Reads and prints everything a submission needs, and ends with what still blocks it.
           Changes nothing: safe at any time.
       asc-submit.py prepare --version V --build N [--listing FOLDER]... [--release manual|after-approval] [--dry-run]
           Makes Apple's version V (or renames the one still open), attaches build N, and sets the
           release type, category, age rating, free price, availability, URLs, texts and pictures.
           It sends only what differs, so a second run sends nothing.
       asc-submit.py submit --version V --confirm V [--release manual|after-approval] [--dry-run]
           Hands version V to App Review. Without --confirm naming the same version it refuses.
           It also refuses when the version's release type at Apple is not the one named here
           (manual when nothing is named), so that no approval publishes the app by surprise.
       --dry-run prints every request that would change something, and sends none of them.

What goes to Apple comes from two places:
  - ios/scripts/appstore-settings.json: the name, category, URLs, age rating answers, price and release type.
  - the folders given with --listing, which are not in this repository (rule
    store-materials-not-on-github); a later one's texts and pictures replace an earlier one's.
    Each is laid out as the store collection's `app-store` folder:
        subtitle.txt  keywords.txt  description.txt  promotional-text.txt  whats-new.txt  [name.txt]
            texts in the app's primary language (English); a name starting with `iphone-` is read
            too, and one starting with `mac-` is the Mac app's and is left alone
        <any folder>/1-....png ...
            pictures, shown in the order of their names; their size in pixels says which device
            they are for
        <language>/...    the same for another language, e.g. de-DE
    The copyright line is the environment variable COPYRIGHT (it holds a person's name).
  Apple's App Store has no Persian listing, so a `fa` folder is refused, not skipped in silence.

It never writes the review contact details or the App Privacy answers, and of the contact details it
prints only whether each is there.

Reads the same secrets as asc-key.py and never prints them. Every request is one that Apple
documents; the comment beside each names its page under
https://developer.apple.com/documentation/appstoreconnectapi/ (checked against version 4.6.1 of
Apple's OpenAPI file, December 2026).
"""
import argparse, hashlib, importlib.util, json, os, pathlib, re, struct, sys, tempfile, time, urllib.parse

HERE = pathlib.Path(__file__).parent
spec = importlib.util.spec_from_file_location('asc_sign', HERE / 'asc-sign.py')
sign = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sign)
asc, Problem = sign.asc, sign.Problem

# Beside the scripts and not in ios/ itself: a change to it is no change to an app, and ios.yml and
# macos.yml, which test the apps on Macs, leave ios/scripts out (rule ci-runs-what-changed).
SETTINGS = HERE / 'appstore-settings.json'
PLATFORM = 'IOS'
# States in which Apple lets a version's texts and pictures change (developer.apple.com/help/app-store-connect,
# "Manage your App Store assets"), the one where it sits in a submission that was not sent yet, and
# the ones where Apple has it.
EDITABLE = {'PREPARE_FOR_SUBMISSION', 'DEVELOPER_REJECTED', 'REJECTED', 'METADATA_REJECTED', 'INVALID_BINARY'}
DRAFT = {'READY_FOR_REVIEW'}
WITH_APPLE = {'WAITING_FOR_REVIEW', 'IN_REVIEW', 'ACCEPTED', 'PENDING_DEVELOPER_RELEASE', 'PENDING_APPLE_RELEASE',
              'PROCESSING_FOR_DISTRIBUTION', 'PROCESSING_FOR_APP_STORE'}
# text file -> (which of Apple's two records holds it, its name there, the most Apple takes, counted in).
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
WAIT = min(float(os.environ.get('ASC_WAIT', 5)), 5)  # seconds between two looks at a picture Apple is working on; 0 in the tests


def q(path, params):
    return path + '?' + urllib.parse.urlencode(params, safe='[],')


def shown(body):
    """A request's body for the log: long texts and lists cut short, and no copyright line (a person's name)."""
    def cut(name, v):
        if name == 'copyright' and v:
            return f'({len(v)} characters, not shown)'
        if isinstance(v, str) and len(v) > 70:
            return f'{v[:60]}… ({len(v)} characters)'
        if isinstance(v, dict):
            return {k: cut(k, x) for k, x in v.items()}
        if isinstance(v, list):
            return [cut(name, x) for x in v[:3]] + [f'… {len(v)} in all'] if len(v) > 12 else [cut(name, x) for x in v]
        return v
    return '' if body is None else ' ' + json.dumps(cut('', body), ensure_ascii=False)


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


# ---- The listing folder ---------------------------------------------------------------------------

def text_field(path):
    name = path.stem.lower().replace('-', '_').removeprefix('iphone_')
    return name if path.suffix.lower() == '.txt' and name in TEXTS else None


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


def listing_root(folder):
    """Where the texts are: a zip often wraps everything in one folder, and the whole store
    collection keeps Apple's part in `app-store`."""
    root = pathlib.Path(folder)
    if not root.is_dir():
        raise Problem(f'There is no listing folder {root.name}.')
    while True:
        inside = list(root.iterdir())
        if (root / 'app-store').is_dir():
            root = root / 'app-store'
        elif (len(inside) == 1 and inside[0].is_dir() and not LANGUAGE.fullmatch(inside[0].name)
              and not any(f.suffix.lower() in PICTURES for f in inside[0].iterdir())):  # a wrapper, not one device's pictures
            root = inside[0]
        else:
            return root


def read_listing(folders, primary):
    """({language: {field: text}}, {language: {folder name: (which listing, [pictures in order])}}).
    Texts and pictures directly in a listing folder are in the app's primary language; pictures
    there also serve every other language that brings none of its own. Of several listing folders a
    later one's texts and pictures replace an earlier one's."""
    def is_language(d):
        return bool(LANGUAGE.fullmatch(d.name)) and any(text_field(f) for f in d.iterdir())

    def read(folder, rank):
        fields = {text_field(f): f.read_text(encoding='utf-8').replace('\r\n', '\n').strip()
                  for f in sorted(folder.iterdir()) if f.is_file() and text_field(f)}
        sets = {d.name: (rank, sorted((f for f in d.iterdir() if f.suffix.lower() in PICTURES), key=in_order))
                for d in sorted(folder.iterdir()) if d.is_dir() and not is_language(d)}
        return fields, {name: found for name, found in sets.items() if found[1]}

    texts, pictures = {primary: {}}, {primary: {}}
    for rank, folder in enumerate(folders or []):
        root = listing_root(folder)
        for d in [root] + [d for d in sorted(root.iterdir()) if d.is_dir() and is_language(d)]:
            language = primary if d == root else d.name
            if language.split('-')[0] == 'fa':
                raise Problem("The listing has a Persian folder, but Apple's App Store has no Persian listing "
                              '(developer.apple.com/help/app-store-connect/reference/app-information/app-store-localizations). '
                              'Take the folder out: Persian text cannot be sent.')
            fields, own = read(d, rank)
            texts.setdefault(language, {}).update(fields)
            pictures.setdefault(language, {}).update(own)
    bad = too_long(texts)
    if bad:
        raise Problem('\n'.join(bad))
    return texts, {language: pictures[language] or pictures[primary] for language in texts}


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
    # doc: get-v1-reviewsubmissions
    s['submissions'] = [r for r in api.rows(q('/v1/reviewSubmissions', {'filter[app]': app, 'filter[platform]': PLATFORM, 'limit': 50}))[0]
                        if a(r).get('state') != 'COMPLETE']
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
        stop.append('the version has no copyright line')
    if state(v) in EDITABLE | DRAFT | WITH_APPLE and a(v).get('releaseType') != 'MANUAL':
        notes.append(f'version {a(v).get("versionString")} has the release type {a(v).get("releaseType")}: once Apple approves it, '
                     'it goes on the App Store by itself. `prepare` makes it MANUAL unless release says otherwise, and `submit` '
                     'refuses a version whose release type is not the one chosen for its run')
    primary = app.get('primaryLocale')
    if not s['texts']:
        stop.append('the version has no listing text in any language')
    for t in s['texts']:
        missing = [n for n in ('description', 'keywords', 'supportUrl') if not a(t).get(n)]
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
    if v and state(v) in WITH_APPLE:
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


def place_pictures(api, app, ref, localizations, pictures):
    """Each folder's pictures as the screenshots of its device, in each language, in the order of
    their names. A picture goes up once and is then placed wherever it is shown; one that Apple
    already has, by name, size and content, is not sent again. Screenshots of devices that the
    listing has no folder for stay as they are."""
    if not any(pictures.values()):
        return
    library = api.one(f'/v1/apps/{app}/assetLibrary')  # doc: get-v1-apps-_id_-assetlibrary
    if not library:
        raise Problem('Apple shows no asset library for the app, so pictures cannot be sent.')
    # doc: get-v1-appassetlibraries-_id_-images
    have, _ = api.rows(q(f'/v1/appAssetLibraries/{library["id"]}/images', {'filter[category]': 'APP_SCREENSHOTS_AND_PREVIEWS', 'limit': 200}))
    sent, groups = {}, {}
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
            name = f'{f.name} {width}x{height} {hashlib.sha256(f.read_bytes()).hexdigest()[:12]}'
            if name not in sent:
                same = [i for i in have if a(i).get('referenceName') == name]
                good = [i for i in same if a(i).get('state') not in ('AWAITING_UPLOAD', 'FAILED', 'ARCHIVED')]
                for i in ([] if good else same):
                    if a(i).get('state') in ('AWAITING_UPLOAD', 'FAILED'):  # left by a run that was cut off
                        api.call('DELETE', f'/v1/appAssetLibraryImages/{i["id"]}', ok=(204, 404))  # doc: delete-v1-appassetlibraryimages-_id_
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


def prepare(api, o):
    cfg = settings()
    s = look_app(api)
    app, primary = s['app']['id'], a(s['app']).get('primaryLocale')
    texts, pictures = read_listing(o.listing, primary)

    # doc: get-v1-builds
    builds, _ = api.rows(q('/v1/builds', {'filter[app]': app, 'filter[version]': o.build, 'filter[preReleaseVersion.version]': o.version,
                                         'filter[preReleaseVersion.platform]': PLATFORM, 'limit': 10}))
    if not builds:
        raise Problem(f'Apple has no build {o.build} of version {o.version} of the iPhone app. `status` lists the builds it has.')
    build = builds[0]
    if a(build).get('processingState') != 'VALID' or a(build).get('expired'):
        raise Problem(f'Build {o.build} cannot be submitted: it is {a(build).get("processingState")}{", and expired" if a(build).get("expired") else ""}.')

    mine = versions_of(s)
    version = next((v for v in mine if a(v).get('versionString') == o.version), None)
    if version and state(version) not in EDITABLE | DRAFT:
        raise Problem(f'Version {o.version} is {state(version)}: it cannot be changed any more.')
    want = {'versionString': o.version, 'releaseType': o.release}
    copyright = os.environ.get('COPYRIGHT', '').strip().lstrip('©').strip()  # Apple adds the sign itself
    if copyright:
        want['copyright'] = copyright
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
    first = all(v['id'] == version['id'] for v in mine)  # Apple takes no "What's New" for an app's first version
    names = {a(n).get('locale'): n for n in s['names']}
    listed = {a(t).get('locale'): t for t in s['texts']}
    localizations = {}
    for language in texts or {primary: {}}:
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
    """Why a version whose release type at Apple is `have` is not submitted by a run that says `want`;
    None when they are the same. With any type but MANUAL, Apple's approval puts the app on the App
    Store with no further step by the owner (AFTER_APPROVAL at once, SCHEDULED on a set day)."""
    if have == want:
        return None
    if want == 'MANUAL':
        return (f'Not submitted. Apple has version {version} with the release type {have}: once approved, it would go on the '
                'App Store by itself.\nRun `prepare` again with release manual'
                + (', or, if that is meant, submit with --release after-approval (in the workflow: release).'
                   if have == 'AFTER_APPROVAL' else '.'))
    return (f'Not submitted. This run says release {want}, but Apple has version {version} with the release type {have}.\n'
            'Run `prepare` with --release after-approval first, or submit with release manual.')


def submit(api, o):
    if not o.dry_run and o.confirm != o.version:
        raise Problem(f'Not submitted. To hand version {o.version} to App Review, give --confirm {o.version} as well.')
    s = look(api, o.version)
    version = s['version']
    if not version:
        raise Problem(f'Apple has no version {o.version} of the iPhone app. Run `prepare` first.')
    if state(version) in WITH_APPLE:
        print(f'Version {o.version} is with Apple already: {state(version)}. Nothing sent.')
        return
    # Said and checked before anything is sent, in a dry run too. What counts is what Apple has, not
    # what `prepare` was last asked for: it may have run with another choice, or only as a dry run.
    release = a(version).get('releaseType')
    print(f'Version {o.version}: {state(version)}, release {release}.')
    wrong = wrong_release(o.version, release, o.release)
    stop, _ = blocks(s, settings()['ageRating'])
    if stop or wrong:  # both said at once, so that one more run of `prepare` can put both right
        raise Problem('\n'.join(([wrong] if wrong else []) + (
            [f'Not submitted. Version {o.version} still lacks:'] + [f'- {line}' for line in stop] if stop else [])))
    busy = [a(r).get('state') for r in s['submissions'] if a(r).get('state') != 'READY_FOR_REVIEW']
    if busy:
        raise Problem(f'Not submitted: Apple still has an earlier submission of the iPhone app ({", ".join(busy)}).')
    # A submission that was put together but never sent is used again.
    draft = next(iter(s['submissions']), None)
    if not draft:
        draft = api.make('reviewSubmissions', {'platform': PLATFORM}, app=('apps', s['app']['id']))  # doc: post-v1-reviewsubmissions
    # doc: get-v1-reviewsubmissions-_id_-items
    items, _ = api.rows(q(f'/v1/reviewSubmissions/{draft["id"]}/items', {'include': 'appStoreVersion', 'limit': 200}))
    if version['id'] not in [related(i, 'appStoreVersion').get('id') for i in items]:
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
          f'release {a(now).get("releaseType")}.')


def status(api, o):
    s = look(api, o.version)
    if o.version and not s['version']:
        s = look(api)
        if s['version']:
            print(f'Apple has no version {o.version} of the iPhone app yet. This is the one that is open, '
                  f'{a(s["version"]).get("versionString")}, which `prepare` would rename:')
    report(s, settings()['ageRating'])


def main(args):
    def version(text):
        if not re.fullmatch(r'\d+(\.\d+){1,2}', text):
            raise argparse.ArgumentTypeError('a version is two or three numbers with dots, like 6.0.0')
        return text

    def build(text):
        if not re.fullmatch(r'\d+', text):
            raise argparse.ArgumentTypeError('a build is a number')
        return text
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    commands = parser.add_subparsers(dest='command', required=True)
    c = commands.add_parser('status')
    c.add_argument('--version', type=version)
    c = commands.add_parser('prepare')
    c.add_argument('--version', type=version, required=True)
    c.add_argument('--build', type=build, required=True)
    c.add_argument('--listing', action='append')
    c.add_argument('--release', choices=['manual', 'after-approval'])
    c.add_argument('--dry-run', action='store_true')
    c = commands.add_parser('submit')
    c.add_argument('--version', type=version, required=True)
    c.add_argument('--confirm')
    c.add_argument('--release', choices=['manual', 'after-approval'])
    c.add_argument('--dry-run', action='store_true')
    o = parser.parse_args(args)
    if o.command in ('prepare', 'submit'):
        # MANUAL: approval does not put the app on the App Store by itself; the owner releases it.
        # `prepare` sets what is named here, and `submit` refuses a version that has something else.
        o.release = {'manual': 'MANUAL', 'after-approval': 'AFTER_APPROVAL', None: settings()['releaseType']}[o.release]
    with tempfile.TemporaryDirectory() as d:
        try:
            {'status': status, 'prepare': prepare, 'submit': submit}[o.command](
                Store(asc.secrets(os.environ), d, getattr(o, 'dry_run', False)), o)
        except Problem as p:
            for line in str(p).splitlines():
                print(f'::error::{line}')
            return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
