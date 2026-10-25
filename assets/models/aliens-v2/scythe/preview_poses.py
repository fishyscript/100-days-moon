"""Fast full-triangle previews from cached mesh; final kit reports remain authority."""
import sys,json
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from geometry import Mesh,write_json
from refs import Reference
from anim import Clip
from compare import rasterize,comparison,contact_sheet
from paint import load_palette
cache=np.load(F/'geometry-cache.npz');meshes=[Mesh(cache[f'v{i}'],cache[f't{i}'].tolist(),p,c,n) for i,(n,p,c) in enumerate(cache['meta'])]
rig=json.loads((F/'rig-Scythe.json').read_text());palette,_=load_palette(F/'../../aliens/palette.json');records={};images=[]
for name in sys.argv[1:] or ('idle','walk','attack','jump','fall'):
    d=json.loads((F/'anims'/f'{name}.json').read_text());clip=Clip(d);records[name]=[]
    for i,s in enumerate(d['refs']):
        a=np.load(F/'.runtime'/('fit-'+Path(s['image']).stem+'.npz'))
        ref=Reference(s['view'],a['rgb'],a['mask'],tuple(a['bbox']),s['studs_per_pixel']*8,np.array(s['origin_px'])/8)
        mask,rgb=rasterize(meshes,ref,palette,clip.pose(s['time']),rig);r=comparison(ref,mask,rgb,F/'preview',name+str(i));records[name].append(r['iou']);images.extend([ref.rgb,rgb])
    print(name,records[name],flush=True)
contact_sheet(images,F/'preview/all-poses.png',columns=4);write_json(F/'preview/scores.json',records)
