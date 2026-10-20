"""Shield Generator MK1 -- deterministic Blender 4.4 art-approval sample.

Run: blender --background --python sample_mk1.py
One unit = one stud; Z up; front -Y; asset origin at ground centre.
Only this directory is written. No exporters, Studio, or source-game changes.
"""
import json
import math
import sys
import time
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector
import mesh_kit as b
import real_helpers as real
from palette_helpers import _palette_uvs

START = time.perf_counter()
ASSET = "Shield_Generator_MK1"
GLOW = {"GEN_Core_Glow", "GEN_Emitter_Glow", "GEN_Indicator_Low",
        "GEN_Indicator_Medium", "GEN_Indicator_Full"}
ASSEMBLIES = {}


def collection(name):
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def part(assembly, detail, color="steel", bevel=0.025):
    """Reuse sample_real.plate, with one bevel segment for this 8k asset."""
    b._state["col"] = BUILD
    b._state["xf"] = Matrix.Identity(4)
    name = assembly + "__" + detail
    ASSEMBLIES.setdefault(assembly, []).append("SE_" + name)
    m = real.plate(name, color, bevel)
    m.seg = 1
    return m


def annulus(m, ri, ro, z0, z1, yc=0.4, sides=24, color=None, rise=0.0):
    """Welded ring with real wall thickness; rise lifts the outside edge."""
    verts, faces = [], []
    for r, z in ((ri, z0), (ro, z0 + rise), (ri, z1), (ro, z1 + rise)):
        verts.extend((r * math.cos(i * math.tau / sides), yc + r * math.sin(i * math.tau / sides), z)
                     for i in range(sides))
    for i in range(sides):
        j = (i + 1) % sides
        faces.extend(((i, j, sides+j, sides+i), (2*sides+i, 3*sides+i, 3*sides+j, 2*sides+j),
                      (i, 2*sides+i, 2*sides+j, j), (sides+i, sides+j, 3*sides+j, 3*sides+i)))
    add_mesh(m, verts, faces, color)


def add_mesh(m, verts, faces, color=None):
    tb = bmesh.new()
    vs = [tb.verts.new(v) for v in verts]
    for f in faces:
        tb.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(tb, faces=list(tb.faces))
    m._merge(tb, color=color)


def sweep(m, points, r=0.10, sides=8, color=None):
    """Continuous mitred hose, without the kit's decorative ball joints."""
    pts = [Vector(p) for p in points]
    verts = []
    for i, p in enumerate(pts):
        d = (pts[min(i+1, len(pts)-1)] - pts[max(0, i-1)]).normalized()
        u = d.cross(Vector((0, 1, 0)))
        if u.length < 0.1:
            u = d.cross(Vector((1, 0, 0)))
        u.normalize()
        v = d.cross(u).normalized()
        verts += [tuple(p + r*(u*math.cos(k*math.tau/sides)+v*math.sin(k*math.tau/sides))) for k in range(sides)]
    faces = [tuple(range(sides-1, -1, -1))]
    for i in range(len(pts)-1):
        for k in range(sides):
            a, c = i*sides+k, i*sides+(k+1)%sides
            faces.append((a, c, c+sides, a+sides))
    faces.append(tuple((len(pts)-1)*sides+k for k in range(sides)))
    add_mesh(m, verts, faces, color)


def bolt(m, p, axis=(0, 0, 1), radius=0.095, depth=0.07):
    p, axis = Vector(p), Vector(axis)
    m.cyl(p, p + axis*depth, radius, sides=6)


def build_base():
    with part("GEN_Base", "skid", "charcoal", 0.035) as m:
        outline = [(-3.5,-4.4),(3.5,-4.4),(4.4,-3.5),(4.4,3.5),
                   (3.5,4.4),(-3.5,4.4),(-4.4,3.5),(-4.4,-3.5)]
        m.prism(outline, 0.9, 1.35, axis="z")
        for x in (-2.9, 2.9):
            m.box((x-.22,-3.9,.55), (x+.22,3.9,.94))
        for sx in (-1,1):
            for sy in (-1,1):
                a = Vector((sx*3.25,sy*3.25,1.12))
                c = Vector((sx*4.25,sy*4.6,1.12))
                angle = math.atan2((c-a).y,(c-a).x)
                m.cbox((a+c)/2, ((c-a).length+.25,.48,.42), Matrix.Rotation(angle,3,"Z"))
    with part("GEN_Base", "levelling_plates", "steel", 0) as m:
        for x in (-4.25,4.25):
            for y in (-4.6,4.6):
                m.box((x-.75,y-.75,0), (x+.75,y+.75,.18))
                m.cyl((x,y,.18),(x,y,.30),.43,sides=12)
    with part("GEN_Base", "screw_jacks", "ivory", 0) as m:
        for x in (-4.25,4.25):
            for y in (-4.6,4.6):
                m.cyl((x,y,.28),(x,y,1.57),.135,sides=8)
                for z in (.46,.58,.70):
                    m.cyl((x,y,z),(x,y,z+.035),.18,sides=8)
    with part("GEN_Base", "jack_nuts", "yellow", 0) as m:
        for x in (-4.25,4.25):
            for y in (-4.6,4.6):
                m.cyl((x,y,.79),(x,y,1.02),.31,sides=6)
                m.cyl((x,y,1.37),(x,y,1.5),.25,sides=6)
    with part("GEN_Base", "anchors", "steel", 0) as m:
        for x in (-4.25,4.25):
            for y in (-4.6,4.6):
                for dx,dy in ((-.5,-.5),(.5,.5)):
                    bolt(m,(x+dx,y+dy,.18),radius=.11)


