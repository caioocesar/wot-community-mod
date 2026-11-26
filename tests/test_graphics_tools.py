import struct
import tempfile
import unittest
from pathlib import Path

from wotaudit import abi
from wotlab import glshots, mipclass, retex
from wotlab.workcopy import IniFile


class MipClassTest(unittest.TestCase):
    def test_dominant_mip_by_hue_under_lighting(self):
        from PIL import Image

        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "shot.png"
            img = Image.new("RGB", (40, 40), (0, 0, 0))
            for x in range(40):
                for y in range(30):
                    img.putpixel((x, y), (0, 90, 0))  # mip1 green, darkened by a lightmap
                for y in range(30, 40):
                    img.putpixel((x, y), (200, 200, 0))  # mip3 yellow
            img.save(p)
            res = mipclass.classify(p, step=1)
        self.assertEqual(res["dominant_mip"], 1)
        self.assertGreater(res["fractions"][1], res["fractions"][3])
        self.assertNotIn(0, res["fractions"])


class RetexTest(unittest.TestCase):
    def test_metrics_zero_for_identical_and_palettize_keeps_look(self):
        from PIL import Image

        img = Image.new("RGB", (32, 32))
        for x in range(32):
            for y in range(32):
                img.putpixel((x, y), (x * 8, y * 8, 128))
        self.assertEqual(retex.delta_e(img, img)["mean"], 0.0)
        p8, used = retex.palettize(img)
        self.assertLessEqual(used, 256)
        self.assertLess(retex.delta_e(img, p8)["mean"], 4.0)  # 1024 colours -> 256
        ident = retex.identity(img, p8)
        self.assertLess(ident["mean_lab_shift"], 1.0)
        big = retex.upscale_candidate(img, 2)
        self.assertEqual(big.size, (64, 64))


class GlShotsTest(unittest.TestCase):
    def test_capture_matched_to_game_tick(self):
        with tempfile.TemporaryDirectory() as tmp:
            for name in ("x-ShotGL0001-214524900.png", "x-ShotGL0002-214525715.png", "x-ShotGL0003-214526500.png"):
                (Path(tmp) / name).write_bytes(b"")
            markers = ["ScriptLog: WOTMOD-F: perf t=3 wall=45:25.300 frames=120"]
            got = glshots.capture_for_tick(Path(tmp), markers, 3)
            self.assertEqual(got.name, "x-ShotGL0002-214525715.png")
            self.assertIsNone(glshots.capture_for_tick(Path(tmp), markers, 9))


class IniNewFileTest(unittest.TestCase):
    def test_creates_missing_file_with_crlf(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "wotgl32.ini"
            ini = IniFile(p)
            ini.set("wotgl32", "FPSLimit", "120")
            ini.save()
            raw = p.read_bytes().decode("latin-1")
            self.assertIn("[wotgl32]\r\nFPSLimit=120", raw)


def _pe_with_vtable() -> bytes:
    """Tiny PE32: .text with two functions (one exported, one an import thunk), .rdata with a
    2-slot vftable export, an export directory and an import table for Core.dll!Base."""
    base, text_rva, rdata_rva = 0x10000000, 0x1000, 0x2000
    text = bytearray(0x200)
    text[0:1] = b"\xc3"  # Derived::Draw at 0x1000
    text[0x10:0x16] = b"\xff\x25" + struct.pack("<I", base + rdata_rva + 0x100)  # jmp [IAT]
    rdata = bytearray(0x400)
    struct.pack_into("<II", rdata, 0, base + text_rva + 0x10, base + text_rva)  # vftable slots
    # import: descriptor at 0x180, IAT at 0x100, hint/name at 0x140, dll name at 0x160
    struct.pack_into("<I", rdata, 0x100, rdata_rva + 0x140)
    rdata[0x142:0x14E] = b"?Base@@QAEXZ\0"[:12]
    rdata[0x160:0x169] = b"Core.dll\0"
    struct.pack_into("<IIIII", rdata, 0x180, rdata_rva + 0x100, 0, 0, rdata_rva + 0x160, rdata_rva + 0x100)
    # export directory at 0x200: 2 functions, names at 0x240.., name strings at 0x260..
    names = [b"??_7Derived@@6B@\0", b"?Draw@Derived@@UAEXXZ\0"]
    struct.pack_into("<IIIIIIIIII", rdata, 0x200, 0, 0, 0, 0, 1, 2, 2,
                     rdata_rva + 0x230, rdata_rva + 0x240, rdata_rva + 0x250)
    struct.pack_into("<II", rdata, 0x230, rdata_rva, text_rva)  # function RVAs
    off = 0x260
    ptrs = []
    for n in names:
        rdata[off:off + len(n)] = n
        ptrs.append(rdata_rva + off)
        off += len(n)
    struct.pack_into("<II", rdata, 0x240, *ptrs)
    struct.pack_into("<HH", rdata, 0x250, 0, 1)
    # headers
    hdr = bytearray(0x200)
    hdr[0:2] = b"MZ"
    struct.pack_into("<I", hdr, 0x3C, 0x80)
    hdr[0x80:0x84] = b"PE\0\0"
    struct.pack_into("<HHIIIHH", hdr, 0x84, 0x14C, 2, 0, 0, 0, 0xE0, 0x2102)
    opt = 0x98
    struct.pack_into("<H", hdr, opt, 0x10B)
    struct.pack_into("<I", hdr, opt + 28, base)
    struct.pack_into("<II", hdr, opt + 96, rdata_rva + 0x200, 0x100)  # export dir
    struct.pack_into("<II", hdr, opt + 104, rdata_rva + 0x180, 0x28)  # import dir
    sec = opt + 0xE0
    hdr[sec:sec + 8] = b".text\0\0\0"
    struct.pack_into("<IIII", hdr, sec + 8, 0x200, text_rva, 0x200, 0x200)
    hdr[sec + 40:sec + 48] = b".rdata\0\0"
    struct.pack_into("<IIII", hdr, sec + 48, 0x400, rdata_rva, 0x400, 0x400)
    return bytes(hdr) + bytes(text) + bytes(rdata)


class AbiTest(unittest.TestCase):
    def test_vtable_slots_resolve_exports_and_import_thunks(self):
        with tempfile.TemporaryDirectory() as tmp:
            p = Path(tmp) / "t.dll"
            p.write_bytes(_pe_with_vtable())
            img = abi.load(p)
            self.assertIn("??_7Derived@@6B@", img.exports)
            slots = abi.vtable(img, "??_7Derived@@6B@")
        self.assertEqual(slots, ["Core.dll!?Base@@QAEXZ", "?Draw@Derived@@UAEXXZ"])


if __name__ == "__main__":
    unittest.main()
