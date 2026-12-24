"""ios/scripts/asc-sign.py: the way from an API key to a build in TestFlight, against a stand-in for
Apple's API that keeps bundle IDs, certificates, profiles and uploads. Certificates are made with a
throwaway authority; no Apple account is involved."""
import base64, hashlib, http.server, json, os, pathlib, plistlib, re, subprocess, sys, threading, urllib.parse
import pytest
from test_asc_key import ISSUER, KEY, TEAM, new_key

SCRIPT = pathlib.Path(__file__).parent.parent / 'ios/scripts/asc-sign.py'
APP, GROUP = 'org.gahshomar.Gahshomar', 'group.org.gahshomar.Gahshomar'
BUNDLES = [APP, APP + '.Widgets', APP + '.watchkitapp', APP + '.watchkitapp.Complications']


def ssl(*args, data=None):
    return subprocess.run(['openssl', *args], input=data, capture_output=True, check=True).stdout


class Apple:
    """The part of App Store Connect that the script uses."""

    def __init__(self, folder):
        self.folder, self.n, self.log = folder, 0, []
        # As it is before the first upload: the app's own ID with App Groups on, and nothing else.
        self.bundles = {'b0': {'identifier': APP, 'caps': ['APP_GROUPS']},
                        'bx': {'identifier': APP + '.Widgets.Other', 'caps': []}}
        self.grouped, self.team = set(BUNDLES), TEAM
        self.certificates, self.profiles = {'mine': {}}, {'keep': {'name': 'Somebody else', 'certificate': 'mine', 'type': 'IOS_APP_STORE'}}
        self.uploads, self.received, self.busy, self.states, self.refuse = {}, {}, 0, ['PROCESSING', 'VALID'], []
        ssl('req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-subj', '/CN=Throwaway CA', '-days', '2',
            '-keyout', folder / 'ca.key', '-out', folder / 'ca.pem')

    def id(self, kind):
        self.n += 1
        return f'{kind}{self.n}'

    def bundle(self, id):
        b = self.bundles[id]
        return {'type': 'bundleIds', 'id': id, 'attributes': {'identifier': b['identifier']},
                'relationships': {'bundleIdCapabilities': {'data': [{'type': 'bundleIdCapabilities', 'id': f'{id}_{c}'} for c in b['caps']]}}}

    def answer(self, method, path, query, body):
        if any(f'{method} {path}'.startswith(r) for r in self.refuse):
            return 409, {'errors': [{'code': 'ENTITY_ERROR', 'detail': 'Not now'}]}
        if method == 'GET':
            if path == '/v1/bundleIds':
                rows = [i for i, b in self.bundles.items() if b['identifier'].startswith(query['filter[identifier]'])]
                return 200, {'data': [self.bundle(i) for i in rows], 'included': [
                    {'type': 'bundleIdCapabilities', 'id': f'{i}_{c}', 'attributes': {'capabilityType': c}}
                    for i in rows for c in self.bundles[i]['caps']]}
            if path == '/v1/apps':
                return 200, {'data': [{'id': 'other', 'attributes': {'bundleId': APP + 'X'}}, {'id': 'app', 'attributes': {'bundleId': APP}}]}
            if path == '/v1/profiles':
                return 200, {'data': [{'id': i, 'attributes': {'name': p['name']}, 'relationships': {'certificates': {
                    'data': [{'type': 'certificates', 'id': p['certificate']}]}}} for i, p in self.profiles.items() if p['type'] == query['filter[profileType]']]}
            if path == '/v1/apps/app/buildUploads':
                return 200, {'data': [{'attributes': {'state': u}} for u in self.uploads.values()]}
            if path == '/v1/builds':
                state = self.states.pop(0) if len(self.states) > 1 else self.states[0]
                return 200, {'data': [{'attributes': {'processingState': state}}] if state else []}
        if method == 'DELETE':
            _, _, kind, id = path.split('/')
            return (204, None) if getattr(self, kind).pop(id, None) is not None else (404, {})
        if method == 'PATCH':
            assert body['data']['attributes'] == {'uploaded': True}
            return 200, {'data': {}}
        kind, a, rel = body['data']['type'], body['data']['attributes'], body['data'].get('relationships', {})
        assert path == f'/v1/{kind}'
        if kind == 'bundleIds':
            id = self.id('b')
            self.bundles[id] = {'identifier': a['identifier'], 'caps': []}
            return 201, {'data': self.bundle(id)}
        if kind == 'bundleIdCapabilities':
            self.bundles[rel['bundleId']['data']['id']]['caps'].append(a['capabilityType'])
            return 201, {'data': {}}
        if kind == 'certificates':
            same = [c for c in self.certificates.values() if c.get('type', 'DISTRIBUTION') == a['certificateType']]
            if len(same) >= 3 or a['certificateType'] in self.refuse:
                return 409, {'errors': [{'code': 'ENTITY_ERROR', 'detail': 'You already have a current Distribution certificate'}]}
            (self.folder / 'csr').write_text(a['csrContent'])
            der = ssl('x509', '-req', '-in', self.folder / 'csr', '-CA', self.folder / 'ca.pem', '-CAkey', self.folder / 'ca.key',
                      '-CAcreateserial', '-days', '1', '-outform', 'DER')
            id = self.id('c')
            self.certificates[id] = {'type': a['certificateType']}
            return 201, {'data': {'id': id, 'attributes': {'certificateContent': base64.b64encode(der).decode(), 'displayName': 'Some Person'}}}
        if kind == 'profiles':
            identifier, id = self.bundles[rel['bundleId']['data']['id']]['identifier'], self.id('p')
            self.profiles[id] = {'name': a['name'], 'certificate': rel['certificates']['data'][0]['id'], 'type': a['profileType']}
            groups = [GROUP] if identifier in self.grouped else []
            plist = plistlib.dumps({'TeamIdentifier': [self.team], 'Entitlements': {'com.apple.security.application-groups': groups}})
            return 201, {'data': {'id': id, 'attributes': {'uuid': f'uuid-{id}', 'profileContent': base64.b64encode(b'\x30\x82' + plist + b'\0sig').decode()}}}
        if kind == 'buildUploads':
            assert rel['app']['data']['id'] == 'app'
            self.uploads['u'], self.platform = {'state': 'PROCESSING'}, a['platform']
            return 201, {'data': {'id': 'u'}}
        if kind == 'buildUploadFiles':
            self.uti = a['uti']
            size, half = a['fileSize'], a['fileSize'] // 2
            return 201, {'data': {'id': 'f', 'attributes': {'uploadOperations': [
                {'method': 'PUT', 'url': f'{self.url}/part/{o}', 'offset': o, 'length': n, 'requestHeaders': [{'name': 'X-Part', 'value': str(o)}]}
                for o, n in ((0, half), (half, size - half))]}}}
        raise AssertionError((method, path))


