"""ios/scripts/asc-submit.py: the way from a build in TestFlight to App Review, against a stand-in for
Apple's API that keeps an app record as it is before its first submission. No Apple account is
involved, and the listing texts here are made up: the real ones are not in this repository."""
import http.server, importlib.util, json, os, pathlib, re, struct, subprocess, sys, threading, urllib.parse, zlib
import pytest
from test_asc_key import ISSUER, KEY, TEAM, new_key

ROOT = pathlib.Path(__file__).parent.parent
SCRIPT = ROOT / 'ios/scripts/asc-submit.py'
SETTINGS = json.loads((ROOT / 'ios/scripts/appstore-settings.json').read_text())
APP = 'org.gahshomar.Gahshomar'
# Stand-ins, not anybody's: the tests only look for them in what is printed.
CONTACT = {'contactFirstName': 'Givenname', 'contactLastName': 'Familyname', 'contactPhone': '+10000000000',
           'contactEmail': 'review-contact@example.invalid', 'notes': 'Nothing to sign in to.', 'demoAccountRequired': False}
COPYRIGHT = '2026 Holder Of The Rights'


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

    def image(self, id):
        i = self.images[id]
        return row('appAssetLibraryImages', id, {**i, 'uploadOperations': [
            {'method': 'PUT', 'url': f'{self.url}/part/{id}/{o}', 'offset': o, 'length': n, 'requestHeaders': [{'name': 'Content-Type', 'value': 'image/png'}]}
            for o, n in ((0, i['fileSize'] // 2), (i['fileSize'] // 2, i['fileSize'] - i['fileSize'] // 2))] if i['state'] == 'AWAITING_UPLOAD' else None})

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
                assert query['filter[app]'] == 'app' and query['filter[platform]'] == 'IOS'
                return 200, {'data': [row('reviewSubmissions', r, v) for r, v in self.submissions.items()]}
            if x := m('/v1/reviewSubmissions/(\\w+)/items'):
                return 200, {'data': [row('reviewSubmissionItems', f'item{i}', {'state': 'READY_FOR_REVIEW'}, appStoreVersion=('appStoreVersions', v))
                                      for i, v in enumerate(self.submissions[x[1]]['_items'])]}
            if path == '/v1/appAssetLibraryRefData':
                return 200, {'data': [row('appAssetLibraryRefData', 'ref', REF)]}
            if path == '/v1/apps/app/assetLibrary':
                return 200, {'data': row('appAssetLibraries', 'library', {})}
            if path == '/v1/appAssetLibraries/library/images':
                return 200, {'data': [self.image(i) for i in self.images]}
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
                if 'whatsNew' in new:
                    return refused("The attribute 'whatsNew' cannot be edited for the first version")
                self.texts[x[1]].update(new)
            elif x := m('/v1/appAssetLibraryImages/(\\w+)'):
                assert new == {'uploaded': True}  # no checksum in the asset library
                i = self.images[x[1]]
                if len(b''.join(self.parts[x[1]][o] for o in sorted(self.parts.get(x[1], {})))) != i['fileSize']:
                    return refused('The bytes received do not match fileSize')
                i['state'] = 'UPLOAD_COMPLETE'
            elif x := m('/v1/reviewSubmissions/(\\w+)'):
                assert new == {'submitted': True}
                r = self.submissions[x[1]]
                r['state'] = 'WAITING_FOR_REVIEW'
                for v in r['_items']:
                    self.versions[v]['appVersionState'] = 'WAITING_FOR_REVIEW'
                return 200, {'data': row('reviewSubmissions', x[1], r)}
            else:
                raise AssertionError((method, path))
            return 200, {'data': {}}
        if method == 'DELETE':
            if x := m('/v1/appAssetLibraryPlacements/(\\w+)'):
                p = self.placements.pop(x[1])
                self.order[p['text'], p['group']].remove(x[1])
                return 204, None
            if x := m('/v1/appAssetLibraryImages/(\\w+)'):
                if any(p['image'] == x[1] for p in self.placements.values()):
                    return refused('The asset cannot be deleted while placements still use it.')
                del self.images[x[1]]
                return 204, None
        if method == 'POST':
            kind = data['type']
            assert path == ('/v2/' if kind == 'appAvailabilities' else '/v1/') + kind
            if kind == 'appStoreVersions':
                if any(v['platform'] == new['platform'] and v['appVersionState'] == 'PREPARE_FOR_SUBMISSION' for v in self.versions.values()):
                    return refused('You cannot create a new version of the App in the current state.')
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
                self.submissions[id] = {'platform': 'IOS', 'state': 'READY_FOR_REVIEW', '_items': []}
                return 201, {'data': row(kind, id, self.submissions[id])}
            if kind == 'reviewSubmissionItems':
                assert 'attributes' not in data
                self.submissions[to('reviewSubmission')]['_items'].append(to('appStoreVersion'))
                return 201, {'data': row(kind, self.id('item'), {'state': 'READY_FOR_REVIEW'})}
        raise AssertionError((method, path))

    def changes(self):
        return [line for line in self.log if not line.startswith('GET ')]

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
           'TEAM': TEAM, 'KEY': KEY, 'ISSUER': ISSUER, 'P8': apple.p8, 'COPYRIGHT': '© ' + COPYRIGHT, **env}
    apple.log.clear()
    r = subprocess.run([sys.executable, SCRIPT, *map(str, args)], env=env, capture_output=True, text=True)
    out = r.stdout + r.stderr
    assert 'Traceback' not in out, out
    for value in (KEY, ISSUER, TEAM, apple.p8.split('\n')[1]):
        assert value not in out, 'a secret was printed'
    # Of the review contact and of the copyright line, which name a person, nothing is printed.
    for value in ('Givenname', 'Familyname', '10000000000', 'example.invalid', 'Nothing to sign in to', 'Holder Of The Rights'):
        assert value not in out, out
    # And nothing here ever writes the review contact details or anything about privacy answers.
    assert not [line for line in apple.changes() if 'ReviewDetail' in line or 'rivacy' in line or 'DataUsage' in line]
    return r.returncode, out


@pytest.fixture
def listing(tmp_path):
    """A listing folder as the store collection has it, zipped into one folder, with the Mac's things beside."""
    root = tmp_path / 'unzipped' / 'app-store'
    for name, text in (('subtitle.txt', 'Two calendars\n'), ('keywords.txt', 'shamsi,jalali,تقویم'), ('iphone-description.txt', 'One month.\r\nBoth calendars.\n'),
                       ('iphone-promotional-text.txt', 'Dates of your own.'), ('whats-new.txt', 'Faster.'),
                       ('mac-description.txt', 'For the Mac.'), ('category.txt', 'Productivity')):
        root.mkdir(parents=True, exist_ok=True)
        (root / name).write_text(text, encoding='utf-8')
    for folder, pictures in (('iphone-6.9-inch', [('1-calendar.png', 1320, 2868), ('2-birthdays.png', 1320, 2868), ('10-last.png', 1320, 2868)]),
                             ('iphone-6.3-inch', [('1-calendar.png', 1206, 2622)]),
                             ('ipad-13-inch', [('1-board.png', 2752, 2064), ('2-portrait.png', 2064, 2752)]),
                             ('apple-watch', [('1-today.png', 416, 496)]), ('mac', [('1-calendar.png', 2880, 1800)])):
        (root / folder).mkdir()
        for n, (name, width, height) in enumerate(pictures):
            (root / folder / name).write_bytes(png(width, height, n))
    return root


def test_status_only_reads_and_says_what_is_missing(apple):
    code, out = run(apple, 'status')
    assert code == 0 and not apple.changes(), out
    assert 'IOS 1.0: PREPARE_FOR_SUBMISSION' in out and 'MAC_OS 6.0.0' in out
    assert '6.0.0 (12): VALID, no encryption to declare, 2027-03-28' in out and '6.0.0 (11): VALID, expired' in out
    assert 'review contact details: first name yes, last name yes, phone yes, email yes; notes yes; needs a sign-in no' in out
    assert 'App Privacy answers' in out
    blocks = out[out.index('blocks submission:'):]
    for missing in ('no build is attached', 'no copyright line', 'en-US: no description, keywords, supportUrl', 'en-US: no privacy policy URL',
                    'no iPhone screenshots', 'no iPad screenshots', 'no Apple Watch screenshots', 'no primary category',
                    f'age rating: {len(SETTINGS["ageRating"])} questions have no answer', 'content rights', 'no price', 'no countries or regions'):
        assert missing in blocks, missing
    # What the owner has not filled in on the website is named, never written.
    apple.review = {**CONTACT, 'contactPhone': None}
    assert 'the review contact details lack: phone' in run(apple, 'status')[1]
    apple.review = None
    code, out = run(apple, 'status', '--version', '1.0')
    assert code == 0 and '- no review contact details' in out and not apple.changes()
    # Asked about a version that Apple does not have yet, it shows the one that `prepare` would use.
    code, out = run(apple, 'status', '--version', '6.0.0')
    assert code == 0 and 'no version 6.0.0 of the iPhone app yet' in out and 'Version 1.0: PREPARE_FOR_SUBMISSION' in out, out


def test_prepare_sets_everything_once(apple, listing):
    code, out = run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing.parent)
    assert code == 0 and 'blocks submission: nothing that the API shows' in out, out
    v = apple.versions['v1']
    # The version that came with the app record is used; approval alone does not publish.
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
    assert t['whatsNew'] is None and "\"What's New\" is left out" in out
    assert apple.shots() == {'IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE': ['1-calendar.png', '2-birthdays.png', '10-last.png'],
                             'IPHONE_DYNAMIC_ISLAND_MEDIUM_PROFILE': ['1-calendar.png'],
                             'IPAD_13_PROFILE': ['1-board.png', '2-portrait.png'], 'WATCH_SERIES_10_PROFILE': ['1-today.png']}
    assert 'mac: 2880 x 1800 is not a size of the iPhone app' in out
    # Every picture arrived whole.
    files = {f.read_bytes() for f in listing.glob('*/*.png') if f.parent.name != 'mac'}
    assert {b''.join(parts[o] for o in sorted(parts)) for parts in apple.parts.values()} == files and len(apple.images) == 7
    assert COPYRIGHT not in out and 'not shown' in out
    assert apple.review == CONTACT

    # Again: nothing is sent.
    code, out = run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing.parent)
    assert code == 0 and not apple.changes() and 'Nothing to change' in out, (out, apple.changes())

    # One picture is drawn again and one goes: only those are sent, and the order is kept.
    (listing / 'iphone-6.9-inch/2-birthdays.png').write_bytes(png(1320, 2868, 77))
    (listing / 'iphone-6.9-inch/10-last.png').unlink()
    (listing / 'subtitle.txt').write_text('Persian and Gregorian dates')
    code, out = run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing.parent)
    assert code == 0, out
    assert sorted(re.sub(r'\d+$', '', line) for line in apple.changes()) == [
        'DELETE /v1/appAssetLibraryPlacements/p', 'DELETE /v1/appAssetLibraryPlacements/p', 'PATCH /v1/appAssetLibraryImages/i',
        'PATCH /v1/appInfoLocalizations/n', 'POST /v1/appAssetLibraryImages', 'POST /v1/appAssetLibraryPlacementOrderingRequests',
        'POST /v1/appAssetLibraryPlacements']
    assert apple.shots()['IPHONE_DYNAMIC_ISLAND_LARGE_PROFILE'] == ['1-calendar.png', '2-birthdays.png']
    assert apple.names['n1']['subtitle'] == 'Persian and Gregorian dates'
    assert run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing.parent)[0] == 0 and not apple.changes()


