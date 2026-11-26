"""Offline tests for wotlab.onepower (colour specification and generated VFX textures)."""
import tempfile
import unittest
from pathlib import Path

import numpy as np

from wotlab import onepower as op


class OnePowerTests(unittest.TestCase):
    def test_planckian_locus_reference_points(self):
        # CIE 1931 chromaticities of black bodies (published locus values, +-0.002)
        for k, (x, y) in {6500: (0.3135, 0.3237), 5000: (0.3451, 0.3516), 4000: (0.3805, 0.3768)}.items():
            cx, cy = op.chromaticity(k)
            self.assertAlmostEqual(cx, x, delta=0.002, msg=k)
            self.assertAlmostEqual(cy, y, delta=0.002, msg=k)

    def test_source_identities_are_whites(self):
        saidin = op.white_point_rgb(op.SAIDIN_K)
        saidar = op.white_point_rgb(op.SAIDAR_K)
        self.assertEqual(max(saidin), 1.0)
        self.assertEqual(max(saidar), 1.0)
        # saidin: warm white (red > blue), still a white (no channel below half)
        self.assertGreater(saidin[0] - saidin[2], 0.2)
        self.assertGreater(min(saidin), 0.5)
        # saidar: neutral - no strong tint either way, never blue-dominant
        self.assertLess(abs(saidar[0] - saidar[2]), 0.06)
        self.assertGreater(min(saidar), 0.9)
        r, g, b = op.white_point_srgb8(op.SAIDAR_K)
        self.assertLessEqual(b - r, 5)

    def test_engine_light_parameters(self):
        _, sat_saidar = op.ue_light(op.SAIDAR_K)
        _, sat_saidin = op.ue_light(op.SAIDIN_K)
        self.assertGreater(sat_saidar, 230)          # almost white
        self.assertLess(sat_saidin, sat_saidar)      # warmer than saidar
        hue, _ = op.ue_light(op.SAIDIN_K)
        self.assertLess(hue, 40)                     # orange-yellow side of the hue circle

    def test_textures(self):
        with tempfile.TemporaryDirectory() as d:
            files = op.write_textures(Path(d), fmt='png')
            self.assertEqual(len(files), len(op.TEXTURES))
            from PIL import Image
            for f in files:
                img = np.asarray(Image.open(f))
                if 'debris' in f.name or 'smoke' in f.name:
                    self.assertEqual(img[0, 0].tolist(), [128, 128, 128], f.name)   # modulated: neutral grey
                elif 'incandescent' in f.name:
                    self.assertGreater(img.min(), 180, f.name)     # a skin worn by the whole body (M4.8): white-hot everywhere
                else:
                    self.assertEqual(img[0, 0].tolist(), [0, 0, 0], f.name)   # additive: black border
                self.assertGreater(img.max(), 60, f.name)
            halo = np.asarray(Image.open(Path(d) / 'wotcoop_fx_saidinhalo.png'))
            self.assertEqual(halo.shape, (128, 64, 3))

    def test_air_layer_is_secondary(self):
        air = np.array(op.ELEMENTS['air'])
        self.assertLess(air.max() - air.min(), 0.1)  # nearly colourless
        streak = op.streak(64, op.ELEMENTS['air'], seed=1, peak=0.42)
        glow = op.glow(64, op.SAIDAR_K)
        self.assertLess(streak.max(), glow.max())    # dimmer than the source

    def test_light_orb_sources_stay_whites(self):
        # M4.2: saidin's orb warm white (subtle gold), saidar's neutral white - never yellow or blue magic
        din = op.orb_core(64, 5200.0, seed=101, turbulent=True).astype(float)
        dar = op.orb_core(64, op.SAIDAR_K, seed=102, turbulent=False).astype(float)
        for img in (din, dar):
            self.assertEqual(img[0, 0].tolist(), [0.0, 0.0, 0.0])
            self.assertGreater(img.max(), 200)
        warm = din[..., 0].sum() / max(din[..., 2].sum(), 1)
        neutral = dar[..., 0].sum() / max(dar[..., 2].sum(), 1)
        self.assertGreater(warm, neutral)
        self.assertLess(warm, 1.35)            # warm white, not yellow
        self.assertLess(abs(neutral - 1.0), 0.06)

    def test_saidin_orb_is_restless_saidar_orb_is_ordered(self):
        # the turbulent weave is broken (gaps) and uneven; the calm one is a closed, even sphere of threads
        din = op.orb_core(96, 5200.0, seed=101, turbulent=True)[..., 1].astype(float)
        dar = op.orb_core(96, op.SAIDAR_K, seed=102, turbulent=False)[..., 1].astype(float)
        sym = lambda a: np.abs(a - a[::-1, ::-1]).mean()       # point symmetry of the weave
        self.assertLess(sym(dar), sym(din))

    def test_ambience_sprites(self):
        wisp = op.mist_wisp(64, seed=1)
        self.assertEqual(wisp[0, 0].tolist(), [0, 0, 0])
        self.assertLess(wisp.max(), 200)       # faint: drifting mist, never a glowing blob
        self.assertGreater(wisp.max(), 40)
        r, g, b = wisp.reshape(-1, 3).astype(float).sum(0)
        self.assertGreater(b, r)               # moonlit (cool) grey


if __name__ == '__main__':
    unittest.main()
