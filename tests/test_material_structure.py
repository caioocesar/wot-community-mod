"""M3.1 structure/detail tools on synthetic fixtures only (no game data)."""
import runpy
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from wotlab import material_structure as ms
from wotlab import material_detail as md

REPO = Path(__file__).resolve().parents[1]


def paving(n=128, strip=True, seed=1):
    """Dark stones in irregular horizontal runs, light 2-px mortar, optional border strip
    (columns 2..24 with persistent dark grooves at its edges)."""
    rng = np.random.default_rng(seed)
    blotch = np.real(np.fft.ifft2(np.fft.fft2(rng.normal(0, 1, (n, n))) * np.exp(-np.add.outer(
        np.fft.fftfreq(n) ** 2, np.fft.fftfreq(n) ** 2) * 2 * np.pi ** 2 * 4)))
    a = 60 + rng.normal(0, 6, (n, n)) + 12 * blotch / blotch.std()
    run = 16
    for y in range(0, n, run):
        x = int(rng.integers(0, 20))
        while x < n:
            w = int(rng.integers(16, 28))
            a[y:y + run, x:x + w] += rng.uniform(-18, 18)   # each stone its own tone
            a[y:y + run, x % n:(x % n) + 2] = 115            # vertical mortar, irregular per run
            x += w
        a[y:y + 2, :] = 115                                  # horizontal mortar (row 0 wraps)
    if strip:
        a[:, 2:24] = 95 + rng.normal(0, 6, (n, 22))
        a[:, 2:5] = 25                            # persistent dark grooves bound the strip
        a[:, 21:24] = 25
    rgb = np.stack([a + 6, a + 2, a - 2], -1)
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8))


class StructureTests(unittest.TestCase):
    def test_strip_detected_at_persistent_edges(self):
        lum = ms.luminance(np.asarray(paving()))
        span, _ = ms.detect_strip(lum)
        self.assertIsNotNone(span)
        self.assertLessEqual(abs(span[0] - 2), 2)
        self.assertLessEqual(abs(span[1] - 24), 2)

    def test_no_strip_without_persistent_band(self):
        lum = ms.luminance(np.asarray(paving(strip=False)))
        span, _ = ms.detect_strip(lum)
        self.assertIsNone(span)

    def test_light_joint_network_and_stone_count(self):
        st = ms.analyse(paving(strip=False), size=256, work=256)
        self.assertEqual(st.stats['joint_polarity'], 'light')
        # 8 runs of ~5.8 stones (22 px average over 128 px) -> about 46 stones.
        self.assertGreaterEqual(st.stats['stones'], 32)
        self.assertLessEqual(st.stats['stones'], 60)
        self.assertGreater(st.stats['stones_wider_than_tall_fraction'], 0.5)

    def test_labels_are_periodic(self):
        st = ms.analyse(paving(strip=False), size=256, work=256)
        lab = st.labels
        # A stone crossing the right texture border keeps one label on both sides.
        left, right = lab[:, 0], lab[:, -1]
        both = (left > 0) & (right > 0)
        self.assertTrue(both.any())
        self.assertGreater((left[both] == right[both]).mean(), 0.8)

    def test_periodic_resize_has_no_border_seam(self):
        a = np.random.default_rng(3).normal(100, 20, (32, 32)).astype(np.float32)
        a = ms.periodic_resize(a, 32)          # smooth periodic content
        up = ms.periodic_resize(a, 128)
        border = np.abs(up[:, 0] - up[:, -1]).mean()
        interior = np.abs(np.diff(up, axis=1)).mean()
        self.assertLess(border, 2 * interior)


class DetailTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.st = ms.analyse(paving(), size=256, work=128)

    def test_layers_are_periodic_and_confined(self):
        layers = md.procedural_layers(self.st, seed=4)
        g = layers['grain']
        self.assertLess(np.abs(g[:, 0] - g[:, -1]).mean(), 2.5 * np.abs(np.diff(g, axis=1)).mean())
        # Cracks never land on joints or the strip.
        self.assertEqual(float(layers['cracks'][(self.st.labels == 0)].max(initial=0)) > 0.5, False)

    def test_band_noise_is_deterministic_and_normalised(self):
        a = md.band_noise(np.random.default_rng(1), 64, 16, 2, 0.3, 2.0)
        b = md.band_noise(np.random.default_rng(1), 64, 16, 2, 0.3, 2.0)
        np.testing.assert_array_equal(a, b)
        self.assertAlmostEqual(float(a.std()), 1.0, places=3)

    def test_colour_match_restores_region_means_and_keeps_detail(self):
        src = self.st.source_up
        drifted = src * 1.15 + 12 + np.random.default_rng(2).normal(0, 6, src.shape)
        fixed = md.match_colour(drifted, self.st, feather_texels=0.0)
        stone = self.st.interior > 0
        self.assertLess(abs(fixed[stone].mean() - src[stone].mean()), 1.5)
        self.assertGreater(md.frequency_split(fixed, 1)[1].std(), 3)

    def test_integration_keeps_coarse_structure(self):
        base = self.st.source_up
        layers = md.procedural_layers(self.st, seed=5)
        out = md.integrate(base, self.st, None, layers, {'grain': 0.05, 'pits': 0.1, 'cracks': 0.1, 'wear': 0.05, 'grime': 0.2})
        lo_a, _ = md.frequency_split(base, 6)
        lo_b, _ = md.frequency_split(out, 6)
        self.assertLess(np.abs(lo_a - lo_b).mean(), 6)
        self.assertGreater(np.abs(out - base).mean(), 0.5)

    def test_support_maps_ranges(self):
        maps = md.support_maps(self.st, self.st.source_up)
        for k in ('height', 'roughness', 'ao'):
            self.assertGreaterEqual(float(maps[k].min()), 0)
            self.assertLessEqual(float(maps[k].max()), 1)
        self.assertTrue(np.allclose(np.linalg.norm(maps['normal'] * 2 - 1, axis=-1), 1, atol=1e-3))

    def test_seam_report_flags_a_border_discontinuity(self):
        a = np.tile(np.linspace(0, 200, 64, dtype=np.float32)[None, :, None], (64, 1, 3))
        r = md.seam_report(a, 4)
        self.assertGreater(r['border_jump_x_full'], 10 * r['interior_jump_x_p95_full'])


class PipelineTests(unittest.TestCase):
    def test_quadrant_weights_partition_of_unity(self):
        pipe = runpy.run_path(str(REPO / 'experiments/M3.1-retexturing/pipeline.py'))
        w0, w1 = pipe['quadrant_weights'](256, 24)
        np.testing.assert_allclose(w0 + w1, 1, atol=1e-6)
        self.assertEqual(float(w0[0]), 0.0)          # unshifted pass unused at its border
        self.assertEqual(float(w1[128]), 0.0)        # shifted pass unused at its own border
        self.assertEqual(float(w0[128]), 1.0)

    def test_capture_plan_written_to_ini_and_bounded(self):
        cap = runpy.run_path(str(REPO / 'experiments/M3.1-retexturing/capture.py'))
        from wotlab.workcopy import IniFile
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / 'WoT.ini'
            path.write_text('[Engine.Engine]\nX=1\n', encoding='latin-1')
            ini = IniFile(path)
            steps = [cap['step']('a', (1, 2, 3), -100, 200, 0, 2, 1, 50, 60)]
            cap['write_plan'](ini, steps, 0.5)
            ini.save()
            text = path.read_text(encoding='latin-1')
            self.assertIn('StepLoc[0]=(X=1.0,Y=2.0,Z=3.0)', text)
            self.assertIn('StepRot[0]=(Pitch=-100,Yaw=200,Roll=0)', text)
            self.assertIn('PanelTex[7]=WoTModM31.Review.Slot7', text)
            with self.assertRaises(ValueError):
                cap['write_plan'](ini, steps * 65, 0.5)

    def test_locator_line_parsing(self):
        cap = runpy.run_path(str(REPO / 'experiments/M3.1-retexturing/capture.py'))
        line = ('Log: WOTD3D11: located X world=(-1.5 2.0 -3.25) normal=(0.000 0.000 1.000) '
                'uaxis=(-1.0000 0.0000 0.0000) vaxis=(0.0000 -1.0000 0.0000) u=[0.0 256.0] v=[-10.0 20.5] '
                'cam=(1.0 2.0 3.0) lightmap=1 detail=1')
        (row,) = cap['parse_located']([line])
        self.assertEqual(row['world'], [-1.5, 2.0, -3.25])
        self.assertEqual(row['v'], [-10.0, 20.5])


if __name__ == '__main__':
    unittest.main()