def test_dry_run_sends_nothing(apple, listing):
    before = json.dumps([apple.versions, apple.names, apple.texts, apple.age, apple.app], sort_keys=True)
    code, out = run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing, '--dry-run')
    assert code == 0 and not apple.changes() and not apple.images and not apple.parts, (out, apple.changes())
    assert before == json.dumps([apple.versions, apple.names, apple.texts, apple.age, apple.app], sort_keys=True)
    for request in ('PATCH /v1/appStoreVersions/v1 ', 'PATCH /v1/appStoreVersions/v1/relationships/build', 'PATCH /v1/appInfos/info',
                    'PATCH /v1/ageRatingDeclarations/age', 'POST /v1/appPriceSchedules', 'PATCH /v1/appInfoLocalizations/n1',
                    'PATCH /v1/appStoreVersionLocalizations/t1', 'POST /v1/appAssetLibraryImages', 'POST /v1/appAssetLibraryPlacements',
                    'POST /v1/appAssetLibraryPlacementOrderingRequests', 'POST /v2/appAvailabilities'):
        assert f'Would send {request}' in out, request
    assert 'Would send the file iphone-6.9-inch/1-calendar.png' in out and 'Sending' not in out
    assert 'requests would be sent. Nothing was changed.' in out and COPYRIGHT not in out
    # A long text and a long list are cut in the log.
    assert '"versionString": "6.0.0"' in out and '3 in all' not in out

    assert run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing)[0] == 0
    code, out = run(apple, 'submit', '--version', '6.0.0', '--dry-run')
    assert code == 0 and not apple.changes() and not apple.submissions, out
    assert 'Would send POST /v1/reviewSubmissions ' in out and 'Would send POST /v1/reviewSubmissionItems' in out
    assert 'Nothing was submitted' in out and apple.versions['v1']['appVersionState'] == 'PREPARE_FOR_SUBMISSION'
    # What Apple's approval would lead to is said before the requests.
    assert out.index('Version 6.0.0: PREPARE_FOR_SUBMISSION, release MANUAL.') < out.index('Would send')


