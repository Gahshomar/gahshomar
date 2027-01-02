#!/usr/bin/env python3
"""Fails when a program needs Microsoft's Visual C++ runtime and does not bring it (rule windows-needs-no-runtime).

    python windows/scripts/needs_no_runtime.py FILE...

FILE is a .msix, .msixbundle or .msixupload (looked into, also one inside the other), or a .dll or .exe by itself.
A clean Windows has no VCRUNTIME140.dll; GitHub's runners and most developers' PCs do, so no test there shows it.
Reads the import tables, also the one for DLLs loaded later. Only the standard library: it runs on the Windows runner.
"""
import io
import pathlib
import re
import struct
import sys
import zipfile

RUNTIME = re.compile(r'(vcruntime|msvcp|vccorlib|concrt|vcomp|vcamp)140\w*\.dll')
PACKAGES, PROGRAMS = ('.msix', '.msixbundle', '.msixupload'), ('.dll', '.exe')


def imports(data):
    """The DLLs a PE file names in its import table and its delay-load import table, in small letters."""
    if data[:2] != b'MZ':
        raise ValueError('not a Windows program')
    pe = struct.unpack_from('<I', data, 0x3c)[0]
    if data[pe:pe + 4] != b'PE\0\0':
        raise ValueError('not a Windows program')
    sections, size = struct.unpack_from('<H', data, pe + 6)[0], struct.unpack_from('<H', data, pe + 20)[0]
    optional = pe + 24
    magic = struct.unpack_from('<H', data, optional)[0]
    if magic not in (0x10b, 0x20b):
        raise ValueError(f'unknown kind of Windows program {magic:#x}')
    directories = optional + (112 if magic == 0x20b else 96)
    count = struct.unpack_from('<I', data, directories - 4)[0]
    table = [struct.unpack_from('<IIII', data, optional + size + 40 * i + 8) for i in range(sections)]

    def at(rva):
        for virtual_size, start, raw_size, raw in table:
            if start <= rva < start + max(virtual_size, raw_size) and rva - start < raw_size:
                return raw + rva - start
        raise ValueError(f'address {rva:#x} is in no section')

    found = set()
    # Number of the directory, size of an entry, where the name's address is in it.
    for number, step, name in ((1, 20, 12), (13, 32, 4)):
        rva = struct.unpack_from('<I', data, directories + 8 * number)[0] if number < count else 0
        entry = at(rva) if rva else None
        while entry is not None and (where := struct.unpack_from('<I', data, entry + name)[0]):
            start = at(where)
            found.add(data[start:data.index(b'\0', start)].decode('ascii').lower())
            entry += step
    return found


def missing(name, data):
    """(programs looked at, ['file needs x.dll', ...]) for one file, or for all in a package."""
    if name.lower().endswith(PROGRAMS):
        return 1, [f'{name} needs {d}' for d in sorted(imports(data)) if RUNTIME.fullmatch(d)]
    if not name.lower().endswith(PACKAGES):
        raise ValueError(f'{name}: neither a package nor a program')
    looked, bad = 0, []
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        names = z.namelist()
        inside = {n.lower() for n in names}
        for n in names:
            if n.lower().endswith(PACKAGES):
                more, said = missing(n, z.read(n))
                looked, bad = looked + more, bad + [f'{name}: {s}' for s in said]
            elif n.lower().endswith(PROGRAMS):
                looked += 1
                # Windows looks beside the program that started, which is at the top, and beside the DLL.
                folder = n.lower().rpartition('/')[0]
                bad += [f'{name}: {n} needs {d}' for d in sorted(imports(z.read(n)))
                        if RUNTIME.fullmatch(d) and not {d, f'{folder}/{d}'} & inside]
    return looked, bad


def main(files):
    if not files:
        print(__doc__)
        return 2
    failed = False
    for f in files:
        looked, bad = missing(pathlib.Path(f).name, pathlib.Path(f).read_bytes())
        for b in bad:
            print(f'::error title=Visual C++ runtime::{b}, which is not in a clean Windows and not beside it')
        if not looked:
            print(f'::error title=Visual C++ runtime::{f}: no program in it, so nothing was checked')
        failed = failed or bool(bad) or not looked
        print(f'{f}: {looked} programs looked at, {len(bad)} without the Visual C++ runtime they need')
    return int(failed)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
