"""Measured MK3 Exposed Core reconstruction; Blender 4.4, headless only."""
MODEL_SCALE = 1.0  # One Blender unit = one stud; uniformly scales the complete asset.

import sys
sys.dont_write_bytecode = True
import math
import json
import hashlib
from pathlib import Path
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import gen_kit as k
import kit_mk3 as local

REF = HERE.parents[2] / "concepts" / "shield-generator-2026-10-19" / "mk3"
QUICK = "--quick" in sys.argv
LOW_MEMORY = "--low-memory" in sys.argv
COMPARE_ONLY = "--compare-only" in sys.argv
GEOMETRY_ONLY = "--geometry-only" in sys.argv
RES = 640 if QUICK else 1000
SAMPLES = 16 if QUICK else (128 if LOW_MEMORY else 48)
IDENT = ((1, 0, 0), (0, 1, 0), (0, 0, 1))
FRONT = ((1, 0, 0), (0, 0, 1), (0, -1, 0))
WIDTH, DEPTH, HEIGHT = 12.367, 11.213, 11.03
RING_Z, RING_OUTER, RING_INNER = 7.66, 3.02, 2.67
CORE_RADIUS, CORE_BOTTOM, CORE_SHOULDER, CORE_LOWER = 1.60, 4.14, 9.30, 5.60
CORE_Y_SCALE = 1.10  # Side crystal width 3.04 studs; front width 3.20. Top is inconsistent.
FLAP_ANGLE = 22

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = "NONE"
scene.unit_settings.scale_length = 1
scene["AxisConvention"] = "Right +X; front -Y; up +Z. One Blender unit = one stud."
scene["MODEL_SCALE"] = MODEL_SCALE
asset = k.make_collection("MK3")
preview = k.make_collection("MK3_Preview")
palette = json.loads((HERE.parent / "palette.json").read_text(encoding="utf8"))
materials = {}
for name, record in palette["materials"].items():
    materials[name] = k.material(name, record["srgb_hex"], record["RobloxMaterial"],
                                 .12 if record["RobloxMaterial"] == "Neon" else 0)
    if name == "Cyan":
        bs = next(n for n in materials[name].node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        bs.inputs["Coat Weight"].default_value = .65
        bs.inputs["Coat Roughness"].default_value = .10
        bs.inputs["Emission Strength"].default_value = .35

meshes, motions = {}, {}
def part(name, color, pivot=None, basis=IDENT, motion="", group=None):
    name = "GEN_" + name
    mesh = k.Mesh(name, materials[color], asset)
    meshes[name] = mesh
    if pivot is not None:
        motions[name] = (pivot, basis, motion, group)
    return mesh

def rect(w, h, c=.06):
    return k.chamfer_outline(-w/2, w/2, -h/2, h/2, c)

def point(origin, basis, x=0, y=0, z=0):
    return Vector(origin) + Vector(basis[0])*x + Vector(basis[1])*y + Vector(basis[2])*z

def bolt(mesh, center, axis=(0, 0, 1), radius=.09, length=.065):
    mesh.cylinder(center, radius, length, axis=axis, sides=6,
                  bevel=min(.018, length/4), bevel_back=False)

# MK1's stepped plinth and sloping foot nests, widened for the MK3 references.
plinth = part("Plinth_Charcoal", "Charcoal")
plinth.chamfered_prism([(0, 5.83, -5.22, 5.22, 2.25),
    (.70, 5.83, -5.22, 5.22, 2.25), (.82, 5.77, -5.16, 5.16, 2.20),
    (.88, 5.68, -5.07, 5.07, 2.15)])
feet = part("Feet_Charcoal", "Charcoal")
anchors = part("FootBolts_Yellow", "Yellow")
washers = part("FastenerSeats_Charcoal", "Charcoal")
for sx in (-1, 1):
    for sy in (-1, 1):
        x, y = sx*(WIDTH/2-.92631), sy*(DEPTH/2-.92631)
        def footxy(dx,dy):
            return (x+(sy*dx+sx*dy)*.7071067812,y+(-sx*dx+sy*dy)*.7071067812)
        rows = []
        for z, w, d, c in ((0,.72,.78,.19),(.50,.66,.69,.18)):
            rows.append([(*footxy(xx,yy),z) for xx,yy in k.chamfer_outline(-w,w,-d,d,c)])
        rows.append([(*footxy(dx,dy),.69+.34*(.61-dy)/1.22-.08)
                     for dx,dy in k.chamfer_outline(-.65,.65,-.68,.68,.18)])
        feet.loft(rows)
        pocket = []
        for w,d,c,dz in ((.65,.68,.18,-.08),(.63,.65,.17,0),(.59,.61,.15,.035),
                         (.45,.46,.12,.035),(.43,.44,.11,-.08)):
            pocket.append([(*footxy(dx,dy),.69+.34*(.61-dy)/1.22+dz)
                           for dx,dy in k.chamfer_outline(-w,w,-d,d,c)])
        feet.loft(pocket+[pocket[0]],cap=False)
        feet.box((*footxy(0,-.65),.57),(.90,.80,.55),.04,
                 ((sy*.70710678,-sx*.70710678,0),(sx*.70710678,sy*.70710678,0),(0,0,1)))
        washers.cylinder((x,y,.81),.245,.06,sides=12)
        anchors.cylinder((x,y,.93),.222,.20,sides=6,bevel=.025)

# Broad eight-sided tapered service body; repeated panel segmentation is geometry.
body = part("Body_Sage", "Sage")
body.chamfered_prism([(.84,5.70,-5.08,5.08,2.10),
                      (3.43,5.18,-4.56,4.56,2.50)])
body.bevel_edges(.22, 2)
gaps = part("PanelGaps_Charcoal", "Charcoal")
panels = part("ServicePanels_Sage", "Sage")
slots = part("VentSlots_Recess", "Recess")
panel_bolts = part("PanelBolts_Metal", "PanelFasteners")
rim_bolts = part("RimBolts_Metal", "Bolts")
sand = part("Rim_Sand", "Sand")
deck = part("Deck_Charcoal", "Charcoal")
deck.chamfered_prism([(3.40,4.73,-4.11,4.11,2.10),
                      (3.83,4.73,-4.11,4.11,2.10)])

# Eight mitred rim sectors, front/rear sectors each split into three plates.
outer = k.chamfer_outline(-5.18,5.18,-4.56,4.56,2.55)
inner = k.chamfer_outline(-4.54,4.54,-3.92,3.92,2.20)
for i in range(8):
    j = (i+1)%8
    divisions = (0,.20,.80,1) if i in (0,4) else (0,1)
    for t0,t1 in zip(divisions,divisions[1:]):
        ao,bo = Vector(outer[i]).lerp(Vector(outer[j]),t0),Vector(outer[i]).lerp(Vector(outer[j]),t1)
        ai,bi = Vector(inner[i]).lerp(Vector(inner[j]),t0),Vector(inner[i]).lerp(Vector(inner[j]),t1)
        direction = (bo-ao).normalized()
        ao += direction*.012; ai += direction*.012
        bo -= direction*.012; bi -= direction*.012
        p = k.Mesh("rim_panel",materials["Sand"],asset)
        outline = [ao,bo,bi,ai]
        p.loft([[(v.x*1.016,v.y*1.018,3.43) for v in outline],
                [(v.x,v.y,3.94) for v in outline]])
        p.bevel_edges(.065,2)
        sand.add(p.v,p.f)
    # Small silver hex heads on the horizontal rim, as in the master.
    if i in (1,3,5,7):
        for t in (.26,.74):
            p = Vector(outer[i]).lerp(Vector(outer[j]),t)*.94
            bolt(rim_bolts,(*p,3.985),radius=.115,length=.065)

# Reference front chamfer vents; remaining three broad side/rear panels are plain.
for sx in (-1,1):
    normal = Vector((sx*.67,-.67,.37)).normalized()
    u = Vector((.70710678,sx*.70710678,0))
    v = normal.cross(u).normalized()
    basis = (u,v,normal)
    center = (sx*4.25,-3.45,2.69)
    local.panel(gaps,rect(1.42,1.60,.08),center,basis,.035,.009)
    local.panel(panels,rect(1.36,1.54,.07),point(center,basis,z=.034),basis,.045,.018)
    for z in (-.40,0,.40):
        local.panel(slots,rect(.97,.16,.025),point(center,basis,y=z,z=.081),basis,.014,.003)
    for x in (-.55,.55):
        for z in (-.63,.63):
            bolt(panel_bolts,point(center,basis,x,z,.10),normal,.072,.05)

def side_surface(z):
    return 5.70-(z-.84)*.52/2.59
def front_surface(z):
    return -5.08+(z-.84)*.52/2.59
tilt = .52/2.59
front_normal = Vector((0,-1,tilt)).normalized()
front_vertical = Vector((0,tilt,1)).normalized()
F = ((1,0,0),front_vertical,front_normal)
for x in (-2.65,2.65):
    gaps.hose([(x,front_surface(z)-.015,z) for z in (.88,3.37)],.012,4)
for sx in (-1,1):
    n=Vector((sx,0,tilt)).normalized()
    basis=((0,sx,0),Vector((-sx*tilt,0,1)).normalized(),n)
    for y in (-1.80,1.80):
        gaps.hose([(sx*(side_surface(z)+.014),y,z) for z in (.88,3.38)],.012,4)
        for z in (1.99,3.10):
            bolt(panel_bolts,(sx*(side_surface(z)+.045),y,z),n,.095,.065)
for x in (-2.55,2.55):
    gaps.hose([(x,-front_surface(z)+.015,z) for z in (.88,3.38)],.012,4)
    for z in (1.10,3.16):
        bolt(panel_bolts,(x,-front_surface(z)+.045,z),(0,1,tilt),.095,.065)

# Crystal socket is fixed; it is separate from the one floating waist ring.
seat = part("CoreSeat_Charcoal", "Charcoal")
seat.ring((0,0,3.94),[(1.00,0),(2.65,0),(2.85,.06),(2.85,.20),
    (2.65,.28),(1.25,.28),(1.00,.16)],IDENT,8)

# One six-sided double-pointed crystal; flat prism faces and six triangular tips.
corepivot=(0,0,(HEIGHT+CORE_BOTTOM)/2)
core=part("Anim_Core_Neon","Cyan",corepivot,IDENT,
          "hover bob +Z 0 to 0.16 studs; slow spin about local Z", "Core")
lower=[(CORE_RADIUS*math.cos(i*math.tau/6),CORE_RADIUS*CORE_Y_SCALE*math.sin(i*math.tau/6),CORE_LOWER) for i in range(6)]
upper=[(x,y,CORE_SHOULDER) for x,y,z in lower]
core.add([(0,0,CORE_BOTTOM),*lower,*upper,(0,0,HEIGHT)],
    [(0,1+(i+1)%6,1+i) for i in range(6)]+
    [(1+i,1+(i+1)%6,7+(i+1)%6,7+i) for i in range(6)]+
    [(7+i,7+(i+1)%6,13) for i in range(6)])
core.bevel_edges(.012,1)
core_min=min(v[2] for v in core.v); core_max=max(v[2] for v in core.v)
core.v=[(x,y,CORE_BOTTOM+(z-core_min)*(HEIGHT-CORE_BOTTOM)/(core_max-core_min)) for x,y,z in core.v]

ringpivot=(0,0,RING_Z)
ring=part("Anim_Ring_1_Charcoal","Charcoal",ringpivot,IDENT,"spin about local Z", "Ring_1")
ring_neon=part("Anim_Ring_1_Neon","Cyan",ringpivot,IDENT,"follow Ring_1; pulse brightness", "Ring_1")
ring_metal=part("Anim_Ring_1_Metal","Bolts",ringpivot,IDENT,"follow Ring_1", "Ring_1")
ring.ring(ringpivot,[(RING_INNER,-.31),(RING_OUTER-.04,-.31),(RING_OUTER,-.27),
    (RING_OUTER,-.13),(RING_OUTER-.035,-.10),(RING_INNER+.015,-.10)],IDENT,48)
ring.ring(ringpivot,[(RING_INNER,.10),(RING_INNER+.09,.10),
    (RING_INNER+.09,.31),(RING_INNER,.31)],IDENT,48)
ring.ring(ringpivot,[(RING_OUTER-.09,.10),(RING_OUTER-.035,.10),(RING_OUTER,.13),
    (RING_OUTER,.27),(RING_OUTER-.04,.31),(RING_OUTER-.09,.31)],IDENT,48)
ring_neon.ring(ringpivot,[(RING_INNER+.018,-.105),(RING_OUTER-.035,-.105),
    (RING_OUTER-.035,.105),(RING_OUTER-.09,.105),(RING_OUTER-.09,.305),
    (RING_INNER+.09,.305),(RING_INNER+.09,.105),(RING_INNER+.018,.105)],IDENT,48)
for i in range(4):
    a=i*math.pi/2
    u=(math.cos(a),math.sin(a),0)
    tangent=(-math.sin(a),math.cos(a),0)
    basis=(tangent,(0,0,1),u)
    center=(u[0]*(RING_OUTER-.10),u[1]*(RING_OUTER-.10),RING_Z)
    ring.box(center,(.70,.80,.44),.08,basis,2)
    bolt(ring_metal,(u[0]*(RING_OUTER+.17),u[1]*(RING_OUTER+.17),RING_Z),u,.235,.12)

# Four identical radial cradle arms. Each colour shares its group's base hinge.
clamp_pivots=[]
for index,(sx,sy) in enumerate(((-1,-1),(1,-1),(1,1),(-1,1)),1):
    radial=Vector((sx,sy,0)).normalized()
    tangent=Vector((-radial.y,radial.x,0))
    basis=(tangent,-radial,Vector((0,0,1)))
    base=Vector((sx*2.43,sy*2.28,4.01))
    clamp_pivots.append(tuple(base))
    def cp(t,r,z): return base+tangent*t+radial*r+Vector((0,0,z))
    arm=part(f"Anim_Clamp_{index}_Charcoal","Charcoal",base,basis,
             "hinge 0 to +12 degrees about local X, opening radially outward",f"Clamp_{index}")
    pad=part(f"Anim_Clamp_{index}_Yellow","Yellow",base,basis,"follow clamp base hinge",f"Clamp_{index}")
    metal=part(f"Anim_Clamp_{index}_Metal","Bolts",base,basis,"follow clamp base hinge",f"Clamp_{index}")
    marks=part(f"Anim_Clamp_{index}_PanelFasteners","PanelFasteners",base,basis,"follow clamp base hinge",f"Clamp_{index}")
    # A bent, broad beam with outer face taper; no separate duplicated yellow pads.
    cross=[(-.98,0),(.58,0),(.52,.55),(-.30,1.95),(-1.15,1.95),(-1.10,1.45)]
    arm.loft([[cp(t,r,z) for r,z in cross] for t in (-.60,.60)])
    arm.bevel_edges(.11,2)
    arm.box(cp(0,-.10,-.04),(1.55,1.85,.22),.08,(tangent,radial,(0,0,1)),2)
    hook=[(-1.32,1.35),(-1.05,1.30),(-.78,1.96),(-.24,1.96),(-.19,2.19),(-1.03,2.19)]
    pad.loft([[cp(t,r,z) for r,z in hook] for t in (-.67,.67)])
    pad.bevel_edges(.07,2)
    # One upper radial-side pivot plus one lower foot bolt on each arm.
    bolt(metal,cp(.645*sx*sy,-.49,1.40),tangent*(sx*sy),.17,.12)
    bolt(metal,cp(0,.61,.22),radial,.18,.12)
    outer_normal=(radial*.87+Vector((0,0,.49))).normalized()
    slope=(Vector((0,0,.87))-radial*.49).normalized()
    for z in (.85,1.43):
        r=.52-(z-.55)*.82/1.40
        marks.box(cp(0,r+.012,z),(.33,.075,.015),.012,
                  (tangent,slope,outer_normal))

# Two curved hoses feed the REAR clamp pair, with exactly two collars each.
sockets=part("HoseSockets_Charcoal","Charcoal")
collars=part("HoseCollars_Metal","Collars")
HOSE_FOLLOW=[]
for sx in (-1,1):
    p0=(sx*4.25,1.10,4.06); p1=(sx*4.25,1.10,4.94)
    p2=(sx*3.45,1.40,5.38); p3=(sx*2.78,1.64,5.51)
    path=k.cubic_bezier(p0,p1,p2,p3,14)
    chord=(Vector(p3)-Vector(p0)).normalized()
    u=Vector((0,0,1)).cross(chord).normalized()
    basis=(u,chord.cross(u),chord)
    hose_index=1 if sx<0 else 2
    clamp_index=4 if sx<0 else 3
    hoses=part(f"Anim_Hose_{hose_index}_Charcoal","Charcoal",p0,basis,
        "keep lower endpoint fixed; orient local Z to moving upper endpoint and scale local Z by chord length ratio",
        f"Hose_{hose_index}")
    hoses.hose(path,.29,12)
    sockets.cylinder((sx*4.25,1.10,3.99),.48,.23,sides=8,bevel=.04)
    collars.cylinder((sx*4.25,1.10,4.16),.35,.21,sides=12,bevel=.025)
    axis=(Vector(p3)-Vector(p2)).normalized()
    clamp_name=f"GEN_Anim_Clamp_{clamp_index}_Charcoal"
    upper=meshes[clamp_name]
    upper.cylinder(Vector(p3)-axis*.06,.32,.35,axis,sides=10,bevel=.025)
    pivot,basis,_,group=motions[clamp_name]
    uppercollar=part(f"Anim_Clamp_{clamp_index}_Collars","Collars",pivot,basis,
                    "follow rear clamp hinge; upper flexible-hose coupling",group)
    uppercollar.cylinder(Vector(p3)-axis*.35,.34,.23,axis,sides=12,bevel=.025)
    HOSE_FOLLOW.append({"name":hoses.name,"clamp":clamp_name,
        "lower_endpoint":p0,"upper_endpoint":p3,"rest_chord_length":(Vector(p3)-Vector(p0)).length})

# MK1 intake architecture: projecting sand awning/jambs, two guards, hinged tray.
intake_x=-.80
intake=part("IntakeHood_Sand","Sand")
intake.loft([[(intake_x+x,y,2.88) for x,y in ((-1.63,-5.40),(1.63,-5.40),(1.63,-4.50),(-1.63,-4.50))],
             [(intake_x+x,y,z) for x,y,z in ((-1.58,-5.40,3.08),(1.58,-5.40,3.08),
                                           (1.48,-4.50,3.45),(-1.48,-4.50,3.45))]])
intake.bevel_edges(.12,2)
for sx in (-1,1):
    intake.box((intake_x+sx*1.52,-4.99,2.20),(.13,.73,1.37),.025)
opening=part("Intake_Recess","Recess")
opening.box((intake_x,-4.955,2.20),(2.91,.06,1.37),.015)
guards=part("Guards_Yellow","Yellow")
for sx in (-1,1):
    guards.box((intake_x+sx*1.87,-5.12,1.91),(.49,.62,2.03),.12,segments=2)
    bolt(panel_bolts,(intake_x+sx*1.87,-5.462,2.55),(0,-1,0),.098,.07)
flappivot=(intake_x,-4.50,1.47)
flap=part("Anim_IntakeFlap_Charcoal","Charcoal",flappivot,IDENT,
          f"hinge local X 0 to +{FLAP_ANGLE} degrees; positive lowers front lip","IntakeFlap")
flap.box((intake_x,-5.02,1.47),(3.01,1.04,.17),.055,segments=2)

indicator=part("IndicatorPanel_Charcoal","Charcoal")
icenter=(1.98,front_surface(2.28)-.035,2.28)
local.panel(indicator,rect(.85,1.47,.05),icenter,F,.08,.02)
for x in (-.30,.30):
    for z in (-.60,.60):
        bolt(panel_bolts,point(icenter,F,x,z,.108),front_normal,.048,.035)
for name,z in (("Low",-.31),("Medium",0),("Full",.31)):
    center=point(icenter,F,y=z,z=.11)
    p=part(f"Indicator_{name}_Neon","Cyan",center,F,"brightness enable bottom to top with power level",f"Indicator_{name}")
    p.box(center,(.43,.13,.035),.012,F)

# Finish single-material meshes with proper local origins. No parent scale tricks.
objects=[]
for name, mesh in meshes.items():
    pivot,basis,_,_=motions.get(name,((0,0,0),IDENT,"",None))
    obj=mesh.finish(pivot,basis,MODEL_SCALE)
    objects.append(obj)
    bpy.context.view_layer.objects.active=obj
    for poly in obj.data.polygons:
        poly.use_smooth = name != "GEN_Anim_Core_Neon"
    is_hose=name.startswith("GEN_Anim_Hose_")
    obj.data.set_sharp_from_angle(angle=math.radians(65 if is_hose else 15))
    if not is_hose and name!="GEN_Anim_Core_Neon":
        normal=obj.modifiers.new("Area weighted panel normals","WEIGHTED_NORMAL")
        normal.keep_sharp=True; normal.weight=50
        bpy.ops.object.modifier_apply(modifier=normal.name)
    mod=obj.modifiers.new("Export triangles","TRIANGULATE")
    mod.keep_custom_normals=True
    bpy.ops.object.modifier_apply(modifier=mod.name)
bpy.context.view_layer.update()

# Paint is clipped to the already beveled shell, exactly as in MK1.
paint=k.Mesh("GEN_Stripe_Orange",materials["Orange"],asset)
shell=bpy.data.objects["GEN_Body_Sage"]
for face in shell.data.polygons:
    poly=[shell.matrix_world@shell.data.vertices[i].co for i in face.vertices]
    poly=local.clip_plane(local.clip_plane(poly,1.42*MODEL_SCALE,2,True),1.83*MODEL_SCALE,2,False)
    pieces=[poly] if face.normal.y>-.8 else [
        local.clip_plane(poly,(intake_x-1.96)*MODEL_SCALE,0,False),
        local.clip_plane(poly,(intake_x+1.96)*MODEL_SCALE,0,True)]
    for piece in pieces:
        if len(piece)>=3:
            paint.add([v+face.normal*.008*MODEL_SCALE for v in piece],
                      [(0,i,i+1) for i in range(1,len(piece)-1)])
objects.append(paint.finish())
bpy.context.view_layer.update()
report=k.object_report(objects)
report.update({
    "axis_convention":scene["AxisConvention"],"MODEL_SCALE":MODEL_SCALE,
    "palette_source":"../palette.json","new_colors":[],
    "source_sha256":{str(p.relative_to(HERE) if p.parent==HERE else Path("..")/p.name):hashlib.sha256(p.read_bytes()).hexdigest()
                     for p in (Path(__file__),HERE/"kit_mk3.py",HERE/"run_mk3.py",HERE.parent/"gen_kit.py",HERE.parent/"palette.json")},
    "build_parameters":{"resolution":RES,"samples":SAMPLES,"denoising":not LOW_MEMORY,"threads":4},
    "part_counts":{"crystal":1,"floating_ring":1,"ring_connector_blocks":4,"ring_radial_bolts":4,
        "clamp_arms":4,"yellow_hooks":4,"clamp_bolts":8,"hoses":2,"hose_collars":4,
        "lower_hose_sockets":2,"intake":1,"intake_guards":2,"guard_bolts":2,
        "indicator_bars":3,"indicator_fasteners":4,"vent_plates":2,"vent_slots":6,
        "vent_fasteners":8,"feet":4,"foot_anchors":4,"auxiliary_pylons":0},
    "clearances_studs":{"core_to_ring_radial":(RING_INNER-max(math.hypot(x,y) for x,y,z in core.v))*MODEL_SCALE,
        "ring_to_clamp_vertical":(RING_Z-.40-(4.01+2.19))*MODEL_SCALE},
    "construction":{"large_bevel_segments":2,"body_bevel":.22,"hood_guard_bevel":.12,
        "arm_bevel":.11,"hose_diameter":.58,"static_geometry_merged_by_material":True}
})
print("MESH",json.dumps({n:report[n] for n in ("object_count","triangles","dimensions")}),flush=True)
assert report["triangles"]<=12000,report["triangles"]
assert report["bounds_min"][2]>=-1e-6
assert abs(report["dimensions"][2]-HEIGHT*MODEL_SCALE)<1e-5
assert all(len(o.data.materials)==1 for o in objects)
assert all(p["zero_area_triangles"]==0 for p in report["objects"])
pivots={"axis_convention":scene["AxisConvention"],
    "rest_pose":"All keyframes removed before saving and exporting. Blender local-to-world transforms.",
    "objects":[],"groups":{},
    "Roblox_import_note":"FBX and GLB preserve origins and axes on Blender reimport; pivots.json is authoritative. No Studio import performed."}
for name,(pivot,basis,motion,group) in motions.items():
    record=k.pivot_record(bpy.data.objects[name],motion)
    record["group"]=group
    pivots["objects"].append(record)
    pivots["groups"].setdefault(group,[]).append(name)
for record in HOSE_FOLLOW:
    clamp=bpy.data.objects[record["clamp"]]
    record["upper_in_clamp_local"]=list(clamp.matrix_world.inverted()@(Vector(record["upper_endpoint"])*MODEL_SCALE))
    record["lower_endpoint"]=[v*MODEL_SCALE for v in record["lower_endpoint"]]
    record["upper_endpoint"]=[v*MODEL_SCALE for v in record["upper_endpoint"]]
    record["rest_chord_length"]*=MODEL_SCALE
pivots["hose_endpoint_follow"]=HOSE_FOLLOW

local.finish_delivery(globals())
