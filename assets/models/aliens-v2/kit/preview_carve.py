"""Geometry-only iteration; keeps final exports and animation files untouched."""
import sys
from pathlib import Path
import bpy
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_common import load_build, mesh_report, create_objects
from rig import make_rig,create_empties
from compare import compare_views
from geometry import write_json
folder=Path(sys.argv[sys.argv.index('--')+1])
bpy.ops.wm.read_factory_settings(use_empty=True)
context=load_build(folder)
report=mesh_report(context.meshes)
write_json(folder/'carve-preview-report.json',report)
rig=make_rig(context.meshes,context.metadata,context.joints,context.root,context.equipment,context.attachments)
compare=compare_views(context.meshes,context.references,context.palette,folder)
objects=create_objects(context);create_empties(rig,objects)
bpy.ops.wm.save_as_mainfile(filepath=str(folder/'.runtime/carve-preview.blend'))
print('CARVE PREVIEW',report['triangles'],report['object_count'],{v:r['iou'] for v,r in compare.items()},flush=True)
