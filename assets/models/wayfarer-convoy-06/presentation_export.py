"""Lighting, editable scene save, presentation renders, and palette exports."""

import bmesh

# Orient custom closed solids consistently before evaluating export modifiers.
for obj in bpy.data.objects:
    if obj.type == 'MESH':
        bm=bmesh.new();bm.from_mesh(obj.data)
        bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
        bm.to_mesh(obj.data);bm.free()

def area(name,loc,color,power,size,target):
    data=bpy.data.lights.new(name,'AREA')
    data.energy=power;data.shape='DISK';data.size=size;data.color=color
    obj=bpy.data.objects.new(name,data);CURRENT.objects.link(obj)
    obj.location=loc
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
    return obj

area('Large soft sky',(3,-10,27),(.66,.78,1),4200,18,(0,0,3))
area('Warm rear edge',(-11,13,20),(1,.72,.47),3500,12,(3,2,4))
area('Hatch gentle bounce',(8,-1.5,6),(.53,.81,1),150,5,(0,0,5))
data=bpy.data.lights.new('Low lunar sun','SUN')
data.energy=2.4;data.angle=.08;data.color=(1,.88,.73)
obj=bpy.data.objects.new('Low lunar sun',data);CURRENT.objects.link(obj)
obj.rotation_euler=(.34,-.48,-.65)

def camera(name,loc,target,scale):
    data=bpy.data.cameras.new(name);data.type='ORTHO';data.ortho_scale=scale
    obj=bpy.data.objects.new(name,data);CURRENT.objects.link(obj);obj.location=loc
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat('-Z','Y').to_euler()
    data.lens=48;data.clip_end=3000
    return obj

hero=camera('01 HERO',(43,-46,33),(5,1.2,3.6),47)
rear=camera('02 REAR',(-37,40,26),(4,1.3,4),48)
interior=camera('03 INTERIOR',(11,22,34),(1,-1,4.8),28)
scene=bpy.context.scene
scene.camera=hero
scene.render.engine='CYCLES';scene.cycles.samples=24
scene.cycles.use_denoising=True;scene.cycles.max_bounces=5
scene.render.threads_mode='FIXED';scene.render.threads=4
scene.render.resolution_x=1500;scene.render.resolution_y=1100
scene.render.resolution_percentage=100
scene.world.color=(.13,.13,.13);scene.world.use_nodes=True
scene.world.node_tree.nodes.get('Background').inputs[0].default_value=(.15,.20,.30,1)
scene.world.node_tree.nodes.get('Background').inputs[1].default_value=.42
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
scene.unit_settings.system='NONE'
scene['Asset']='WAYFARER CONVOY 06 - stranded lunar rover and overturned trailer'
scene['Scale']='2 Roblox studs per source unit; confirm in Studio before integration'
scene['Clear hatch']='4.8 source units wide, at least 4.9 high'
scene['Clear ramp']='4.56 source units between edge rails; slope about 23.3 degrees'
scene['Integration']='Art only. Studio import, socket fit and collision traversal pending approval.'
scene['Export collections']='All except Presentation_* and Guides_*; common origin at ground level'
for screen in bpy.data.screens:
    for editor in screen.areas:
        if editor.type=='VIEW_3D':
            editor.spaces.active.region_3d.view_perspective='CAMERA'
            editor.spaces.active.clip_end=3000
            editor.spaces.active.shading.type='MATERIAL'
bpy.ops.object.select_all(action='DESELECT');bpy.context.view_layer.objects.active=None
scene.render.filepath=str(OUT/'preview-hero.png')
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Wayfarer_Convoy_06.blend'))
print('EDITABLE_SAVED',flush=True)

def render_preview(cam,filename,hide_roof=False):
    if '--skip-renders' in sys.argv:
        return
    scene.camera=cam
    scene.render.filepath=str(OUT/filename)
    roof=list(bpy.data.collections['Rover_Roof'].objects)
    flags={obj:obj.hide_render for obj in roof}
    try:
        if hide_roof:
            for obj in roof:obj.hide_render=True
        bpy.ops.render.render(write_still=True)
    finally:
        for obj,flag in flags.items():obj.hide_render=flag
    print('RENDERED',filename,flush=True)

render_preview(hero,'preview-hero.png')
render_preview(rear,'preview-rear.png')
render_preview(interior,'preview-interior.png',True)
scene.camera=hero

