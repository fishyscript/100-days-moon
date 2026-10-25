"""Refine the stance/tuck missing from the first arm/body-only fit."""
import copy,json,sys,math
from pathlib import Path
import bpy,numpy as np
HERE=Path(__file__).resolve().parent
# Reuse only the local raster/rig definitions, never its mutation loop.
code=(HERE/'refine_poses.py').read_text().split('results=[]')[0]
exec(compile(code,str(HERE/'refine_poses.py'),'exec'))
results=[]
for name,index in [('attack',0),('jump',1)]:
    data=json.loads((HERE/'anims'/f'{name}.json').read_text());clip=Clip(data);spec=data['refs'][index]
    p0=clip.pose(spec['time']);mat=pose_matrices(RIG,p0)
    wrists={s:transform(mat[s+'Hand'],J[s+'Wrist']) for s in ['Left','Right']}
    elbows={s:transform(mat[s+'LowerArm'],J[s+'Elbow']) for s in ['Left','Right']}
    feet={s:transform(mat[s+'Foot'],J[s+'Ankle']) for s in ['Left','Right']}
    ref=Reference.load(HERE/'anims'/spec['image'],spec['view'],studs_per_pixel=.0076,origin_px=spec['origin_px'],threshold=65)
    target=ref.mask[::6,::6]
    def candidate(v):
        p=copy.deepcopy(p0)
        if name=='attack':
            p['Root']['pos'][2]+=v[0];p['Waist'][0]+=v[1]
            for s,i in [('Left',2),('Right',3)]:leg(p,s,feet[s][1]+v[i],0)
            for s in ['Left','Right']:
                arm(p,s,wrists[s],elbows[s])
                lower=pose_matrices(RIG,p)[s+'LowerArm'][:3,:3]
                p[s+'Wrist']=ns['angles'](lower.T@mat[s+'Hand'][:3,:3])
        else:
            for s,i in [('Left',0),('Right',1)]:
                leg(p,s,feet[s][1]+v[i],feet[s][2]-J[s+'Ankle'][2]+v[2])
                p[s+'Ankle'][0]+=v[3]
        return p
    def score(v):
        a=mask_for(candidate(v),ref);return np.count_nonzero(a&target)/np.count_nonzero(a|target)
    values=np.zeros(4);best=score(values);before=best
    steps=[.30,8,.45,.45] if name=='attack' else [.45,.45,.18,16]
    for scale in [1,.5]:
        for dim,step in enumerate(steps):
            winner=values.copy()
            for sign in [-1,1]:
                trial=values.copy();trial[dim]+=sign*step*scale
                got=score(trial)
                if got>best:best=got;winner=trial
            values=winner
    source=HERE/'sources-before-constraints'/f'{name}.json';checkpoint=json.loads(source.read_text())
    for k in checkpoint['keyframes']:
        if (name=='attack' and k['time'] in [.32,.64]) or (name=='jump' and k['time']==.6):k['joints']=candidate(values)
    source.write_text(json.dumps(checkpoint,indent=2)+'\n')
    results.append(dict(clip=name,before=before,after=best,parameters=values.tolist()))
    print('LEG FIT',results[-1],flush=True)
(HERE/'leg-refinement.json').write_text(json.dumps(results,indent=2)+'\n')
