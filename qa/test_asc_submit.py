"""ios/scripts/asc-submit.py: the way from a build in TestFlight to App Review, against a stand-in for
Apple's API that keeps an app record as it is before its first submission. No Apple account is
involved. The listing texts here are made up; the real ones are in ios/appstore and have their own
test at the end."""
import datetime, http.server, importlib.util, json, os, pathlib, re, shutil, struct, subprocess, sys, threading, urllib.parse, zlib
import pytest
from test_asc_key import ISSUER, KEY, TEAM, new_key

ROOT = pathlib.Path(__file__).parent.parent
SCRIPT = ROOT / 'ios/scripts/asc-submit.py'
SETTINGS = json.loads((ROOT / 'ios/appstore/settings.json').read_text())
APP = 'org.gahshomar.Gahshomar'
# Stand-ins, not anybody's: the tests only look for them in what is printed.
CONTACT = {'contactFirstName': 'Givenname', 'contactLastName': 'Familyname', 'contactPhone': '+10000000000',
           'contactEmail': 'review-contact@example.invalid', 'notes': 'Nothing to sign in to.', 'demoAccountRequired': False}
# Typed on Apple's website by the owner; nothing here writes or prints it.
COPYRIGHT = '2026 Holder Of The Rights'
WITH_APPLE = ('WAITING_FOR_REVIEW', 'IN_REVIEW', 'ACCEPTED', 'PENDING_DEVELOPER_RELEASE', 'PENDING_APPLE_RELEASE', 'PROCESSING_FOR_DISTRIBUTION')
DONE = ('READY_FOR_DISTRIBUTION', 'REPLACED_WITH_NEW_VERSION')


def group(id, page, display):
    return {'placementProfileGroupId': id, 'platform': page, 'displayClassId': display}


def size(id, width, height):
    return {'specId': id, 'dimensions': {'minWidth': width, 'maxWidth': width, 'minHeight': height, 'maxHeight': height},
            'compatiblePlacementTypes': ['APP_SCREENSHOT'], 'alphaAllowed': False}


# Apple's reference data, in its documented form. Only the first and the last group's names are in
# Apple's documentation; the script reads all of them from here, as Apple asks.
FITS = {'IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE': ['s1320'], 'IPHONE_DYNAMIC_ISLAND_MEDIUM_PROFILE': ['s1206', 's1179'],
        'IPAD_13_PROFILE': ['s2752', 's2064', 's2048'], 'IPAD_129_PROFILE': ['s2048'], 'WATCH_SERIES_10_PROFILE': ['s416'],
        'MAC_PROFILE': ['s2880']}
REF = {
    'features': [{'featureId': 'APP_STORE_VERSIONS', 'placementPolicies': [
        {'placementType': 'APP_SCREENSHOT', 'groupLimits': [{'groupIds': list(FITS), 'maxCount': 3}]}]}],
    'placementProfileGroups': [
        group('IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE', 'IPHONE_APP_STORE', 'IPHONE_DYNAMIC_ISLAND_LARGE_DISPLAY'),
        group('IPHONE_DYNAMIC_ISLAND_MEDIUM_PROFILE', 'IPHONE_APP_STORE', 'IPHONE_DYNAMIC_ISLAND_MEDIUM_DISPLAY'),
        group('IPAD_13_PROFILE', 'IPAD_APP_STORE', 'IPAD_13_DISPLAY'), group('IPAD_129_PROFILE', 'IPAD_APP_STORE', 'IPAD_129_DISPLAY'),
        group('WATCH_SERIES_10_PROFILE', 'WATCH_APP_STORE', 'WATCH_SERIES_10'), group('MAC_PROFILE', 'MAC_APP_STORE', 'DEFAULT')],
    'imageSpecs': [size('s1320', 1320, 2868), size('s1206', 1206, 2622), size('s1179', 1179, 2556), size('s2752', 2752, 2064),
                   size('s2064', 2064, 2752), size('s2048', 2048, 2732), size('s416', 416, 496), size('s2880', 2880, 1800)],
    'placementTypes': [{'placementTypeId': 'APP_SCREENSHOT', 'acceptsAssetCategories': ['APP_SCREENSHOTS_AND_PREVIEWS'],
                        'specMappings': [{'placementGroupId': g, 'specs': s} for g, s in FITS.items()]}]}


# What a review submission can hold, besides a version of the app (two of the kinds Apple documents).
KINDS = {'appStoreVersion': 'appStoreVersions', 'appCustomProductPageVersion': 'appCustomProductPageVersions', 'appEvent': 'appEvents'}


def png(width, height, seed=0, colour=2):
    """The start of a PNG of this size; `colour` 6 has transparency."""
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
    return (b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, colour, 0, 0, 0))
            + chunk(b'IDAT', zlib.compress(bytes([seed]) * 4000)) + chunk(b'IEND', b''))


def row(kind, id, attributes, **related):
    r = {'type': kind, 'id': id, 'attributes': {k: v for k, v in attributes.items() if not k.startswith('_')}}
    if related:
        r['relationships'] = {name: {'data': {'type': to[0], 'id': to[1]} if to and to[1] else None} for name, to in related.items()}
    return r


