"""Build an editable lunar POI and portable art exports in Blender 4.4.

Run: blender --background --python build_lander.py
Geometry uses Z up, front -Y, and an origin at ground level.
"""

import bpy
import math
import random
import json
import sys
from pathlib import Path
from mathutils import Vector, Quaternion

OUT = Path(__file__).resolve().parent
sys.path.insert(0, str(OUT))
random.seed(707)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
for collection in list(bpy.data.collections):
    bpy.data.collections.remove(collection)

COLORS = {
    "ivory": (0.64, 0.69, 0.67),
    "metal": (0.25, 0.32, 0.36),
    "dark": (0.065, 0.095, 0.12),
    "orange": (0.88, 0.27, 0.075),
    "navy": (0.025, 0.09, 0.19),
    "cyan": (0.07, 0.74, 0.85),
    "amber": (1.0, 0.39, 0.055),
    "rubber": (0.026, 0.035, 0.043),
    "silver": (0.46, 0.56, 0.60),
    "dust": (0.25, 0.28, 0.31),
    "rock": (0.16, 0.19, 0.23),
    "rust": (0.24, 0.095, 0.048),
}
MATS = {}
for name, rgb in COLORS.items():
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*rgb, 1)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*rgb, 1)
    bsdf.inputs["Roughness"].default_value = 0.65
    bsdf.inputs["Metallic"].default_value = 0.45 if name in ("metal", "dark", "silver", "navy") else 0.1
    if name in ("cyan", "amber"):
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1)
        bsdf.inputs["Emission Strength"].default_value = 2.2
    MATS[name] = mat

CURRENT = None
def group(name):
    global CURRENT
    CURRENT = bpy.data.collections.get(name)
    if CURRENT is None:
        CURRENT = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(CURRENT)
    return CURRENT

def finish(obj, name, mat):
    obj.name = name
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    CURRENT.objects.link(obj)
    if mat:
        obj.data.materials.append(MATS[mat])
    return obj

def bevel_obj(obj, width):
    if width > 0:
        mod = obj.modifiers.new("Small machined edge", "BEVEL")
        mod.width = width
        mod.segments = 1
        mod.affect = "EDGES"
        mod = obj.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
        mod.keep_sharp = True
    return obj

def box(name, loc, size, mat, bevel=0.05):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    obj = bpy.context.object
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    finish(obj, name, mat)
    return bevel_obj(obj, bevel)

def cyl(name, loc, radius, depth, mat, vertices=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=loc)
    obj = finish(bpy.context.object, name, mat)
    return bevel_obj(obj, min(0.04, radius * 0.1))

def beam(name, a, b, width, mat):
    a, b = Vector(a), Vector(b)
    obj = box(name, (a+b)/2, (width, width, (b-a).length), mat, min(width/6, 0.035))
    obj.rotation_euler = (b-a).to_track_quat("Z", "Y").to_euler()
    return obj

def tube(name, points, radius, mat):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.resolution_u = 1
    cu.bevel_depth = radius
    cu.bevel_resolution = 0
    cu.resolution_u = 2
    spline = cu.splines.new("POLY")
    spline.points.add(len(points)-1)
    for p, co in zip(spline.points, points):
        p.co = (*co, 1)
    obj = bpy.data.objects.new(name, cu)
    CURRENT.objects.link(obj)
    obj.data.materials.append(MATS[mat])
    return obj

def text(name, body, loc, size, mat, rotation=(math.pi/2, 0, 0)):
    cu = bpy.data.curves.new(name, "FONT")
    cu.body = body
    cu.size = size
    cu.extrude = 0.003
    cu.resolution_u = 2
    cu.space_character = 1.15
    obj = bpy.data.objects.new(name, cu)
    CURRENT.objects.link(obj)
    obj.location = loc
    obj.rotation_euler = rotation
    obj.data.materials.append(MATS[mat])
    return obj

def mesh(name, verts, faces, mat):
    data = bpy.data.meshes.new(name)
    data.from_pydata(verts, [], faces)
    data.update()
    obj = bpy.data.objects.new(name, data)
    CURRENT.objects.link(obj)
    obj.data.materials.append(MATS[mat])
    return obj

def prism(name, xz, yfront, yback, mat):
    n = len(xz)
    verts = [(x, yfront, z) for x,z in xz] + [(x,yback,z) for x,z in xz]
    faces = [tuple(reversed(range(n))), tuple(range(n,n*2))]
    faces += [(i, (i+1)%n, (i+1)%n+n, i+n) for i in range(n)]
    return bevel_obj(mesh(name, verts, [tuple(reversed(f)) for f in faces], mat), 0.045)

