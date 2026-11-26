"""Offline tests for wotlab.material_scan (synthetic fixtures only, no game data)."""
import types
import unittest

import numpy as np

from wotlab import material_normals as mn
from wotlab import material_scan as ms


def fake_structure(n=128, stones=4):
    labels = np.zeros((n, n), np.int32)
    q = n // 2
    labels[4:q - 4, 4:q - 4] = 1
    labels[4:q - 4, q + 4:n - 4] = 2
    labels[q + 4:n - 4, 4:q - 4] = 3
    labels[q + 4:n - 4, q + 4:n - 4] = 4
    interior = (labels > 0).astype(np.float32) * 0.5
    return types.SimpleNamespace(size=n, labels=labels, interior=interior,
                                 strip=np.zeros((n, n), np.float32), strip_span=None,
                                 distance=np.where(labels > 0, 5.0, 0.0).astype(np.float32),
                                 stats={'source_size': n // 8})


def smooth_scan(n=256, seed=3):
    rng = np.random.default_rng(seed)
    h = ms.periodic_blur(rng.normal(size=(n, n)).astype(np.float32), 6)
    h = (h - h.min()) / (h.max() - h.min())
    return h


class ScanTests(unittest.TestCase):
    def test_rotated_normals_match_rotated_height(self):
        h = smooth_scan()
        scan_n = mn.height_to_normal(h * 40)
        scan = ms.Scan('synthetic', np.repeat(h[..., None] * 255, 3, -1), h, scan_n)
        st = fake_structure()
        fr = ms.build_frames(st, 256, scale=1, seed=5, jitter_deg=0)
        _, hs, ns, _ = ms.sample_scan(scan, fr)
        expected = mn.height_to_normal(hs * 40, wrap=False)
        for lab in range(1, 5):
            m = st.labels == lab
            core = np.zeros_like(m)
            ys, xs = np.nonzero(m)
            core[ys.min() + 3:ys.max() - 2, xs.min() + 3:xs.max() - 2] = True
            dot = np.sum(ns[core] * expected[core], -1)
            self.assertGreater(float(np.median(dot)), 0.99, f'stone {lab}')

    def test_frames_differ_per_stone_and_tile_outside(self):
        st = fake_structure()
        fr = ms.build_frames(st, 256, scale=2, seed=9)
        offs = {lab: (fr.qy[st.labels == lab][0], fr.qx[st.labels == lab][0]) for lab in range(1, 5)}
        self.assertEqual(len(set(offs.values())), 4)
        # background frame is periodic over the output: integer scale, wraps the scan exactly
        self.assertAlmostEqual(float((fr.qx[0, -1] + 2 - fr.qx[0, 0]) % 256), 0.0, places=4)

    def test_band_zero_mean(self):
        h = smooth_scan()
        self.assertLess(abs(float(ms.band(h, 2, 30).mean())), 1e-4)

    def test_rotate_vectors_quarter_turn_matches_material_normals(self):
        h = smooth_scan(64)
        n = mn.height_to_normal(h * 30)
        # np.rot90 (counter-clockwise as displayed) == clockwise rotation by -90 deg in y-down coords
        np.testing.assert_allclose(ms.rotate_vectors(n, -np.pi / 2)[..., :2], mn.rotate(n[None], 0)[0][..., :2] @ np.array([[0, -1], [1, 0]]), atol=1e-6)


if __name__ == '__main__':
    unittest.main()
