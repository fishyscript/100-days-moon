"""Presentation, editable save and portable assembly exports for build_crimson.py."""
group('Presentation_Lights_Cameras')
box('Backdrop',(0,0,-.73),(2000,2000,.2),'dark',0)
def area(name,loc,color,power,size,target):
    data=bpy.data.lights.new(name,'AREA');data.energy=power;data.shape='DISK';data.size=size;data.color=color
    obj=bpy.data.objects.new(name,data);CURRENT.objects.link(obj);obj.location=loc
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
    return obj
area('Cool lunar fill',(-8,-18,25),(.80,.84,1),3700,16,(0,0,0))
area('Crystal rim',(8,12,25),(1,.72,.65),4100,11,(2,2,7))
area('Vein red bounce',(0,-2,3),(1,.014,.027),170,3,(0,-5,1))
area('Crystal red bounce',(4,4,5),(1,.02,.03),140,3,(0,0,2))
data=bpy.data.lights.new('Moonlight','SUN');data.energy=1.55;data.angle=.12;data.color=(.94,.96,1)
obj=bpy.data.objects.new('Moonlight',data);CURRENT.objects.link(obj);obj.rotation_euler=(.45,-.45,-.55)
def camera(name,loc,target,scale):
    data=bpy.data.cameras.new(name);data.type='ORTHO';data.ortho_scale=scale;data.clip_end=3000
    obj=bpy.data.objects.new(name,data);CURRENT.objects.link(obj);obj.location=loc
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
    return obj
hero=camera('01 HERO',(35,-54,40),(0,1,3.0),56)
rear=camera('02 CAVE APPROACH',(23,-27,22),(2,11,3.8),30)
detail=camera('03 CENTER VEIN',(15,-29,20),(0,1,5.8),29)
scene=bpy.context.scene;scene.camera=hero
scene.render.engine='CYCLES';scene.cycles.samples=20;scene.cycles.use_denoising=True;scene.cycles.max_bounces=5
scene.render.threads_mode='FIXED';scene.render.threads=6
scene.render.resolution_x=1600;scene.render.resolution_y=1200;scene.render.resolution_percentage=100
scene.world.use_nodes=True;bg=scene.world.node_tree.nodes.get('Background');bg.inputs[0].default_value=(.11,.12,.14,1);bg.inputs[1].default_value=.26
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
scene.render.image_settings.file_format='PNG'
scene.use_nodes=True;nodes=scene.node_tree.nodes;nodes.clear()
rl=nodes.new('CompositorNodeRLayers');glare=nodes.new('CompositorNodeGlare');glare.glare_type='FOG_GLOW';glare.quality='MEDIUM';glare.threshold=1.2;glare.mix=-.64
comp=nodes.new('CompositorNodeComposite');scene.node_tree.links.new(rl.outputs['Image'],glare.inputs['Image']);scene.node_tree.links.new(glare.outputs['Image'],comp.inputs['Image'])
scene.frame_start=1;scene.frame_end=73;scene.render.fps=24;scene.frame_set(37)
scene['Asset']='CRIMSON IMPACT 09';scene['StudsPerUnit']=2
scene['FutureStudioPulse']='Crimson_CenterVein only. Smooth 3-second cycle; client visual effect, distance-capped. No gameplay behavior authored.'
scene['CaveDressing']='Optional_CavePortal is a separate export for the existing cave connection only.'
scene['Revision']='V2: reference-matched dramatic impact; crystals are decorative and non-mineable.'
for screen in bpy.data.screens:
    for a in screen.areas:
        if a.type=='VIEW_3D':
            a.spaces.active.region_3d.view_perspective='CAMERA';a.spaces.active.clip_end=3000;a.spaces.active.shading.type='MATERIAL'
bpy.ops.object.select_all(action='DESELECT');bpy.context.view_layer.objects.active=None
scene.render.filepath=str(OUT/'preview-hero.png')
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Crimson_Impact_09_v2.blend'))
print('EDITABLE_SAVED',flush=True)
if '--skip-renders' not in sys.argv:
    for cam,file in [(hero,'preview-hero.png'),(rear,'preview-cave.png'),(detail,'preview-vein.png')]:
        scene.camera=cam;scene.render.filepath=str(OUT/file);bpy.ops.render.render(write_still=True)
        print('RENDERED',file,flush=True)
    scene.frame_set(1);scene.camera=detail;scene.render.filepath=str(OUT/'preview-vein-dim.png');bpy.ops.render.render(write_still=True)
    print('DIM_RENDERED',flush=True)
scene.frame_set(37);scene.camera=hero

