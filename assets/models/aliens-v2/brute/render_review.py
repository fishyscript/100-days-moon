"""Additional well-lit master-pose review; never changes the source exports."""
from pathlib import Path
import sys,json
import bpy
from mathutils import Vector
import numpy as np
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent/'kit'))
from anim import Clip
from rig import JOINTS

bpy.ops.wm.open_mainfile(filepath=str(HERE/'Alien_Brute.blend'))
scene=bpy.context.scene
clip=Clip(json.loads((HERE/'anims/idle.json').read_text()))
pose=clip.pose(0)
for name,(_,part) in JOINTS.items():
    obj=bpy.data.objects[part];v=pose[name]
    obj.rotation_euler=np.radians(v['rot'] if isinstance(v,dict) else v)
    obj.location=np.array(obj['rest_location'])+np.array(v.get('pos',[0,0,0]) if isinstance(v,dict) else [0,0,0])
for obj in list(bpy.data.objects):
    if obj.type in ('CAMERA','LIGHT'):bpy.data.objects.remove(obj,do_unlink=True)
scene.world.use_nodes=True
scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.72,.72,.72,1)
scene.world.node_tree.nodes['Background'].inputs[1].default_value=.45
scene.render.engine='BLENDER_EEVEE_NEXT';scene.eevee.taa_render_samples=48
scene.render.resolution_x=1000;scene.render.resolution_y=1100;scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG';scene.view_settings.view_transform='Standard'
target=Vector((0,0,3.7))
for name,pos,energy,size in [('Key',(-4,-6,10),1800,6),('Fill',(5,-4,6),1000,5),('Rim',(0,5,8),2200,5)]:
    data=bpy.data.lights.new(name,'AREA');data.energy=energy;data.shape='DISK';data.size=size
    obj=bpy.data.objects.new(name,data);scene.collection.objects.link(obj);obj.location=pos
    obj.rotation_euler=(target-obj.location).to_track_quat('-Z','Y').to_euler()
for view,pos in [('master',(10,-16,9)),('idle-front',(0,-20,5.2)),('idle-left',(-20,0,5.2))]:
    data=bpy.data.cameras.new(view);data.type='ORTHO';data.ortho_scale=9.1
    obj=bpy.data.objects.new(view,data);scene.collection.objects.link(obj);obj.location=pos
    obj.rotation_euler=(target-obj.location).to_track_quat('-Z','Y').to_euler();scene.camera=obj
    scene.render.filepath=str(HERE/f'beauty-Brute-{view}.png');bpy.ops.render.render(write_still=True)
