"""Check independent FBX/GLB reimports, bounds, palette UVs and pulse separation."""
import bpy
import bmesh
import json
import math
from pathlib import Path
from mathutils import Vector

OUT=Path(__file__).resolve().parent
REPORT=json.loads((OUT/'mesh-report.json').read_text())
results={'asset':REPORT['asset'],'status':'running','checks':{},'runtime_proof':False}

def closed_components_outward(obj):
    bm=bmesh.new();bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=.00001)
    bmesh.ops.triangulate(bm,faces=list(bm.faces))
    unseen=set(bm.verts);closed_count=0;open_count=0
    while unseen:
        seed=unseen.pop();component={seed};stack=[seed]
        while stack:
            v=stack.pop()
            for edge in v.link_edges:
                other=edge.other_vert(v)
                if other in unseen:unseen.remove(other);component.add(other);stack.append(other)
        faces={f for v in component for f in v.link_faces}
        edges={e for v in component for e in v.link_edges}
        if faces and all(e.is_manifold for e in edges):
            volume=sum(f.verts[0].co.dot(f.verts[1].co.cross(f.verts[2].co))/6 for f in faces)
            assert volume>0,f'{obj.name}: inward closed component, signed volume {volume}'
            closed_count+=1
        else:open_count+=1
    bm.free()
    return closed_count,open_count

def verify_format(entry,extension):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    path=OUT/(entry['stem']+'.'+extension)
    if extension=='fbx':bpy.ops.import_scene.fbx(filepath=str(path))
    else:bpy.ops.import_scene.gltf(filepath=str(path))
    meshes=[o for o in bpy.context.scene.objects if o.type=='MESH']
    assert len(meshes)==entry['mesh_modules'], 'Module count mismatch'
    assert {o.name for o in meshes}==set(entry['modules']), 'Module names mismatch'
    coords=[];triangles=0;textures=set();closed_solids=0;open_surfaces=0
    for obj in meshes:
        data=obj.data;data.calc_loop_triangles();count=len(data.loop_triangles)
        assert count==entry['modules'][obj.name]['triangles'],obj.name+' triangle mismatch'
        triangles+=count
        closed,opened=closed_components_outward(obj);closed_solids+=closed;open_surfaces+=opened
        assert len(data.uv_layers)==1,obj.name+' missing or extra UVs'
        for uv in data.uv_layers[0].data:
            assert all(math.isfinite(v) and 0<=v<=1 for v in uv.uv),obj.name+' invalid UV'
        assert data.materials,obj.name+' missing materials'
        for mat in data.materials:
            assert mat and mat.use_nodes,obj.name+' invalid shader'
            bsdf=mat.node_tree.nodes.get('Principled BSDF')
            assert bsdf and bsdf.inputs['Base Color'].is_linked,obj.name+' missing base color texture'
            images=[n.image for n in mat.node_tree.nodes if n.type=='TEX_IMAGE' and n.image]
            assert images,obj.name+' missing palette image'
            for image in images:
                assert min(image.size)>0 and len(image.pixels)>0,'Image pixels absent'
                assert image.packed_file or image.packed_files or Path(bpy.path.abspath(image.filepath)).is_file(),'Unresolved texture'
                textures.add(image.name)
        for v in data.vertices:assert all(math.isfinite(c) for c in v.co),'Non-finite vertex'
        coords.extend(obj.matrix_world@Vector(c) for c in obj.bound_box)
    bounds={a:[min(v[i] for v in coords),max(v[i] for v in coords)] for i,a in enumerate('XYZ')}
    for a in 'XYZ':
        for actual,expected in zip(bounds[a],entry['bounds_blender_z_up'][a]):
            assert abs(actual-expected)<.015,f'{extension}: {a} bound drift {actual} vs {expected}'
    assert triangles==entry['triangles'],'Total triangle mismatch'
    if entry is REPORT['main']:
        core=bpy.data.objects.get('Crimson_CenterVein')
        assert core and len(core.data.materials)==1,'Pulse vein not separate'
        static_glow=bpy.data.objects.get('Crystals_StaticGlow')
        assert static_glow and len(static_glow.data.materials)==1,'Static crystal glow not separate'
        assert static_glow.data.materials[0]!=core.data.materials[0],'Static glow shares pulse material'
        assert all(not o.name.startswith('Optional_') for o in meshes),'Optional cave leaked into main'
    portal_probes=0
    if entry is REPORT['optional_cave']:
        for x in [.4,2.5,4.6]:
            for z in [.6,2.7,4.8]:
                a=Vector((x,8,z));b=Vector((x,19,z))
                for obj in meshes:
                    inv=obj.matrix_world.inverted();local_a=inv@a;local_b=inv@b;delta=local_b-local_a
                    hit,position,normal,index=obj.ray_cast(local_a,delta.normalized(),distance=delta.length)
                    assert not hit,f'Optional cave blocked at x={x}, z={z}: {obj.name}'
                portal_probes+=1
    return {'status':'passed','mesh_modules':len(meshes),'triangles':triangles,'bounds':bounds,'textures':sorted(textures),'closed_components_outward':closed_solids,'open_components':open_surfaces,'portal_through_probes':portal_probes}

try:
    for kind in ['main','optional_cave']:
        for extension in ['fbx','glb']:
            key=kind+'_'+extension;results['checks'][key]=verify_format(REPORT[kind],extension)
            print('ROUNDTRIP_PASS',key,flush=True)
    bpy.ops.wm.open_mainfile(filepath=str(OUT/'Crimson_Impact_09_v2.blend'))
    scene=bpy.context.scene
    core=bpy.data.materials['core'].node_tree.nodes.get('Principled BSDF').inputs['Emission Strength']
    static_glow=bpy.data.materials['crystalglow'].node_tree.nodes.get('Principled BSDF').inputs['Emission Strength']
    values=[];static_values=[]
    for frame in [1,37,73]:
        scene.frame_set(frame);values.append(round(core.default_value,3));static_values.append(round(static_glow.default_value,3))
    assert values==[.35,2.2,.35],str(values)
    assert static_values==[1.1,1.1,1.1],str(static_values)
    results['checks']['editable_pulse']={'status':'passed','frames':[1,37,73],'emission_strengths':values,'period_seconds':3,'studio_animation_implemented':False}
    results['checks']['static_crystal_highlights']={'status':'passed','emission_strengths':static_values,'shares_pulse_material':False}
    scene.frame_set(37)
    # Replace editable art with the GLB exports to render the delivered geometry.
    for obj in list(bpy.data.objects):
        if any(not c.name.startswith('Presentation_') for c in obj.users_collection):bpy.data.objects.remove(obj,do_unlink=True)
    for kind in ['main','optional_cave']:
        bpy.ops.import_scene.gltf(filepath=str(OUT/(REPORT[kind]['stem']+'.glb')))
    scene.camera=bpy.data.objects['01 HERO'];scene.render.resolution_x=1200;scene.render.resolution_y=900
    scene.cycles.samples=16;scene.render.threads_mode='FIXED';scene.render.threads=4
    scene.render.filepath=str(OUT/'preview-export.png');bpy.ops.render.render(write_still=True)
    results['checks']['export_render']={'status':'passed','file':'preview-export.png','source':'GLB main + optional cave'}
    results['status']='passed'
except Exception as error:
    results['status']='failed';results['error']=str(error);raise
finally:
    (OUT/'validation.json').write_text(json.dumps(results,indent=2))
print('VALIDATION_COMPLETE',flush=True)
