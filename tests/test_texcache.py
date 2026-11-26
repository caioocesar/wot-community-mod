"""Offline tests for wotlab.texcache (synthetic fixtures only)."""
import os
import struct
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

from wotlab import texcache as tc


def smooth_rgba(size=64, seed=1):
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size] / size
    img = np.stack([0.5 + 0.4 * np.sin(6 * x + 1), 0.5 + 0.4 * np.cos(5 * y), 0.4 + 0.3 * x * y,
                    np.ones_like(x)], -1)
    img[..., :3] += rng.normal(0, 0.02, (size, size, 3))
    return np.clip(img * 255 + 0.5, 0, 255).astype(np.uint8)


def normal_map(size=64):
    y, x = np.mgrid[0:size, 0:size] / size * 2 * np.pi
    n = np.stack([0.4 * np.sin(2 * x), 0.4 * np.cos(3 * y), np.ones((size, size))], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    rgba = np.empty((size, size, 4), np.uint8)
    rgba[..., :3] = np.clip((n + 1) * 127.5 + 0.5, 0, 255)
    rgba[..., 3] = 255
    return rgba


def ref_gamma_mip(a):
    """Literal per-pixel port of the renderer's filter (WoTTextureJobs.cpp MipGamma)."""
    to_lin = [np.float32(i / 255.0) ** np.float32(2.2) for i in range(256)]
    thr = [np.float32(-1.0)] + [np.float32((k - 0.5) / 255.0) ** np.float32(2.2) for k in range(1, 256)]
    h, w = a.shape[:2]
    out = np.zeros((max(h // 2, 1), max(w // 2, 1), 4), np.uint8)
    for y in range(out.shape[0]):
        for x in range(out.shape[1]):
            p = [a[min(2 * y + dy, h - 1), min(2 * x + dx, w - 1)] for dy in (0, 1) for dx in (0, 1)]
            for c in range(3):
                acc = np.float32(np.float32(np.float32(to_lin[p[0][c]] + to_lin[p[1][c]]) + to_lin[p[2][c]]) + to_lin[p[3][c]])
                acc = np.float32(acc / np.float32(4.0))
                out[y, x, c] = max(k for k in range(256) if acc >= thr[k])
            out[y, x, 3] = int(np.float32(sum(float(q[3]) for q in p)) / 4.0 + 0.5)
    return out


class TexcacheTests(unittest.TestCase):
    def test_gamma_mip_matches_renderer_filter(self):
        a = smooth_rgba(16)
        np.testing.assert_array_equal(tc.mip_gamma(a), ref_gamma_mip(a))

    def test_mip_chain_lengths(self):
        chain = tc.mip_chain(smooth_rgba(32), "albedo")
        self.assertEqual([c.shape[0] for c in chain], [32, 16, 8, 4, 2, 1])
        chain = tc.mip_chain(normal_map(16)[:, :8], "normal")      # non-square
        self.assertEqual([c.shape[:2] for c in chain], [(16, 8), (8, 4), (4, 2), (2, 1), (1, 1)])

    def test_normal_mips_stay_unit_length(self):
        for lv in tc.mip_chain(normal_map(64), "normal")[1:]:
            v = lv[..., :3].astype(float) / 127.5 - 1
            np.testing.assert_allclose(np.linalg.norm(v, axis=-1), 1.0, atol=0.02)

    def test_bc7_mode6_roundtrip_quality(self):
        a = smooth_rgba(64)
        data = tc.encode_bc7(a)
        self.assertEqual(len(data), (64 // 4) ** 2 * 16)
        dec = tc.decode_bc7_mode6(data, 64, 64)
        # 2-D colour variation plus per-pixel noise inside 4x4 blocks: one line per block (mode 6)
        self.assertGreater(tc.psnr(a, dec), 34.0)
        # a block whose colours lie on one line is reproduced almost exactly
        blk = np.zeros((4, 4, 4), np.uint8)
        for i in range(16):
            blk[i // 4, i % 4] = (100 + 3 * i, 50 + 2 * i, 20 + i, 255)
        self.assertLessEqual(int(np.abs(tc.decode_bc7_mode6(tc.encode_bc7(blk), 4, 4).astype(int) - blk).max()), 1)
        # flat block: exact
        flat = np.full((4, 4, 4), (10, 200, 77, 255), np.uint8)
        self.assertLessEqual(int(np.abs(tc.decode_bc7_mode6(tc.encode_bc7(flat), 4, 4).astype(int) - flat).max()), 1)

    def test_bc7_anchor_bit_and_mode(self):
        data = tc.encode_bc7(smooth_rgba(16, seed=3))
        words = np.frombuffer(data, "<u8").reshape(-1, 2)
        self.assertTrue(np.all((words[:, 0] & np.uint64(0x7F)) == np.uint64(0x40)))

    def test_bc5_roundtrip_and_small_levels(self):
        n = normal_map(64)
        dec = tc.decode_bc5(tc.encode_bc5(n), 64, 64)
        self.assertGreater(tc.psnr(n[..., :2], dec), 40.0)
        tiny = normal_map(64)[:2, :1]            # 2x1 level: one padded block
        self.assertEqual(len(tc.encode_bc5(tiny)), 16)
        np.testing.assert_array_equal(tc.decode_bc5(tc.encode_bc5(tiny), 2, 1), tiny[..., :2])

    def test_bc4_flat_and_extremes(self):
        for v in (0, 255, 128):
            ch = np.full((4, 4), v, np.uint8)
            np.testing.assert_array_equal(tc.decode_bc4(tc.encode_bc4(ch), 4, 4), ch)

    def test_dds_layout_and_staleness_record(self):
        with tempfile.TemporaryDirectory() as d:
            png = Path(d) / "Pkg.Grp.Tex.png"
            Image.fromarray(smooth_rgba(32)).save(png)
            rep = tc.bake(png, "albedo", "bc7")
            self.assertEqual(rep["mips"], 6)
            info = tc.read_dds(png.with_suffix(".dds"))
            self.assertEqual((info["width"], info["height"], info["format"]), (32, 32, tc.DXGI_BC7_UNORM))
            size, ft = tc.filetime(png)
            self.assertEqual(info["reserved"][:6], (tc.WOTC_MAGIC, 1, size & 0xFFFFFFFF, size >> 32, ft & 0xFFFFFFFF, ft >> 32))
            # the smallest levels still occupy one 4x4 block each
            self.assertEqual([len(l) for l in info["levels"]], [1024, 256, 64, 16, 16, 16])
            raw = png.with_suffix(".dds").read_bytes()
            self.assertEqual(raw[:4], b"DDS ")
            self.assertEqual(struct.unpack_from("<I", raw, 84)[0], 0x30315844)   # DX10 header follows

    def test_folder_classification_from_descriptors(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            Image.fromarray(smooth_rgba(16)).save(d / "A.B.C.png")
            Image.fromarray(normal_map(16)).save(d / "A.B.C_n.png")
            Image.fromarray(smooth_rgba(16)).save(d / "A.B.C_r.png")
            (d / "A.B.C.material.ini").write_text("[Material]\nNormal=A.B.C_n.png\nRoughness=A.B.C_r.png ; comment\n")
            rep = {Path(r["png"]).name: r for r in tc.bake_folder(d)}
            self.assertEqual(rep["A.B.C.png"]["format"], "bc7")
            self.assertEqual(rep["A.B.C_n.png"]["format"], "bc5")
            self.assertEqual(rep["A.B.C_r.png"]["format"], "bc4")
            self.assertEqual(tc.read_dds(d / "A.B.C_n.dds")["format"], tc.DXGI_BC5_UNORM)

    def test_rgba8_cache_is_lossless(self):
        with tempfile.TemporaryDirectory() as d:
            png = Path(d) / "x.png"
            a = smooth_rgba(16)
            Image.fromarray(a).save(png)
            tc.bake(png, "albedo", "rgba8")
            info = tc.read_dds(png.with_suffix(".dds"))
            np.testing.assert_array_equal(np.frombuffer(info["levels"][0], np.uint8).reshape(16, 16, 4), a)
            np.testing.assert_array_equal(np.frombuffer(info["levels"][1], np.uint8).reshape(8, 8, 4), tc.mip_gamma(a))


if __name__ == "__main__":
    unittest.main()
