"""Deterministic MK4 reconstruction, Blender 4.4 background only."""
MODEL_SCALE = 1.0  # One authored unit = one stud. Uniformly scales everything.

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
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE))
import gen_kit as k
from kit_mk4 import IDENT, FRONT, panel, point, truncated_icosahedron, on_gray, clip_plane, reference_mask_mk4

REF = HERE.parents[2] / "concepts/shield-generator-2026-10-19/mk4"
QUICK = "--quick" in sys.argv
LOW_MEMORY = "--low-memory" in sys.argv
COMPARE_ONLY = "--compare-only" in sys.argv
GEOMETRY_ONLY = "--geometry-only" in sys.argv
FOCUS = "--focus" in sys.argv
DRAFT = "--draft" in sys.argv and COMPARE_ONLY
RES = 480 if QUICK else 1000
SAMPLES = 8 if QUICK else (128 if LOW_MEMORY else 48)
VIEWS = ("front", "three-quarter") if FOCUS else ("front", "back", "left", "right", "top", "three-quarter")
HEIGHT = 12.150
CORE = Vector((.40, -.22, 8.75))
CORE_RADIUS = 2.70
FORK_OPEN_DEGREES = 10
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version = 0
scene = bpy.context.scene
scene.unit_settings.system = "NONE"
scene.unit_settings.scale_length = 1
scene["AxisConvention"] = "Right +X; front -Y; up +Z. One Blender unit = one stud."
scene["MODEL_SCALE"] = MODEL_SCALE
asset = k.make_collection("MK4")
preview = k.make_collection("MK4_Preview")
palette = json.loads((HERE.parent/"palette.json").read_text())
materials = {}
for name, record in palette["materials"].items():
    materials[name] = k.material(name, record["srgb_hex"], record["RobloxMaterial"],
                                 .30 if name == "Cyan" else 0)

meshes, motions, groups = {}, {}, {}


def part(name, color):
    full = "GEN_"+name
    mesh = k.Mesh(full, materials[color], asset)
    meshes[full] = mesh
    return mesh


def animated(mesh, pivot, basis, motion, group=None):
    motions[mesh.name] = (pivot, basis, motion)
    if group:
        groups[mesh.name] = group
    return mesh


def rect(w, h, c=.06):
    return k.chamfer_outline(-w/2, w/2, -h/2, h/2, c)


def bolt(mesh, center, axis=(0,-1,0), r=.085, depth=.065, sides=6):
    mesh.cylinder(center, r, depth, axis, sides, .012, bevel_back=False)


plinth = part("Plinth_Charcoal", "Charcoal")
plinth.chamfered_prism([(0,5.18,-2.65,2.65,.86),(.57,5.18,-2.65,2.65,.86),
                       (.66,5.12,-2.59,2.59,.82),(.72,5.04,-2.51,2.51,.78)])
feet = part("Feet_Charcoal", "Charcoal")
anchors = part("FootBolts_Yellow", "Yellow")
seats = part("FastenerSeats_Charcoal", "Charcoal")
for x in (-4.984,4.984):
    for y in (-2.23,2.23):
        feet.loft([[(xx,yy,z) for xx,yy in k.chamfer_outline(x-w,x+w,y-d,y+d,c)]
                   for z,w,d,c in ((0,.61,.61,.18),(.43,.55,.54,.16),(.56,.47,.46,.13))])
        sign = math.copysign(1,y)
        pocket = []
        for w,d,c,dz in ((.54,.53,.16,-.06),(.52,.51,.15,0),(.49,.48,.14,.025),
                         (.37,.35,.10,.025),(.35,.33,.09,-.06)):
            pocket.append([(x+dx,y+sign*dy,.56+.20*(.48-dy)/.96+dz)
                           for dx,dy in k.chamfer_outline(-w,w,-d,d,c)])
        feet.loft(pocket+[pocket[0]],cap=False)
        seats.cylinder((x,y,.58),.205,.055,sides=12)
        anchors.cylinder((x,y,.68),.18,.16,sides=6,bevel=.025)

body = part("Body_Sage","Sage")
body.chamfered_prism([(.70,5.00,-2.46,2.46,1.15),(2.99,4.37,-1.92,1.92,1.08),
                     (3.18,4.25,-1.80,1.80,1.02)])
body.bevel_edges(.10,2)
shoulder = part("Shoulders_Sage","Sage")
for sign in (-1,1):
    shoulder.loft([[(sign*3.01+x,y,z) for x,y in k.chamfer_outline(-w,w,-d,d,.14)]
                   for z,w,d in ((3.15,.84,.69),(3.42,.76,.61))])
panelgaps = part("PanelGaps_Charcoal","Charcoal")
service = part("ServicePanels_Sage","Sage")
slots = part("VentSlots_Recess","Recess")
fasteners = part("PanelBolts_Metal","PanelFasteners")

# Two physical vents on the clipped front corners. Never duplicate onto back.
vent_records = []
for sign,count in ((-1,3),(1,4)):
    n = Vector((sign*.669,-.669,.323)).normalized()
    u = Vector((.707,sign*.707,0))
    v = n.cross(u).normalized()
    basis = (u,v,n)
    origin = Vector((sign*4.05,-1.6115,2.05))
    panel(panelgaps,rect(1.72,1.55),origin,basis,.025,.008)
    panel(service,rect(1.66,1.49),point(origin,basis,z=.022),basis,.065,.018)
    for j in range(count):
        y=(j-(count-1)/2)*.245
        panel(slots,rect(1.12,.14,.045),point(origin,basis,y=y,z=.090),basis,.012,.003)
    for x in (-.67,.67):
        for y in (-.57,.57):
            bolt(fasteners,point(origin,basis,x,y,.105),n,.068,.045)
    vent_records.append({"side":"left" if sign<0 else "right","slots":count,"screws":4})

# Front and rear panel joints, physically following the tapered skin.
def shell_y(z):
    return 2.46-(z-.70)*(.54/2.29)
for sign in (-1,1):
    for x in (-2.03,2.03):
        panelgaps.hose([(x,sign*(shell_y(z)+.010),z) for z in (.76,2.65,2.96)],.012,4)
front_deck_basis=((1,0,0),(0,.229,.973),(0,-.973,.229))
deck_origin=(0,-shell_y(2.91)-.012,2.91)
panel(panelgaps,rect(4.16,.46,.045),deck_origin,front_deck_basis,.024,.006)
panel(service,rect(4.10,.40,.035),point(deck_origin,front_deck_basis,z=.022),
      front_deck_basis,.045,.018)
for x in (-2.03,2.03):
    panelgaps.hose([(x,-2.66,z) for z in (.02,.56)],.011,4)
rear_basis=((-1,0,0),(0,-.229,.973),(0,.973,.229))
rear_origin=(0,shell_y(1.95)+.012,1.95)
panel(service,rect(4.13,1.89,.07),rear_origin,rear_basis,.035,.008)
for x in (-1.85,1.85):
    for y in (-.72,.72):
        bolt(fasteners,point(rear_origin,rear_basis,x,y,.06),rear_basis[2],.095,.07)
for sign in (-1,1):
    bolt(fasteners,(sign*2.93,-shell_y(2.67)-.035,2.67),(0,-.973,.229),.067)

# Central pedestal, tapered mast, socket and sand collar.
mast = part("Mast_Charcoal","Charcoal")
mast.chamfered_prism([(3.18,1.23,-.85,.85,.32),(4.02,1.03,-.65,.65,.27)])
mast.chamfered_prism([(3.94,.76,-.60,.60,.16),(5.49,.46,-.40,.40,.12)])
mast.bevel_edges(.05,2)
socket = part("CoreSocket_Charcoal","Charcoal")
socket.cylinder((0,0,5.69),.29,.40,sides=12,bevel=.03)
socket.cylinder((0,0,5.94),.36,.25,sides=10,bevel=.03)
collar = part("MastCollar_Sand","Sand")
collar.cylinder((0,0,5.52),.49,.17,sides=10,bevel=.025)
mastplate = part("MastArmor_Sand","Sand")
panel(mastplate,[(-.48,-.46),(.48,-.46),(.37,.46),(-.37,.46)],(0,-.86,3.64),FRONT,.11,.03)
armorbolts = part("MastArmorBolts_Metal","PanelFasteners")
for z in (3.36,3.94):
    bolt(armorbolts,(0,-.995,z),r=.095)
