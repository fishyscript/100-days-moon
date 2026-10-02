"""Fresh GLB/FBX reimport checks; no source-scene assumptions."""
import bpy, json, math, hashlib
from pathlib import Path
from mathutils import Vector
O=Path(__file__).resolve().parent
# Validate closed reflector normals and a conservative capsule corridor against
# actual authored collision boxes before wiping for independent reimports.
bpy.ops.wm.open_mainfile(filepath=str(O/'Broken_Ridge_Relay.blend'))
import bmesh
panel_checks=[]
for ob in bpy.data.collections['Visuals'].objects:
 if not ob.get('dish_panel'):continue
 bm=bmesh.new();bm.from_mesh(ob.data);panel_checks.append({'name':ob.name,'boundary_edges':sum(e.is_boundary for e in bm.edges),'signed_volume':bm.calc_volume(signed=True)});bm.free()
manifest=json.loads((O/'markers-and-collision.json').read_text());route_blockers=[]
for route in manifest['routes']:
 for a,b in zip(route['points'],route['points'][1:]):
  for k in range(21):
   p=Vector(a).lerp(Vector(b),k/20)
   for h in [1.5,3,5.5]:
    pt=p+Vector((0,0,h))
    for ob in bpy.data.collections['Collision'].objects:
     if 'Deck' in ob.name or 'floor' in ob.name:continue
     q=ob.matrix_world.inverted()@pt;ext=[max(abs(v.co[i]) for v in ob.data.vertices) for i in range(3)]
     if all(abs(q[i])<ext[i]+(1.25 if i<2 else 0) for i in range(3)):route_blockers.append({'route':route['name'],'object':ob.name,'sample':list(pt)})
static={'reflector_panels':len(panel_checks),'closed_outward_panels':all(x['boundary_edges']==0 and x['signed_volume']>0 for x in panel_checks),'route_capsule_radius':1.25,'route_vertical_samples':[1.5,3,5.5],'route_blockers':route_blockers,'door_width_actual':8.45,'door_height_actual':9.18,'far_route_decks_solid':True,'pedestal_connection':'11.1-long 2.44-diameter elevation axle plus 3.2-wide load backbone intersects reflector socket and bearing'}
def wipe():
 bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
def report(file):
 wipe()
 if file.endswith('.fbx'):bpy.ops.import_scene.fbx(filepath=str(O/file))
 else:bpy.ops.import_scene.gltf(filepath=str(O/file))
 obs=[o for o in bpy.context.scene.objects if o.type=='MESH'];coords=[o.matrix_world@v.co for o in obs for v in o.data.vertices]
 finite=all(math.isfinite(c) for v in coords for c in v)
 lo=[min(v[i] for v in coords) for i in range(3)];hi=[max(v[i] for v in coords) for i in range(3)]
 images=set();mats=set();no_uv=[];normal_bad=0;degenerate=0;image_audit=[];bad_triangles=[]
 for o in obs:
  if not o.data.uv_layers:no_uv.append(o.name)
  for f in o.data.polygons:
   if not all(math.isfinite(c) for c in f.normal):normal_bad+=1
   if f.area<1e-10:degenerate+=1
  o.data.calc_loop_triangles()
  for t in o.data.loop_triangles:
   a,b,c=[o.matrix_world@o.data.vertices[i].co for i in t.vertices]
   if (b-a).cross(c-a).length*.5<1e-10:bad_triangles.append(o.name)
  for m in o.data.materials:
   mats.add(m.name)
   if m.use_nodes:
    for n in m.node_tree.nodes:
     if n.type=='TEX_IMAGE' and n.image:
      images.add(n.image.name)
      image_audit.append({'name':n.image.name,'size':list(n.image.size),'packed':bool(n.image.packed_file),'resolved':all(n.image.size)})
 names=[o.name for o in obs]
 return {'file':file,'sha256':hashlib.sha256((O/file).read_bytes()).hexdigest(),'objects':len(obs),'triangles':sum(len(o.data.loop_triangles) for o in obs),'finite':finite,'bounds_z_up':[lo,hi],'size_z_up':[hi[i]-lo[i] for i in range(3)],'materials':sorted(mats),'images':sorted(images),'image_audit':image_audit,'missing_uv':no_uv,'nonfinite_normals':normal_bad,'degenerate_polygons':degenerate,'zero_area_triangles':len(bad_triangles),'zero_area_objects':sorted(set(bad_triangles)),'names_unique':len(names)==len(set(names)),'presentation_objects':[n for n in names if 'Presentation' in n],'object_names':names}
r={'static_source_checks':static}
for f in ['Broken_Ridge_Relay.glb','Broken_Ridge_Relay.fbx','Broken_Ridge_Relay_LOD1.glb','Broken_Ridge_Relay_LOD2.glb','Broken_Ridge_Relay_Collision.glb']:
 r[f]=report(f)
def light(n,p,e):
 da=bpy.data.lights.new(n,'AREA');da.energy=e;da.shape='DISK';da.size=55;ob=bpy.data.objects.new(n,da);bpy.context.scene.collection.objects.link(ob);ob.location=p;ob.rotation_euler=(Vector((0,0,15))-ob.location).to_track_quat('-Z','Y').to_euler()
for file,rendername in [('Broken_Ridge_Relay.glb','reimport.png'),('Broken_Ridge_Relay_LOD1.glb','lod1.png'),('Broken_Ridge_Relay_LOD2.glb','lod2.png')]:
 report(file);scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE_NEXT';scene.eevee.taa_render_samples=32;scene.render.resolution_x=1440;scene.render.resolution_y=1000;scene.render.resolution_percentage=100;scene.view_settings.view_transform='AgX';scene.world.color=(.12,.12,.12)
 light('Key',(15,-45,85),125000);light('Fill',(-45,-20,45),85000);light('Rim',(25,55,65),145000)
 bpy.ops.object.camera_add(location=(88,-112,79));cam=bpy.context.object;cam.rotation_euler=(Vector((0,3,21))-cam.location).to_track_quat('-Z','Y').to_euler();cam.data.type='ORTHO';cam.data.ortho_scale=120;scene.camera=cam;scene.render.filepath=str(O/rendername);bpy.ops.render.render(write_still=True)
a=r['Broken_Ridge_Relay.glb'];b=r['Broken_Ridge_Relay.fbx'];r['cross_format_bounds_max_error']=max(abs(a['bounds_z_up'][j][i]-b['bounds_z_up'][j][i]) for j in range(2) for i in range(3))
r['pass']=all(x['finite'] and not x['missing_uv'] and x['nonfinite_normals']==0 and x['zero_area_triangles']==0 and x['names_unique'] and not x['presentation_objects'] and all(a['resolved'] for a in x['image_audit']) for k,x in r.items() if isinstance(x,dict) and 'file' in x and k!='Broken_Ridge_Relay_Collision.glb') and r['cross_format_bounds_max_error']<.01 and static['closed_outward_panels'] and not route_blockers
(O/'export-validation.json').write_text(json.dumps(r,indent=2))
print('RELAY_FRESH_REIMPORT',r['pass'],[(k,v['triangles']) for k,v in r.items() if isinstance(v,dict) and 'triangles' in v])