# The editable source is saved before any join. Each art collection becomes one
# export module with a common origin. Shared solid-color UVs survive both formats.
palette=bpy.data.images.new('Wayfarer_Palette',width=128,height=128,alpha=True)
names=list(COLORS);pixels=[0.0]*(128*128*4)
for y in range(128):
    for x in range(128):
        index=(y//32)*4+(x//32)
        rgb=COLORS[names[index]] if index<len(names) else COLORS['dark']
        encoded=[12.92*c if c<=.0031308 else 1.055*c**(1/2.4)-.055 for c in rgb]
        k=(y*128+x)*4;pixels[k:k+4]=[*encoded,1]
palette.pixels.foreach_set(pixels)
palette.filepath_raw=str(OUT/'Wayfarer_Palette.png');palette.file_format='PNG';palette.save();palette.pack()
export_mat=bpy.data.materials.new('Wayfarer_shared_palette');export_mat.use_nodes=True
bsdf=export_mat.node_tree.nodes.get('Principled BSDF');bsdf.inputs['Roughness'].default_value=.68
tex=export_mat.node_tree.nodes.new('ShaderNodeTexImage');tex.image=palette
export_mat.node_tree.links.new(tex.outputs['Color'],bsdf.inputs['Base Color'])
source_collections=[c for c in bpy.data.collections if not c.name.startswith(('Presentation_','Guides_','EXPORT'))]
editable_count=sum(1 for c in source_collections for obj in c.objects if obj.type in ('MESH','CURVE','FONT'))
group('EXPORT_TEMP');exports=[];stats={}
deps=bpy.context.evaluated_depsgraph_get()
for collection in source_collections:
    pieces=[]
    for source in list(collection.objects):
        if source.type not in ('MESH','CURVE','FONT'):continue
        data=bpy.data.meshes.new_from_object(source.evaluated_get(deps),preserve_all_data_layers=True,depsgraph=deps)
        obj=bpy.data.objects.new(source.name+'_export',data)
        CURRENT.objects.link(obj);obj.matrix_world=source.matrix_world.copy()
        for old_uv in list(data.uv_layers):data.uv_layers.remove(old_uv)
        uv=data.uv_layers.new(name='PaletteUV');uv.active_render=True
        for polygon in data.polygons:
            material=data.materials[polygon.material_index] if len(data.materials)>polygon.material_index else MATS['dark']
            index=names.index(material.name) if material.name in names else 2
            coord=((index%4+.5)/4,(index//4+.5)/4)
            for loop in polygon.loop_indices:uv.data[loop].uv=coord
            polygon.material_index=0
        data.materials.clear();data.materials.append(export_mat);pieces.append(obj)
    if not pieces:continue
    bpy.ops.object.select_all(action='DESELECT')
    for obj in pieces:obj.select_set(True)
    bpy.context.view_layer.objects.active=pieces[0];bpy.ops.object.join()
    obj=bpy.context.object;obj.name=collection.name
    scene.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    obj.data.calc_loop_triangles()
    stats[obj.name]={'triangles':len(obj.data.loop_triangles),'vertices':len(obj.data.vertices)}
    exports.append(obj)
bpy.ops.object.select_all(action='DESELECT')
for obj in exports:obj.select_set(True)
bpy.context.view_layer.objects.active=exports[0]
bpy.ops.export_scene.fbx(filepath=str(OUT/'Wayfarer_Convoy_06.fbx'),use_selection=True,
    object_types={'MESH'},axis_forward='-Z',axis_up='Y',use_mesh_modifiers=True,
    add_leaf_bones=False,path_mode='COPY',embed_textures=True,bake_anim=False)
bpy.ops.export_scene.gltf(filepath=str(OUT/'Wayfarer_Convoy_06.glb'),export_format='GLB',
    use_selection=True,export_apply=True)
coords=[obj.matrix_world@Vector(corner) for obj in exports for corner in obj.bound_box]
bounds={a:[round(min(v[i] for v in coords),4),round(max(v[i] for v in coords),4)] for i,a in enumerate('XYZ')}
dimensions={a:round(b-a0,4) for a,(a0,b) in bounds.items()}
report={'asset':'Wayfarer Convoy 06','blender':bpy.app.version_string,
    'editable_art_objects':editable_count,'mesh_modules':len(exports),
    'triangles':sum(s['triangles'] for s in stats.values()),
    'bounds_blender_z_up':bounds,'dimensions_source_units':dimensions,
    'intended_studs_per_source_unit':2,'dimensions_studs':{a:round(d*2,4) for a,d in dimensions.items()},
    'footprint_budget_source_units':[54,36],'modules':stats,
    'excludes':['presentation plinth','backdrop','presentation rocks','lights','cameras'],
    'runtime_integration':'Not imported into Roblox; socket fit and collision traversal remain unverified'}
assert len(exports)<=15,report
assert report['triangles']<=35000,report['triangles']
assert dimensions['X']<=54 and dimensions['Y']<=36,dimensions
(OUT/'mesh-report.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
print('EXPORT_COMPLETE',json.dumps(report),flush=True)
