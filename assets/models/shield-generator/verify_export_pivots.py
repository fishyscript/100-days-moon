"""Reimport each interchange file and compare every animation rest matrix."""
import json
import math
from pathlib import Path
import bpy
import numpy as np
from mathutils import Matrix, Vector

HERE=Path(__file__).resolve().parent
pivots=json.loads((HERE/'pivots.json').read_text(encoding='utf8'))
result={}
for ext in ('fbx','glb'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path=str(HERE/f'Shield_Generator_MK1.{ext}')
    if ext=='fbx':
        bpy.ops.import_scene.fbx(filepath=path,use_custom_normals=True)
    else:
        bpy.ops.import_scene.gltf(filepath=path)
    bpy.context.view_layer.update()
    rows=[]
    for record in pivots['objects']:
        obj=bpy.data.objects[record['name']]
        expected=np.array(record['rest_transform']['matrix_world'])
        actual=np.array(obj.matrix_world)
        error=float(np.max(np.abs(actual-expected)))
        rows.append({'name':obj.name,'max_rest_matrix_error':error,
                     'position_axes_and_scale_match':error<2e-4})
    result[ext]={'objects':rows,'passes':all(r['position_axes_and_scale_match'] for r in rows)}
# Test the actual saved meshes, independent of the builder's slab dimensions.
# Sample vertices, triangle centres and quarter-edge points throughout the arc.
bpy.ops.wm.open_mainfile(filepath=str(HERE/'Shield_Generator_MK1.blend'))
flap=bpy.data.objects['GEN_Anim_IntakeFlap_Charcoal']
plinth=bpy.data.objects['GEN_Plinth_Charcoal']
samples=[v.co.copy() for v in flap.data.vertices]
for edge in flap.data.edges:
    a,b=(flap.data.vertices[i].co for i in edge.vertices)
    samples.extend(a.lerp(b,t) for t in (.25,.5,.75))
samples.extend(sum((flap.data.vertices[i].co for i in face.vertices),Vector())/len(face.vertices) for face in flap.data.polygons)
max_angle=json.loads((HERE/'mesh-report.json').read_text())['build_parameters']['flap_open_degrees']
min_clearance=float('inf'); worst_angle=None; penetrations=0; hits=0
for angle in range(max_angle+1):
    rotation=Matrix.Rotation(math.radians(angle),4,'X')
    for local in samples:
        p=flap.matrix_world@(rotation@local)
        hit,top,normal,index=plinth.ray_cast(plinth.matrix_world.inverted()@(p+Vector((0,0,100))),Vector((0,0,-1)))
        if not hit: continue
        hits+=1
        gap=p.z-(plinth.matrix_world@top).z
        if gap<min_clearance: min_clearance=gap; worst_angle=angle
        if gap < -1e-5: penetrations+=1
result['flap_plinth_clearance']={'passes':hits>0 and penetrations==0,'range_degrees':[0,max_angle],
    'samples_per_angle':len(samples),'ray_hits':hits,'penetrations':penetrations,
    'minimum_sampled_clearance_studs':min_clearance,'worst_angle_degrees':worst_angle,
    'method':'Saved-mesh downward raycast at vertices, edge quarters and triangle centres at every integer degree. Sampled clearance, not a continuous collision proof.'}
(HERE/'pivot-export-check.json').write_text(json.dumps(result,indent=2)+'\n',encoding='utf8')
print('PIVOT EXPORT CHECK',json.dumps(result),flush=True)
assert all(v['passes'] for v in result.values())