def build_housing():
    with part("GEN_Housing", "octagonal_powercase", "sage", .035) as m:
        outline = [(-2.25,-3.15),(2.25,-3.15),(3.15,-2.25),(3.15,2.7),
                   (2.25,3.6),(-2.25,3.6),(-3.15,2.7),(-3.15,-2.25)]
        m.prism(outline,1.35,2.95,axis="z")
        m.paint("orange",(0,0,1.78),(0,0,1),.12,lambda f: abs(f.normal.z)<.3)
        # Real clearance under the descending ore chute, not overlapping shells.
        m.cut((-1.78,-3.4,2.34),(1.78,-1.5,3.3),color="black")
    with part("GEN_Housing", "top_flange", "charcoal", .025) as m:
        m.cyl((0,.4,2.9),(0,.4,3.13),2.83,sides=12)
        m.cut((-1.78,-3.4,2.34),(1.78,-1.5,3.3),color="black")
    with part("GEN_Housing", "service_cover", "sand", .02) as m:
        m.box((-3.22,-1.8,1.7),(-3.15,1.85,2.63))
        m.paint("orange",(-3.2,-1.15,2.1),(0,1,.5),.13,lambda f: f.normal.x<-.6)
    with part("GEN_Housing", "extension_socket_caps", "steel", .015) as m:
        for x in (-3.55,3.55):
            for y in (-2.95,2.95):
                m.box((x-.33,y-.33,1.35),(x+.33,y+.33,1.5))
    with part("GEN_Housing", "flange_bolts", "ivory", 0) as m:
        for k in range(12):
            a = k*math.tau/12
            bolt(m,(2.6*math.cos(a),.4+2.6*math.sin(a),3.13))
        for y in (-1.6,1.6):
            for z in (1.85,2.47):
                bolt(m,(-3.23,y,z),(-1,0,0),.075)


def build_hatch():
    profile = [(-4.68,3.12),(-4.68,3.58),(-2.0,4.6),(-1.58,4.5),(-1.58,2.3)]
    with part("GEN_Hatch", "welded_cheeks", "sand", .025) as m:
        for x in (-1.98,1.82):
            m.prism(profile,x,x+.16,axis="x")
        m.paint("orange",(0,-3.4,3.5),(0,1,-.4),.13,lambda f: abs(f.normal.x)>.6)
    with part("GEN_Hatch", "funnel", "black", .015) as m:
        m.prism([(-4.65,3.14),(-1.6,2.33),(-1.6,2.48),(-4.65,3.29)],-1.82,1.82,axis="x")
        m.box((-1.82,-1.7,2.45),(1.82,-1.55,4.48))
        # Forward baffle is inset, leaving a deep, visible mouth.
        m.box((-1.62,-1.89,2.55),(1.62,-1.7,3.02))
    with part("GEN_Hatch", "safety_lip", "yellow", .018) as m:
        m.box((-2.02,-4.79,3.15),(2.02,-4.53,3.43))
        for k in range(-4,5):
            m.paint("black",(k*.52,-4.65,3.29),(1,0,.65),.12)
    with part("GEN_Hatch", "hinge_and_latch", "steel", 0) as m:
        m.cyl((-2.17,-2.02,4.48),(2.17,-2.02,4.48),.12,sides=10)
        for x in (-2.04,1.82):
            m.cyl((x,-2.02,4.48),(x+.22,-2.02,4.48),.22,sides=10)
        for x in (-1.88,1.88):
            for y,z in ((-4.4,3.47),(-2.15,4.22)):
                bolt(m,(x,y,z),(math.copysign(1,x),0,0),.1)
    with part("GEN_Hatch", "weld_flange", "steel", .012) as m:
        # Flange geometry uses the realistic excavator's polyline-band helper.
        flange = real.band([(-4.65,3.54),(-2.0,4.57)], .09)
        for x in (-2.03,1.8):
            m.prism(flange,x,x+.23,axis="x")
        for x in (-1.1,0,1.1):
            m.prism([(-4.3,3.38),(-2.0,2.77),(-2,2.82),(-4.3,3.43)],x-.035,x+.035,axis="x")


