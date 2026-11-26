"""Asset registry of the mod (Milestone 4) - provenance, licence, hashes and lineage of every asset
the mod uses or produces, in the fields AssetPipeline uses for imports (name, project, category,
source_provider, provider_metadata.source_class, licence, notes) so the catalogue can be imported
there later if the owner decides so. AssetPipeline itself cannot take this project today (fixed
project ids, frozen for features, its licence gate refuses franchise-derived content), so the
registry lives here.

Only metadata is written to the repository (docs/assets/registry.json); the files stay where they
are (generated build assets, private derivatives, OFL fonts and CC0 scans in the cache). Game-derived
captures are indexed separately in the private cache (captures.json), never in Git.

    python -m wotlab.assetregistry               # refresh docs/assets/registry.json + private captures index
"""

from __future__ import annotations

from wotpaths import CACHE_DIR
import hashlib
import json
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
CACHE = CACHE_DIR

SOURCES = [
    # (folder, glob, category, source_class, provider, licence, rights, lineage)
    # M4.1: the current build assets (python -m wotlab.coopui <dir>); M4's scratch copy is superseded
    (CACHE / 'build/coop-assets-m41', 'wotcoop_ui_*.bmp', 'ui', 'LOCAL_GENERATED', 'tools/wotlab/coopui.py',
     'original work (project)', 'OWNED', 'procedural numpy; fonts: OFL atlases'),
    (CACHE / 'build/coop-assets-m41', 'wotcoop_fx_*.bmp', 'vfx', 'LOCAL_GENERATED', 'tools/wotlab/onepower.py',
     'original work (project)', 'OWNED', 'procedural numpy (black-body white points)'),
    (CACHE / 'materials/fonts', '*/*.ttf', 'font', 'LICENSED_LIBRARY', 'Google Fonts (github.com/google/fonts)',
     'SIL Open Font License 1.1', 'OPEN', 'Cinzel (titles), EB Garamond (text)'),
    (CACHE / 'materials', 'polyhaven_*/*', 'material-scan', 'LICENSED_LIBRARY', 'Poly Haven', 'CC0',
     'OPEN', 'scan albedo/normal/height/roughness used as detail donors'),
    (CACHE / 'private/m4/remaster/HDTextures', '*', 'environment-material', 'LOCAL_GENERATED',
     'experiments/M4-coop/remaster_m4.py', 'derivative of proprietary game textures', 'PROPRIETARY_LOCAL_ONLY',
     'original WoT texture (working copy) + Poly Haven CC0 scan -> M3.2 scan-guided reconstruction'),
]


def sha256(p: Path) -> str:
    h = hashlib.sha256()
    with p.open('rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def collect(sources=SOURCES) -> list[dict]:
    out = []
    for folder, pattern, category, source_class, provider, licence, rights, lineage in sources:
        if not folder.exists():
            continue
        for p in sorted(folder.glob(pattern)):
            if not p.is_file():
                continue
            out.append({'name': p.name, 'project_id': 'wheel-of-time-community-mod', 'category': category,
                        'path': str(p).replace('\\', '/'), 'bytes': p.stat().st_size, 'sha256': sha256(p),
                        'source_provider': 'original' if source_class == 'LOCAL_GENERATED' else 'asset_library',
                        'provider_metadata': {'source_class': source_class, 'provider_name': provider},
                        'licence': {'declared_type': licence, 'rights': rights}, 'lineage': lineage,
                        'art_approval': 'PENDING_OWNER_REVIEW' if category in ('ui', 'vfx', 'environment-material') else 'n/a'})
    return out


def captures(evidence=CACHE / 'evidence', prefix='m4-') -> list[dict]:
    """Index of M4 in-game captures (private: game-derived images)."""
    rows = []
    for d in sorted(evidence.glob(f'*-{prefix}*')):
        shots = sorted(d.glob('*.png'))
        if shots:
            rows.append({'run': d.name, 'shots': len(shots), 'files': [s.name for s in shots],
                         'rights': 'PROPRIETARY_LOCAL_ONLY'})
    return rows


def main() -> int:
    reg = collect()
    out = REPO / 'docs' / 'assets' / 'registry.json'
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(json.dumps({'note': 'metadata only; files are not in Git', 'assets': reg}, indent=1) + '\n',
                   encoding='utf-8')
    cap = CACHE / 'private' / 'm4' / 'captures.json'
    cap.parent.mkdir(parents=True, exist_ok=True)
    cap.write_text(json.dumps(captures(), indent=1), encoding='utf-8')
    cap41 = CACHE / 'private' / 'm4_1' / 'captures.json'
    cap41.parent.mkdir(parents=True, exist_ok=True)
    cap41.write_text(json.dumps(captures(prefix='m41-'), indent=1), encoding='utf-8')
    by = {}
    for r in reg:
        by[r['category']] = by.get(r['category'], 0) + 1
    print(json.dumps({'registry': str(out), 'assets': len(reg), 'by_category': by, 'captures_index': str(cap)}, indent=1))
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