# Palette colors are encoded from linear shader values to sRGB PNG pixels.
names=list(COLORS);width,height=256,128;columns,rows=8,4
palette=bpy.data.images.new('Crimson_Palette',width=width,height=height,alpha=True)
pixels=[0.]*(width*height*4)
for y in range(height):
    for x in range(width):
        index=(y//32)*columns+(x//32);rgb=COLORS[names[index]] if index<len(names) else COLORS['dark']
        encoded=[12.92*c if c<=.0031308 else 1.055*c**(1/2.4)-.055 for c in rgb]
        k=(y*width+x)*4;pixels[k:k+4]=[*encoded,1]
palette.pixels.foreach_set(pixels);palette.filepath_raw=str(OUT/'Crimson_Palette.png');palette.file_format='PNG';palette.save();palette.pack()
def export_material(name,emission=0):
    mat=bpy.data.materials.new(name);mat.use_nodes=True;bsdf=mat.node_tree.nodes.get('Principled BSDF')
    tex=mat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=palette;mat.node_tree.links.new(tex.outputs['Color'],bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value=.67
    if emission:
        mat.node_tree.links.new(tex.outputs['Color'],bsdf.inputs['Emission Color']);bsdf.inputs['Emission Strength'].default_value=emission
    return mat
export_mat=export_material('Crimson_shared_palette');vein_mat=export_material('Crimson_CenterVein_Emission',2.2)
static_glow_mat=export_material('Crimson_StaticCrystalGlow',1.1)
crystal_mat=export_material('Crimson_FacetedCrystal',.20)
crystal_shader=crystal_mat.node_tree.nodes.get('Principled BSDF');crystal_shader.inputs['Roughness'].default_value=.26;crystal_shader.inputs['Metallic'].default_value=.35
collections=[c for c in bpy.data.collections if not c.name.startswith(('Presentation_','Guides_','EXPORT'))]
group('EXPORT_TEMP');exports=[];optional=[];stats={};deps=bpy.context.evaluated_depsgraph_get()
for collection in collections:
    pieces=[]
    for source in list(collection.objects):
        if source.type not in ('MESH','CURVE','FONT'):continue
        data=bpy.data.meshes.new_from_object(source.evaluated_get(deps),preserve_all_data_layers=True,depsgraph=deps)
        obj=bpy.data.objects.new(source.name+'_export',data);CURRENT.objects.link(obj);obj.matrix_world=source.matrix_world.copy()
        for uv in list(data.uv_layers):data.uv_layers.remove(uv)
        uv=data.uv_layers.new(name='PaletteUV');uv.active_render=True
        for poly in data.polygons:
            mat=data.materials[poly.material_index] if poly.material_index<len(data.materials) else MATS['dark']
            index=names.index(mat.name) if mat.name in names else names.index('dark')
            for loop in poly.loop_indices:uv.data[loop].uv=((index%columns+.5)/columns,(index//columns+.5)/rows)
            poly.material_index=0
        material_for_collection=vein_mat if collection.name=='Crimson_CenterVein' else static_glow_mat if collection.name=='Crystals_StaticGlow' else crystal_mat if collection.name=='Crystals_CentralSpines' else export_mat
        data.materials.clear();data.materials.append(material_for_collection);pieces.append(obj)
    if not pieces:continue
    bpy.ops.object.select_all(action='DESELECT')
    for obj in pieces:obj.select_set(True)
    bpy.context.view_layer.objects.active=pieces[0];bpy.ops.object.join();obj=bpy.context.object;obj.name=collection.name
    scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR');bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    obj.data.calc_loop_triangles();stats[obj.name]={'triangles':len(obj.data.loop_triangles),'vertices':len(obj.data.vertices)}
    (optional if collection.name.startswith('Optional_') else exports).append(obj)

def write_exports(objects,stem):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in objects:obj.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    bpy.ops.export_scene.fbx(filepath=str(OUT/(stem+'.fbx')),use_selection=True,object_types={'MESH'},axis_forward='-Z',axis_up='Y',path_mode='COPY',embed_textures=True,bake_anim=False,add_leaf_bones=False)
    bpy.ops.export_scene.gltf(filepath=str(OUT/(stem+'.glb')),export_format='GLB',use_selection=True,export_apply=True)
    coords=[obj.matrix_world@Vector(v) for obj in objects for v in obj.bound_box]
    return {'stem':stem,'mesh_modules':len(objects),'triangles':sum(stats[o.name]['triangles'] for o in objects),'modules':{o.name:stats[o.name] for o in objects},'bounds_blender_z_up':{a:[round(min(v[i] for v in coords),4),round(max(v[i] for v in coords),4)] for i,a in enumerate('XYZ')}}
report={'asset':'Crimson Impact 09 — dramatic revision 2','blender':bpy.app.version_string,'main':write_exports(exports,'Crimson_Impact_09_v2'),'optional_cave':write_exports(optional,'Crimson_Optional_CavePortal_v2'),'pulse_mesh':'Crimson_CenterVein','decorative_non_mineable':True,'studs_per_source_unit':2,'runtime_status':'Blender model only; Studio integration awaits approval'}
(OUT/'mesh-report.json').write_text(json.dumps(report,indent=2))
print('EXPORT_COMPLETE',json.dumps(report),flush=True)
