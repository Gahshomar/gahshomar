"""windows/scripts/needs_no_runtime.py (rule windows-needs-no-runtime), with small made-up programs and packages."""
import importlib.util
import io
import pathlib
import struct
import zipfile

import pytest

spec = importlib.util.spec_from_file_location(
    'needs_no_runtime', pathlib.Path(__file__).parent.parent / 'windows/scripts/needs_no_runtime.py')
runtime = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runtime)


def program(*dlls, later=(), bits=64):
    """A PE file with nothing but one section that holds its import tables."""
    start, raw = 0x1000, 0x200
    names = b''.join(d.encode() + b'\0' for d in (*dlls, *later))
    tables = 20 * (len(dlls) + 1) + 32 * (len(later) + 1)
    where, now, after, at = {}, b'', b'', start + tables
    for d in (*dlls, *later):
        where[d] = at
        at += len(d) + 1
    for d in dlls:
        now += struct.pack('<5I', 0, 0, 0, where[d], 0)
    for d in later:
        after += struct.pack('<8I', 1, where[d], *[0] * 6)
    section = now + bytes(20) + after + bytes(32) + names
    fixed = {64: 112, 32: 96}[bits]
    optional = bytearray(fixed + 16 * 8)
    struct.pack_into('<H', optional, 0, 0x20b if bits == 64 else 0x10b)
    struct.pack_into('<I', optional, fixed - 4, 16)
    if dlls:
        struct.pack_into('<II', optional, fixed + 8, start, len(now) + 20)
    if later:
        struct.pack_into('<II', optional, fixed + 8 * 13, start + len(now) + 20, len(after) + 32)
    head = b'MZ' + bytes(0x3a) + struct.pack('<I', 0x40)
    coff = b'PE\0\0' + struct.pack('<HHIIIHH', 0x8664, 1, 0, 0, 0, len(optional), 0)
    row = b'.rdata\0\0' + struct.pack('<IIII', len(section), start, len(section), raw) + bytes(16)
    return (head + coff + bytes(optional) + row).ljust(raw, b'\0') + section


def package(**files):
    out = io.BytesIO()
    with zipfile.ZipFile(out, 'w') as z:
        for name, data in files.items():
            z.writestr(name.replace('__', '/').replace('_dll', '.dll').replace('_exe', '.exe').replace('_msix', '.msix'), data)
    return out.getvalue()


@pytest.mark.parametrize('bits', [64, 32])
def test_reads_both_import_tables(bits):
    assert runtime.imports(program('KERNEL32.dll', 'VCRUNTIME140.dll', later=['MSVCP140.dll'], bits=bits)) \
        == {'kernel32.dll', 'vcruntime140.dll', 'msvcp140.dll'}
    assert runtime.imports(program(bits=bits)) == set()


def test_a_program_by_itself():
    assert runtime.missing('gahshomar.exe', program('KERNEL32.dll', 'bcryptprimitives.dll')) == (1, [])
    for dll in ('VCRUNTIME140.dll', 'vcruntime140_1.dll', 'MSVCP140.dll', 'msvcp140_atomic_wait.dll'):
        assert runtime.missing('gahshomar.exe', program('KERNEL32.dll', dll)) == (1, [f'gahshomar.exe needs {dll.lower()}'])
    assert runtime.missing('gahshomar.exe', program(later=['VCRUNTIME140.dll']))[1] == ['gahshomar.exe needs vcruntime140.dll']


def test_a_package_must_bring_what_it_needs():
    needs, free = program('VCRUNTIME140.dll'), program('KERNEL32.dll')
    assert runtime.missing('a.msix', package(ffi_dll=needs, App_exe=free)) == (2, ['a.msix: ffi.dll needs vcruntime140.dll'])
    assert runtime.missing('a.msix', package(ffi_dll=needs, VCRUNTIME140_dll=free)) == (2, [])
    assert runtime.missing('a.msix', package(sub__ffi_dll=needs, sub__vcruntime140_dll=free)) == (2, [])
    # Where Windows does not look.
    assert runtime.missing('a.msix', package(ffi_dll=needs, other__vcruntime140_dll=free))[1] == ['a.msix: ffi.dll needs vcruntime140.dll']


def test_looks_into_a_bundle_inside_an_upload():
    bundle = package(x64_msix=package(ok_exe=program('KERNEL32.dll')), ARM64_msix=package(ffi_dll=program('VCRUNTIME140.dll')))
    upload = io.BytesIO()
    with zipfile.ZipFile(upload, 'w') as z:
        z.writestr('a.msixbundle', bundle)
    assert runtime.missing('a.msixupload', upload.getvalue()) == (2, ['a.msixupload: a.msixbundle: ARM64.msix: ffi.dll needs vcruntime140.dll'])


def test_exit_code(tmp_path, capsys):
    good, bad, empty = tmp_path / 'good.dll', tmp_path / 'bad.dll', tmp_path / 'empty.msix'
    good.write_bytes(program('KERNEL32.dll'))
    bad.write_bytes(program('VCRUNTIME140.dll'))
    empty.write_bytes(package(readme=b''))
    assert runtime.main([str(good)]) == 0
    assert runtime.main([str(good), str(bad)]) == 1
    assert '::error title=Visual C++ runtime::bad.dll needs vcruntime140.dll' in capsys.readouterr().out
    # Nothing looked at is no pass.
    assert runtime.main([str(empty)]) == 1
    assert runtime.main([]) == 2
    with pytest.raises(ValueError):
        runtime.missing('broken.dll', b'no program')