def test_submit_needs_the_version_typed_again(apple, listing):
    # Nothing prepared: it says what is missing, and sends nothing.
    code, out = run(apple, 'submit', '--version', '1.0', '--confirm', '1.0')
    assert code == 1 and 'Not submitted. Version 1.0 still lacks:' in out and '- no build is attached' in out and not apple.changes(), out
    # A new app record's version releases after approval: said in the same run as what is missing.
    assert 'Apple has version 1.0 with the release type AFTER_APPROVAL' in out, out
    assert run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing)[0] == 0
    for confirm in ([], ['--confirm', '6.0'], ['--confirm', 'yes']):
        code, out = run(apple, 'submit', '--version', '6.0.0', *confirm)
        assert code == 1 and 'Not submitted' in out and '--confirm 6.0.0' in out and not apple.changes(), out
    code, out = run(apple, 'submit', '--version', '6.0.1', '--confirm', '6.0.1')
    assert code == 1 and 'no version 6.0.1' in out and not apple.changes(), out

    code, out = run(apple, 'submit', '--version', '6.0.0', '--confirm', '6.0.0')
    assert code == 0 and 'Submitted. Review submission: WAITING_FOR_REVIEW. Version 6.0.0: WAITING_FOR_REVIEW, release MANUAL.' in out, out
    assert [re.sub(r'\d+$', '', line) for line in apple.changes()] == ['POST /v1/reviewSubmissions', 'POST /v1/reviewSubmissionItems', 'PATCH /v1/reviewSubmissions/r']
    assert [r['_items'] for r in apple.submissions.values()] == [['v1']]
    # Once Apple has it, nothing more is sent, and it cannot be changed either.
    code, out = run(apple, 'submit', '--version', '6.0.0', '--confirm', '6.0.0')
    assert code == 0 and 'with Apple already' in out and not apple.changes(), out
    code, out = run(apple, 'prepare', '--version', '6.0.0', '--build', '12')
    assert code == 1 and 'cannot be changed any more' in out and not apple.changes(), out
    assert 'Nothing to submit: Apple has version 6.0.0' in run(apple, 'status')[1]


