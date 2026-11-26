"""wotlab.strands (M4.6): AssetPipeline strand sets -> the WoTD3D11Drv strand file (synthetic sets only)."""
import hashlib
import json
import struct
import tempfile
import unittest
from pathlib import Path

from wotlab import strands


def synthetic(set_id, K=3, S=2, P=4, loop=False):
    keys = lambda s: [{'p': [[float(i), float(s), float(k)] for i in range(P)], 'w': [0.5] * P, 'o': 1.0, 'h': 1.0, 't': 0.0} for k in range(K)]
    dur = (K - (0 if loop else 1)) / 10.0
    return {'schema': strands.SET_SCHEMA, 'set_id': set_id, 'version': 1, 'composition': 'arc', 'style': 'fluid',
            'frame': {'forward': '+X', 'up': '+Z', 'units': 'cm'}, 'timing': {'duration_s': dur, 'key_rate_hz': 10, 'keys': K, 'loop': loop},
            'sampling': {'strands': S, 'points': P}, 'material': {'intensity': 2.0, 'depth_fade_cm': 19.05},
            'strands': [{'id': f's{s}', 'color_linear': [1, 1, 1], 'phase': 0.5, 'keys': keys(s)} for s in range(S)],
            'licensing': {'state': 'LICENSING_REVIEW_REQUIRED', 'contains_game_content': False}}


class StrandTests(unittest.TestCase):
    def test_validate_accepts_and_refuses(self):
        d = synthetic('strand_shared_x_v001')
        self.assertEqual(strands.validate(d), [])
        bad = json.loads(json.dumps(d))
        bad['strands'][0]['keys'][1]['t'] = 0.8
        bad['strands'][0]['keys'][1]['h'] = 0.2
        self.assertTrue(strands.validate(bad))
        bad = json.loads(json.dumps(d))
        bad['licensing']['contains_game_content'] = True
        self.assertTrue(strands.validate(bad))
        bad = json.loads(json.dumps(d))
        bad['frame']['units'] = 'm'
        self.assertTrue(strands.validate(bad))

    def test_pack_layout_matches_the_renderer(self):
        d = synthetic('strand_shared_x_v001', K=3, S=2, P=4)
        blob = strands.pack([(7, 'x', d)])
        self.assertEqual(blob[:8], b'WOTSTRD2')
        n, nf = struct.unpack_from('<2I', blob, 8)
        self.assertEqual((n, nf), (1, 3 * 2 * 4 + 3 * 2 + 2))
        rec = struct.unpack_from('<32s4I2fI8f3I', blob, 16)
        self.assertEqual(rec[1:5], (7, 3, 2, 4))
        pts, keys, meta = rec[-3:]
        self.assertEqual((pts, keys, meta), (0, 24, 30))
        x = struct.unpack_from('<4f', blob, 16 + 152 + 16 * 5)    # key 0, strand 1, point 1
        self.assertAlmostEqual(x[0], 1 / strands.CM_PER_UU, 5)
        self.assertAlmostEqual(x[1], 1 / strands.CM_PER_UU, 5)
        self.assertAlmostEqual(rec[14], 10.0, 4)                  # material[6]: depth fade 19.05 cm -> 10 units
        self.assertEqual(len(blob), 16 + 152 + nf * 16)

    def test_filaments_block_is_packed(self):
        # M4.7.1: the filaments/1 block -> 12 floats after the version-1 record (spread converted to world units)
        d = synthetic('strand_shared_x_v001')
        d['filaments'] = {'count': 6, 'spread_cm': 1.905, 'twist_turns': 1.5, 'twist_rate': 1.0, 'wander': 0.7, 'wander_freq': 2.0,
                          'wander_rate': 2.0, 'width_ratio': 0.4, 'opacity_ratio': 0.5}
        self.assertEqual(strands.validate(d), [])
        fil = struct.unpack_from('<12f', strands.pack([(1, 'x', d)]), 16 + 104)
        self.assertEqual(fil[0], 6.0)
        self.assertAlmostEqual(fil[1], 1.0, 5)
        self.assertAlmostEqual(fil[8], 0.5, 5)
        plain = struct.unpack_from('<12f', strands.pack([(1, 'x', synthetic('strand_shared_y_v001'))]), 16 + 104)
        self.assertEqual((plain[0], plain[7], plain[8]), (1.0, 1.0, 1.0))
        d['filaments']['count'] = 40
        self.assertTrue(strands.validate(d))

    def test_delivery_pins_and_tamper(self):
        with tempfile.TemporaryDirectory() as t:
            t = Path(t)
            sets = []
            for pid, (fam, _) in strands.PATTERNS.items():
                p = t / f'{fam}_v001' / 'strand_set.json'
                p.parent.mkdir()
                p.write_text(json.dumps(synthetic(f'{fam}_v001')), encoding='utf-8')
                sets.append({'set_id': f'{fam}_v001', 'path': f'{fam}_v001/strand_set.json',
                             'sha256': hashlib.sha256(p.read_bytes()).hexdigest()})
            man = t / 'delivery_manifest.json'
            man.write_text(json.dumps({'schema': strands.DELIVERY_SCHEMA, 'root': str(t), 'contains_game_content': False, 'sets': sets}))
            prov = strands.convert(t / 'hd', delivery=man)
            self.assertEqual(len(prov['patterns']), len(strands.PATTERNS))
            self.assertTrue((t / 'hd' / 'WoTCoop.strands.bin').is_file())
            first = t / sets[0]['path']
            first.write_text(first.read_text().replace('0.5', '0.6'), encoding='utf-8')
            with self.assertRaises(strands.StrandError):
                strands.convert(t / 'hd2', delivery=man)

    def test_two_deliveries_split_the_patterns(self):
        # M4.6.1: the M4.6 sets and the v002 gestures come from two pinned deliveries; neither alone is complete
        with tempfile.TemporaryDirectory() as t:
            t = Path(t)
            mans = []
            for part, pids in (('a', [p for p in strands.PATTERNS if p <= 16]), ('b', [p for p in strands.PATTERNS if p > 16])):
                sets = []
                for pid in pids:
                    fam = strands.PATTERNS[pid][0]
                    p = t / part / f'{fam}_v001' / 'strand_set.json'
                    p.parent.mkdir(parents=True)
                    p.write_text(json.dumps(synthetic(f'{fam}_v001')), encoding='utf-8')
                    sets.append({'set_id': f'{fam}_v001', 'path': f'{fam}_v001/strand_set.json',
                                 'sha256': hashlib.sha256(p.read_bytes()).hexdigest()})
                man = t / f'{part}.json'
                man.write_text(json.dumps({'schema': strands.DELIVERY_SCHEMA, 'root': str(t / part), 'contains_game_content': False, 'sets': sets}))
                mans.append(man)
            self.assertGreater(len(strands.PATTERNS), 16)
            with self.assertRaises(strands.StrandError):
                strands.convert(t / 'hd0', delivery=mans[0])
            prov = strands.convert(t / 'hd', delivery=mans)
            self.assertEqual(len(prov['patterns']), len(strands.PATTERNS))
            self.assertTrue(all(p['pinned'] for p in prov['patterns'].values()))


if __name__ == '__main__':
    unittest.main()
