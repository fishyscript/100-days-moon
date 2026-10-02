"""Batch exported assemblies while preserving each editable source component."""
from pathlib import Path
import bpy,json
OUT=Path(__file__).resolve().parent
bpy.ops.wm.open_mainfile(filepath=str(OUT/'Buried_Research_Habitat.blend'))
for collection in list(bpy.data.collections):
 if collection.name.startswith('EXPORT_BATCH_'):
  for obj in list(collection.objects):bpy.data.objects.remove(obj,do_unlink=True)
  bpy.data.collections.remove(collection)
source_groups={o.name:c.name[4:] for c in bpy.data.collections if c.name.startswith('ART_') for o in c.objects}
report=json.loads((OUT/'mesh-report.json').read_text())
for suffix,prefix,collections in [('near','','ART_'),('lod1','LOD1_','LOD1_Hidden'),('lod2','LOD2_','LOD2_Hidden')]:
 target=bpy.data.collections.new('EXPORT_BATCH_'+suffix);bpy.context.scene.collection.children.link(target)
 groups={}
 for c in list(bpy.data.collections):
  if not c.name.startswith(collections):continue
  for src in c.objects:
   if src.type!='MESH':continue
   key=source_groups[src.name[len(prefix):]]
   copy=src.copy();copy.data=src.data.copy();target.objects.link(copy)
   copy.hide_render=False;copy.hide_set(False)
   assert len(copy.data.uv_layers)==1,(src.name,len(copy.data.uv_layers))
   copy.data.uv_layers[0].name='AssetUV'
   groups.setdefault(key,[]).append(copy)
 outputs=[]
 for key,pieces in sorted(groups.items()):
  bpy.ops.object.select_all(action='DESELECT')
  for o in pieces:o.select_set(True)
  bpy.context.view_layer.objects.active=pieces[0];bpy.ops.object.join();o=bpy.context.object
  o.name=suffix.upper()+'_'+key;bpy.context.scene.cursor.location=(0,0,0)
  bpy.ops.object.origin_set(type='ORIGIN_CURSOR');bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
  outputs.append(o)
 bpy.ops.object.select_all(action='DESELECT')
 for o in outputs:o.select_set(True)
 bpy.context.view_layer.objects.active=outputs[0]
 bpy.ops.export_scene.gltf(filepath=str(OUT/('buried-research-habitat-'+suffix+'.glb')),use_selection=True,export_format='GLB',export_yup=True,export_apply=True)
 if suffix=='near':bpy.ops.export_scene.fbx(filepath=str(OUT/'buried-research-habitat-near.fbx'),use_selection=True,object_types={'MESH'},apply_unit_scale=False,global_scale=1,axis_forward='-Z',axis_up='Y',path_mode='COPY',embed_textures=True,use_mesh_modifiers=True,add_leaf_bones=False,bake_anim=False)
 triangles=0
 for o in outputs:o.data.calc_loop_triangles();triangles+=len(o.data.loop_triangles);o.hide_render=True;o.hide_set(True)
 previous=report[suffix]
 assert triangles==previous['triangles'],(suffix,triangles,previous)
 report[suffix]={'objects':len(outputs),'triangles':triangles,'editable_source_objects':previous.get('editable_source_objects',previous['objects']),'assembly_names':[o.name for o in outputs]}
 target.hide_render=True;target.hide_viewport=True
bpy.ops.object.select_all(action='DESELECT')
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Buried_Research_Habitat.blend'))
(OUT/'mesh-report.json').write_text(json.dumps(report,indent=2))
print('BATCHED_EXPORTS',json.dumps({key:{k:v for k,v in report[key].items() if k!='assembly_names'} for key in ('near','lod1','lod2')}),flush=True)
