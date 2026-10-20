"""MK2-only helpers. Shared gen_kit stays read-only."""
import sys
import math
import json
import hashlib
from pathlib import Path
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix
import gen_kit as k

IDENT=((1,0,0),(0,1,0),(0,0,1))
VIEWS=("front","back","left","right","top","three-quarter")

def panel(mesh,outline,origin,basis=IDENT,thickness=.07,bevel=.02):
    u,v,n=map(Vector,basis)
    origin=Vector(origin)
    cx=sum(p[0] for p in outline)/len(outline)
    cy=sum(p[1] for p in outline)/len(outline)
    layers=((0,0),(thickness,0)) if bevel<=.005 else ((0,bevel),(bevel,0),(thickness-bevel,0),(thickness,bevel))
    rows=[]
    for d,inset in layers:
        rows.append([origin+u*(x+math.copysign(inset,cx-x) if x!=cx else x)+
                     v*(y+math.copysign(inset,cy-y) if y!=cy else y)+n*d for x,y in outline])
    mesh.loft(rows)

def rect(w,h,c=.06):
    return k.chamfer_outline(-w/2,w/2,-h/2,h/2,c)

def point(origin,basis,x=0,y=0,z=0):
    return Vector(origin)+Vector(basis[0])*x+Vector(basis[1])*y+Vector(basis[2])*z

def finalize(objects,scale):
    for obj in objects:
        bpy.context.view_layer.objects.active=obj
        if obj.name=="GEN_Body_Sage":
            mod=obj.modifiers.new("Family body chamfer","BEVEL")
            mod.width=.22*scale; mod.segments=2; mod.limit_method="ANGLE"
            mod.angle_limit=math.radians(25); mod.harden_normals=True
            bpy.ops.object.modifier_apply(modifier=mod.name)
            bm=bmesh.new(); bm.from_mesh(obj.data)
            bmesh.ops.dissolve_degenerate(bm,dist=1e-6,edges=list(bm.edges))
            bm.to_mesh(obj.data); bm.free()
        for p in obj.data.polygons: p.use_smooth=True
        curved=obj.name in ("GEN_Hoses_Charcoal","GEN_Anim_Core_Neon")
        obj.data.set_sharp_from_angle(angle=math.radians(65 if curved else (10 if obj.name=="GEN_CoreCollars_Metal" else 15)))
        if not curved:
            mod=obj.modifiers.new("Area weighted normals","WEIGHTED_NORMAL")
            mod.keep_sharp=True; mod.weight=50
            bpy.ops.object.modifier_apply(modifier=mod.name)
        mod=obj.modifiers.new("Export triangles","TRIANGULATE")
        mod.keep_custom_normals=True
        bpy.ops.object.modifier_apply(modifier=mod.name)

def clip_plane(poly,value,axis,above):
    result=[]
    for a,b in zip(poly,poly[1:]+poly[:1]):
        ina=a[axis]>=value if above else a[axis]<=value
        inb=b[axis]>=value if above else b[axis]<=value
        if ina: result.append(a)
        if ina!=inb: result.append(a+(b-a)*((value-a[axis])/(b[axis]-a[axis])))
    return result

def paint_stripe(shell,mat,collection,z0,z1,gap,scale):
    paint=k.Mesh("GEN_Stripe_Orange",mat,collection)
    for face in shell.data.polygons:
        poly=[shell.matrix_world@shell.data.vertices[i].co for i in face.vertices]
        if max(v.z for v in poly)<z0 or min(v.z for v in poly)>z1: continue
        poly=clip_plane(clip_plane(poly,z0,2,True),z1,2,False)
        pieces=[poly] if face.normal.y>-.8 else [clip_plane(poly,-gap,0,False),clip_plane(poly,gap,0,True)]
        for p in pieces:
            if len(p)>=3:
                p=[v+face.normal*.008*scale for v in p]
                paint.add(p,[(0,i,i+1) for i in range(1,len(p)-1)])
    return paint.finish()

