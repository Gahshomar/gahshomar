"""Makes an older version of a package from its own files, to test the update from it (Windows):

    python windows/scripts/older_package.py new.msix <older version> out.msix certificate.pfx password
"""
import glob
import pathlib
import re
import subprocess
import sys
import tempfile
import urllib.parse
import zipfile

new, version, out, pfx, password = sys.argv[1:]
KITS = r"C:\Program Files (x86)\Windows Kits\10\bin\10.*\x64"
# makeappx writes these itself.
MADE = {"AppxBlockMap.xml", "AppxSignature.p7x", "[Content_Types].xml", "AppxMetadata/CodeIntegrity.cat"}


def tool(name: str) -> str:
    return max(glob.glob(rf"{KITS}\{name}"), key=lambda p: [int(n) for n in re.findall(r"\d+", p.split("\\bin\\")[1].split("\\")[0])])


with tempfile.TemporaryDirectory() as tmp:
    root = pathlib.Path(tmp)
    with zipfile.ZipFile(new) as z:
        for entry in z.namelist():
            name = urllib.parse.unquote(entry)
            if name in MADE or name.endswith("/"):
                continue
            file = root / name
            file.parent.mkdir(parents=True, exist_ok=True)
            data = z.read(entry)
            if name == "AppxManifest.xml":
                text, n = re.subn(r'(<Identity\b[^>]*\bVersion=")[^"]*(")', rf"\g<1>{version}\g<2>", data.decode("utf-8"), count=1)
                assert n == 1, "Identity Version not found"
                data = text.encode("utf-8")
            file.write_bytes(data)
    subprocess.run([tool("makeappx.exe"), "pack", "/o", "/d", str(root), "/p", out], check=True, stdout=subprocess.DEVNULL)
subprocess.run([tool("signtool.exe"), "sign", "/q", "/fd", "SHA256", "/f", pfx, "/p", password, out], check=True)
print(f"{out}: version {version}")
