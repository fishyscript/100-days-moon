"""Additional master-angle idle beauty; never overwrites the T-pose native file."""
import sys,json
from pathlib import Path
import bpy,numpy as np
from mathutils import Vector
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip
from rig import JOINTS
bpy.ops.wm.open_mainfile(filepath=str(F/'Alien_Scythe.blend'))
pose=Clip(json.loads((F/'anims/idle.json').read_text())).pose(0)
for joint,(_,part) in JOINTS.items():
    o=bpy.data.objects[part];v=pose[joint];o.rotation_mode='XYZ';o.rotation_euler=np.radians(v['rot'] if isinstance(v,dict) else v)
    if joint=='Root':o.location=np.array(o['rest_location'])+v['pos']
scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE_NEXT';scene.render.resolution_x=1000;scene.render.resolution_y=1200;scene.render.resolution_percentage=100
scene.world.color=(.25,.25,.25);scene.view_settings.view_transform='Standard';scene.view_settings.look='None';scene.view_settings.exposure=0
for obj in list(scene.objects):
    if obj.type=='LIGHT':bpy.data.objects.remove(obj,do_unlink=True)
target=Vector((0,-.15,3.3))
for name,pos,power,size in [('Key',(-4,-6,9),350,5),('Fill',(4,-4,7),150,5),('Rim',(1,4,8),400,4)]:
    light=bpy.data.lights.new('Pose'+name,'AREA');light.energy=power;light.size=size;o=bpy.data.objects.new(light.name,light);scene.collection.objects.link(o);o.location=pos;o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler()
camera=bpy.data.cameras.new('MasterPoseCamera');camera.type='ORTHO';camera.ortho_scale=8.7;o=bpy.data.objects.new(camera.name,camera);scene.collection.objects.link(o);o.location=(-11,-17,9);o.rotation_euler=(target-o.location).to_track_quat('-Z','Y').to_euler();scene.camera=o
scene.render.filepath=str(F/'beauty-Scythe-idle-master-angle.png');bpy.ops.render.render(write_still=True)
print('Additional idle beauty saved; T-pose .blend unchanged.')
