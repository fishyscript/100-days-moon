"""Second pose pass using coupled leg/arm seeds; no changes to rest geometry."""
import copy,json
from fit_poses import F,Fitter,optimize,Clip
from author_anims import planted

fit=Fitter();fits=json.loads((F/'pose-fits.json').read_text())
for tag in ['attack-0.18','attack-0.4','attack-0.46','jump-0','jump-0.6','fall-0']:
    item=fits[tag];p=item['pose'];rs=item['refs'];masks=[fit.reference(s) for s in rs]
    best=fit.score(p,rs,masks)[0]
    seeds=[copy.deepcopy(p)]
    if item['clip']=='attack':
        for spread in [.65,.90,1.1]:
            for flip in [False,True]:
                a=copy.deepcopy(p);a['Root']['pos'][2]=-.50;a['Root']['rot'][0]=0
                try:
                    planted(a,'Left',spread if flip else -spread)
                    planted(a,'Right',-spread if flip else spread)
                    seeds.append(a)
                except ValueError:pass
    if item['clip']=='jump':
        for shoulder in [-15,-25,-35]:
            a=copy.deepcopy(p);a['RightShoulder']=[0,shoulder,90];a['RightElbow']=[0,0,0];seeds.append(a)
    if item['clip']=='fall':
        for a1,a2 in [(-25,5),(-35,-5),(5,-25)]:
            a=copy.deepcopy(p);a['LeftHip'][0]=a1;a['RightHip'][0]=a2;seeds.append(a)
    for seed in seeds:
        score,_=fit.score(seed,rs,masks)
        if score>best:p=seed;best=score
    params=[('origin',0,30),('Root',0,6),('RootPos',2,.12),('Waist',0,6),('Waist',2,8),('Neck',0,6),('Neck',2,6),
        ('RightShoulder',1,12),('RightShoulder',2,12),('RightElbow',1,12),('RightElbow',2,10),
        ('LeftShoulder',1,12),('LeftShoulder',2,15),('LeftElbow',1,15),('LeftElbow',2,12),('LeftWrist',0,15)]
    params += [(s+j,0,8) for s in ['Left','Right'] for j in ['Hip','Knee','Ankle']]
    print('REFINE',tag,flush=True)
    p,rs,sc=optimize(fit,p,rs,params)
    item.update(pose=p,refs=rs,approximate_ious=sc)
    (F/'pose-fits.json').write_text(json.dumps(fits,indent=2)+'\n')

# Keep the solved foot trajectory intact; only fit the visible upper body.
d=json.loads((F/'anims/walk.json').read_text());c=Clip(d)
for t in [0,.135]:
    rs=[r for r in d['refs'] if r['time']==t];p=c.pose(t)
    params=[('origin',0,25),('Waist',0,7),('Neck',0,7),('RightShoulder',1,10),('RightShoulder',2,12),
        ('RightElbow',1,10),('LeftShoulder',1,10),('LeftShoulder',2,15),('LeftElbow',1,10)]
    print('REFINE walk',t,flush=True)
    p,rs,sc=optimize(fit,p,rs,params)
    fits[f'walk-{t}']={'clip':'walk','time':t,'pose':p,'refs':rs,'approximate_ious':sc}
    (F/'pose-fits.json').write_text(json.dumps(fits,indent=2)+'\n')
