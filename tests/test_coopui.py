"""Milestone 4: co-op UI art generator and launch profile (synthetic fixtures only)."""
import tempfile
import unittest
from pathlib import Path

import numpy as np

from wotlab import coopprofile, coopui, onepower
from wotlab.workcopy import MARKER, IniFile, WorkCopy


def _pow2(n):
    return n & (n - 1) == 0


class CoopUiArtTest(unittest.TestCase):
    def test_every_ui_texture_has_power_of_two_size(self):
        for name, build in coopui.TEXTURES.items():
            img = build()
            h, w = img.shape[:2]
            self.assertTrue(_pow2(w) and _pow2(h), (name, w, h))

    def test_icon_atlas_cells(self):
        atlas = coopui.icon_atlas()
        self.assertEqual(atlas.shape, (1024, 512, 3))     # M4.1: 8 rows of 4 cells
        self.assertEqual(len(coopui.ICONS), 21)                # M4.2: + Light Orb
        for i in range(len(coopui.ICONS)):
            cell = atlas[(i // 4) * 128:(i // 4 + 1) * 128, (i % 4) * 128:(i % 4 + 1) * 128, 0]
            self.assertGreater(cell.max(), 0.5, coopui.ICONS[i])     # something is drawn
            self.assertLess(cell[:3].max(), 0.3, coopui.ICONS[i])    # and it stays inside its cell

    def test_vignette_keeps_the_centre_clear(self):
        v = coopui.vignette()[..., 0]
        self.assertEqual(v[100:156, 100:156].max(), 0.0)
        self.assertGreater(v[0, 0], 0.9)

    def test_shade_ramp_is_monotonic_from_black_to_neutral(self):
        r = coopui.shade_ramp()[0, :, 0]
        self.assertAlmostEqual(r[0], 0.0)
        self.assertAlmostEqual(r[-1], 0.5)
        self.assertTrue(np.all(np.diff(r) > 0))

    def test_font_class_generation(self):
        metrics = {'size': 20, 'ascent': 16, 'line': 22,
                   'glyphs': {'A': {'x': 1, 'y': 2, 'w': 10, 'h': 14, 'ox': -1, 'oy': 3, 'adv': 11.5},
                              ' ': {'x': 0, 'y': 0, 'w': 0, 'h': 0, 'ox': 0, 'oy': 0, 'adv': 5.0}}}
        uc = coopui.font_class('Test20', metrics)
        self.assertIn('class CoopFontTest20 extends CoopFont;', uc)
        self.assertIn("Atlas=Texture'WoTCoop.UI.FontTest20'", uc)
        self.assertIn('GX(65)=1', uc)
        self.assertIn('GAdv(32)=5.00', uc)
        self.assertNotIn('GX(32)', uc)

    def test_fx_sprite_borders_are_black(self):
        # additive sprites must fade to black at the border or their square shows in game
        for name in ('AirRing', 'WhiteRing', 'SaidinSpark', 'WaterMote', 'Dust0', 'SaidarMote',
                     'Flame0', 'Flame3', 'Ember', 'SpiritMote', 'Glyph0', 'Glyph3', 'SpiritRing'):
            img = onepower.TEXTURES[name][1]().astype(np.float64)
            border = np.concatenate([img[0], img[-1], img[:, 0], img[:, -1]])
            self.assertLessEqual(border.max(), 2, name)

    def test_debris_is_neutral_grey_outside_the_chip(self):
        img = onepower.TEXTURES['Debris0'][1]()
        self.assertTrue(np.all(np.abs(img[0].astype(int) - 128) <= 3))
        self.assertLess(img[32, 32].mean(), 60)


class CoopProfileTest(unittest.TestCase):
    def _copy(self, root: Path) -> WorkCopy:
        (root / 'System').mkdir(parents=True)
        (root / MARKER).write_text('test\n')
        (root / 'System' / 'WoT.ini').write_bytes(
            b'[URL]\r\nLocalMap=WheelOfTime.wot\r\n[Engine.Engine]\r\nGameRenderDevice=D3DDrv.D3DRenderDevice\r\n'
            b'[WinDrv.WindowsClient]\r\nUseDirectDraw=True\r\nWindowedViewportX=4484\r\nWindowedViewportY=1\r\n')
        (root / 'System' / 'User.ini').write_bytes(b'[Engine.Input]\r\nQ=SelectHand 5\r\nW=MoveForward\r\n')
        return WorkCopy(root)

    def test_profile_keeps_the_original_ini_files(self):
        with tempfile.TemporaryDirectory() as d:
            wc = self._copy(Path(d))
            before = (wc.system / 'WoT.ini').read_bytes(), (wc.system / 'User.ini').read_bytes()
            r = coopprofile.make(wc, 1280, 720)
            self.assertEqual(before, ((wc.system / 'WoT.ini').read_bytes(), (wc.system / 'User.ini').read_bytes()))
            ini = IniFile(wc.system / coopprofile.INI)
            self.assertEqual(ini.get('WinDrv.WindowsClient', 'UseDirectDraw'), 'False')
            self.assertEqual(ini.get('WinDrv.WindowsClient', 'WindowedViewportX'), '1280')
            self.assertEqual(ini.get('Engine.Engine', 'GameRenderDevice'), 'WoTD3D11Drv.D3D11RenderDevice')
            self.assertEqual(ini.get('URL', 'LocalMap'), coopprofile.FRONT_END)
            self.assertEqual(ini.get('Engine.Engine', 'Console'), coopprofile.CONSOLE)
            self.assertIn('WoTCoop', ini.get_all('Engine.GameEngine', 'ServerPackages'))
            user = IniFile(wc.system / coopprofile.USER_INI)
            self.assertEqual(user.get('Engine.Input', 'Q'), 'ToggleSource')
            self.assertEqual(user.get('Engine.Input', 'W'), 'MoveForward')       # player's own binding kept
            # M4.2/M4.3 keys: Light Orb, comparisons (spell lights, ambient occlusion, shadows)
            self.assertEqual(user.get('Engine.Input', '8'), 'weave light')
            self.assertEqual(user.get('Engine.Input', 'F10'), 'ToggleSpellLights')
            self.assertEqual(user.get('Engine.Input', 'F6'), 'ToggleAO')
            self.assertEqual(user.get('Engine.Input', 'F11'), 'ToggleShadows')
            launcher = Path(r['launcher']).read_text()
            self.assertIn('-ini=WoTCoop.ini -userini=WoTCoopUser.ini', launcher)

    def test_rerun_keeps_player_changes(self):
        with tempfile.TemporaryDirectory() as d:
            wc = self._copy(Path(d))
            coopprofile.make(wc, 1280, 720)
            user = IniFile(wc.system / coopprofile.USER_INI)
            user.set('Engine.Input', 'K', 'Jump')
            user.save()
            coopprofile.make(wc, 1920, 1080)
            self.assertEqual(IniFile(wc.system / coopprofile.USER_INI).get('Engine.Input', 'K'), 'Jump')
            self.assertEqual(IniFile(wc.system / coopprofile.INI).get('WinDrv.WindowsClient', 'WindowedViewportX'), '1920')

    def test_window_size_fits_the_work_area(self):
        self.assertEqual(coopprofile.window_size(2560, 1380), (1920, 1080))
        self.assertEqual(coopprofile.window_size(1920, 1040), (1600, 900))
        self.assertEqual(coopprofile.window_size(1366, 728), (1280, 720))


if __name__ == '__main__':
    unittest.main()


class FireSpiritArtTest(unittest.TestCase):
    """M4.1: the new weave sprites keep the visual language (white core, element in the edges)."""

    def test_flame_core_is_whiter_than_its_edge(self):
        img = onepower.TEXTURES['Flame0'][1]().astype(np.float64)
        lum = img.sum(-1)
        y, x = np.unravel_index(np.argmax(lum), lum.shape)
        core = img[y, x]
        self.assertGreater(core.min() / max(core.max(), 1), 0.6)          # near white at the hottest point
        edge = img[img.sum(-1) > 30]
        self.assertGreater((edge[:, 0] - edge[:, 2]).mean(), 20)            # ember orange in the body

    def test_smoke_is_neutral_for_modulation(self):
        img = onepower.TEXTURES['Smoke0'][1]()
        self.assertTrue(np.all(np.abs(img[0].astype(int) - 128) <= 1))      # border = no change
        self.assertLess(img.min(), 120)                                      # darkens in the middle

    def test_spirit_sprites_are_not_blue(self):
        for name in ('SpiritMote', 'Glyph1', 'SpiritRing'):
            img = onepower.TEXTURES[name][1]().astype(np.float64)
            lit = img[img.sum(-1) > 60]
            # pale silver: blue may lead red only slightly (no "blue magic")
            self.assertLess((lit[:, 2] - lit[:, 0]).mean(), 30, name)
