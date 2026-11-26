"""Create owner review sheets from GAME SCREENSHOTS, not raw extracted textures.

Requires a completed capture manifest; refuses to compare different camera sequences.
"""
import argparse
import json
import re
from pathlib import Path

from PIL import Image,ImageDraw
from workflow import safe_dir, save_json


def summarize(out, manifest):
    runs=json.loads(manifest.read_text(encoding='utf-8'))
    original=runs['original']
    summary={}
    for name,entry in runs.items():
        if entry['cameras'] != original['cameras']:
            raise ValueError(f'Different cameras: {name}')
        if entry['resolution'] != original['resolution'] or entry['mip_diagnostic']:
            raise ValueError('Resolution mismatch or diagnostic capture')
        lines=entry['renderer']
        summary[name]={'returncode':entry['returncode'],'wall_seconds':entry['wall_seconds'],
            'evidence':entry['evidence'],'override_sha256':entry['override_sha256'],
            'performance':[s for s in lines if 'exit frames=' in s or 'exit gpu-' in s or 'HD timing' in s],
            'memory_samples_mb':[float(re.search(r'process-usage=([\d.]+)MB',s)[1]) for s in lines if 'gpu-memory process-usage=' in s]}
        if name=='original': continue
        # 1: top-down real lightmapped floor; 3,4: 4x4 and 2x2 unlit tiling panels.
        for index,label in [(1,'floor'),(3,'4x4'),(4,'2x2')]:
            sheet=Image.new('RGB',(1920,576),(25,25,25)); d=ImageDraw.Draw(sheet)
            for x,(title,run) in enumerate([('Original',original),(name+' - OWNER REVIEW PENDING',entry)]):
                shot=Image.open(run['screenshots'][index]).convert('RGB')
                sheet.paste(shot.resize((960,540),Image.Resampling.LANCZOS),(x*960,36))
                d.text((x*960+8,10),title,fill='white')
            sheet.save(out/f'ingame-{name}-{label}.png')
        # The same actual-engine pixel crop, unscaled, for resolution-sensitive review.
        sheet=Image.new('RGB',(1536,800),(25,25,25)); d=ImageDraw.Draw(sheet)
        for x,(title,run) in enumerate([('Original',original),(name+' - unscaled engine crop',entry)]):
            shot=Image.open(run['screenshots'][1]).convert('RGB')
            shot=shot.crop((576,180,1344,948))
            sheet.paste(shot,(768*x,32)); d.text((768*x+8,8),title,fill='white')
        sheet.save(out/f'ingame-{name}-detail.png')
    save_json(out/'performance-summary.json',summary)
    print(json.dumps(summary,indent=2))


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('--out',type=Path,required=True)
    p.add_argument('--manifest',type=Path,required=True)
    a=p.parse_args(); summarize(safe_dir(a.out),a.manifest)