shoulderbolts=part("MastShoulderBolts_Metal","Bolts")
for sign in (-1,1):
    bolt(shoulderbolts,(sign*.49,-.29,5.27),(sign,0,0),.105,.08)
stripbasis=((1,0,0),(0,.128,.992),(0,-.992,.128))
stripcenter=(0,-.505,4.72)
panel(slots,rect(.27,1.11,.035),stripcenter,stripbasis,.025,.008)
strip=animated(part("Anim_MastStrip_Neon","Cyan"),point(stripcenter,stripbasis,z=.0405),
               stripbasis,"pulse brightness", "MastStrip")
panel(strip,rect(.12,.94,.025),point(stripcenter,stripbasis,z=.028),stripbasis,.025,.008)

# Bent fork profiles, front reinforcement plates and inward-facing light rails.
fork_inventory=[]
for sign,label in ((-1,"L"),(1,"R")):
    pivot=(sign*2.85,0,3.58)
    group="Fork_"+label
    motion=f"hinge outward about local Y, 0 to {sign*FORK_OPEN_DEGREES:+d} degrees; all {group} materials follow"
    frame=animated(part("Anim_"+group+"_Charcoal","Charcoal"),pivot,IDENT,motion,group)
    armor=animated(part("Anim_"+group+"_Sand","Sand"),pivot,IDENT,motion,group)
    bolts=animated(part("Anim_"+group+"_Metal","PanelFasteners"),pivot,IDENT,motion,group)
    neon=animated(part("Anim_EmitterStrip_"+label+"_Neon","Cyan"),pivot,IDENT,
                  motion+"; independent brightness pulse",group)
    segments=[
        [(1.97,3.60),(3.32,3.60),(3.88,4.65),(2.94,5.01),(1.97,4.37)],
        [(3.88,4.65),(4.65,5.91),(3.76,6.05),(2.94,5.01)],
        [(4.65,5.91),(4.12,7.36),(3.57,7.36),(3.76,6.05)],
        [(4.12,7.36),(3.76,8.10),(3.30,8.10),(3.57,7.36)],
    ]
    for profile in segments:
        cx=sum(p[0] for p in profile)/len(profile); cz=sum(p[1] for p in profile)/len(profile)
        profile=[(sign*(cx+(x-cx)*.994),cz+(z-cz)*.994) for x,z in profile]
        if sign<0: profile.reverse()
        temp=k.Mesh("fork_segment",materials["Charcoal"],asset)
        temp.prism(profile,-.47,.47,axis="Y")
        temp.bevel_edges(.045,2)
        frame.add(temp.v,temp.f)
    # Lower plate follows the nearly vertical heel.
    panel(armor,rect(.55,1.18,.05),(sign*2.80,-.49,4.20),FRONT,.105,.024)
    for z in (3.80,4.60): bolt(bolts,(sign*2.80,-.615,z),r=.085)
    # Upper plate lies along the exterior sloped segment.
    angle=-sign*math.radians(22)
    u=Vector((math.cos(angle),0,-math.sin(angle)))
    v=Vector((math.sin(angle),0,math.cos(angle)))
    basis=(u,v,Vector((0,-1,0)))
    origin=(sign*4.24,-.49,6.42)
    panel(armor,rect(.50,1.16,.04),origin,basis,.105,.023)
    for z in (-.39,.39): bolt(bolts,point(origin,basis,y=z,z=.13),r=.085)
    # Inset rail on the inner edge, extending toward the tip.
    a=Vector((sign*3.86,-.525,6.05))
    b=Vector((sign*3.46,-.525,7.98))
    direction=(b-a).normalized()
    railbasis=(Vector((direction.z,0,-direction.x)),direction,Vector((0,-1,0)))
    panel(neon,rect(.14,(b-a).length,.025),(a+b)/2,railbasis,.027,.008)
    fork_inventory.append({"group":group,"arms":1,"plates":2,"plate_bolts":4,"emitter_strips":1})

# Two front hoses, four ferrules, two deck sockets. MK1 diameter and primitives.
hoses=part("Hoses_Charcoal","Charcoal")
sockets=part("HoseSockets_Charcoal","Charcoal")
ferrules=part("HoseCollars_Metal","Collars")
for sign in (-1,1):
    path=k.cubic_bezier((sign*1.84,-.82,3.40),(sign*1.84,-.82,3.98),
                        (sign*1.21,-.70,4.33),(sign*.67,-.46,4.43),12)
    hoses.hose(path,.23,12)
    sockets.cylinder((sign*1.84,-.82,3.33),.42,.24,sides=8,bevel=.03)
    ferrules.cylinder((sign*1.84,-.82,3.49),.29,.19,sides=12,bevel=.025)
    upper_axis=Vector((sign*.90,-.18,-.38)).normalized()
    ferrules.cylinder((sign*.96,-.57,4.32),.29,.22,upper_axis,12,.025)

# Exact one-material faceted sphere.
core=animated(part("Anim_Core_Neon","Cyan"),CORE,IDENT,
              "slow spin about local Z; pulse uniform scale 1.00 to 1.025","Core")
truncated_icosahedron(core,CORE,CORE_RADIUS)

# Two planar oval gimbals; their animation axes pass through the sphere centre.
# The supplied images do not define two consistent circular ring projections.
ring_parameters=[("Ring_1",85,-16,3.70,3.10,2.20,-.60,-1),
                 ("Ring_2",-35,42,3.40,3.10,1.00,-.20,1)]
ring_axes={}
for group,yaw,tilt,radius,horizontal_radius,normal_offset,z_offset,cap_sign in ring_parameters:
    a,t=math.radians(yaw),math.radians(tilt)
    u=Vector((math.cos(a),math.sin(a),0))
    horizontal=Vector((-math.sin(a),math.cos(a),0))
    v=Vector((0,0,1))*math.cos(t)+horizontal*math.sin(t)
    n=u.cross(v).normalized()
    basis=(u,v,n)
    ring_axes[group]=[list(b) for b in basis]
    motion="synchronized counter-twist about local X through the axle boss: Ring_1 0 to +18 degrees, Ring_2 0 to -18 degrees; then reverse. Full revolutions are not cleared"
    frame=animated(part("Anim_"+group+"_Charcoal","Steel"),CORE,basis,motion,group)
    neon=animated(part("Anim_"+group+"_Neon","Cyan"),CORE,basis,motion+"; cyan pulse",group)
    cap=animated(part("Anim_"+group+"_Metal","Bolts"),CORE,basis,motion,group)
    # Offset ellipses preserve the reference's split, leaning hoop arrangement.
    # Their counter-twist is deliberately bounded; do not run full revolutions.
    offset_normal=n if n.x>0 else -n
    ringcenter=CORE+offset_normal*(cap_sign*normal_offset)+Vector((0,0,z_offset))
    ringbasis=(u*(horizontal_radius/radius),v,n)
    frame.ring(ringcenter,[(radius-.22,-.27),(radius-.06,-.27),(radius,-.20),
                     (radius,.20),(radius-.06,.27),(radius-.22,.27),
                     (radius-.31,.18),(radius-.31,-.18)],ringbasis,64,True)
    neon.ring(ringcenter,[(radius-.48,-.17),(radius-.30,-.225),
                    (radius-.30,.225),(radius-.48,.17)],ringbasis,64,True)
    boss_angle=math.pi-.23 if cap_sign<0 else .25
    boss=ringcenter+u*((horizontal_radius-.10)*math.cos(boss_angle))+v*((radius-.10)*math.sin(boss_angle))
    axle=(boss-CORE).normalized()
    # Local X is the actual centre-to-boss axle, independent of ring-plane normal.
    local_y=Vector((0,0,1))
    local_y=(local_y-axle*local_y.dot(axle)).normalized()
    local_z=axle.cross(local_y)
    animbasis=(axle,local_y,local_z)
    ring_axes[group]=[list(b) for b in animbasis]
    for objmesh in (frame,neon,cap):
        motions[objmesh.name]=(CORE,animbasis,motion)
    frame.cylinder(boss,.62,.44,axle,24,.055,True)
    cap.cylinder(boss+axle*.26,.51,.23,axle,32,.06,True)