@pytest.fixture
def apple(tmp_path):
    state = Apple(tmp_path)

    class H(http.server.BaseHTTPRequestHandler):
        def log_message(self, *a): pass

        def do(self):
            url = urllib.parse.urlparse(self.path)
            data = self.rfile.read(int(self.headers.get('Content-Length') or 0))
            if url.path.startswith('/part/'):
                assert 'Authorization' not in self.headers
                state.busy -= 1
                if state.busy >= 0:
                    code, answer = 503, None
                else:
                    state.received[int(self.headers['X-Part'])] = data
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
           'GITHUB_RUN_ID': '77', 'TEAM': TEAM, 'KEY': KEY, 'ISSUER': ISSUER, 'P8': apple.p8, **env}
    r = subprocess.run([sys.executable, SCRIPT, *map(str, args)], env=env, capture_output=True, text=True)
    out = r.stdout + r.stderr
    assert 'Traceback' not in out, out
    for value in (KEY, ISSUER, TEAM, apple.p8.split('\n')[1]):
        assert value not in out, 'a secret was printed'
    assert 'Some Person' not in re.sub('::add-mask::.*', '', out)
    return r.returncode, out


def test_registers_only_what_is_missing(apple):
    code, out = run(apple, 'ids')
    assert code == 0 and out.count('Registered') == 3 and out.count('Turned on App Groups') == 3, out
    assert {b['identifier'] for b in apple.bundles.values()} == {*BUNDLES, APP + '.Widgets.Other'}
    code, out = run(apple, 'ids')
    assert code == 0 and 'Registered' not in out and 'Turned on' not in out, out


