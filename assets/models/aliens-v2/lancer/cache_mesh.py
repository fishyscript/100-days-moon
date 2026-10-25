"""Read the local rest blend and cache triangles for fast pose fitting."""
import sys,json
from pathlib import Path
import bpy
F=Path(__file__).resolve().parent
sys.path.insert(0,str(F.parent/'kit'))
from build_common import meshes_from_scene
bpy.ops.wm.open_mainfile(filepath=str(F/'Alien_Lancer.blend'))
data=[{'part':m.part,'name':m.name,'colour':m.colour,'vertices':m.vertices.tolist(),
       'faces':m.triangles().tolist()} for m in meshes_from_scene()]
(F/'.runtime'/'mesh-cache.json').write_text(json.dumps(data))
print('Cached local Lancer rest meshes.')
