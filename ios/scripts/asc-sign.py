#!/usr/bin/env python3
"""Signs and uploads the iPhone app for TestFlight through Apple's App Store Connect API.

Xcode can do all this itself ("automatic signing"), but its own sign-in refuses an API key that the
API accepts ("exportArchive Authentication failed", December 2026; others report the same). So the
certificate and the profiles are made here and Xcode only signs with them.

Reads the same secrets as asc-key.py and never prints them. Nothing is kept: `clean` revokes the
certificate and deletes the profiles after each upload. Builds already uploaded are not affected.

Usage: asc-sign.py ids                        registers the bundle IDs that are missing
       asc-sign.py prepare <folder>           makes a certificate, a profile for each bundle and
                                              ExportOptions.plist, for testflight-export.sh
       asc-sign.py upload <ipa> <version> <build>
       asc-sign.py arrived <build>            waits until TestFlight has the build
       asc-sign.py clean <folder>
"""
import base64, importlib.util, json, os, pathlib, plistlib, secrets, sys, tempfile, time
import urllib.request

spec = importlib.util.spec_from_file_location('asc_key', pathlib.Path(__file__).with_name('asc-key.py'))
asc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(asc)
Problem = asc.Problem

GROUP = 'group.org.gahshomar.Gahshomar'
BUNDLES = {asc.BUNDLE: 'Gahshomar',
           asc.BUNDLE + '.Widgets': 'Gahshomar Widgets',
           asc.BUNDLE + '.watchkitapp': 'Gahshomar Watch',
           asc.BUNDLE + '.watchkitapp.Complications': 'Gahshomar Watch Complications'}
# Names what this script makes, so that a run that was cut off can be tidied up by the next one.
OURS = 'Gahshomar TestFlight '
WAIT = float(os.environ.get('ASC_WAIT', 60))


def write(path, data):
    with open(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), 'wb') as f:
        f.write(data if isinstance(data, bytes) else data.encode())


def openssl(*args):
    r = asc.openssl(args)
    if r.returncode != 0:
        raise Problem(f'openssl {args[0]} failed: {r.stderr.decode()[-300:]}')


class Api:
    def __init__(self, s, folder):
        self.s, self.key_file, self.since = s, os.path.join(folder, 'key.p8'), 0
        write(self.key_file, s['P8'])

    def call(self, method, path, body=None, ok=(200, 201, 204)):
        if time.time() - self.since > 300:  # a token lasts 10 minutes
            self.bearer, self.since = asc.token(self.s, self.key_file), time.time()
        status, code, answer = asc.ask(path, self.bearer, method, body)
        if status not in ok:
            detail = '; '.join(e.get('detail', '') for e in answer.get('errors', []))
            raise Problem(f'{method} {path.split("?")[0]}: Apple answers {status} {code} {detail}'.rstrip())
        return answer

    def make(self, kind, attributes, **related):
        """Relationships are given as name=(type, id), or a list of those."""
        def ref(r):
            return [ref(x) for x in r] if isinstance(r, list) else {'type': r[0], 'id': r[1]}
        data = {'type': kind, 'attributes': attributes}
        if related:
            data['relationships'] = {name: {'data': ref(r)} for name, r in related.items()}
        return self.call('POST', f'/v1/{kind}', {'data': data})['data']


def ids(api):
    """Each bundle's ID at Apple; registers the missing ones and turns on App Groups."""
    result = {}
    for identifier, name in BUNDLES.items():
        # The filter also finds longer identifiers.
        found = api.call('GET', f'/v1/bundleIds?filter[identifier]={identifier}&include=bundleIdCapabilities&limit=200')
        row = next((r for r in found['data'] if r['attributes']['identifier'] == identifier), None)
        if not row:
            row = api.make('bundleIds', {'identifier': identifier, 'name': name, 'platform': 'IOS'})
            print(f'Registered {identifier}')
        kinds = {c['id']: c['attributes'].get('capabilityType') for c in found.get('included', [])}
        have = row.get('relationships', {}).get('bundleIdCapabilities', {}).get('data') or []
        if 'APP_GROUPS' not in [kinds.get(c['id']) for c in have]:
            api.make('bundleIdCapabilities', {'capabilityType': 'APP_GROUPS'}, bundleId=('bundleIds', row['id']))
            print(f'Turned on App Groups for {identifier}')
        result[identifier] = row['id']
    print('All four bundle IDs are registered.')
    return result


