"""Headless surface iteration: rest comparisons and master render, no export."""
import json
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
import bpy
from build_common import load_build,mesh_report,create_objects
from rig import make_rig,create_empties,validate_rig
from compare import compare_views
from geometry import write_json
from review_surface import render_master

folder=Path(sys.argv[sys.argv.index('--')+1]);bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
context=load_build(folder);report=mesh_report(context.meshes)
rig=make_rig(context.meshes,context.metadata,context.joints,context.root,context.equipment,context.attachments)
validate_rig(rig);write_json(folder/f"rig-{context.metadata['body']}.json",rig)
write_json(folder/'.runtime/surface-preview-report.json',report)
objects=create_objects(context);create_empties(rig,objects)
compare=compare_views(context.meshes,context.references,context.palette,folder)
bpy.ops.wm.save_as_mainfile(filepath=str(folder/'.runtime/surface-preview.blend'))
settings=json.loads((folder/context.config['surface']).read_text())
if '--no-master' not in sys.argv:render_master(folder,preview=True)
print('SURFACE PREVIEW',json.dumps({'triangles':report['triangles'],'objects':report['object_count'],
      'geometry_pass':report['geometry_pass'],'ious':{v:r['iou'] for v,r in compare.items()}}),flush=True)
