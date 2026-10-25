"""Read-only Blender mesh validation diagnostics for the three carved exports."""
from pathlib import Path
from collections import Counter
import bpy
root=Path(__file__).resolve().parent.parent
for slug in ('scythe','brute','lancer'):
    bpy.ops.wm.open_mainfile(filepath=str(root/slug/f'Alien_{slug.title()}.blend'))
    for obj in list(bpy.context.scene.objects):
        if obj.type!='MESH':continue
        mesh=obj.data
        duplicates=sum(n-1 for n in Counter(tuple(sorted(p.vertices)) for p in mesh.polygons).values())
        count=len(mesh.polygons)
        changed=mesh.validate(verbose=True)
        if changed or duplicates:print('CARVE INVALID',slug,obj.name,count,len(mesh.polygons),'duplicate polygons',duplicates,flush=True)
