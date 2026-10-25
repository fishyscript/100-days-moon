"""Soft-neutral master comparison, using an explicit display pose (never clips)."""
import json
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
import numpy as np
import bpy
from mathutils import Vector
from geometry import write_json
from build_common import meshes_from_scene
from compare import posed_vertices
from refs import read_png,write_png
from rig import JOINTS


def render_master(folder,preview=False):
    config=json.loads((folder/'body.json').read_text());settings=json.loads((folder/config['surface']).read_text())
    model=folder/('.runtime/surface-preview.blend' if preview else config['importModelName']+'.blend')
    bpy.ops.wm.open_mainfile(filepath=str(model))
    rig=json.loads((folder/f"rig-{config['body']}.json").read_text())
    display=json.loads((folder/'surface-master-pose.json').read_text());pose=display['joints']
    meshes=meshes_from_scene()
    for joint,(_,part) in JOINTS.items():
        obj=bpy.data.objects[part];value=pose.get(joint,[0,0,0]);obj.rotation_mode='XYZ'
        obj.rotation_euler=np.radians(value.get('rot',[0,0,0]) if isinstance(value,dict) else value)
        if joint=='Root':obj.location=np.array(obj['rest_location'])+(value.get('pos',[0,0,0]) if isinstance(value,dict) else [0,0,0])
    bpy.context.view_layer.update()
    vertices=np.concatenate([posed_vertices(m,pose,rig) for m in meshes])
    master=read_png(folder/settings['master']);h,w=master.shape[:2]
    direction=np.array(display.get('camera_direction',[.65,1,-.12]),float);direction/=np.linalg.norm(direction)
    right=np.cross(direction,[0,0,1]);right/=np.linalg.norm(right);up=np.cross(right,direction)
    x=vertices@right;y=vertices@up
    bounds=display.get('master_bbox',[46,73,961,1443]);mx0,my0,mx1,my1=bounds
    scale=max((y.max()-y.min())/(my1-my0),(x.max()-x.min())/(mx1-mx0))
    target=vertices.mean(axis=0)
    target+=right*((x.min()+x.max())/2-target@right-((mx0+mx1)/2-w/2)*scale)
    target+=up*((y.min()+y.max())/2-target@up+((my0+my1)/2-h/2)*scale)
    scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE_NEXT'
    scene.render.resolution_x=w;scene.render.resolution_y=h;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGB';scene.render.film_transparent=False
    scene.view_settings.view_transform='Standard';scene.view_settings.look='None';scene.view_settings.exposure=0
    if scene.world is None:scene.world=bpy.data.worlds.new('SurfaceNeutralWorld')
    scene.world.use_nodes=True;world=scene.world.node_tree.nodes.get('Background')
    world.inputs['Color'].default_value=(.65,.65,.65,1);world.inputs['Strength'].default_value=.65
    for obj in list(scene.objects):
        if obj.type=='LIGHT':bpy.data.objects.remove(obj,do_unlink=True)
    for name,offset,power in [('SurfaceKey',(-4,-6,7),650),('SurfaceFill',(4,-3,3),280),('SurfaceRim',(1,4,6),400)]:
        data=bpy.data.lights.new(name,'AREA');data.energy=power;data.size=5
        obj=bpy.data.objects.new(name,data);scene.collection.objects.link(obj);obj.location=target+offset
        obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
    camera=bpy.data.cameras.new('SurfaceMasterCamera');camera.type='ORTHO';camera.ortho_scale=scale*max(h,w)
    obj=bpy.data.objects.new(camera.name,camera);scene.collection.objects.link(obj);obj.location=target-direction*30
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler();scene.camera=obj
    output=folder/f"beauty-{config['body']}-master-angle.png";scene.render.filepath=str(output)
    bpy.ops.render.render(write_still=True)
    write_png(folder/'compare-master.png',np.concatenate((master,read_png(output)),axis=1))
    write_json(folder/'master-camera.json',{'pose':'surface-master-pose.json (display only; clips unchanged)',
        'direction':direction.tolist(),'target':target.tolist(),'orthographic_scale':camera.ortho_scale,
        'angle_status':'estimated from master; original master camera unavailable','compare_master':str(folder/'compare-master.png')})


if __name__=='__main__':
    args=sys.argv[sys.argv.index('--')+1:];render_master(Path(args[0]),'--preview' in args)
