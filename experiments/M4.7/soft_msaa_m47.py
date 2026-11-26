"""M4.7 soft particles with MSAA 4x: the M4.6 fixed rig (CoopTest=m46soft: a large glow sprite half sunk into the floor,
dust and smoke) with SoftParticles on and off, both under AntialiasMode=MSAA_4x. Before M4.7, soft particles were off with
MSAA. python soft_msaa_m47.py run|sheet   (PYTHONPATH=<repo>/tools)"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import os
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.6'))
from mouse_m46 import ini_keys  # noqa: E402

EV = (CACHE_DIR / 'evidence')
OUT = (CACHE_DIR / 'private/m4_7/soft')


def run():
    from wotlab.workcopy import WorkCopy
    env = dict(os.environ, PYTHONPATH=str(HERE.parents[1] / 'tools'))
    for on in ('True', 'False'):
        keys = {('WoTCoop.ini', 'WoTD3D11Drv.D3D11RenderDevice', 'SoftParticles'): on,
                ('WoTCoop.ini', 'WoTD3D11Drv.D3D11RenderDevice', 'AntialiasMode'): 'MSAA_4x'}
        with ini_keys(WorkCopy(), keys):
            cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', f'm47-softmsaa-{on.lower()}', '--mode', 'listen', '--clients', '0',
                   '--game', 'WoTCoop.CoopGame', '--server-packages', 'WoTCoop', '--host-class', 'WOTPawns.AesSedai',
                   '--extra', '?CoopTest=m46soft?TestPlayers=1?Source=saidar?Waves=1?FirstWave=300',
                   '--exit-after', '13', '--timeout', '90', '--coop-profile']
            subprocess.run(cmd, cwd=HERE.parents[1], capture_output=True, text=True, env=env)
        print(on, 'done', flush=True)


def sheet():
    OUT.mkdir(parents=True, exist_ok=True)
    a = sorted(sorted(EV.glob('*-m47-softmsaa-false'))[-1].glob('*.png'))[-1]
    b = sorted(sorted(EV.glob('*-m47-softmsaa-true'))[-1].glob('*.png'))[-1]
    W, H = 960, 540
    img = Image.new('RGB', (2 * W, H + 26), (10, 10, 10))
    dr = ImageDraw.Draw(img)
    for c, (f, t) in enumerate(((a, 'MSAA 4x, soft particles OFF (as every MSAA frame before M4.7)'), (b, 'MSAA 4x, soft particles ON (M4.7)'))):
        img.paste(Image.open(f).convert('RGB').resize((W, H), Image.LANCZOS), (c * W, 26))
        dr.text((c * W + 8, 7), t, fill=(235, 228, 215))
    img.save(OUT / 'soft-msaa-fixed.jpg', quality=90)
    print(OUT / 'soft-msaa-fixed.jpg')


if __name__ == '__main__':
    {'run': run, 'sheet': sheet}[sys.argv[1]]()
