"""wotlab.vfx on a synthetic AssetPipeline delivery (no real deliveries, no game files)."""
import hashlib
import json
import tempfile
import unittest
from pathlib import Path

from wotlab import vfx


def _sha(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def _delivery(root: Path, tamper: bool = False) -> Path:
    stock, neutral = root / 'pkg_stock', root / 'pkg_neutral'
    (stock / 'Textures').mkdir(parents=True)
    (neutral / 'neutral').mkdir(parents=True)
    textures = []
    for anim in ('core', 'puff'):
        for f in range(2):
            bmp = stock / 'Textures' / f'fx_{anim}_{f:02d}.bmp'
            bmp.write_bytes(b'BM' + anim.encode() + bytes([f]) * 64)
            textures.append({'name': f'X_{anim}{f:02d}', 'file': f'Textures/{bmp.name}', 'animation': anim, 'frame': f})
    (stock / 'manifest.json').write_text(json.dumps({'schema': vfx.LEGACY_SCHEMA, 'textures': textures}))
    atlas = neutral / 'neutral' / 'atlas_core.png'
    atlas.write_bytes(b'\x89PNG fake atlas')
    (neutral / 'neutral' / 'atlas_puff.png').write_bytes(b'\x89PNG fake puff atlas')
    (neutral / 'neutral' / 'flipbooks.json').write_text(json.dumps({'schema': vfx.FLIPBOOK_SCHEMA, 'flipbooks': [
        {'id': 'core', 'file': 'neutral/atlas_core.png', 'frames': 2, 'fps': 16.0, 'loop': True,
         'frame_px': [256, 256], 'grid': {'cols': 2, 'rows': 1}},
        {'id': 'puff', 'file': 'neutral/atlas_puff.png', 'frames': 2, 'fps': 18.0, 'loop': False,
         'frame_px': [128, 128], 'grid': {'cols': 2, 'rows': 1}}]}))

    def files(p):
        return [{'path': str(f.relative_to(p)).replace('\\', '/'), 'sha256': _sha(f)} for f in p.rglob('*') if f.is_file()]
    pk_s = {'package': 'pkg_stock', 'profile': 'ue1_stock', 'path': str(stock), 'files': files(stock)}
    pk_n = {'package': 'pkg_neutral', 'profile': 'ue1_wotd3d11', 'path': str(neutral), 'files': files(neutral),
            'engine_neutral': {'file': 'neutral/flipbooks.json', 'sha256': _sha(neutral / 'neutral' / 'flipbooks.json')}}
    integ = root / 'integrations' / 'fx1'
    integ.mkdir(parents=True)
    (integ / 'delivery_manifest.json').write_text(json.dumps({
        'schema': vfx.DELIVERY_SCHEMA, 'contains_game_content': False, 'packages': [pk_s, pk_n],
        'source_approval': {'art_class': 'ART_APPROVED'}, 'derivative_review': 'PENDING',
        'licence': {'licence': 'LICENSING_REVIEW_REQUIRED'}}))
    if tamper:
        atlas.write_bytes(b'\x89PNG changed after delivery')
    return root / 'integrations'


SET = [dict(effect='fx1', stock='pkg_stock', neutral='pkg_neutral', group='APTest', base='APTest', anims=['core', 'puff'],
            tint=(1.0, 0.9, 0.8), desaturate=True)]


class VfxConvertTest(unittest.TestCase):
    def test_converts_and_pins(self):
        with tempfile.TemporaryDirectory() as t:
            root = Path(t)
            integ = _delivery(root)
            prov = vfx.convert(integ, root / 'assets', root / 'hd', SET)
            uc = (root / 'assets' / 'CoopVfxAP.uc').read_text()
            self.assertIn('#exec TEXTURE IMPORT NAME=APTest_core00 FILE=Textures\\ap_fx1_fx_core_00.bmp GROUP=APTest', uc)
            self.assertIn('APTest_core01', uc)
            ini = (root / 'hd' / 'WoTCoop.vfx.ini').read_text()
            self.assertIn('Sets=2', ini)
            self.assertIn('[Set0]', ini)
            self.assertIn('[Set1]', ini)     # numbered by set count (a line-count index broke the first M4.5 run)
            self.assertIn('Prefix=wotcoop.aptest.aptest_puff', ini)
            self.assertIn('Prefix=wotcoop.aptest.aptest_core', ini)
            self.assertIn('Frames=2', ini)
            self.assertIn('Desaturate=1', ini)
            self.assertEqual(prov['sets'][0]['licence'], 'LICENSING_REVIEW_REQUIRED')
            self.assertEqual(prov['sets'][0]['derivative_review'], 'PENDING')
            self.assertTrue((root / 'assets' / 'ap_fx1_fx_core_01.bmp').is_file())

    def test_refuses_changed_artifact(self):
        with tempfile.TemporaryDirectory() as t:
            root = Path(t)
            integ = _delivery(root, tamper=True)
            with self.assertRaises(vfx.VfxError):
                vfx.convert(integ, root / 'assets', root / 'hd', SET)

    def test_refuses_game_content(self):
        with tempfile.TemporaryDirectory() as t:
            root = Path(t)
            integ = _delivery(root)
            m = integ / 'fx1' / 'delivery_manifest.json'
            d = json.loads(m.read_text())
            d['contains_game_content'] = True
            m.write_text(json.dumps(d))
            with self.assertRaises(vfx.VfxError):
                vfx.convert(integ, root / 'assets', root / 'hd', SET)


if __name__ == '__main__':
    unittest.main()