# Family intake; size and position traced from MK4 front.
intake=part("IntakeHood_Sand","Sand")
intake.loft([[(-1.30,-2.80,2.12),(1.30,-2.80,2.12),(1.30,-1.97,2.12),(-1.30,-1.97,2.12)],
             [(-1.27,-2.80,2.39),(1.27,-2.80,2.39),(1.18,-1.97,2.53),(-1.18,-1.97,2.53)]])
intake.bevel_edges(.12,2)
for x in (-1.20,1.20):
    intake.box((x,-2.49,1.71),(.13,.62,.95),.025)
opening=part("Intake_Recess","Recess")
opening.box((0,-1.965,1.615),(2.44,.04,1.27),.015)
guards=part("Guards_Yellow","Yellow")
for sign in (-1,1):
    guards.box((sign*1.52,-2.50,1.51),(.43,.60,1.53),.12,segments=2)
    bolt(fasteners,(sign*1.52,-2.8075,1.92),r=.085)
flappivot=(0,-2.15,1.19)
flap=animated(part("Anim_IntakeFlap_Charcoal","Charcoal"),flappivot,IDENT,
              "hinge 0 to +20 degrees about local X; lowers the front edge","IntakeFlap")
flap.box((0,-2.48,1.19),(2.22,.66,.16),.055,segments=2)
indicator=part("IndicatorPanel_Charcoal","Charcoal")
frontbasis=((1,0,0),(0,.229,.973),(0,-.973,.229))
icenter=(2.24,-shell_y(1.74)-.04,1.74)
panel(indicator,rect(.73,1.03,.05),icenter,frontbasis,.08,.02)
for x in (-.26,.26):
    for z in (-.41,.41):
        bolt(fasteners,point(icenter,frontbasis,x,z,.105),frontbasis[2],.047,.035,8)
for name,z in (("Low",-.23),("Medium",0),("Full",.23)):
    center=point(icenter,frontbasis,y=z,z=.100)
    bar=animated(part("Indicator_"+name+"_Neon","Cyan"),center,frontbasis,
                 "brightness enable bottom to top with power level","Indicator_"+name)
    bar.box(center,(.36,.105,.04),.012,basis=frontbasis)

# Re-proportion the housing and its attached hardware together, preserving skin
# attachment. The master takes precedence over the wider front/plan footprint.
lower_names = {
    "Plinth_Charcoal", "Feet_Charcoal", "FootBolts_Yellow", "FastenerSeats_Charcoal",
    "Body_Sage", "Shoulders_Sage", "PanelGaps_Charcoal", "ServicePanels_Sage",
    "VentSlots_Recess", "PanelBolts_Metal", "IntakeHood_Sand", "Intake_Recess",
    "Guards_Yellow", "Anim_IntakeFlap_Charcoal", "IndicatorPanel_Charcoal",
    "Indicator_Low_Neon", "Indicator_Medium_Neon", "Indicator_Full_Neon",
}
mast_names = {"Mast_Charcoal", "CoreSocket_Charcoal", "MastCollar_Sand",
              "MastArmor_Sand", "MastArmorBolts_Metal", "MastShoulderBolts_Metal",
              "Anim_MastStrip_Neon", "Hoses_Charcoal", "HoseSockets_Charcoal",
              "HoseCollars_Metal"}
def rest_transform(name, p):
    x,y,z = p
    if name.removeprefix("GEN_") in lower_names:
        if name in ("GEN_Feet_Charcoal","GEN_FootBolts_Yellow","GEN_FastenerSeats_Charcoal"):
            return (x*.82,y*.92,z*1.10)
        # VentSlots_Recess also contains the mast slit: keep that on its mast.
        if name == "GEN_VentSlots_Recess" and z > 4:
            return (x, y, 2.87+(z-3.18)*1.12)
        return (x*.82,y*.92,z*.90)
    if name.removeprefix("GEN_") in mast_names:
        if name=="GEN_CoreSocket_Charcoal":
            return (x,y,5.45+(z-5.49)*.48)
        return (x,y,2.87+(z-3.18)*1.12)
    if "Fork_" in name or "EmitterStrip_" in name:
        z-=.60*max(0,z-6.0)/2.1
        return (x*.95,y,3.05+(z-3.58)*1.02)
    return (x,y,z)
for name, mesh in meshes.items():
    mesh.v = [rest_transform(name,p) for p in mesh.v]
    if name in motions and (name.removeprefix("GEN_") in lower_names | mast_names
                            or "Fork_" in name or "EmitterStrip_" in name):
        pivot,basis,motion = motions[name]
        motions[name]=(rest_transform(name,pivot),basis,motion)

# Apply finish, weighted normals and triangles once; no exporter-dependent mesh.
objects=[]
for name,mesh in meshes.items():
    if not mesh.v: continue
    pivot,basis,_=motions.get(name,((0,0,0),IDENT,""))
    obj=mesh.finish(pivot,basis,MODEL_SCALE)
    objects.append(obj)
    if name in groups: obj["AnimationGroup"]=groups[name]
    bpy.context.view_layer.objects.active=obj
    if name=="GEN_Body_Sage":
        # The dark intake is a real shallow cavity so the hinged sill can enter
        # its opening without passing through an intact sage front face.
        bpy.ops.mesh.primitive_cube_add(location=Vector((0,-2.65*.92,1.615*.90))*MODEL_SCALE)
        cutter=bpy.context.object
        cutter.name="MK4_Transient_IntakeCutter"
        cutter.dimensions=Vector((2.46*.82,1.40*.92,1.27*.90))*MODEL_SCALE
        bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
        bpy.context.view_layer.objects.active=obj
        modifier=obj.modifiers.new("Intake cavity","BOOLEAN")
        modifier.operation="DIFFERENCE"
        modifier.solver="EXACT"
        modifier.object=cutter
        bpy.ops.object.modifier_apply(modifier=modifier.name)
        cutter_mesh=cutter.data
        bpy.data.objects.remove(cutter,do_unlink=True)
        bpy.data.meshes.remove(cutter_mesh)
    if name!="GEN_Anim_Core_Neon":
        for p in obj.data.polygons: p.use_smooth=True
        obj.data.set_sharp_from_angle(angle=math.radians(65 if "Hoses" in name or "Ring_" in name else 15))
        normal=obj.modifiers.new("Family weighted normals","WEIGHTED_NORMAL")
        normal.keep_sharp=True
        bpy.ops.object.modifier_apply(modifier=normal.name)
    tri=obj.modifiers.new("Export triangles","TRIANGULATE")
    tri.keep_custom_normals=True
    bpy.ops.object.modifier_apply(modifier=tri.name)
bpy.context.view_layer.update()

