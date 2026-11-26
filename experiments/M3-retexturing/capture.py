"""Sequential, equivalent-camera game captures, restricted to the marked working copy.

Requires WoTModM3 compiled and the instrumented WoTD3D11Drv installed via wotlab profile.
Restores the working-copy INI and removes only the override created by this invocation.
"""
import argparse
import json
import os
import shutil
from pathlib import Path
from PIL import Image

from wotlab import runner
from wotlab.workcopy import WorkCopy
from workflow import safe_dir, save_json, digest, TEXTURE


def run(out, methods, width, height, probe=False, seconds=22, origin=None):
    wc=WorkCopy()
    target=wc.path('HDTextures',TEXTURE+'.png')
    if target.exists():
        raise RuntimeError('Existing override must be preserved; remove it from this experiment explicitly first')
    ini_path=wc.path('System','WoT.ini')
    ini_before=ini_path.read_bytes()
    old_env={k:os.environ.get(k) for k in ('WOT_GPU_TIMING','WOT_HD_MIP_PROBE')}
    os.environ['WOT_GPU_TIMING']='1'
    results={}
    owned_hash=None
    try:
        ini=wc.ini()
        for key,value in [('StartupFullscreen','False'),('WindowedViewportX',str(width)),('WindowedViewportY',str(height))]:
            ini.set('WinDrv.WindowsClient',key,value)
        ini.set('WoTD3D11Drv.D3D11RenderDevice','FPSLimit','120')
        ini.set('WoTD3D11Drv.D3D11RenderDevice','StatsEveryFrames','300')
        ini.save()
        for name in methods:
            if name != 'original':
                shutil.copy2(out/f'{name}.png',target)
                owned_hash=digest(target)
            if probe:
                os.environ['WOT_HD_MIP_PROBE']=TEXTURE
            else:
                os.environ.pop('WOT_HD_MIP_PROBE',None)
            label=f'm3-{name}-{width}x{height}'+('-mip-probe' if probe else '')+f'-{seconds}s'
            ev=runner.new_evidence_dir(label)
            print(f'Running {label} -> {ev}',flush=True)
            url=f'Arena_05?Game=WoTModM3.MaterialGame?ExitAfter={seconds}'
            if origin:
                url += f'?ViewX={origin[0]}?ViewY={origin[1]}?ViewZ={origin[2]}?ViewYaw={int(origin[3])}'
            result=runner.run_game(wc,[url,'-nosound'],ev,seconds+40,label=label)
            log='\n'.join(result.log_lines)
            observed_sizes=[]
            for shot in result.screenshots:
                with Image.open(shot) as image:
                    observed_sizes.append(list(image.size))
            entry={'evidence':str(ev),'returncode':result.returncode,'timed_out':result.timed_out,
                   'wall_seconds':result.seconds,'resolution':[width,height],
                   'observed_screenshot_sizes':observed_sizes,
                   'source':TEXTURE,'override_sha256':None if name=='original' else digest(target),
                   'gpu_timing_enabled':True,'mip_diagnostic':probe,
                   'screenshots':[str(x) for x in result.screenshots],
                   'renderer': [x for x in result.log_lines if 'WOTD3D11:' in x],
                   'cameras':[x for x in result.log_lines if 'WOTMOD-M3: pose=' in x],
                   'game_perf':[x for x in result.log_lines if 'WOTMOD-M3: perf' in x]}
            if not entry['cameras'] or result.returncode != 0 or result.timed_out:
                save_json(ev/'run.json',entry)
                raise RuntimeError(f'Capture failed: {ev}')
            if not observed_sizes or any(size!=[width,height] for size in observed_sizes):
                raise RuntimeError(f'Missing screenshot or unexpected actual resolution: {ev}')
            if name!='original' and f'HD override {TEXTURE} 2048x2048' not in log:
                raise RuntimeError(f'Override not observed: {ev}')
            save_json(ev/'run.json',entry)
            results[name]=entry
            if name!='original':
                if digest(target)!=owned_hash:
                    raise RuntimeError('Override changed concurrently; leaving it intact')
                target.unlink()
                owned_hash=None
            save_json(out/f'captures-{width}x{height}{"-probe" if probe else ""}-{seconds}s.json',results)
            print(f'{name}: exit={result.returncode}, shots={len(result.screenshots)}',flush=True)
    finally:
        if target.exists() and owned_hash is not None and digest(target)==owned_hash:
            target.unlink()
        ini_path.write_bytes(ini_before)
        for k,v in old_env.items():
            if v is None: os.environ.pop(k,None)
            else: os.environ[k]=v


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out',type=Path,required=True)
    p.add_argument('--methods',nargs='+',choices=['original','A','A2','B','B2','C'],default=['original','A','B','C'])
    p.add_argument('--width',type=int,default=1920)
    p.add_argument('--height',type=int,default=1080)
    p.add_argument('--seconds',type=int,default=22)
    p.add_argument('--probe',action='store_true')
    p.add_argument('--origin',type=float,nargs=4,metavar=('X','Y','Z','YAW'))
    a=p.parse_args()
    run(safe_dir(a.out),a.methods,a.width,a.height,a.probe,a.seconds,a.origin)
