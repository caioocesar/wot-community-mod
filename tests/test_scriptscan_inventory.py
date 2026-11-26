import json
import struct
import tempfile
import unittest
from pathlib import Path

from tests.pkgbuilder import PackageBuilder
from wotaudit import cli
from wotaudit.inventory import UnsafeOutputPath, categorize, ensure_safe_output, inventory, pe_info
from wotaudit.scriptscan import scan_package, scan_text

# Original test script written for this repository (not game code).
SAMPLE = """
// comment mentioning function Fake() and reliable if ( x ) y;
class TestWeave extends Projectile
    config(TestGame);

var() config float BurstRadius, BurstDelay;
var travel int Charges[4];
var string Label;

replication
{
    reliable if ( Role == ROLE_Authority && bNetOwner )
        Charges, ClientNotify;
    unreliable if ( Role < ROLE_Authority )
        ServerCast;
}

simulated function PostBeginPlay() { Spawn(class'Light'); }
exec function Cast() {}
native(255) final function int Native();
function bool ServerCast(int Power) { if (Level.NetMode != NM_Client) return true; }
function ClientNotify() {}
auto state Flying
{
}
state() Exploding
{
}
"""


class ScanTextTest(unittest.TestCase):
    def setUp(self):
        self.meta = scan_text(SAMPLE)

    def test_class_header(self):
        self.assertEqual((self.meta["class"], self.meta["super"]), ("TestWeave", "Projectile"))
        self.assertIn("config", self.meta["class_modifiers"])

    def test_functions(self):
        funcs = {f["name"]: f for f in self.meta["functions"]}
        self.assertNotIn("Fake", funcs)  # comments are stripped
        self.assertEqual(funcs["PostBeginPlay"]["modifiers"], ["simulated"])
        self.assertEqual(funcs["Cast"]["modifiers"], ["exec"])
        self.assertEqual(funcs["Native"]["modifiers"], ["final", "native"])
        self.assertEqual(funcs["ServerCast"]["returns"], "bool")
        self.assertEqual(funcs["ServerCast"]["params"], "int Power")
        self.assertEqual(funcs["Cast"]["params"], "")

    def test_states(self):
        self.assertEqual([s["name"] for s in self.meta["states"]], ["Flying", "Exploding"])
        self.assertEqual(self.meta["states"][0]["modifiers"], ["auto"])

    def test_vars(self):
        v = {x["name"]: x for x in self.meta["vars"]}
        self.assertEqual(set(v), {"BurstRadius", "BurstDelay", "Charges", "Label"})
        self.assertIn("config", v["BurstRadius"]["modifiers"])
        self.assertTrue(v["BurstRadius"]["editable"])
        self.assertEqual(v["Charges"]["modifiers"], ["travel"])

    def test_replication_keeps_operators(self):
        r = self.meta["replication"]
        self.assertEqual(len(r), 2)
        self.assertEqual(r[0]["condition"], "Role == ROLE_Authority && bNetOwner")
        self.assertEqual(r[0]["members"], ["Charges", "ClientNotify"])
        self.assertEqual((r[1]["reliability"], r[1]["condition"]), ("unreliable", "Role < ROLE_Authority"))

    def test_counts(self):
        c = self.meta["counts"]
        self.assertEqual(c["spawn_calls"], 1)
        self.assertEqual(c["netmode_checks"], 1)
        self.assertEqual(c["role_checks"], 2)

    def test_defaults_redact_text(self):
        from wotaudit.scriptscan import defaults_from_text
        text = ('class W extends Info;\ndefaultproperties\n{\n    MaxCharges=25\n    Title="Some prose"\n'
                '    Damage(1)=12.5\n    ProjectileClass=Class\'Pkg.Proj\'\n}\n')
        self.assertEqual(defaults_from_text(text), {
            "MaxCharges": "25", "Title": '"<text>"', "Damage(1)": "12.5", "ProjectileClass": "Class'Pkg.Proj'"})
        self.assertEqual(defaults_from_text("class W extends Info;"), {})

    def test_malformed_statement_is_skipped(self):
        meta = scan_text("class A extends B; replication { reliable if (x) Foo(); } function Bar() {}")
        self.assertEqual(meta["replication"], [])