# Orange stripe clipped to actual chamfered body triangles, as in MK1.
paint=k.Mesh("GEN_Stripe_Orange",materials["Orange"],asset)
shell=bpy.data.objects["GEN_Body_Sage"]
for face in shell.data.polygons:
    poly=[shell.matrix_world@shell.data.vertices[i].co for i in face.vertices]
    if max(v.z for v in poly)<1.08*.90*MODEL_SCALE or min(v.z for v in poly)>1.38*.90*MODEL_SCALE: continue
    poly=clip_plane(clip_plane(poly,1.08*.90*MODEL_SCALE,2,True),1.38*.90*MODEL_SCALE,2,False)
    pieces=[poly] if face.normal.y>-.8 else [
        clip_plane(poly,-1.72*.82*MODEL_SCALE,0,False),clip_plane(poly,1.72*.82*MODEL_SCALE,0,True)]
    for piece in pieces:
        if len(piece)>=3:
            paint.add([v+face.normal*.008*MODEL_SCALE for v in piece],
                      [(0,i,i+1) for i in range(1,len(piece)-1)])
objects.append(paint.finish())
bpy.context.view_layer.update()

# Set exact ground-to-highest-ring height by one shared upper-system translation.
upper=[o for o in objects if "Ring_" in o.name or o.name=="GEN_Anim_Core_Neon"]
uppermax=max((o.matrix_world@v.co).z for o in upper for v in o.data.vertices)
height_delta=HEIGHT*MODEL_SCALE-uppermax
for obj in upper: obj.location.z+=height_delta
bpy.context.view_layer.update()
report=k.object_report(objects)
ring_clearance={}
for group in ("Ring_1","Ring_2"):
    radial=[]
    maximum=[]
    for obj in objects:
        if groups.get(obj.name)!=group: continue
        tree=BVHTree.FromPolygons([v.co for v in obj.data.vertices],
                                  [p.vertices[:] for p in obj.data.polygons],all_triangles=True)
        radial.append(tree.find_nearest(Vector((0,0,0)))[3])
        maximum.extend(v.co.length for v in obj.data.vertices)
    ring_clearance[group]={
        "minimum_surface_radius_studs":min(radial)/MODEL_SCALE,
        "maximum_vertex_radius_studs":max(maximum)/MODEL_SCALE,
        "maximum_pulsed_core_radius_studs":CORE_RADIUS*1.025,
        "minimum_clearance_studs":min(radial)/MODEL_SCALE-CORE_RADIUS*1.025,
        "proof":"Rotation about the shared core pivot preserves every surface radius; bounds the entire spin/pulse, not only four samples."
    }
ring_gap=(ring_clearance["Ring_1"]["minimum_surface_radius_studs"]-
          ring_clearance["Ring_2"]["maximum_vertex_radius_studs"])

def group_tree(group, angle, axis):
    vertices,faces=[],[]
    for obj in objects:
        if groups.get(obj.name)!=group: continue
        matrix=obj.matrix_world @ Matrix.Rotation(angle,4,axis)
        offset=len(vertices)
        vertices.extend(matrix@v.co for v in obj.data.vertices)
        faces.extend(tuple(i+offset for i in p.vertices) for p in obj.data.polygons)
    return BVHTree.FromPolygons(vertices,faces,all_triangles=True)

core_pivot=bpy.data.objects["GEN_Anim_Core_Neon"].matrix_world.translation
static_crown=[o for o in objects if groups.get(o.name) not in
              ("Ring_1","Ring_2","Fork_L","Fork_R","Core","IntakeFlap")]
crown_trees={o.name:BVHTree.FromPolygons(
    [o.matrix_world@v.co for v in o.data.vertices],[p.vertices[:] for p in o.data.polygons],
    all_triangles=True) for o in static_crown}
core_static_clearance={n:tree.find_nearest(core_pivot)[3]/MODEL_SCALE-CORE_RADIUS*1.025
                       for n,tree in crown_trees.items()}
ring_static_samples=[]
core_fork_samples=[]
ring_fork_samples=[]
ring_pair_samples=[]
for quarter_degree in range(73):
    degree=quarter_degree/4
    t=degree/18
    trees={g:group_tree(g,math.radians(sign*degree),"X")
           for g,sign in (("Ring_1",1),("Ring_2",-1))}
    trees.update({g:group_tree(g,math.radians(sign*FORK_OPEN_DEGREES*t),"Y")
                  for g,sign in (("Fork_L",-1),("Fork_R",1))})
    pairs={r+"/"+f:len(trees[r].overlap(trees[f]))
           for r in ("Ring_1","Ring_2") for f in ("Fork_L","Fork_R")}
    ring_pair_samples.append({"ring_degrees":degree,
                              "triangle_overlap_count":len(trees["Ring_1"].overlap(trees["Ring_2"]))})
    ring_fork_samples.append({"ring_degrees":degree,"fork_degrees":FORK_OPEN_DEGREES*t,
                              "triangle_overlap_counts":pairs})
    ring_static_samples.append({"ring_degrees":degree,"nonzero_triangle_overlap_counts":{
        r+"/"+n:count for r in ("Ring_1","Ring_2") for n,tree in crown_trees.items()
        if (count:=len(trees[r].overlap(tree)))}})
    core_fork_samples.append({"fork_degrees":FORK_OPEN_DEGREES*t,
        "minimum_clearance_studs":{g:trees[g].find_nearest(core_pivot)[3]/MODEL_SCALE-CORE_RADIUS*1.025
                                   for g in ("Fork_L","Fork_R")}})
open_fork_minima={g:group_tree(g,math.radians(sign*FORK_OPEN_DEGREES),"Y").find_nearest(core_pivot)[3]/MODEL_SCALE
                 for g,sign in (("Fork_L",-1),("Fork_R",1))}
full_spin_fork_gap=min(open_fork_minima.values())-max(
    v["maximum_vertex_radius_studs"] for v in ring_clearance.values())
flap_samples=[]
static_intake=[bpy.data.objects["GEN_"+n] for n in (
    "Body_Sage","Plinth_Charcoal","IntakeHood_Sand","Guards_Yellow","Intake_Recess")]
static_trees={o.name:BVHTree.FromPolygons(
    [o.matrix_world@v.co for v in o.data.vertices],[p.vertices[:] for p in o.data.polygons],
    all_triangles=True) for o in static_intake}
for degree in range(21):
    flap_tree=group_tree("IntakeFlap",math.radians(degree),"X")
    flap_samples.append({"degrees":degree,"triangle_overlap_counts":{
        n:len(flap_tree.overlap(tree)) for n,tree in static_trees.items()}})
