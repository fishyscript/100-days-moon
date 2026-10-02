"""Create, export and render the six editable food pickups with Blender 4.4."""
import bpy,bmesh,sys,json,math
from pathlib import Path
from mathutils import Vector
OUT=Path(__file__).resolve().parent;sys.path.insert(0,str(OUT))
import food_common as C
import food_rations,food_provisions
C.setup();food_rations.build(C);food_provisions.build(C)
for item in C.ITEMS.values():
 for ob in item['collection'].objects:
  if ob.type=='MESH':
   bm=bmesh.new();bm.from_mesh(ob.data);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(ob.data);bm.free()
bpy.context.view_layer.update()
ORDER=['Ration_Bar','Dried_Fruit_Pouch','Protein_Tin','Nutrient_Paste_Tube','Cracker_Pack','Expedition_Meal_Tray']
EX=bpy.data.collections.new('EXPORT_ASSEMBLIES');bpy.context.scene.collection.children.link(EX)
exports={};reports={}
def art(name):return [o for o in C.ITEMS[name]['collection'].objects if o.type in ('MESH','FONT','CURVE')]
for name in ORDER:
 bb=C.bounds(art(name));shift=Vector(((bb['min'][0]+bb['max'][0])*.5,(bb['min'][1]+bb['max'][1])*.5,bb['min'][2]))
 for ob in art(name):ob.location-=shift
bpy.context.view_layer.update()
def combine(name):
 # Evaluate copies, retain the complete editable primitives/text in the source.
 deps=bpy.context.evaluated_depsgraph_get();vs=[];faces=[];indices=[];palette=list(C.M.values())
 for old in art(name):
  ev=old.evaluated_get(deps);me=ev.to_mesh();offset=len(vs)
  vs.extend(tuple(old.matrix_world@v.co) for v in me.vertices)
  for p in me.polygons:
   faces.append(tuple(offset+i for i in p.vertices))
   source_mat=me.materials[p.material_index] if len(me.materials) else C.M['ivory']
   indices.append([m.name for m in palette].index(source_mat.name))
  ev.to_mesh_clear()
 data=bpy.data.meshes.new(name+'_export');data.from_pydata(vs,[],faces);data.update()
 for m in palette:data.materials.append(m)
 for poly,idx in zip(data.polygons,indices):poly.material_index=idx
 bm=bmesh.new();bm.from_mesh(data);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-6);bmesh.ops.triangulate(bm,faces=list(bm.faces))
 bad=[f for f in bm.faces if ((f.verts[1].co-f.verts[0].co).cross(f.verts[2].co-f.verts[0].co)).length*.5<1e-8]
 if bad:bmesh.ops.delete(bm,geom=bad,context='FACES_ONLY')
 bmesh.ops.delete(bm,geom=[v for v in bm.verts if not v.link_faces],context='VERTS')
 bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(data);bm.free()
 uv=data.uv_layers.new(name='PaletteUV')
 for p in data.polygons:
  for li in p.loop_indices:uv.data[li].uv=((p.material_index+.5)/16,.5)
 data.update();ob=bpy.data.objects.new(name, data);EX.objects.link(ob)
 return ob,len(bad)
for name in ORDER:
 ob,removed=combine(name);exports[name]=ob;bpy.context.view_layer.update()
 bb=C.bounds([ob]);shift=Vector(((bb['min'][0]+bb['max'][0])*.5,(bb['min'][1]+bb['max'][1])*.5,bb['min'][2]))
 for v in ob.data.vertices:v.co-=shift
 for source_ob in art(name):source_ob.location-=shift
 ob.data.update();bpy.context.view_layer.update()
 source_bounds=C.bounds(art(name));bbox=C.bounds([ob])
 reports[name]={'triangles':len(ob.data.polygons),'objects':1,'editable_parts':len(art(name)),
  'bounds':bbox,'source_bounds':source_bounds,'removed_subpixel_triangles':removed,'glb':name+'.glb','fbx':name+'.fbx'}
 C.select([ob]);bpy.ops.export_scene.gltf(filepath=str(OUT/(name+'.glb')),export_format='GLB',use_selection=True,export_yup=True)
 bpy.ops.export_scene.fbx(filepath=str(OUT/(name+'.fbx')),use_selection=True,object_types={'MESH'},add_leaf_bones=False,path_mode='COPY',embed_textures=True,axis_forward='-Z',axis_up='Y',apply_scale_options='FBX_SCALE_NONE',use_mesh_modifiers=True)
 for o in art(name):o.hide_render=True
 ob.hide_render=True;ob.hide_set(True)
