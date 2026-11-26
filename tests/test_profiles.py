import json
import tempfile
import unittest
from pathlib import Path

from wotlab import profiles
from wotlab.workcopy import WorkCopy

INI = "[Engine.Engine]\r\nGameRenderDevice=SoftDrv.SoftwareRenderDevice\r\n"
CONF = "[General]\r\n;  OutputAPI: \"d3d11_fl11_0\" = docs\r\nOutputAPI                = bestavailable\r\n[DirectX]\r\ndgVoodooWatermark = true\r\n"


class ProfilesTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = Path(self.tmp.name)
        self.original = t / "original"
        self.copy = t / "copy"
        self.vendor = t / "vendor"
        for root in (self.original, self.copy):
            (root / "System").mkdir(parents=True)
            (root / "System" / "WoT.ini").write_bytes(INI.encode("latin-1"))
            (root / "System" / "ddraw.dll").write_bytes(b"GOG wrapper")
        self.vendor.mkdir()
        (self.vendor / "DDraw.dll").write_bytes(b"dgVoodoo ddraw")
        (self.vendor / "dgVoodoo.conf").write_bytes(CONF.encode("latin-1"))
        WorkCopy.mark(self.copy, protected=())
        self.wc = WorkCopy(self.copy, protected=())
        self.spec = t / "dgv-test.json"
        self.spec.write_text(json.dumps({
            "files": [{"from": str(self.vendor / "DDraw.dll"), "to": "System/ddraw.dll"},
                      {"from": str(self.vendor / "dgVoodoo.conf"), "to": "System/dgVoodoo.conf"}],
            "conf": {"System/dgVoodoo.conf": {"General": {"OutputAPI": "d3d12_fl11_0"},
                                              "DirectX": {"dgVoodooWatermark": "false"}}},
            "ini": {"Engine.Engine": {"GameRenderDevice": "D3DDrv.D3DRenderDevice"}},
        }))

    def tearDown(self):
        self.tmp.cleanup()

    def test_apply_and_revert(self):
        state = profiles.apply(self.wc, self.spec, original_root=self.original)
        self.assertEqual(state["overwritten"], ["System/ddraw.dll"])
        self.assertEqual(state["added"], ["System/dgVoodoo.conf"])
        self.assertEqual((self.copy / "System" / "ddraw.dll").read_bytes(), b"dgVoodoo ddraw")
        conf = (self.copy / "System" / "dgVoodoo.conf").read_text(encoding="latin-1")
        self.assertIn("OutputAPI=d3d12_fl11_0", conf)
        self.assertIn('OutputAPI: "d3d11_fl11_0" = docs', conf)  # comment untouched
        self.assertIn("dgVoodooWatermark=false", conf)
        self.assertEqual(self.wc.ini().get("Engine.Engine", "GameRenderDevice"), "D3DDrv.D3DRenderDevice")

        profiles.revert(self.wc, original_root=self.original)
        self.assertEqual((self.copy / "System" / "ddraw.dll").read_bytes(), b"GOG wrapper")
        self.assertFalse((self.copy / "System" / "dgVoodoo.conf").exists())
        self.assertIsNone(profiles._state(self.wc)["name"])

    def test_cache_placeholder_expands_from_environment(self):
        import importlib
        import os
        from unittest import mock

        import wotpaths

        with mock.patch.dict(os.environ, {"WOT_CACHE_DIR": str(self.vendor)}):
            importlib.reload(wotpaths)
            self.assertEqual(profiles.expand_source("{CACHE}/DDraw.dll"), self.vendor / "DDraw.dll")
        importlib.reload(wotpaths)

    def test_reapply_reverts_previous(self):
        profiles.apply(self.wc, self.spec, original_root=self.original)
        other = Path(self.tmp.name) / "plain.json"
        other.write_text(json.dumps({"ini": {"Engine.Engine": {"GameRenderDevice": "SoftDrv.SoftwareRenderDevice"}}}))
        state = profiles.apply(self.wc, other, original_root=self.original)
        self.assertEqual(state, {"name": "plain", "overwritten": [], "added": []})
        self.assertEqual((self.copy / "System" / "ddraw.dll").read_bytes(), b"GOG wrapper")
        self.assertFalse((self.copy / "System" / "dgVoodoo.conf").exists())


if __name__ == "__main__":
    unittest.main()
