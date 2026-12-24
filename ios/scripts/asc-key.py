#!/usr/bin/env python3
"""Checks the App Store Connect API key of ios-release.yml with Apple, before anything is built.

Reads the four repository secrets from the environment (TEAM, KEY, ISSUER, P8), puts right what
pasting often breaks (spaces and line ends around a value, the key on one line or without its BEGIN
and END lines) and asks Apple's API whether it accepts the key. Says what is wrong in words, and
never prints a secret.

Usage: asc-key.py check            exit 0: Apple accepts the key; 1: it does not, or it can't upload
       asc-key.py write <folder>   writes AuthKey.p8, key-id, issuer-id and team-id for xcodebuild
"""
import base64, http.client, json, os, re, subprocess, sys, tempfile, time
import urllib.error, urllib.parse, urllib.request

API = os.environ.get('ASC_API', 'https://api.appstoreconnect.apple.com')
BUNDLE = 'org.gahshomar.Gahshomar'
NAMES = {'TEAM': 'APPLE_TEAM_ID', 'KEY': 'ASC_KEY_ID', 'ISSUER': 'ASC_ISSUER_ID', 'P8': 'ASC_KEY_P8'}


class Problem(Exception):
    pass


def clean_p8(text):
    """The key as OpenSSL and Xcode read it: BEGIN line, 64 characters a line, END line."""
    text = text.strip().strip('"\'').replace('\\r', '').replace('\\n', '\n')
    body = re.sub(r'-----(BEGIN|END)[^-]*-----', '', text)
    body = re.sub(r'\s+', '', body)
    lines = [body[i:i + 64] for i in range(0, len(body), 64)]
    return '\n'.join(['-----BEGIN PRIVATE KEY-----', *lines, '-----END PRIVATE KEY-----', ''])


def secrets(env):
    s = {k: env.get(k, '').strip().strip('"\'').strip() for k in ('TEAM', 'KEY', 'ISSUER')}
    s['P8'] = clean_p8(env.get('P8', ''))
    return s


def openssl(args, data=None):
    return subprocess.run(['openssl', *args], input=data, capture_output=True)


def check_shape(s, key_file):
    """What can be seen without asking Apple. Lists every problem at once."""
    uuid = r'[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}'
    bad = []
    if not re.fullmatch(r'[A-Z0-9]{10}', s['TEAM']):
        bad.append('APPLE_TEAM_ID is not 10 capital letters and digits.')
    if re.fullmatch(uuid, s['KEY']):
        bad.append('ASC_KEY_ID holds an Issuer ID. It should be the Key ID in the row of the key.')
    elif not re.fullmatch(r'[A-Z0-9]{8,12}', s['KEY']):
        bad.append('ASC_KEY_ID does not look like a Key ID (about 10 capital letters and digits).')
    elif s['KEY'] == s['TEAM']:
        bad.append('ASC_KEY_ID and APPLE_TEAM_ID are the same. One of them is wrong.')
    if not re.fullmatch(uuid, s['ISSUER']):
        bad.append('ASC_ISSUER_ID does not look like an Issuer ID (36 characters in five groups with dashes, above the list of keys).')
    r = openssl(['pkey', '-in', key_file, '-noout', '-text'])
    if r.returncode != 0:
        bad.append('ASC_KEY_P8 is not a whole private key. It should be the full text of the AuthKey_….p8 file, from BEGIN to END.')
    elif b'prime256v1' not in r.stdout and b'P-256' not in r.stdout:
        bad.append('ASC_KEY_P8 is a private key, but not of the kind that App Store Connect gives.')
    if bad:
        raise Problem('\n'.join(bad))


def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b'=')


def raw_signature(der):
    """OpenSSL's DER signature as the 64 bytes a JSON Web Token wants."""
    def number(at):
        size = der[at + 1]
        return der[at + 2:at + 2 + size].lstrip(b'\0').rjust(32, b'\0'), at + 2 + size
    r, at = number(2)
    return r + number(at)[0]