def build_cage():
    with part("GEN_Cage", "containment_flange", "steel", 0) as m:
        for z in (3.15,8.42):
            annulus(m,1.57,2.48,z,z+.18,sides=16)
        annulus(m,1.52,1.83,3.34,3.53,sides=16)
        annulus(m,1.52,1.83,8.15,8.42,sides=16)
    with part("GEN_Cage", "plate_columns", "sage", .023) as m:
        for x in (-1.76,1.76):
            for y in (-1.36,2.16):
                m.box((x-.13,y-.13,3.25),(x+.13,y+.13,8.52))
    with part("GEN_Cage", "column_mounts", "sage", 0) as m:
        for x in (-1.76,1.76):
            for y in (-1.36,2.16):
                m.box((x-.26,y-.18,3.35),(x+.26,y+.18,3.65))
                m.box((x-.26,y-.18,8.12),(x+.26,y+.18,8.42))
    with part("GEN_Cage", "window_retainers", "charcoal", 0) as m:
        # Rear and left observation windows; front and right are service apertures.
        for x in (-1.58,1.58):
            m.box((x-.06,2.1,3.55),(x+.06,2.22,8.15))
        for z in (3.55,8.03):
            m.box((-1.64,2.1,z),(1.64,2.22,z+.12))
        for y in (-1.18,1.98):
            m.box((-1.82,y-.06,3.55),(-1.7,y+.06,8.15))
        for z in (3.55,8.03):
            m.box((-1.82,-1.24,z),(-1.7,2.04,z+.12))
    with part("GEN_Cage", "flange_fasteners", "ivory", 0) as m:
        for z in (3.33,8.6):
            for k in range(8):
                a=k*math.tau/8
                bolt(m,(2.24*math.cos(a),.4+2.24*math.sin(a),z),radius=.085)
    with part("GEN_Glass", "inset_windows", "black", 0) as m:
        m.box((-1.57,2.13,3.67),(1.57,2.16,8.03))
        m.box((-1.78,-1.17,3.67),(-1.75,1.97,8.03))
    with part("GEN_Core_Glow", "plasma_cartridge", "cyan", 0) as m:
        # A faceted luminous column, physically seated in lower and upper sockets.
        levels=[(3.46,.72),(3.95,1.02),(6.95,1.02),(7.9,.73),(8.27,.57)]
        verts=[]
        for z,r in levels:
            verts.extend((r*math.cos(k*math.tau/10),.4+r*math.sin(k*math.tau/10),z) for k in range(10))
        faces=[tuple(range(9,-1,-1))]
        for i in range(len(levels)-1):
            for k in range(10):
                j=(k+1)%10
                faces.append((i*10+k,i*10+j,(i+1)*10+j,(i+1)*10+k))
        faces.append(tuple((len(levels)-1)*10+k for k in range(10)))
        add_mesh(m,verts,faces)
    with part("GEN_Cage", "induction_collars", "charcoal", 0) as m:
        for z in (3.48,7.98):
            annulus(m,.72,1.22,z,z+.17,sides=16)
        # Thin vertical electrical spines leave the plasma readable on a phone.
        for a in (math.radians(35),math.radians(145)):
            x,y=1.05*math.cos(a),.4+1.05*math.sin(a)
            m.cyl((x,y,4),(x,y,7.9),.07,sides=6)


def build_emitter():
    with part("GEN_Emitter", "ring_mount", "charcoal", .02) as m:
        for x in (-1.76,1.76):
            for y in (-1.36,2.16):
                m.box((x-.15,y-.15,8.5),(x+.15,y+.15,9.4))
        m.cyl((0,.4,8.22),(0,.4,9.6),.62,sides=12)
    with part("GEN_Emitter", "pressed_reflector", "sand", 0) as m:
        annulus(m,1.05,3.26,9.02,9.16,sides=24,rise=.58)
        annulus(m,3.07,3.36,9.57,9.78,sides=24)
    with part("GEN_Emitter", "radial_seams", "steel", 0) as m:
        for k in range(8):
            a=k*math.tau/8
            m.cyl((1.1*math.cos(a),.4+1.1*math.sin(a),9.19),
                  (3.2*math.cos(a),.4+3.2*math.sin(a),9.75),.035,sides=6)
            bolt(m,(3.21*math.cos(a),.4+3.21*math.sin(a),9.78),radius=.095)
    with part("GEN_Emitter", "four_focusing_vanes", "sage", .023) as m:
        prof=[(2.8,9.64),(3.14,9.64),(3.27,11.8),(2.91,11.8),(2.71,10.12)]
        for k in range(4):
            a=k*math.pi/2
            c,s=math.cos(a),math.sin(a)
            verts=[(u*c-v*s,.4+u*s+v*c,z) for v in (-.11,.11) for u,z in prof]
            n=len(prof)
            faces=[tuple(range(n-1,-1,-1)),tuple(range(n,2*n))]
            faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
            add_mesh(m,verts,faces)
    with part("GEN_Emitter", "ceramic_feed", "ivory", 0) as m:
        m.cyl((0,.4,9.58),(0,.4,10.55),.32,sides=12)
        for z in (9.68,9.91,10.14):
            m.cyl((0,.4,z),(0,.4,z+.1),.51,sides=12)
    with part("GEN_Emitter_Glow", "annular_waveguide", "cyan", 0) as m:
        annulus(m,2.72,2.86,9.64,9.72,sides=24)
        m.cyl((0,.4,10.54),(0,.4,10.82),.26,sides=12,r1=.10)


