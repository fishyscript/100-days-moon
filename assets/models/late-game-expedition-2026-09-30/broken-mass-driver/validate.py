"""Fresh Blender source/export roundtrip validation and reimport renders."""
import bpy, math, json, hashlib
from pathlib import Path
from mathutils import Vector
OUT=Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(OUT/'Broken_Mass_Driver.blend'))
def meshes():return [o for o in bpy.context.scene.objects if o.type=='MESH' and not any(c.name.startswith('Presentation') for c in o.users_collection)]
def audit(objs):
 coords=[o.matrix_world@v.co for o in objs for v in o.data.vertices]
 mats={m for o in objs for m in o.data.materials if m}
 imgs={n.image for m in mats if m.use_nodes for n in m.node_tree.nodes if n.type=='TEX_IMAGE' and n.image}
 finite=all(math.isfinite(v) for o in objs for p in o.data.vertices for v in p.co)
 zeros=sum(1 for o in objs for p in o.data.polygons if p.area<1e-9)
 for o in objs:o.data.calc_loop_triangles()
 zero_triangles=sum(1 for o in objs for t in o.data.loop_triangles if t.area<1e-9)
 return {'objects':len(objs),'triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in objs),'bounds_z_up':{'min':[min(v[a] for v in coords) for a in range(3)],'max':[max(v[a] for v in coords) for a in range(3)]},'finite_geometry':finite,'zero_area_faces':zeros,'zero_area_triangles':zero_triangles,'missing_uv':[o.name for o in objs if not o.data.uv_layers],'material_count':len(mats),'materials':sorted(m.name for m in mats),'images':[{'name':im.name,'size':list(im.size),'packed':bool(im.packed_file),'path':im.filepath} for im in imgs],'names':[o.name for o in objs]}
report={'asset':'Broken Mass Driver','audit_context':'Fresh offline Blender process, no Studio play or import proof','source':audit(meshes())}
sourcebounds=report['source']['bounds_z_up']
for o in meshes():bpy.data.objects.remove(o,do_unlink=True)
for fname in ['Broken_Mass_Driver_Near.glb','Broken_Mass_Driver_LOD1.glb','Broken_Mass_Driver_LOD2.glb','Broken_Mass_Driver_Near.fbx','Broken_Mass_Driver_Collision.glb']:
 before=set(bpy.data.objects)
 if fname.endswith('glb'):bpy.ops.import_scene.gltf(filepath=str(OUT/fname))
 else:bpy.ops.import_scene.fbx(filepath=str(OUT/fname),use_custom_normals=True)
 imported=[o for o in bpy.data.objects if o not in before and o.type=='MESH'];a=audit(imported)
 a['file_bytes']=(OUT/fname).stat().st_size;a['sha256']=hashlib.sha256((OUT/fname).read_bytes()).hexdigest()
 a['bounds_max_absolute_drift_from_source']=max(abs(a['bounds_z_up'][lim][i]-sourcebounds[lim][i]) for lim in ['min','max'] for i in range(3))
 report[fname]=a
 if fname.endswith('.glb') and 'Collision' not in fname:
  bpy.context.scene.camera=bpy.data.objects['Hero'];bpy.context.scene.render.filepath=str(OUT/('preview-reimport.png' if 'Near' in fname else 'preview-'+('lod1' if 'LOD1' in fname else 'lod2')+'.png'));bpy.ops.render.render(write_still=True)
 for o in [o for o in bpy.data.objects if o not in before]:bpy.data.objects.remove(o,do_unlink=True)
report['navigation_contract']={'main_service_deck_clear_width':4.55,'coil_foot_nearest_edge_y':-10.7,'deck_inner_edge_y':-14.5,'separation':3.8,'minimum_crossover_end_to_launch_rail_edge':.94,'crossovers_x':[-42,44],'final_coil_foot_max_x':40.5,'break_crossover_min_x':41.75,'break_crossover_to_coil_foot_separation':1.25,'route_surface_grade_ramps':'Fully supported solid wedges','pending':'Human-scale avatar navigation and collision mapping in Roblox Studio'}
report['checks']={'all_imports_finite':all(a['finite_geometry'] for k,a in report.items() if isinstance(a,dict) and 'finite_geometry' in a),'all_art_imports_have_uv':all(not a['missing_uv'] for k,a in report.items() if isinstance(a,dict) and 'missing_uv' in a),'near_glb_bound_drift_under_0_001':report['Broken_Mass_Driver_Near.glb']['bounds_max_absolute_drift_from_source']<.001,'fbx_bound_drift_under_0_001':report['Broken_Mass_Driver_Near.fbx']['bounds_max_absolute_drift_from_source']<.001,'five_coil_subsystems':sum(1 for n in report['Broken_Mass_Driver_Near.glb']['names'] if '02_Coil_' in n)==5}
artnames=['Broken_Mass_Driver_Near.glb','Broken_Mass_Driver_LOD1.glb','Broken_Mass_Driver_LOD2.glb','Broken_Mass_Driver_Near.fbx']
importnames=artnames+['Broken_Mass_Driver_Collision.glb']
report['checks']['all_art_imports_have_uv']=all(not report[k]['missing_uv'] for k in artnames)
report['checks']['all_export_imports_zero_area_triangles_zero']=all(report[k]['zero_area_triangles']==0 for k in importnames)
report['checks']['all_art_texture_images_packed_and_resolved']=all(report[k]['images'] and all(im['packed'] and im['size']==[512,512] for im in report[k]['images']) for k in artnames)
report['checks']['all_art_materials_present']=all(report[k]['material_count']>=8 for k in artnames)
report['checks']['expected_art_object_counts']=all(report[k]['objects']==(6 if 'LOD2' in k else 12) for k in artnames)
report['checks']['five_coils_in_all_art_imports']=all(sum(1 for n in report[k]['names'] if '02_Coil_' in n)==5 for k in artnames)
report['checks']['no_presentation_in_art_imports']=all(not any('Presentation' in n or 'LUNAR_GROUND' in n for n in report[k]['names']) for k in artnames)
collision_manifest=json.loads((OUT/'collision-proxies.json').read_text())
report['checks']['collision_object_count_matches_manifest']=report['Broken_Mass_Driver_Collision.glb']['objects']==len(collision_manifest['boxes'])+len(collision_manifest['ramps'])
report['checks']['collision_names_prefixed']=all(n.startswith('COL_') for n in report['Broken_Mass_Driver_Collision.glb']['names'])
report['checks']['lod1_under_30k']=report['Broken_Mass_Driver_LOD1.glb']['triangles']<30000
report['checks']['lod2_under_8k']=report['Broken_Mass_Driver_LOD2.glb']['triangles']<8000
report['checks']['source_zero_area_triangles_zero']=report['source']['zero_area_triangles']==0
report['checks']['lod_bounds_drift_under_0_1']=all(report[k]['bounds_max_absolute_drift_from_source']<.1 for k in ['Broken_Mass_Driver_LOD1.glb','Broken_Mass_Driver_LOD2.glb'])
report['failures']=[k for k,v in report['checks'].items() if not v]
report['status']='PASS' if not report['failures'] else 'FAIL'
(OUT/'roundtrip-validation.json').write_text(json.dumps(report,indent=2));print(json.dumps(report['checks']),flush=True)
if report['failures']:raise SystemExit(1)
