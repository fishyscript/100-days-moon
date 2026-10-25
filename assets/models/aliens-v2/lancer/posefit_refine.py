"""Anatomical alternative starts, measured on unchanged 1536x1536 references.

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
 'fall-0':dict(hip=(785,715),waist=(740,615),neck=(650,390),Left=[(520,485),(350,435)],Right=[(1000,550),(1230,670)],hocks=[(755,1070),(970,1150)],pitch=[-25,-30]),
 'walk-0':dict(hip=(780,845),waist=(750,695),neck=(670,425),Left=[(980,800),(1040,890)],Right=[(610,755),(380,900)],hocks=[(635,1190),(1050,1140)],pitch=[0,25]),
}

def seed(scene,name,t):
    tag=f'{name}-{t:g}';lm=LANDMARKS[tag];data=json.loads((p.OUT/'baseline'/f'{name}.json').read_text())
    specs=[r for r in data['refs'] if r['time']==t];spec=specs[0];ref=p.load_reference(spec)
    pose=p.Clip(data).pose(t)
    origin=np.array(spec['origin_px']);scale=7.2/1280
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
    if old:p.write_json(p.OUT/f'before-seed-{tag}.json',old)
    # Save as an explicit alternative and run the same fitter from it.
    result={'clip':name,'time':t,'pose':pose,'origins':[r['origin_px'] for r in specs],
            'seed_landmarks':lm,'seed_method':'manual joint estimates; fixed lengths; axial forearm roll search'}
    p.write_json(path,result)
    p.fit_one(scene,name,t,specs,resume=True)

if __name__=='__main__':
    scene=p.Scene()
    for tag in sys.argv[1:]:
        name,t=tag.rsplit('-',1);seed(scene,name,float(t))