def token(s, key_file, individual=False):
    now = int(time.time())
    claims = {'iat': now - 30, 'exp': now + 600, 'aud': 'appstoreconnect-v1'}
    claims.update({'sub': 'user'} if individual else {'iss': s['ISSUER']})
    head = {'alg': 'ES256', 'kid': s['KEY'], 'typ': 'JWT'}
    text = b'.'.join(b64(json.dumps(p).encode()) for p in (head, claims))
    r = openssl(['dgst', '-sha256', '-sign', key_file], text)
    if r.returncode != 0:
        raise Problem('ASC_KEY_P8 cannot sign.')
    return (text + b'.' + b64(raw_signature(r.stdout))).decode()


def ask(path, bearer, method='GET', body=None):
    """(HTTP status, Apple's error code, answer)"""
    req = urllib.request.Request(API + path, method=method, headers={'Authorization': 'Bearer ' + bearer})
    if body is not None:
        req.data = json.dumps(body).encode()
        req.add_header('Content-Type', 'application/json')
    for wait in (3, 10, None):
        # A request that makes something is sent once: Apple may have made it without saying so.
        again = wait and method in ('GET', 'DELETE')
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                text = r.read()
                return r.status, '', json.loads(text) if text else {}
        except urllib.error.HTTPError as e:
            if again and (e.code >= 500 or e.code == 429):
                time.sleep(wait)
                continue
            try:
                answer = json.load(e)
                code = answer['errors'][0].get('code', '')
            except Exception:
                answer, code = {}, ''
            return e.code, re.sub(r'[^A-Z_.]', '', code), answer
        except (OSError, ValueError, http.client.HTTPException):
            if not again:
                raise Problem('Apple did not answer. Run this again later.')
            time.sleep(wait)


def check(s, key_file):
    check_shape(s, key_file)
    print('The four secrets have the right form.')
    bearer = token(s, key_file)
    status, code, apps = ask('/v1/apps?' + urllib.parse.urlencode({'filter[bundleId]': BUNDLE, 'limit': 1}), bearer)
    print(f'Apple answers {status} {code}'.rstrip())
    if status == 401:
        if ask('/v1/apps?limit=1', token(s, key_file, individual=True))[0] == 200:
            raise Problem('This is an individual key. Uploads need a team key: App Store Connect > Users and Access > Integrations > App Store Connect API > Team Keys.')
        raise Problem('Apple does not accept the key. Either ASC_KEY_ID or ASC_ISSUER_ID does not belong to the .p8 file in ASC_KEY_P8, or the key was revoked.')
    if 'AGREEMENT' in code:
        raise Problem('An agreement with Apple is waiting. The account holder has to accept it on developer.apple.com/account or in App Store Connect > Business.')
    if status >= 500 or status == 429:
        raise Problem('Apple is busy. Run this again later.')
    if status != 200:
        raise Problem('Apple knows the key but refuses this request. The key may need the Admin role.')
    if not apps.get('data'):
        raise Problem(f'Apple accepts the key, but has no app record with the bundle ID {BUNDLE}, or this key may not see it.')
    print('Apple accepts the key, and the app record exists.')
    status, code, _ = ask('/v1/users?limit=1', bearer)
    if status == 403:
        raise Problem('The key does not have the Admin role, which Xcode needs to make the signing certificate.')
    print(f'Admin role: {"yes" if status == 200 else f"not known (Apple answers {status} {code})"}')


def main(args):
    if args[:1] not in (['check'], ['write']) or len(args) != (1 if args[0] == 'check' else 2):
        sys.exit(__doc__)
    s = secrets(os.environ)
    if args[0] == 'write':
        os.makedirs(args[1], mode=0o700, exist_ok=True)
        for name, value in (('AuthKey.p8', s['P8']), ('key-id', s['KEY']), ('issuer-id', s['ISSUER']), ('team-id', s['TEAM'])):
            with open(os.open(os.path.join(args[1], name), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), 'w') as f:
                f.write(value)
        return 0
    with tempfile.TemporaryDirectory() as d:
        key_file = os.path.join(d, 'key.p8')
        with open(os.open(key_file, os.O_WRONLY | os.O_CREAT, 0o600), 'w') as f:
            f.write(s['P8'])
        try:
            check(s, key_file)
        except Problem as p:
            for line in str(p).splitlines():
                print(f'::error::{line}')
            return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
