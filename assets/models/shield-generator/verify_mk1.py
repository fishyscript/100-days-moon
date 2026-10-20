"""Independent artifact audit with a headless Blender pivot reimport check.

Run after run_mk1.py completes. Writes only in this folder.
The Blender build itself performs FBX/GLB fresh imports and a saved-blend reopen.
This audit checks their reports against the actual GLB binary and source hashes.
"""
import hashlib
import json
import math
import os
import struct
import zlib
import subprocess
from pathlib import Path

HERE=Path(__file__).resolve().parent
runtime=HERE/'.runtime'
(runtime/'temp').mkdir(parents=True,exist_ok=True)
env=os.environ.copy()
for key,sub in {'BLENDER_USER_RESOURCES':'','BLENDER_USER_CONFIG':'config',
                'BLENDER_USER_SCRIPTS':'scripts','BLENDER_USER_EXTENSIONS':'extensions',
                'TEMP':'temp','TMP':'temp','TMPDIR':'temp'}.items():
    env[key]=str(runtime/sub)
env['PYTHONDONTWRITEBYTECODE']='1'
with (HERE/'pivot-export-check.log').open('w',encoding='utf8') as log:
    subprocess.run([r'C:\Program Files\Blender Foundation\Blender 4.4\blender.exe',
                    '--factory-startup','--background','--threads','8','--python-exit-code','1',
                    '--python',str(HERE/'verify_export_pivots.py')],
                   cwd=HERE,env=env,stdout=log,stderr=subprocess.STDOUT,check=True)
def read(name): return json.loads((HERE/name).read_text(encoding='utf8'))
report=read('mesh-report.json'); pivots=read('pivots.json'); compare=read('compare.json')
fixed=read('pass2-fixed-camera.json')
checks={}
checks['budget']=report['triangles']<=8000
checks['part_count']=20<=report['object_count']<=35
checks['part_names_preserved']={p['name'] for p in report['objects']}=={p['name'] for p in read('pass1/mesh-report.json')['objects']}
checks['object_prefixes']=all(p['name'].startswith('GEN_') for p in report['objects'])
checks['no_degenerate_triangles']=all(p['zero_area_triangles']==0 for p in report['objects'])
checks['rear_shell_planarity']=report['rear_shell_plane_error_studs']<1e-6
checks['reported_triangles_sum']=sum(p['triangles'] for p in report['objects'])==report['triangles']
checks['single_material_meshes']=all(len(p['materials'])==1 for p in report['objects'])
checks['ground_bound']=report['bounds_min'][2]>=0
checks['revised_dimensions']=all(abs(a-b)<1e-5 for a,b in zip(report['dimensions'],[10,7.19,8.85]))
checks['resolution_1_override']='7.19' in report['approved_resolutions'][0]
checks['pass1_scores_preserved']=compare['pass1_before']=={
    'front':.937621,'back':.941378,'left':.678873,'right':.667071,'top':.920243,'three-quarter':.840354}
checks['source_hashes']=all(hashlib.sha256((HERE/name).read_bytes()).hexdigest()==digest
                           for name,digest in report['source_sha256'].items())
checks['comparisons_match_final_source']=compare['source_sha256']==report['source_sha256'] and fixed['source_sha256']==report['source_sha256']
checks['final_comparison_resolution']=compare['build_parameters']['resolution']==1000 and fixed['build_parameters']['resolution']==1000
checks['fixed_camera_control']=fixed['legacy_camera_control'] and all(v=='orthographic' for v in fixed['camera_projection'].values())
checks['fbx_roundtrip']=all(report['export_roundtrips']['fbx']['checks'].values())
checks['glb_roundtrip']=all(report['export_roundtrips']['glb']['checks'].values())
rest=report['rest_pose_checks']
checks['saved_blend_rest']=all(rest[n]==0 for n in ('actions_in_saved_file','objects_with_animation','animated_materials','remaining_modifiers'))
checks['rest_matrices']=rest['rest_matrices_match_pivots']
checks['pulse_centres']=rest['pulse_origins_at_local_geometry_centres']
export_pivots=read('pivot-export-check.json')
checks['exported_pivot_axes_and_scale']=all(v['passes'] for v in export_pivots.values())
checks['flap_clears_plinth']=export_pivots['flap_plinth_clearance']['passes']
demo=pivots['rendered_animation_demo']
checks['four_demo_frames']=[d['frame'] for d in demo]==[1,9,17,25]
checks['flap_hinge_demo']=abs(demo[-1]['flap_angle_degrees']-report['build_parameters']['flap_open_degrees'])<1e-4 and all(
    all(abs(a-b)<1e-6 for a,b in zip(d['flap_pivot_world'],demo[0]['flap_pivot_world'])) for d in demo)
checks['core_pulse_demo']=all(abs(v-1.08)<1e-6 for v in demo[-1]['core_scale'])
checks['bars_sequence']=[[v>0 for v in d['bar_emission']] for d in demo]==[
    [False,False,False],[True,False,False],[True,True,False],[True,True,True]]