report.update({
    "axis_convention":scene["AxisConvention"],"MODEL_SCALE":MODEL_SCALE,
    "build_parameters":{"resolution":RES,"samples":SAMPLES,"denoising":not LOW_MEMORY,"threads":4},
    "source_sha256":{p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in (
        HERE/"build_mk4.py",HERE/"run_mk4.py",HERE/"kit_mk4.py",HERE/"verify_mk4.py",
        HERE.parent/"gen_kit.py",HERE.parent/"palette.json")},
    "inventory":{"cores":1,"rings":2,"ring_cyan_strips":2,"axle_caps":2,"forks":fork_inventory,
                 "vents":vent_records,"hoses":2,"ferrules":4,"deck_sockets":2,"feet":4,
                 "yellow_anchors":4,"intake":1,"guards":2,"indicator_bars":3,
                 "mast_front_plates":1,"mast_plate_bolts":2,"silver_shoulder_bolts":2},
    "family_palette":"../palette.json, unchanged; no new colours.",
    "height_adjustment_studs":height_delta/MODEL_SCALE,
    "ring_to_core_clearance":ring_clearance,
    "core_to_static_clearance":{
        "minimum_clearance_studs":min(core_static_clearance.values()),
        "clearance_by_object":core_static_clearance,
        "proof":"Distance to every static surface exceeds the full pulsed core bounding sphere; covers all core spin orientations.",
    },
    "ring_to_static_sampled_clearance":{
        "samples":ring_static_samples,
        "all_samples_clear":all(not s["nonzero_triangle_overlap_counts"] for s in ring_static_samples),
        "limitation":"73 synchronized ring poses against every fixed mesh, including mast, socket and hoses; sampled surface intersections only.",
    },
    "core_to_fork_sampled_clearance":{
        "samples":core_fork_samples,
        "minimum_clearance_studs":min(min(s["minimum_clearance_studs"].values()) for s in core_fork_samples),
        "limitation":"Pulsed core bounding sphere against the moving forks at 73 synchronized poses.",
    },
    "ring_to_ring_clearance":{
        "samples":ring_pair_samples,
        "all_samples_clear":all(s["triangle_overlap_count"]==0 for s in ring_pair_samples),
        "limitation":"73 synchronized counter-twist poses in 0.25-degree increments: Ring_1 0..+18, Ring_2 0..-18 degrees. This is sampled evidence, not full-spin or independent-angle clearance.",
    },
    "ring_to_fork_sampled_clearance":{
        "samples":ring_fork_samples,
        "all_samples_clear":all(not any(s["triangle_overlap_counts"].values()) for s in ring_fork_samples),
        "limitation":f"73 samples of the 0..18 degree counter-rotation with forks opening 0..{FORK_OPEN_DEGREES} degrees; sampled transition only.",
    },
    "full_spin_open_fork_clearance":{
        "required_outward_angle_degrees":FORK_OPEN_DEGREES,
        "minimum_fork_surface_radius_studs":open_fork_minima,
        "maximum_ring_vertex_radius_studs":max(v["maximum_vertex_radius_studs"] for v in ring_clearance.values()),
        "minimum_clearance_studs":full_spin_fork_gap,
        "radial_envelopes_separated":full_spin_fork_gap>0,
        "limitation":"Diagnostic for open forks only. Ring-to-ring clearance still limits the pair to synchronized 18-degree counter-twist; this does not authorize full revolutions.",
    },
    "intake_flap_clearance":{
        "samples":flap_samples,
        "all_samples_clear":all(not any(s["triangle_overlap_counts"].values()) for s in flap_samples),
        "limitation":"Actual surface-intersection tests at each integer angle from 0 through 20 degrees; sampled proof.",
    },
})
print("CORE CLEARANCE",json.dumps(ring_clearance),flush=True)
k.write_json(HERE/"clearance-debug.json",report)
if not DRAFT:
    assert all(v["minimum_clearance_studs"]>.015 for v in ring_clearance.values()),ring_clearance
    assert report["ring_to_ring_clearance"]["all_samples_clear"],ring_pair_samples
    assert report["ring_to_fork_sampled_clearance"]["all_samples_clear"]
    assert report["core_to_static_clearance"]["minimum_clearance_studs"]>0,core_static_clearance
    assert report["ring_to_static_sampled_clearance"]["all_samples_clear"],ring_static_samples
    assert report["core_to_fork_sampled_clearance"]["minimum_clearance_studs"]>0,core_fork_samples
    assert report["intake_flap_clearance"]["all_samples_clear"],flap_samples
print("RING FORK CLEARANCE",
      report["ring_to_fork_sampled_clearance"]["all_samples_clear"],
      "73 poses; ring/ring",
      report["ring_to_ring_clearance"]["all_samples_clear"],flush=True)
assert report["triangles"]<=14000,report["triangles"]
assert report["bounds_min"][2]>=-1e-6
assert abs(report["dimensions"][2]-HEIGHT*MODEL_SCALE)<1e-5
assert all(len(o.data.materials)==1 for o in objects)
assert all(o.name.startswith("GEN_") for o in objects)
assert all(r["zero_area_triangles"]==0 for r in report["objects"])
print("MESH REPORT",json.dumps({a:report[a] for a in ("object_count","triangles","dimensions")}),flush=True)
pivots={
    "axis_convention":scene["AxisConvention"],
    "rest_pose":"All animation removed before blend/export. Matrices are Blender local-to-world.",
    "objects":[dict(k.pivot_record(bpy.data.objects[name],motion),group=groups[name])
               for name,(_,_,motion) in motions.items()],
    "groups":{g:[n for n in groups if groups[n]==g] for g in sorted(set(groups.values()))},
    "ring_motion_contract":{
        "shared_angle_degrees":[0,18],
        "Ring_1":"positive shared angle about local X",
        "Ring_2":"negative shared angle about local X",
        "rule":"Use one shared time/easing parameter; reverse together at endpoints. Independent angles and full revolutions can intersect.",
    },
    "Roblox_import_note":"Move all members of each group using the same pivot delta. No Studio import performed.",
}
k.write_json(HERE/"mesh-report.json",report)
k.write_json(HERE/"pivots.json",pivots)

# Same lightweight render path as MK1, with a default 1000px / 48-sample final.
scene.render.engine="CYCLES"
scene.cycles.samples=SAMPLES
scene.cycles.use_denoising=not LOW_MEMORY
scene.render.resolution_x=RES
scene.render.resolution_y=RES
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
bg.inputs["Strength"].default_value=.38
for name,location,energy,size in [
    ("Key",(-1.8,-7,13.6),1600,5),("Fill",(7,-2,11),200,7),("Rim",(0,8,14),300,6)]:
    data=bpy.data.lights.new("GEN_Light_"+name,"AREA")
    data.energy=energy*MODEL_SCALE**2; data.shape="DISK"; data.size=size*MODEL_SCALE
    obj=bpy.data.objects.new(data.name,data); preview.objects.link(obj)
    obj.location=Vector(location)*MODEL_SCALE
    k.aim(obj,Vector((0,0,6))*MODEL_SCALE)
camera_specs={
    "front":(0,3.5,(0,0,6.075),13.55),
    "back":(180,3.5,(0,0,6.075),13.55),
    "left":(-90,0,(0,0,6.075),13.55),
    "right":(90,0,(0,0,6.075),13.55),
    "top":(0,90,(0,0,0),12.55),
    "three-quarter":(24,20,(0,0,5.7),14.8),
}
cameras={name:k.camera(preview,name,Vector(target)*MODEL_SCALE,az,el,scale*MODEL_SCALE)
         for name,(az,el,target,scale) in camera_specs.items()}
master=cameras["three-quarter"]
master_target=Vector(camera_specs["three-quarter"][2])*MODEL_SCALE
master.location=master_target+(master.location-master_target)*.65
master.data.type="ORTHO"
master.data.lens=48
bpy.context.view_layer.update()

def proportions(rows):
    by_name={row["name"]:row for row in rows}
    def dimensions(name):
        row=by_name[name]
        return [row["bounds_max"][i]-row["bounds_min"][i] for i in range(3)]
    body_dims=dimensions("GEN_Body_Sage")
    core_dims=dimensions("GEN_Anim_Core_Neon")
    fork_rows=[r for r in rows if "Anim_Fork_" in r["name"] or "Anim_EmitterStrip_" in r["name"]]
    span=max(r["bounds_max"][0] for r in fork_rows)-min(r["bounds_min"][0] for r in fork_rows)
    return {"body_dimensions":body_dims,"core_dimensions":core_dims,"fork_span":span,
            "body_width_to_height":body_dims[0]/body_dims[2],
            "body_width_to_core_width":body_dims[0]/core_dims[0],
            "body_width_to_fork_span":body_dims[0]/span}

reference_landmarks={
    "three-quarter":{"body_bbox_px":[228,827,1014,1110],"core_bbox_px":[434,126,874,583],
                     "fork_x_extents_px":[249,1024]},
    "front":{"body_bbox_px":[164,849,1085,1115],"core_bbox_px":[430,116,857,575],
             "fork_x_extents_px":[206,1048]},
}
for values in reference_landmarks.values():
    b,c,f=values["body_bbox_px"],values["core_bbox_px"],values["fork_x_extents_px"]
    values.update(body_width_to_height=(b[2]-b[0])/(b[3]-b[1]),
                  body_width_to_core_width=(b[2]-b[0])/(c[2]-c[0]),
                  body_width_to_fork_span=(b[2]-b[0])/(f[1]-f[0]))
