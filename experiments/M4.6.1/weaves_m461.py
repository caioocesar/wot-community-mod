"""M4.6.1 first-person weave composition: every weave cast in real play (CoopTest=m461weaves), first person then third
person, three screenshots at the gesture's phases. Sheets per Source and a comparison with the M4.6 captures of the
same weaves (experiments/M4.6/weaves_m46.py, kept in private/m4_6/weaves/).

    python weaves_m461.py run [--only saidin]
    python weaves_m461.py sheets          # -> private/m4_6_1/weaves/
"""
from __future__ import annotations

import argparse
import json

import m461lib as L

OUT = L.PRIVATE / 'weaves'


def run(only, label='m461-weaves'):
    for src in ('saidin', 'saidar'):
        if only and src not in only:
            continue
        d = L.run(f'{label}-{src}', 'm461weaves', src, 46, '?FirstWave=4?SpawnMin=700?SpawnMax=1400?Difficulty=0')
        print(src, d, flush=True)


def sheets(label='m461-weaves', out=OUT):
    out.mkdir(parents=True, exist_ok=True)
    res = {}
    for src in ('saidin', 'saidar'):
        d = L.latest(f'{label}-{src}')
        if not d:
            continue
        p = L.pairs(d)
        res[src] = {'evidence': str(d), 'script_errors': L.script_errors(d), 'shots': {k: str(v) for k, v in p.items()}}
        fp = [(f'{src} {k}', v) for k, v in p.items() if not k.startswith('tp-')]
        tp = [(f'{src} {k}', v) for k, v in p.items() if k.startswith('tp-')]
        if fp:
            L.sheet(fp, out / f'weaves-{src}-fp.jpg')
        if tp:
            L.sheet(tp, out / f'weaves-{src}-tp.jpg')
    (out / 'weaves.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    print({k: (len(v['shots']), v['script_errors']) for k, v in res.items()})


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['run', 'sheets'])
    ap.add_argument('--only', nargs='*')
    a = ap.parse_args()
    run(a.only) if a.cmd == 'run' else sheets()