class FakeInstallMixin:
    def make_install(self) -> Path:
        self.tmp = tempfile.TemporaryDirectory()
        root = Path(self.tmp.name) / "Game"
        for d in ("System", "Maps", "Music", "Textures"):
            (root / d).mkdir(parents=True)
        b = PackageBuilder()
        level_info = b.add_import("Engine", "Class", 0, "LevelInfo")
        player_start = b.add_import("Engine", "Class", 0, "PlayerStart")
        props = b.prop("Title", 13, b.fstring("Fixture Arena")) + b.none()
        b.add_export("LevelInfo0", class_ref=level_info, data=props)
        b.add_export("PlayerStart0", class_ref=player_start, data=b.none())
        b.add_export("PlayerStart1", class_ref=player_start, data=b.none())
        (root / "Maps" / "Fixture.wot").write_bytes(b.build())
        s = PackageBuilder()
        textbuffer = s.add_import("Core", "Class", 0, "TextBuffer")
        cls = s.add_export("TestWeave", class_ref=0)
        s.add_export("ScriptText", class_ref=textbuffer, outer=cls,
                     data=s.none() + struct.pack("<ii", 0, 0) + s.fstring(SAMPLE))
        (root / "System" / "Fixture.u").write_bytes(s.build())
        (root / "System" / "Game.ini").write_text("[URL]\nPort=7777\n")
        (root / "Music" / "Song.mp3").write_bytes(b"\xff\xfb" + b"\x00" * 100)
        # Minimal PE: MZ header pointing at a PE signature with machine x86 and a timestamp.
        pe = bytearray(0x80)
        pe[0:2] = b"MZ"
        pe[0x3C:0x40] = struct.pack("<I", 0x40)
        pe[0x40:0x44] = b"PE\x00\x00"
        pe[0x44:0x4C] = struct.pack("<HHI", 0x14C, 1, 946684800)
        (root / "System" / "Fake.exe").write_bytes(bytes(pe))
        return root


class InventoryTest(FakeInstallMixin, unittest.TestCase):
    def setUp(self):
        self.root = self.make_install()

    def tearDown(self):
        self.tmp.cleanup()

    def test_inventory_metadata(self):
        data = inventory(self.root)
        files = {f["path"]: f for f in data["files"]}
        self.assertEqual(data["file_count"], 5)
        self.assertEqual(files["Maps/Fixture.wot"]["category"], "map")
        self.assertEqual(files["Maps/Fixture.wot"]["package"]["file_version"], 68)
        self.assertEqual(len(files["System/Game.ini"]["sha256"]), 64)
        self.assertNotIn("sha256", files["Music/Song.mp3"])  # media skipped by default
        self.assertIn("sha256", {f["path"]: f for f in inventory(self.root, hash_all=True)["files"]}["Music/Song.mp3"])
        self.assertEqual(files["System/Fake.exe"]["pe"]["machine"], "x86")
        self.assertTrue(files["System/Fake.exe"]["pe"]["link_time_utc"].startswith("2000-01-01"))

    def test_categorize(self):
        self.assertEqual(categorize(Path("__support/add/x.cmd")), "store-support")
        self.assertEqual(categorize(Path("goggame-1.info")), "store-installer")
        self.assertEqual(categorize(Path("System/Foo.int")), "localization")

    def test_pe_info_rejects_non_pe(self):
        self.assertIsNone(pe_info(self.root / "System" / "Game.ini"))

    def test_guard_refuses_inside_protected_root(self):
        with self.assertRaises(UnsafeOutputPath):
            ensure_safe_output(self.root / "System" / "out.json", [self.root])
        with self.assertRaises(UnsafeOutputPath):
            ensure_safe_output(self.root, [self.root])
        ok = ensure_safe_output(Path(self.tmp.name) / "elsewhere.json", [self.root])
        self.assertEqual(ok.name, "elsewhere.json")