measurements={
    "source":"Manual visible-envelope landmarks in the supplied 1254px master/front PNGs; master takes precedence.",
    "uncertainty":"Approximately +/-6 pixels. Green housing includes its roof, excludes feet/plinth. Core is the visible faceted envelope. Perspective and occlusion prevent direct equality with world-space ratios.",
    "reference_landmarks":reference_landmarks,
    "model_before":proportions(json.loads((HERE/"fix-pass-before/mesh-report.json").read_text())["objects"]),
    "model_after":proportions(report["objects"]),
    "core_circumdiameter_before":4.96,
    "core_circumdiameter_after":CORE_RADIUS*2,
    "reference_sha256":{("view-"+v+".png"):hashlib.sha256((REF/("view-"+v+".png")).read_bytes()).hexdigest()
                        for v in ("front","three-quarter")},
}
for name in ("front","three-quarter"):
    inverse=cameras[name].matrix_world.inverted()
    def bounds_for(selected):
        pts=[inverse @ (o.matrix_world @ v.co) for o in selected for v in o.data.vertices]
        return [min(p.x for p in pts),min(p.y for p in pts),
                max(p.x for p in pts),max(p.y for p in pts)]
    b=bounds_for([bpy.data.objects["GEN_Body_Sage"]])
    c=bounds_for([bpy.data.objects["GEN_Anim_Core_Neon"]])
    f=bounds_for([o for o in objects if groups.get(o.name) in ("Fork_L","Fork_R")])
    measurements.setdefault("projected_vertex_envelopes",{})[name]={
        "note":"Camera-plane extents include occluded vertices; approximate comparison to manually traced reference envelopes.",
        "body_width_to_height":(b[2]-b[0])/(b[3]-b[1]),
        "body_width_to_core_width":(b[2]-b[0])/(c[2]-c[0]),
        "body_width_to_fork_span":(b[2]-b[0])/(f[2]-f[0]),
    }
k.write_json(HERE/"fix-pass-measurements.json",measurements)


def render(name,path=None):
    scene.camera=cameras[name]
    scene.render.filepath=str(path or HERE/("render-"+name+".png"))
    bpy.ops.render.render(write_still=True)


differences=[
    "The master silhouette is closer, but it is still not an exact match. The lower housing is narrower than the front/back concepts; those comparisons regress because the master's compact body takes precedence.",
    "The left hoop retains too much visible air below/left of the core, and the right hoop's lower crossing differs. The clearance-safe ovals, axle orientation, rear arcs and depth do not reproduce the side/top concepts. No claim of a 0.92 all-view match.",
    "The core is larger relative to the housing, but facet topology/orientation, highlight placement, saturated cyan shading and soft bloom differ. Blender lighting is not Roblox Neon evidence, and there is no new verified physical MK3 brightness comparison.",
    "Fork elbows, segment seams, upper-plate proportions and tip-to-core spacing remain approximations. The four original animation material members per fork are retained.",
    "Mast taper, socket/collar profile, hose curvature and ferrule angles differ. The core and rings are slightly offset from the mast as seen in the master; the hidden attachment is not mechanically specified by the concept.",
    "Intake/hood/guards, indicator, panel seams, vent proportions and small screws are reconstructed, not pixel-identical. Two vents remain on front chamfers; the rear concept's repeated vents are not added.",
    "Plinth bevels, corner-foot pockets, anchor sizes and the flat common ground plane differ from the concepts. The hidden rear details are inferred.",
]
comparisons=None
if not GEOMETRY_ONLY:
    comparisons={
        "method":{"alignment":"MK1 gen_kit.compare: uniform longest-dimension bounding-box fit, centered. No anisotropic warps or mask dilation.",
                  "reference_mask":"MK1 saturation > .09 or max RGB < 112; fill only highlight holes <=1000 source pixels.",
                  "model_mask":"Transparent rendered alpha > .5; no ground or glow in the mask.",
                  "limits":"Silhouette IoU does not establish matching details. References conflict."},
        "views":{},"camera_parameters":camera_specs,"camera_projection":{v:"orthographic" for v in VIEWS},
        "build_parameters":report["build_parameters"],"exact_reference_match":False,
        "remaining_visible_differences":differences,
        "source_sha256":report["source_sha256"],
        "baseline_views":json.loads((HERE/"fix-pass-before/compare.json").read_text())["views"],
        "reference_priority":["view-three-quarter.png","view-front.png","other views"],
    }
    raw_mask=k.reference_mask
    raw_dir=HERE/"raw-mk1-threshold"
    raw_dir.mkdir(exist_ok=True)
    comparisons["raw_mk1_threshold_views"]={}
    for name in VIEWS:
        render(name)
        comparisons["raw_mk1_threshold_views"][name]=k.compare(
            REF/("view-"+name+".png"),HERE/("render-"+name+".png"),
            raw_dir/("compare-"+name+".png"),name)
        # MK4 has a blue-grey backdrop, unlike MK1's neutral backdrop.
        # Same mask/IoU algorithm with only its saturation parameter calibrated.
        # Capture the unmodified implementation to avoid recursive monkeypatching.
        def calibrated(a):
            k.reference_mask=raw_mask
            result=reference_mask_mk4(a)
            k.reference_mask=calibrated
            return result
        k.reference_mask=calibrated
        comparisons["views"][name]=k.compare(REF/("view-"+name+".png"),HERE/("render-"+name+".png"),
                                              HERE/("compare-"+name+".png"),name)
        k.reference_mask=raw_mask
        assert comparisons["views"][name]["render_not_clipped"]
        print("COMPARE",name,comparisons["views"][name]["silhouette_iou"],flush=True)
    comparisons["all_views_pass_0_92"]=all(v["passes_0_92"] for v in comparisons["views"].values())
    comparisons["method"]["reference_mask"]="MK1 colour/darkness plus blue-gray background exclusion and neutral-metal inclusion; <=1000px highlight-hole fill unchanged. Explicit RGB predicates in kit_mk4.py. Raw unmodified .09 results retained separately."
    comparisons["camera_projection"]["three-quarter"]="orthographic approximation, azimuth24 elevation20, scale14.8; reference is not camera-calibrated"
    k.write_json(HERE/"compare.json",comparisons)
    if COMPARE_ONLY:
        print("COMPARISON PREVIEW COMPLETE",flush=True)
        sys.exit(0)
    # Neutral alpha compositing avoids a floor horizon in the low master view.
    # This is presentation only; silhouette masks remain the original alpha.
    tile=600
    sheet=np.full((2*(tile+55),3*tile,3),214,np.uint8)
    for i,name in enumerate(("three-quarter","front","back","left","right","top")):
        xx=(i%3)*tile; yy=(i//3)*(tile+55)
        k.label(sheet,"MK4 / "+name,xx+18,yy+18,3)
        sheet[yy+55:yy+55+tile,xx:xx+tile]=k.resize(on_gray(k.load_image(HERE/("render-"+name+".png"))),tile,tile)
    k.save_png(HERE/"mk4-sheet.png",sheet)
    k.save_png(HERE/"mk4-three-quarter.png",on_gray(k.load_image(HERE/"render-three-quarter.png")))

    # Key every movable object/material, render four real frames, then clear.
    rest={o.name:(o.location.copy(),o.rotation_euler.copy(),o.scale.copy()) for o in objects}
    glow=[o for o in objects if o.name in motions and o.data.materials[0]==materials["Cyan"]]
    originals={o.name:o.data.materials[0] for o in glow}
    for obj in glow:
        obj.data.materials[0]=obj.data.materials[0].copy()
    for i,frame in enumerate((1,9,17,25)):
        t=i/3
        for name in motions:
            obj=bpy.data.objects[name]; group=groups[name]
            basis=obj.rotation_euler.to_matrix()
            if group in ("Ring_1","Ring_2"):
                angle=math.radians(18*t*(1 if group=="Ring_1" else -1))
                obj.rotation_euler=(Matrix(ring_axes[group]).transposed() @ Matrix.Rotation(angle,3,"X")).to_euler()
            elif group.startswith("Fork_"):
                sign=-1 if group=="Fork_L" else 1
                obj.rotation_euler=(0,math.radians(sign*FORK_OPEN_DEGREES*t),0)
            elif group=="Core":
                obj.rotation_euler.z=math.radians(24*t)
                obj.scale=(1+.025*math.sin(math.pi*t),)*3
            elif group=="IntakeFlap":
                obj.rotation_euler.x=math.radians(20*t)
            obj.keyframe_insert("rotation_euler",frame=frame)
            obj.keyframe_insert("scale",frame=frame)
        for obj in glow:
            node=next(n for n in obj.data.materials[0].node_tree.nodes if n.type=="BSDF_PRINCIPLED")
            strength=.25+1.2*t
            if "Indicator_" in obj.name:
                level=("Low","Medium","Full").index(obj.name.split("_")[2])
                strength=1.4 if i>level else 0
                rgb=originals[obj.name].diffuse_color
                node.inputs["Base Color"].default_value=rgb if i>level else (.005,.025,.025,1)
                node.inputs["Base Color"].keyframe_insert("default_value",frame=frame)
            node.inputs["Emission Strength"].default_value=strength
            node.inputs["Emission Strength"].keyframe_insert("default_value",frame=frame)
    scene.frame_start=1; scene.frame_end=25
    demo=np.full((565,2000,3),216,np.uint8)
    evidence=[]
    for i,frame in enumerate((1,9,17,25)):
        scene.frame_set(frame); bpy.context.view_layer.update()
        evidence.append({"frame":frame,"objects":{n:{
            "pivot_world":list(bpy.data.objects[n].matrix_world.translation),
            "matrix_world":[list(row) for row in bpy.data.objects[n].matrix_world]
        } for n in motions}})
        render("three-quarter",HERE/f"anim-frame-{frame:02d}.png")
        k.label(demo,"FRAME "+str(frame),i*500+12,18,2)
        demo[55:555,i*500:(i+1)*500]=k.resize(on_gray(k.load_image(HERE/f"anim-frame-{frame:02d}.png")),500,500)
    k.save_png(HERE/"anim-check.png",demo)
    for obj in objects:
        obj.animation_data_clear()
        obj.location,obj.rotation_euler,obj.scale=rest[obj.name]
    for obj in glow:
        temp=obj.data.materials[0]
        temp.node_tree.animation_data_clear()
        obj.data.materials[0]=originals[obj.name]
        bpy.data.materials.remove(temp)
    for action in list(bpy.data.actions): bpy.data.actions.remove(action)
    scene.frame_set(1); scene.frame_end=250
    bpy.context.view_layer.update()
    pivots["rendered_animation_demo"]=evidence
    k.write_json(HERE/"pivots.json",pivots)

scene.camera=cameras["three-quarter"]
for obj in bpy.context.selected_objects: obj.select_set(False)
for obj in objects: obj.select_set(True)
bpy.context.view_layer.objects.active=bpy.data.objects["GEN_Body_Sage"]
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/"Shield_Generator_MK4.blend"))
bpy.ops.export_scene.fbx(filepath=str(HERE/"Shield_Generator_MK4.fbx"),use_selection=True,
    object_types={"MESH"},use_mesh_modifiers=True,mesh_smooth_type="FACE",bake_anim=False,
    add_leaf_bones=False,axis_forward="-Y",axis_up="Z",apply_unit_scale=False,
    global_scale=1.0,path_mode="AUTO",use_custom_props=True)
