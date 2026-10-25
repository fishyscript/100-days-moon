"""Fit horizontal camera registration only; fixed scale and ground for every pose.

References were independently cropped. A shared image-center is not a shared
world root. This reports original and fitted origins without changing any PNG.
"""
import json,sys
from pathlib import Path
import numpy as np
import bpy
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/'kit'))
from anim import Clip
from refs import Reference
from compare import Camera,rasterize
from build_common import meshes_from_scene
from paint import load_palette
bpy.ops.wm.open_mainfile(filepath=str(HERE/'Alien_Brute.blend'))
meshes=meshes_from_scene();rig=json.loads((HERE/'rig-Brute.json').read_text());palette,_=load_palette(HERE/'../../aliens/palette.json')
results=[]
for path in sorted((HERE/'anims').glob('*.json')):
    if path.stem.endswith('-report'):continue
    data=json.loads(path.read_text());clip=Clip(data)
    for spec in data['refs']:
        ref=Reference.load(path.parent/spec['image'],spec['view'],studs_per_pixel=spec['studs_per_pixel'],origin_px=spec['origin_px'],threshold=65)
        mask,_=rasterize(meshes,ref,palette,clip.pose(spec['time']),rig)
        a,b=mask[::4,::4],ref.mask[::4,::4]
        def score(dx):
            moved=np.zeros_like(a)
            if dx>=0:moved[:,dx:]=a[:,:a.shape[1]-dx]
            else:moved[:,:dx]=a[:,-dx:]
            return np.count_nonzero(moved&b)/np.count_nonzero(moved|b)
        best=max(range(-55,56),key=score);before=list(spec['origin_px']);spec['origin_px'][0]+=best*4
        results.append(dict(clip=path.stem,image=spec['image'],old_origin=before,origin=spec['origin_px'],old_iou=score(0),registered_iou=score(best)))
        print(path.stem,spec['image'],before,'->',spec['origin_px'],score(0),'->',score(best),flush=True)
    path.write_text(json.dumps(data,indent=2)+'\n')
(HERE/'camera-registration.json').write_text(json.dumps(results,indent=2)+'\n')