def leftovers(api):
    """Deletes what an earlier run made and could not clean up."""
    old = api.call('GET', '/v1/profiles?filter[profileType]=IOS_APP_STORE&include=certificates&limit=200')
    certificates = set()
    for p in old['data']:
        if p['attributes']['name'].startswith(OURS):
            certificates.update(c['id'] for c in p.get('relationships', {}).get('certificates', {}).get('data') or [])
            api.call('DELETE', f'/v1/profiles/{p["id"]}', ok=(200, 204, 404))
    for c in certificates:
        api.call('DELETE', f'/v1/certificates/{c}', ok=(200, 204, 404))
    if certificates:
        print('Removed what an earlier upload left behind.')


def profile_plist(content):
    """The property list inside a (signed) provisioning profile."""
    end = b'</plist>'
    return plistlib.loads(content[content.index(b'<?xml'):content.index(end) + len(end)])


def prepare(api, folder):
    state = {'profiles': []}

    def save():
        write(f'{folder}/made.json', json.dumps(state))

    bundle_ids = ids(api)
    leftovers(api)
    openssl('req', '-new', '-newkey', 'rsa:2048', '-nodes', '-subj', '/CN=Gahshomar TestFlight',
            '-keyout', f'{folder}/signing.key', '-out', f'{folder}/signing.csr')
    csr = pathlib.Path(folder, 'signing.csr').read_text()
    certificate = api.make('certificates', {'certificateType': 'DISTRIBUTION', 'csrContent': csr})
    state['certificate'] = certificate['id']
    save()
    # GitHub then hides the account holder's name, which is in the certificate's, from the public log.
    owner = certificate['attributes'].get('displayName') or ''
    if len(owner) > 3 and os.environ.get('GITHUB_ACTIONS'):
        print(f'::add-mask::{owner}')
    write(f'{folder}/signing.cer', base64.b64decode(certificate['attributes']['certificateContent']))
    openssl('x509', '-inform', 'DER', '-in', f'{folder}/signing.cer', '-out', f'{folder}/signing.pem')
    write(f'{folder}/p12-password', secrets.token_hex(16))
    # 3DES and SHA-1 because macOS cannot read the newer kinds; the file lives only in this job.
    openssl('pkcs12', '-export', '-inkey', f'{folder}/signing.key', '-in', f'{folder}/signing.pem',
            '-out', f'{folder}/signing.p12', '-passout', f'file:{folder}/p12-password',
            '-keypbe', 'PBE-SHA1-3DES', '-certpbe', 'PBE-SHA1-3DES', '-macalg', 'sha1')
    print('Made a certificate for this upload.')

    run = f'{os.environ.get("GITHUB_RUN_ID", int(time.time()))}-{os.environ.get("GITHUB_RUN_ATTEMPT", 1)}'
    names, ungrouped, team = {}, [], None
    os.makedirs(f'{folder}/profiles', exist_ok=True)
    for identifier, bundle_id in bundle_ids.items():
        name = f'{OURS}{run} {identifier}'
        profile = api.make('profiles', {'name': name, 'profileType': 'IOS_APP_STORE'},
                           bundleId=('bundleIds', bundle_id), certificates=[('certificates', certificate['id'])])
        state['profiles'].append(profile['id'])
        save()
        content = base64.b64decode(profile['attributes']['profileContent'])
        write(f'{folder}/profiles/{profile["attributes"]["uuid"]}.mobileprovision', content)
        plist = profile_plist(content)
        names[identifier], team = name, plist['TeamIdentifier'][0]
        if GROUP not in plist['Entitlements'].get('com.apple.security.application-groups', []):
            ungrouped.append(identifier)
    if team != api.s['TEAM']:
        print('::warning::APPLE_TEAM_ID is not the team that the key belongs to. This upload uses the right one.')
    if ungrouped:
        raise Problem(f'The App Group {GROUP} is not connected to: {", ".join(ungrouped)}. Apple allows that only on its '
                      'website: developer.apple.com/account/resources/identifiers. Register the group there (App Groups), '
                      'then open each of these App IDs, press Configure beside App Groups, choose the group and save.')
    write(f'{folder}/ExportOptions.plist', plistlib.dumps({
        'method': 'app-store-connect', 'destination': 'export', 'signingStyle': 'manual',
        'signingCertificate': 'Apple Distribution', 'teamID': team, 'provisioningProfiles': names,
        'manageAppVersionAndBuildNumber': False, 'uploadSymbols': True}))
    print('Made the four profiles; each one has the App Group.')


