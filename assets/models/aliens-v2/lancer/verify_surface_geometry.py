"""Body-local independent component winding and muzzle alignment check."""
from collections import Counter, defaultdict
import json
from pathlib import Path
import sys

F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
import bpy
import numpy as np
from build_common import meshes_from_scene
from geometry import Mesh,mesh_stats,write_json
from rig import validate_rig

preview='--preview' in sys.argv
model=F/('.runtime/surface-preview.blend' if preview else 'Alien_Lancer.blend')
bpy.ops.wm.open_mainfile(filepath=str(model))
rig=json.loads((F/'rig-Lancer.json').read_text())
meshes=meshes_from_scene()
components=[]
for mesh in meshes:
    triangles=mesh.triangles()
    owners=defaultdict(list)
    for i,face in enumerate(triangles):
        for v in face:owners[int(v)].append(i)
    remaining=set(range(len(triangles)))
    while remaining:
        seed=remaining.pop();todo=[seed];group=[seed]
        while todo:
            face=triangles[todo.pop()]
            neighbors={j for v in face for j in owners[int(v)]}&remaining
            remaining-=neighbors;todo.extend(neighbors);group.extend(neighbors)
        faces=triangles[group]
        directed=Counter((int(a),int(b)) for face in faces for a,b in zip(face,np.roll(face,-1)))
        undirected=Counter(tuple(sorted(edge)) for edge,count in directed.items() for _ in range(count))
        boundary=sum(n==1 for n in undirected.values())
        nonmanifold=sum(n>2 for n in undirected.values())
        conflicts=sum(n==2 and directed[(a,b)]!=1 for (a,b),n in undirected.items())
        tri=mesh.vertices[faces]
        volume=float(np.einsum('ij,ij->i',tri[:,0],np.cross(tri[:,1],tri[:,2])).sum()/6)
        components.append(dict(mesh=mesh.name,triangles=len(faces),boundary_edges=boundary,
            nonmanifold_edges=nonmanifold,winding_conflicts=conflicts,signed_volume=volume,
            closed=boundary==0,pass_geometry=nonmanifold==0 and conflicts==0 and (boundary>0 or volume>1e-10)))

muzzle=rig['attachments'][0]
crimson=np.concatenate([m.vertices for m in meshes if m.part=='CannonHandle' and m.colour=='Crimson'])
tip=crimson[crimson[:,0]<(120-766)*.005625]
center=(tip.min(axis=0)+tip.max(axis=0))/2
transverse_error=float(np.linalg.norm(center[1:]-np.array(muzzle['position'])[1:]))
result=dict(model=str(model.relative_to(F)),rig=validate_rig(rig),components=components,
    closed_components=sum(c['closed'] for c in components),
    open_colour_components=sum(not c['closed'] for c in components),
    outward_winding_pass=all(c['pass_geometry'] for c in components),
    muzzle_count=len(rig['attachments']),muzzle_center_transverse_error=transverse_error,
    muzzle_alignment_pass=transverse_error<.005 and muzzle['look']==[-1,0,0],
    note='Open colour partitions are reported explicitly; closed components must have positive volume and consistent edge winding.')
result['pass']=result['rig']['pass'] and result['outward_winding_pass'] and result['muzzle_count']==1 and result['muzzle_alignment_pass']
write_json(F/'surface-geometry-audit.json',result)
print('LANCER GEOMETRY AUDIT',json.dumps({k:v for k,v in result.items() if k!='components'}),flush=True)
if not result['pass']:raise RuntimeError('Lancer component geometry or muzzle audit failed')
