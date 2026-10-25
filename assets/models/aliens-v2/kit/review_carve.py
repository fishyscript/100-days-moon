"""Reproducible master-angle render and unchanged-reference/animation audit."""
import argparse
import hashlib
import json
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
import numpy as np
import bpy
from mathutils import Vector
from refs import read_png, write_png, foreground_mask, load_references
from geometry import write_json
from build_common import meshes_from_scene
from compare import posed_vertices
from anim import Clip
from rig import JOINTS


def reference_consistency(folder,config):
    references=load_references(folder,config['refs'],config['height'])
    front=references['front'];back=references['back'];h,w=front.mask.shape
    yy,xx=np.mgrid[:h,:w]
    points=np.column_stack(((xx.ravel()+.5-front.origin_px[0])*front.studs_per_pixel,
                           np.zeros(h*w),(front.origin_px[1]-yy.ravel()-.5)*front.studs_per_pixel))
    xy=np.floor(back.project(points)[:,:2]).astype(int);x,y=xy.T;bh,bw=back.mask.shape
    valid=(x>=0)&(x<bw)&(y>=0)&(y<bh);mirrored=np.zeros(h*w,bool)
    mirrored[valid]=back.mask[y[valid],x[valid]];mirrored=mirrored.reshape(h,w)
    iou=float((mirrored&front.mask).sum()/(mirrored|front.mask).sum())
    result={'front_back_calibrated_iou':iou,'maximum_equal_front_back_iou_bound':(1+iou)/2,
            'reason':'Jaccard distance triangle inequality; same rigid orthographic front/back silhouette.',
            'original_references_sha256':{v:hashlib.sha256((folder/s['image']).read_bytes()).hexdigest() for v,s in config['refs'].items()}}
    write_json(folder/'reference-consistency.json',result)
    print('REFERENCE CONSISTENCY',json.dumps(result),flush=True)
    return result


def master_render(folder,config,settings,preview=False):
    model=folder/('.runtime/carve-preview.blend' if preview else f"{config['importModelName']}.blend")
    bpy.ops.wm.open_mainfile(filepath=str(model))
    rig=json.loads((folder/f"rig-{config['body']}.json").read_text())
    clip=Clip(json.loads((folder/'anims/idle.json').read_text()))
    pose=clip.pose(0);meshes=meshes_from_scene()
    for joint,(_,part) in JOINTS.items():
        obj=bpy.data.objects[part];value=pose[joint]
        obj.rotation_mode='XYZ';obj.rotation_euler=np.radians(value['rot'] if isinstance(value,dict) else value)
        if joint=='Root':obj.location=np.array(obj['rest_location'])+value['pos']
    bpy.context.view_layer.update()
    vertices=np.concatenate([posed_vertices(m,pose,rig) for m in meshes])
    master=read_png(folder/settings['master']);h,w=master.shape[:2]
    _,bbox=foreground_mask(master,55);mx0,my0,mx1,my1=bbox
    direction=np.array(settings.get('master_camera_direction',[.55,1,-.18]),float);direction/=np.linalg.norm(direction)
    right=np.cross(direction,[0,0,1]);right/=np.linalg.norm(right);up=np.cross(right,direction)
    x=vertices@right;y=vertices@up
    scale=max((y.max()-y.min())/(my1-my0),(x.max()-x.min())/(mx1-mx0))
    target=vertices.mean(axis=0)
    target+=right*((x.min()+x.max())/2-target@right-((mx0+mx1)/2-w/2)*scale)
    target+=up*((y.min()+y.max())/2-target@up+((my0+my1)/2-h/2)*scale)
    scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE_NEXT'
    scene.render.resolution_x=w;scene.render.resolution_y=h;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGB'
    scene.render.film_transparent=False;scene.view_settings.view_transform='Standard';scene.view_settings.look='None'
    if scene.world is None:scene.world=bpy.data.worlds.new('CarveMasterWorld')
    scene.world.use_nodes=True;world=scene.world.node_tree.nodes.get('Background')
    world.inputs['Color'].default_value=(.65,.65,.65,1);world.inputs['Strength'].default_value=.8
    for obj in list(scene.objects):
        if obj.type=='LIGHT':bpy.data.objects.remove(obj,do_unlink=True)
    for name,offset,power in [('MasterKey',(-4,-6,9),650),('MasterFill',(4,-3,5),300)]:
        data=bpy.data.lights.new(name,'AREA');data.energy=power;data.size=7
        obj=bpy.data.objects.new(name,data);scene.collection.objects.link(obj);obj.location=target+offset
        obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
    camera=bpy.data.cameras.new('MasterAngle');camera.type='ORTHO';camera.ortho_scale=scale*max(h,w)
    obj=bpy.data.objects.new(camera.name,camera);scene.collection.objects.link(obj);obj.location=target-direction*30
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler();scene.camera=obj
    output=folder/f"beauty-{config['body']}-master-angle.png"
    scene.render.filepath=str(output);bpy.ops.render.render(write_still=True)
    render=read_png(output);write_png(folder/'compare-master.png',np.concatenate((master,render),axis=1))
    record={'pose':'unchanged idle.json at time 0; T-pose source file untouched',
            'direction':direction.tolist(),'target':target.tolist(),'orthographic_scale':camera.ortho_scale,
            'angle_status':'estimated from master; no original calibrated master camera is available',
            'compare_master':str(folder/'compare-master.png')}
    write_json(folder/'master-camera.json',record)


def animation_audit(folder):
    baseline=folder/'.runtime/carve-baseline'
    hashes=json.loads((baseline/'clip-hashes.json').read_text());clips={}
    for filename,expected in hashes.items():
        path=folder/'anims'/filename;stem=path.stem
        actual=hashlib.sha256(path.read_bytes()).hexdigest()
        if actual!=expected:raise ValueError(f'clip source changed: {path}')
        old=json.loads((baseline/f'{stem}-report.json').read_text())
        new=json.loads((folder/'anims'/f'{stem}-report.json').read_text())
        before=[v['iou'] for v in old['pose_references']];after=[v['iou'] for v in new['pose_references']]
        clips[stem]={'source_sha256_unchanged':True,'before_pose_ious':before,'after_pose_ious':after,
                     'pose_iou_deltas':[b-a for a,b in zip(before,after)],
                     'dropped_pose_indices':[i for i,(a,b) in enumerate(zip(before,after)) if b<a-1e-9],
                     'xml':new['xml_validation'],'blender_action':new['blender_action_validation'],
                     'walk_slide':new['walk_slide'],'pass':new['pass']}
    write_json(folder/'carve-animation-audit.json',{'clips':clips,'clip_sources_unchanged':True})


if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('folder');parser.add_argument('--audit-anims',action='store_true');parser.add_argument('--references-only',action='store_true');parser.add_argument('--preview',action='store_true')
    args=parser.parse_args(sys.argv[sys.argv.index('--')+1:]);folder=Path(args.folder)
    config=json.loads((folder/'body.json').read_text());settings=json.loads((folder/config['carve']).read_text())
    reference_consistency(folder,config)
    if not args.references_only:master_render(folder,config,settings,args.preview)
    if args.audit_anims:animation_audit(folder)
