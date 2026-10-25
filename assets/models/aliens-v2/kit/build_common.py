"""Blender assembly, palette materials, rigid rig, exports, reports and beauty views.

All input Mesh vertices/pivots use rest-world Blender studs. Objects get origins
at their vertex bounds, while each part Empty sits at its joint pivot. FBX is
mesh-only, forward -Y/up Z, no armature, no unit scaling, one material per object.
"""
import argparse
import importlib.util
import json
import math
from pathlib import Path
import sys
sys.dont_write_bytecode=True
HERE=Path(__file__).resolve().parent
if str(HERE) not in sys.path: sys.path.insert(0,str(HERE))
import numpy as np
import bpy
from mathutils import Vector
from geometry import Mesh,mesh_stats,write_json
from refs import load_references,read_png
from loft import loft_segment
from paint import load_palette,paint_segment
from rig import JOINTS,make_rig,validate_rig,create_empties
from compare import compare_views,contact_sheet


class BuildContext:
    """Per-alien build API. build(ctx) adds meshes and declares exact joint pivots."""
    def __init__(self,folder):
        self.folder=Path(folder)
        self.config=json.loads((self.folder/'body.json').read_text(encoding='utf8'))
        self.metadata={key:self.config[key] for key in ('name','body','importModelName','displayName','height')}
        self.root=self.config['root'];self.joints={};self.equipment=None;self.attachments=[];self.meshes=[]
        palette_path=self.folder/self.config.get('palette','../../aliens/palette.json')
        self.palette,self.material_specs=load_palette(palette_path)
        self.references=load_references(self.folder,self.config['refs'],self.metadata['height'])

    def add(self,mesh):
        if mesh.colour not in self.palette: raise ValueError(f'unknown colour {mesh.colour}')
        if any(m.name==mesh.name for m in self.meshes): raise ValueError(f'duplicate {mesh.name}; give this segment/detail a unique region')
        self.meshes.append(mesh)
        return mesh

    def loft_segments(self,path='segments.json'):
        data=json.loads((self.folder/path).read_text(encoding='utf8'))
        for spec in data.get('segments',[]) if isinstance(data,dict) else data:
            mesh=loft_segment(spec,self.references)
            for piece in paint_segment(mesh,self.references,self.palette,spec): self.add(piece)

    def carve_parts(self,path='carve.json'):
        from carve import carve_parts
        return carve_parts(self,path)

    def surface_parts(self,path='surface.json'):
        from surface import surface_parts
        return surface_parts(self,path)

    def joint(self,name,position):
        if name not in JOINTS: raise ValueError(f'unknown joint {name}')
        p0,p1=JOINTS[name]
        self.joints[name]={'part0':p0,'part1':p1,'position':list(position)}

    def equip(self,handle_name,limb):
        self.equipment={'handleName':handle_name,'limb':limb}

    def attachment(self,name,parent,position,look):
        self.attachments.append({'name':name,'parent':parent,'position':list(position),'look':list(look)})


def load_build(folder):
    context=BuildContext(folder)
    if context.config.get('surface'):
        context.surface_parts(context.config['surface'])
        return context
    if context.config.get('carve'):
        context.carve_parts(context.config['carve'])
        return context
    module_spec=importlib.util.spec_from_file_location('alien_body_build',Path(folder)/'build.py')
    module=importlib.util.module_from_spec(module_spec);module_spec.loader.exec_module(module)
    module.build(context)
    return context


def make_materials(context):
    mats={}
    for name,rgb in context.palette.items():
        srgb=np.array(rgb)/255
        linear=np.where(srgb<=.04045,srgb/12.92,((srgb+.055)/1.055)**2.4)
        spec=context.material_specs[name]
        mat=bpy.data.materials.new(name);mat.use_nodes=True
        rgba=(*linear,1);mat.diffuse_color=rgba
        shader=mat.node_tree.nodes.get('Principled BSDF');shader.inputs['Base Color'].default_value=rgba
        shader.inputs['Roughness'].default_value=.6
        if context.config.get('surface'):
            shader.inputs['Roughness'].default_value=.85
            shader.inputs['Specular IOR Level'].default_value=.22
        if spec.get('RobloxMaterial')=='Neon':
            shader.inputs['Emission Color'].default_value=rgba;shader.inputs['Emission Strength'].default_value=2
            if context.config.get('surface'):shader.inputs['Emission Strength'].default_value=.45
        mat['RobloxMaterial']=spec.get('RobloxMaterial','SmoothPlastic');mat['sRGBHex']=spec['srgb_hex']
        mats[name]=mat
    return mats