def test_submit_refuses_a_version_that_would_publish_itself(apple, listing):
    """With any release type but MANUAL, Apple's approval puts the app on the App Store with no
    further step. A run that does not say so in as many words hands no such version to App Review."""
    refused = 'Not submitted. Apple has version 6.0.0 with the release type AFTER_APPROVAL'
    # Prepared with "after approval" on purpose, and then submitted by a run that does not say it.
    assert run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing, '--release', 'after-approval')[0] == 0
    assert apple.versions['v1']['releaseType'] == 'AFTER_APPROVAL'
    assert 'Note: version 6.0.0 has the release type AFTER_APPROVAL' in run(apple, 'status')[1]
    for more in (['--confirm', '6.0.0'], ['--confirm', '6.0.0', '--release', 'manual'], ['--dry-run'], ['--dry-run', '--release', 'manual']):
        code, out = run(apple, 'submit', '--version', '6.0.0', *more)
        assert code == 1 and refused in out and '--release after-approval' in out, out
        assert 'Version 6.0.0: PREPARE_FOR_SUBMISSION, release AFTER_APPROVAL.' in out, out
        assert not apple.changes() and not apple.submissions and 'Would send' not in out, out
    # Said in as many words, it goes, and the dry run shows the type first.
    code, out = run(apple, 'submit', '--version', '6.0.0', '--release', 'after-approval', '--dry-run')
    assert code == 0 and out.index('release AFTER_APPROVAL.') < out.index('Would send') and not apple.changes(), out
    # The other way round is no surprise release, but not what the run says either.
    apple.versions['v1']['releaseType'] = 'MANUAL'
    code, out = run(apple, 'submit', '--version', '6.0.0', '--confirm', '6.0.0', '--release', 'after-approval')
    assert code == 1 and 'This run says release AFTER_APPROVAL, but Apple has version 6.0.0 with the release type MANUAL' in out, out
    assert not apple.changes() and not apple.submissions
    assert 'has the release type' not in run(apple, 'status')[1]
    # A day chosen on Apple's website publishes by itself too, and nothing here asks for that.
    apple.versions['v1']['releaseType'] = 'SCHEDULED'
    for more in ([], ['--release', 'after-approval']):
        code, out = run(apple, 'submit', '--version', '6.0.0', '--confirm', '6.0.0', *more)
        assert code == 1 and 'Not submitted' in out and 'SCHEDULED' in out and not apple.changes() and not apple.submissions, out
    apple.versions['v1']['releaseType'] = 'AFTER_APPROVAL'
    code, out = run(apple, 'submit', '--version', '6.0.0', '--confirm', '6.0.0', '--release', 'after-approval')
    assert code == 0 and 'Version 6.0.0: WAITING_FOR_REVIEW, release AFTER_APPROVAL.' in out, out
    assert [r['_items'] for r in apple.submissions.values()] == [['v1']]


