"""M4.6 D5: soft particles A/B (CoopTest=m46soft): the same scripted dust and smoke with SoftParticles on and off.

    python soft_m46.py run      # two listen sessions (owner's co-op profile; only SoftParticles differs)
    python soft_m46.py sheet    # -> private/m4_6/soft/soft-ab.jpg + crops
Run with PYTHONPATH=<repo>/tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import os
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from mouse_m46 import ini_keys  # noqa: E402

EV = (CACHE_DIR / 'evidence')
OUT = (CACHE_DIR / 'private/m4_6/soft')
TAGS = ['dust-a', 'dust-b', 'smoke-a', 'smoke-b', 'dust2-a', 'dust2-b', 'fixed']


def run():
    from wotlab.workcopy import WorkCopy
    env = dict(os.environ, PYTHONPATH=str(HERE.parents[1] / 'tools'))
    for on in ('True', 'False'):
        with ini_keys(WorkCopy(), {('WoTCoop.ini', 'WoTD3D11Drv.D3D11RenderDevice', 'SoftParticles'): on}):
            cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', f'm46-soft-{on.lower()}', '--mode', 'listen', '--clients', '0',
                   '--game', 'WoTCoop.CoopGame', '--server-packages', 'WoTCoop', '--host-class', 'WOTPawns.AesSedai',
                   '--extra', '?CoopTest=m46soft?TestPlayers=1?Source=saidar?Waves=1?FirstWave=300',
                   '--exit-after', '13', '--timeout', '90', '--coop-profile']
            subprocess.run(cmd, cwd=HERE.parents[1], capture_output=True, text=True, env=env)
        print(on, 'done', flush=True)


def sheet():
    OUT.mkdir(parents=True, exist_ok=True)
    runs = {k: sorted(sorted(EV.glob(f'*-m46-soft-{k}'))[-1].glob('*.png')) for k in ('true', 'false')}
    W, H = 960, 540
    img = Image.new('RGB', (2 * W, len(TAGS) * (H + 22)), (10, 10, 10))
    dr = ImageDraw.Draw(img)
    for i, t in enumerate(TAGS):
        for c, k in enumerate(('false', 'true')):
            if i < len(runs[k]):
                img.paste(Image.open(runs[k][i]).convert('RGB').resize((W, H)), (c * W, i * (H + 22) + 22))
            dr.text((c * W + 6, i * (H + 22) + 5), f'{t}  soft particles {"OFF" if k == "false" else "ON"}', fill=(235, 228, 215))
    img.save(OUT / 'soft-ab.jpg', quality=88)
    print(OUT / 'soft-ab.jpg', {k: len(v) for k, v in runs.items()})


if __name__ == '__main__':
    {'run': run, 'sheet': sheet}[sys.argv[1]]()