bpy.ops.export_scene.gltf(filepath=str(HERE/"Shield_Generator_MK4.glb"),export_format="GLB",
    use_selection=True,export_apply=True,export_yup=True,export_animations=False,
    export_extras=True,export_materials="EXPORT",export_normals=True)
roundtrips={}
for ext in ("fbx","glb"):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if ext=="fbx":
        bpy.ops.import_scene.fbx(filepath=str(HERE/f"Shield_Generator_MK4.{ext}"),use_custom_normals=True)
    else:
        bpy.ops.import_scene.gltf(filepath=str(HERE/f"Shield_Generator_MK4.{ext}"))
    imported=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    bpy.context.view_layer.update()
    r=k.object_report(imported)
    source={o["name"]:o for o in report["objects"]}; dest={o["name"]:o for o in r["objects"]}
    checks={
        "object_count":len(imported)==report["object_count"],"names":set(source)==set(dest),
        "total_triangles":r["triangles"]==report["triangles"],
        "per_object_triangles":all(n in dest and source[n]["triangles"]==dest[n]["triangles"] for n in source),
        "bounds":all(np.allclose(source[n][b],dest[n][b],atol=2e-4) for n in source for b in ("bounds_min","bounds_max")),
        "origins":all(np.allclose(source[n]["origin"],dest[n]["origin"],atol=2e-4) for n in source),
        "local_axes":all(np.allclose(np.array(bpy.data.objects[p["name"]].matrix_world),p["rest_transform"]["matrix_world"],atol=2e-4) for p in pivots["objects"]),
        "single_material":all(len(o.data.materials)==1 for o in imported),
        "material_names":all(source[n]["materials"]==dest[n]["materials"] for n in source),
        "no_actions":len(bpy.data.actions)==0,
    }
    roundtrips[ext]={"checks":checks,"object_count":r["object_count"],"triangles":r["triangles"],
                     "dimensions":r["dimensions"],"bounds_min":r["bounds_min"],"bounds_max":r["bounds_max"]}
    print("ROUNDTRIP",ext,json.dumps(roundtrips[ext]),flush=True)
    assert all(checks.values())