def test_submit_goes_by_the_release_type_apple_has(apple, listing):
    """Not by what `prepare` set last: it may have been changed since, on Apple's website or by another run."""
    assert run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing)[0] == 0
    apple.versions['v1']['releaseType'] = 'AFTER_APPROVAL'
    code, out = run(apple, 'submit', '--version', '6.0.0', '--confirm', '6.0.0')
    assert code == 1 and 'release type AFTER_APPROVAL' in out and not apple.changes() and not apple.submissions, out
    # `prepare` puts it right, and then it goes.
    code, out = run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing)
    assert code == 0 and apple.changes() == ['PATCH /v1/appStoreVersions/v1'], out
    code, out = run(apple, 'submit', '--version', '6.0.0', '--confirm', '6.0.0')
    assert code == 0 and 'release MANUAL.' in out, out


def test_a_submission_put_together_earlier_is_used(apple, listing):
    assert run(apple, 'prepare', '--version', '6.0.0', '--build', '12', '--listing', listing)[0] == 0
    apple.submissions['old'] = {'platform': 'IOS', 'state': 'READY_FOR_REVIEW', '_items': ['v1']}
    code, out = run(apple, 'submit', '--version', '6.0.0', '--confirm', '6.0.0')
    assert code == 0 and apple.changes() == ['PATCH /v1/reviewSubmissions/old'], out
    apple.versions['v1']['appVersionState'] = 'REJECTED'
    apple.submissions['old']['state'] = 'UNRESOLVED_ISSUES'
    code, out = run(apple, 'submit', '--version', '6.0.0', '--confirm', '6.0.0')
    assert code == 1 and 'unresolved issues' in out and not apple.changes(), out


