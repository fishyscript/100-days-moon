"""Brute preview bounds include actual strip frames and dense motion extrema."""
import argparse,json
import numpy as np
import posefit as p
from compare import Camera,contact_sheet,posed_vertices,rasterize

def render(name='all'):
    scene=p.Scene()
    for clipname in (p.NAMES if name=='all' else [name]):
        clip=p.Clip(json.loads((p.F/'anims'/f'{clipname}.json').read_text()))
        display=np.linspace(0,clip.duration,8)
        times=sorted(set([*clip.sample_times(120),*display]))
        lo=np.full(3,np.inf);hi=-lo
        for t in times:
            pose=clip.pose(float(t))
            for mesh in scene.meshes:
                v=posed_vertices(mesh,pose,scene.rig);lo=np.minimum(lo,v.min(axis=0));hi=np.maximum(hi,v.max(axis=0))
        target=(lo+hi)/2;scale=float(max(hi-lo)*1.15/320)
        for view in ('front','left'):
            camera=Camera.from_spec({'view':view,'width':320,'height':320,'studs_per_pixel':scale,'target':target.tolist()})
            images=[rasterize(scene.meshes,camera,scene.palette,clip.pose(float(t)),scene.rig)[1] for t in display]
            contact_sheet(images,p.F/'anims'/f'{clipname}-strip-{view}.png',columns=8)
        print('STRIPS',clipname,'dense bounds plus all 8 displayed times',flush=True)

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('clip',nargs='?',default='all',choices=['all',*p.NAMES]);render(parser.parse_args().clip)
