"""M4.6 Track A: mouse in every menu (WoTCoop.CoopConsole), driven on the invisible desktop.

    python mouse_m46.py script [--res 1920x1080 ...]   # M46MouseTest: clicks/hover/wheel/right click through the
                                                        # console's own KeyEvent, at each window size
    python mouse_m46.py kbd                             # keyboard only, mouse layer off (comparison run)
    python mouse_m46.py winmouse [--res 1920x1080]      # real window messages (WM_MOUSEMOVE / WM_LBUTTONDOWN)
                                                        # posted to the game window: the WinDrv path
    python mouse_m46.py summary                         # PASS/FAIL table of the last runs -> private/m4_6/mouse.json

Every INI key the runs change is restored afterwards (also on failure). Run with PYTHONPATH=<repo>/tools.
"""
from __future__ import annotations

from wotpaths import CACHE_DIR
import argparse
import ctypes
import json
import re
import threading
import time
from contextlib import contextmanager
from ctypes import wintypes
from pathlib import Path

from wotlab import hiddendesktop, runner
from wotlab.workcopy import IniFile, WorkCopy

OUT = (CACHE_DIR / 'private/m4_6')
URL = 'WheelOfTime.wot?Game=WoTModM46.M46MouseTest'
ARGS = ['-ini=WoTCoop.ini', '-userini=WoTCoopUser.ini']
RES = ['1280x720', '1920x1080', '2560x1440']


@contextmanager
def ini_keys(wc: WorkCopy, changes: dict[tuple[str, str, str], str | None]):
    """changes: {(file, section, key): value}; previous values are put back (or the key removed)."""
    saved = []
    for (fname, sec, key), val in changes.items():
        ini = IniFile(wc.path('System', fname))
        saved.append((fname, sec, key, ini.get(sec, key)))
        if val is not None:
            ini.set(sec, key, val)
            ini.save()
    try:
        yield
    finally:
        for fname, sec, key, old in saved:
            ini = IniFile(wc.path('System', fname))
            if old is not None:
                ini.set(sec, key, old)
            else:
                for v in ini.get_all(sec, key):
                    ini.remove_multi(sec, key, v)
            ini.save()


def run(label: str, mode: str, res: str, extra: dict | None = None, timeout: float = 120,
        during=None) -> dict:
    wc = WorkCopy()
    w, h = res.split('x')
    changes = {('WoTCoop.ini', 'WinDrv.WindowsClient', 'WindowedViewportX'): w,
               ('WoTCoop.ini', 'WinDrv.WindowsClient', 'WindowedViewportY'): h,
               ('WoTCoop.ini', 'WoTModM46.M46MouseTest', 'Mode'): mode}
    changes.update(extra or {})
    ev = runner.new_evidence_dir(label)
    with ini_keys(wc, changes):
        t = None
        if during:
            t = threading.Thread(target=during, daemon=True)
            t.start()
        res_ = runner.run_game(wc, [URL, *ARGS], ev, timeout, label=label)
    lines = [l for l in res_.log_lines if 'M46MOUSE' in l or 'WOTMOD-COOP: mouse' in l]
    checks = [l.split('WOTMOD-M46MOUSE: ', 1)[1] for l in lines if 'M46MOUSE: PASS' in l or 'M46MOUSE: FAIL' in l]
    warn = [l for l in res_.log_lines if 'Accessed None' in l]
    out = {'label': label, 'mode': mode, 'res': res, 'evidence': str(ev), 'exit': res_.returncode,
           'checks': checks, 'pass': sum(c.startswith('PASS') for c in checks),
           'fail': sum(c.startswith('FAIL') for c in checks), 'accessed_none': len(warn),
           'accessed_none_where': sorted({re.sub(r'.*\(Function ([^)]*)\).*', r'\1', l) for l in warn}),
           'shots': [str(p) for p in res_.screenshots], 'log': lines}
    (ev / 'mouse.json').write_text(json.dumps(out, indent=1), encoding='utf-8')
    return out


# --- real window messages -------------------------------------------------------------------------------
WM_MOUSEMOVE, WM_LBUTTONDOWN, WM_LBUTTONUP = 0x0200, 0x0201, 0x0202


def find_window(timeout: float = 30.0) -> int | None:
    """The WoT window on the lab desktop."""
    user32 = ctypes.WinDLL('user32', use_last_error=True)
    user32.OpenDesktopW.restype = wintypes.HANDLE
    found: list[int] = []
    proc = ctypes.WINFUNCTYPE(wintypes.BOOL, wintypes.HWND, wintypes.LPARAM)

    def cb(hwnd, _):
        buf = ctypes.create_unicode_buffer(256)
        user32.GetClassNameW(hwnd, buf, 256)
        title = ctypes.create_unicode_buffer(256)
        user32.GetWindowTextW(hwnd, title, 256)
        if user32.IsWindowVisible(hwnd) and ('Unreal' in buf.value or 'Wheel' in title.value):
            found.append(hwnd)
        return True

    end = time.monotonic() + timeout
    while time.monotonic() < end:
        hd = user32.OpenDesktopW(hiddendesktop.DESKTOP_NAME, 0, False, 0x0040)   # DESKTOP_ENUMERATE
        if hd:
            user32.EnumDesktopWindows(hd, proc(cb), 0)
            user32.CloseDesktop(hd)
        if found:
            return found[0]
        time.sleep(0.5)
    return None