# Layout is kept only in the combined review file and documented in the manifest.
offsets={name:((i%3-1)*3.7,(.5-i//3)*4.2,0) for i,name in enumerate(ORDER)}
for name in ORDER:
 C.ITEMS[name]['root'].location=offsets[name];exports[name].location=offsets[name]
 reports[name]['gallery_offset']=offsets[name]
bpy.context.view_layer.update();C.select(list(exports.values()))
bpy.ops.export_scene.gltf(filepath=str(OUT/'Outcrop_Food_Resources.glb'),export_format='GLB',use_selection=True,export_yup=True)
for o in exports.values():o.hide_render=True;o.hide_set(True)
for name in ORDER:
 for o in art(name):o.hide_render=False
P=bpy.data.collections.new('PRESENTATION');bpy.context.scene.collection.children.link(P)
def present(o):
 for c in list(o.users_collection):c.objects.unlink(o)
 P.objects.link(o);return o
bg=bpy.data.materials.new('StudioSurface');bg.diffuse_color=(.075,.095,.10,1);bg.use_nodes=True
bg.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value=(.075,.095,.10,1)
bg.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value=.85
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.018));ground=present(bpy.context.object);ground.name='PresentationGround';ground.data.materials.append(bg)
def area(name,loc,power,size,target,color=(1,1,1)):
 d=bpy.data.lights.new(name,'AREA');d.energy=power;d.size=size;d.color=color
 o=bpy.data.objects.new(name,d);P.objects.link(o);o.location=loc;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
area('Key',(-5,-7,13),2100,8,(0,0,0),(1,.89,.75));area('Fill',(8,-2,9),1550,7,(0,0,0),(.73,.88,1));area('Rim',(0,8,12),1900,6,(0,0,0))
def camera(name,loc,target,scale):
 d=bpy.data.cameras.new(name);d.type='ORTHO';d.ortho_scale=scale
 o=bpy.data.objects.new(name,d);P.objects.link(o);o.location=loc;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();return o
scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE_NEXT';scene.render.image_settings.file_format='PNG';scene.render.resolution_percentage=100
scene.render.resolution_x=1600;scene.render.resolution_y=1160
scene.world.use_nodes=True;scene.world.node_tree.nodes['Background'].inputs[0].default_value=(.20,.24,.29,1);scene.world.node_tree.nodes['Background'].inputs[1].default_value=.4
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
hero=camera('Lineup',(7,-13,19),(0,0,.5),13.8);reverse=camera('Reverse',(-7,13,16),(0,0,.5),13.8)
top=camera('Top',(0,0,25),(0,0,0),12.5)
scene.camera=hero
(OUT/'mesh-report.json').write_text(json.dumps({'items':reports,'total_triangles':sum(r['triangles'] for r in reports.values()),'units':'One authored unit is one intended Roblox stud; Z up','scope':'Offline food asset authoring; no gameplay integration'},indent=2))
C.select([]);bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Outcrop_Food_Resources.blend'))
def render(filename,cam):
 scene.camera=cam;scene.render.filepath=str(OUT/filename);bpy.ops.render.render(write_still=True);print('RENDER',filename,flush=True)
if '--skip-renders' not in sys.argv:
 render('preview-lineup.png',hero);render('preview-reverse.png',reverse);render('preview-top.png',top)
 for name in ORDER:
  for other in ORDER:
   for o in art(other):o.hide_render=(other!=name)
  root=C.ITEMS[name]['root'];old=root.location.copy();root.location=(0,0,0);bpy.context.view_layer.update()
  bb=reports[name]['bounds'];target=(0,0,(bb['max'][2]+bb['min'][2])*.48)
  d=max(bb['max'][i]-bb['min'][i] for i in range(3));cam=camera(name+'_Hero',(4,-6,6),target,max(3.7,d*1.6))
  scene.render.resolution_x=1000;scene.render.resolution_y=1000
  render(name+'.png',cam);root.location=old
 # Prove the actual combined exported file in an empty art scene using saved lighting.
 for name in ORDER:
  for o in art(name):o.hide_render=True
 before=set(bpy.data.objects);bpy.ops.import_scene.gltf(filepath=str(OUT/'Outcrop_Food_Resources.glb'))
 imported=[o for o in bpy.data.objects if o not in before]
 scene.render.resolution_x=1600;scene.render.resolution_y=1160;render('preview-reimport.png',hero)
 for o in imported:bpy.data.objects.remove(o,do_unlink=True)
print('BUILD_COMPLETE',json.dumps({n:r['triangles'] for n,r in reports.items()}),flush=True)