def test_says_what_cannot_go_up(apple, listing, tmp_path):
    def prepare(*more):
        return run(apple, 'prepare', '--version', '6.0.0', '--build', '12', *more)
    for build, words in (('11', 'cannot be submitted'), ('13', 'no build 13')):
        code, out = run(apple, 'prepare', '--version', '6.0.0', '--build', build)
        assert code == 1 and words in out and not apple.changes(), out
    # Texts that Apple would refuse stop the run before anything is sent.
    (listing / 'subtitle.txt').write_text('x' * 31)
    (listing / 'keywords.txt').write_text('تقویم,' * 9 + 'ab')
    code, out = prepare('--listing', listing)
    assert code == 1 and 'subtitle: 31 characters, and Apple takes 30' in out and 'keywords: 101 bytes, and Apple takes 100' in out, out
    assert 'longer than two characters: ab' in out and not apple.changes()
    (listing / 'subtitle.txt').write_text('Fine')
    (listing / 'keywords.txt').write_text('shamsi,jalali')
    # Apple's App Store has no Persian listing.
    (listing / 'fa').mkdir()
    (listing / 'fa/description.txt').write_text('تقویم شمسی', encoding='utf-8')
    code, out = prepare('--listing', listing)
    assert code == 1 and 'no Persian listing' in out and not apple.changes(), out
    (listing / 'fa').rename(listing / 'de-DE')
    # Pictures: transparency, a size of no device, and a size that two devices share.
    (listing / 'apple-watch/2-coming.png').write_bytes(png(416, 496, 3, colour=6))
    code, out = prepare('--listing', listing)
    assert code == 1 and 'apple-watch/2-coming.png has transparency' in out, out
    (listing / 'apple-watch/2-coming.png').write_bytes(png(400, 500))
    code, out = prepare('--listing', listing)
    assert code == 1 and 'apple-watch: 400 x 500, 416 x 496 pixels is no App Store screenshot size' in out, out
    (listing / 'apple-watch/2-coming.png').unlink()
    (listing / 'ipad-13-inch/1-board.png').write_bytes(png(2048, 2732))
    (listing / 'ipad-13-inch/2-portrait.png').unlink()
    code, out = prepare('--listing', listing)
    assert code == 1 and 'Name the folder as the one meant: IPAD_13_PROFILE, IPAD_129_PROFILE' in out, out
    (listing / 'ipad-13-inch').rename(listing / 'ipad_13_profile')
    for n in range(4):
        (listing / f'iphone-6.3-inch/{n + 2}.png').write_bytes(png(1206, 2622, n + 2))
    code, out = prepare('--listing', listing)
    assert code == 1 and 'iphone-6.3-inch: 5 pictures, and Apple shows 3 at most' in out, out
    for n in range(4):
        (listing / f'iphone-6.3-inch/{n + 2}.png').unlink()
    # A second language has its own texts, the name from the settings and the first language's pictures.
    code, out = prepare('--listing', listing)
    assert code == 0, out
    german = next(t for t, v in apple.texts.items() if v['locale'] == 'de-DE')
    assert apple.texts[german]['description'] == 'تقویم شمسی' and apple.shots(german) == apple.shots()
    assert apple.shots()['IPAD_13_PROFILE'] == ['1-board.png'] and len(apple.images) == 6  # each picture went up once
    assert [v['name'] for v in apple.names.values()] == ['Gahshomar Persian Calendar'] * 2
    # A picture that Apple cannot use is named.
    (listing / 'apple-watch/bad.png').write_bytes(png(416, 496, 9))
    code, out = prepare('--listing', listing)
    assert code == 1 and 'Apple could not use apple-watch/bad.png: IMAGE_BAD Not a picture' in out, out


def test_a_later_listing_folder_replaces_an_earlier_one(apple, listing, tmp_path):
    """As ios-submit.yml gives them: the watch's plain captures, the store collection, the text variables."""
    watch, texts = tmp_path / 'watch', tmp_path / 'texts'
    (watch / 'apple-watch').mkdir(parents=True)
    for n in range(2):
        (watch / f'apple-watch/{n + 1}-capture.png').write_bytes(png(416, 496, 40 + n))
    texts.mkdir()
    (texts / 'subtitle.txt').write_text('From a variable\n')
    # The whole collection, with the other stores' folders beside Apple's.
    (listing.parent / 'play-store').mkdir()
    (listing.parent / 'play-store/title.txt').write_text('Not for Apple')
    args = ['prepare', '--version', '6.0.0', '--build', '12', '--listing', watch, '--listing', listing.parent, '--listing', texts]
    code, out = run(apple, *args)
    assert code == 0, out
    assert apple.shots()['WATCH_SERIES_10_PROFILE'] == ['1-today.png'] and len(apple.shots()) == 4
    assert apple.names['n1']['subtitle'] == 'From a variable' and apple.texts['t1']['keywords'] == 'shamsi,jalali,تقویم'
    # A collection without watch pictures leaves the captures in place, and an empty folder changes nothing.
    for f in (listing / 'apple-watch').iterdir():
        f.unlink()
    (tmp_path / 'empty').mkdir()
    code, out = run(apple, *args, '--listing', tmp_path / 'empty')
    assert code == 0 and apple.shots()['WATCH_SERIES_10_PROFILE'] == ['1-capture.png', '2-capture.png'], out
    assert run(apple, *args)[0] == 0 and not apple.changes()
    code, out = run(apple, *args, '--listing', tmp_path / 'nowhere')
    assert code == 1 and 'no listing folder nowhere' in out, out


