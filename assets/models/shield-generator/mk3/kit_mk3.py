"""MK3-only geometry and evidence helpers. Shared gen_kit is imported read-only."""
import sys
sys.dont_write_bytecode = True
import math
import json
from pathlib import Path
import bpy
import numpy as np
from mathutils import Vector
import gen_kit as k

def panel(mesh,outline,origin,basis,thickness=.07,bevel=.02):
    u,v,n=map(Vector,basis)
    origin=Vector(origin)
    cx=sum(p[0] for p in outline)/len(outline)
    cy=sum(p[1] for p in outline)/len(outline)
    rows=[]
    layers=((0,0),(thickness,0)) if bevel<=.005 else ((0,bevel),(bevel,0),(thickness-bevel,0),(thickness,bevel))
    for d,inset in layers:
        rows.append([origin+u*(x+math.copysign(inset,cx-x) if x!=cx else x)+
                     v*(y+math.copysign(inset,cy-y) if y!=cy else y)+n*d for x,y in outline])
    mesh.loft(rows)

def clip_plane(poly,value,axis,above):
    result=[]
    for a,b in zip(poly,poly[1:]+poly[:1]):
        ina=(a[axis]>=value) if above else (a[axis]<=value)
        inb=(b[axis]>=value) if above else (b[axis]<=value)
        if ina: result.append(a)
        if ina!=inb: result.append(a+(b-a)*((value-a[axis])/(b[axis]-a[axis])))
    return result

def on_gray(im):
    alpha=im[:,:,3:4].astype(float)/255
    return np.uint8(np.clip(im[:,:,:3]*alpha+196*(1-alpha),0,255))

