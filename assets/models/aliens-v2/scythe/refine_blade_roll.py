"""Choose fused forearm roll using full triangle silhouettes at fixed scale."""
import sys,json,copy
from pathlib import Path
import numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from geometry import Mesh,write_json
from refs import Reference
from anim import Clip
from compare import rasterize
from paint import load_palette
cache=np.load(F/'geometry-cache.npz');meshes=[Mesh(cache[f'v{i}'],cache[f't{i}'].tolist(),p,c,n) for i,(n,p,c) in enumerate(cache['meta'])]
rig=json.loads((F/'rig-Scythe.json').read_text());palette,_=load_palette(F/'../../aliens/palette.json')
records={}
for name in ('attack','jump','fall'):
    path=F/'anims'/f'{name}.json';d=json.loads(path.read_text());clip=Clip(d);records[name]=[]
    for spec in d['refs']:
        a=np.load(F/'.runtime'/('fit-'+Path(spec['image']).stem+'.npz'));ref=Reference(spec['view'],a['rgb'],a['mask'],tuple(a['bbox']),spec['studs_per_pixel']*8,np.array(spec['origin_px'])/8)
        p=clip.pose(spec['time']);start=p['RightElbow'][0]
        def score(p):
            mask,_=rasterize(meshes,ref,palette,p,rig);return float((mask&ref.mask).sum())/max(1,(mask|ref.mask).sum())
        initial=score(p);best=initial;angle=start
        for change in range(-180,181,30):
            p['RightElbow'][0]=start+change;value=score(p)
            if value>best:best=value;angle=start+change
        for change in (-15,-8,8,15):
            p['RightElbow'][0]=angle+change;value=score(p)
            if value>best:best=value;angle+=change
        key=min(d['keyframes'],key=lambda k:abs(k['time']-spec['time']));old=copy.deepcopy(key['joints'])
        for k in d['keyframes']:
            if k['joints']==old:k['joints']['RightElbow'][0]=angle
        key['joints']['RightElbow'][0]=angle
        if d['loop']:
            delta=angle-start
            for k in d['keyframes'][1:-1]:k['joints']['RightElbow'][0]+=delta
            d['keyframes'][-1]['joints']=copy.deepcopy(d['keyframes'][0]['joints'])
        records[name].append({'time':spec['time'],'initial':initial,'final':best,'roll_change_degrees':angle-start})
        print(name,spec['time'],round(initial,4),'->',round(best,4),flush=True)
    # Normalize equivalent Euler branches without changing the poses.
    for i in range(1,len(d['keyframes'])):
        current=d['keyframes'][i]['joints']['RightElbow'];prev=d['keyframes'][i-1]['joints']['RightElbow']
        for axis in range(3):current[axis]+=360*round((prev[axis]-current[axis])/360)
    write_json(path,d)
write_json(F/'blade-roll-refinement.json',records)
