"""Extra posed preview from the cannon-side camera; never save over rest pose."""
import json,sys
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from anim import Clip
from rig import JOINTS
bpy.ops.wm.open_mainfile(filepath=str(F/'Alien_Lancer.blend'))
scene=bpy.context.scene
scene.render.resolution_x=900;scene.render.resolution_y=1200
target=Vector((0,0,3.5))
camera=bpy.data.objects['Camera-three-quarter']
camera.location=target+Vector((-11,-16,6))
camera.rotation_euler=(target-camera.location).to_track_quat('-Z','Y').to_euler()
camera.data.ortho_scale=8.0;scene.camera=camera
for name,t in [('idle',0),('attack',.4)]:
    p=Clip(json.loads((F/'anims'/f'{name}.json').read_text())).pose(t)
    for j,(_,part) in JOINTS.items():
        obj=bpy.data.objects[part];v=p[j]
        rot=v['rot'] if isinstance(v,dict) else v
        pos=v['pos'] if isinstance(v,dict) else [0,0,0]
        obj.rotation_mode='XYZ';obj.rotation_euler=np.radians(rot)
        obj.location=np.array(obj['rest_location'])+pos
    bpy.context.view_layer.update()
    scene.render.filepath=str(F/f'beauty-Lancer-{name}-posed.png')
    bpy.ops.render.render(write_still=True)
print('Rendered two posed previews; rest blend unchanged.')