def finish_delivery(g):
    here,ref,scene,preview,objects,report,pivots,scale = [g[n] for n in
        ("HERE","REF","scene","preview","objects","report","pivots","MODEL_SCALE")]
    views=("front","back","left","right","top","three-quarter")
    scene.render.engine="CYCLES"
    scene.cycles.samples=g["SAMPLES"]
    scene.cycles.use_denoising=not g["LOW_MEMORY"]
    scene.render.resolution_x=scene.render.resolution_y=g["RES"]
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
    for name,location,energy,size in [("Key",(-8,-11,17),1500,8),("Fill",(8,-3,12),400,7),("Rim",(0,9,15),500,6)]:
        data=bpy.data.lights.new("GEN_Light_"+name,"AREA")
        data.energy=energy*scale**2; data.shape="DISK"; data.size=size*scale
        obj=bpy.data.objects.new(data.name,data); preview.objects.link(obj)
        obj.location=Vector(location)*scale; k.aim(obj,Vector((0,0,5))*scale)
    specs={
        "front":(0,0,(0,0,5.5),13.4),"back":(180,4,(0,0,5.5),13.4),
        "left":(-90,4,(0,0,5.5),13.4),"right":(90,4,(0,0,5.5),13.4),
        "top":(0,90,(0,0,0),13.4),"three-quarter":(8,12,(0,0,5.2),16.5)}
    cameras={name:k.camera(preview,name,Vector(target)*scale,az,el,s*scale)
             for name,(az,el,target,s) in specs.items()}
    master=cameras["three-quarter"]
    target=Vector(specs["three-quarter"][2])*scale
    master.location=target+(master.location-target)*.875
    master.data.type="ORTHO"; master.data.lens=58
    def render(name,path):
        scene.camera=cameras[name]
        scene.render.filepath=str(path)
        bpy.ops.render.render(write_still=True)
    if "--fit-only" in sys.argv:
        fit_dir=here/"camera-fit"
        fit_dir.mkdir(exist_ok=True)
        scene.render.resolution_x=scene.render.resolution_y=384
        scene.cycles.samples=1
        scene.cycles.use_denoising=False
        image=k.load_image(ref/"view-three-quarter.png")
        _,reference,_=k.aligned(image,k.reference_mask(image),384)
        results=[]
        for projection in ("ORTHO","PERSP"):
            for az in (0,8,16,24):
                for el in (6,12,18,24):
                    camera=cameras["three-quarter"]
                    azr,elr=math.radians(az),math.radians(el)
                    camera.location=target+Vector((math.sin(azr)*math.cos(elr),-math.cos(azr)*math.cos(elr),math.sin(elr)))*35*scale
                    k.aim(camera,target)
                    camera.data.type=projection
                    filename=f"{projection}-{az}-{el}.png"
                    render("three-quarter",fit_dir/filename)
                    ren=k.load_image(fit_dir/filename)
                    _,mask,_=k.aligned(ren,ren[:,:,3]>127,384)
                    iou=float(np.count_nonzero(reference&mask)/np.count_nonzero(reference|mask))
                    results.append({"projection":projection,"azimuth":az,"elevation":el,"iou":iou,"image":filename})
                    print("FIT",json.dumps(results[-1]),flush=True)
        results.sort(key=lambda r:-r["iou"])
        k.write_json(fit_dir/"results.json",results)
        return
    differences=[
        "References are not mutually exact projections: front/side footprint W/D is 1.1009-1.1049; top W/D is 1.0292 (6.97-7.36% disagreement). The model follows front and sides.",
        "Reference elevations show rear pads above front pads and visible foot/deck tops despite dead-level prompts; four identical-height physical clamps cannot reproduce those occlusions exactly.",
        "The top reference crystal and ring occupy a different fraction of the footprint from master/front; master/front proportions govern the model.",
        "The top intake is only about 4% of footprint left of centre versus about 7% in the front; the model uses the front offset.",
        "Ring centre inferred from front is Z 7.64 studs; back/side imply about 7.86 (0.22 higher). The authored ring is Z 7.66. Side base/rim top is about 0.35 studs higher in the images than front.",
        "Front crystal width is about 3.19 studs; side width is about 3.04. A regular hexagon matching the front gives only 2.77 in side view. The six-sided model uses a 1.10 Y cross-section factor, retaining master/front width; its overhead hexagon therefore differs from the top image.",
        "Hose base positions conflict: top places them around the side midpoints; side elevations place them about 3.3 studs toward the rear. Authored bases are Y +1.10, joining the rear clamps. Side hose silhouette and top bend locations remain different.",
        "Master projection remains approximate: lower-body perspective, ring ellipse, crystal framing and foot-lug positions do not all register under one physical camera. Raw IoU is reported without image warping.",
        "The model ring/connector assembly and crystal occupy less overhead area than the top reference. The reference top uses a larger relative emitter assembly than front/master.",
        "The front indicator is partly visible from directly above because its supporting wall is sloped; the generated top reference hides it despite showing the sloped front edge.",
        "Rim panel segmentation, hidden bolt schedule, foot pocket outlines, clamp marks, hose bends, canopy corners and small bevel highlights are inferred approximations.",
        "MK1 palette is reproduced exactly; reference illumination, crystal colour gradients, glow, specular highlights and shadowing are not identical to flat material renders."
    ]
    comparisons={"method":{"alignment":"Unmodified gen_kit.compare: uniform longest-bounds fit and centering, no anisotropic warp or mask dilation.",
        "reference_mask":"Saturation > .09 OR max RGB < 112; fill only enclosed highlight holes <=1000 source pixels.",
        "model_mask":"Transparent model alpha > .5; floor and shadows excluded.",
        "limits":"Silhouette IoU does not measure internal details or prove an exact match."},
        "views":{},"camera_parameters":specs,"camera_projection":{n:"orthographic" for n in views},
        "source_sha256":report["source_sha256"],"build_parameters":report["build_parameters"],
        "exact_reference_match":False,"remaining_visible_differences":differences}
    if not g["GEOMETRY_ONLY"]:
        for name in views:
            render(name,here/("render-"+name+".png"))
            comparisons["views"][name]=k.compare(ref/("view-"+name+".png"),
                here/("render-"+name+".png"),here/("compare-"+name+".png"),name)
            print("COMPARE",name,comparisons["views"][name]["silhouette_iou"],flush=True)
            assert comparisons["views"][name]["render_not_clipped"]
        comparisons["all_iou_gates_pass"]=all(r["passes_0_92"] for r in comparisons["views"].values())
        k.write_json(here/"compare.json",comparisons)
        if g["COMPARE_ONLY"]:
            bpy.ops.wm.save_as_mainfile(filepath=str(here/"iteration.blend"))
            k.write_json(here/"iteration-mesh-report.json",report)
            return
        floor_mat=k.material("PreviewGray","#DBDBDB","SmoothPlastic")
        floor=k.Mesh("GEN_Preview_Ground",floor_mat,preview)
        floor.add([(-2000,-2000,0),(2000,-2000,0),(2000,2000,0),(-2000,2000,0)],[(0,1,2,3)])
        floor.finish(scale=scale)
        tile=600
        sheet=np.full((2*(tile+55),3*tile,3),214,np.uint8)
        for i,name in enumerate(views):
            render(name,here/("beauty-"+name+".png"))
            k.compare(ref/("view-"+name+".png"),here/("beauty-"+name+".png"),
                      here/("compare-"+name+".png"),name,mask_path=here/("render-"+name+".png"))
            x,y=(i%3)*tile,(i//3)*(tile+55)
            k.label(sheet,"MK3 / "+name,x+18,y+18,3)
            sheet[y+55:y+55+tile,x:x+tile]=k.resize(on_gray(k.load_image(here/("beauty-"+name+".png"))),tile,tile)
        k.save_png(here/"mk3-sheet.png",sheet)
        k.save_png(here/"mk3-three-quarter.png",on_gray(k.load_image(here/"beauty-three-quarter.png")))
        animate(g,render)

    # Save/export only after all demo keyframes and temporary material copies are gone.
    scene.camera=cameras["three-quarter"]
    for o in bpy.context.selected_objects: o.select_set(False)
    for o in objects: o.select_set(True)
    bpy.context.view_layer.objects.active=objects[0]
    bpy.ops.wm.save_as_mainfile(filepath=str(here/"Shield_Generator_MK3.blend"))
    bpy.ops.export_scene.fbx(filepath=str(here/"Shield_Generator_MK3.fbx"),use_selection=True,
        object_types={"MESH"},use_mesh_modifiers=True,mesh_smooth_type="FACE",
        bake_anim=False,add_leaf_bones=False,axis_forward="-Y",axis_up="Z",
        apply_unit_scale=False,global_scale=1.0,path_mode="AUTO",use_custom_props=True)
    bpy.ops.export_scene.gltf(filepath=str(here/"Shield_Generator_MK3.glb"),export_format="GLB",
        use_selection=True,export_apply=True,export_yup=True,export_animations=False,
        export_extras=True,export_materials="EXPORT",export_normals=True)
    roundtrips={}
    for ext in ("fbx","glb"):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        if ext=="fbx": bpy.ops.import_scene.fbx(filepath=str(here/f"Shield_Generator_MK3.{ext}"),use_custom_normals=True)
        else: bpy.ops.import_scene.gltf(filepath=str(here/f"Shield_Generator_MK3.{ext}"))
        bpy.context.view_layer.update()
        imported=[o for o in bpy.context.scene.objects if o.type=="MESH"]
        r=k.object_report(imported)
        src={o["name"]:o for o in report["objects"]}; dst={o["name"]:o for o in r["objects"]}
        checks={"object_count":len(imported)==report["object_count"],"names":set(src)==set(dst),
            "triangles":r["triangles"]==report["triangles"],
            "per_object_triangles":all(src[n]["triangles"]==dst[n]["triangles"] for n in src),
            "bounds":all(np.allclose(src[n][b],dst[n][b],atol=2e-4) for n in src for b in ("bounds_min","bounds_max")),
            "origins":all(np.allclose(src[n]["origin"],dst[n]["origin"],atol=2e-4) for n in src),
            "single_material":all(len(o.data.materials)==1 for o in imported),
            "material_names":all(src[n]["materials"]==dst[n]["materials"] for n in src),
            "all_pivot_matrices":all(np.allclose(np.array(bpy.data.objects[p["name"]].matrix_world),
                                      p["rest_transform"]["matrix_world"],atol=2e-4) for p in pivots["objects"]),
            "no_actions":len(bpy.data.actions)==0}
        roundtrips[ext]={"checks":checks,"object_count":r["object_count"],"triangles":r["triangles"],"dimensions":r["dimensions"]}
        print("ROUNDTRIP",ext,json.dumps(roundtrips[ext]),flush=True)
        assert all(checks.values()),roundtrips[ext]
    report["export_roundtrips"]=roundtrips
    bpy.ops.wm.open_mainfile(filepath=str(here/"Shield_Generator_MK3.blend"))
    bpy.context.view_layer.update()
    saved=[o for o in bpy.data.collections["MK3"].objects if o.type=="MESH"]
    checks={"no_actions":len(bpy.data.actions)==0,"no_object_animation":all(o.animation_data is None for o in saved),
        "no_material_animation":all(not m.node_tree or m.node_tree.animation_data is None for m in bpy.data.materials),
        "no_modifiers":all(not o.modifiers for o in saved),
        "rest_matrices":all(np.allclose(np.array(bpy.data.objects[p["name"]].matrix_world),
                             p["rest_transform"]["matrix_world"],atol=1e-6) for p in pivots["objects"]),
        "group_pivots":all(len({tuple(np.array(bpy.data.objects[n].matrix_world).round(6).ravel()) for n in names})==1
                           for names in pivots["groups"].values())}
    assert all(checks.values()),checks
    report["saved_rest_checks"]=checks
    k.write_json(here/"mesh-report.json",report)
    k.write_json(here/"pivots.json",pivots)
    if not g["GEOMETRY_ONLY"]:
        rows="\n".join(f"| {n} | {v['silhouette_iou']:.6f} | {'PASS' if v['passes_0_92'] else 'BELOW TARGET'} |" for n,v in comparisons["views"].items())
        prows="\n".join(f"| {group} | {next(p['pivot_studs'] for p in pivots['objects'] if p['group']==group)} | {len(names)} |"
                        for group,names in pivots["groups"].items())
        diff="\n".join("- "+d for d in differences)
        (here/"README.md").write_text(f"""# MK3 Exposed Core

Measured reconstruction; **not an exact reference match and not art-approved**.
Source authority: `../../../concepts/shield-generator-2026-10-19/mk3/notes.md`
and its six reference PNGs. Master, front, agreeing sides, then top govern conflicts.

## Asset

- Bounds: {report['bounds_min']} to {report['bounds_max']} studs.
- Dimensions: {report['dimensions']} studs; {report['triangles']:,} triangles; {report['object_count']} MeshParts.
- One material per mesh, collection MK3, front -Y, up +Z, ground centre origin.
- MK1 palette `../palette.json` used verbatim; no new colours and no MK3 palette override.
- Two-segment major bevels, baked weighted normals, no textures.
- Blender, FBX and GLB verified by fresh reimport: names, per-object triangle counts,
  bounds, materials, origins and full animation pivot matrices all pass.
- No Studio work, no game code changes, no commit.

## Evidence

| View | Raw silhouette IoU | 0.92 gate |
|---|---:|---|
{rows}

`compare.json`, `compare-*.png` and `mask-*.png` retain the unmodified MK1 comparison
method (uniform bounding-box fitting only). A high silhouette score is not a
detail-accuracy claim. Reference | model | 50% overlay. No floor/shadow in masks.
Final resolution {g['RES']} px, {g['SAMPLES']} Cycles samples, denoising {'off' if g['LOW_MEMORY'] else 'on'}.
Six orthographic cameras; parameters are recorded in compare.json.

## Moving parts

| Group | Pivot XYZ studs | Single-material objects |
|---|---|---:|
{prows}

`pivots.json` includes every member, full rest matrix, local axes and motion.
Core hovers/spins about Z. Ring_1 includes frame, neon and radial bolts at one
pivot. Each clamp's tangent local X hinge opens outward; coloured pad, bolts and
marks follow the same pivot. Intake flap hinges about X. Three indicator bars
have independent brightness. `anim-check.png` records actual keyed Blender
frames 1/9/17/25; all keys are removed and the rest pose re-opened and checked.
Ring inner radius minus core circumradius: {report['clearances_studs']['core_to_ring_radial']:.3f} studs.
Ring bottom to highest clamp: {report['clearances_studs']['ring_to_clamp_vertical']:.3f} studs.
In elevation the ring's near arc necessarily occludes the crystal; physical air
clearance is distinct from projected overlap.

## Remaining visible differences

{diff}

## Rebuild

```powershell
python -B assets/models/shield-generator/mk3/run_mk3.py
# Light iteration, same mesh, 640 px / 16 samples:
python -B assets/models/shield-generator/mk3/run_mk3.py --quick --low-memory --compare-only
# Full resolution without the denoiser, matching MK1's memory-safe final path:
python -B assets/models/shield-generator/mk3/run_mk3.py --low-memory
```

Launches Blender 4.4 `--factory-startup --background --python build_mk3.py`.
All runtime/temp/config/log files stay in mk3/. A memory allocation failure
retries unchanged settings after 45 seconds. `--geometry-only` refreshes meshes
and export reports only; rendered evidence must be regenerated after geometry edits.
Sources: build_mk3.py, kit_mk3.py, mesh-report.json, pivots.json, compare.json.
""",encoding="utf8")

def animate(g,render):
    here,scene,objects,pivots,scale=[g[n] for n in ("HERE","scene","objects","pivots","MODEL_SCALE")]
    rest={o.name:(o.location.copy(),o.rotation_euler.copy(),o.scale.copy()) for o in objects}
    bars=[bpy.data.objects["GEN_Indicator_"+name+"_Neon"] for name in ("Low","Medium","Full")]
    originals={o.name:o.data.materials[0] for o in bars}
    for o in bars: o.data.materials[0]=o.data.materials[0].copy()
    frames=(1,9,17,25)
    for i,frame in enumerate(frames):
        scene.frame_set(frame)
        phase=i/3
        core=bpy.data.objects["GEN_Anim_Core_Neon"]
        core.location.z=rest[core.name][0].z+.16*scale*math.sin(phase*math.pi)
        core.rotation_euler.z=phase*math.radians(36)
        core.keyframe_insert("location",frame=frame); core.keyframe_insert("rotation_euler",frame=frame)
        for p in pivots["objects"]:
            obj=bpy.data.objects[p["name"]]
            group=p["group"]
            if group=="Ring_1":
                obj.rotation_euler.z=phase*math.radians(30)
                obj.keyframe_insert("rotation_euler",frame=frame)
            elif group.startswith("Clamp_"):
                # Local X follows the base tangent; right multiplication preserves the hinge axis.
                from mathutils import Matrix
                base=rest[obj.name][1].to_matrix()
                obj.rotation_euler=(base@Matrix.Rotation(math.radians(12)*phase,3,"X")).to_euler()
                obj.keyframe_insert("rotation_euler",frame=frame)
            elif group=="IntakeFlap":
                obj.rotation_euler.x=math.radians(g["FLAP_ANGLE"])*phase
                obj.keyframe_insert("rotation_euler",frame=frame)
        bpy.context.view_layer.update()
        for h in pivots["hose_endpoint_follow"]:
            obj=bpy.data.objects[h["name"]]
            endpoint=bpy.data.objects[h["clamp"]].matrix_world@Vector(h["upper_in_clamp_local"])
            lower=Vector(h["lower_endpoint"])
            chord=endpoint-lower
            rest_axis=rest[obj.name][1].to_matrix().col[2]
            swing=rest_axis.rotation_difference(chord.normalized())
            obj.rotation_euler=(swing.to_matrix()@rest[obj.name][1].to_matrix()).to_euler()
            obj.scale.z=chord.length/h["rest_chord_length"]
            obj.keyframe_insert("rotation_euler",frame=frame)
            obj.keyframe_insert("scale",frame=frame)
        for j,obj in enumerate(bars):
            bs=next(n for n in obj.data.materials[0].node_tree.nodes if n.type=="BSDF_PRINCIPLED")
            bs.inputs["Emission Strength"].default_value=1.2 if i>j else 0
            bs.inputs["Emission Strength"].keyframe_insert("default_value",frame=frame)
            bs.inputs["Base Color"].default_value=originals[obj.name].diffuse_color if i>j else (.005,.025,.025,1)
            bs.inputs["Base Color"].keyframe_insert("default_value",frame=frame)
    scene.frame_start=1; scene.frame_end=25
    strip=np.full((565,2000,3),216,np.uint8)
    evidence=[]
    for i,frame in enumerate(frames):
        scene.frame_set(frame); bpy.context.view_layer.update()
        render("three-quarter",here/f"anim-frame-{frame:02d}.png")
        k.label(strip,"FRAME "+str(frame),i*500+12,18,3)
        strip[55:555,i*500:(i+1)*500]=k.resize(on_gray(k.load_image(here/f"anim-frame-{frame:02d}.png")),500,500)
        hose_errors=[]
        for h in pivots["hose_endpoint_follow"]:
            obj=bpy.data.objects[h["name"]]
            expected=bpy.data.objects[h["clamp"]].matrix_world@Vector(h["upper_in_clamp_local"])
            actual=obj.matrix_world@Vector((0,0,h["rest_chord_length"]))
            error=(actual-expected).length
            assert error<1e-5,error
            hose_errors.append({"hose":obj.name,"upper_endpoint_error_studs":error,
                                "lower_endpoint_error_studs":(obj.matrix_world.translation-Vector(h["lower_endpoint"])).length})
        def vertices(names):
            return np.array([bpy.data.objects[n].matrix_world@v.co for n in names for v in bpy.data.objects[n].data.vertices])
        ring_points=vertices(pivots["groups"]["Ring_1"])
        core_points=vertices(pivots["groups"]["Core"])
        clamp_points=vertices([n for group,names in pivots["groups"].items() if group.startswith("Clamp_") for n in names])
        flap_points=vertices(pivots["groups"]["IntakeFlap"])
        plinth_points=vertices(["GEN_Plinth_Charcoal"])
        gaps={"ring_core_radial":float(np.hypot(ring_points[:,0],ring_points[:,1]).min()-np.hypot(core_points[:,0],core_points[:,1]).max()),
              "ring_clamps_vertical":float(ring_points[:,2].min()-clamp_points[:,2].max()),
              "flap_above_plinth_max_z":float(flap_points[:,2].min()-plinth_points[:,2].max())}
        assert min(gaps.values())>0,gaps
        evidence.append({"frame":frame,"sampled_clearances_studs":gaps,"hose_endpoint_errors":hose_errors,"all_moving_matrices":{p["name"]:[list(r) for r in bpy.data.objects[p["name"]].matrix_world]
                          for p in pivots["objects"]},
                         "bar_emission":[next(n for n in o.data.materials[0].node_tree.nodes if n.type=="BSDF_PRINCIPLED").inputs["Emission Strength"].default_value for o in bars]})
    k.save_png(here/"anim-check.png",strip)
    for o in objects:
        o.animation_data_clear()
        o.location,o.rotation_euler,o.scale=rest[o.name]
    for o in bars:
        temp=o.data.materials[0]; temp.node_tree.animation_data_clear()
        o.data.materials[0]=originals[o.name]; bpy.data.materials.remove(temp)
    for action in list(bpy.data.actions): bpy.data.actions.remove(action)
    scene.frame_set(1); scene.frame_end=250
    bpy.context.view_layer.update()
    pivots["rendered_animation_demo"]=evidence
