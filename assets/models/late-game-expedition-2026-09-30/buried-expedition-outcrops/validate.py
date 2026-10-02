"""Independent fresh import checks of every deliverable, plus real GLB render."""
import bpy,bmesh,json,math
from pathlib import Path
from mathutils import Vector
OUT=Path(__file__).resolve().parent;manifest=json.loads((OUT/'manifest.json').read_text())
def inspect():
 meshes=[o for o in bpy.context.scene.objects if o.type=='MESH'];points=[o.matrix_world@v.co for o in meshes for v in o.data.vertices];issues=[];uv_errors=[]
 for o in meshes:
  bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-5)
  if any(not e.is_manifold for e in bm.edges):issues.append({'name':o.name,'nonmanifold_edges':sum(not e.is_manifold for e in bm.edges)})
  bm.free()
  if 'RegolithHost' in o.name:
   uv=o.data.uv_layers.active
   for face in o.data.polygons:
    if face.normal.z<.9:continue
    for li in face.loop_indices:
     p=o.data.vertices[o.data.loops[li].vertex_index].co;v=uv.data[li].uv
     if max(abs(v.x-(.5+p.x/12)),abs(v.y-(.5+p.y/12)))>1e-5:uv_errors.append(o.name);break
 return {'mesh_objects':len(meshes),'roots':[o.name for o in bpy.context.scene.objects if o.type=='EMPTY' and o.parent is None],'triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in meshes),'bounds_min':[min(v[i] for v in points) for i in range(3)],'bounds_max':[max(v[i] for v in points) for i in range(3)],'nonfinite_vertices':sum(not all(math.isfinite(c) for c in v) for v in points),'missing_uv':[o.name for o in meshes if not o.data.uv_layers],'missing_material':[o.name for o in meshes if not o.data.materials],'zero_area_faces':sum(p.area<1e-10 for o in meshes for p in o.data.polygons),'topology_issues':issues,'host_12stud_uv_errors':sorted(set(uv_errors)),'images':[im.name for im in bpy.data.images if im.packed_file]}
report={};stage_geometry={}
for item in manifest['models']:
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(OUT/item['file']));report[item['name']]=inspect()
 roots=[o for o in bpy.context.scene.objects if o.parent is None];report[item['name']]['root_anchor_max_abs']=max(abs(v) for o in roots for v in o.location)
 stage_geometry[item['name']]={o.name.replace(item['name']+'_',''):sorted([tuple(round(x,5) for x in (o.matrix_world@v.co)) for v in o.data.vertices]) for o in bpy.context.scene.objects if o.type=='MESH' and 'RegolithHost' not in o.name}
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(OUT/'buried-expedition-outcrops.glb'));report['combined_glb']=inspect()
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.fbx(filepath=str(OUT/'buried-expedition-outcrops.fbx'));report['combined_fbx']=inspect()
report['fbx_glb_bounds_difference']=max(abs(report['combined_glb'][k][i]-report['combined_fbx'][k][i]) for k in ['bounds_min','bounds_max'] for i in range(3))
continuity=[]
for biome in sorted({i['biome'] for i in manifest['models']}):
 stages=[stage_geometry[biome+'_'+s] for s in ['Intact','Exposed','Spent']];common=set(stages[0])&set(stages[1])&set(stages[2]);mismatch=[k for k in common if not(stages[0][k]==stages[1][k]==stages[2][k])]
 continuity.append({'biome':biome,'identically_positioned_retained_meshes':len(common),'mismatched_retained_meshes':mismatch,'payload_meshes_removed_in_spent':sorted(set(stages[1])-set(stages[2]))})
report['stage_continuity']=continuity
failures=[]
if len(manifest['models'])!=15:failures.append('Expected 15 standalone models')
for item in manifest['models']:
 r=report[item['name']]
 for key in ['nonfinite_vertices','missing_uv','missing_material','zero_area_faces','topology_issues','host_12stud_uv_errors']:
  if r[key]:failures.append(item['name']+': '+key)
 if r['root_anchor_max_abs']>1e-5:failures.append(item['name']+': root anchor is not zero')
 if not r['images']:failures.append(item['name']+': no embedded texture images')
for name in ['combined_glb','combined_fbx']:
 r=report[name]
 for key in ['nonfinite_vertices','missing_uv','missing_material','zero_area_faces','topology_issues','host_12stud_uv_errors']:
  if r[key]:failures.append(name+': '+key)
 if len(r['roots'])!=15:failures.append(name+': expected 15 model roots')
 if not r['images']:failures.append(name+': no embedded texture images')
if report['fbx_glb_bounds_difference']>=.01:failures.append('FBX/GLB bounds differ by at least 0.01 stud')
for row in continuity:
 if row['mismatched_retained_meshes'] or row['identically_positioned_retained_meshes']==0:failures.append(row['biome']+': world-coordinate salvage continuity failed')
ground=json.loads((OUT/'ground-fit-validation.json').read_text());cases=sum(len(f['stages']) for f in ground['cases'])
if cases!=45 or not ground['all_pass']:failures.append('Expected 45 passing shared-anchor ground-fit cases')
report['ground_fit_cases']=cases;report['ground_fit_all_pass']=ground['all_pass'];report['failures']=failures;report['status']='PASS' if not failures else 'FAIL'
report['scope']='Independent fresh Blender import of all 15 standalone GLBs, combined GLB and FBX; closed topology, UV scale, anchors, bounds and retained-salvage positions. No Roblox runtime integration.'
(OUT/'export-validation.json').write_text(json.dumps(report,indent=2))
bpy.ops.wm.open_mainfile(filepath=str(OUT/'Buried_Expedition_Outcrops.blend'))
for o in list(bpy.data.objects):
 if any(c.name=='AuthoredOutcrops' for c in o.users_collection):bpy.data.objects.remove(o,do_unlink=True)
bpy.ops.import_scene.gltf(filepath=str(OUT/'buried-expedition-outcrops.glb'))
scene=bpy.context.scene;scene.camera=bpy.data.objects['StageLineup'];scene.render.filepath=str(OUT/'preview-reimport-glb.png');bpy.ops.render.render(write_still=True)
print('VALIDATION_COMPLETE',flush=True)
assert not failures, failures