def build_controls():
    with part("GEN_Controls", "side_cabinet", "sand", .03) as m:
        m.box((2.37,-1.12,2.7),(3.55,1.45,6.45))
        m.paint("orange",(0,0,3.14),(0,0,1),.11)
    with part("GEN_Controls", "instrument_recess", "charcoal", .015) as m:
        m.box((3.55,-.94,3.82),(3.64,1.27,6.18))
        for z in (4.48,4.98,5.48):
            m.box((3.64,-.72,z-.15),(3.72,1.04,z+.15))
    for name,z in (("Low",4.48),("Medium",4.98),("Full",5.48)):
        with part("GEN_Indicator_"+name,"light_bar","cyan",0) as m:
            m.box((3.72,-.61,z-.07),(3.76,.93,z+.07))
    with part("GEN_Controls", "switch_and_mounts", "yellow", .012) as m:
        m.box((3.63,-.45,3.98),(3.8,-.19,4.24))
        m.box((3.57,1.47,4.3),(3.68,1.58,5.4))
    with part("GEN_Controls", "door_screws", "steel", 0) as m:
        for y in (-.96,1.3):
            for z in (2.92,6.26):
                bolt(m,(3.56,y,z),(1,0,0),.07)


def build_radiator():
    with part("GEN_Radiator", "support_rails", "charcoal", .02) as m:
        for x in (-2.05,2.05):
            m.box((x-.12,3.45,1.35),(x+.12,3.69,6.55))
        m.box((-2.23,3.65,2.5),(2.23,4.02,6.45))
    with part("GEN_Radiator", "frame", "sage", 0) as m:
        for x in (-2.2,2.05):
            m.box((x,3.78,2.47),(x+.15,4.18,6.57))
        for z in (2.47,6.39):
            m.box((-2.2,3.78,z),(2.2,4.18,z+.18))
    with part("GEN_Radiator", "louvers", "steel", 0) as m:
        for i in range(10):
            z=2.85+i*.34
            m.cbox((0,4.12,z),(4.05,.45,.065),Matrix.Rotation(math.radians(-22),3,"X"))
    with part("GEN_Radiator", "reservoir", "sand", 0) as m:
        m.cyl((-2.65,3.68,2.8),(-2.65,3.68,5.95),.32,sides=12)
        m.cyl((-2.65,3.68,5.95),(-2.65,3.68,6.13),.19,sides=8)


def build_piping():
    with part("GEN_Piping", "coolant_hardlines", "steel", 0) as m:
        for x in (-2.68,-2.3):
            sweep(m,[(x,3.67,5.6),(x,3.1,5.6),(x,2.75,5.3),(x,2.75,3.4),(x,2.3,3.2)],.10)
        sweep(m,[(-2.7,-1.1,2.8),(-2.7,-1.1,6.9),(-2.5,-.8,7.25),(-1.85,-.8,7.25)],.12)
    with part("GEN_Piping", "power_harness", "black", 0) as m:
        for dy in (0,.28):
            sweep(m,[(2.65,-.7+dy,3.2),(2.88,-1.8+dy,2.4),(3.35,-2.45+dy,1.8),
                     (3.5,-2.6+dy,1.75),(3.75,-1.7+dy,2.0),(3.75,-1.3+dy,2.9),
                     (3.2,-1.0+dy,3.5)],.105)
        sweep(m,[(-2.7,.8,3),(-3.5,.8,2.65),(-3.7,.8,2),(-3.7,2.7,1.6),(-2.65,3.7,3)],.14)
    with part("GEN_Piping", "hose_clamps", "ivory", 0) as m:
        for z in (4.2,6.3):
            m.box((-2.94,-1.31,z-.08),(-2.48,-.9,z+.08))
            m.box((-2.62,-1.25,z-.14),(-1.72,-1.05,z+.14))
        for z in (3.9,4.9):
            m.box((-2.88,2.55,z-.07),(-2.1,2.95,z+.07))
        for y in (1.4,2.4):
            m.box((-3.91,y-.08,1.35),(-3.48,y+.08,2.2))
    with part("GEN_Piping", "unions", "yellow", 0) as m:
        for z in (3.1,6.6):
            m.cyl((-2.7,-1.1,z),(-2.7,-1.1,z+.19),.19,sides=6)