def post_path(points: list[tuple[int, int, bool]], viewport: tuple[int, int], start_delay: float = 6.0,
              log: list | None = None):
    """Move to each client point (x, y) and click when asked, ~1 s apart."""
    def go():
        user32 = ctypes.WinDLL('user32', use_last_error=True)
        hwnd = find_window()
        if log is not None:
            log.append(f'window {hwnd}')
        if not hwnd:
            return
        time.sleep(start_delay)
        # the game is DPI-unaware: its client area is in logical pixels (e.g. 1536x864 for a 1920x1080 viewport
        # at 125 %) and WinDrv maps message coordinates to viewport pixels - post logical coordinates
        rc = wintypes.RECT()
        user32.GetClientRect(hwnd, ctypes.byref(rc))
        sx, sy = viewport[0] / max(1, rc.right), viewport[1] / max(1, rc.bottom)
        if log is not None:
            log.append(f'client {rc.right}x{rc.bottom} viewport {viewport[0]}x{viewport[1]} scale {sx:.3f},{sy:.3f}')
        for x, y, click in points:
            x, y = int(round(x / sx)), int(round(y / sy))
            lp = (y << 16) | (x & 0xFFFF)
            for _ in range(3):
                user32.PostMessageW(hwnd, WM_MOUSEMOVE, 0, lp)
                time.sleep(0.05)
            if click:
                user32.PostMessageW(hwnd, WM_LBUTTONDOWN, 1, lp)
                time.sleep(0.05)
                user32.PostMessageW(hwnd, WM_LBUTTONUP, 0, lp)
            if log is not None:
                log.append(f'post {x},{y} click={click} t={time.monotonic():.1f}')
            time.sleep(1.2)
    return go


def cmd_script(a):
    res = []
    for r in a.res or RES:
        o = run(f'm46-mouse-{r}', 'script', r)
        print(r, 'pass', o['pass'], 'fail', o['fail'], 'accessed-none', o['accessed_none'], o['evidence'], flush=True)
        res.append(o)
    return res


def cmd_kbd(a):
    o = run('m46-mouse-kbd', 'kbd', '1920x1080',
            {('WoTCoopUser.ini', 'WoTCoop.CoopConsole', 'bMenuMouse'): 'False'})
    print('kbd accessed-none', o['accessed_none'], o['accessed_none_where'], o['evidence'], flush=True)
    return [o]


def cmd_winmouse(a):
    r = (a.res or ['1920x1080'])[0]
    w, h = (int(v) for v in r.split('x'))
    # main menu rows at 1080p were measured at x=767.., y=385 + 39 n (the console logs them per resolution);
    # points scale with the viewport: the original menu is fixed-pixel and centred
    cx, cy = w // 2, h // 2
    row = lambda i: (cx - 187 + 60, cy - 148 + 15 + 39 * i)    # viewport pixels, measured layout of the main menu
    pts = [(*row(i), False) for i in (0, 2, 4, 6)]
    pts += [(40, 40, False), (*row(1), False), (*row(1), True)]   # outside, then click Cooperative Survival
    pts += [(cx, int(h * 0.30), False)]
    log: list[str] = []
    o = run(f'm46-winmouse-{r}', 'winmouse', r, during=post_path(pts, (w, h), log=log), timeout=60)
    o['posted'] = log
    (Path(o['evidence']) / 'mouse.json').write_text(json.dumps(o, indent=1), encoding='utf-8')
    for l in o['log']:
        if 'win available' in l or 'mouse click' in l or 'mouse menu' in l:
            print(l.split('ScriptLog: ')[-1])
    print('\n'.join(log))
    return [o]


def cmd_summary(a):
    ev = (CACHE_DIR / 'evidence')
    latest = {}
    for p in sorted(ev.glob('*-m46-*mouse*/mouse.json')):
        o = json.loads(p.read_text(encoding='utf-8'))
        latest[o['label']] = {k: o[k] for k in ('mode', 'res', 'pass', 'fail', 'accessed_none', 'accessed_none_where', 'evidence', 'shots')}
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'mouse.json').write_text(json.dumps(latest, indent=1), encoding='utf-8')
    for k, v in latest.items():
        print(f"{k:28s} pass={v['pass']:3d} fail={v['fail']:2d} accessed-none={v['accessed_none']}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('cmd', choices=['script', 'kbd', 'winmouse', 'summary'])
    ap.add_argument('--res', nargs='*')
    a = ap.parse_args()
    {'script': cmd_script, 'kbd': cmd_kbd, 'winmouse': cmd_winmouse, 'summary': cmd_summary}[a.cmd](a)


if __name__ == '__main__':
    main()