def test_prepare_and_clean(apple, tmp_path):
    asc = tmp_path / 'asc'
    code, out = run(apple, 'prepare', asc)
    assert code == 0 and 'APPLE_TEAM_ID' not in out, out
    options = plistlib.loads((asc / 'ExportOptions.plist').read_bytes())
    assert options['signingStyle'] == 'manual' and options['destination'] == 'export' and options['teamID'] == TEAM
    assert options['provisioningProfiles'] == {b: f'Gahshomar TestFlight 77-1 {b}' for b in BUNDLES}
    assert len(list((asc / 'profiles').glob('*.mobileprovision'))) == 4
    # The .p12 opens, and holds a certificate that belongs to its key.
    p12 = ['pkcs12', '-in', asc / 'signing.p12', '-passin', f'file:{asc}/p12-password']
    pub = ssl('x509', '-noout', '-pubkey', data=ssl(*p12, '-nokeys'))
    assert pub == ssl('pkey', '-pubout', data=ssl(*p12, '-nocerts', '-nodes'))
    assert all(p.stat().st_mode & 0o77 == 0 for p in asc.rglob('*') if p.is_file() and p.name != 'signing.csr' and p.suffix not in ('.pem',))
    code, out = run(apple, 'clean')
    assert code == 0, out
    assert list(apple.certificates) == ['mine'] and list(apple.profiles) == ['keep']
    assert run(apple, 'clean')[0] == 0


def test_tidies_up_after_a_run_that_was_cut_off(apple, tmp_path):
    assert run(apple, 'prepare', tmp_path / 'a')[0] == 0
    code, out = run(apple, 'prepare', tmp_path / 'b')
    assert code == 0 and 'Revoked 1 certificate' in out, out
    assert len(apple.certificates) == 2 and len(apple.profiles) == 5 and 'keep' in apple.profiles


def test_no_certificate_is_forgotten(apple, tmp_path):
    # The first profile is refused: nothing would lead to the certificate later, so it goes at once.
    apple.refuse = ['POST /v1/profiles']
    code, out = run(apple, 'prepare', tmp_path / 'a')
    assert code == 1 and 'Not now' in out and list(apple.certificates) == ['mine'], out
    # The certificate cannot be revoked now: its profiles stay, so the next run finds it.
    apple.refuse = ['DELETE /v1/certificates']
    assert run(apple, 'prepare', tmp_path / 'b')[0] == 0
    assert run(apple, 'clean')[0] == 1 and len(apple.profiles) == 5
    apple.refuse = []
    assert run(apple, 'clean')[0] == 0
    assert list(apple.certificates) == ['mine'] and list(apple.profiles) == ['keep']


def test_says_what_is_missing_at_apple(apple, tmp_path):
    apple.grouped = {APP}
    code, out = run(apple, 'prepare', tmp_path / 'a')
    assert code == 1 and f'not connected to: {", ".join(BUNDLES[1:])}.' in out, out
    assert run(apple, 'clean')[0] == 0 and list(apple.certificates) == ['mine']
    apple.certificates.update(x={}, y={})
    code, out = run(apple, 'prepare', tmp_path / 'b')
    assert code == 1 and 'already have a current Distribution certificate' in out, out


def test_uses_the_team_of_the_key(apple, tmp_path):
    apple.team = 'REALTEAM99'
    code, out = run(apple, 'prepare', tmp_path / 'a')
    assert code == 0 and 'APPLE_TEAM_ID is not the team' in out, out
    assert plistlib.loads((tmp_path / 'a/ExportOptions.plist').read_bytes())['teamID'] == 'REALTEAM99'