checks['unclipped_cameras']=all(v['render_not_clipped'] for v in compare['views'].values())

def mask_iou(path):
    """Independently count the persisted RGB mask pixels (kit writes filter 0)."""
    data=path.read_bytes(); width,height=struct.unpack_from('>II',data,16)
    assert data[:8]==b'\x89PNG\r\n\x1a\n' and data[24:26]==bytes((8,2))
    offset=8; packed=[]
    while offset<len(data):
        size=struct.unpack_from('>I',data,offset)[0]
        if data[offset+4:offset+8]==b'IDAT': packed.append(data[offset+8:offset+8+size])
        offset+=size+12
    raw=zlib.decompress(b''.join(packed)); stride=width*3+1; half=width//2
    intersection=union=0
    for y in range(height):
        start=y*stride; assert raw[start]==0
        for x in range(half):
            a=raw[start+1+x*3]>127; b=raw[start+1+(x+half)*3]>127
            intersection+=a and b; union+=a or b
    return intersection/union

checks['persisted_mask_scores']=all(abs(mask_iou(HERE/prefix/('mask-'+v+'.png'))-d['silhouette_iou'])<=.00000051
    for prefix,comparison in (('',compare),('pass2-fixed-camera',fixed)) for v,d in comparison['views'].items())

data=(HERE/'Shield_Generator_MK1.glb').read_bytes()
magic,version,length=struct.unpack_from('<4sII',data,0)
assert magic==b'glTF' and version==2 and length==len(data)
chunk_len,chunk_type=struct.unpack_from('<II',data,12)
assert chunk_type==0x4E4F534A
gltf=json.loads(data[20:20+chunk_len])
meshes=gltf['meshes']; nodes=gltf['nodes']
mesh_nodes=[n for n in nodes if 'mesh' in n]
checks['glb_actual_names']={n['name'] for n in mesh_nodes}=={p['name'] for p in report['objects']}
checks['glb_actual_count']=len(mesh_nodes)==report['object_count']
checks['glb_one_primitive_per_mesh']=all(len(m['primitives'])==1 for m in meshes)
checks['glb_no_textures']=not gltf.get('textures') and not gltf.get('images')
checks['glb_no_animation']=not gltf.get('animations')
triangles=sum(gltf['accessors'][p['indices']]['count']//3 for m in meshes for p in m['primitives'])
checks['glb_actual_triangle_count']=triangles==report['triangles']
bezel=next(n for n in nodes if n.get('name')=='GEN_Anim_Bezel_Charcoal')
checks['glb_actual_bezel_follower']=any(nodes[i].get('name')=='GEN_BezelBolts_Metal' for i in bezel.get('children',[]))
checks['fbx_binary_header']=(HERE/'Shield_Generator_MK1.fbx').read_bytes().startswith(b'Kaydara FBX Binary')

required=['Shield_Generator_MK1.blend','Shield_Generator_MK1.fbx','Shield_Generator_MK1.glb',
          'mk1-three-quarter.png','mk1-sheet.png','anim-check.png','palette.json','pivots.json',
          'mesh-report.json','compare.json','README.md','gen_kit.py','build_mk1.py','run_mk1.py',
          'pivot-export-check.json','verify_export_pivots.py','verify_mk1.py','pass2-measurements.json','pass2-fixed-camera.json']
required += ['compare-'+v+'.png' for v in compare['views']]
required += ['pass2-fixed-camera/compare-'+v+'.png' for v in compare['views']]
required += [prefix+'mask-'+v+'.png' for prefix in ('','pass2-fixed-camera/') for v in compare['views']]
artifacts={}
for name in required:
    blob=(HERE/name).read_bytes()
    entry={'bytes':len(blob),'sha256':hashlib.sha256(blob).hexdigest()}
    if name.endswith('.png'):
        assert blob[:8]==b'\x89PNG\r\n\x1a\n'
        entry['dimensions']=list(struct.unpack_from('>II',blob,16))
    artifacts[name]=entry
checks['required_artifacts_present']=all(v['bytes']>0 for v in artifacts.values())
checks['final_hero_resolution']=artifacts['mk1-three-quarter.png']['dimensions']==[1000,1000]
result={'technical_checks':checks,'all_technical_checks_pass':all(checks.values()),
        'exact_reference_match':False,'all_orthographic_iou_gates_pass':all(
            compare['views'][v]['passes_0_92'] for v in ('front','back','left','right','top')),
        'io_us':{v:d['silhouette_iou'] for v,d in compare['views'].items()},
        'artifacts':artifacts}
(HERE/'verification-mk1.json').write_text(json.dumps(result,indent=2)+'\n',encoding='utf8')
print(json.dumps({k:v for k,v in result.items() if k!='artifacts'},indent=2))
assert all(checks.values()),[k for k,v in checks.items() if not v]
