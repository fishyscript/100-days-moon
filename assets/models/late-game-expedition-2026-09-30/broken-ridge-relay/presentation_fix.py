"""Small presentation-only refinement, also reflected in build.py."""
import bpy,bmesh
from pathlib import Path
from mathutils import Vector
O=Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(O/'Broken_Ridge_Relay.blend'))
ground=bpy.data.objects['Presentation_ground'];ground.scale.x=800/340;ground.scale.y=800/340
for ob in bpy.data.collections['Visuals'].objects:
 if ob.type!='MESH':continue
 ob.data.calc_loop_triangles()
 if not any((ob.data.vertices[t.vertices[1]].co-ob.data.vertices[t.vertices[0]].co).cross(ob.data.vertices[t.vertices[2]].co-ob.data.vertices[t.vertices[0]].co).length<2e-10 for t in ob.data.loop_triangles):continue
 bm=bmesh.new();bm.from_mesh(ob.data);bmesh.ops.triangulate(bm,faces=list(bm.faces));bad=[f for f in bm.faces if f.calc_area()<1e-10];bmesh.ops.delete(bm,geom=bad,context='FACES_ONLY');bm.to_mesh(ob.data);bm.free()
scene=bpy.context.scene;cam=scene.camera;cam.location=(44,-39,44);cam.rotation_euler=(Vector((5,15,30))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.ortho_scale=64;scene.render.filepath=str(O/'detail.png');bpy.ops.render.render(write_still=True)
cam.location=(88,-112,79);cam.rotation_euler=(Vector((0,3,21))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.ortho_scale=120
bpy.ops.wm.save_as_mainfile(filepath=str(O/'Broken_Ridge_Relay.blend'))