def test_upload_sends_the_whole_file(apple, tmp_path):
    ipa = tmp_path / 'Gahshomar.ipa'
    ipa.write_bytes(os.urandom(100_001))
    apple.busy = 1  # one part has to be sent twice
    code, out = run(apple, 'upload', ipa, '6.0.0', '12')
    assert code == 0 and b''.join(apple.received[o] for o in sorted(apple.received)) == ipa.read_bytes(), out
    assert apple.log[-1] == 'PATCH /v1/buildUploadFiles/f'
    assert (apple.platform, apple.uti) == ('IOS', 'com.apple.ipa')


def test_waits_for_the_build(apple):
    apple.uploads['u'] = {'state': 'COMPLETE'}
    apple.states = ['', 'PROCESSING', 'VALID']
    code, out = run(apple, 'arrived', '12')
    assert code == 0 and 'TestFlight has the build' in out, out
    apple.uploads['u'] = {'state': 'FAILED', 'errors': [{'code': '90046', 'description': 'Invalid entitlements'}]}
    apple.states = ['']
    code, out = run(apple, 'arrived', '12')
    assert code == 1 and '90046 Invalid entitlements' in out, out


def test_mac_has_its_own_profiles_and_an_installer_certificate(apple, tmp_path):
    phone, mac = tmp_path / 'phone', tmp_path / 'mac'
    assert run(apple, 'prepare', phone)[0] == 0
    code, out = run(apple, '--mac', 'prepare', mac)
    assert code == 0 and 'Made two certificates' in out and 'Revoked' not in out, out
    assert sorted(c.get('type', '') for c in apple.certificates.values()) == ['', 'DISTRIBUTION', 'DISTRIBUTION', 'MAC_INSTALLER_DISTRIBUTION']
    options = plistlib.loads((mac / 'ExportOptions.plist').read_bytes())
    installer = next(i for i, c in apple.certificates.items() if c.get('type') == 'MAC_INSTALLER_DISTRIBUTION')
    assert options['provisioningProfiles'] == {b: f'Gahshomar TestFlight 77-1 {b} {installer}' for b in BUNDLES[:2]}
    assert options['installerSigningCertificate'] == hashlib.sha1((mac / 'installer.cer').read_bytes()).hexdigest().upper()
    assert 'installerSigningCertificate' not in plistlib.loads((phone / 'ExportOptions.plist').read_bytes())
    assert not (phone / 'installer.p12').exists()
    assert len(list((mac / 'profiles').glob('*.provisionprofile'))) == 2
    for name in ('signing', 'installer'):
        p12 = ['pkcs12', '-in', mac / f'{name}.p12', '-passin', f'file:{mac}/p12-password']
        assert ssl('x509', '-noout', '-pubkey', data=ssl(*p12, '-nokeys')) == ssl('pkey', '-pubout', data=ssl(*p12, '-nocerts', '-nodes'))
    # Tidying up after one app leaves the other's upload alone.
    assert run(apple, '--mac', 'clean')[0] == 0
    assert len(apple.certificates) == 2 and len(apple.profiles) == 5
    assert run(apple, 'clean')[0] == 0
    assert list(apple.certificates) == ['mine'] and list(apple.profiles) == ['keep']


def test_mac_forgets_no_certificate(apple, tmp_path):
    for refused in ('MAC_INSTALLER_DISTRIBUTION', 'POST /v1/profiles'):
        apple.refuse = [refused]
        assert run(apple, '--mac', 'prepare', tmp_path / 'a')[0] == 1
        assert list(apple.certificates) == ['mine']


def test_mac_upload_is_a_package(apple, tmp_path):
    pkg = tmp_path / 'Gahshomar.pkg'
    pkg.write_bytes(os.urandom(1001))
    code, out = run(apple, '--mac', 'upload', pkg, '6.0.0', '3')
    assert code == 0 and (apple.platform, apple.uti) == ('MAC_OS', 'com.apple.pkg'), out
    apple.states = ['VALID']
    assert run(apple, '--mac', 'arrived', '3')[0] == 0