def material_palette(name, image, emission=0, glass=False):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    nodes,links=mat.node_tree.nodes,mat.node_tree.links
    bs=nodes.get("Principled BSDF")
    tex=nodes.new("ShaderNodeTexImage")
    tex.image=image
    tex.interpolation="Closest"
    links.new(tex.outputs["Color"],bs.inputs["Base Color"])
    bs.inputs["Roughness"].default_value=.64
    bs.inputs["Metallic"].default_value=.12
    if emission:
        links.new(tex.outputs["Color"],bs.inputs["Emission Color"])
        bs.inputs["Emission Strength"].default_value=emission
        bs.inputs["Roughness"].default_value=.3
    if glass:
        bs.inputs["Roughness"].default_value=.13
        bs.inputs["Metallic"].default_value=.15
        # Smoky protective glass stays opaque and readable in a palette-only asset.
        bs.inputs["Coat Weight"].default_value=.65
    return mat


def finalize():
    image=bpy.data.images.load(str(HERE/"frontier-utility-palette.png"))
    image.pack()
    image.filepath="//frontier-utility-palette.png"
    mats={"solid":material_palette("FU_Palette",image),
          "core":material_palette("FU_Palette_CoreEmission",image,3.8),
          "glow":material_palette("FU_Palette_Emission",image,2.2),
          "glass":material_palette("FU_Palette_SmokedGlass",image,glass=True)}
    bpy.context.view_layer.update()
    dg=bpy.context.evaluated_depsgraph_get()
    for name,sources in ASSEMBLIES.items():
        bm=bmesh.new()
        for source in sources:
            ob=bpy.data.objects[source]
            me=bpy.data.meshes.new_from_object(ob.evaluated_get(dg),preserve_all_data_layers=True,depsgraph=dg)
            _palette_uvs(me)
            bm.from_mesh(me)
            bpy.data.meshes.remove(me)
        # Painted face splits can leave coincident bevel corners. Collapse only
        # sub-micron edges before triangulating; retain all palette loop UVs.
        bmesh.ops.remove_doubles(bm,verts=list(bm.verts),dist=1e-6)
        bmesh.ops.dissolve_degenerate(bm,edges=list(bm.edges),dist=1e-6)
        bmesh.ops.triangulate(bm,faces=list(bm.faces))
        me=bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        me.update()
        # Small chamfers retain hard plate shading; no weighted normal tricks.
        for p in me.polygons:
            p.use_smooth=False
            p.material_index=0
        material=mats["core" if name=="GEN_Core_Glow" else "glow" if name in GLOW else "glass" if name=="GEN_Glass" else "solid"]
        me.materials.clear()
        me.materials.append(material)
        ob=bpy.data.objects.new(name,me)
        MODEL.objects.link(ob)
        ob["role"]="emissive" if name in GLOW else "assembly"
        ob["units"]="1 Blender unit = 1 Roblox stud"
    for ob in list(BUILD.objects):
        bpy.data.objects.remove(ob,do_unlink=True)
    bpy.data.collections.remove(BUILD)
    for me in list(bpy.data.meshes):
        if me.users==0:
            bpy.data.meshes.remove(me)


def measure():
    objects=sorted(MODEL.objects,key=lambda ob:ob.name)
    coords=[ob.matrix_world@v.co for ob in objects for v in ob.data.vertices]
    lo=[min(p[a] for p in coords) for a in range(3)]
    hi=[max(p[a] for p in coords) for a in range(3)]
    dims=[hi[a]-lo[a] for a in range(3)]
    counts={ob.name:len(ob.data.polygons) for ob in objects}
    report={"bounds_min":lo,"bounds_max":hi,"dimensions":dims,
            "triangles":sum(counts.values()),"objects":counts,
            "unit":"stud","up":"+Z","front":"-Y","origin":[0,0,0]}
    print("MODEL_REPORT",json.dumps(report),flush=True)
    assert sum(counts.values())<=8000, "Triangle budget exceeded"
    assert len([o for o in objects if o.name not in GLOW]) in range(6,11)
    assert GLOW.issubset(counts)
    assert lo[2]>=-1e-6 and abs(lo[2])<1e-6
    for actual,target in zip(dims,(10,10.7,11.8)):
        assert abs(actual/target-1)<=.05, "Bounds outside tolerance"
    for ob in objects:
        assert ob.location.length<1e-6
        assert not ob.modifiers
        bad=[(p.index,len(p.vertices),p.area) for p in ob.data.polygons if len(p.vertices)!=3 or p.area<=1e-10]
        assert not bad, f"Invalid triangles in {ob.name}: {bad[:20]}"
        assert "PaletteUV" in ob.data.uv_layers
        assert all(math.isfinite(c) for v in ob.data.vertices for c in v.co)
    (HERE/"mesh-report.json").write_text(json.dumps(report,indent=2)+"\n",encoding="utf-8")
    return report