exec(compile((OUT / "geometry.py").read_text(encoding="utf-8"), "geometry.py", "exec"))
backdrop=box("Studio backdrop",(0,0,-1.03),(2000,2000,.2),"dark",0)
def area(name,loc,color,power,size,target):
    data=bpy.data.lights.new(name,"AREA")
    data.energy=power; data.shape="DISK";data.size=size;data.color=color
    obj=bpy.data.objects.new(name,data);CURRENT.objects.link(obj)
    obj.location=loc;obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
    return obj
area("Large cold sky fill",(4,-12,20),(.53,.70,1),2600,14,(0,0,0))
area("Soft warm rim",(-10,8,17),(1,.64,.35),3300,9,(0,0,3))
area("Door interior bounce",(0,-2,3.8),(.15,.77,1),95,2,(0,2,2))
data=bpy.data.lights.new("Low lunar sun","SUN");data.energy=2.6;data.angle=.07;data.color=(1,.85,.68)
obj=bpy.data.objects.new("Low lunar sun",data);CURRENT.objects.link(obj);obj.rotation_euler=(.45,-.52,-.55)
def camera(name,loc,target,scale):
    data=bpy.data.cameras.new(name);data.type="ORTHO";data.ortho_scale=scale
    obj=bpy.data.objects.new(name,data);CURRENT.objects.link(obj);obj.location=loc
    obj.rotation_euler=(Vector(target)-obj.location).to_track_quat("-Z","Y").to_euler()
    data.lens=48;data.clip_end=3000
    return obj
hero=camera("01 HERO",(-38,-42,28),(-1,0,3),46)
rear=camera("02 REAR",(34,32,25),(-1,0,3),46)
interior=camera("03 INTERIOR",(-23,-22,23),(-2,0,2.5),29)
scene=bpy.context.scene
scene.camera=hero
scene.render.engine="CYCLES"
scene.cycles.samples=24
scene.cycles.use_denoising=True
scene.cycles.max_bounces=6
scene.render.resolution_x=1800;scene.render.resolution_y=1300;scene.render.resolution_percentage=100
scene.world.color=(.13,.13,.13)
scene.world.use_nodes=True
scene.world.node_tree.nodes.get("Background").inputs[0].default_value=(.15,.20,.30,1)
scene.world.node_tree.nodes.get("Background").inputs[1].default_value=.35
scene.view_settings.view_transform="AgX"
scene.view_settings.look="AgX - Medium High Contrast"
scene.render.image_settings.file_format="PNG"
scene.render.film_transparent=False
scene.use_nodes=True
nodes=scene.node_tree.nodes;nodes.clear()
rl=nodes.new("CompositorNodeRLayers")
glare=nodes.new("CompositorNodeGlare");glare.glare_type="FOG_GLOW";glare.quality="MEDIUM";glare.threshold=2
glare.mix=-.94
comp=nodes.new("CompositorNodeComposite")
scene.node_tree.links.new(rl.outputs["Image"],glare.inputs["Image"])
scene.node_tree.links.new(glare.outputs["Image"],comp.inputs["Image"])
scene.unit_settings.system="NONE"
scene["Asset"]="SELENE CARGO 12 - crashed cargo lander"
scene["Scale guidance"]="Scale model in Studio so clear doorway is at least 6 studs tall. No runtime registration included."
scene["Export collections"]="All collections except Presentation_* and Guides_*"
for screen in bpy.data.screens:
    for area_ui in screen.areas:
        if area_ui.type=="VIEW_3D":
            area_ui.spaces.active.region_3d.view_perspective="CAMERA"
            area_ui.spaces.active.clip_end=3000
            area_ui.spaces.active.shading.type="MATERIAL"
# Keep lamps and guides from cluttering the initial Blender camera view.
bpy.ops.object.select_all(action="DESELECT")
bpy.context.view_layer.objects.active=None
scene.render.filepath=str(OUT/"preview-hero.png")
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/"Selene_Cargo_12.blend"))
print("ASSET_SAVED",flush=True)
def render_preview():
    if "--skip-renders" not in sys.argv:
        bpy.ops.render.render(write_still=True)
render_preview()
print("HERO_RENDERED",flush=True)
scene.camera=rear
scene.render.resolution_x=1500;scene.render.resolution_y=1250
scene.render.filepath=str(OUT/"preview-rear.png")
render_preview()
scene.camera=interior
scene.render.resolution_x=1500;scene.render.resolution_y=1250
for obj in bpy.data.collections["Hull_RemovableRoof"].objects:obj.hide_render=True
pass
scene.render.filepath=str(OUT/"preview-interior.png")
render_preview()
for obj in bpy.data.collections["Hull_RemovableRoof"].objects:obj.hide_render=False
pass
scene.camera=hero
print("PREVIEWS_COMPLETE",flush=True)