def create_objects(context):
    mats=make_materials(context);objects=[]
    for mesh in context.meshes:
        center=(mesh.vertices.min(axis=0)+mesh.vertices.max(axis=0))/2
        data=bpy.data.meshes.new(mesh.name)
        # Triangulate deterministically before export; concave blades keep their outline.
        data.from_pydata((mesh.vertices-center).tolist(),[],mesh.triangles().tolist());data.update()
        obj=bpy.data.objects.new(mesh.name,data);bpy.context.collection.objects.link(obj);obj.location=center
        data.materials.append(mats[mesh.colour]);obj['part']=mesh.part;obj['colour']=mesh.colour
        for face in data.polygons: face.use_smooth=False
        objects.append(obj)
    bpy.context.view_layer.update()
    return objects


def meshes_from_scene():
    result=[]
    for obj in bpy.context.scene.objects:
        if obj.type!='MESH' or not obj.name.startswith('ALN_'): continue
        vertices=[obj.matrix_world@v.co for v in obj.data.vertices]
        result.append(Mesh(vertices,[tuple(p.vertices) for p in obj.data.polygons],obj['part'],obj['colour'],obj.name))
    return result


def mesh_report(meshes):
    objects=[mesh_stats(m) for m in meshes]
    lo=np.min([s['bounds_min'] for s in objects],axis=0);hi=np.max([s['bounds_max'] for s in objects],axis=0)
    triangles=sum(s['triangles'] for s in objects)
    palette={c:sum(s['triangles'] for s in objects if s['colour']==c) for c in sorted({m.colour for m in meshes})}
    return {'object_count':len(objects),'triangles':triangles,'bounds_min':lo.tolist(),'bounds_max':hi.tolist(),
            'dimensions':(hi-lo).tolist(),'objects':objects,'palette_usage_triangles':palette,
            'budgets':{'triangles':7000,'objects':64},'budget_pass':triangles<=7000 and len(objects)<=64,
            'geometry_pass':all(s['zero_area_triangles']==0 and s['nonmanifold_edges']==0 for s in objects)}


def beauty_renders(context,report,quick=False):
    scene=bpy.context.scene;scene.render.engine='BLENDER_EEVEE_NEXT'
    scene.render.resolution_x=800;scene.render.resolution_y=800;scene.render.resolution_percentage=100
    scene.render.image_settings.file_format='PNG';scene.render.image_settings.color_mode='RGB'
    scene.render.film_transparent=False
    if scene.world is None: scene.world=bpy.data.worlds.new('AlienStudioWorld')
    scene.world.color=(.25,.25,.25)
    scene.view_settings.view_transform='Standard'
    scene.render.image_settings.color_depth='8'
    if hasattr(scene,'eevee'): scene.eevee.taa_render_samples=8 if quick else 32
    lo=np.array(report['bounds_min']);hi=np.array(report['bounds_max']);target=(lo+hi)/2
    extent=float(max(hi-lo))*1.22
    for name,offset,power,size in [('Key',(-1,-2,3),1600,5),('Fill',(2,-1,1),900,4),('Rim',(0,2,2),1400,3)]:
        data=bpy.data.lights.new(name,'AREA');data.energy=power;data.shape='DISK';data.size=size
        obj=bpy.data.objects.new(name,data);scene.collection.objects.link(obj)
        obj.location=target+np.array(offset)*extent*.7
        obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
    paths=[]
    for view,offset in [('front',(0,-1,0)),('left',(-1,0,0)),('back',(0,1,0)),('three-quarter',(1,-1,.55))]:
        data=bpy.data.cameras.new(f'Camera-{view}');data.type='ORTHO';data.ortho_scale=extent;data.clip_end=1000
        obj=bpy.data.objects.new(data.name,data);scene.collection.objects.link(obj)
        obj.location=target+np.array(offset)*extent*3
        obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler();scene.camera=obj
        path=context.folder/f"beauty-{context.metadata['body']}-{view}.png"
        scene.render.filepath=str(path);bpy.ops.render.render(write_still=True);paths.append(path)
    # Beauty and comparison overlays stay together on the delivered sheet.
    images=[read_png(p) for p in paths]
    images.extend(read_png(context.folder/f'overlay-{view}.png') for view in context.references)
    contact_sheet(images,context.folder/f"sheet-{context.metadata['body']}.png")