def simple_material(name,rgb,rough=.8,emit=False):
    m=bpy.data.materials.new(name)
    m.use_nodes=True
    bs=m.node_tree.nodes.get("Principled BSDF")
    bs.inputs["Base Color"].default_value=(*rgb,1)
    bs.inputs["Roughness"].default_value=rough
    if emit:
        bs.inputs["Emission Color"].default_value=(*rgb,1)
        bs.inputs["Emission Strength"].default_value=.8
    return m


def move_stage(ob):
    for col in list(ob.users_collection):
        col.objects.unlink(ob)
    STAGE.objects.link(ob)


def light(name,kind,location,energy,color,size,target=(0,0,5)):
    data=bpy.data.lights.new(name,kind)
    data.energy=energy
    data.color=color
    if kind=="AREA": data.shape="DISK";data.size=size
    elif kind=="POINT": data.shadow_soft_size=size
    else: data.angle=size
    ob=bpy.data.objects.new(name,data)
    ob.location=location
    ob.rotation_euler=(Vector(target)-ob.location).to_track_quat("-Z","Y").to_euler()
    STAGE.objects.link(ob)
    return ob


def camera(name,pos,target,scale):
    data=bpy.data.cameras.new(name)
    data.type="ORTHO"
    data.ortho_scale=scale
    data.clip_end=300
    ob=bpy.data.objects.new(name,data)
    ob.location=pos
    ob.rotation_euler=(Vector(target)-ob.location).to_track_quat("-Z","Y").to_euler()
    STAGE.objects.link(ob)
    return ob


def presentation():
    scene=bpy.context.scene
    scene.render.engine="BLENDER_EEVEE_NEXT"
    scene.eevee.taa_render_samples=64
    scene.render.resolution_percentage=100
    scene.render.image_settings.file_format="PNG"
    scene.render.image_settings.color_mode="RGBA"
    scene.render.film_transparent=False
    scene.view_settings.view_transform="AgX"
    scene.view_settings.look="AgX - Medium High Contrast"
    scene.world=scene.world or bpy.data.worlds.new("Preview_DarkSky")
    scene.world.use_nodes=True
    bg=scene.world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value=(.055,.064,.08,1)
    bg.inputs["Strength"].default_value=.4
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.012))
    ground=bpy.context.object
    ground.name="Preview_Ground"
    ground.data.materials.append(simple_material("Preview_NeutralGrey",(.145,.15,.16)))
    move_stage(ground)
    light("Preview_Sun","SUN",(8,-12,18),2.8,(1,.94,.86),.12)
    light("Preview_Fill","AREA",(6,-8,12),1750,(.73,.84,1),10)
    light("Preview_Rim","AREA",(-7,6,14),2400,(.83,.9,1),8)
    light("Preview_CoreSpill","POINT",(0,-.4,6.3),65,(.15,.8,1),1)
    bpy.ops.mesh.primitive_cube_add(size=1,location=(-7.25,.5,2.75))
    human=bpy.context.object
    human.name="Preview_HumanScale_5p5Studs"
    human.dimensions=(1.7,1.0,5.5)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    human.data.materials.append(simple_material("Preview_LightGrey",(.57,.6,.62)))
    move_stage(human)
    scene.use_nodes=True
    nodes=scene.node_tree.nodes
    nodes.clear()
    layers=nodes.new("CompositorNodeRLayers")
    glare=nodes.new("CompositorNodeGlare")
    glare.glare_type="FOG_GLOW"
    glare.quality="MEDIUM"
    glare.inputs["Threshold"].default_value=1.5
    glare.inputs["Size"].default_value=.25
    glare.inputs["Strength"].default_value=.15
    out=nodes.new("CompositorNodeComposite")
    scene.node_tree.links.new(layers.outputs["Image"],glare.inputs["Image"])
    scene.node_tree.links.new(glare.outputs["Image"],out.inputs["Image"])
    return human


