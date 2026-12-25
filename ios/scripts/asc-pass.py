#!/usr/bin/env python3
"""Prints a short-lived App Store Connect token, locked with asc-pass.pub.pem.

Only whoever holds the private half of that key can open it, so the log shows nothing usable. The
API key never leaves the runner. The token dies within 20 minutes, Apple's longest allowed life.
"""
import base64, importlib.util, json, os, pathlib, subprocess, sys, tempfile, time

here = pathlib.Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('asc_key', here / 'asc-key.py')
asc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(asc)

s = asc.secrets(os.environ)
now = int(time.time())
head = {'alg': 'ES256', 'kid': s['KEY'], 'typ': 'JWT'}
claims = {'iss': s['ISSUER'], 'iat': now - 20, 'exp': now + 1170, 'aud': 'appstoreconnect-v1'}
text = b'.'.join(asc.b64(json.dumps(p, separators=(',', ':')).encode()) for p in (head, claims))
with tempfile.TemporaryDirectory() as d:
    key = os.path.join(d, 'key.p8')
    with open(os.open(key, os.O_WRONLY | os.O_CREAT, 0o600), 'w') as f:
        f.write(s['P8'])
    signed = asc.openssl(['dgst', '-sha256', '-sign', key], text)
if signed.returncode:
    sys.exit('The key cannot sign.')
token = text + b'.' + asc.b64(asc.raw_signature(signed.stdout))
locked = subprocess.run(['openssl', 'pkeyutl', '-encrypt', '-pubin', '-inkey', here / 'asc-pass.pub.pem',
                         '-pkeyopt', 'rsa_padding_mode:oaep', '-pkeyopt', 'rsa_oaep_md:sha256'],
                        input=token, capture_output=True)
if locked.returncode:
    sys.exit('The token could not be locked.')
print('LOCKED ' + base64.b64encode(locked.stdout).decode())
