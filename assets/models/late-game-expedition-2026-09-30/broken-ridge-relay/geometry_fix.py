"""Apply review fixes to saved authoring scene. Full build.py includes these."""
import bpy,bmesh,math
from pathlib import Path
from mathutils import Vector,Matrix
O=Path(__file__).resolve().parent;bpy.ops.wm.open_mainfile(filepath=str(O/'Broken_Ridge_Relay.blend'))
routes={'Main_Approach':[(0,-38,.1),(0,-23,2.12)],'Door_Landing':[(0,-23,2.12),(0,-18.9,2.12)],'West_Approach':[(-35,-30,.1),(-33,-15,2.2)],'West_Service_Walk':[(-33,-15,2.2),(-33,7,2.2)],'West_Connector':[(-33,-15,2.2),(-15,-15,2.2)],'Rear_Service_Link':[(-28,7,2.2),(-5,7,2.2)]}
for ob in list(bpy.data.collections['Visuals'].objects)+list(bpy.data.collections['Collision'].objects):
 for n,(a,b) in routes.items():
  if ob.name.startswith(n+'_Deck'):
   t=(Vector(b)-Vector(a)).normalized();side=Vector((t.y,-t.x,0)).normalized();normal=side.cross(t).normalized();ob.rotation_euler=Matrix((side,t,normal)).transposed().to_euler()
 if ob.name in ['Shelter_Warning','Interior_Service_Sign']:
  bm=bmesh.new();bm.from_mesh(ob.data);bmesh.ops.triangulate(bm,faces=list(bm.faces));bad=[f for f in bm.faces if f.calc_area()<1e-7]
  if bad:bmesh.ops.delete(bm,geom=bad,context='FACES_ONLY')
  bm.to_mesh(ob.data);bm.free()
scene=bpy.context.scene;cam=scene.camera
def render(n,p,t,s):
 cam.location=p;cam.rotation_euler=(Vector(t)-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.ortho_scale=s;scene.render.filepath=str(O/n);bpy.ops.render.render(write_still=True)
render('hero.png',(88,-112,79),(0,3,21),120);render('reverse.png',(-84,99,71),(0,3,20),113);render('layout.png',(0,-20,145),(0,-2,0),105)
for ob in bpy.data.collections['Visuals'].objects:
 if ob.get('roof_cutaway'):ob.hide_render=True
render('interior.png',(26,-43,31),(0,-9,5),42)
for ob in bpy.data.collections['Visuals'].objects:ob.hide_render=False
render('detail.png',(44,-39,44),(5,15,30),64)
cam.location=(88,-112,79);cam.rotation_euler=(Vector((0,3,21))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.ortho_scale=120
import json
manifest=json.loads((O/'markers-and-collision.json').read_text());manifest['colliders']=[{'name':ob.name,'center':list(ob.location),'dimensions':list(ob.dimensions),'rotation_euler':list(ob.rotation_euler)} for ob in bpy.data.collections['Collision'].objects];(O/'markers-and-collision.json').write_text(json.dumps(manifest,indent=2))
bpy.ops.wm.save_as_mainfile(filepath=str(O/'Broken_Ridge_Relay.blend'))