def label(cam,text,width,height,top=True):
    curve=bpy.data.curves.new("Preview_Label","FONT")
    curve.body=text
    curve.size=.31 if width>18 else .27
    curve.space_character=1.1
    curve.materials.append(simple_material("Preview_Label_Ink",(.65,.71,.72),emit=True))
    ob=bpy.data.objects.new("Preview_Label",curve)
    STAGE.objects.link(ob)
    ob.parent=cam
    ob.location=(-width/2+.55,height/2-.8 if top else -height/2+.45,-12)
    return ob


def render_previews(human):
    scene=bpy.context.scene
    hero=camera("Preview_Hero",(19,-29,19),(-1.2,0,5.6),21.8)
    scene.camera=hero
    scene.render.resolution_x,scene.render.resolution_y=1600,1200
    title=label(hero,"MK1 / SHIELD GENERATOR",21.8,16.35)
    subtitle=label(hero,"5.5 STUD SCALE    /    FRONTIER UTILITY",21.8,16.35,False)
    scene.render.filepath=str(HERE/"sample-mk1-hero.png")
    bpy.ops.render.render(write_still=True)
    title.hide_render=subtitle.hide_render=True
    human.hide_render=True
    scene.render.resolution_x,scene.render.resolution_y=600,720
    scene.eevee.taa_render_samples=32
    views=[("FRONT / -Y",(0,-30,5.8),(0,0,5.8)),
           ("RIGHT / +X",(30,0,5.8),(0,0,5.8)),
           ("BACK / +Y",(0,30,5.8),(0,0,5.8)),
           ("TOP / +Z",(0,0,35),(0,0,0))]
    strips=[]
    for i,(name,pos,target) in enumerate(views):
        cam=camera("Preview_Turn_"+str(i),pos,target,15.4)
        scene.camera=cam
        title=label(cam,name,15.4*600/720,15.4)
        scene.render.filepath=str(HERE/("_turn_"+str(i)+".png"))
        bpy.ops.render.render(write_still=True)
        img=bpy.data.images.load(scene.render.filepath,check_existing=False)
        pixels=np.empty(600*720*4,dtype=np.float32)
        img.pixels.foreach_get(pixels)
        strips.append(pixels.reshape(720,600,4))
        bpy.data.images.remove(img)
        title.hide_render=True
    joined=np.concatenate(strips,axis=1).copy()
    img=bpy.data.images.new("MK1_Turn_Strip",width=2400,height=720,alpha=True)
    img.pixels.foreach_set(joined.ravel())
    img.filepath_raw=str(HERE/"sample-mk1-turn.png")
    img.file_format="PNG"
    img.save()
    bpy.data.images.remove(img)
    for i in range(4):
        (HERE/("_turn_"+str(i)+".png")).unlink()
    human.hide_render=False
    scene.camera=hero
    bpy.data.objects["Preview_Label"].hide_render=False
    subtitle.hide_render=False
    scene.render.resolution_x,scene.render.resolution_y=1600,1200
    scene.eevee.taa_render_samples=64
    scene.render.filepath=str(HERE/"sample-mk1-hero.png")


