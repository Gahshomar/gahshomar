"""ios/scripts/asc-key.py: what it says about good and bad App Store Connect keys, with a stand-in
for Apple's API that checks the token's signature. The keys here are made for each run."""
import base64, http.server, json, os, pathlib, subprocess, sys, threading
import pytest

SCRIPT = pathlib.Path(__file__).parent.parent / 'ios/scripts/asc-key.py'
KEY, ISSUER, TEAM = 'ABCDE12345', '12345678-90ab-cdef-1234-567890abcdef', 'TEAM123456'


def new_key():
    pem = subprocess.run(['openssl', 'ecparam', '-name', 'prime256v1', '-genkey', '-noout'], capture_output=True, check=True).stdout
    return subprocess.run(['openssl', 'pkcs8', '-topk8', '-nocrypt'], input=pem, capture_output=True, check=True).stdout.decode()


def der(sig):
    def n(b):
        b = b.lstrip(b'\0') or b'\0'
        b = b'\0' + b if b[0] > 127 else b
        return b'\2' + bytes([len(b)]) + b
    body = n(sig[:32]) + n(sig[32:])
    return b'0' + bytes([len(body)]) + body


@pytest.fixture
def apple(tmp_path):
    """Apple's API for one key: `state` says what kind of key it is and what it may do."""
    state = {'key': new_key(), 'individual': False, 'admin': True, 'app': True, 'agreement': False}
    pub = tmp_path / 'pub.pem'
    pub.write_bytes(subprocess.run(['openssl', 'pkey', '-pubout'], input=state['key'].encode(), capture_output=True, check=True).stdout)

    class H(http.server.BaseHTTPRequestHandler):
        def log_message(self, *a): pass

        def valid(self):
            head, claims, sig = self.headers['Authorization'].split()[1].split('.')
            d = lambda t: base64.urlsafe_b64decode(t + '=' * (-len(t) % 4))
            (tmp_path / 'sig').write_bytes(der(d(sig)))
            ok = subprocess.run(['openssl', 'dgst', '-sha256', '-verify', pub, '-signature', tmp_path / 'sig'],
                                input=f'{head}.{claims}'.encode(), capture_output=True).returncode == 0
            c = json.loads(d(claims))
            who = c.get('sub') == 'user' and 'iss' not in c if state['individual'] else c.get('iss') == ISSUER
            return ok and who and json.loads(d(head))['kid'] == KEY and c['aud'] == 'appstoreconnect-v1'

        def do_GET(self):
            code, body = 200, {'data': [{'id': '1'}] if state['app'] else []}
            if not self.valid(): code, body = 401, {'errors': [{'code': 'NOT_AUTHORIZED'}]}
            elif state['agreement']: code, body = 403, {'errors': [{'code': 'FORBIDDEN.REQUIRED_AGREEMENTS_MISSING_OR_EXPIRED'}]}
            elif self.path.startswith('/v1/users') and not state['admin']: code, body = 403, {'errors': [{'code': 'FORBIDDEN_ERROR'}]}
            self.send_response(code); self.end_headers(); self.wfile.write(json.dumps(body).encode())

    server = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    state['url'] = f'http://127.0.0.1:{server.server_port}'
    yield state
    server.shutdown()


def run(apple, *args, **secrets):
    env = {'PATH': os.environ['PATH'], 'ASC_API': apple['url'], 'no_proxy': '*',
           'TEAM': TEAM, 'KEY': KEY, 'ISSUER': ISSUER, 'P8': apple['key'], **secrets}
    r = subprocess.run([sys.executable, SCRIPT, *(args or ['check'])], env=env, capture_output=True, text=True)
    out = r.stdout + r.stderr
    for value in (env['KEY'], env['ISSUER'], env['TEAM'], *env['P8'].split('\n')[1:3]):
        assert len(value) < 8 or value not in out, 'a secret was printed'
    return r.returncode, out


def test_good_key(apple):
    code, out = run(apple)
    assert code == 0 and 'app record exists' in out and 'Admin role: yes' in out, out


def test_pasting_faults_are_put_right(apple, tmp_path):
    lines = apple['key'].strip().split('\n')
    for p8 in (' '.join(lines), ''.join(lines[1:-1]), '\\n'.join(lines), '\r\n'.join(lines) + '\r\n\r\n'):
        code, out = run(apple, P8=p8, KEY=f' {KEY}\n', ISSUER=f'{ISSUER} ', TEAM=f'"{TEAM}"')
        assert code == 0, out
        assert run(apple, 'write', str(tmp_path / 'k'), P8=p8, KEY=f'{KEY}\n')[0] == 0
        assert (tmp_path / 'k/AuthKey.p8').read_text().strip() == apple['key'].strip()
        assert (tmp_path / 'k/key-id').read_text() == KEY


def test_says_what_is_wrong(apple):
    for secrets, words in (
            ({'KEY': 'ABCDE12346'}, 'does not accept the key'),
            ({'ISSUER': ISSUER.replace('1', '2')}, 'does not accept the key'),
            ({'P8': new_key()}, 'does not accept the key'),
            ({'P8': apple['key'][:120]}, 'not a whole private key'),
            ({'KEY': ISSUER}, 'holds an Issuer ID'),
            ({'ISSUER': KEY}, 'does not look like an Issuer ID'),
            ({'TEAM': 'My Team'}, 'APPLE_TEAM_ID')):
        code, out = run(apple, **secrets)
        assert code == 1 and words in out, out


def test_says_what_the_key_may_not_do(apple):
    for change, words in (({'individual': True}, 'individual key'), ({'admin': False}, 'Admin role'),
                          ({'app': False}, 'no app record'), ({'agreement': True}, 'agreement')):
        before = dict(apple)
        apple.update(change)
        code, out = run(apple)
        assert code == 1 and words in out, out
        apple.update(before)
