"""Read-only use of an existing portable ComfyUI runtime; no install or model downloads.

Check nvidia-smi and other project jobs BEFORE launching. Stop this server before game
performance captures. Its foreground process is intentional; no visible GUI is opened.
"""
import argparse
import os
import socket
import subprocess
from pathlib import Path

from workflow import safe_dir


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--runtime',type=Path,required=True,help='Existing ComfyUI_windows_portable')
    p.add_argument('--cache',type=Path,required=True,help='Private WoT cache root')
    a=p.parse_args()
    runtime=a.runtime.resolve()
    cache=safe_dir(a.cache)
    try:
        with socket.create_connection(('127.0.0.1',8189),timeout=1):
            raise SystemExit('Port 8189 already used; refusing to disrupt another job')
    except OSError:
        pass
    env=os.environ.copy()
    for var,sub in [('HF_HOME','hf'),('TORCH_HOME','torch'),('TEMP','temp'),('TMP','temp'),('XDG_CACHE_HOME','xdg')]:
        env[var]=str(safe_dir(cache/sub))
    env['PYTHONDONTWRITEBYTECODE']='1'
    config=cache/'m3-models.yaml'
    models=safe_dir(cache.parent/'models')
    config.write_text('wot_m3:\n    base_path: '+models.as_posix()+'\n    upscale_models: .\n',encoding='utf-8')
    args=[str(runtime/'python_embeded/python.exe'),'-s',str(runtime/'ComfyUI/main.py'),
          '--listen','127.0.0.1','--port','8189','--disable-all-custom-nodes','--disable-auto-launch',
          '--extra-model-paths-config',str(config)]
    for flag,sub in [('output','out'),('input','in'),('temp','temp'),('user','user')]:
        args += [f'--{flag}-directory',str(safe_dir(cache/sub))]
    raise SystemExit(subprocess.call(args,cwd=runtime,env=env))
