"""Anatomical alternative starts, measured on unchanged 1536x1024 references.

Visible joint estimates have roughly 15-25 px uncertainty. They initialise
rotations only; silhouette optimisation remains the acceptance measurement.
No reference, segment length, or mesh is modified.
"""
import copy
import json
import math
import sys
import numpy as np
import posefit as p

# hips, waist, neck, left elbow/wrist, right elbow/wrist, hocks, foot pitch.
LANDMARKS={
 'walk-0':dict(hip=(830,515),waist=(800,445),neck=(751,298),Left=[(949,386),(1036,482)],Right=[(620,433),(530,506)],hocks=[(750,770),(1070,760)],pitch=[0,35]),
 'walk-0.12':dict(hip=(796,482),waist=(763,423),neck=(731,280),Left=[(713,402),(580,464)],Right=[(892,399),(939,464)],hocks=[(754,764),(917,697)],pitch=[0,20]),
 'attack-0.5':dict(hip=(842,585),waist=(810,515),neck=(716,397),Left=[(990,390),(884,423)],Right=[(560,545),(470,631)],hocks=[(729,772),(1148,760)],pitch=[0,35]),
 'attack-0.69':dict(hip=(826,490),waist=(793,433),neck=(720,320),Left=[(627,375),(506,388)],Right=[(890,397),(823,503)],hocks=[(738,749),(1080,750)],pitch=[0,35]),
 'jump-0.6':dict(hip=(989,540),waist=(953,452),neck=(902,310),Left=[(1118,350),(1175,429)],Right=[(717,356),(605,320)],hocks=[(870,617),(1094,639)],pitch=[25,25]),
}

def seed(scene,name,t):
    tag=f'{name}-{t:g}';lm=LANDMARKS[tag];data=json.loads((p.OUT/'baseline'/f'{name}.json').read_text())
    specs=[r for r in data['refs'] if r['time']==t];spec=specs[0];ref=p.load_reference(spec)
    pose=p.Clip(data).pose(t)
    origin=np.array(spec['origin_px']);scale=6.6/900
    def point(pixel,x):return np.array([x,(pixel[0]-origin[0])*scale,(origin[1]-pixel[1])*scale])
    target=point(lm['hip'],0);pose['Root']={'rot':[0,0,0],'pos':(target-scene.joints['Root']).tolist()}
    torso=point(lm['neck'],0)-point(lm['waist'],0)
    pitch=math.degrees(math.atan2(-torso[1],torso[2]));pose['Waist']=[pitch,0,0];pose['Neck']=[-pitch,0,0]
    for side in ('Left','Right'):
        sign=1 if side=='Left' else -1
        for joint,end,pixel in [('Shoulder','Elbow',lm[side][0]),('Elbow','Wrist',lm[side][1])]:
            joint=side+joint;end=side+end
            mats=p.pose_matrices(scene.rig['joints'],pose);parent=mats[scene.rig['joints'][joint]['part0']]
            pivot=p.transform_points([scene.joints[joint]],parent)[0]
            current=mats[scene.rig['joints'][joint]['part1']][:3,:3]
            bone=scene.joints[end]-scene.joints[joint]
            desired=point(pixel,sign*.85)-pivot
            world=p.align(current@bone,desired)@current
            pose[joint]=p.matrix_euler(parent[:3,:3].T@world)
        i=0 if side=='Left' else 1
        ankle=point(lm['hocks'][i],sign*.68)
        p.solve_leg(scene,pose,side,ankle,p.euler_matrix([lm['pitch'][i],0,0]))
    # Roll the forearm and hand about their bone, not an arbitrary Euler axis.
    small=p.downsample(ref,8)
    def score(v):return p.iou(scene.render(v,small),small.mask)
    for side in ('Right','Left'):
        for joint,end in ((side+'Elbow',side+'Wrist'),(side+'Wrist',None)):
            base=copy.deepcopy(pose);best=score(pose)
            mats=p.pose_matrices(scene.rig['joints'],base)
            parent=mats[scene.rig['joints'][joint]['part0']][:3,:3]
            current=mats[scene.rig['joints'][joint]['part1']][:3,:3]
            axis=scene.joints[end]-scene.joints[joint] if end else np.array([1 if side=='Left' else -1,0,0])
            axis=current@axis;axis/=np.linalg.norm(axis)
            k=np.array([[0,-axis[2],axis[1]],[axis[2],0,-axis[0]],[-axis[1],axis[0],0]])
            for degrees in range(-180,181,15):
                angle=math.radians(degrees);r=np.eye(3)+math.sin(angle)*k+(1-math.cos(angle))*k@k
                v=copy.deepcopy(base);v[joint]=p.matrix_euler(parent.T@r@current)
                value=score(v)
                if value>best:best=value;pose=v
    path=p.OUT/f'fit-{tag}.json';old=json.loads(path.read_text()) if path.exists() else None
    if old:p.write_json(p.OUT/f'first-{tag}.json',old)
    # Save as an explicit alternative and run the same fitter from it.
    result={'clip':name,'time':t,'pose':pose,'origins':[r['origin_px'] for r in specs],
            'seed_landmarks':lm,'seed_method':'manual joint estimates; fixed lengths; axial forearm roll search'}
    p.write_json(path,result)
    p.fit_one(scene,name,t,specs,resume=True)

if __name__=='__main__':
    scene=p.Scene()
    for tag in sys.argv[1:]:
        name,t=tag.rsplit('-',1);seed(scene,name,float(t))
