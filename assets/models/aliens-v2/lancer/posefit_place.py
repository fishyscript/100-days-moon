"""Refit image translation after contact correction, with scale/pose fixed."""
import json
import numpy as np
import posefit as p


def main():
    scene=p.Scene();results=[]
    for name in p.NAMES:
        if name=='toolHold':continue
        path=p.F/'anims'/f'{name}.json';data=json.loads(path.read_text());clip=p.Clip(data)
        for spec in data['refs']:
            ref=p.load_reference(spec);pose=clip.pose(spec['time']);origin=ref.origin_px.copy()
            for factor,steps in ((8,(16,8,4)),(4,(4,2)),(2,(2,1))):
                small=p.downsample(ref,factor)
                def score():
                    small.origin_px=origin/factor
                    return p.iou(scene.render(pose,small),small.mask)
                best=score()
                for step in steps:
                    for cycle in range(5):
                        moves=0
                        for a in range(2):
                            old=float(origin[a]);chosen=old
                            for sign in (-1,1):
                                origin[a]=old+sign*step;value=score()
                                if value>best:chosen=float(origin[a]);best=value;moves+=1
                            origin[a]=chosen
                        if not moves:break
            results.append({'clip':name,'time':spec['time'],'view':spec['view'],'before_origin':spec['origin_px'],'after_origin':origin.tolist()})
            spec['origin_px']=origin.tolist();print('PLACEMENT',results[-1],flush=True)
        p.write_json(path,data)
    p.write_json(p.OUT/'final-placement.json',results)


if __name__=='__main__':main()
