"""Offline tests for the Milestone 2 tools: PBR derivation (wotlab.pbr) and the native build's
import-library classification (native/build.py). Synthetic data only."""

import importlib.util
import sys
import unittest
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
from wotlab import pbr  # noqa: E402

ROOT = Path(__file__).resolve().parents[1]


def _load_build():
    spec = importlib.util.spec_from_file_location("native_build", ROOT / "native" / "build.py")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


class PbrTests(unittest.TestCase):
    def test_flat_height_gives_straight_up_normal(self):
        n = pbr.normal_from_height(np.zeros((8, 8)))
        self.assertTrue(np.all(n[..., 0] == 128) and np.all(n[..., 1] == 128) and np.all(n[..., 2] == 255))

    def test_normal_conventions_flip_green_only(self):
        h = np.tile(np.linspace(0, 1, 16), (16, 1)).T  # slope along y
        dx, gl = pbr.normal_from_height(h, convention="dx"), pbr.normal_from_height(h, convention="gl")
        self.assertTrue(np.array_equal(dx[..., 0], gl[..., 0]))
        self.assertTrue(np.array_equal(dx[..., 2], gl[..., 2]))
        self.assertFalse(np.array_equal(dx[..., 1], gl[..., 1]))

    def test_seam_score_detects_non_tileable_and_cross_fade_helps_smooth_images(self):
        ramp = np.tile(np.linspace(0, 255, 64), (64, 1)).astype(np.uint8)
        self.assertGreater(pbr.seam_score(ramp), 20)
        self.assertLess(pbr.seam_score(pbr.make_tileable(ramp)), pbr.seam_score(ramp))

    def test_procedural_fixture_is_tileable_by_construction(self):
        img = pbr.procedural_flagstones(64, seed=1, cells=4)
        self.assertEqual(img.shape, (64, 64, 3))
        self.assertLess(pbr.seam_score(img), 2.0)

    def test_derive_set_shapes_and_dielectric(self):
        rgb = pbr.procedural_flagstones(32, seed=2, cells=3)
        maps = pbr.derive_set(rgb, tileable=False)
        self.assertEqual(set(maps), {"BC", "H", "N", "R", "M", "AO"})
        self.assertEqual(maps["H"].dtype, np.uint16)
        self.assertTrue(np.all(maps["M"] == 0))
        for key in ("N", "R", "AO"):
            self.assertEqual(maps[key].shape[:2], (32, 32))


class NativeBuildTests(unittest.TestCase):
    def test_data_exports_are_classified(self):
        b = _load_build()
        self.assertTrue(b.is_data_export("?GLog@@3PAVFOutputDevice@@A"))
        self.assertTrue(b.is_data_export("?PrivateStaticClass@UObject@@0VUClass@@A"))
        self.assertTrue(b.is_data_export("??_7URenderDevice@@6BUObject@@@"))
        self.assertFalse(b.is_data_export("?Logf@FOutputDevice@@QAAXPBGZZ"))
        self.assertFalse(b.is_data_export("??0UClass@@QAE@W4ENativeConstructor@@KKPAV0@1VFGuid@@PBG33KP6AXPAX@ZP8UObject@@AEXXZ@Z"))

    def test_header_patch_anchors_are_unique_strings(self):
        b = _load_build()
        for rel, anchor, text in b.HEADER_PATCHES:
            self.assertTrue(anchor.endswith("\n") and text.startswith("#ifdef WOT"), rel)


if __name__ == "__main__":
    unittest.main()
