import os
import tempfile
import unittest
from pathlib import Path

from wotlab import runner
from wotlab.workcopy import IniFile, NotAWorkCopy, WorkCopy

INI = (
    "[Engine.Engine]\r\nGameRenderDevice=SoftDrv.SoftwareRenderDevice\r\n\r\n"
    "[Editor.EditorEngine]\r\nEditPackages=Core\r\nEditPackages=Engine\r\n\r\n"
    "[WinDrv.WindowsClient]\r\nStartupFullscreen=True\r\n"
)


class IniFileTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "WoT.ini"
        self.path.write_bytes(INI.encode("latin-1"))

    def tearDown(self):
        self.tmp.cleanup()

    def test_multi_keys_and_crlf_preserved(self):
        ini = IniFile(self.path)
        self.assertTrue(ini.add_multi("Editor.EditorEngine", "EditPackages", "MyPkg"))
        self.assertFalse(ini.add_multi("Editor.EditorEngine", "EditPackages", "mypkg"))
        ini.set("WinDrv.WindowsClient", "StartupFullscreen", "False")
        ini.set("New.Section", "Key", "1")
        ini.save()
        raw = self.path.read_bytes().decode("latin-1")
        self.assertIn("EditPackages=Engine\r\nEditPackages=MyPkg\r\n", raw)
        self.assertNotIn("\n\n\n", raw.replace("\r\n", "\n"))  # no stacked blank lines
        self.assertNotIn("\n", raw.replace("\r\n", ""))  # line endings stay CRLF
        again = IniFile(self.path)
        self.assertEqual(again.get_all("Editor.EditorEngine", "EditPackages"), ["Core", "Engine", "MyPkg"])
        self.assertEqual(again.get("WinDrv.WindowsClient", "StartupFullscreen"), "False")
        self.assertEqual(again.get("New.Section", "Key"), "1")
        self.assertTrue(again.remove_multi("Editor.EditorEngine", "EditPackages", "MyPkg"))
        self.assertEqual(again.get_all("Editor.EditorEngine", "EditPackages"), ["Core", "Engine"])


class WorkCopyTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name) / "copy"
        (self.root / "System").mkdir(parents=True)
        (self.root / "System" / "WoT.ini").write_bytes(INI.encode("latin-1"))

    def tearDown(self):
        self.tmp.cleanup()

    def test_requires_marker(self):
        with self.assertRaises(NotAWorkCopy):
            WorkCopy(self.root)
        WorkCopy.mark(self.root, protected=())
        self.assertEqual(WorkCopy(self.root, protected=()).root, Path(os.path.abspath(self.root)))

    def test_refuses_protected_original(self):
        WorkCopy.mark(self.root, protected=())
        with self.assertRaises(NotAWorkCopy):
            WorkCopy(self.root / "System", protected=(self.root,))
        with self.assertRaises(NotAWorkCopy):
            WorkCopy.mark(self.root / "System", protected=(self.root,))

    def test_path_cannot_escape(self):
        WorkCopy.mark(self.root, protected=())
        wc = WorkCopy(self.root, protected=())
        with self.assertRaises(NotAWorkCopy):
            wc.path("..", "outside.txt")

    def test_sync_package(self):
        WorkCopy.mark(self.root, protected=())
        wc = WorkCopy(self.root, protected=())
        src = Path(self.tmp.name) / "MyPkg"
        (src / "Classes").mkdir(parents=True)
        (src / "Classes" / "A.uc").write_text("// Original work\nclass A extends Info;\n")
        (self.root / "System" / "MyPkg.u").write_bytes(b"stale")
        (self.root / "MyPkg" / "Classes").mkdir(parents=True)
        (self.root / "MyPkg" / "Classes" / "Old.uc").write_text("old")
        self.assertEqual(runner.sync_package(wc, src), "MyPkg")
        self.assertEqual(sorted(p.name for p in (self.root / "MyPkg" / "Classes").iterdir()), ["A.uc"])
        self.assertFalse((self.root / "System" / "MyPkg.u").exists())
        self.assertIn("MyPkg", wc.ini().get_all("Editor.EditorEngine", "EditPackages"))

    def test_marker_lines(self):
        self.assertEqual(runner.marker_lines(["a", "ScriptLog: WOTMOD-X: hi", "b"]), ["ScriptLog: WOTMOD-X: hi"])


if __name__ == "__main__":
    unittest.main()
