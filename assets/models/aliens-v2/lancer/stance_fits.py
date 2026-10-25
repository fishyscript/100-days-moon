"""Search grounded staggered stances before a final rigid pose refinement."""
import copy,json,itertools
from ground_fits import F,GroundFit,plant_pose,optimize
from author_anims import planted

f=GroundFit();fits=json.loads((F/'pose-fits.json').read_text())
for tag in ['attack-0.18','attack-0.4']:
    d=fits[tag];p=copy.deepcopy(d['pose']);rs=d['refs'];masks=[f.reference(s) for s in rs]
    best=f.score(p,rs,masks)[0]
    for z,center,spread in itertools.product([-.4,-.6,-.8],[-.1,.25,.6],[.6,.9,1.2]):
        for flip in [False,True]:
            q=copy.deepcopy(p);q['Root']['pos'][2]=z
            try:
                planted(q,'Left',center+spread*(1 if flip else -1))
                planted(q,'Right',center+spread*(-1 if flip else 1))
            except ValueError:continue
            score=f.score(q,rs,masks)[0]
            if score>best:best=score;p=q
    print('STANCE',tag,best,flush=True)
    params=[('origin',0,16),('Root',0,5),('RootPos',2,.08),('Waist',0,5),('Neck',0,5),
        ('RightShoulder',1,7),('RightShoulder',2,8),('RightElbow',1,7),
        ('LeftShoulder',1,7),('LeftShoulder',2,8),('LeftElbow',1,7),('LeftElbow',2,7)]
    params += [(s+j,0,5) for s in ['Left','Right'] for j in ['Hip','Knee']]
    p,rs,sc=optimize(f,p,rs,params,rounds=3)
    d.update(pose=plant_pose(p),refs=rs,approximate_ious=sc)
    (F/'pose-fits.json').write_text(json.dumps(fits,indent=2)+'\n')
