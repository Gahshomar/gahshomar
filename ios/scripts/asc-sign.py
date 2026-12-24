#!/usr/bin/env python3
"""Signs and uploads the iPhone app, or with --mac the Mac app, for TestFlight through Apple's App Store Connect API.

Xcode can do all this itself ("automatic signing"), but its own sign-in refuses an API key that the
API accepts ("exportArchive Authentication failed", December 2026; others report the same). So the
certificate and the profiles are made here and Xcode only signs with them.

Reads the same secrets as asc-key.py and never prints them. Nothing is kept: `clean` revokes the
certificate and deletes the profiles once Apple is done with the build. It finds the certificate
through the profiles, whose names start with "Gahshomar TestFlight", so it works from any machine
and after a run that was cut off. The one thing it cannot find is a certificate from a run that
died in the second between making it and making the first profile; that one stays until somebody
revokes it on developer.apple.com, and Apple says so when there are too many.

The Mac app shares the iPhone app's record and bundle IDs, but has profiles of its own and goes up as
a .pkg, which takes a second certificate. No profile holds that one, so the names of the Mac's
profiles end with its ID. The two apps' uploads never touch each other's certificates.

Usage: asc-sign.py [--mac] <command>
       asc-sign.py ids                        registers the bundle IDs that are missing
       asc-sign.py prepare <folder>           makes a certificate, a profile for each bundle and
                                              ExportOptions.plist, for testflight-export.sh
       asc-sign.py upload <ipa or pkg> <version> <build>
       asc-sign.py arrived <build>            waits until TestFlight has the build
       asc-sign.py clean
"""
import base64, hashlib, importlib.util, os, pathlib, plistlib, secrets, sys, tempfile, time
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
PROFILE, PLATFORM, UTI = 'IOS_APP_STORE', 'IOS', 'com.apple.ipa'
MAC = '--mac' in sys.argv[1:2]
if MAC:
    BUNDLES = {i: BUNDLES[i] for i in (asc.BUNDLE, asc.BUNDLE + '.Widgets')}
    PROFILE, PLATFORM, UTI = 'MAC_APP_STORE', 'MAC_OS', 'com.apple.pkg'
# How `clean` knows the profiles that this script made.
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
    print(f'All {len(BUNDLES)} bundle IDs are registered.')
    return result


def clean(api):
    """Revokes every certificate that this script made and deletes its profiles."""
    found = api.call('GET', f'/v1/profiles?filter[profileType]={PROFILE}&include=certificates&limit=200')
    ours = [p for p in found['data'] if p['attributes']['name'].startswith(OURS)]
    certificates = {c['id'] for p in ours for c in p.get('relationships', {}).get('certificates', {}).get('data') or []}
    if MAC:
        certificates |= {p['attributes']['name'].split()[-1] for p in ours}
    # Certificates first: if one cannot be revoked, its profiles stay and lead the next run to it.
    for path in [f'/v1/certificates/{c}' for c in sorted(certificates)] + [f'/v1/profiles/{p["id"]}' for p in ours]:
        api.call('DELETE', path, ok=(200, 204, 404))
    if ours:
        print(f'Revoked {len(certificates)} certificate(s) and deleted {len(ours)} profiles made for an upload.')


def profile_plist(content):
    """The property list inside a (signed) provisioning profile."""
    end = b'</plist>'
    return plistlib.loads(content[content.index(b'<?xml'):content.index(end) + len(end)])


def request(api, folder, name, kind):
    """A new certificate; its key is in <folder>/<name>.key."""
    openssl('req', '-new', '-newkey', 'rsa:2048', '-nodes', '-subj', '/CN=Gahshomar TestFlight',
            '-keyout', f'{folder}/{name}.key', '-out', f'{folder}/{name}.csr')
    csr = pathlib.Path(folder, f'{name}.csr').read_text()
    return api.make('certificates', {'certificateType': kind, 'csrContent': csr})


def save(folder, name, certificate):
    """The certificate and its key as <folder>/<name>.p12, for a Mac's keychain."""
    # GitHub then hides the account holder's name, which is in the certificate's, from the public log.
    owner = certificate['attributes'].get('displayName') or ''
    if len(owner) > 3 and os.environ.get('GITHUB_ACTIONS'):
        print(f'::add-mask::{owner}')
    write(f'{folder}/{name}.cer', base64.b64decode(certificate['attributes']['certificateContent']))
    openssl('x509', '-inform', 'DER', '-in', f'{folder}/{name}.cer', '-out', f'{folder}/{name}.pem')
    # 3DES and SHA-1 because macOS cannot read the newer kinds; the file lives only in this job.
    openssl('pkcs12', '-export', '-inkey', f'{folder}/{name}.key', '-in', f'{folder}/{name}.pem',
            '-out', f'{folder}/{name}.p12', '-passout', f'file:{folder}/p12-password',
            '-keypbe', 'PBE-SHA1-3DES', '-certpbe', 'PBE-SHA1-3DES', '-macalg', 'sha1')