def gray(im):
    alpha=im[:,:,3:4].astype(float)/255
    return np.uint8(np.clip(im[:,:,:3]*alpha+196*(1-alpha),0,255))

def deliver(here,ref,scene,asset,preview,objects,motions,scale,flap_pivot):
    quick="--quick" in sys.argv
    low="--low-memory" in sys.argv
    compare_only="--compare-only" in sys.argv
    geometry_only="--geometry-only" in sys.argv
    res=640 if quick else 1000
    samples=16 if quick else (128 if low else 48)
    report=k.object_report(objects)
    report.update({"axis_convention":scene["AxisConvention"],"MODEL_SCALE":scale,
        "build_parameters":{"resolution":res,"samples":samples,"denoising":not low},
        "source_sha256":{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in
            (here/"build_mk2.py",here/"kit_mk2.py",here/"run_mk2.py",here.parent/"gen_kit.py",here.parent/"palette.json")},
        "part_counts":{"core_columns":1,"collar_assemblies":2,"collar_bands":4,"safety_rails":4,
            "rail_bolts":8,"hoses":2,"hose_ferrules":4,"fin_banks":2,"fins_per_bank":5,
            "intakes":1,"intake_guards":2,"intake_guard_bolts":2,"indicators":1,"indicator_bars":3,
            "indicator_screws":4,"vent_panels":3,"vent_slots":[3,4,4],"vent_bolts":12,
            "feet":4,"foot_anchors":4,"orbit_rings":0,"external_pylons":0,"cap_emitter_strips":0}})
    print("MESH REPORT",json.dumps({n:report[n] for n in ("object_count","triangles","dimensions")}),flush=True)
    print("DEGENERATES",[(p["name"],p["zero_area_triangles"]) for p in report["objects"] if p["zero_area_triangles"]],flush=True)
    if report["triangles"]>10000:
        print("BUDGET",[(p["name"],p["triangles"]) for p in report["objects"]],flush=True)
    assert report["triangles"]<=10000,report["triangles"]
    assert report["bounds_min"][2]>=-1e-6
    assert abs(report["dimensions"][2]-9.67*scale)<1e-4
    assert all(len(o.data.materials)==1 for o in objects)
    assert all(p["zero_area_triangles"]==0 for p in report["objects"])
    pivots={"axis_convention":scene["AxisConvention"],
        "rest_pose":"All animation removed before blend/export. Blender local-to-world rest transforms.",
        "objects":[],"followers":{},
        "Roblox_import_note":"FBX/GLB node origins roundtrip checked. No Studio work; pivots.json is authoritative."}
    for name,(_,_,motion,group) in motions.items():
        row=k.pivot_record(bpy.data.objects[name],motion)
        row["group"]=group
        pivots["objects"].append(row)

    scene.render.engine="CYCLES"
    scene.cycles.samples=samples
    scene.cycles.use_denoising=not low
    scene.render.resolution_x=res; scene.render.resolution_y=res
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    scene.render.image_settings.color_mode="RGBA"
    scene.render.film_transparent=True
    scene.view_settings.view_transform="Standard"
    scene.view_settings.look="None"
    scene.world=bpy.data.worlds.new("GEN_PreviewWorld")
    scene.world.use_nodes=True
    bg=next(n for n in scene.world.node_tree.nodes if n.type=="BACKGROUND")
    bg.inputs["Color"].default_value=(.70,.70,.70,1)
    bg.inputs["Strength"].default_value=.60
    for name,loc,energy,size in [
        ("Key",(-7,-10,15),1300,8),("Fill",(7,-2,10),350,7),("Rim",(0,8,13),400,6)]:
        data=bpy.data.lights.new("GEN_Light_"+name,"AREA")
        data.energy=energy*scale**2; data.shape="DISK"; data.size=size*scale
        obj=bpy.data.objects.new(data.name,data); preview.objects.link(obj)
        obj.location=Vector(loc)*scale; k.aim(obj,Vector((0,0,4))*scale)
    camera_specs={
        "front":(0,1.7,(0,0,4.75),11.65),
        "back":(180,1.7,(0,0,4.75),11.65),
        "left":(-90,1.0,(0,0,4.80),10.7),
        "right":(90,1.0,(0,0,4.80),10.7),
        "top":(0,90,(0,0,0),11.65),
        "three-quarter":(26,20,(0,0,4.7),13.0),
    }
    cameras={n:k.camera(preview,n,Vector(t)*scale,az,el,w*scale) for n,(az,el,t,w) in camera_specs.items()}
    for n,cam in cameras.items():
        target=Vector(camera_specs[n][2])*scale
        cam.location=target+(cam.location-target)*scale
    master=cameras["three-quarter"]
    target=Vector((0,0,4.7))*scale
    master.location=target+(master.location-target)*1.375
    master.data.type="PERSP"; master.data.lens=118.25
    def render(n,path):
        scene.camera=cameras[n]; scene.render.filepath=str(path)
        bpy.ops.render.render(write_still=True)

    if "--mesh-preview" in sys.argv:
        bpy.ops.wm.save_as_mainfile(filepath=str(here/"iteration.blend"))
        return

    differences=[
        "Rear rail conflict: model follows master/side glass-boundary rails at Y=-0.26. Back-view rear-face rails would require moving them about 1.5 studs rearward and rotating their bolt faces 90 degrees; the back render therefore lacks that view's two rear-facing yellow strips.",
        "Master has one large cap bolt on its visible side; generated sides show two. Model follows master: one per side.",
        "Top reference exposes vertical rail faces, indicator and an oversized rear sand ledge despite nominal overhead projection; true orthographic top render cannot reproduce those exposures.",
        "Intake hood top is Z=3.39 from front reference; the side reference implies approximately 3.82, a 0.43-stud conflict. Front/master priority keeps the lower hood; side hood silhouette is consequently lower.",
        "Master camera remains approximate: roof/top exposure, foot perspective and cabinet-to-base registration do not coincide exactly, despite passing silhouette IoU.",
        "Cabinet/window borders, cap lower-edge notches and sand corner transitions are simpler than the master. Side window reads flatter; core and collar highlights differ.",
        "Shoulder slopes and five-fin bank profiles differ; the far hose is more occluded in the model master view. Hose curvature/ferrule offsets are approximate.",
        "Front three-slot panel is squarer and smaller in projection; side grilles, panel seams, indicator tilt and bolt offsets are not pixel-aligned.",
        "Foot pocket rims/anchor heights, plinth facet breaks, intake jamb/lip profiles and local stripe foreshortening differ from the references.",
        "Exact inherited MK1 colours render less saturated than MK2's yellow/cyan reference appearance. Transparent glass, core emission, highlights and shadows differ; no textures or generated grain are reproduced.",
    ]
    report["animated_rest_matrices"]={n:[list(row) for row in bpy.data.objects[n].matrix_world] for n in motions}
    glass_bs=next(n for n in bpy.data.materials["Glass_WindowCyan"].node_tree.nodes if n.type=="BSDF_PRINCIPLED")
    comparisons=None
    if not geometry_only:
        comparisons={"method":{
            "alignment":"MK1 gen_kit.compare: uniform longest-dimension bounding-box fit, centered; no anisotropic warp.",
            "reference_mask":"MK1 saturation >0.09 OR max RGB <112; fill enclosed highlight holes <=1000 px; preserve hose holes.",
            "model_mask":"Geometric coverage render alpha >0.5; glass temporarily opaque for coverage only; no floor/shadow. Beauty glass alpha0.045. Same MK1 threshold and alignment.",
            "limits":"IoU is silhouette overlap, not exact detail correspondence."},
            "camera_parameters":camera_specs,"camera_projection":{n:("perspective 118.25mm distance 55" if n=="three-quarter" else "orthographic") for n in VIEWS},
            "source_sha256":report["source_sha256"],"build_parameters":report["build_parameters"],"reference_sha256":{n:hashlib.sha256((ref/("view-"+n+".png")).read_bytes()).hexdigest() for n in VIEWS},"views":{},"exact_reference_match":False,"remaining_visible_differences":differences}
        for n in VIEWS:
            glass_bs.inputs["Alpha"].default_value=1.0
            render(n,here/("render-"+n+".png"))
            glass_bs.inputs["Alpha"].default_value=.045
            visual_path=here/("render-"+n+".png")
            if compare_only:
                visual_path=here/("beauty-"+n+".png")
                render(n,visual_path)
                k.save_png(visual_path,gray(k.load_image(visual_path)))
            comparisons["views"][n]=k.compare(ref/("view-"+n+".png"),visual_path,here/("compare-"+n+".png"),n,mask_path=here/("render-"+n+".png"))
            assert comparisons["views"][n]["render_not_clipped"]
            print("COMPARE",n,comparisons["views"][n]["silhouette_iou"],flush=True)
        comparisons["all_silhouettes_pass_0_92"]=all(v["passes_0_92"] for v in comparisons["views"].values())
        k.write_json(here/"compare.json",comparisons)
        if compare_only:
            k.write_json(here/"iteration-mesh-report.json",report)
            # Save preview for camera diagnosis, separate from final deliverable.
            bpy.ops.wm.save_as_mainfile(filepath=str(here/"iteration.blend"))
            return
        floor=k.Mesh("GEN_Preview_Ground",k.material("PreviewGray","#DBDBDB","SmoothPlastic"),preview)
        floor.add([(-2000,-2000,0),(2000,-2000,0),(2000,2000,0),(-2000,2000,0)],[(0,1,2,3)])
        floor.finish(scale=scale)
        for n in VIEWS:
            render(n,here/("beauty-"+n+".png"))
            k.compare(ref/("view-"+n+".png"),here/("beauty-"+n+".png"),here/("compare-"+n+".png"),n,
                      mask_path=here/("render-"+n+".png"))
        sheet=np.full((1310,1800,3),214,np.uint8)
        for i,n in enumerate(VIEWS):
            x=(i%3)*600; y=(i//3)*655
            k.label(sheet,"MK2 / "+n,x+18,y+18,3)
            sheet[y+55:y+655,x:x+600]=k.resize(gray(k.load_image(here/("beauty-"+n+".png"))),600,600)
        k.save_png(here/"mk2-sheet.png",sheet)
        k.save_png(here/"mk2-three-quarter.png",gray(k.load_image(here/"beauty-three-quarter.png")))
        animate(scene,objects,motions,here,render,pivots)

    scene.camera=cameras["three-quarter"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects: o.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    k.write_json(here/"pivots.json",pivots)
    bpy.ops.wm.save_as_mainfile(filepath=str(here/"Shield_Generator_MK2.blend"))
    bpy.ops.export_scene.fbx(filepath=str(here/"Shield_Generator_MK2.fbx"),use_selection=True,
        object_types={"MESH"},use_mesh_modifiers=True,mesh_smooth_type="FACE",
        bake_anim=False,add_leaf_bones=False,axis_forward="-Y",axis_up="Z",
        apply_unit_scale=False,global_scale=1.0,path_mode="AUTO",use_custom_props=True)
    bpy.ops.export_scene.gltf(filepath=str(here/"Shield_Generator_MK2.glb"),export_format="GLB",
        use_selection=True,export_apply=True,export_yup=True,export_animations=False,
        export_extras=True,export_materials="EXPORT",export_normals=True)
    report["export_roundtrips"]=roundtrips(here,report)
    bpy.ops.wm.open_mainfile(filepath=str(here/"Shield_Generator_MK2.blend"))
    bpy.context.view_layer.update()
    saved=list(bpy.data.collections["MK2"].objects)
    checks={
        "no_actions":len(bpy.data.actions)==0,
        "no_object_animation":all(o.animation_data is None for o in saved),
        "no_material_animation":all(m.node_tree is None or m.node_tree.animation_data is None for m in bpy.data.materials),
        "no_modifiers":all(len(o.modifiers)==0 for o in saved),
        "rest_matrices_match":all(np.allclose(np.array(bpy.data.objects[p["name"]].matrix_world),p["rest_transform"]["matrix_world"],atol=1e-6) for p in pivots["objects"]),
    }
    assert all(checks.values()),checks
    report["rest_pose_checks"]=checks
    k.write_json(here/"mesh-report.json",report)
    if comparisons: write_readme(here,report,pivots,comparisons)

def animate(scene,objects,motions,here,render,pivots):
    rest={o.name:(o.location.copy(),o.rotation_euler.copy(),o.scale.copy()) for o in objects}
    neon=[bpy.data.objects[n] for n in motions if n.endswith("_Neon")]
    originals={o.name:o.data.materials[0] for o in neon}
    for o in neon: o.data.materials[0]=o.data.materials[0].copy()
    core=bpy.data.objects["GEN_Anim_Core_Neon"]
    flap=bpy.data.objects["GEN_Anim_IntakeFlap_Charcoal"]
    frames=(1,9,17,25)
    for i,f in enumerate(frames):
        core.scale=(1+i*.035/3,)*3; core.keyframe_insert("scale",frame=f)
        flap.rotation_euler.x=math.radians(25*i/3); flap.keyframe_insert("rotation_euler",frame=f)
        for j,o in enumerate(neon):
            bs=next(n for n in o.data.materials[0].node_tree.nodes if n.type=="BSDF_PRINCIPLED")
            value=.12+.75*i/3 if j==0 else (1.2 if i>=j else 0)
            bs.inputs["Emission Strength"].default_value=value
            bs.inputs["Emission Strength"].keyframe_insert("default_value",frame=f)
            bs.inputs["Base Color"].default_value=originals[o.name].diffuse_color if j==0 or i>=j else (.005,.025,.025,1)
            bs.inputs["Base Color"].keyframe_insert("default_value",frame=f)
    scene.frame_start=1; scene.frame_end=25
    strip=np.full((565,2000,3),216,np.uint8)
    evidence=[]
    for i,f in enumerate(frames):
        scene.frame_set(f); bpy.context.view_layer.update()
        evidence.append({"frame":f,"flap_angle_degrees":math.degrees(flap.rotation_euler.x),
                         "flap_pivot_world":list(flap.matrix_world.translation),"core_scale":list(core.scale)})
        render("three-quarter",here/f"anim-frame-{f:02d}.png")
        k.label(strip,f"FRAME {f} / {round(25*i/3)} DEG",i*500+12,18,2)
        strip[55:555,i*500:(i+1)*500]=k.resize(gray(k.load_image(here/f"anim-frame-{f:02d}.png")),500,500)
    k.save_png(here/"anim-check.png",strip)
    for o in objects:
        o.animation_data_clear()
        o.location,o.rotation_euler,o.scale=rest[o.name]
    for o in neon:
        temp=o.data.materials[0]
        temp.node_tree.animation_data_clear(); o.data.materials[0]=originals[o.name]
        bpy.data.materials.remove(temp)
    for a in list(bpy.data.actions): bpy.data.actions.remove(a)
    scene.frame_set(1); scene.frame_end=250; bpy.context.view_layer.update()
    pivots["rendered_animation_demo"]=evidence

def roundtrips(here,report):
    result={}
    for ext in ("fbx","glb"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        if ext=="fbx": bpy.ops.import_scene.fbx(filepath=str(here/f"Shield_Generator_MK2.{ext}"),use_custom_normals=True)
        else: bpy.ops.import_scene.gltf(filepath=str(here/f"Shield_Generator_MK2.{ext}"))
        imported=[o for o in bpy.context.scene.objects if o.type=="MESH"]
        bpy.context.view_layer.update()
        r=k.object_report(imported)
        source={o["name"]:o for o in report["objects"]}
        dest={o["name"]:o for o in r["objects"]}
        checks={"object_count":len(imported)==report["object_count"],"names":set(source)==set(dest),
            "total_triangles":r["triangles"]==report["triangles"],
            "per_object_triangles":all(n in dest and source[n]["triangles"]==dest[n]["triangles"] for n in source),
            "bounds":all(np.allclose(source[n][b],dest[n][b],atol=2e-4) for n in source for b in ("bounds_min","bounds_max")),
            "origins":all(np.allclose(source[n]["origin"],dest[n]["origin"],atol=2e-4) for n in source),
            "single_material":all(len(o.data.materials)==1 for o in imported),
            "material_names":all(source[n]["materials"]==dest[n]["materials"] for n in source),
            "no_actions":len(bpy.data.actions)==0,
            "animated_rest_axes_scale":all(np.allclose(np.array(bpy.data.objects[n].matrix_world),m,atol=2e-4) for n,m in report["animated_rest_matrices"].items())}
        result[ext]={"checks":checks,"object_count":r["object_count"],"triangles":r["triangles"],"dimensions":r["dimensions"]}
        print("ROUNDTRIP",ext,json.dumps(result[ext]),flush=True)
        assert all(checks.values()),result[ext]
    return result

def write_readme(here,r,p,c):
    rows="\n".join(f"| {n} | {c['views'][n]['silhouette_iou']:.6f} | {'PASS' if c['views'][n]['passes_0_92'] else 'BELOW TARGET'} |" for n in VIEWS)
    ps="\n".join(f"| `{a['name']}` | {a['pivot_studs']} | {a['suggested_motion']} |" for a in p["objects"])
    ds="\n".join("- "+d for d in c["remaining_visible_differences"])
    (here/"README.md").write_text(f"""# MK2 Reinforced shield generator

Measured reconstruction; not an exact reference match or art-approved asset.

## Geometry

- Bounds `{r['bounds_min']}` to `{r['bounds_max']}`.
- Dimensions **{' x '.join(str(v) for v in r['dimensions'])} studs**.
- **{r['triangles']} triangles, {r['object_count']} single-material mesh objects**, collection `MK2`.
- Origin ground centre; front -Y, up Z; one unit per stud. `MODEL_SCALE` uniformly scales the model.
- MK1 material names/colours reused directly from `../palette.json`; `palette.json` adds only sampled window glass.
- Applied two-segment family bevels, weighted panel normals and triangulation. No textures.
- FBX and GLB fresh-scene reimports verify names/count, triangles, bounds, origins and material names.
- Saved blend reopened: no animation/actions/modifiers; rest matrices match `pivots.json`.

Sources: `build_mk2.py`, `kit_mk2.py`, `mesh-report.json`, reference `mk2/notes.md`.

## Comparison

| View | IoU | 0.92 gate |
|---|---:|---|
{rows}

`compare-*.png`: reference, render, 50% overlay. Same unchanged MK1 segmentation
and uniform longest-dimension alignment, preserving hose air holes. No image warping.
IoU measures silhouette only. Five tracing cameras are orthographic; master uses 118.25mm perspective at distance55, azimuth26/elevation20 degrees. Glass is opaque only in the physical coverage mask, transparent in beauty renders.

## Animation

| Object | Pivot XYZ studs | Motion |
|---|---|---|
{ps}

`anim-check.png` renders actual keyed frames 1/9/17/25, then all keys are removed.
The cap has no cyan strip in the master, so no invented emitter strip is present.
Core local Z is up. Flap local X is its hinge. Indicator axes follow its face.
No Studio or Roblox animation/import acceptance is claimed.

## Remaining visible differences

{ds}

## Rebuild

```powershell
python -B assets/models/shield-generator/mk2/run_mk2.py
```

`--quick --low-memory --compare-only`: 640px/16-sample iterative comparisons.
Default: 1000px/48 samples with denoising, matching MK1 defaults.
`--low-memory`: 1000px/128 samples without denoising, same MK1 fallback.
`--geometry-only`: geometry/export checks only, does not refresh render evidence.
All temp/config/log files are confined to this folder. Parent helpers are read-only.
No commit, Studio work, src/docs edits or writes to another level.
""",encoding="utf8")