class Apple:
    """The part of App Store Connect that the script uses, for an app that was never submitted."""

    def __init__(self):
        self.n, self.log = 100, []  # the ids it hands out are apart from the ones it starts with
        self.app = {'name': 'Gahshomar', 'bundleId': APP, 'primaryLocale': 'en-US', 'contentRightsDeclaration': None}
        # A new app record comes with a version 1.0; the Mac app shares the record.
        self.versions = {'v1': {'platform': 'IOS', 'versionString': '1.0', 'appVersionState': 'PREPARE_FOR_SUBMISSION',
                                'releaseType': 'AFTER_APPROVAL', 'copyright': None, '_build': None},
                         'mac': {'platform': 'MAC_OS', 'versionString': '6.0.0', 'appVersionState': 'PREPARE_FOR_SUBMISSION',
                                 'releaseType': 'MANUAL', 'copyright': None, '_build': None}}
        self.builds = {'b12': {'version': '12', '_train': '6.0.0', 'processingState': 'VALID', 'expired': False,
                               'usesNonExemptEncryption': False, 'expirationDate': '2027-03-28T10:00:00-07:00'},
                       'b11': {'version': '11', '_train': '6.0.0', 'processingState': 'VALID', 'expired': True,
                               'usesNonExemptEncryption': False, 'expirationDate': '2026-12-01T10:00:00-07:00'}}
        self.category = None
        self.age = dict.fromkeys(SETTINGS['ageRating'])
        self.names = {'n1': {'locale': 'en-US', 'name': 'Gahshomar', 'subtitle': None, 'privacyPolicyUrl': None}}
        self.texts = {'t1': {'locale': 'en-US', '_version': 'v1', 'description': None, 'keywords': None, 'promotionalText': None,
                             'whatsNew': None, 'supportUrl': None, 'marketingUrl': None}}
        self.review = dict(CONTACT)
        self.images, self.parts, self.placements, self.order = {}, {}, {}, {}
        self.price, self.territories, self.submissions = None, None, {}

    def id(self, kind):
        self.n += 1
        return f'{kind}{self.n}'

    def version(self, id):
        return row('appStoreVersions', id, self.versions[id])

    def image(self, id, places=False):
        i = self.images[id]
        r = row('appAssetLibraryImages', id, {**i, 'uploadOperations': [
            {'method': 'PUT', 'url': f'{self.url}/part/{id}/{o}', 'offset': o, 'length': n, 'requestHeaders': [{'name': 'Content-Type', 'value': 'image/png'}]}
            for o, n in ((0, i['fileSize'] // 2), (i['fileSize'] // 2, i['fileSize'] - i['fileSize'] // 2))] if i['state'] == 'AWAITING_UPLOAD' else None})
        if places:  # the places it is shown in come only when they are asked for
            shown = [p for p, v in self.placements.items() if v['image'] == id] + i.get('_elsewhere', [])
            r['relationships'] = {'placements': {'data': [{'type': 'appAssetLibraryPlacements', 'id': p} for p in shown[:50]],
                                                 'meta': {'paging': {'total': len(shown), 'limit': 50}}}}
        return r

    def submission(self, id):
        r = self.submissions[id]
        held = next((v for kind, v, _ in r['_items'] if kind == 'appStoreVersion'), None)
        return row('reviewSubmissions', id, r, appStoreVersionForReview=('appStoreVersions', held))

    def placement(self, id):
        p = self.placements[id]
        return row('appAssetLibraryPlacements', id, {'placementType': 'APP_SCREENSHOT', 'placementGroup': p['group'], 'mediaType': 'IMAGE',
                                                     'state': 'PARENT_PREPARE_FOR_SUBMISSION'}, image=('appAssetLibraryImages', p['image']))

    def answer(self, method, path, query, body):
        data = (body or {}).get('data') or {}
        new, rel = (data.get('attributes') or {}, data.get('relationships') or {}) if isinstance(data, dict) else ({}, {})
        to = lambda name: rel[name]['data']['id']
        refused = lambda detail: (409, {'errors': [{'status': '409', 'code': 'ENTITY_ERROR', 'detail': detail}]})
        m = lambda pattern: re.fullmatch(pattern, path)
        if method == 'GET':
            if path == '/v1/apps':
                return 200, {'data': [row('apps', 'other', {'bundleId': APP + 'X'}), row('apps', 'app', self.app)]}
            if path == '/v1/apps/app':
                return 200, {'data': row('apps', 'app', self.app)}
            if path == '/v1/apps/app/appStoreVersions':
                return 200, {'data': [self.version(v) for v in self.versions]}
            if x := m('/v1/appStoreVersions/(\\w+)'):
                return 200, {'data': self.version(x[1])}
            if x := m('/v1/appStoreVersions/(\\w+)/build'):
                b = self.versions[x[1]]['_build']
                return 200, {'data': row('builds', b, self.builds[b]) if b else None}
            if path == '/v1/builds':
                found = [b for b, v in self.builds.items() if query.get('filter[version]', v['version']) == v['version']
                         and query.get('filter[preReleaseVersion.version]', v['_train']) == v['_train']]
                return 200, {'data': [row('builds', b, self.builds[b], preReleaseVersion=('preReleaseVersions', 'train')) for b in found],
                             'included': [row('preReleaseVersions', 'train', {'version': '6.0.0', 'platform': 'IOS'})]}
            if path == '/v1/apps/app/appInfos':
                return 200, {'data': [row('appInfos', 'info', {'state': 'PREPARE_FOR_SUBMISSION', 'appStoreAgeRating': None},
                                          primaryCategory=('appCategories', self.category))]}
            if path == '/v1/appInfos/info/ageRatingDeclaration':
                return 200, {'data': row('ageRatingDeclarations', 'age', self.age)}
            if path == '/v1/appInfos/info/appInfoLocalizations':
                return 200, {'data': [row('appInfoLocalizations', n, v) for n, v in self.names.items()]}
            if x := m('/v1/appStoreVersions/(\\w+)/appStoreVersionLocalizations'):
                return 200, {'data': [row('appStoreVersionLocalizations', t, v) for t, v in self.texts.items() if v['_version'] == x[1]]}
            if x := m('/v1/appStoreVersionLocalizations/(\\w+)/placements'):
                assert query['sort'] == 'placementGroupPosition' and query['filter[placementType]'] == 'APP_SCREENSHOT'
                found = [p for (t, g), order in sorted(self.order.items()) for p in order
                         if t == x[1] and query.get('filter[placementGroup]', g) == g]
                return 200, {'data': [self.placement(p) for p in found],
                             'included': [self.image(i) for i in sorted({self.placements[p]['image'] for p in found})]}
            if m('/v1/appStoreVersions/\\w+/appStoreReviewDetail'):
                return (200, {'data': row('appStoreReviewDetails', 'review', self.review)}) if self.review else (404, {'errors': [{'code': 'NOT_FOUND'}]})
            if path == '/v1/apps/app/appPriceSchedule':
                return (200, {'data': row('appPriceSchedules', 'app', {})}) if self.price else (404, {'errors': [{'code': 'NOT_FOUND'}]})
            if path == '/v1/appPriceSchedules/app/manualPrices':
                return 200, {'data': [row('appPrices', 'now', {'startDate': None, 'endDate': None}, appPricePoint=('appPricePoints', self.price))],
                             'included': [row('appPricePoints', self.price, {'customerPrice': {'free': '0.0', 'paid': '0.99'}[self.price]})]}
            if path == '/v1/apps/app/appPricePoints':
                assert query['filter[territory]'] == 'USA'
                return 200, {'data': [row('appPricePoints', 'paid', {'customerPrice': '0.99'}), row('appPricePoints', 'free', {'customerPrice': '0.0'})]}
            if path == '/v1/apps/app/appAvailabilityV2':
                return (200, {'data': row('appAvailabilities', 'everywhere', {'availableInNewTerritories': True})}) if self.territories else (404, {})
            if path == '/v2/appAvailabilities/everywhere/territoryAvailabilities':
                return 200, {'data': [row('territoryAvailabilities', t, {'available': True, 'contentStatuses': ['AVAILABLE']}) for t in self.territories]}
            if path == '/v1/territories':  # in two pages
                if 'cursor' in query:
                    return 200, {'data': [row('territories', 'DEU', {})], 'links': {}}
                return 200, {'data': [row('territories', 'USA', {}), row('territories', 'CAN', {})],
                             'links': {'next': f'{self.url}/v1/territories?cursor=2&limit=200'}}
            if path == '/v1/reviewSubmissions':
                assert query['filter[app]'] == 'app' and query['filter[platform]'] == 'IOS' and query['include'] == 'appStoreVersionForReview'
                return 200, {'data': [self.submission(r) for r in self.submissions]}
            if x := m('/v1/reviewSubmissions/(\\w+)/items'):
                assert query['include'] == 'appStoreVersion'
                return 200, {'data': [row('reviewSubmissionItems', f'item{i}', {'state': state}, **{kind: (KINDS[kind], id)})
                                      for i, (kind, id, state) in enumerate(self.submissions[x[1]]['_items'])]}
            if path == '/v1/appAssetLibraryRefData':
                return 200, {'data': [row('appAssetLibraryRefData', 'ref', REF)]}
            if path == '/v1/apps/app/assetLibrary':
                return 200, {'data': row('appAssetLibraries', 'library', {})}
            if path == '/v1/appAssetLibraries/library/images':
                assert query['include'] == 'placements'
                return 200, {'data': [self.image(i, places=True) for i in self.images]}
            if x := m('/v1/appAssetLibraryImages/(\\w+)'):
                i = self.images[x[1]]
                if i['state'] == 'UPLOAD_COMPLETE':  # Apple needs a moment
                    i['_asked'] = i.get('_asked', 0) + 1
                    if i['_asked'] > 1:
                        i['state'] = 'FAILED' if b'bad' in i['fileName'].encode() else 'PREPARE_FOR_SUBMISSION'
                        i['stateDetails'] = [{'code': 'IMAGE_BAD', 'description': 'Not a picture'}] if i['state'] == 'FAILED' else None
                return 200, {'data': self.image(x[1])}
        if method == 'PATCH':
            if path == '/v1/apps/app':
                self.app.update(new)
            elif x := m('/v1/appStoreVersions/(\\w+)/relationships/build'):
                self.versions[x[1]]['_build'] = body['data']['id']
                return 204, None
            elif x := m('/v1/appStoreVersions/(\\w+)'):
                assert set(new) <= {'versionString', 'releaseType'}, new  # never the copyright line
                self.versions[x[1]].update(new)
            elif x := m('/v1/builds/(\\w+)'):
                self.builds[x[1]].update(new)
            elif path == '/v1/appInfos/info':
                self.category = to('primaryCategory')
            elif path == '/v1/ageRatingDeclarations/age':
                assert set(new) <= set(self.age)
                self.age.update(new)
            elif x := m('/v1/appInfoLocalizations/(\\w+)'):
                assert 'locale' not in new
                self.names[x[1]].update(new)
            elif x := m('/v1/appStoreVersionLocalizations/(\\w+)'):
                assert 'locale' not in new
                if 'whatsNew' in new and sum(v['platform'] == 'IOS' for v in self.versions.values()) == 1:
                    return refused("The attribute 'whatsNew' cannot be edited for the first version")
                self.texts[x[1]].update(new)
            elif x := m('/v1/appAssetLibraryImages/(\\w+)'):
                assert new == {'uploaded': True}  # no checksum in the asset library
                i = self.images[x[1]]
                if len(b''.join(self.parts[x[1]][o] for o in sorted(self.parts.get(x[1], {})))) != i['fileSize']:
                    return refused('The bytes received do not match fileSize')
                i['state'] = 'UPLOAD_COMPLETE'
            elif x := m('/v1/reviewSubmissions/(\\w+)'):
                assert new == {'submitted': True}  # and never `canceled`
                r = self.submissions[x[1]]
                assert r['state'] == 'READY_FOR_REVIEW'
                r.update(state='WAITING_FOR_REVIEW', submittedDate=datetime.datetime.now(datetime.timezone.utc).isoformat(timespec='milliseconds'))
                for kind, v, _ in r['_items']:
                    if kind == 'appStoreVersion':
                        self.versions[v]['appVersionState'] = 'WAITING_FOR_REVIEW'
                return 200, {'data': self.submission(x[1])}
            else:
                raise AssertionError((method, path))
            return 200, {'data': {}}
        if method == 'DELETE':
            if x := m('/v1/appAssetLibraryPlacements/(\\w+)'):
                p = self.placements.pop(x[1])
                self.order[p['text'], p['group']].remove(x[1])
                return 204, None
            if x := m('/v1/appAssetLibraryImages/(\\w+)'):
                if any(p['image'] == x[1] for p in self.placements.values()) or self.images[x[1]].get('_elsewhere') or self.images[x[1]].get('_kept'):
                    return refused('The asset cannot be deleted while placements still use it.')
                del self.images[x[1]]
                return 204, None
        if method == 'POST':
            kind = data['type']
            assert path == ('/v2/' if kind == 'appAvailabilities' else '/v1/') + kind
            if kind == 'appStoreVersions':
                if any(v['platform'] == new['platform'] and v['appVersionState'] == 'PREPARE_FOR_SUBMISSION' for v in self.versions.values()):
                    return refused('You cannot create a new version of the App in the current state.')
                assert 'copyright' not in new
                id = self.id('v')
                self.versions[id] = {'appVersionState': 'PREPARE_FOR_SUBMISSION', 'copyright': None, **new, '_build': to('build')}
                self.texts[self.id('t')] = {**self.texts['t1'], '_version': id}  # Apple carries the texts over
                return 201, {'data': self.version(id)}
            if kind == 'appInfoLocalizations':
                id = self.id('n')
                self.names[id] = {'subtitle': None, 'privacyPolicyUrl': None, **new}
                return 201, {'data': row(kind, id, self.names[id])}
            if kind == 'appStoreVersionLocalizations':
                id = self.id('t')
                self.texts[id] = {**dict.fromkeys(self.texts['t1']), **new, '_version': to('appStoreVersion')}
                return 201, {'data': row(kind, id, self.texts[id])}
            if kind == 'appPriceSchedules':
                price, = body['included']
                assert rel['manualPrices']['data'] == [{'type': 'appPrices', 'id': price['id']}] and to('baseTerritory') == 'USA'
                assert price['attributes'] == {'startDate': None}
                self.price = price['relationships']['appPricePoint']['data']['id']
                return 201, {'data': row(kind, 'app', {})}
            if kind == 'appAvailabilities':
                assert new == {'availableInNewTerritories': True} and to('app') == 'app'
                assert [t['id'] for t in rel['territoryAvailabilities']['data']] == [t['id'] for t in body['included']]
                self.territories = [t['relationships']['territory']['data']['id'] for t in body['included'] if t['attributes'] == {'available': True}]
                return 201, {'data': row(kind, 'everywhere', new)}
            if kind == 'appAssetLibraryImages':
                assert to('assetLibrary') == 'library' and new['category'] == 'APP_SCREENSHOTS_AND_PREVIEWS'
                id = self.id('i')
                self.images[id] = {**new, 'state': 'AWAITING_UPLOAD', 'stateDetails': None}
                return 201, {'data': self.image(id)}
            if kind == 'appAssetLibraryPlacements':
                image, text = self.images[to('image')], to('appStoreVersionLocalization')
                width, height = map(int, image['referenceName'].split()[-2].split('x'))
                fits = {s['specId'] for s in REF['imageSpecs'] if (s['dimensions']['minWidth'], s['dimensions']['minHeight']) == (width, height)}
                if new['placementType'] != 'APP_SCREENSHOT' or not fits & set(FITS.get(new['placementGroup'], [])):
                    return refused("The requested 'placementType' and 'placementGroup' combination is not supported for this parent.")
                id = self.id('p')
                self.placements[id] = {'group': new['placementGroup'], 'image': to('image'), 'text': text}
                self.order.setdefault((text, new['placementGroup']), []).append(id)
                return 201, {'data': self.placement(id)}
            if kind == 'appAssetLibraryPlacementOrderingRequests':
                ids, key = [p['id'] for p in rel['orderedPlacements']['data']], (to('appStoreVersionLocalization'), new['placementGroup'])
                assert sorted(ids) == sorted(self.order[key])
                self.order[key] = ids
                return 201, {'data': row(kind, self.id('o'), {})}
            if kind == 'reviewSubmissions':
                assert new == {'platform': 'IOS'} and to('app') == 'app'
                id = self.id('r')
                self.submissions[id] = {'platform': 'IOS', 'state': 'READY_FOR_REVIEW', 'submittedDate': None, '_items': []}
                return 201, {'data': self.submission(id)}
            if kind == 'reviewSubmissionItems':
                assert 'attributes' not in data
                self.submissions[to('reviewSubmission')]['_items'].append(('appStoreVersion', to('appStoreVersion'), 'READY_FOR_REVIEW'))
                return 201, {'data': row(kind, self.id('item'), {'state': 'READY_FOR_REVIEW'})}
        raise AssertionError((method, path))

    def changes(self):
        return [line for line in self.log if not line.startswith('GET ')]

    def in_review(self):
        """[what each review submission holds], for the ones that were sent."""
        return [[id for _, id, _ in r['_items']] for r in self.submissions.values() if r['state'] != 'READY_FOR_REVIEW']

    def shots(self, text='t1'):
        """{group: the file names shown, in order} of one language."""
        return {g: [self.images[self.placements[p]['image']]['fileName'] for p in order]
                for (t, g), order in self.order.items() if t == text and order}


@pytest.fixture
def apple():
    state = Apple()

    class H(http.server.BaseHTTPRequestHandler):
        def log_message(self, *a): pass

        def do(self):
            url = urllib.parse.urlparse(self.path)
            data = self.rfile.read(int(self.headers.get('Content-Length') or 0))
            if url.path.startswith('/part/'):
                assert 'Authorization' not in self.headers and self.headers['Content-Type'] == 'image/png'
                _, _, image, offset = url.path.split('/')
                state.parts.setdefault(image, {})[int(offset)] = data
                code, answer = 200, None
            else:
                state.log.append(f'{self.command} {url.path}')
                code, answer = state.answer(self.command, url.path, dict(urllib.parse.parse_qsl(url.query)), json.loads(data) if data else None)
            self.send_response(code)
            self.end_headers()
            if answer is not None:
                self.wfile.write(json.dumps(answer).encode())
        do_GET = do_POST = do_PATCH = do_PUT = do_DELETE = do

    server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    state.url, state.p8 = f'http://127.0.0.1:{server.server_port}', new_key()
    yield state
    server.shutdown()


def run(apple, *args, **env):
    env = {'PATH': os.environ['PATH'], 'ASC_API': apple.url, 'no_proxy': '*', 'ASC_WAIT': '0', 'GITHUB_ACTIONS': 'true',
           'TEAM': TEAM, 'KEY': KEY, 'ISSUER': ISSUER, 'P8': apple.p8, **env}
    apple.log.clear()
    r = subprocess.run([sys.executable, SCRIPT, *map(str, args)], env=env, capture_output=True, text=True)
    out = r.stdout + r.stderr
    assert 'Traceback' not in out, out
    for value in (KEY, ISSUER, TEAM, apple.p8.split('\n')[1]):
        assert value not in out, 'a secret was printed'
    # Of the review contact and of the copyright line, which name a person, nothing is printed.
    for value in ('Givenname', 'Familyname', '10000000000', 'example.invalid', 'Nothing to sign in to', 'Holder Of The Rights'):
        assert value not in out, out
    # And nothing here ever writes the review contact details or anything about privacy answers,
    # or takes a submission back.
    assert not [line for line in apple.changes() if 'ReviewDetail' in line or 'rivacy' in line or 'DataUsage' in line
                or line.startswith('DELETE /v1/reviewSubmission')]
    return r.returncode, out


@pytest.fixture
def listing(tmp_path):
    """A folder laid out as ios/appstore: the settings and the read-me beside the languages' folders."""
    root = tmp_path / 'appstore'
    (root / 'en-US').mkdir(parents=True)
    for name, text in (('subtitle.txt', 'Two calendars\n'), ('keywords.txt', 'shamsi,jalali,تقویم'), ('description.txt', 'One month.\r\nBoth calendars.\n'),
                       ('promotional_text.txt', 'Dates of your own.'), ('pictures.json', '{}')):
        (root / 'en-US' / name).write_text(text, encoding='utf-8')
    (root / 'README.md').write_text('What is here.')
    (root / 'settings.json').write_text('{}')
    return root


@pytest.fixture
def pictures(tmp_path):
    """Finished pictures as ios/scripts/appstore-pictures.py leaves them, and a folder Apple's iPhone page has no place for."""
    root = tmp_path / 'pictures'
    for folder, files in (('iphone-6.9-inch', [('1-calendar.png', 1320, 2868), ('2-birthdays.png', 1320, 2868), ('10-last.png', 1320, 2868)]),
                          ('iphone-6.3-inch', [('1-calendar.png', 1206, 2622)]),
                          ('ipad-13-inch', [('1-board.png', 2752, 2064), ('2-portrait.png', 2064, 2752)]),
                          ('apple-watch', [('1-today.png', 416, 496)]), ('mac', [('1-calendar.png', 2880, 1800)])):
        (root / folder).mkdir(parents=True)
        for n, (name, width, height) in enumerate(files):
            (root / folder / name).write_bytes(png(width, height, n))
    return root


def named(listing, version='6.0.0', build='12', release=None, attempt=None):
    """The submission file, as ios/appstore/submit.txt."""
    path = listing / 'submit.txt'
    lines = [version, build] + ([release or 'manual', f'attempt {attempt}'] if attempt else [release] if release else [])
    path.write_text('\n'.join(lines) + '\n')
    return path


def prepare(apple, listing, *more, **file):
    return run(apple, 'prepare', '--submission', named(listing, **file), '--listing', listing, *more)


def ago(**how_long):
    """A time as git writes a commit's (`git show -s --format=%cI`), that long before now."""
    return (datetime.datetime.now().astimezone() - datetime.timedelta(**how_long)).isoformat(timespec='seconds')


def submit(apple, listing, *more, since=None, **file):
    """`submit` for a change to the file that was merged an hour ago, as ios-submit.yml runs it."""
    return run(apple, 'submit', '--submission', named(listing, **file), *more, SINCE=since or ago(hours=1))


def prepared(apple, listing, pictures, **file):
    """A version with everything Apple asks for; the owner has typed the copyright line on Apple's website."""
    apple.versions['v1']['copyright'] = COPYRIGHT
    code, out = prepare(apple, listing, '--pictures', pictures, **file)
    assert code == 0 and 'blocks submission: nothing that the API shows' in out, out
    return out


def test_status_only_reads_and_says_what_is_missing(apple, listing):
    code, out = run(apple, 'status')
    assert code == 0 and not apple.changes(), out
    assert 'IOS 1.0: PREPARE_FOR_SUBMISSION' in out and 'MAC_OS 6.0.0' in out
    assert '6.0.0 (12): VALID, no encryption to declare, 2027-03-28' in out and '6.0.0 (11): VALID, expired' in out
    assert 'review contact details: first name yes, last name yes, phone yes, email yes; notes yes; needs a sign-in no' in out
    assert 'App Privacy answers' in out
    blocks = out[out.index('blocks submission:'):]
    for missing in ('no build is attached', 'no copyright line: type it on App Store Connect', 'en-US: no description, keywords, supportUrl',
                    'en-US: no privacy policy URL', 'no iPhone screenshots', 'no iPad screenshots', 'no Apple Watch screenshots', 'no primary category',
                    f'age rating: {len(SETTINGS["ageRating"])} questions have no answer', 'content rights', 'no price', 'no countries or regions'):
        assert missing in blocks, missing
    assert "What's New" not in blocks  # Apple takes none for an app's first version
    # What the owner has not filled in on the website is named, never written.
    apple.review = {**CONTACT, 'contactPhone': None}
    assert 'the review contact details lack: phone' in run(apple, 'status')[1]
    apple.review = None
    code, out = run(apple, 'status', '--version', '1.0')
    assert code == 0 and '- no review contact details' in out and not apple.changes()
    # Asked about a version that Apple does not have yet, it shows the one that `prepare` would use;
    # the version may come from the submission file, and without that file it is the open one.
    for asked in (['--version', '6.0.0'], ['--submission', named(listing)]):
        code, out = run(apple, 'status', *asked)
        assert code == 0 and 'no version 6.0.0 of the iPhone app yet' in out and 'Version 1.0: PREPARE_FOR_SUBMISSION' in out, out
    code, out = run(apple, 'status', '--submission', listing / 'no-such-file.txt')
    assert code == 0 and 'Version 1.0: PREPARE_FOR_SUBMISSION' in out and 'no version' not in out and not apple.changes(), out


def test_prepare_sets_everything_once(apple, listing, pictures):
    out = prepared(apple, listing, pictures)
    v = apple.versions['v1']
    # The version that came with the app record is used; approval alone does not publish; the
    # copyright line is as the owner typed it.
    assert (v['versionString'], v['releaseType'], v['copyright'], v['_build']) == ('6.0.0', 'MANUAL', COPYRIGHT, 'b12')
    assert list(apple.versions) == ['v1', 'mac'] and apple.versions['mac']['_build'] is None
    assert apple.category == 'PRODUCTIVITY' and apple.age == SETTINGS['ageRating'] and apple.price == 'free'
    assert apple.app['contentRightsDeclaration'] == 'DOES_NOT_USE_THIRD_PARTY_CONTENT'
    assert apple.territories == ['USA', 'CAN', 'DEU']  # both pages of Apple's list
    assert apple.names['n1'] == {'locale': 'en-US', 'name': 'Gahshomar Persian Calendar', 'subtitle': 'Two calendars',
                                 'privacyPolicyUrl': 'https://gahshomar.org/privacy/'}
    t = apple.texts['t1']
    assert (t['description'], t['keywords'], t['promotionalText']) == ('One month.\nBoth calendars.', 'shamsi,jalali,تقویم', 'Dates of your own.')
    assert (t['supportUrl'], t['marketingUrl']) == (SETTINGS['supportUrl'], SETTINGS['marketingUrl'])
    assert apple.shots() == {'IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE': ['1-calendar.png', '2-birthdays.png', '10-last.png'],
                             'IPHONE_DYNAMIC_ISLAND_MEDIUM_PROFILE': ['1-calendar.png'],
                             'IPAD_13_PROFILE': ['1-board.png', '2-portrait.png'], 'WATCH_SERIES_10_PROFILE': ['1-today.png']}
    assert 'mac: 2880 x 1800 is not a size of the iPhone app' in out
    # Every picture arrived whole.
    files = {f.read_bytes() for f in pictures.glob('*/*.png') if f.parent.name != 'mac'}
    assert {b''.join(parts[o] for o in sorted(parts)) for parts in apple.parts.values()} == files and len(apple.images) == 7
    assert apple.review == CONTACT

    # Again: nothing is sent.
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 0 and not apple.changes() and 'Nothing to change' in out, (out, apple.changes())

    # One picture is drawn again and one goes: only those are sent, and the order is kept. The two
    # that are shown no more leave Apple's library.
    (pictures / 'iphone-6.9-inch/2-birthdays.png').write_bytes(png(1320, 2868, 77))
    (pictures / 'iphone-6.9-inch/10-last.png').unlink()
    (listing / 'en-US/subtitle.txt').write_text('Persian and Gregorian dates')
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 0, out
    assert sorted(re.sub(r'\d+$', '', line) for line in apple.changes()) == [
        'DELETE /v1/appAssetLibraryImages/i', 'DELETE /v1/appAssetLibraryImages/i',
        'DELETE /v1/appAssetLibraryPlacements/p', 'DELETE /v1/appAssetLibraryPlacements/p', 'PATCH /v1/appAssetLibraryImages/i',
        'PATCH /v1/appInfoLocalizations/n', 'POST /v1/appAssetLibraryImages', 'POST /v1/appAssetLibraryPlacementOrderingRequests',
        'POST /v1/appAssetLibraryPlacements']
    assert apple.shots()['IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE'] == ['1-calendar.png', '2-birthdays.png']
    assert len(apple.images) == 6 and sorted(i['fileName'] for i in apple.images.values()).count('2-birthdays.png') == 1
    assert apple.names['n1']['subtitle'] == 'Persian and Gregorian dates'
    assert prepare(apple, listing, '--pictures', pictures)[0] == 0 and not apple.changes()
    # A run without pictures changes the texts and leaves the screenshots as they are.
    (listing / 'en-US/subtitle.txt').write_text('Both calendars')
    code, out = prepare(apple, listing)
    assert code == 0 and apple.changes() == ['PATCH /v1/appInfoLocalizations/n1'] and len(apple.shots()) == 4, out
    # The copyright line is the owner's to type: without one the version is prepared all the same, and `status` says so.
    v['copyright'] = None
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 0 and not apple.changes() and '- the version has no copyright line' in out, out


def test_dry_run_sends_nothing(apple, listing, pictures):
    apple.versions['v1']['copyright'] = COPYRIGHT
    before = json.dumps([apple.versions, apple.names, apple.texts, apple.age, apple.app], sort_keys=True)
    code, out = prepare(apple, listing, '--pictures', pictures, '--dry-run')
    assert code == 0 and not apple.changes() and not apple.images and not apple.parts, (out, apple.changes())
    assert before == json.dumps([apple.versions, apple.names, apple.texts, apple.age, apple.app], sort_keys=True)
    for request in ('PATCH /v1/appStoreVersions/v1 ', 'PATCH /v1/appStoreVersions/v1/relationships/build', 'PATCH /v1/appInfos/info',
                    'PATCH /v1/ageRatingDeclarations/age', 'POST /v1/appPriceSchedules', 'PATCH /v1/appInfoLocalizations/n1',
                    'PATCH /v1/appStoreVersionLocalizations/t1', 'POST /v1/appAssetLibraryImages', 'POST /v1/appAssetLibraryPlacements',
                    'POST /v1/appAssetLibraryPlacementOrderingRequests', 'POST /v2/appAvailabilities'):
        assert f'Would send {request}' in out, request
    assert 'Would send the file iphone-6.9-inch/1-calendar.png' in out and 'Sending' not in out
    assert 'requests would be sent. Nothing was changed.' in out
    # A long text and a long list are cut in the log.
    assert '"versionString": "6.0.0"' in out and '3 in all' not in out

    prepared(apple, listing, pictures)
    code, out = submit(apple, listing, '--dry-run')
    assert code == 0 and not apple.changes() and not apple.submissions, out
    assert 'Would send POST /v1/reviewSubmissions ' in out and 'Would send POST /v1/reviewSubmissionItems' in out
    assert 'Nothing was submitted' in out and apple.versions['v1']['appVersionState'] == 'PREPARE_FOR_SUBMISSION'
    # What Apple's approval would lead to, and the build, are said before the requests.
    assert out.index('Version 6.0.0: PREPARE_FOR_SUBMISSION, release MANUAL, build 12.') < out.index('Would send')


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace('-', '_'), ROOT / 'ios/scripts' / f'{name}.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def test_the_submission_file_is_read_to_the_letter(tmp_path):
    """ios/appstore/submit.txt: the version, the build and, if there is a third line, the release type."""
    asc = load('asc-submit')
    file = tmp_path / 'submit.txt'

    def read(text):
        file.write_bytes(text.encode())
        return asc.read_submission(file)
    assert read('6.0.0\n12\n') == ('6.0.0', '12', 'MANUAL')  # approval alone publishes nothing, unless the file says so
    assert read('6.0.0\n12') == read('6.0.0\r\n12\r\n') == read(' 6.0.0 \n12\t\n\n\n') == ('6.0.0', '12', 'MANUAL')
    assert read('6.1\n340\nmanual\n') == ('6.1', '340', 'MANUAL')
    assert read('6.0.1\n13\nafter-approval\n') == ('6.0.1', '13', 'AFTER_APPROVAL')
    # A fourth line makes a change of the file that names the same version and build once more: only `plan` reads it.
    assert read('6.0.0\n12\nmanual\nattempt 2\n') == ('6.0.0', '12', 'MANUAL')
    whole = lambda text: asc.parse_submission(text, 'submit.txt')
    assert whole('6.0.0\n12\n') == whole('6.0.0\r\n12\r\nmanual\r\n\r\n') == ('6.0.0', '12', 'MANUAL', 1)
    assert whole('6.0.0\n12\nafter-approval\nattempt 3\n') == ('6.0.0', '12', 'AFTER_APPROVAL', 3)
    for text, words in (
            ('', 'has 0 lines'), ('\n\n', 'has 0 lines'), ('6.0.0\n', 'has 1 lines'), ('6.0.0\n12\nmanual\nattempt 2\nnow\n', 'has 5 lines'),
            ('6.0.0\n12\nmanual\nnow\n', 'line 4: to hand the same version and build in once more it says `attempt 2`'),
            ('6.0.0\n12\nmanual\nattempt 0\n', 'line 4'), ('6.0.0\n12\nmanual\n2\n', 'line 4'), ('6.0.0\n12\nmanual\nattempt two\n', 'line 4'),
            ('6.0.0\n12\nattempt 2\n', 'line 3: the release type is manual or after-approval'),  # the third line is not left out
            ('6.0.0\n\n12\n', 'line 2: a build is a number'),  # a line left empty is not skipped
            ('6.0.0-beta.8\n12\n', 'line 1: a version is two or three numbers'), ('v6.0.0\n12\n', 'line 1'), ('6\n12\n', 'line 1'),
            ('6.0.0.1\n12\n', 'line 1'), ('6.0.0 12\n12\n', 'line 1'), ('12\n6.0.0\n', 'line 2'),
            ('6.0.0\ntwelve\n', 'line 2'), ('6.0.0\n0\n', 'line 2'), ('6.0.0\n012\n', 'line 2'), ('6.0.0\n-12\n', 'line 2'), ('6.0.0\n12 13\n', 'line 2'),
            ('6.0.0\n12\nMANUAL\n', 'line 3: the release type is manual or after-approval'), ('6.0.0\n12\nautomatic\n', 'line 3'),
            ('6.0.0\n12\nafter approval\n', 'line 3'), ('6.0.0\n12\nscheduled\n', 'line 3'), ('# the version\n6.0.0\n12\n', 'line 1')):
        with pytest.raises(asc.Problem, match=words):
            read(text)
    # Every wrong line is named in one go.
    with pytest.raises(asc.Problem) as problem:
        read('six\ntwelve\nsoon\nagain\n')
    assert all(f'line {n}' in str(problem.value) for n in (1, 2, 3, 4))
    file.unlink()
    with pytest.raises(asc.Problem, match='There is no submit.txt'):
        asc.read_submission(file)
    file.write_bytes(b'\xff\xfe6.0.0')
    with pytest.raises(asc.Problem, match='There is no submit.txt that can be read'):
        asc.read_submission(file)
    # This branch of the repository names no version to hand in: merging it submits nothing.
    assert not (ROOT / 'ios/appstore/submit.txt').exists() or asc.read_submission(ROOT / 'ios/appstore/submit.txt')


def test_a_push_hands_a_version_in_only_when_it_changed_the_submission_file(tmp_path):
    """`plan`, which ios-submit.yml asks first: it needs no key and asks Apple nothing."""
    repo = tmp_path / 'repo'
    (repo / 'ios/appstore/en-US').mkdir(parents=True)
    (repo / 'ios/scripts').mkdir()
    for name in ('asc-submit.py', 'asc-sign.py', 'asc-key.py'):  # the script is in the repository it works for, as on GitHub
        shutil.copy(ROOT / 'ios/scripts' / name, repo / 'ios/scripts' / name)
    file = repo / 'ios/appstore/submit.txt'

    def git(*args):
        return subprocess.run(['git', '-c', 'user.name=Tester', '-c', 'user.email=tester@example.invalid', '-c', 'commit.gpgsign=false', *args],
                              cwd=repo, check=True, capture_output=True, text=True).stdout.strip()

    def commit(text=None, other='x'):
        if text is None:
            file.unlink(missing_ok=True)
        else:
            file.write_bytes(text.encode())
        (repo / 'ios/appstore/en-US/subtitle.txt').write_text(other)
        git('add', '-A')
        git('commit', '-q', '-m', 'change')
        return git('rev-parse', 'HEAD')

    def plan(before, master=None):
        out = tmp_path / 'outputs'
        out.write_text('')
        now = {} if master is None else {'MASTER': master}
        r = subprocess.run([sys.executable, repo / 'ios/scripts/asc-submit.py', 'plan', '--submission', file],
                           env={'PATH': os.environ['PATH'], 'GITHUB_OUTPUT': str(out), 'BEFORE': before, **now}, capture_output=True, text=True)
        assert 'Traceback' not in r.stdout + r.stderr, r.stdout + r.stderr
        return r.returncode, dict(line.split('=') for line in out.read_text().split()), r.stdout + r.stderr

    only_status, prepares, hands_in = ({'prepare': 'false', 'submit': 'false'}, {'prepare': 'true', 'submit': 'false'},
                                       {'prepare': 'true', 'submit': 'true'})
    git('init', '-q')
    first = commit(other='a')
    # No file: only `status` runs.
    assert plan(first)[:2] == (0, only_status)
    second = commit(other='b')
    assert plan(first)[:2] == (0, only_status)
    # The push that brings the file hands the version in.
    third = commit('6.0.0\n12\n', other='c')
    code, said, out = plan(second)
    assert (code, said) == (0, hands_in) and 'version 6.0.0, build 12, release MANUAL.' in out, out
    # A later push that changes the listing, and not the file, prepares and hands nothing in.
    fourth = commit('6.0.0\n12\n', other='d')
    code, said, out = plan(third)
    assert (code, said) == (0, prepares) and 'did not change what submit.txt says' in out, out
    # A push of several commits counts as a whole: here the first of them changed the file.
    assert plan(second)[1] == hands_in
    # The file is this repository's word that a version goes to review, so only what it says counts:
    # tidying it (an empty line, other line ends, spaces, `manual` written out) hands nothing in.
    last = fourth
    for same in ('6.0.0\n12\n\n', '6.0.0\r\n12\r\n', ' 6.0.0\n12 \n', '6.0.0\n12\nmanual\n', '6.0.0\n12'):
        tidied = commit(same, other='d')
        code, said, out = plan(last)
        assert (code, said) == (0, prepares) and 'did not change what submit.txt says' in out, (same, out)
        assert plan(fourth)[1] == prepares
        last = tidied
    # Another build, the release type, or the same once more with an attempt on the fourth line: handed in.
    fifth = commit('6.0.0\n13\n', other='d')
    assert plan(last)[1] == hands_in
    sixth = commit('6.0.0\n13\nafter-approval\n', other='d')
    assert plan(fifth)[1] == hands_in
    again = commit('6.0.0\n13\nafter-approval\nattempt 2\n', other='d')
    code, said, out = plan(sixth)
    assert (code, said) == (0, hands_in) and 'release AFTER_APPROVAL, attempt 2.' in out, out
    assert plan(again)[1] == prepares
    # Without the commit before the push nobody can tell: prepared, and not handed in.
    for unknown in ('0' * 40, 'f' * 40, '', 'HEAD', '--help', 'master'):
        code, said, out = plan(unknown)
        assert (code, said) == (0, prepares) and 'Not handed in' in out, (unknown, out)
    # A file that cannot be read stops the run before Apple is asked anything, with no output to go on.
    broken = commit('6.0.0-beta.8\n13\n', other='d')
    code, said, out = plan(again)
    assert code == 1 and said == {} and '::error::submit.txt, line 1' in out, out
    # After one that could not be read, a file that can be is a change.
    assert commit('6.0.0\n13\nafter-approval\nattempt 2\n', other='d') and plan(broken)[1] == hands_in
    # Taken out again: back to `status` alone.
    gone = commit(None, other='e')
    assert plan(again)[:2] == (0, only_status)

    # The workflow also says where master is now. While that is this commit, or one with the same
    # ios/appstore and the same script, the run goes on as above.
    git('checkout', '-q', third)
    assert plan(second, third)[1] == hands_in
    git('checkout', '-q', '-b', 'elsewhere')
    (repo / 'README.md').write_text('another part of the repository')
    git('add', '-A')
    git('commit', '-q', '-m', 'elsewhere')
    elsewhere = git('rev-parse', 'HEAD')
    (repo / 'ios/scripts/asc-submit.py').write_text((repo / 'ios/scripts/asc-submit.py').read_text() + '\n# changed since\n')
    git('add', '-A')
    git('commit', '-q', '-m', 'the script')
    script = git('rev-parse', 'HEAD')
    git('checkout', '-q', third)
    assert plan(second, elsewhere)[1] == hands_in
    # An old run started again, or one that waited while a newer change was merged: master's listing
    # or script is another by now. This run neither puts the old listing back nor hands in what the
    # old file said. No other run will hand it in either (the newer change's run sees the file
    # unchanged), so the run is red and says that the version was NOT handed in.
    for newer in (fourth, fifth, gone, script, 'f' * 40, 'master', '--help'):
        code, said, out = plan(second, newer)
        assert code == 1 and said == {}, (newer, out)
        assert '::error::Not handed in. This push changed submit.txt (version 6.0.0, build 12), but this run hands nothing in' in out, (newer, out)
        assert 'merge a new change to submit.txt' in out and 'attempt 2' in out, out
    # A push that did not change the file has nothing to hand in: its run only leaves the newer listing alone.
    git('checkout', '-q', fourth)
    for newer in (fifth, gone, 'f' * 40):
        code, said, out = plan(third, newer)
        assert (code, said) == (0, only_status) and 'Nothing prepared' in out and 'Not handed in' not in out, (newer, out)
    assert plan(third, fourth)[1] == prepares


def test_submit_hands_in_the_version_and_build_of_the_file(apple, listing, pictures):
    # Nothing prepared: it says all that is missing, and sends nothing.
    code, out = submit(apple, listing, version='1.0')
    assert code == 1 and 'Not submitted.' in out and 'Version 1.0 still lacks:' in out and '- no build is attached' in out and not apple.changes(), out
    # A new app record's version releases after approval: said in the same run as what is missing.
    assert 'Apple has version 1.0 with the release type AFTER_APPROVAL' in out, out
    code, out = submit(apple, listing)
    assert code == 1 and 'Not submitted. Apple has no version 6.0.0' in out and not apple.changes(), out
    prepared(apple, listing, pictures)
    code, out = submit(apple, listing, version='6.0.1')
    assert code == 1 and 'no version 6.0.1' in out and not apple.changes(), out

    code, out = submit(apple, listing)
    assert code == 0 and 'Submitted. Review submission: WAITING_FOR_REVIEW. Version 6.0.0: WAITING_FOR_REVIEW, release MANUAL, build 12.' in out, out
    assert [re.sub(r'\d+$', '', line) for line in apple.changes()] == ['POST /v1/reviewSubmissions', 'POST /v1/reviewSubmissionItems', 'PATCH /v1/reviewSubmissions/r']
    assert apple.in_review() == [['v1']]
    assert 'Nothing to submit: Apple has version 6.0.0' in run(apple, 'status')[1]


def test_a_version_in_review_or_further_is_never_handed_in_again(apple, listing, pictures):
    """The workflow may run again for the same push, and pushes that change the listing go on while
    Apple reviews: nothing is sent, nothing is taken back, and no run fails for it."""
    prepared(apple, listing, pictures)
    assert submit(apple, listing)[0] == 0 and apple.in_review() == [['v1']]
    before = json.dumps([apple.versions, apple.submissions, apple.texts, apple.names], sort_keys=True)
    for state in WITH_APPLE + DONE:
        apple.versions['v1']['appVersionState'] = state
        code, out = submit(apple, listing)
        assert code == 0 and 'Nothing sent.' in out and state in out and not apple.changes(), (state, out)
        # Another build or release type in the file changes nothing about it.
        code, out = submit(apple, listing, build='13', release='after-approval')
        assert code == 0 and 'Nothing sent.' in out and not apple.changes(), (state, out)
        (listing / 'en-US/subtitle.txt').write_text(f'Changed while {state}'[:30])
        code, out = prepare(apple, listing, '--pictures', pictures)
        assert code == 0 and 'Nothing is changed' in out and state in out and not apple.changes(), (state, out)
    apple.versions['v1']['appVersionState'] = 'WAITING_FOR_REVIEW'
    assert before == json.dumps([apple.versions, apple.submissions, apple.texts, apple.names], sort_keys=True)
    assert 'with Apple already: IN_REVIEW' not in out and len(apple.submissions) == 1


def test_a_run_started_again_does_not_hand_in_what_it_handed_in_before(apple, listing, pictures):
    """Apple gives a version back when it is taken out of review on Apple's website, or rejected. The
    run that handed it in may then be started again: the change to the file that it is for was acted
    on already, so nothing is sent. Only a new change to the file hands the version in once more."""
    prepared(apple, listing, pictures)
    merged = ago(hours=1)
    assert submit(apple, listing, since=merged)[0] == 0 and apple.in_review() == [['v1']]
    sent, = apple.submissions.values()
    for back, done in (('DEVELOPER_REJECTED', 'COMPLETE'), ('REJECTED', 'COMPLETE'), ('PREPARE_FOR_SUBMISSION', 'COMPLETE'),
                       ('REJECTED', 'UNRESOLVED_ISSUES'), ('DEVELOPER_REJECTED', 'CANCELING')):
        apple.versions['v1']['appVersionState'], sent['state'] = back, done
        for more in ([], ['--dry-run']):
            code, out = submit(apple, listing, *more, since=merged)
            assert code == 0 and not apple.changes() and len(apple.submissions) == 1 and 'Would send' not in out, (back, out)
            assert f'Version 6.0.0 was handed in for this change to submit.txt already, on {sent["submittedDate"][:10]}' in out, out
            assert f'that submission is {done} now, and the version {back}' in out and 'Nothing sent.' in out, out
        # What counts is when the run's commit was made, not what the file says by now.
        assert submit(apple, listing, since=merged, attempt=2)[0] == 0 and not apple.changes()
    # Without the time of the run's commit nobody can tell, and nothing is sent.
    apple.versions['v1']['appVersionState'], sent['state'] = 'DEVELOPER_REJECTED', 'COMPLETE'
    for none in ('', 'yesterday', '2026-12-30', '2026-12-30T10:00:00', '--help'):
        code, out = run(apple, 'submit', '--submission', named(listing), SINCE=none)
        assert code == 1 and 'Not submitted. The time of the commit that names version 6.0.0 is not given, or is no time (SINCE)' in out, (none, out)
        assert not apple.log, 'Apple was asked before the time was known'
    code, out = run(apple, 'submit', '--submission', named(listing))
    assert code == 1 and '(SINCE)' in out and not apple.log, out
    # A new change to the file, merged after that submission was sent, hands the version in again.
    sent['submittedDate'] = ago(days=3)
    code, out = submit(apple, listing, since=ago(days=5))
    assert code == 0 and 'handed in for this change to submit.txt already' in out and not apple.changes(), out
    code, out = submit(apple, listing, since=ago(days=1), attempt=2)
    assert code == 0 and 'Submitted. Review submission: WAITING_FOR_REVIEW' in out and len(apple.submissions) == 2, out
    assert apple.in_review() == [['v1'], ['v1']]


def test_nothing_is_handed_in_once_master_has_moved_on(apple, tmp_path):
    """The submit job may wait for an approval, or be started again alone: it asks where master is before it sends anything."""
    repo = tmp_path / 'repo'
    (repo / 'ios/appstore/en-US').mkdir(parents=True)

    def git(*args):
        return subprocess.run(['git', '-c', 'user.name=Tester', '-c', 'user.email=tester@example.invalid', '-c', 'commit.gpgsign=false', *args],
                              cwd=repo, check=True, capture_output=True, text=True).stdout.strip()

    def commit(subtitle):
        (repo / 'ios/appstore/en-US/subtitle.txt').write_text(subtitle)
        named(repo / 'ios/appstore')
        git('add', '-A')
        git('commit', '-q', '-m', 'change')
        return git('rev-parse', 'HEAD')
    git('init', '-q')
    mine = commit('Two calendars')
    newer = commit('Both calendars')
    git('checkout', '-q', mine)
    file = repo / 'ios/appstore/submit.txt'
    for master in (newer, 'f' * 40, 'master'):
        for more in ([], ['--dry-run']):
            code, out = run(apple, 'submit', '--submission', file, *more, SINCE=ago(hours=1), MASTER=master)
            assert code == 1 and '::error::Not submitted. Master no longer has in appstore' in out and 'attempt 2' in out, (master, out)
            assert not apple.log, 'Apple was asked'
    # While master is where the run's commit is, it goes on to what Apple has.
    code, out = run(apple, 'submit', '--submission', file, SINCE=ago(hours=1), MASTER=mine)
    assert code == 1 and 'Not submitted. Apple has no version 6.0.0' in out and 'Master no longer' not in out, out


def test_which_earlier_submissions_count_as_this_change_handed_in():
    asc = load('asc-submit')
    at = asc.moment
    # Times as git (%cI) and Apple write them; one without a time zone, or no time at all, is none.
    assert at('2026-12-30T11:53:00+01:00') == at('2026-12-30T10:53:00Z') == at('2026-12-30T10:53:00.000+0000') == at(' 2026-12-30T02:53:00-08:00\n')
    assert at('2026-12-30T10:53:00.403Z') > at('2026-12-30T10:53:00Z')
    assert all(at(none) is None for none in (None, '', '2026-12-30', '2026-12-30T10:53:00', 'soon', '1798628400'))
    since, version = at('2026-12-30T10:00:00Z'), {'id': 'v1'}

    def sent(id, state, date, *held):
        r = {'type': 'reviewSubmissions', 'id': id, 'attributes': {'state': state, 'submittedDate': date}}
        if held:
            r['relationships'] = {'appStoreVersionForReview': {'data': held[0] and {'type': 'appStoreVersions', 'id': held[0]}}}
        return r

    def found(*rows):
        return [r['id'] for r in asc.handed_in_since({'sent': list(rows)}, version, since)]
    before, after, later = '2026-12-30T09:59:59Z', '2026-12-30T10:00:00Z', '2026-12-31T08:00:00-08:00'
    assert found(sent('a', 'COMPLETE', before, 'v1')) == []
    assert found(sent('a', 'COMPLETE', after, 'v1'), sent('b', 'WAITING_FOR_REVIEW', later, 'v1')) == ['b', 'a']  # the newest first
    # Another version's, the Mac's or an event's alone, and one that was never sent, do not count.
    assert found(sent('a', 'COMPLETE', later, 'v2'), sent('b', 'COMPLETE', later, None), sent('c', 'READY_FOR_REVIEW', None, 'v1')) == []
    # In doubt nothing is handed in twice: a submission whose time or version Apple does not say counts.
    assert found(sent('a', 'COMPLETE', None, 'v1'), sent('b', 'COMPLETE', later), sent('c', 'COMPLETE', 'some day', 'v1')) == ['b', 'a', 'c']
    assert found(sent('a', 'COMPLETE', before)) == []


def test_pictures_that_nothing_shows_any_more_leave_the_library(apple, listing, pictures):
    """A picture's name in Apple's library ends with a mark of its content, so each new drawing is a
    new picture there, and the watch's are new with every run of the tests (their clock runs)."""
    prepared(apple, listing, pictures)

    def old(name, **more):
        id = apple.id('i')
        apple.images[id] = {'fileName': name.split()[0], 'fileSize': 100, 'category': 'APP_SCREENSHOTS_AND_PREVIEWS',
                            'referenceName': name, 'state': 'COMPLETE', 'stateDetails': None, **more}
        return id
    ours = '1-today.png 416x496 0123456789ab'
    earlier = old(ours)
    cut_off = old('3-converter.png 416x496 aaaaaaaaaaaa', state='AWAITING_UPLOAD')
    kept = {
        'shown by another version': old('1-today.png 416x496 bbbbbbbbbbbb', _elsewhere=['p-of-the-version-on-sale']),
        'shown in more places than Apple lists': old('1-today.png 416x496 cccccccccccc', _elsewhere=[f'p{n}' for n in range(60)]),
        "somebody else's": old('Hero banner'), 'also not ours': old('1-today.png'), 'nor this': old('1-today.png 416x496 0123456789AB extra'),
        'one Apple will not let go of': old('2-coming.png 416x496 dddddddddddd', _kept=True)}
    # The run that draws the watch's picture anew takes out the picture it replaces, and these.
    (pictures / 'apple-watch/1-today.png').write_bytes(png(416, 496, 55))
    code, out = prepare(apple, listing, '--pictures', pictures, '--dry-run')
    assert code == 0 and not apple.changes() and out.count('Would send DELETE /v1/appAssetLibraryImages/') == 4, out
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 0, out
    deleted = [line for line in apple.changes() if line.startswith('DELETE /v1/appAssetLibraryImages/')]
    assert len(deleted) == 4 and f'DELETE /v1/appAssetLibraryImages/{earlier}' in deleted and f'DELETE /v1/appAssetLibraryImages/{cut_off}' in deleted
    assert earlier not in apple.images and cut_off not in apple.images and all(id in apple.images for id in kept.values()), apple.images.keys()
    # What Apple refuses to delete is said, and stops nothing.
    assert 'Apple keeps 2-coming.png 416x496 dddddddddddd in the library: DELETE /v1/appAssetLibraryImages/' in out and 'blocks submission: nothing' in out, out
    assert [i['fileName'] for i in apple.images.values()].count('1-today.png') == 5 and apple.shots()['WATCH_SERIES_10_PROFILE'] == ['1-today.png']
    # Without pictures nothing in the library is touched.
    again = old(ours)
    assert prepare(apple, listing)[0] == 0 and not apple.changes() and again in apple.images


def test_submit_refuses_a_build_that_is_not_the_one_named_or_cannot_go(apple, listing, pictures):
    apple.builds['b13'] = {**apple.builds['b12'], 'version': '13'}
    prepared(apple, listing, pictures)
    # The file names another build than the one `prepare` attached.
    code, out = submit(apple, listing, build='13')
    assert code == 1 and 'Not submitted.' in out and not apple.changes() and not apple.submissions, out
    assert 'Apple has build 12 attached to version 6.0.0, and the submission file names build 13' in out, out
    # Prepared with that build, it goes: but first the attached build goes bad.
    assert prepare(apple, listing, '--pictures', pictures, build='13')[0] == 0 and apple.versions['v1']['_build'] == 'b13'
    apple.builds['b13']['expired'] = True
    code, out = submit(apple, listing, build='13')
    assert code == 1 and '- the build has expired' in out and not apple.changes() and not apple.submissions, out
    apple.builds['b13'].update(expired=False, processingState='INVALID')
    code, out = submit(apple, listing, build='13')
    assert code == 1 and '- the build is INVALID, not VALID' in out and not apple.changes() and not apple.submissions, out
    # `prepare` does not attach such a build either.
    code, out = prepare(apple, listing, '--pictures', pictures, build='13')
    assert code == 1 and 'Build 13 cannot be submitted: it is INVALID' in out and not apple.changes(), out
    apple.builds['b13']['processingState'] = 'VALID'
    # Taken off the version on Apple's website.
    apple.versions['v1']['_build'] = None
    code, out = submit(apple, listing, build='13')
    assert code == 1 and 'build none' in out and '- no build is attached' in out and not apple.changes(), out
    apple.versions['v1']['_build'] = 'b13'
    assert submit(apple, listing, build='13')[0] == 0 and apple.in_review() == [['v1']]


def test_submit_refuses_while_anything_blocks(apple, listing, pictures):
    """Whatever `status` lists as blocking stops the submission, and all of it is said at once."""
    prepared(apple, listing, pictures)
    apple.versions['v1']['copyright'] = None
    apple.review = {**CONTACT, 'contactEmail': None}
    apple.texts['t1']['description'] = None
    code, out = submit(apple, listing)
    assert code == 1 and not apple.changes() and not apple.submissions, out
    for line in ('Version 6.0.0 still lacks:', '- the version has no copyright line', '- the review contact details lack: email', '- en-US: no description'):
        assert f'::error::{line}' in out, (line, out)
    assert f'::error::{line}' in submit(apple, listing, '--dry-run')[1] and not apple.changes()
    apple.versions['v1']['copyright'] = COPYRIGHT
    apple.review = dict(CONTACT)
    assert prepare(apple, listing, '--pictures', pictures)[0] == 0
    assert submit(apple, listing)[0] == 0 and apple.in_review() == [['v1']]


def test_submit_refuses_a_release_type_that_is_not_the_files(apple, listing, pictures):
    """With any release type but MANUAL, Apple's approval puts the app on the App Store with no
    further step. No such version goes to App Review unless the file says so in as many words."""
    refused = 'Apple has version 6.0.0 with the release type AFTER_APPROVAL'
    # Prepared with "after approval" on purpose, and then a file that does not say it.
    prepared(apple, listing, pictures, release='after-approval')
    assert apple.versions['v1']['releaseType'] == 'AFTER_APPROVAL'
    assert 'Note: version 6.0.0 has the release type AFTER_APPROVAL' in run(apple, 'status')[1]
    for more, file in (([], {}), ([], {'release': 'manual'}), (['--dry-run'], {}), (['--dry-run'], {'release': 'manual'})):
        code, out = submit(apple, listing, *more, **file)
        assert code == 1 and 'Not submitted.' in out and refused in out and 'after-approval on its third line' in out, out
        assert 'Version 6.0.0: PREPARE_FOR_SUBMISSION, release AFTER_APPROVAL, build 12.' in out, out
        assert not apple.changes() and not apple.submissions and 'Would send' not in out, out
    # Said in as many words, it goes, and the dry run shows the type first.
    code, out = submit(apple, listing, '--dry-run', release='after-approval')
    assert code == 0 and out.index('release AFTER_APPROVAL') < out.index('Would send') and not apple.changes(), out
    # The other way round is no surprise release, but not what the file says either.
    apple.versions['v1']['releaseType'] = 'MANUAL'
    code, out = submit(apple, listing, release='after-approval')
    assert code == 1 and 'The submission file says release AFTER_APPROVAL, but Apple has version 6.0.0 with the release type MANUAL' in out, out
    assert not apple.changes() and not apple.submissions
    assert 'has the release type' not in run(apple, 'status')[1]
    # A day chosen on Apple's website publishes by itself too, and nothing here asks for that.
    apple.versions['v1']['releaseType'] = 'SCHEDULED'
    for file in ({}, {'release': 'after-approval'}):
        code, out = submit(apple, listing, **file)
        assert code == 1 and 'Not submitted' in out and 'SCHEDULED' in out and not apple.changes() and not apple.submissions, out
    apple.versions['v1']['releaseType'] = 'AFTER_APPROVAL'
    code, out = submit(apple, listing, release='after-approval')
    assert code == 0 and 'Version 6.0.0: WAITING_FOR_REVIEW, release AFTER_APPROVAL, build 12.' in out, out
    assert apple.in_review() == [['v1']]


def test_submit_goes_by_the_release_type_apple_has(apple, listing, pictures):
    """Not by what `prepare` set last: it may have been changed since, on Apple's website."""
    prepared(apple, listing, pictures)
    apple.versions['v1']['releaseType'] = 'AFTER_APPROVAL'
    code, out = submit(apple, listing)
    assert code == 1 and 'release type AFTER_APPROVAL' in out and not apple.changes() and not apple.submissions, out
    # `prepare` puts it right, and then it goes.
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 0 and apple.changes() == ['PATCH /v1/appStoreVersions/v1'], out
    code, out = submit(apple, listing)
    assert code == 0 and 'release MANUAL' in out, out


def test_a_submission_put_together_earlier_is_used_only_when_it_holds_nothing_else(apple, listing, pictures):
    prepared(apple, listing, pictures)

    def draft(*items):
        apple.submissions = {'old': {'platform': 'IOS', 'state': 'READY_FOR_REVIEW', '_items': list(items)}}
    this = ('appStoreVersion', 'v1', 'READY_FOR_REVIEW')
    # Something else in it would go to review with the app: named, and nothing is sent.
    for items, words in (([this, ('appCustomProductPageVersion', 'page', 'READY_FOR_REVIEW')], 'it holds this version, and appCustomProductPageVersion (READY_FOR_REVIEW)'),
                         ([('appEvent', 'event', 'READY_FOR_REVIEW')], 'it holds not this version, and appEvent (READY_FOR_REVIEW)'),
                         ([('appStoreVersion', 'mac', 'READY_FOR_REVIEW'), this], 'it holds this version, and appStoreVersion (READY_FOR_REVIEW)')):
        draft(*items)
        for more in ([], ['--dry-run']):
            code, out = submit(apple, listing, *more)
            assert code == 1 and words in out and 'holds more than this version' in out and 'Would send' not in out, out
            assert not apple.changes() and apple.submissions['old']['state'] == 'READY_FOR_REVIEW' and len(apple.submissions['old']['_items']) == len(items)
    # More than one of them: none is chosen.
    draft(this)
    apple.submissions['older'] = {'platform': 'IOS', 'state': 'READY_FOR_REVIEW', '_items': []}
    code, out = submit(apple, listing)
    assert code == 1 and 'Apple has 2 submissions of the iPhone app that were put together and never sent' in out and not apple.changes(), out
    # Apple still has something of the app in review.
    draft()
    apple.submissions['events'] = {'platform': 'IOS', 'state': 'IN_REVIEW', '_items': [('appEvent', 'event', 'ACCEPTED')]}
    code, out = submit(apple, listing)
    assert code == 1 and 'Apple still has an earlier submission of the iPhone app (IN_REVIEW)' in out and not apple.changes(), out
    # An empty one gets the version; what was taken out of one does not count.
    draft(('appEvent', 'event', 'REMOVED'))
    code, out = submit(apple, listing)
    assert code == 0 and apple.changes() == ['POST /v1/reviewSubmissionItems', 'PATCH /v1/reviewSubmissions/old'], out
    assert 'it holds not this version.' in out and apple.in_review() == [['event', 'v1']]
    # One that holds this version and nothing else is sent as it is.
    apple.versions['v1']['appVersionState'] = 'PREPARE_FOR_SUBMISSION'
    draft(this)
    code, out = submit(apple, listing)
    assert code == 0 and apple.changes() == ['PATCH /v1/reviewSubmissions/old'] and 'it holds this version.' in out, out
    # Rejected some days ago, and App Review still waits for an answer: a new change to the file hands nothing in.
    apple.versions['v1']['appVersionState'] = 'REJECTED'
    apple.submissions['old'].update(state='UNRESOLVED_ISSUES', submittedDate=ago(days=3))
    code, out = submit(apple, listing)
    assert code == 1 and 'unresolved issues' in out and not apple.changes(), out


def test_says_what_cannot_go_up(apple, listing, pictures, tmp_path):
    for build, words in (('11', 'cannot be submitted'), ('13', 'no build 13')):
        code, out = prepare(apple, listing, build=build)
        assert code == 1 and words in out and not apple.changes(), out
    # A submission file that cannot be read.
    (listing / 'submit.txt').write_text('6.0.0\n')
    for command in ('prepare', 'submit'):
        code, out = run(apple, command, '--submission', listing / 'submit.txt')
        assert code == 1 and 'submit.txt has 1 lines' in out and not apple.log, out
    # Texts that Apple would refuse stop the run before anything is sent.
    (listing / 'en-US/subtitle.txt').write_text('x' * 31)
    (listing / 'en-US/keywords.txt').write_text('تقویم,' * 9 + 'ab')
    code, out = prepare(apple, listing)
    assert code == 1 and 'subtitle: 31 characters, and Apple takes 30' in out and 'keywords: 101 bytes, and Apple takes 100' in out, out
    assert 'longer than two characters: ab' in out and not apple.changes()
    (listing / 'en-US/subtitle.txt').write_text('Fine')
    (listing / 'en-US/keywords.txt').write_text('shamsi,jalali')
    # Apple's App Store has no Persian listing.
    (listing / 'fa').mkdir()
    (listing / 'fa/description.txt').write_text('تقویم شمسی', encoding='utf-8')
    code, out = prepare(apple, listing)
    assert code == 1 and 'no Persian listing' in out and not apple.changes(), out
    (listing / 'fa').rename(listing / 'de-DE')
    # Pictures: transparency, a size of no device, and a size that two devices share.
    (pictures / 'apple-watch/2-coming.png').write_bytes(png(416, 496, 3, colour=6))
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 1 and 'apple-watch/2-coming.png has transparency' in out, out
    (pictures / 'apple-watch/2-coming.png').write_bytes(png(400, 500))
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 1 and 'apple-watch: 400 x 500, 416 x 496 pixels is no App Store screenshot size' in out, out
    (pictures / 'apple-watch/2-coming.png').unlink()
    (pictures / 'ipad-13-inch/1-board.png').write_bytes(png(2048, 2732))
    (pictures / 'ipad-13-inch/2-portrait.png').unlink()
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 1 and 'Name the folder as the one meant: IPAD_13_PROFILE, IPAD_129_PROFILE' in out, out
    (pictures / 'ipad-13-inch').rename(pictures / 'ipad_13_profile')
    for n in range(4):
        (pictures / f'iphone-6.3-inch/{n + 2}.png').write_bytes(png(1206, 2622, n + 2))
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 1 and 'iphone-6.3-inch: 5 pictures, and Apple shows 3 at most' in out, out
    for n in range(4):
        (pictures / f'iphone-6.3-inch/{n + 2}.png').unlink()
    # A second language has its own texts, the name from the settings and the same pictures.
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 0, out
    german = next(t for t, v in apple.texts.items() if v['locale'] == 'de-DE')
    assert apple.texts[german]['description'] == 'تقویم شمسی' and apple.shots(german) == apple.shots()
    assert apple.shots()['IPAD_13_PROFILE'] == ['1-board.png'] and len(apple.images) == 6  # each picture went up once
    assert [v['name'] for v in apple.names.values()] == ['Gahshomar Persian Calendar'] * 2
    # A picture that Apple cannot use is named.
    (pictures / 'apple-watch/bad.png').write_bytes(png(416, 496, 9))
    code, out = prepare(apple, listing, '--pictures', pictures)
    assert code == 1 and 'Apple could not use apple-watch/bad.png: IMAGE_BAD Not a picture' in out, out
    # A folder of pictures that is not there, or holds none.
    (tmp_path / 'empty/iphone-6.9-inch').mkdir(parents=True)
    for folder, words in ((tmp_path / 'empty', 'empty holds no pictures'), (tmp_path / 'nowhere', 'no folder of pictures nowhere')):
        code, out = prepare(apple, listing, '--pictures', folder)
        assert code == 1 and words in out and not apple.changes(), out


def test_a_listing_in_which_something_is_not_recognised_is_an_error(apple, listing, tmp_path):
    """A misspelt name would leave Apple with the old text, and nobody would see it."""
    def refused(words):
        code, out = prepare(apple, listing)
        assert code == 1 and words in out and not apple.changes(), out
    (listing / 'en-US/promo.txt').write_text('Dates of your own.')
    refused('appstore/en-US/promo.txt is no text of the listing. Those are subtitle.txt, keywords.txt, promotional_text.txt, description.txt, whats_new.txt')
    (listing / 'en-US/promo.txt').rename(listing / 'en-US/name.txt')  # the name is in the settings
    refused('appstore/en-US/name.txt is no text of the listing')
    (listing / 'en-US/name.txt').unlink()
    (listing / 'pictures').mkdir()
    refused('appstore/pictures is no language of the listing')
    (listing / 'pictures').rename(listing / 'de-DE')
    refused("appstore/de-DE holds none of the listing's texts")
    (listing / 'de-DE').rmdir()
    # The folder of the App Store page's language has to be there.
    (listing / 'en-US').rename(listing / 'en-GB')
    refused("appstore has no folder en-US, the language of the app's App Store page, with the listing's texts")
    assert 'only en-GB' in prepare(apple, listing)[1]
    for f in (listing / 'en-GB').iterdir():
        f.unlink()
    (listing / 'en-GB').rmdir()
    refused('nothing in it is a listing')
    code, out = run(apple, 'prepare', '--submission', listing / 'submit.txt', '--listing', tmp_path / 'nowhere')
    assert code == 1 and 'no listing folder nowhere' in out and not apple.changes(), out


def test_a_later_folder_of_pictures_replaces_an_earlier_one_of_the_same_device(apple, listing, pictures, tmp_path):
    newer = tmp_path / 'newer'
    (newer / 'apple-watch').mkdir(parents=True)
    for n in range(2):
        (newer / f'apple-watch/{n + 1}-capture.png').write_bytes(png(416, 496, 40 + n))
    apple.versions['v1']['copyright'] = COPYRIGHT
    code, out = prepare(apple, listing, '--pictures', pictures, '--pictures', newer)
    assert code == 0, out
    assert apple.shots()['WATCH_SERIES_10_PROFILE'] == ['1-capture.png', '2-capture.png'] and len(apple.shots()) == 4
    assert prepare(apple, listing, '--pictures', pictures, '--pictures', newer)[0] == 0 and not apple.changes()


def test_a_later_version_is_made_new_and_needs_whats_new(apple, listing, pictures):
    apple.versions['v1'].update(appVersionState='READY_FOR_DISTRIBUTION', versionString='6.0.0', copyright=COPYRIGHT)
    code, out = prepare(apple, listing, version='6.0.1', release='after-approval')
    assert code == 1 and 'no build 12 of version 6.0.1' in out, out
    apple.builds['b12']['_train'] = '6.0.1'
    code, out = prepare(apple, listing, '--pictures', pictures, version='6.0.1', release='after-approval')
    assert code == 0 and 'POST /v1/appStoreVersions' in apple.changes(), out
    new_id, new = next((id, v) for id, v in apple.versions.items() if v['versionString'] == '6.0.1')
    assert (new['platform'], new['releaseType'], new['_build'], new['copyright']) == ('IOS', 'AFTER_APPROVAL', 'b12', None)
    assert apple.versions['v1']['versionString'] == '6.0.0'
    # Apple asks for "What's New" from the second version on: it blocks, and `submit` says so.
    lacking = 'en-US: no "What\'s New" text, which Apple asks for from an app\'s second version on (ios/appstore/en-US/whats_new.txt)'
    assert f'- {lacking}' in out, out
    new['copyright'] = COPYRIGHT
    code, out = submit(apple, listing, version='6.0.1', release='after-approval')
    assert code == 1 and f'::error::- {lacking}' in out and not apple.changes() and not apple.submissions, out
    (listing / 'en-US/whats_new.txt').write_text('Faster.\n')
    code, out = prepare(apple, listing, '--pictures', pictures, version='6.0.1', release='after-approval')
    text = next(t for t in apple.texts.values() if t['_version'] == new_id)
    assert code == 0 and text['whatsNew'] == 'Faster.' and "What's New" not in out[out.index('blocks submission:'):], out
    code, out = submit(apple, listing, version='6.0.1', release='after-approval')
    assert code == 0 and apple.in_review() == [[new_id]], out
    # The version before it stays as it is, whatever the file says.
    code, out = submit(apple, listing)
    assert code == 0 and 'Version 6.0.0 is READY_FOR_DISTRIBUTION: it has been through review. Nothing sent.' in out and not apple.changes(), out


def test_whats_new_is_left_out_of_a_first_version(apple, listing, pictures):
    (listing / 'en-US/whats-new.txt').write_text('Faster.')  # a hyphen in a name is read as the underscore
    out = prepared(apple, listing, pictures)
    assert apple.texts['t1']['whatsNew'] is None and "\"What's New\" is left out" in out


def test_text_limits():
    """Apple's limits (name 30, subtitle 30, keywords 100 bytes, promotional text 170, description 4000)."""
    too_long = load('asc-submit').too_long
    at_most = {'name': 'n' * 30, 'subtitle': 's' * 30, 'keywords': 'shamsi,' * 11 + 'تقویم,شمسی,abc', 'promotional_text': 'p' * 170,
               'description': 'd' * 4000, 'whats_new': 'w' * 4000}
    assert len(at_most['keywords'].encode()) == 100 and too_long({'en-US': at_most}) == []
    for field, text in at_most.items():
        bad = too_long({'en-US': {field: text + 'x'}})
        assert len(bad) == 1 and field in bad[0], bad
    assert 'bytes' in too_long({'en-US': {'keywords': 'تقویم,' * 10}})[0]  # 60 characters, 110 bytes
    assert too_long({'en-US': {'subtitle': ''}}) and too_long({'en-US': {'name': 'G'}})


def test_settings_follow_the_decisions():
    import yaml
    rule = next(r for r in yaml.safe_load((ROOT / 'qa/decisions.yml').read_text())['rules'] if r['id'] == 'full-app-name')
    assert SETTINGS['name'] in rule['rule'] and 2 <= len(SETTINGS['name']) <= 30
    assert SETTINGS['price'] == 'free' and 'releaseType' not in SETTINGS  # the release type is the submission file's
    assert all(SETTINGS[k].startswith('https://') for k in ('supportUrl', 'marketingUrl', 'privacyPolicyUrl'))
    assert set(SETTINGS['ageRating'].values()) == {False, 'NONE'}
    # The app's own Info.plist gives Apple the same answer about encryption.
    assert SETTINGS['usesNonExemptEncryption'] is False and 'ITSAppUsesNonExemptEncryption: false' in (ROOT / 'ios/project.yml').read_text()


def test_the_listing_in_the_repository_is_one_apple_takes():
    """ios/appstore as it is committed: read by the script's own reader, so every text is within
    Apple's limits, and English only."""
    asc = load('asc-submit')
    texts = asc.read_listing(ROOT / 'ios/appstore', 'en-US')
    assert list(texts) == ['en-US'] and {'subtitle', 'keywords', 'promotional_text', 'description'} <= set(texts['en-US'])
    english = texts['en-US']
    assert len(english['keywords'].encode()) <= 100 and len(english['subtitle']) <= 30
    # What the decisions say of the app, the listing says too.
    assert 'holiday' not in english['description'].lower() and 'Persian (Solar Hijri) and Gregorian' in english['description']
    for other in ('lunar', 'islamic', 'hebrew', 'chinese'):
        assert other not in (english['description'] + english['keywords'] + english['promotional_text']).lower(), other
    # No person is named: the copyright line, which names one, is not here.
    assert not list((ROOT / 'ios/appstore').rglob('copyright*'))