def prepare(api, folder):
    bundle_ids = ids(api)
    clean(api)  # after a run that was cut off
    run = f'{os.environ.get("GITHUB_RUN_ID", int(time.time()))}-{os.environ.get("GITHUB_RUN_ATTEMPT", 1)}'
    made, names, profiles = {}, {}, {}
    try:
        made['signing'] = certificate = request(api, folder, 'signing', 'DISTRIBUTION')
        if MAC:
            made['installer'] = request(api, folder, 'installer', 'MAC_INSTALLER_DISTRIBUTION')
        for identifier, bundle_id in bundle_ids.items():
            names[identifier] = f'{OURS}{run} {identifier}' + (f' {made["installer"]["id"]}' if MAC else '')
            profiles[identifier] = api.make(
                'profiles', {'name': names[identifier], 'profileType': PROFILE},
                bundleId=('bundleIds', bundle_id), certificates=[('certificates', certificate['id'])])['attributes']
    finally:
        if not profiles:  # `clean` could not find them
            left = []
            for c in made.values():
                try:
                    api.call('DELETE', f'/v1/certificates/{c["id"]}')
                except Problem as p:
                    left.append(str(p))
            if left:
                raise Problem('\n'.join(left))
    write(f'{folder}/p12-password', secrets.token_hex(16))
    for name, c in made.items():
        save(folder, name, c)
    print('Made a certificate for this upload.' if len(made) == 1 else 'Made two certificates for this upload.')

    ungrouped, team = [], None
    os.makedirs(f'{folder}/profiles', exist_ok=True)
    for identifier, profile in profiles.items():
        content = base64.b64decode(profile['profileContent'])
        write(f'{folder}/profiles/{profile["uuid"]}.{"provisionprofile" if MAC else "mobileprovision"}', content)
        plist = profile_plist(content)
        team = plist['TeamIdentifier'][0]
        if GROUP not in plist['Entitlements'].get('com.apple.security.application-groups', []):
            ungrouped.append(identifier)
    if team != api.s['TEAM']:
        print('::warning::APPLE_TEAM_ID is not the team that the key belongs to. This upload uses the right one.')
    if ungrouped:
        raise Problem(f'The App Group {GROUP} is not connected to: {", ".join(ungrouped)}. Apple allows that only on its '
                      'website: developer.apple.com/account/resources/identifiers. Register the group there (App Groups), '
                      'then open each of these App IDs, press Configure beside App Groups, choose the group and save.')
    options = {
        'method': 'app-store-connect', 'destination': 'export', 'signingStyle': 'manual',
        'signingCertificate': 'Apple Distribution', 'teamID': team, 'provisioningProfiles': names,
        'manageAppVersionAndBuildNumber': False, 'uploadSymbols': True}
    if MAC:
        der = pathlib.Path(folder, 'installer.cer').read_bytes()
        options['installerSigningCertificate'] = hashlib.sha1(der).hexdigest().upper()
    write(f'{folder}/ExportOptions.plist', plistlib.dumps(options))
    print(f'Made {len(profiles)} profiles; each one has the App Group.')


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


def upload(api, path, version, build):
    size = os.path.getsize(path)
    new = api.make('buildUploads', {'cfBundleShortVersionString': version, 'cfBundleVersion': build, 'platform': PLATFORM},
                   app=('apps', app_id(api)))
    file = api.make('buildUploadFiles', {'assetType': 'ASSET', 'fileName': os.path.basename(path), 'fileSize': size,
                                         'uti': UTI}, buildUpload=('buildUploads', new['id']))
    operations = file['attributes']['uploadOperations']
    if sum(o['length'] for o in operations) != size:
        raise Problem('Apple did not ask for the whole file.')
    with open(path, 'rb') as f:
        for o in operations:
            f.seek(o['offset'])
            send(o, f.read(o['length']))
    api.call('PATCH', f'/v1/buildUploadFiles/{file["id"]}',
             {'data': {'type': 'buildUploadFiles', 'id': file['id'], 'attributes': {'uploaded': True}}})
    print(f'Sent {version} ({build}) to App Store Connect: {size / 1e6:.1f} MB in {len(operations)} parts.')


def arrived(api, build):
    app, before = app_id(api), None
    for _ in range(45):
        uploads = api.call('GET', f'/v1/apps/{app}/buildUploads?filter[cfBundleVersion]={build}&filter[platform]={PLATFORM}')['data']
        builds = api.call('GET', f'/v1/builds?filter[app]={app}&filter[version]={build}&filter[preReleaseVersion.platform]={PLATFORM}')['data']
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
    commands = {'ids': (ids, 0), 'prepare': (prepare, 1), 'clean': (clean, 0), 'upload': (upload, 3), 'arrived': (arrived, 1)}
    args = args[1:] if MAC else args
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
