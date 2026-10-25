"""Fit one shared, planted attack stance across all three shooting references."""
import copy
import json
import numpy as np
import posefit as p
from posefit_polish import project_root_to_reach


def main():
    scene=p.Scene();data=json.loads((p.OUT/'baseline/attack.json').read_text())
    items=[]
    for spec in data['refs']:
        fit=json.loads((p.OUT/f'fit-attack-{spec["time"]:g}.json').read_text())
        ref=p.load_reference(spec);ref.origin_px=np.array(fit['origins'][0]);items.append((fit['pose'],p.downsample(ref,4)))
    raw=json.loads((p.OUT/'attack-stance.json').read_text())
    base=np.array([a for _,a,_ in raw]);ys=base[:,1].copy();angles=np.zeros((2,3))
    def targets():
        result=[]
        for i,side in enumerate(('Left','Right')):
            a=base[i].copy();a[1]=ys[i];r=p.euler_matrix(angles[i])
            a[2]=-float(((scene.parts[side+'Foot'][0]-scene.joints[side+'Ankle'])@r.T)[:,2].min())
            result.append((side,a,r))
        return result
    def objective():
        scores=[];t=targets()
        for original,ref in items:
            pose=copy.deepcopy(original);project_root_to_reach(scene,pose,t)
            for target in t:p.solve_leg(scene,pose,*target)
            scores.append(p.iou(scene.render(pose,ref),ref.mask))
        return .65*np.mean(scores)+.35*min(scores)-.00002*float((angles**2).sum()),scores
    best,scores=objective();before=scores.copy()
    for step in (1,.5,.2):
        for cycle in range(5):
            moves=0
            for i in range(2):
                for a in range(4):
                    array=ys if a==3 else angles[i];index=i if a==3 else a
                    old=float(array[index]);chosen=old
                    for sign in (-1,1):
                        value=old+sign*step*(.15 if a==3 else 8)
                        if a==3 and abs(value-base[i,1])>.75:continue
                        if a<3 and abs(value)>(40 if a==2 else 12):continue
                        array[index]=value;score,new=objective()
                        if score>best:chosen=value;best=score;scores=new;moves+=1
                    array[index]=chosen
            print('SHARED STANCE',step,cycle,scores,flush=True)
            if not moves:break
    p.write_json(p.OUT/'attack-stance.json',[[q,a.tolist(),r.tolist()] for q,a,r in targets()])
    p.write_json(p.OUT/'attack-stance-fit.json',{'before':before,'after':scores,'foot_euler_degrees':angles.tolist(),'ankle_y':ys.tolist(),'method':'One fixed world sole transform per foot shared by windup, Fire and recovery; constrained yaw/roll/pitch.'})


if __name__=='__main__':main()
