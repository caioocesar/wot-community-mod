"""M3.3 Track A: renderer scalability (profiling, light selection, texture loading, stress).

    python track_a33.py regression     # new DLL vs the M3.2 DLL (no descriptor; C2 review config)
    python track_a33.py profile        # A1 baseline/after: representative scenes, 60 s each
    python track_a33.py loading        # A3 load stalls: PNG sync / PNG async / DDS (BC7+BC5) async
    python track_a33.py stress         # A4: 1/10/50/100 synthetic materials
Run with PYTHONPATH=<repo>/tools. Outputs: <cache>/private/m3_3.
"""
from __future__ import annotations

import argparse
import re
import shutil
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import common33 as c  # noqa: E402


def regression(args):
    poses = c.regression_poses()
    base = c.cap.run('m33-reg-m32dll', poses, dll=c.M32_DLL)
    new = c.cap.run_checked('m33-reg-newdll', poses, base, dll=c.NEW_DLL)
    env = {'WOT_FILL_LIGHT': c.FILL_M32}
    base_c2 = c.cap.run_checked('m33-reg-m32dll-c2', poses, base, files=c.c2_material(), env=env, dll=c.M32_DLL)
    new_c2 = c.cap.run_checked('m33-reg-newdll-c2', poses, base, files=c.c2_material(), env=env, dll=c.NEW_DLL)
    sync_c2 = c.cap.run_checked('m33-reg-newdll-c2-sync', poses, base, files=c.c2_material(), env=env, dll=c.NEW_DLL,
                                ini={'AsyncTextureLoading': 'False'})
    report = {'runs': [base, new, base_c2, new_c2, sync_c2], 'diff': {}}
    for name in base['shots']:
        report['diff'][name] = {
            'no-descriptor new vs m32': c.image_diff(base['shots'][name], new['shots'][name]),
            'C2 review config new(async) vs m32': c.image_diff(base_c2['shots'][name], new_c2['shots'][name]),
            'C2 review config new(sync) vs m32': c.image_diff(base_c2['shots'][name], sync_c2['shots'][name]),
        }
    c.save('regression.json', report)
    for k, v in report['diff'].items():
        print(k, {t: (d['identical'], d['max_abs'], d['pixels_over_8']) for t, d in v.items()})


# ------------------------------------------------------------------------------- A1 / A2
def steady(label, seconds=40, files=None, env=None, ini=None, dll=None, pose='gameplay'):
    st = [p for p in c.regression_poses() if p['name'] == pose]
    env = dict(env or {})
    env.setdefault('WOT_GPU_TIMING', '1')
    env.setdefault('WOT_GPU_TIMING_EVERY', '1')
    e = c.cap.run(label, st, files=files, env=env, ini=ini, dll=dll or c.NEW_DLL, settle=seconds)
    out = c.perf_summary(e)
    out['label'] = label
    print(label, {k: out.get(k) for k in ('fps', 'frame_p99', 'cpu_p50', 'cpu_p99', 'gpu_p50', 'gpu_p99', 'gpu_memory_mb',
                                         'nm_cpu_ms', 'light_select_ms', 'spikes')}, flush=True)
    return out


def flat_all(out_dir=c.SCRATCH / 'flat'):
    """Flat normal map on every BSP texture (@all): the M3.2 worst case for light selection."""
    import numpy as np
    from PIL import Image
    out_dir.mkdir(parents=True, exist_ok=True)
    f = out_dir / 'flat_normal.png'
    if not f.exists():
        a = np.zeros((512, 512, 3), np.uint8)
        a[..., 0] = a[..., 1] = 128
        a[..., 2] = 255
        Image.fromarray(a).save(f)
    return {'@all.material.ini': c.descriptor_text(Normal='flat_normal.png', Relief='1.0'), 'flat_normal.png': f}


def profile(args):
    s = args.seconds
    res = {
        'original (new DLL)': steady('m33-prof-original', s),
        'all-BSP NM, M3.2 DLL': steady('m33-prof-allnm-m32', s, files=flat_all(), dll=c.M32_DLL),
        'all-BSP NM, new DLL': steady('m33-prof-allnm-new', s, files=flat_all()),
        'C2 review config + M3.2 fill, new DLL': steady('m33-prof-c2', s, files=c.c2_material(), env={'WOT_FILL_LIGHT': c.FILL_M32}),
        'moonlight (BSP+meshes, shadows), new DLL': steady('m33-prof-moon', s, ini={'MoonLight': 'True'}),
        'all-BSP NM + moonlight, new DLL': steady('m33-prof-allnm-moon', s, files=flat_all(), ini={'MoonLight': 'True'}),
    }
    c.save('profile.json', res)


