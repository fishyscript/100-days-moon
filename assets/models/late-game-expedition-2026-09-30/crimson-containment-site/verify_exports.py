"""Fresh Blender import verification, separate from construction."""
from pathlib import Path
import bpy, json, math, sys
from mathutils import Vector

HERE=Path(__file__).resolve().parent
SOURCE=json.loads((HERE/'mesh-report.json').read_text())
REPORT={'asset':'Crimson Containment Site','formats':{},'failures':[],'scope':'Offline Blender round-trip; not Roblox traversal or performance proof.'}

def require(ok,message):
    if not ok:REPORT['failures'].append(message)

def clean():
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)

def verify(filename,key):
    clean();path=HERE/filename
    if path.suffix=='.fbx':bpy.ops.import_scene.fbx(filepath=str(path))
    else:bpy.ops.import_scene.gltf(filepath=str(path))
    meshes=[o for o in bpy.context.scene.objects if o.type=='MESH'];expected=SOURCE['lods'][key]
    require(set(o.name for o in meshes)==set(expected['modules']),filename+': mesh names differ')
    total=0;points=[];textures=set();uv_counts={};material_count=0;degenerates={}
    for o in meshes:
        o.data.calc_loop_triangles();tri=len(o.data.loop_triangles);total+=tri
        deg=sum(1 for t in o.data.loop_triangles if (o.data.vertices[t.vertices[1]].co-o.data.vertices[t.vertices[0]].co).cross(o.data.vertices[t.vertices[2]].co-o.data.vertices[t.vertices[0]].co).length<1e-9)
        if deg:degenerates[o.name]=deg
        require(o.name in expected['modules'],filename+': unexpected '+o.name)
        if o.name in expected['modules']:require(tri==expected['modules'][o.name]['triangles'],filename+': triangle mismatch '+o.name)
        uv_counts[o.name]=len(o.data.uv_layers)
        require(len(o.data.uv_layers)==1,filename+': expected one consistent UV layer '+o.name)
        for u in o.data.uv_layers:
            require(all(math.isfinite(v) for d in u.data for v in d.uv),filename+': nonfinite UV '+o.name)
        require(bool(o.data.materials),filename+': missing material '+o.name)
        for m in o.data.materials:
            material_count+=1
            require(m is not None and m.use_nodes,filename+': shader missing '+o.name)
            if not m or not m.use_nodes:continue
            bsdf=next((n for n in m.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None)
            require(bsdf is not None,filename+': Principled missing')
            if bsdf:
                require(bsdf.inputs['Base Color'].is_linked,filename+': untextured base color '+m.name)
            for node in m.node_tree.nodes:
                if node.type!='TEX_IMAGE':continue
                im=node.image;require(im is not None,filename+': image missing')
                if im:
                    require(bool(im.packed_file) or Path(bpy.path.abspath(im.filepath)).is_file(),filename+': image unresolved '+im.name)
                    require(min(im.size)>0,filename+': empty image '+im.name);textures.add(im.name)
        points.extend(o.matrix_world@v.co for v in o.data.vertices)
    require(total==expected['triangles'],filename+': total triangle mismatch')
    require(not degenerates,filename+': degenerate triangles '+str(degenerates))
    require(all(math.isfinite(v) for p in points for v in p),filename+': nonfinite geometry')
    bounds=[[min(p[i] for p in points) for i in range(3)],[max(p[i] for p in points) for i in range(3)]]
    difference=max(abs(bounds[j][i]-expected['bounds'][j][i]) for j in range(2) for i in range(3))
    require(difference<.02,filename+': bounds changed by '+str(difference))
    REPORT['formats'][filename]={'meshes':len(meshes),'triangles':total,'boundsDelta':difference,'uvLayers':uv_counts,'resolvedImages':sorted(textures),'materialSlots':material_count,'degenerateTriangles':degenerates}

def render_import(level=0):
    clean();bpy.ops.import_scene.gltf(filepath=str(HERE/f'Crimson_Containment_Site_LOD{level}.glb'))
    bpy.ops.mesh.primitive_plane_add(size=250,location=(0,0,-.22))
    p=bpy.context.object;p.name='Preview context only'
    mat=bpy.data.materials.new('Neutral inspection ground');mat.diffuse_color=(.20,.20,.21,1);mat.use_nodes=True
    bsdf=mat.node_tree.nodes.get('Principled BSDF');bsdf.inputs['Base Color'].default_value=(.20,.20,.21,1);bsdf.inputs['Roughness'].default_value=.9;p.data.materials.append(mat)
    def area(name,loc,energy,color,size):
        d=bpy.data.lights.new(name,'AREA');d.energy=energy;d.size=size;d.color=color
        o=bpy.data.objects.new(name,d);bpy.context.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector((0,0,4))-o.location).to_track_quat('-Z','Y').to_euler()
    area('Key',(-25,-35,65),4200,(1,.94,.85),42);area('Sky',(35,-5,45),3200,(.68,.78,1),40);area('Rim',(-10,45,50),4600,(1,.76,.48),35)
    d=bpy.data.lights.new('Sun','SUN');d.energy=2.1;d.angle=.16;o=bpy.data.objects.new('Sun',d);bpy.context.collection.objects.link(o);o.rotation_euler=(.48,-.6,-.55)
    sc=bpy.context.scene;sc.world.use_nodes=True;sc.world.node_tree.nodes.get('Background').inputs[0].default_value=(.12,.15,.19,1);sc.world.node_tree.nodes.get('Background').inputs[1].default_value=.45
    d=bpy.data.cameras.new('Imported hero');d.type='ORTHO';d.ortho_scale=112;d.clip_end=2000
    cam=bpy.data.objects.new('Imported hero',d);bpy.context.collection.objects.link(cam);cam.location=(-94,-119,91);cam.rotation_euler=(Vector((0,2,5))-cam.location).to_track_quat('-Z','Y').to_euler();sc.camera=cam
    sc.render.engine='BLENDER_EEVEE_NEXT';sc.render.resolution_x=1440;sc.render.resolution_y=1000;sc.render.resolution_percentage=100
    sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast';sc.render.image_settings.file_format='PNG'
    filename='preview-reimport.png' if level==0 else f'preview-lod{level}.png'
    sc.render.filepath=str(HERE/filename);bpy.ops.render.render(write_still=True)

