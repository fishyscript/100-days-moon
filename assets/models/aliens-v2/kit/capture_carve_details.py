"""One-time migration of explicit detail primitives from the preserved loft builders.

Writes editable geometry records, not references or clip sources. The old loft
build.py files remain unchanged and remain the provenance of each detail.
"""
import json
from pathlib import Path
import sys
sys.path.insert(0,str(Path(__file__).resolve().parent))
from build_common import BuildContext
from geometry import write_json,Mesh,ring_mesh

root=Path(__file__).resolve().parent.parent
for slug in ('scythe','brute','lancer'):
    folder=root/slug;ctx=BuildContext(folder)
    source=(folder/'build.py').read_text()
    marker={'scythe':'    merge_materials(ctx)', 'brute':'    inventory=[dict(name=m.name', 'lancer':'    groups=defaultdict(list)'}[slug]
    cut=source.index(marker);source=source[:cut]+'    return\n'
    namespace={'__file__':str(folder/'build.py')};exec(compile(source,str(folder/'build.py'),'exec'),namespace)
    namespace['build'](ctx)
    keep=[]
    for mesh in ctx.meshes:
        name=mesh.name
        is_glow=mesh.colour=='Crimson'
        is_plate=any(s in name for s in ('Pectoral','Abdom','Shoulder','Thigh','Shin','Knee','Instep','Guard','Cheek','Jaw','BackPlate')) and mesh.colour in ('Chitin','ChitinLight')
        is_thin=mesh.colour=='Bone' and any(s in name for s in ('Dorsal','Spine','Tusk','Tooth','Claw','Finger','Toe'))
        if not (is_glow or is_plate or is_thin):continue
        # Keep the existing low-poly thin details, without their old loft bases.
        if len(mesh.vertices)==56 and any(s in name for s in ('Tusk','Claw','Toe')):
            mesh=ring_mesh(mesh.vertices.reshape(7,8,3)[[0,2,4,6]],mesh.part,mesh.colour,mesh.name)
        keep.append({'name':name,'part':mesh.part,'colour':mesh.colour,'vertices':mesh.vertices.tolist(),
                     'faces':[list(f) for f in mesh.faces],'conform':is_glow or is_plate,
                     'source':f'build.py:{name}'})
    write_json(folder/'carve-details.json',{'source':'unchanged original build.py detail primitives','details':keep})
    print('CAPTURE',slug,len(keep),sum(len(Mesh(d['vertices'],d['faces'],d['part'],d['colour']).triangles()) for d in keep),flush=True)