# ------------------------------------------------------------------------------- A3
def c2_dds_dir():
    """C2 maps copied under their HDTextures names (mtime kept) with baked BC7/BC5 caches."""
    import shutil
    from wotlab import texcache
    d = c.SCRATCH / 'c2dds'
    d.mkdir(parents=True, exist_ok=True)
    for src, name, kind, fmt in ((c.M32_CAND / 'C2.albedo.png', 'M32_C2.albedo.png', 'albedo', 'bc7'),
                                 (c.M32_CAND / 'C2.normal.png', 'M32_C2.normal.png', 'normal', 'bc5')):
        dst = d / name
        if not dst.exists():
            shutil.copy2(src, dst)
        if not dst.with_suffix('.dds').exists():
            print(texcache.bake(dst, kind, fmt))
    return d


def loading(args):
    d = c2_dds_dir()
    png = c.c2_material(albedo_src=d / 'M32_C2.albedo.png', normal_src=d / 'M32_C2.normal.png')
    dds = dict(png)
    dds['M32_C2.albedo.dds'] = d / 'M32_C2.albedo.dds'
    dds['M32_C2.normal.dds'] = d / 'M32_C2.normal.dds'
    conds = {'M3.2 DLL (PNG, synchronous)': dict(files=png, dll=c.M32_DLL),
             'PNG, synchronous': dict(files=png, ini={'AsyncTextureLoading': 'False'}),
             'PNG, background': dict(files=png),
             'DDS BC7+BC5, synchronous': dict(files=dds, ini={'AsyncTextureLoading': 'False'}),
             'DDS BC7+BC5, background': dict(files=dds)}
    res = {}
    for name, kw in conds.items():
        for rep in (1, 2):
            tag = name.split(',')[0].split(' (')[0].replace(' ', '').replace('.', '') + ('-sync' if 'synchronous' in name else '-bg')
            out = steady(f'm33-load-{tag}-{rep}', 12, **kw)
            out['load_lines'] = [l for l in out.pop('loads')]
            res[f'{name} #{rep}'] = out
    c.save('loading.json', res)


# ------------------------------------------------------------------------------- A4
def stress_files(n, dds=True, albedo_textures=()):
    import synthetic
    bases = synthetic.bases()
    files = {}
    for i in range(n):
        n_png, _ = bases[i % len(bases)]
        files[f'Stress.M{i:03d}.material.ini'] = c.descriptor_text(Normal=f'stress_n_{i:03d}.png', NormalConvention='OpenGL',
                                                                 Relief='1.0', ReliefAmbient='0.45')
        files[f'stress_n_{i:03d}.png'] = n_png
        if dds:
            files[f'stress_n_{i:03d}.dds'] = n_png.with_suffix('.dds')
    for k, tex in enumerate(albedo_textures):
        _, a_png = bases[k % len(bases)]
        files[f'{tex}.png'] = a_png
        if dds:
            files[f'{tex}.dds'] = a_png.with_suffix('.dds')
    return files


def stress(args):
    import json
    s = args.seconds
    survey = json.loads((c.OUT / 'texture-survey.json').read_text())['textures']
    textures = [t.split(' ')[0] for t in survey]
    env = {'WOT_NM_STRESS': '1'}
    res = {'baseline (no materials)': steady('m33-stress-0', s)}
    for n in (1, 10, 50, 100):
        res[f'{n} materials (BC5 DDS, background)'] = steady(f'm33-stress-{n}', s, files=stress_files(n), env=env)
    res['100 materials, PNG only (background)'] = steady('m33-stress-100-png', s, files=stress_files(100, dds=False), env=env)
    res['100 materials, PNG only (synchronous)'] = steady('m33-stress-100-png-sync', s, files=stress_files(100, dds=False), env=env,
                                                          ini={'AsyncTextureLoading': 'False'})
    res[f'100 materials + {len(textures)} HD albedo overrides (BC7/BC5 DDS)'] = steady(
        'm33-stress-100-albedo', s, files=stress_files(100, albedo_textures=textures), env=env)
    res[f'100 materials + {len(textures)} HD albedo + moonlight'] = steady(
        'm33-stress-100-albedo-moon', s, files=stress_files(100, albedo_textures=textures), env=env, ini={'MoonLight': 'True'})
    c.save('stress.json', res)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['regression', 'profile', 'loading', 'stress'])
    ap.add_argument('--seconds', type=int, default=40)
    a = ap.parse_args()
    {'regression': regression, 'profile': profile, 'loading': loading, 'stress': stress}[a.cmd](a)


if __name__ == '__main__':
    main()