try:
    for level in (0,1,2):verify(f'Crimson_Containment_Site_LOD{level}.glb',str(level))
    verify('Crimson_Containment_Site.fbx','0')
    clean();bpy.ops.import_scene.gltf(filepath=str(HERE/'Crimson_Containment_Collision.glb'))
    collision=json.loads((HERE/'collision-manifest.json').read_text())
    imported={o.name for o in bpy.context.scene.objects if o.type=='MESH'}
    require(imported=={o['name'] for o in collision['boxes']},'Collision mesh identity mismatch')
    REPORT['collisionCount']=len(imported)
    require(not SOURCE['sourceGeometry']['issues'],'Source geometry issues: '+str(SOURCE['sourceGeometry']['issues']))
    require(all(x['clear'] for x in SOURCE['routeAudit']),'Authored collision corridor is obstructed')
    REPORT['routeAudit']=SOURCE['routeAudit'];REPORT['sourceGeometry']=SOURCE['sourceGeometry']
    if '--skip-render' not in sys.argv:
        for level in (0,1,2):render_import(level)
except Exception as exc:
    REPORT['failures'].append(str(exc));raise
finally:
    REPORT['status']='PASS' if not REPORT['failures'] else 'FAIL'
    (HERE/'validation.json').write_text(json.dumps(REPORT,indent=2))
    print(json.dumps(REPORT),flush=True)
if REPORT['failures']:raise SystemExit(1)