def export_and_check(objects,folder,stem):
    folder=Path(folder);scene=bpy.context.scene
    bpy.ops.object.select_all(action='DESELECT')
    for o in objects:o.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    source={o.name:len(o.data.polygons) for o in objects}
    source_bounds={o.name:np.array([o.matrix_world@v.co for v in o.data.vertices]) for o in objects}
    bpy.ops.wm.save_as_mainfile(filepath=str(folder/f'{stem}.blend'))
    bpy.ops.export_scene.fbx(filepath=str(folder/f'{stem}.fbx'),use_selection=True,object_types={'MESH'},
                            use_mesh_modifiers=True,mesh_smooth_type='FACE',bake_anim=False,add_leaf_bones=False,
                            axis_forward='-Y',axis_up='Z',apply_unit_scale=False,global_scale=1.0,path_mode='AUTO',use_custom_props=True)
    bpy.ops.export_scene.gltf(filepath=str(folder/f'{stem}.glb'),export_format='GLB',use_selection=True,
                             export_apply=True,export_yup=True,export_animations=False,export_extras=True,
                             export_materials='EXPORT',export_normals=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(folder/f'{stem}.fbx'),use_custom_normals=True)
    imported=[o for o in bpy.context.scene.objects if o.type=='MESH'];bpy.context.view_layer.update()
    dest={}
    max_error=0
    for obj in imported:
        obj.data.calc_loop_triangles();dest[obj.name]=len(obj.data.loop_triangles)
        if obj.name in source_bounds:
            a=source_bounds[obj.name];b=np.array([obj.matrix_world@v.co for v in obj.data.vertices])
            max_error=max(max_error,float(np.max(abs(a.min(axis=0)-b.min(axis=0)))),float(np.max(abs(a.max(axis=0)-b.max(axis=0)))))
    checks={'object_count':len(imported)==len(objects),'names':set(dest)==set(source),
            'triangles':source==dest,'single_material':all(len(o.data.materials)==1 for o in imported),
            'bounds':max_error<1e-4,'max_bounds_error_studs':max_error,'source_objects':len(objects),
            'imported_objects':len(imported),'source_triangles':sum(source.values()),'imported_triangles':sum(dest.values())}
    checks['pass']=all(checks[k] for k in ('object_count','names','triangles','single_material','bounds'))
    print('FBX ROUNDTRIP',json.dumps(checks),flush=True)
    bpy.ops.wm.open_mainfile(filepath=str(folder/f'{stem}.blend'))
    return checks


def build(folder,quick=False,no_export=False):
    folder=Path(folder);bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.preferences.filepaths.save_version=0
    bpy.context.scene.unit_settings.system='NONE';bpy.context.scene.unit_settings.scale_length=1
    context=load_build(folder);report=mesh_report(context.meshes)
    rig=make_rig(context.meshes,context.metadata,context.joints,context.root,context.equipment,context.attachments)
    if context.config.get('carve') and not context.config.get('surface'):
        from carve import prefer_chitin_leaders
        prefer_chitin_leaders(rig,context.meshes)
    report['rig_validation']=validate_rig(rig)
    body=context.metadata['body'];write_json(folder/f'rig-{body}.json',rig)
    write_json(folder/f'mesh-report-{body}.json',report)
    if not report['budget_pass'] or not report['geometry_pass']: raise ValueError(f'mesh budget/geometry failed; see mesh-report-{body}.json')
    objects=create_objects(context);create_empties(rig,objects)
    compare=compare_views(context.meshes,context.references,context.palette,folder)
    beauty_renders(context,report,quick)
    stem=context.metadata['importModelName']
    if no_export:
        bpy.ops.wm.save_as_mainfile(filepath=str(folder/f'{stem}.blend'))
        report['export_roundtrip_fbx']={'skipped':True,'reason':'--no-export'}
    else: report['export_roundtrip_fbx']=export_and_check(objects,folder,stem)
    write_json(folder/f'mesh-report-{body}.json',report)
    (folder/f'README-{body}.md').write_text(
        f"# {body}\n\nGenerated locally from body.json, segments.json, build.py and calibrated PNG references.\n\n"
        f"- {report['triangles']} triangles, {report['object_count']} single-material objects.\n"
        f"- Rig: rig-{body}.json; budget/geometry/export evidence: mesh-report-{body}.json.\n"
        f"- Rest-view IoUs: { {v:round(r['iou'],6) for v,r in compare.items()} }.\n"
        f"- FBX roundtrip: {report['export_roundtrip_fbx']}.\n"
        "- No Studio import, gameplay, mobile or published verification performed.\n",encoding='utf8')
    print('BUILD REPORT',json.dumps({'triangles':report['triangles'],'objects':report['object_count'],'ious':{v:r['iou'] for v,r in compare.items()}}),flush=True)
    if not no_export and not report['export_roundtrip_fbx']['pass']: raise ValueError('FBX roundtrip failed')
    return context,rig,report


if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('folder');parser.add_argument('--quick',action='store_true');parser.add_argument('--no-export',action='store_true')
    opts=parser.parse_args(sys.argv[sys.argv.index('--')+1:]);build(opts.folder,opts.quick,opts.no_export)