def write_readme(report):
    table="\n".join(f"| {name} | {count:,} |" for name,count in report["objects"].items())
    dims=" x ".join(f"{n:.3f}" for n in report["dimensions"])
    text=f'''# Shield Generator MK1 -- art sample

One basic camp generator for art approval: a bolted skid on four screw-jack feet,
folded ore hopper with a hazard lip, caged cyan plasma cartridge, pressed annular
emitter with four focusing vanes, three side indicator bars, rear radiator and
clamped coolant/power lines. Thin welded sections, small single-segment bevels,
and flat steel faces follow the realistic excavator sample. This is an art model,
not a runtime generator implementation. Source: `sample_mk1.py` and the user's
2026-10-19 sample brief.

## Files and rerun

```powershell
python -B 'C:\\Users\\sreek\\100-days-moon\\assets\\models\\shield-generator\\run_sample.py'
```

The launcher keeps Blender config, extension caches and temporary files inside
this folder, and logs the synchronous build to `build.log`. It invokes Blender
4.4 with `--factory-startup --background --python-exit-code 1 --python sample_mk1.py`.
The foreground process resets the scene, builds and validates the mesh, renders
`sample-mk1-hero.png` (1600 x 1200) and `sample-mk1-turn.png` (2400 x 720, front,
right, back, top), writes `mesh-report.json` and this README, and saves
`Shield_Generator.blend`. Temporary turn images are removed from this folder.
It uses Blender's bundled NumPy; no added dependencies. No FBX/GLB is exported.
The build uses only local helper copies and the local packed palette image.
Only this folder is written. The scene has an asset collection and a separate
preview collection. The 5.5-stud grey scale box appears only in the hero image.
To reopen and independently audit the saved files, run the same launcher with
`--verify`; it writes `verification.json` and `verification.log`.

## Measured asset geometry

- Dimensions X/Y/Z: **{dims} studs**.
- Minimum XYZ: `{[round(n,6) for n in report['bounds_min']]}`.
- Maximum XYZ: `{[round(n,6) for n in report['bounds_max']]}`.
- Origin of every model mesh: `(0, 0, 0)` at ground/base centre; front **-Y**, up **+Z**.
- **{report['triangles']:,} triangles**, including bevels, all five emissive objects and windows.
- {len(report['objects'])-5} solid assemblies plus the five required separate emissive objects.
- Geometry is baked and triangulated with no live modifiers; ground, scale box,
  lights, labels and cameras are excluded from asset measurements.
- Script asserts the 8,000-triangle budget, +/-5% size tolerance, Z >= 0,
  nondegenerate triangles, finite coordinates, object names, and PaletteUVs.

| Object | Triangles |
|---|---:|
{table}
| **Total** | **{report['triangles']:,}** |

Counts and bounds above are generated from the actual final meshes, not estimates.
Source: `mesh-report.json`, produced by `measure()` in `sample_mk1.py`.

## Palette and reference reuse

`mesh_kit.py` contains verbatim reusable definitions extracted from
`../stranded-excavator-05/build_excavator.py` (Mesh, material, finish, transforms).
`real_helpers.py` copies the plate, flange/offset and hose helpers from
`../stranded-excavator-05/sample_real.py`; this model uses its plate and flange
helpers. `palette_helpers.py` copies PaletteUV assignment from
`../stranded-excavator-05/export_excavator.py`. `copy_reference_helpers.py` records
the extraction; `reference-hashes.json` identifies the source files at extraction.
The reference directory is never imported or written during ordinary reruns.

The copied `frontier-utility-palette.png` is packed in the blend. Every model face
uses its tile through PaletteUV, with the same ivory/sage/sand/charcoal/steel/
yellow/orange/cyan palette. Solid geometry uses FU_Palette; emissive objects use
palette-fed emission materials. Smoked observation panes use the black palette
tile with a glossy coat (opaque palette glass, not transparent transmission).
Front/right service apertures remain open so the energy column is legible.

## Extension plan for levels 2-5

Keep GEN_Base and its four capped deck sockets at X +/-3.55, Y +/-2.95, Z 1.5.
Higher levels can bolt capacitor banks/extra radiators onto those sockets, add
cage armor, and replace/add focusing vanes on the emitter flange. Retain the
same ground origin, front hopper entry, core centre `(0, 0.4)`, and indicator
object names. Those later levels are not built here. Source: the socket, cage,
and emitter geometry in `sample_mk1.py`.

## Review limits

This is the unweathered palette look used for the excavator's real-flat previews.
No baked wear, game collision mesh, LOD, imported material settings, or runtime
fuel/VFX bindings are supplied. The headless renders establish shape and palette;
actual phone/game readability and the human's art approval remain pending.
The render's local cyan spill light and restrained compositor glow are preview
lighting, not an exported Roblox effect. No Studio work was performed.

Host caveat: Blender 4.4.3 prints two `Unable to delete file` messages at shutdown
after saving all outputs, while returning exit code 0. They also occur with the
compositor disabled. The independent saved-file audit passes without warnings;
the cause of these renderer shutdown cleanup messages remains unconfirmed.
Sources: `build.log`, `verification.log`, and `verification.json`.
'''
    (HERE/"README.md").write_text(text,encoding="utf-8")


def main():
    global BUILD,MODEL,STAGE
    ASSEMBLIES.clear()
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene=bpy.context.scene
    scene.unit_settings.system="NONE"
    scene.unit_settings.scale_length=1.0
    bpy.context.preferences.filepaths.save_version=0
    BUILD=collection("_Build")
    MODEL=collection(ASSET)
    STAGE=collection("Preview_Only")
    build_base()
    build_housing()
    build_hatch()
    build_cage()
    build_emitter()
    build_controls()
    build_radiator()
    build_piping()
    finalize()
    report=measure()
    human=presentation()
    render_previews(human)
    bpy.context.view_layer.objects.active=bpy.data.objects["GEN_Base"]
    bpy.ops.object.select_all(action="DESELECT")
    for ob in MODEL.objects:
        ob.select_set(True)
    scene["asset_contract"]="1 unit = 1 stud; front -Y; Z up; ground origin"
    scene["preview_only_collection"]="Preview_Only"
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/"Shield_Generator.blend"))
    write_readme(report)
    print(f"MK1 COMPLETE in {time.perf_counter()-START:.1f}s",flush=True)


if __name__=="__main__":
    main()
