"""Repeatable LOD-only refinement. Full build.py already includes this change."""
import bpy,bmesh,json
from pathlib import Path
O=Path(__file__).resolve().parent
bpy.ops.import_scene.gltf(filepath=str(O/'Broken_Ridge_Relay_LOD2.glb'))
art=[ob for ob in bpy.context.scene.objects if ob.type=='MESH' and ob.name.startswith('BRR_')]
# Packed far frame cannot select ribs by name; regenerate from editable source
# using the same far stage of build.py, never decimate the broad route decks.
bpy.ops.wm.open_mainfile(filepath=str(O/'Broken_Ridge_Relay.blend'))
code=(O/'build.py').read_text();header=code[:code.index("random.seed(93002)")]
stage=code[code.index('def select(obs):'):code.index("select(list(COL.objects))")]
ns={'__file__':str(O/'build.py')};exec(header,ns)
ns['ART']=bpy.data.collections['Visuals'];ns['COL']=bpy.data.collections['Collision'];ns['panel_count']=84;ns['M']={m.name.replace('Relay_',''):m for m in bpy.data.materials if m.name.startswith('Relay_')}
exec(stage,ns)
for ob in ns['COL'].objects:
 bm=bmesh.new();bm.from_mesh(ob.data);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(ob.data);bm.free()
 if not ob.data.uv_layers:
  uv=ob.data.uv_layers.new(name='ProxyUV')
  for d in uv.data:d.uv=(.38,.5)
ns['select'](list(ns['COL'].objects));bpy.ops.export_scene.gltf(filepath=str(O/'Broken_Ridge_Relay_Collision.glb'),export_format='GLB',use_selection=True,export_yup=True)
bpy.ops.wm.save_as_mainfile(filepath=str(O/'Broken_Ridge_Relay.blend'))
print('LOD_FINALIZED',ns['report'])
