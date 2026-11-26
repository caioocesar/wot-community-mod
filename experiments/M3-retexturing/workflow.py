"""Reproducible local M3 experiments. Run with PYTHONPATH=tools.

All game-derived outputs must go outside the repository. The optional ComfyUI API must
be loopback: no source image is uploaded to an external service. Start an isolated server
with private input/output/user/temp directories, never install into the shared runtime.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import time
import urllib.request
from pathlib import Path
from datetime import datetime, timezone

import numpy as np
from PIL import Image, ImageDraw

from wotaudit.inventory import ensure_safe_output
from wotlab.texture_detail import metrics, reconstruct, repeat_sheet, lock_low_frequencies
from wotlab.texswap import read_texture, texture_layout
from wotlab.workcopy import WorkCopy, ORIGINAL_ROOT, DEFAULT_WORKCOPY
from wotaudit.upkg import Package

REPO = Path(__file__).resolve().parents[2]
TEXTURE = 'MordethT.SurfaceFloor.StonStre4801c1'


def digest(path):
    with Path(path).open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def safe_dir(path):
    path = Path(path).resolve()
    ensure_safe_output(path, [ORIGINAL_ROOT.resolve(), REPO])
    if not path.is_relative_to(DEFAULT_WORKCOPY.parent.resolve()):
        raise ValueError('M3 outputs must stay inside the isolated WheelOfTimeMod cache')
    path.mkdir(parents=True, exist_ok=True)
    return path


def save_json(path, data):
    path.write_text(json.dumps(data, indent=2), encoding='utf-8')


def prepare(out):
    wc = WorkCopy()
    package = wc.path('Textures', 'MordethT.utx')
    texture = TEXTURE.split('.', 1)[1]
    source = read_texture(package, texture)
    source.save(out/'source.png')
    layout = texture_layout(Package(package), texture)
    a = np.asarray(source)
    save_json(out/'source.json', {'texture': TEXTURE, 'size': source.size,
        'palette_count': layout.palette_count, 'mip_count': len(layout.mips),
        'package_sha256': digest(package), 'source_sha256': digest(out/'source.png'),
        'rgb_mean': a.mean((0,1)).tolist(), 'rgb_std': a.std((0,1)).tolist(),
        'luminance_percentiles': np.percentile(a.mean(2), [1,5,50,95,99]).tolist(),
        'rights': 'PROPRIETARY_LOCAL_ONLY', 'art_approval': 'PENDING'})
    for n in (2,4):
        repeat_sheet(source,n).save(out/f'original-{n}x{n}.png')
    source.resize((1024,1024),Image.Resampling.NEAREST).save(out/'reference-nearest.png')
    Image.fromarray(np.roll(a,(128,128),(0,1))).resize((1024,1024)).save(out/'original-offset.png')
    sheet=Image.new('RGB',(1040,680),(25,25,25)); draw=ImageDraw.Draw(sheet)
    draw.text((12,10),'PROPRIETARY - LOCAL OWNER REFERENCE ONLY',fill='white')
    draw.text((12,30),TEXTURE+' | 256x256 P8 | 256 palette entries | 9 mips',fill='white')
    sheet.paste(source.resize((512,512),Image.Resampling.NEAREST),(8,64))
    sheet.paste(repeat_sheet(source,2),(520,64))
    draw.text((12,584),'Original pixels enlarged (left); unmodified 2x2 repeat (right); most frequent colours below',fill='white')
    colours=sorted(source.getcolors(65536),reverse=True)[:16]
    for index,(count,colour) in enumerate(colours):
        draw.rectangle((12+index*63,616,72+index*63,652),fill=colour)
    sheet.save(out/'source-reference-sheet.png')


def verify_original(out):
    inventory=json.loads((REPO/'docs/audits/installation-inventory.json').read_text(encoding='utf-8'))
    bad=[]; hashed=0
    for row in inventory['files']:
        path=ORIGINAL_ROOT/row['path']
        if not path.is_file():
            bad.append(row['path']); continue
        stat=path.stat()
        if row.get('sha256'):
            hashed+=1
            if digest(path)!=row['sha256']: bad.append(row['path'])
        elif stat.st_size!=row['size'] or datetime.fromtimestamp(stat.st_mtime,timezone.utc).isoformat()!=row['modified_utc']:
            bad.append(row['path'])
    expected={r['path'] for r in inventory['files']}
    actual={p.relative_to(ORIGINAL_ROOT).as_posix() for p in ORIGINAL_ROOT.rglob('*') if p.is_file()}
    wc=WorkCopy()
    report={'files':len(expected),'hash_verified':hashed,'differences':bad,'extra':sorted(actual-expected),
            'working_texture_package_matches_original':digest(wc.path('Textures','MordethT.utx'))==digest(ORIGINAL_ROOT/'Textures/MordethT.utx'),
            'checked_utc':datetime.now(timezone.utc).isoformat()}
    save_json(out/'original-verification.json',report)
    print(json.dumps(report,indent=2))
    if bad or report['extra'] or not report['working_texture_package_matches_original']:
        raise RuntimeError('Original-install or source-package verification failed')


def graph(method):
    if method == 'A':
        return {
            'load': {'class_type':'LoadImage','inputs':{'image':'m3-source.png'}},
            'model': {'class_type':'UpscaleModelLoader','inputs':{'model_name':'RealESRGAN_x4plus.pth'}},
            'up': {'class_type':'ImageUpscaleWithModel','inputs':{'upscale_model':['model',0],'image':['load',0]}},
            'save': {'class_type':'SaveImage','inputs':{'filename_prefix':'m3-A','images':['up',0]}}}
    prompt = ('Restore the exact paving material in reference image 1 at higher resolution. '
              'Keep every stone in exactly the same position, size and shape. Preserve all joints, '
              'cracks, wear marks and the exact dark warm grey brown palette. Only resolve fine '
              'natural mineral grain and worn stone surface detail. Flat albedo lighting. '
              'Do not add stones, grids, outlines, objects, moss, text, new cracks or shadows.')
    # Own one-reference graph, using the already installed native ReferenceLatent node.
    g = {
        'load': {'class_type':'LoadImage','inputs':{'image':'m3-source.png'}},
        'unet': {'class_type':'UNETLoader','inputs':{'unet_name':'flux-2-klein-4b.safetensors','weight_dtype':'default'}},
        'clip': {'class_type':'CLIPLoader','inputs':{'clip_name':'qwen_3_4b.safetensors','type':'flux2','device':'default'}},
        'vae': {'class_type':'VAELoader','inputs':{'vae_name':'flux2-vae.safetensors'}},
        'scale': {'class_type':'ImageScale','inputs':{'image':['load',0],'upscale_method':'lanczos','width':1024,'height':1024,'crop':'disabled'}},
        'ref': {'class_type':'VAEEncode','inputs':{'pixels':['scale',0],'vae':['vae',0]}},
        'text': {'class_type':'CLIPTextEncode','inputs':{'clip':['clip',0],'text':prompt}},
        'zero': {'class_type':'ConditioningZeroOut','inputs':{'conditioning':['text',0]}},
        'pos': {'class_type':'ReferenceLatent','inputs':{'conditioning':['text',0],'latent':['ref',0]}},
        'neg': {'class_type':'ReferenceLatent','inputs':{'conditioning':['zero',0],'latent':['ref',0]}},
        'sampler': {'class_type':'KSampler','inputs':{'model':['unet',0],'positive':['pos',0], 'negative':['neg',0],
            'latent_image':['ref',0],'seed':20261014,'steps':8,'cfg':1.0,'sampler_name':'euler','scheduler':'simple','denoise':0.25}},
        'decode': {'class_type':'VAEDecode','inputs':{'samples':['sampler',0],'vae':['vae',0]}},
        'save': {'class_type':'SaveImage','inputs':{'filename_prefix':'m3-B','images':['decode',0]}}}
    if method == 'B2':
        # Second, meaningfully stronger trial within method B: native 2048 reference edit,
        # not an upscale of B. ReferenceLatent still conditions every diffusion step.
        del g['sampler']
        g.update({
            'noise':{'class_type':'RandomNoise','inputs':{'noise_seed':20261014}},
            'guider':{'class_type':'CFGGuider','inputs':{'model':['unet',0],'positive':['pos',0],'negative':['neg',0],'cfg':1.0}},
            'select':{'class_type':'KSamplerSelect','inputs':{'sampler_name':'euler'}},
            'sigmas':{'class_type':'Flux2Scheduler','inputs':{'steps':4,'width':2048,'height':2048}},
            'latent':{'class_type':'EmptyFlux2LatentImage','inputs':{'width':2048,'height':2048,'batch_size':1}},
            'sample':{'class_type':'SamplerCustomAdvanced','inputs':{'noise':['noise',0],'guider':['guider',0],
                'sampler':['select',0],'sigmas':['sigmas',0],'latent_image':['latent',0]}}})
        g['decode']['inputs']['samples']=['sample',0]
        g['save']['inputs']['filename_prefix']='m3-B2'
    return g


def api(path, payload=None):
    # Hardcoded loopback endpoint deliberately prevents remote proprietary-content uploads.
    req = urllib.request.Request('http://127.0.0.1:8189'+path,
            data=None if payload is None else json.dumps(payload).encode(),
            headers={'Content-Type':'application/json'})
    with urllib.request.urlopen(req,timeout=30) as response:
        return json.load(response)


def submit(out, method):
    g = graph(method)
    save_json(out/f'{method}-graph.json',g)
    result = api('/prompt',{'prompt':g,'client_id':'wot-m3-local'})
    save_json(out/f'{method}-submission.json', {'submitted_at':time.time(),**result})
    print(json.dumps(result))


def collect(out, method, comfy_output):
    submission=json.loads((out/f'{method}-submission.json').read_text())
    h=api('/history/'+submission['prompt_id'])
    save_json(out/f'{method}-history.json', h)
    entry=h.get(submission['prompt_id'],{})
    if entry.get('status',{}).get('status_str') != 'success':
        raise RuntimeError('Generation incomplete or failed; inspect local history JSON')
    item=entry['outputs']['save']['images'][0]
    image=Image.open(comfy_output/item['subfolder']/item['filename']).convert('RGB')
    image.save(out/f'{method}-native.png')
    image.resize((2048,2048),Image.Resampling.LANCZOS).save(out/f'{method}.png')
    print(f'{method}: native {image.size}, delivery 2048x2048')


def compare(out):
    source=Image.open(out/'source.png').convert('RGB')
    reconstruct(source).save(out/'C.png')
    report={}
    for name in ('A','B','C'):
        image=Image.open(out/f'{name}.png').convert('RGB')
        report[name]={'sha256':digest(out/f'{name}.png'),**metrics(source,image)}
        for n in (2,4):
            repeat_sheet(image,n).save(out/f'{name}-{n}x{n}.png')
        offset=np.roll(np.asarray(image),(1024,1024),(0,1))
        Image.fromarray(offset).resize((1024,1024)).save(out/f'{name}-offset.png')
        sheet=Image.new('RGB',(1536,800),(25,25,25)); d=ImageDraw.Draw(sheet)
        for x,(label,im) in enumerate([('Original (nearest)',source.resize((768,768),Image.Resampling.NEAREST)),
                                     (f'Method {name} - owner review pending',image.resize((768,768),Image.Resampling.LANCZOS))]):
            d.text((x*768+8,8),label,fill='white'); sheet.paste(im,(x*768,32))
        sheet.save(out/f'comparison-{name}.png')
        # Exact same UV region; source is nearest enlarged to show its actual pixel budget.
        box=(512,512,1024,1024)
        source.resize((2048,2048),Image.Resampling.NEAREST).crop(box).save(out/'detail-original.png')
        image.crop(box).save(out/f'detail-{name}.png')
    save_json(out/'metrics.json',report)
    print(json.dumps(report,indent=2))


def refine(out):
    source=Image.open(out/'source.png').convert('RGB')
    candidate=Image.open(out/'A.png').convert('RGB')
    lock_low_frequencies(source,candidate).save(out/'A2.png')
    save_json(out/'A2-metrics.json',metrics(source,Image.open(out/'A2.png')))


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('action',choices=['prepare','submit','collect','compare','refine','verify'])
    p.add_argument('--out',type=Path,required=True)
    p.add_argument('--method',choices=['A','B','B2'])
    p.add_argument('--comfy-output',type=Path)
    a=p.parse_args(); out=safe_dir(a.out)
    if a.action=='prepare': prepare(out)
    elif a.action=='submit': submit(out,a.method)
    elif a.action=='collect': collect(out,a.method,a.comfy_output)
    elif a.action=='refine': refine(out)
    elif a.action=='verify': verify_original(out)
    else: compare(out)