def clean(api, folder):
    path = pathlib.Path(folder, 'made.json')
    if not path.exists():
        return
    state = json.loads(path.read_text())
    problems = []
    for p in [f'/v1/profiles/{p}' for p in state['profiles']] + [f'/v1/certificates/{state["certificate"]}']:
        try:
            api.call('DELETE', p, ok=(200, 204, 404))
        except Problem as e:
            problems.append(str(e))
    if problems:
        raise Problem('\n'.join(problems))
    print('Revoked the certificate and deleted the profiles.')


def send(operation, part):
    """One part of the file, to the address Apple gave for it."""
    req = urllib.request.Request(operation['url'], data=part, method=operation['method'],
                                 headers={h['name']: h['value'] for h in operation.get('requestHeaders') or []})
    for wait in (3, 10, 30, None):
        try:
            with urllib.request.urlopen(req, timeout=300):
                return
        except OSError as e:
            if not wait:
                raise Problem(f'A part of the file could not be sent ({getattr(e, "code", type(e).__name__)}).')
            time.sleep(wait)


def app_id(api):
    apps = api.call('GET', f'/v1/apps?filter[bundleId]={asc.BUNDLE}&limit=200')['data']
    found = next((a['id'] for a in apps if a['attributes']['bundleId'] == asc.BUNDLE), None)
    if not found:
        raise Problem(f'App Store Connect has no app record with the bundle ID {asc.BUNDLE}.')
    return found


def upload(api, ipa, version, build):
    size = os.path.getsize(ipa)
    new = api.make('buildUploads', {'cfBundleShortVersionString': version, 'cfBundleVersion': build, 'platform': 'IOS'},
                   app=('apps', app_id(api)))
    file = api.make('buildUploadFiles', {'assetType': 'ASSET', 'fileName': os.path.basename(ipa), 'fileSize': size,
                                         'uti': 'com.apple.ipa'}, buildUpload=('buildUploads', new['id']))
    operations = file['attributes']['uploadOperations']
    if sum(o['length'] for o in operations) != size:
        raise Problem('Apple did not ask for the whole file.')
    with open(ipa, 'rb') as f:
        for o in operations:
            f.seek(o['offset'])
            send(o, f.read(o['length']))
    api.call('PATCH', f'/v1/buildUploadFiles/{file["id"]}',
             {'data': {'type': 'buildUploadFiles', 'id': file['id'], 'attributes': {'uploaded': True}}})
    print(f'Sent {version} ({build}) to App Store Connect: {size / 1e6:.1f} MB in {len(operations)} parts.')


def arrived(api, build):
    app, before = app_id(api), None
    for _ in range(45):
        uploads = api.call('GET', f'/v1/apps/{app}/buildUploads?filter[cfBundleVersion]={build}&filter[platform]=IOS')['data']
        builds = api.call('GET', f'/v1/builds?filter[app]={app}&filter[version]={build}&filter[preReleaseVersion.platform]=IOS')['data']
        states = [u['attributes'].get('state') or {} for u in uploads]
        now = [s.get('state', '') for s in states], [b['attributes']['processingState'] for b in builds]
        if now != before:
            print(f'Upload: {", ".join(now[0]) or "none yet"}. Build: {", ".join(now[1]) or "none yet"}.', flush=True)
            before = now
            for s in states:
                for level in ('errors', 'warnings', 'infos'):
                    for d in s.get(level) or []:
                        print(f'{level[:-1]}: {d.get("code", "")} {d.get("description", "")}', flush=True)
        if 'VALID' in now[1]:
            print('TestFlight has the build.')
            return
        # An upload that failed does not matter once a later try of the same build is on its way.
        if {'FAILED', 'INVALID'} & set(now[1]) or (now[0] and set(now[0]) == {'FAILED'}):
            raise Problem('Apple did not accept the build; the reason is above, or in the email Apple sent.')
        time.sleep(WAIT)
    raise Problem('Apple is still working on the build. Run this job again later.')


def main(args):
    commands = {'ids': (ids, 0), 'prepare': (prepare, 1), 'clean': (clean, 1), 'upload': (upload, 3), 'arrived': (arrived, 1)}
    if not args or args[0] not in commands or len(args) - 1 != commands[args[0]][1]:
        sys.exit(__doc__)
    if args[0] == 'prepare':
        os.makedirs(args[1], mode=0o700, exist_ok=True)
    with tempfile.TemporaryDirectory() as d:
        try:
            commands[args[0]][0](Api(asc.secrets(os.environ), d), *args[1:])
        except Problem as p:
            for line in str(p).splitlines():
                print(f'::error::{line}')
            return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
