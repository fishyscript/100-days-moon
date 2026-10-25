"""Explore the backward club-swing basin when silhouette descent stalls."""
import copy,json
import numpy as np
import posefit as p
scene=p.Scene();path=p.OUT/'fit-walk-0.15.json';result=json.loads(path.read_text())
p.write_json(p.OUT/'passing-before-backward-seed.json',result)
data=json.loads((p.OUT/'baseline/walk.json').read_text());spec=next(r for r in data['refs'] if r['time']==.15)
ref=p.downsample(p.load_reference(spec),6);ref.origin_px=np.array(result['origins'][0])/6
best=(-1,None,None)
for y in (.5,1.25,2.0):
    for z in (1.8,2.5,3.2):
        for slope in (-.4,-.1,.2):
            q=copy.deepcopy(result['pose'])
            p.solve_arm(scene,q,'Right',[-1.9,y,z],[-3,.1,4],p.align([0,0,-1],[0,1,slope]))
            q=p.anatomical_pose(scene,q,'walk',.15)
            score=p.iou(scene.render(q,ref),ref.mask)
            if score>best[0]:best=(score,q,[y,z,slope])
print('BACKWARD SEED',best[0],best[2],flush=True)
result['pose']=best[1];result['backward_seed']=best[2]
p.write_json(path,result)