# Export joined modules, with deterministic solid-color UVs and a tiny shared
# palette texture. Originals stay editable in the saved .blend file.
palette=bpy.data.images.new("Selene_Palette",width=128,height=128,alpha=True)
names=list(COLORS)
pixels=[0.0]*(128*128*4)
for y in range(128):
    for x in range(128):
        index=(y//32)*4+(x//32)
        rgb=COLORS[names[index]] if index<len(names) else COLORS["dark"]
        # This byte-buffer image stores sRGB values. Encode the scene-linear
        # material colors before saving so texture sampling restores them.
        encoded=[12.92*c if c<=0.0031308 else 1.055*c**(1/2.4)-0.055 for c in rgb]
        k=(y*128+x)*4;pixels[k:k+4]=[*encoded,1]
palette.pixels.foreach_set(pixels)
palette.filepath_raw=str(OUT/"Selene_Palette.png");palette.file_format="PNG";palette.save()
palette.pack()
export_mat=bpy.data.materials.new("Selene_shared_palette")
export_mat.use_nodes=True
bsdf=export_mat.node_tree.nodes.get("Principled BSDF")
bsdf.inputs["Roughness"].default_value=.65
tex=export_mat.node_tree.nodes.new("ShaderNodeTexImage");tex.image=palette
export_mat.node_tree.links.new(tex.outputs["Color"],bsdf.inputs["Base Color"])
source_collections=[c for c in bpy.data.collections if not c.name.startswith(("Presentation_","Guides_","EXPORT"))]
group("EXPORT_TEMP")
exports=[];stats={}
deps=bpy.context.evaluated_depsgraph_get()
for collection in source_collections:
    pieces=[]
    for source in list(collection.objects):
        if source.type not in ("MESH","CURVE","FONT"):continue
        data=bpy.data.meshes.new_from_object(source.evaluated_get(deps),preserve_all_data_layers=True,depsgraph=deps)
        obj=bpy.data.objects.new(source.name+"_export",data)
        CURRENT.objects.link(obj);obj.matrix_world=source.matrix_world.copy()
        for old_uv in list(data.uv_layers):
            data.uv_layers.remove(old_uv)
        uv=data.uv_layers.new(name="PaletteUV")
        uv.active_render=True
        for p in data.polygons:
            material=data.materials[p.material_index] if len(data.materials)>p.material_index else MATS["dark"]
            index=names.index(material.name) if material.name in names else 2
            coord=((index%4+.5)/4,(index//4+.5)/4)
            for loop in p.loop_indices:uv.data[loop].uv=coord
            p.material_index=0
        data.materials.clear();data.materials.append(export_mat)
        pieces.append(obj)
    if not pieces:continue
    bpy.ops.object.select_all(action="DESELECT")
    for obj in pieces:obj.select_set(True)
    bpy.context.view_layer.objects.active=pieces[0]
    bpy.ops.object.join()
    obj=bpy.context.object;obj.name=collection.name
    scene.cursor.location=(0,0,0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
    obj.data.calc_loop_triangles()
    stats[obj.name]={"triangles":len(obj.data.loop_triangles),"vertices":len(obj.data.vertices)}
    exports.append(obj)
bpy.ops.object.select_all(action="DESELECT")
for obj in exports:obj.select_set(True)
bpy.context.view_layer.objects.active=exports[0]
bpy.ops.export_scene.fbx(filepath=str(OUT/"Selene_Cargo_12.fbx"),use_selection=True,object_types={"MESH"},axis_forward="-Z",axis_up="Y",use_mesh_modifiers=True,add_leaf_bones=False,path_mode="COPY",embed_textures=True,bake_anim=False)
bpy.ops.export_scene.gltf(filepath=str(OUT/"Selene_Cargo_12.glb"),export_format="GLB",use_selection=True,export_apply=True)
coords=[obj.matrix_world@Vector(corner) for obj in exports for corner in obj.bound_box]
bounds={a:[round(min(v[i] for v in coords),3),round(max(v[i] for v in coords),3)] for i,a in enumerate("XYZ")}
report={"asset":"Selene Cargo 12","blender":bpy.app.version_string,"mesh_modules":len(exports),"triangles":sum(s["triangles"] for s in stats.values()),"bounds_blender_z_up":bounds,"modules":stats,"excludes":["presentation terrain","lights","cameras","art planning guides"],"runtime_integration":"Not registered or imported in Roblox; concept art model only"}
(OUT/"mesh-report.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
print("EXPORT_COMPLETE",json.dumps(report),flush=True)
