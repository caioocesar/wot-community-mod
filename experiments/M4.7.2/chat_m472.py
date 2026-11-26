"""M4.7.2 chat and slash commands in play.

    python chat_m472.py solo | mp | report      # report -> private/m4_7_2/chat.json + the dashboard gallery wot-m4.7.2
solo: CoopTest=m472solo (the real keyboard path: Enter, typing, Tab, Up, Escape; command errors; screenshots at 2560x1440).
mp:   CoopTest=m472mp, dedicated server + 4 loopback clients (delivery, team, whisper, circle, rate limit, injection attempts).
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import datetime as dt
import json
import re
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / 'M4.6.1'))
sys.path.insert(0, str(HERE.parent / 'M4.1-coop'))
import m461lib as L  # noqa: E402
import gallery_m41 as g  # noqa: E402

OUT = (CACHE_DIR / 'private/m4_7_2')
EV = (CACHE_DIR / 'evidence')


def solo():
    print(L.run('m472-solo', 'm472solo', 'saidar', 30, '?FirstWave=60'), flush=True)


def res():
    sys.path.insert(0, str(HERE.parent / 'M4.6'))
    from mouse_m46 import ini_keys
    from wotlab.workcopy import WorkCopy
    wc = WorkCopy()
    for w, h in (('1280', '720'), ('1920', '1080')):
        ch = {('WoTCoop.ini', 'WinDrv.WindowsClient', 'WindowedViewportX'): w, ('WoTCoop.ini', 'WinDrv.WindowsClient', 'WindowedViewportY'): h}
        with ini_keys(wc, ch):
            print(L.run(f'm472-solo-{w}', 'm472solo', 'saidar', 30, '?FirstWave=60'), flush=True)


def mp():
    cmd = [sys.executable, '-m', 'wotlab', 'mp', '--label', 'm472-mp', '--mode', 'dedicated', '--game', 'WoTCoop.CoopGame',
           '--server-packages', 'WoTCoop', '--clients', '4',
           '--client-classes', 'WOTPawns.AesSedai', 'WOTPawns.AesSedai', 'WOTPawns.Forsaken', 'WOTPawns.Forsaken',
           '--client-options', '?Source=saidar', '?Source=saidar', '?Source=saidin', '?Source=saidin',
           '--extra', '?CoopTest=m472mp?FirstWave=120', '--exit-after', '44', '--timeout', '130', '--coop-profile']
    subprocess.run(cmd, cwd=HERE.parents[1], capture_output=True, text=True)
    print(L.latest('m472-mp'), flush=True)


def lines(t: str, pat: str) -> list[str]:
    return re.findall(pat, t)


def report():
    OUT.mkdir(parents=True, exist_ok=True)
    res = {}
    d = L.latest('m472-solo')
    if d:
        t = (d / 'host.log').read_text(encoding='latin-1', errors='replace')
        res['solo'] = {'evidence': str(d), 'script_errors': L.script_errors(d),
                       'before': lines(t, r'm472 before typing (.*)'), 'after': lines(t, r'm472 after typing (.*)'),
                       'escape': lines(t, r'm472 escape (.*)'), 'chat_lines': lines(t, r'chat line kind=(\d) who=(\S*) : (.*)'),
                       'commands': lines(t, r'chat command (.*)'), 'refused': lines(t, r'cast refused for Host: (.*)'),
                       'console_exit': 'Exit: Exiting.' in t.split('m472 escape')[-1][:2000] if 'm472 escape' in t else None}
        p = L.pairs(d)
        res['solo']['shots'] = {k: str(v) for k, v in p.items()}
        items = [(k, p[k]) for k in ('chat-typing-a', 'chat-complete-a', 'chat-history-a', 'chat-closed', 'chat-faded') if k in p]
        if items:
            L.sheet(items, OUT / 'chat-solo.jpg', cols=2, w=960)
    d = L.latest('m472-mp')
    if d:
        srv = (d / 'server.log').read_text(encoding='latin-1', errors='replace')
        res['mp'] = {'evidence': str(d), 'server_errors': len(re.findall(r'Accessed None|ScriptWarning', srv)),
                     'delivered': lines(srv, r'chat (\S+) channel=(\d) to (\d+)'), 'whispers': lines(srv, r'chat whisper (\S+) -> (\S+)'),
                     'circle': lines(srv, r'(forms a circle|joins the circle|circle .* formed|accepts)'), 'clients': {}}
        for f in sorted(d.glob('client*.log')):
            t = f.read_text(encoding='latin-1', errors='replace')
            res['mp']['clients'][f.stem] = {'errors': len(re.findall(r'Accessed None|ScriptWarning', t)),
                                             'lines': len(lines(t, r'chat line kind=')), 'summary': lines(t, r'm472 lines (.*)'),
                                             'too_fast': len(lines(t, r'too fast')), 'kinds': sorted(set(lines(t, r'chat line kind=(\d)')))}
    (OUT / 'chat.json').write_text(json.dumps(res, indent=1), encoding='utf-8')
    print(json.dumps({k: {kk: vv for kk, vv in v.items() if kk not in ('chat_lines', 'shots')} for k, v in res.items()}, indent=1)[:4000])
    gallery()


def gallery():
    g.OUT = (CACHE_DIR / 'private/galleries/wot-m4.7.2')
    g.IMG = g.OUT / 'img'
    g.OUT.mkdir(parents=True, exist_ok=True)
    items = []
    d = L.latest('m472-solo')
    caps = {'chat-typing-a': 'Enter opened the chat; "1 8 v g q" typed - nothing cast, no light, the camera unchanged (see the log numbers).',
            'chat-complete-a': 'Tab completion: /ca -> /cast, then the weaves that fit "fi" listed as a hint.',
            'chat-history-a': 'Up: the last line sent comes back.', 'chat-closed': 'Closed: the last lines stay a moment, fading.',
            'chat-faded': '12 s later: faded away, the HUD clear.'}
    if d:
        p = L.pairs(d)
        for k, c in caps.items():
            if k in p:
                items.append(g.item(p[k], c, ['M4.7.2', 'chat']))
    for w in ('1280', '1920'):
        d2 = L.latest(f'm472-solo-{w}')
        if d2:
            p2 = L.pairs(d2)
            for k in ('chat-typing-a', 'chat-history-a'):
                if k in p2:
                    items.append(g.item(p2[k], f'{w} wide: {caps[k]}', ['M4.7.2', 'chat', w]))
    secs = [{'title': '1. The chat (bottom left) and its commands',
             'text': 'Translucent, fades when closed, darker when open; channel colours (team, whisper, circle, system, waves); slash commands '
                     'through an explicit registry - never console text. PENDING_OWNER_REVIEW.', 'items': items}] if items else []
    manifest = {'schema': 'evidence-gallery/1', 'id': 'wot-m4.7.2', 'source_project': 'Wheel of Time Community Mod (external, not an AssetPipeline project)',
                'title': 'Wheel of Time mod - Milestone 4.7.2 (multiplayer chat and slash commands)',
                'subtitle': 'In-game, WoTD3D11Drv, invisible desktop; updated after every capture set.',
                'generated_at': dt.datetime.now().astimezone().isoformat(timespec='seconds'),
                'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_status': 'PENDING_OWNER_REVIEW', 'sections': secs}
    (g.OUT / 'gallery.json').write_text(json.dumps(manifest, indent=1, ensure_ascii=False), encoding='utf-8')
    g.write_html(manifest)
    print('gallery', sum(len(s['items']) for s in secs))


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['solo', 'res', 'mp', 'report'])
    a = ap.parse_args()
    {'solo': solo, 'res': res, 'mp': mp, 'report': report}[a.cmd]()
