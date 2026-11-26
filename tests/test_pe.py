import struct
import tempfile
import unittest
from pathlib import Path

from wotaudit.pe import NotPE, inspect, missing_imports


def build_pe(imports: dict[str, list[str]], exports: list[str], dll_name: str = "Test.dll") -> bytes:
    """Tiny PE32 with one section holding an import table and an export table (test fixture)."""
    sect_rva, sect_raw = 0x1000, 0x200
    body = bytearray()

    def put(b: bytes) -> int:
        off = len(body)
        body.extend(b)
        return sect_rva + off

    def cstr(s: str) -> int:
        return put(s.encode() + b"\x00")

    # exports
    export_names = [cstr(n) for n in exports]
    names_arr = put(b"".join(struct.pack("<I", r) for r in export_names)) if exports else 0
    dllname_rva = cstr(dll_name)
    export_dir = put(struct.pack("<IIHHIIIIIII", 0, 0, 0, 0, dllname_rva, 1, len(exports), len(exports),
                                 0, names_arr, 0))
    # imports
    descs = []
    for dll, funcs in imports.items():
        hints = [put(b"\x00\x00" + f.encode() + b"\x00") for f in funcs]
        thunks = put(b"".join(struct.pack("<I", h) for h in hints) + b"\x00" * 4)
        descs.append((thunks, cstr(dll)))
    import_dir = put(b"".join(struct.pack("<IIIII", t, 0, 0, n, t) for t, n in descs) + b"\x00" * 20)

    pe_off = 0x40
    coff = struct.pack("<HHIIIHH", 0x14C, 1, 946684800, 0, 0, 224, 0x2102)
    opt = bytearray(224)
    struct.pack_into("<H", opt, 0, 0x10B)
    struct.pack_into("<I", opt, 92, 16)  # NumberOfRvaAndSizes
    struct.pack_into("<II", opt, 96, export_dir, 40)
    struct.pack_into("<II", opt, 104, import_dir, 20 * (len(descs) + 1))
    section = b".data\x00\x00\x00" + struct.pack("<IIII", len(body), sect_rva, len(body), sect_raw) + b"\x00" * 16
    head = bytearray(b"MZ" + b"\x00" * 0x3A + struct.pack("<I", pe_off))
    head += b"PE\x00\x00" + coff + bytes(opt) + section
    head += b"\x00" * (sect_raw - len(head))
    return bytes(head) + bytes(body)


class PETest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)

    def tearDown(self):
        self.tmp.cleanup()

    def write(self, name: str, data: bytes) -> Path:
        p = self.dir / name
        p.write_bytes(data)
        return p

    def test_imports_exports_and_risk(self):
        p = self.write("r.dll", build_pe({"Engine.dll": ["?Draw@@X", "?Gone@@Y"], "KERNEL32.dll": ["CreateRemoteThread"]},
                                         ["Render"], "r.dll"))
        info = inspect(p)
        self.assertEqual(info.machine, "x86")
        self.assertTrue(info.is_dll)
        self.assertEqual(info.exports, ["Render"])
        self.assertEqual(info.imports["Engine.dll"], ["?Draw@@X", "?Gone@@Y"])
        self.assertEqual(info.risk_flags(), {"process-injection": ["CreateRemoteThread"]})
        self.assertFalse(info.has_signature_blob)

    def test_missing_imports_against_provider(self):
        renderer = inspect(self.write("r.dll", build_pe({"Engine.dll": ["?Draw@@X", "?Gone@@Y"]}, [])))
        engine = inspect(self.write("Engine.dll", build_pe({}, ["?Draw@@X"], "Engine.dll")))
        self.assertEqual(missing_imports(renderer, {"engine.dll": engine}), {"Engine.dll": ["?Gone@@Y"]})

    def test_not_pe(self):
        with self.assertRaises(NotPE):
            inspect(self.write("x.txt", b"hello"))


if __name__ == "__main__":
    unittest.main()
