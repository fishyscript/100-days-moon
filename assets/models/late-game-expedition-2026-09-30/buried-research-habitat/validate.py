"""Fresh-file GLB/FBX validation and exported-art render; no authoring meshes reused."""
import bpy,bmesh,json,math
from pathlib import Path
from mathutils import Vector
OUT=Path(__file__).resolve().parent
def inspect(objects):
 meshes=[o for o in objects if o.type=='MESH'];pts=[o.matrix_world@v.co for o in meshes for v in o.data.vertices]
 topology=[]
 for o in meshes:
  bm=bmesh.new();bm.from_mesh(o.data);bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00001)
  boundary=sum(e.is_boundary for e in bm.edges);nonmanifold=sum(not e.is_manifold and not e.is_boundary for e in bm.edges)
  if boundary or nonmanifold or bm.calc_volume(signed=True)<-.00001:topology.append({'name':o.name,'boundary_edges':boundary,'nonmanifold_edges':nonmanifold,'signed_volume':bm.calc_volume(signed=True)})
  bm.free()
 return {'mesh_objects':len(meshes),'triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in meshes),'vertices':len(pts),'bounds_min':[min(v[i] for v in pts) for i in range(3)],'bounds_max':[max(v[i] for v in pts) for i in range(3)],'nonfinite_vertices':sum(not all(math.isfinite(x) for x in v) for v in pts),'missing_uv':[o.name for o in meshes if not o.data.uv_layers],'missing_material':[o.name for o in meshes if not o.data.materials],'zero_area_faces':sum(p.area<1e-10 for o in meshes for p in o.data.polygons),'topology_exceptions':topology,'embedded_texture_images':[im.name for im in bpy.data.images if im.packed_file],'names':[o.name for o in meshes]}
results={}
for suffix in ['near','lod1','lod2','collision']:
 bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.gltf(filepath=str(OUT/('buried-research-habitat-'+suffix+'.glb')))
 results[suffix]=inspect(list(bpy.context.scene.objects))
bpy.ops.wm.read_factory_settings(use_empty=True);bpy.ops.import_scene.fbx(filepath=str(OUT/'buried-research-habitat-near.fbx'))
results['fbx']=inspect(list(bpy.context.scene.objects))
results['fbx_glb_bounds_max_abs_difference']=max(abs(results['fbx'][key][i]-results['near'][key][i]) for key in ['bounds_min','bounds_max'] for i in range(3))
# Reuse only photographic presentation, never authored asset meshes.
bpy.ops.wm.open_mainfile(filepath=str(OUT/'Buried_Research_Habitat.blend'))
for o in list(bpy.data.objects):
 if not any(c.name=='PRESENTATION' for c in o.users_collection):bpy.data.objects.remove(o,do_unlink=True)
bpy.ops.import_scene.gltf(filepath=str(OUT/'buried-research-habitat-near.glb'))
scene=bpy.context.scene;scene.camera=bpy.data.objects['Hero'];scene.render.filepath=str(OUT/'preview-reimport-glb.png');bpy.ops.render.render(write_still=True)
for suffix in ('lod1','lod2'):
 for o in list(bpy.data.objects):
  if not any(c.name=='PRESENTATION' for c in o.users_collection):bpy.data.objects.remove(o,do_unlink=True)
 bpy.ops.import_scene.gltf(filepath=str(OUT/('buried-research-habitat-'+suffix+'.glb')))
 scene.render.filepath=str(OUT/('preview-'+suffix+'.png'));bpy.ops.render.render(write_still=True)
results['validation_scope']='Fresh Blender GLB and FBX import, finite vertex/material/UV/triangle/bounds checks, independent near-GLB render. No Studio or live collision proof.'
source=json.loads((OUT/'mesh-report.json').read_text());failures=[]
for key in ('near','lod1','lod2','fbx'):
 r=results[key];expected=source['near' if key=='fbx' else key]
 if r['triangles']!=expected['triangles'] or r['mesh_objects']!=expected['objects']:failures.append(key+': export count mismatch')
 if r['nonfinite_vertices'] or r['missing_uv'] or r['missing_material'] or r['zero_area_faces']:failures.append(key+': mesh integrity failure')
 if not r['embedded_texture_images']:failures.append(key+': packed images missing')
if results['fbx_glb_bounds_max_abs_difference']>.01:failures.append('FBX bounds mismatch')
if source['route_audit']['collisions']:failures.append('Source route collision')
results['failures']=failures;results['status']='PASS' if not failures else 'FAIL'
(OUT/'export-validation.json').write_text(json.dumps(results,indent=2))
print('VALIDATION_COMPLETE',flush=True)
if failures:raise SystemExit(str(failures))
