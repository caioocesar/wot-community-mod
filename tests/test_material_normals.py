"""Offline tests for wotlab.material_normals (synthetic fixtures only)."""
import unittest

import numpy as np

from wotlab import material_normals as mn


def bump(size=64):
    y, x = np.mgrid[0:size, 0:size]
    # asymmetric relief: a ramp plus an off-centre bump
    return 0.02 * x + np.exp(-(((x - 20) ** 2 + (y - 40) ** 2) / 60.0))


class NormalTests(unittest.TestCase):
    def test_height_slope_direction(self):
        # height rising to the right (+u) -> normal tilts towards -u
        h = np.tile(np.arange(32, dtype=float), (32, 1))
        n = mn.height_to_normal(h, wrap=False)
        self.assertLess(n[16, 16, 0], 0)
        self.assertAlmostEqual(float(n[16, 16, 1]), 0.0, places=6)
        # height rising downwards (+v) -> normal tilts towards -v (uv y points down)
        n = mn.height_to_normal(h.T, wrap=False)
        self.assertLess(n[16, 16, 1], 0)

    def test_gl_flips_green_and_roundtrips(self):
        n = mn.height_to_normal(bump())
        gl = mn.to_file(n, 'gl')
        np.testing.assert_allclose(gl[..., 1], -n[..., 1])
        np.testing.assert_allclose(mn.from_file(gl, 'gl'), n)
        np.testing.assert_allclose(mn.to_file(n, 'dx'), n)
        dec = mn.decode(mn.encode(gl))
        self.assertLess(float(np.abs(dec - gl).max()), 0.02)

    def test_rotation_matches_rotated_height(self):
        h = bump()
        n = mn.height_to_normal(h)
        for k in range(4):
            expected = mn.height_to_normal(np.rot90(h, k))
            np.testing.assert_allclose(mn.rotate(n, k), expected, atol=1e-5)

    def test_flip_matches_mirrored_height(self):
        h = bump()
        np.testing.assert_allclose(mn.flip_u(mn.height_to_normal(h)),
                                   mn.height_to_normal(h[:, ::-1]), atol=1e-5)

    def test_rnm_identity_and_flat(self):
        n = mn.height_to_normal(bump(), strength=3)
        flat = np.zeros_like(n)
        flat[..., 2] = 1
        np.testing.assert_allclose(mn.blend_rnm(flat, n), n, atol=1e-5)
        np.testing.assert_allclose(mn.blend_rnm(n, flat), n, atol=1e-5)

    def test_dome_lit_side_follows_light(self):
        n = mn.height_to_normal(mn.dome_height(256, 4), strength=40)
        c = 32  # cell centre of the first dome
        lit = mn.lambert(n, (1, 0, 0.6))   # light from +u
        self.assertGreater(lit[c, c + 10], lit[c, c - 10])
        lit = mn.lambert(n, (0, -1, 0.6))  # light from -v (up in the image)
        self.assertGreater(lit[c - 10, c], lit[c + 10, c])

    def test_scale_strength(self):
        n = mn.height_to_normal(bump(), strength=4)
        np.testing.assert_allclose(mn.scale_strength(n, 0)[..., 2], 1.0, atol=1e-6)
        s = mn.scale_strength(n, 2)
        self.assertTrue(np.all(np.abs(s[..., 2]) <= np.abs(n[..., 2]) + 1e-6))


if __name__ == '__main__':
    unittest.main()
