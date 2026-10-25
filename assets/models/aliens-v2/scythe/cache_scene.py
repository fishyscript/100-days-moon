"""Read-only Blender mesh extraction for local pose iteration, no kit changes."""
import sys,json
from pathlib import Path
import bpy,numpy as np
F=Path(__file__).resolve().parent;sys.path.insert(0,str(F.parent/'kit'))
from build_common import meshes_from_scene
bpy.ops.wm.open_mainfile(filepath=str(F/'Alien_Scythe.blend'))
meshes=meshes_from_scene();data={};meta=[]
for i,m in enumerate(meshes):
    data[f'v{i}']=m.vertices;data[f't{i}']=m.triangles();meta.append([m.name,m.part,m.colour])
data['meta']=np.array(meta);np.savez_compressed(F/'geometry-cache.npz',**data)
print('Cached',len(meta),'rigid objects for local silhouette iteration.')
