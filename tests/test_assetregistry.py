"""Milestone 4 asset registry (synthetic folders)."""
import hashlib
import tempfile
import unittest
from pathlib import Path

from wotlab import assetregistry as ar


class AssetRegistryTest(unittest.TestCase):
    def test_collect_records_provenance_and_hash(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            (root / 'ui').mkdir()
            f = root / 'ui' / 'wotcoop_ui_panel.bmp'
            f.write_bytes(b'BMtest')
            (root / 'ui' / 'other.txt').write_text('x')
            rows = ar.collect([(root / 'ui', 'wotcoop_ui_*.bmp', 'ui', 'LOCAL_GENERATED', 'coopui',
                                'original work (project)', 'OWNED', 'procedural')])
            self.assertEqual(len(rows), 1)
            r = rows[0]
            self.assertEqual(r['sha256'], hashlib.sha256(b'BMtest').hexdigest())
            self.assertEqual(r['source_provider'], 'original')
            self.assertEqual(r['provider_metadata']['source_class'], 'LOCAL_GENERATED')
            self.assertEqual(r['art_approval'], 'PENDING_OWNER_REVIEW')

    def test_missing_folder_is_skipped(self):
        self.assertEqual(ar.collect([(Path('Z:/does/not/exist'), '*', 'ui', 'LOCAL_GENERATED', 'x', 'y', 'z', 'w')]), [])

    def test_captures_index(self):
        with tempfile.TemporaryDirectory() as d:
            ev = Path(d)
            (ev / '20261015-000000-m4-ui').mkdir()
            (ev / '20261015-000000-m4-ui' / 'Shot0001.png').write_bytes(b'')
            (ev / '20261015-000000-m3-old').mkdir()
            rows = ar.captures(ev)
            self.assertEqual([r['run'] for r in rows], ['20261015-000000-m4-ui'])
            self.assertEqual(rows[0]['rights'], 'PROPRIETARY_LOCAL_ONLY')


if __name__ == '__main__':
    unittest.main()
