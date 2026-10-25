"""Constrain fitted standing poses to planted, flat feet before export."""
import copy,json
import numpy as np
from fit_poses import F,Fitter,optimize
from author_anims import planted,J
from rig import pose_matrices
from geometry import transform_points

RIG=json.loads((F/'rig-Lancer.json').read_text())
def plant_pose(p):
    q=copy.deepcopy(p)
    matrices=pose_matrices(RIG['joints'],p)
    for side in ['Left','Right']:
        ankle=transform_points(np.array([J[side+'Ankle']]),matrices[side+'Foot'])[0]
        planted(q,side,float(ankle[1]))
    return q

class GroundFit(Fitter):
    def score(self,p,specs,masks):
        try:q=plant_pose(p)
        except ValueError:return -1,[-1]*len(specs)
        return super().score(q,specs,masks)

if __name__=='__main__':
    f=GroundFit();fits=json.loads((F/'pose-fits.json').read_text())
    for tag in ['idle-0','attack-0.18','attack-0.4','attack-0.46','jump-0']:
        d=fits[tag];p=d['pose'];rs=d['refs']
        params=[('origin',0,18),('Root',0,4),('RootPos',2,.10),('Waist',0,5),('Neck',0,5),
            ('RightShoulder',1,7),('RightShoulder',2,8),('RightElbow',1,7),
            ('LeftShoulder',1,7),('LeftShoulder',2,8),('LeftElbow',1,7),('LeftElbow',2,7)]
        if tag!='idle-0':params += [(s+j,0,6) for s in ['Left','Right'] for j in ['Hip','Knee']]
        print('GROUNDED',tag,flush=True)
        p,rs,sc=optimize(f,p,rs,params,rounds=3)
        d.update(pose=plant_pose(p),refs=rs,approximate_ious=sc,ground_constraint='flat feet planted by two-link IK')
        (F/'pose-fits.json').write_text(json.dumps(fits,indent=2)+'\n')