class CliTest(FakeInstallMixin, unittest.TestCase):
    def setUp(self):
        self.root = self.make_install()
        self.out = Path(self.tmp.name) / "out"

    def tearDown(self):
        self.tmp.cleanup()

    def test_cli_refuses_output_in_install(self):
        snapshot = sorted(p.name for p in self.root.rglob("*"))
        rc = cli.main(["inventory", "--root", str(self.root), "--json", str(self.root / "inv.json")])
        self.assertEqual(rc, 2)
        self.assertEqual(snapshot, sorted(p.name for p in self.root.rglob("*")))

    def test_cli_maps(self):
        out = self.out / "maps.json"
        self.assertEqual(cli.main(["maps", "--root", str(self.root), "--json", str(out)]), 0)
        maps = json.loads(out.read_text(encoding="utf-8"))
        self.assertEqual(maps[0]["Title"], "Fixture Arena")
        self.assertEqual(maps[0]["interest"]["PlayerStart"], 2)

    def test_cli_scan_scripts(self):
        out = self.out / "scripts.json"
        self.assertEqual(cli.main(["scan-scripts", "--root", str(self.root), "--json", str(out)]), 0)
        data = json.loads(out.read_text(encoding="utf-8"))
        self.assertEqual(data["Fixture"]["TestWeave"]["super"], "Projectile")
        self.assertEqual(scan_package(self.root / "System" / "Fixture.u")["package"], "Fixture")

    def test_verify_copy(self):
        import shutil
        copy = Path(self.tmp.name) / "Copy"
        shutil.copytree(self.root, copy)
        self.assertEqual(cli.main(["verify-copy", "--root", str(self.root), "--copy", str(copy)]), 0)
        (copy / "System" / "Extra.u").write_bytes(b"x")
        self.assertEqual(cli.main(["verify-copy", "--root", str(self.root), "--copy", str(copy)]), 1)
        self.assertEqual(cli.main(["verify-copy", "--root", str(self.root), "--copy", str(copy), "--allow-extra"]), 0)
        (copy / "System" / "Game.ini").write_text("[URL]\nPort=7778\n")
        self.assertEqual(cli.main(["verify-copy", "--root", str(self.root), "--copy", str(copy), "--allow-extra"]), 1)

    def test_report_inventory(self):
        inv_json, md = self.out / "inv.json", self.out / "inv.md"
        self.assertEqual(cli.main(["inventory", "--root", str(self.root), "--json", str(inv_json)]), 0)
        self.assertEqual(cli.main(["report-inventory", "--json", str(inv_json), "--md", str(md)]), 0)
        text = md.read_text(encoding="utf-8")
        self.assertIn("`Maps/Fixture.wot`", text)
        self.assertIn("| 68/0 |", text)
        self.assertIn("`System/Fake.exe`", text)

    def test_dump_scripts_refuses_repo_and_install(self):
        rc = cli.main(["dump-scripts", "--root", str(self.root), "--out", str(self.root / "dump")])
        self.assertEqual(rc, 2)
        repo = Path(cli.__file__).resolve().parents[2]
        self.assertEqual(cli.main(["dump-scripts", "--root", str(self.root), "--out", str(repo / "dump")]), 2)
        self.assertFalse((repo / "dump").exists())
        self.assertEqual(cli.main(["dump-scripts", "--root", str(self.root), "--out", str(self.out / "d")]), 0)
        self.assertTrue((self.out / "d" / "Fixture" / "TestWeave.uc").exists())


if __name__ == "__main__":
    unittest.main()
