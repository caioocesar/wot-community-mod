import io
import struct
import tempfile
import unittest
from pathlib import Path

from tests.pkgbuilder import PackageBuilder
from wotaudit.upkg import (Package, PackageError, encode_compact_index, is_package,
                           read_compact_index)

SCRIPT = "class Widget extends Object;\nfunction Spin() {}\n"


def build_sample() -> bytes:
    b = PackageBuilder()
    core = b.add_import("Core", "Package", 0, "Core")
    obj = b.add_import("Core", "Class", core, "Object")
    textbuffer = b.add_import("Core", "Class", core, "TextBuffer")
    function = b.add_import("Core", "Class", core, "Function")
    int_prop = b.add_import("Core", "Class", core, "IntProperty")
    level_info_cls = b.add_import("Engine", "Class", 0, "LevelInfo")
    widget = b.add_export("Widget", class_ref=0, super_ref=obj)
    text_data = b.none() + struct.pack("<ii", 0, 0) + b.fstring(SCRIPT)
    b.add_export("ScriptText", class_ref=textbuffer, outer=widget, data=text_data)
    b.add_export("Spin", class_ref=function, outer=widget)
    b.add_export("Speed", class_ref=int_prop, outer=widget)
    props = (b.prop("Title", 13, b.fstring("Test Level"))
             + b.prop("MaxPlayers", 2, struct.pack("<i", 4))
             + b.prop("Gravity", 4, struct.pack("<f", -950.0))
             + b.prop("bFogZone", 3, b"", bool_value=True)
             + b.prop("Slot", 2, struct.pack("<i", 7), array_index=2)
             + b.prop("Friend", 5, encode_compact_index(widget))
             + b.prop("Location", 10, struct.pack("<3f", 1.0, 2.0, 3.0), struct_name="Vector")
             + b.none())
    b.add_export("LevelInfo0", class_ref=level_info_cls, data=props)
    b.add_export("None")  # empty export slot, as found in the real Angreal.u
    return b.build()


class CompactIndexTest(unittest.TestCase):
    def test_roundtrip(self):
        for v in [0, 1, 63, 64, 127, 128, 8191, 8192, 1 << 20, (1 << 30) - 1, -1, -64, -100000]:
            self.assertEqual(read_compact_index(io.BytesIO(encode_compact_index(v))), v, v)

    def test_single_byte_forms(self):
        self.assertEqual(encode_compact_index(5), b"\x05")
        self.assertEqual(encode_compact_index(-5), b"\x85")

    def test_truncated(self):
        with self.assertRaises(PackageError):
            read_compact_index(io.BytesIO(b"\x40"))


class PackageTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "Sample.u"
        self.path.write_bytes(build_sample())
        self.pkg = Package(self.path)

    def tearDown(self):
        self.tmp.cleanup()

    def test_header(self):
        s = self.pkg.summary()
        self.assertEqual((s["file_version"], s["licensee_version"]), (68, 0))
        self.assertEqual(s["exports"], 6)
        self.assertEqual(s["null_exports"], 1)
        self.assertEqual(s["imports"], 6)
        self.assertEqual(s["generations"], 1)

    def test_classes_and_paths(self):
        self.assertEqual(self.pkg.classes(), [{"name": "Widget", "super": "Core.Object"}])
        self.assertEqual(self.pkg.imported_packages(), ["Core"])

    def test_members(self):
        m = self.pkg.members("Widget")
        self.assertEqual(m["functions"], ["Spin"])
        self.assertEqual(m["properties"], ["Speed"])
        self.assertEqual(self.pkg.members("Missing"), {"functions": [], "states": [], "properties": []})

    def test_text_buffer(self):
        exp = next(e for e in self.pkg.exports if e.name == "ScriptText")
        self.assertEqual(self.pkg.read_text_buffer(exp), SCRIPT)

    def test_properties(self):
        exp = next(e for e in self.pkg.exports if e.name == "LevelInfo0")
        props, _ = self.pkg.read_properties(exp)
        self.assertEqual(props["Title"], "Test Level")
        self.assertEqual(props["MaxPlayers"], 4)
        self.assertEqual(props["Gravity"], -950.0)
        self.assertIs(props["bFogZone"], True)
        self.assertEqual(props["Slot[2]"], 7)
        self.assertEqual(props["Friend"], "Widget")
        self.assertEqual(props["Location"], [1.0, 2.0, 3.0])

    def test_class_counts(self):
        counts = self.pkg.export_class_counts()
        self.assertEqual(counts["Class"], 1)
        self.assertEqual(counts["LevelInfo"], 1)

    def test_rejects_non_package(self):
        bad = Path(self.tmp.name) / "bad.u"
        bad.write_bytes(b"not a package at all")
        self.assertFalse(is_package(bad))
        with self.assertRaises(PackageError):
            Package(bad)
        self.assertTrue(is_package(self.path))

    def test_older_file_versions(self):
        # Real installs mix v61 (null-terminated names), v63 and v68 packages.
        for version in (61, 63):
            b = PackageBuilder(file_version=version)
            sound = b.add_import("Engine", "Class", 0, "Sound")
            b.add_export("Footstep", class_ref=sound, data=b.none())
            path = Path(self.tmp.name) / f"Old{version}.uax"
            path.write_bytes(b.build())
            pkg = Package(path)
            self.assertEqual(pkg.summary()["file_version"], version)
            self.assertIsNone(pkg.summary()["guid"])
            self.assertEqual(pkg.export_class_counts(), {"Sound": 1})
            self.assertEqual(pkg.names[-1], "Footstep")

    def test_file_is_not_modified(self):
        before = (self.path.read_bytes(), self.path.stat().st_mtime_ns)
        Package(self.path).classes()
        self.assertEqual(before, (self.path.read_bytes(), self.path.stat().st_mtime_ns))


if __name__ == "__main__":
    unittest.main()
