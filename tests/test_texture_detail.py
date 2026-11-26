"""Synthetic material tests: no game data."""
import unittest
import runpy
from pathlib import Path
import numpy as np
from PIL import Image
from wotlab.texture_detail import periodic_lowpass, reconstruct, metrics, repeat_sheet, lock_low_frequencies


class TextureDetailTests(unittest.TestCase):
    def test_experiment_refuses_repository_and_other_project_outputs(self):
        from wotaudit.inventory import UnsafeOutputPath
        repo=Path(__file__).resolve().parents[1]
        workflow=runpy.run_path(str(repo/'experiments/M3-retexturing/workflow.py'))
        target=repo/'must-not-create-m3-output'
        with self.assertRaises(UnsafeOutputPath):
            workflow['safe_dir'](target)
        self.assertFalse(target.exists())
        sibling=repo.parent/'AssetPipeline/must-not-create-m3-output'
        with self.assertRaises(ValueError):
            workflow['safe_dir'](sibling)
        self.assertFalse(sibling.exists())

    def test_periodic_filter_is_translation_equivariant(self):
        a = np.random.default_rng(5).normal(size=(32, 32))
        np.testing.assert_allclose(periodic_lowpass(np.roll(a, 7, 0), 2),
                                   np.roll(periodic_lowpass(a, 2), 7, 0), atol=1e-6)

    def test_grain_keeps_large_scale_layout_and_adds_detail(self):
        a = np.full((32, 32, 3), (100, 95, 80), dtype=np.uint8)
        a[:, 14:16] = 25
        source = Image.fromarray(a)
        first = reconstruct(source, 128, seed=3)
        second = reconstruct(source, 128, seed=3)
        np.testing.assert_array_equal(first, second)
        m = metrics(source, first)
        self.assertLess(m['source_scale_mae'], 2)
        self.assertGreater(m['source_edge_correlation_x'], .98)
        baseline = source.resize((128, 128), Image.Resampling.LANCZOS)
        self.assertGreater(np.abs(np.asarray(first,dtype=float)-np.asarray(baseline)).mean(), .1)
        self.assertEqual(repeat_sheet(first, 4).size, (1024,1024))

    def test_refuses_bad_parameters(self):
        with self.assertRaises(ValueError):
            reconstruct(Image.new('RGB',(32,32)), 16)

    def test_frequency_lock_corrects_colour_without_discarding_new_grain(self):
        source=Image.new('RGB',(16,16),(80,75,70))
        generated=np.full((64,64,3),(110,95,90),dtype=np.uint8)
        generated[::2,::2]+=8
        corrected=np.asarray(lock_low_frequencies(source,Image.fromarray(generated)),dtype=float)
        np.testing.assert_allclose(corrected.mean((0,1)),(80,75,70),atol=1)
        self.assertGreater(corrected.std((0,1)).min(),2)