def test_a_later_version_is_made_new(apple):
    apple.versions['v1'].update(appVersionState='READY_FOR_DISTRIBUTION', versionString='6.0.0')
    code, out = run(apple, 'prepare', '--version', '6.0.1', '--build', '12', '--release', 'after-approval')
    assert code == 1 and 'no build 12 of version 6.0.1' in out, out
    apple.builds['b12']['_train'] = '6.0.1'
    code, out = run(apple, 'prepare', '--version', '6.0.1', '--build', '12', '--release', 'after-approval')
    assert code == 0 and 'POST /v1/appStoreVersions' in apple.changes(), out
    new = next(v for v in apple.versions.values() if v['versionString'] == '6.0.1')
    assert (new['platform'], new['releaseType'], new['_build']) == ('IOS', 'AFTER_APPROVAL', 'b12')
    assert apple.versions['v1']['versionString'] == '6.0.0'


def load(name):
    spec = importlib.util.spec_from_file_location(name.replace('-', '_'), ROOT / 'ios/scripts' / f'{name}.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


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
    assert SETTINGS['releaseType'] == 'MANUAL' and SETTINGS['price'] == 'free'
    assert all(SETTINGS[k].startswith('https://') for k in ('supportUrl', 'marketingUrl', 'privacyPolicyUrl'))
    assert set(SETTINGS['ageRating'].values()) == {False, 'NONE'}
    # The app's own Info.plist gives Apple the same answer about encryption.
    assert SETTINGS['usesNonExemptEncryption'] is False and 'ITSAppUsesNonExemptEncryption: false' in (ROOT / 'ios/project.yml').read_text()


def test_captures_come_out_at_the_store_sizes(tmp_path):
    Image = pytest.importorskip('PIL.Image')
    shots = load('appstore-shots')
    for folder, names, size, mode in (('ui', [s for _, s, _ in shots.SHOTS['iphone']], (1178, 2556), 'RGB'),
                                      ('ipad', [s for _, s, _ in shots.SHOTS['ipad']], (2064, 2752), 'RGB'),
                                      ('watch/watch', [s for _, s, _ in shots.SHOTS['watch']], (416, 496), 'RGBA')):
        (tmp_path / folder).mkdir(parents=True)
        for name in names:
            im = Image.new(mode, size, (200, 30, 30, 0)[:len(mode)])
            im.putpixel((size[0] - 1, 5), (1, 2, 3, 255)[:len(mode)])
            im.save(tmp_path / folder / f'{name}.png')
    shots.main([str(tmp_path / 'ui'), str(tmp_path / 'ipad'), str(tmp_path / 'watch'), str(tmp_path / 'out')])
    made = {str(p.relative_to(tmp_path / 'out')): Image.open(p) for p in sorted((tmp_path / 'out').rglob('*.png'))}
    assert len(made) == 14 and {im.mode for im in made.values()} == {'RGB'}
    assert made['iphone/1-calendar.png'].size == (1179, 2556)
    assert made['iphone/1-calendar.png'].getpixel((1177, 5)) == made['iphone/1-calendar.png'].getpixel((1178, 5)) == (1, 2, 3)
    assert made['ipad/1-board.png'].size == (2752, 2064) and made['ipad/3-portrait.png'].size == (2064, 2752)
    assert made['watch/1-today-english.png'].size == (416, 496) and made['watch/1-today-english.png'].getpixel((0, 0)) == (0, 0, 0)
    # The sizes are ones that asc-submit.py's stand-in for Apple takes, so the two scripts fit together.
    known = {(s['dimensions']['minWidth'], s['dimensions']['minHeight']) for s in REF['imageSpecs']}
    assert {im.size for im in made.values()} <= known
    (tmp_path / 'ui/main-en-light.png').unlink()
    Image.new('RGB', (750, 1334)).save(tmp_path / 'ui/main-en-light.png')
    with pytest.raises(SystemExit, match='no App Store size'):
        shots.main([str(tmp_path / 'ui'), str(tmp_path / 'ipad'), str(tmp_path / 'watch'), str(tmp_path / 'out')])