report["export_roundtrips"]=roundtrips
bpy.ops.wm.open_mainfile(filepath=str(HERE/"Shield_Generator_MK4.blend"))
bpy.context.view_layer.update()
saved=[o for o in bpy.data.collections["MK4"].objects if o.type=="MESH"]
report["rest_pose_checks"]={
    "no_actions":len(bpy.data.actions)==0,
    "no_object_animation":all(o.animation_data is None for o in saved),
    "no_material_animation":all(m.node_tree is None or m.node_tree.animation_data is None for m in bpy.data.materials),
    "no_modifiers":all(len(o.modifiers)==0 for o in saved),
    "rest_matrices_match":all(np.allclose(np.array(bpy.data.objects[p["name"]].matrix_world),p["rest_transform"]["matrix_world"],atol=1e-6) for p in pivots["objects"]),
    "shared_group_pivots":all(len({tuple(p["pivot_studs"]) for p in pivots["objects"] if p["group"]==g})==1 for g in pivots["groups"]),
}
assert all(report["rest_pose_checks"].values())
k.write_json(HERE/"mesh-report.json",report)
if comparisons:
    scores="\n".join(f"| {v} | {comparisons['baseline_views'][v]['silhouette_iou']:.6f} | {comparisons['views'][v]['silhouette_iou']:.6f} | {comparisons['raw_mk1_threshold_views'][v]['silhouette_iou']:.6f} | {'PASS' if comparisons['views'][v]['passes_0_92'] else 'BELOW TARGET'} |" for v in VIEWS)
    pivrows="\n".join(f"| `{p['name']}` | `{p['group']}` | {p['pivot_studs']} | {p['suggested_motion']} |" for p in pivots["objects"])
    ratio_rows="\n".join(f"| {label} | {measurements['model_before'][key]:.3f} | {measurements['model_after'][key]:.3f} |"
        for key,label in (("body_width_to_height","Body width / height"),
                          ("body_width_to_core_width","Body width / core width"),
                          ("body_width_to_fork_span","Body width / fork span")))
    ref_rows="\n".join(f"| {v} | {d['body_width_to_height']:.3f} | {d['body_width_to_core_width']:.3f} | {d['body_width_to_fork_span']:.3f} |"
                       for v,d in reference_landmarks.items())
    text=f"""# Shield Generator MK4 / Projector

Built in Blender 4.4 headlessly. **Not an exact reference match.**
The 0.92 all-view gate is **{'PASS' if comparisons['all_views_pass_0_92'] else 'NOT MET'}**.
The master `view-three-quarter.png` takes priority, then `view-front.png`.

- Bounds: {report['bounds_min']} to {report['bounds_max']} studs.
- Dimensions: {report['dimensions']} studs; ground centre origin; front -Y, up +Z.
- {report['triangles']:,} triangles; {report['object_count']} mesh objects; one material each.
- Read-only family palette: `../palette.json`. No new colours or textures.
- MK1 `gen_kit.py` primitives, two-segment chamfers, weighted normals, hose/ferrule,
  foot-pocket, intake, stripe and indicator construction. No shared file edited.
- Collection `MK4` contains the export. `MK4_Preview` contains lights and cameras.
  Presentation renders use a clean neutral backdrop without a ground shadow.
- Shared palette and mesh-helper checksums are recorded in
  `fix-pass-protected-hashes.json`; the independent verifier checks they are unchanged.

## Fix-pass changes and measurements

Narrowed the tapered, chamfered housing and kept its controls, stripe and vents
attached to its surfaces. Body dimensions changed from
{measurements['model_before']['body_dimensions']} to
{measurements['model_after']['body_dimensions']} studs. It is taller relative to its
width, not taller in absolute Z. The faceted core circumdiameter increased from
4.96 to {CORE_RADIUS*2:.2f} studs. Bent forks have broader segments, larger armor plates
and thicker cyan strips. Hoops have rounded steel cross sections, wider cyan inner
bands and enlarged side axle caps; axes and offsets changed with them.
The mast, hose fittings, front intake and corner-foot details were checked against
the master. The socket is shortened to clear the enlarged, pulsing core.

World-space geometry ratios (source: `mesh-report.json` and baseline report):

| Ratio | Before | After |
|---|---:|---:|
{ratio_rows}

Approximate visible reference ratios, manually traced in the supplied 1254px images:

| Reference | Body W/H | Body W/core W | Body W/fork span |
|---|---:|---:|---:|
{ref_rows}

`fix-pass-measurements.json` records the pixel landmarks, approximately +/-6px
uncertainty, source hashes and camera-plane model extents. Projected model extents
include occluded vertices; they are not equivalent to traced visible envelopes.
The front and master proportions conflict. The model prioritizes the compact
master housing and core dominance, and does not match every ratio exactly.
The pre-fix source/report snapshot and two comparison images are preserved in
`fix-pass-before/`; that folder does not contain the original binary exports.

## Rebuild

```powershell
python -B assets/models/shield-generator/mk4/run_mk4.py
python -B assets/models/shield-generator/mk4/verify_mk4.py
```

Default: 1000px, 48 Cycles samples, denoising, four threads.
`--quick --compare-only --focus`: 480px, 8 samples, only front/master comparisons.
`--quick --low-memory --compare-only`: 480px, 8 samples, no denoiser, six comparisons.
`--low-memory`: 1000px, 128 samples, no denoiser. All runtime files stay in `.runtime/`.
`--geometry-only`: exports/reimports without refreshing render evidence.
`--draft` bypasses clearance assertions only when combined with `--compare-only`;
it never exports. Final deliverables use the default strict build, without these flags.
The launcher runs only Blender 4.4 `--factory-startup --background --threads 4`.

## Measured silhouette comparisons

| View | Before adjusted IoU | After adjusted IoU | After raw MK1 IoU | Adjusted 0.92 gate |
|---|---:|---:|---:|---|
{scores}

`compare-<view>.png`: reference / render / 50% overlay. MK1's IoU computation,
uniform longest-axis fitting, centering and small-hole fill are unchanged.
Reference segmentation adds an explicit blue-gray background exclusion and
neutral-metal inclusion in `kit_mk4.py`; MK4's blue-gray background otherwise
passes MK1's saturation threshold. No warping or mask dilation is used.
`raw-mk1-threshold/` and `compare.json.raw_mk1_threshold_views` retain the
unmodified MK1 classifier results as a control. Automatic masks still miss a
small metallic highlight and can include cyan-lit background; inspect the
provided masks rather than treating the score as exact ground truth.
`mask-<view>.png` retains the scored masks. Transparent model alpha excludes
background/shadows. All final cameras are orthographic. The master uses azimuth
24 degrees, elevation 20 degrees and scale 14.8. The baseline master used
perspective 48mm at distance 26, azimuth 15/elevation 12.
**The before/after master improvement includes camera alignment, not geometry
alone.** The five other camera specifications are unchanged. Full parameters are
in `compare.json`; the source concept is not camera-calibrated.

## Remaining visible differences and reference conflicts

{chr(10).join('- '+d for d in differences)}

Source: supplied `../../../concepts/shield-generator-2026-10-19/mk4/notes.md`,
the six reference PNGs, comparison PNGs, and this build script. The original
front/side-based dimensions were 11.188 x 5.68 x 12.15 studs; the revised geometry
no longer follows that footprint. The taller leaning rings determine the new depth.

## Animation contract

| Object | Group | Pivot XYZ studs | Suggested motion |
|---|---|---|---|
{pivrows}

Each ring's local X follows its own axle boss through the sphere centre. Each fork
uses local Y at its body mounting base. All material members of each group share
their pivot and axes. `pivots.json` includes complete rest transforms.
Original object names and animation-group membership are preserved; pivot
coordinates and ring axes are updated. Legacy ring object names ending
`_Charcoal` remain for compatibility, but now use the existing Steel palette material.
The verified ring demo is a synchronized counter-twist, Ring_1 0..+18 degrees
and Ring_2 0..-18 degrees, then reverse; **unrestricted revolutions are not
cleared**. Drive them with **one shared angle and easing parameter**. Separate
angles and full rotations are not validated. A prior iteration collided under
independent angles; that prior observation is not a test of the revised mesh.
`mesh-report.json` tests actual ring/ring, ring/fork and ring/static triangles at
73 poses, every 0.25 degree, with forks opening 0..{FORK_OPEN_DEGREES} degrees.
This is sampled clearance, not a continuous mathematical guarantee. The ring
surfaces do have a mathematical full-rotation clearance from the pulsing core.
The full pulsing-core bounding sphere clears all fixed surfaces, including the
mast/socket; minimum gap {report['core_to_static_clearance']['minimum_clearance_studs']:.6f} studs.
Its clearance against the opening forks is checked at the same 73 poses.
Minimum ring/core gap is {min(r['minimum_clearance_studs'] for r in ring_clearance.values()):.6f} studs.
The intake cavity and sill clear body, hood, plinth, guards and back at every
integer angle from 0 through 20 degrees.
`anim-check.png` is four actual keyed renders, frames 1/9/17/25, covering every moving
object and each glow. Keys/actions and temporary materials are removed before save.
Reopening the saved blend verifies rest matrices, shared pivots, and no animations.

## Exports

`Shield_Generator_MK4.blend`, `.fbx`, `.glb` retain names, materials and pivot transforms.
FBX: Z up, -Y forward, unit scaling disabled. GLB uses standard Y-up conversion.
Both files were reimported and checked for object names/count, total and per-object
triangles, bounds, origins, local axes, single materials, material names and no actions.
See `mesh-report.json`. This is offline Blender evidence; no Studio work.
`verification.json` is produced by the independent file/GLB verifier above;
it separately reports technical checks and the unmet reference-match gate.

`mk4-three-quarter.png`, `mk4-sheet.png`, `compare-*.png`, `anim-check.png` are render
evidence. No commit, no game-code/doc edits, no changes to other levels.
"""
    (HERE/"README.md").write_text(text,encoding="utf8")
print("MK4 BUILD COMPLETE",flush=True)
