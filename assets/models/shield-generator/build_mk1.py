"""Deterministic MK1 reference reconstruction. Blender 4.4, headless only.

Run through run_mk1.py to confine Blender temp/config writes to this directory.
--quick: 640px, 16 samples. --geometry-only: skip rendered evidence.
"""
MODEL_SCALE = 1.0  # Uniform scale. At 1.0: 1 Blender unit = 1 Roblox stud.
MODEL_DEPTH = 7.19  # Pass 2 reviewer override: side profiles govern depth.

import sys
sys.dont_write_bytecode=True
import math
import json
import hashlib
from pathlib import Path
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
import gen_kit as k

REF=HERE.parent.parent/'concepts'/'shield-generator-2026-10-19'
QUICK='--quick' in sys.argv
LOW_MEMORY='--low-memory' in sys.argv
PREVIEW_ONLY='--compare-only' in sys.argv
LEGACY_CAMERAS='--legacy-cameras' in sys.argv
RES=640 if QUICK else 1000
SAMPLES=16 if QUICK else (128 if LOW_MEMORY else 48)
VIEWS=('front','back','left','right','top','three-quarter')
EVIDENCE=HERE/'pass2-fixed-camera' if LEGACY_CAMERAS else HERE
EVIDENCE.mkdir(exist_ok=True)
FLAP_OPEN_DEGREES=30  # 35 degrees intersects the revised thick plinth.
IDENT=((1,0,0),(0,1,0),(0,0,1))
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.preferences.filepaths.save_version=0
scene=bpy.context.scene
scene.unit_settings.system='NONE'
scene.unit_settings.scale_length=1
scene['AxisConvention']='Right +X; front -Y; up +Z. One Blender unit = one stud.'
scene['MODEL_SCALE']=MODEL_SCALE
asset=k.make_collection('MK1')
preview=k.make_collection('MK1_Preview')

# Sample lit mid-tones from the authoritative master, not prompt colour targets.
# Rectangles are [x0,y0,x1,y1] in the original 1254px image, origin top left.
samples={
 'Sage':('SmoothPlastic',(233,720,256,740)),
 'Sand':('SmoothPlastic',(456,154,520,187)),
 'Charcoal':('SmoothPlastic',(593,237,624,268)),
 'Yellow':('SmoothPlastic',(300,830,310,870)),
 'Orange':('SmoothPlastic',(169,803,189,813)),
 'Bolts':('Metal',(547,232,562,249)),
 'PanelFasteners':('Metal',(404,157,413,169)),
 'Collars':('Metal',(932,451,949,466)),
 'Steel':('Metal',(932,451,949,466)),
 'Cyan':('Neon',(539,365,584,449)),
 'Recess':('SmoothPlastic',(424,793,456,823)),
}
ref_image=k.load_image(REF/'view-three-quarter.png')
palette={'source':'../../concepts/shield-generator-2026-10-19/view-three-quarter.png',
         'sampling':'Median sRGB of a lit mid-tone patch; no textures. Coordinates top-left pixels.',
         'materials':{}}
materials={}
for name,(roblox,rect) in samples.items():
    x0,y0,x1,y1=rect
    rgb=np.median(ref_image[y0:y1,x0:x1,:3].reshape(-1,3),axis=0).astype(int)
    hex_color='#'+''.join(f'{v:02X}' for v in rgb)
    palette['materials'][name]={'srgb_hex':hex_color,'RobloxMaterial':roblox,'sample_rect_px':rect}
    materials[name]=k.material(name,hex_color,roblox,.12 if roblox=='Neon' else 0)
    if roblox=='Neon':
        bs=materials[name].node_tree.nodes.get('Principled BSDF')
        bs.inputs['Coat Weight'].default_value=.65
        bs.inputs['Coat Roughness'].default_value=.10
if not PREVIEW_ONLY: k.write_json(HERE/'palette.json',palette)

meshes={}
def part(name,color):
    name='GEN_'+name
    meshes[name]=k.Mesh(name,materials[color],asset)
    return meshes[name]

def panel(mesh,outline,origin,basis=IDENT,thickness=.07,bevel=.02):
    u,v,n=map(Vector,basis)
    origin=Vector(origin)
    cx=sum(p[0] for p in outline)/len(outline); cy=sum(p[1] for p in outline)/len(outline)
    rows=[]
    layers=((0,0),(thickness,0)) if bevel<=.005 else ((0,bevel),(bevel,0),(thickness-bevel,0),(thickness,bevel))
    for d,inset in layers:
        rows.append([origin+u*(x+math.copysign(inset,cx-x) if x!=cx else x)+
                     v*(y+math.copysign(inset,cy-y) if y!=cy else y)+n*d for x,y in outline])
    mesh.loft(rows)

def rect(w,h,c=.06):
    return k.chamfer_outline(-w/2,w/2,-h/2,h/2,c)

def point(origin,basis,x=0,y=0,z=0):
    return Vector(origin)+Vector(basis[0])*x+Vector(basis[1])*y+Vector(basis[2])*z

FRONT=((1,0,0),(0,.228771,.973480),(0,-.973480,.228771))
HOUSING=((1,0,0),(0,.100179,.994969),(0,-.994969,.100179))
REAR=((-1,0,0),(0,-.317,.948),(0,.948,.317))
def fy(z): return -2.78+.10*z
def outer_fy(z): return -2.68+(z-1.0)*(1.022/4.35)
def hy(z): return -2.318+(z-3.85)*(.440/4.37)
def by(z): return 2.645-(2.645-1.48)*(z-1.0)/(5.35-1.0)

# Thick slab and chamfered foot nests, measured from the front and side views.
plinth=part('Plinth_Charcoal','Charcoal')
plinth.chamfered_prism([(0,4.72,-3.40,3.40,1.48),(.84,4.72,-3.40,3.40,1.48),(.96,4.66,-3.34,3.34,1.42),
                        (1.02,4.57,-3.25,3.25,1.38)])
feet=part('Feet_Charcoal','Charcoal')
yellowbolts=part('FootBolts_Yellow','Yellow')
washers=part('FastenerSeats_Charcoal','Charcoal')
for x in (-4.28,4.28):
    for y in (-2.815,2.815):
        rings=[]
        for z,w,d,c in ((0,.72,.78,.19),(.50,.66,.69,.18),(.65,.55,.57,.15)):
            rings.append([(xx,yy,z) for xx,yy in k.chamfer_outline(x-w,x+w,y-d,y+d,c)])
        feet.loft(rings)
        sign=math.copysign(1,y)
        # Continuous mitred pocket rim: a high inboard wall slopes down to
        # the outer toe. Avoid the intersecting box/prism joints from pass 2.
        pocket=[]
        for w,d,c,dz in ((.65,.68,.18,-.08),(.63,.65,.17,0),
                         (.59,.61,.15,.035),(.45,.46,.12,.035),(.43,.44,.11,-.08)):
            pocket.append([(x+dx,y+sign*dy,.69+.34*(.61-dy)/1.22+dz)
                           for dx,dy in k.chamfer_outline(-w,w,-d,d,c)])
        feet.loft(pocket+[pocket[0]],cap=False)
        washers.cylinder((x,y,.68),.245,.06,sides=12)
        yellowbolts.cylinder((x,y,.80),.222,.20,sides=6,bevel=.025)

# Sage shell, with lowered centre-front saddle supporting the reactor casing.
body=part('Body_Sage','Sage')
bottom=[(-4.36,fy(1),1),(-2.12,fy(1),1),(2.12,fy(1),1),(4.36,fy(1),1),
        (4.60,-2.44,1),(4.60,2.13,1),(4.08,by(1),1),(2.12,by(1),1),(-2.12,by(1),1),(-4.08,by(1),1),
        (-4.60,2.13,1),(-4.60,-2.44,1)]
top=[(-3.62,-1.658,5.35),(-2.63,outer_fy(3.85),3.85),(2.63,outer_fy(3.85),3.85),(3.62,-1.658,5.35),
     (3.82,-1.46,5.35),(3.82,1.24,5.35),(3.58,by(5.35),5.35),(2.63,by(4.30),4.30),(-2.63,by(4.30),4.30),(-3.58,by(5.35),5.35),
     (-3.82,1.24,5.35),(-3.82,-1.46,5.35)]
# Outer front panels share one flat plane; the central intake panel steps
# forward at the saddle instead of twisting both vent-bearing outer panels.
center_left=(-2.63,fy(3.85),3.85); center_right=(2.63,fy(3.85),3.85)
for i in range(len(bottom)):
    j=(i+1)%len(bottom)
    ends=(center_right,center_left) if i==1 else (top[j],top[i])
    body.add([bottom[i],bottom[j],*ends],[(0,1,2,3)])
body.add([bottom[1],center_left,top[1]],[(0,1,2)])
body.add([bottom[2],top[2],center_right],[(0,1,2)])
body.add([center_left,center_right,top[2],top[1]],[(0,1,2,3)])
# Keep the orange band and seam strips on a planar rear surface. Independently
# interpolating a twisted quad causes the paint to intersect its triangles.
rear_plane_error=max(abs(p[1]-by(p[2])) for row in (bottom,top) for p in row[6:10])
assert rear_plane_error<1e-6,rear_plane_error
body.add(bottom,[tuple(reversed(range(len(bottom))))])
# Real casing opening: a ring of shoulder surfaces, not one nonplanar cap
# stretching through the sand housing and occluding its rear/front panels.
inner=[(-2.32,-1.658,5.35),(-2.45,-2.14,3.85),(2.45,-2.14,3.85),(2.32,-1.658,5.35),
       (2.32,-1.46,5.35),(2.32,1.24,5.35),(2.32,1.48,5.35),(2.45,1.47,4.30),(-2.45,1.47,4.30),
       (-2.32,1.48,5.35),(-2.32,1.24,5.35),(-2.32,-1.46,5.35)]
for i in range(len(top)):
    if i==1: continue
    j=(i+1)%len(top)
    body.add([top[i],top[j],inner[j],inner[i]],[(0,1,2,3)])
# Raised, flared shoulder band. Its mitred end faces stay the same colour.
shoulders=part('Shoulders_Sage','Sage')
for s in (-1,1):
    outline=[(s*2.30,-1.66),(s*3.60,-1.66),(s*3.78,-1.46),(s*3.78,1.24),
             (s*3.56,1.46),(s*2.30,1.46)]
    if s<0: outline.reverse()
    # Raised top avoids coplanar overlap with the shell. The lower flared ring
    # reproduces the visible shoulder break in both side references.
    flared=[(x+math.copysign(.10,x) if abs(x)>3.5 else x,y*1.10) for x,y in outline]
    shoulders.loft([[(x,y,4.95) for x,y in flared],
                    [(x,y,5.29) for x,y in outline],
                    [(x,y,5.37) for x,y in outline]])
# Sage step closes the casing bottom chamfer against its supporting shell.
shoulders.chamfered_prism([(3.82,2.66,-2.43,-1.91,.16),(3.89,2.55,-2.35,-1.96,.12),(3.93,2.48,-2.29,-2.00,.10)])

# Orange paint follows the shell; final paint is clipped to beveled triangles below.
stripe=part('Stripe_Orange','Orange')
def interpolate_shell(z):
    return [(b[0]+(t[0]-b[0])*(z-b[2])/(t[2]-b[2]),
             b[1]+(t[1]-b[1])*(z-b[2])/(t[2]-b[2]),z) for b,t in zip(bottom,top)]
stripe_rows=[interpolate_shell(z) for z in (1.45,1.85)]
for row in stripe_rows:
    for i,(x,y,z) in enumerate(row): row[i]=(x*1.002,y*1.002,z)
for i in range(len(bottom)):
    j=(i+1)%len(bottom)
    stripe.add([stripe_rows[0][i],stripe_rows[0][j],stripe_rows[1][j],stripe_rows[1][i]],[(0,1,2,3)])
# Sand reactor wedge. A closed six-sided tapered housing follows side-view depth.
housing=part('Housing_Sand','Sand')
lower=[(-2.58,hy(3.85),3.85),(2.58,hy(3.85),3.85),(2.58,1.588,4.30),(-2.58,1.588,4.30)]
upper=[(-1.87,hy(8.22),8.22),(1.87,hy(8.22),8.22),(1.87,.584,8.22),(-1.87,.584,8.22)]
# Use edge bevel in actual geometry, not a smooth subdivision surface.
housing.loft([lower,upper])
housing_obj=housing.finish(scale=MODEL_SCALE)
weights=housing_obj.data.attributes.new('bevel_weight_edge','FLOAT','EDGE')
for ed in housing_obj.data.edges:
    weights.data[ed.index].value=.42 if max(housing_obj.data.vertices[i].co.z for i in ed.vertices)<4.4*MODEL_SCALE else 1.0
bevel=housing_obj.modifiers.new('Casing edge chamfer','BEVEL'); bevel.limit_method='WEIGHT'; bevel.width=.24*MODEL_SCALE; bevel.segments=2
bpy.context.view_layer.objects.active=housing_obj
bpy.ops.object.modifier_apply(modifier=bevel.name)

paneltrim=part('PanelGaps_Charcoal','Charcoal')
panels=part('ServicePanels_Sage','Sage')
slots=part('VentSlots_Recess','Recess')
smallbolts=part('PanelBolts_Metal','PanelFasteners')
def bolt(center,axis,r=.09,depth=.065,sides=6,mesh=smallbolts):
    mesh.cylinder(center,r,depth,axis=axis,sides=sides,bevel=.012,bevel_back=False)

# Front-left: 3 slots, 4 screws. Front-right: one screw on plain sage; no separate service cover.
vent_center=(-3.46,outer_fy(3.90)-.018,3.90)
VENT=((1,-.0141,-.06),(.17,.228771,.973480),FRONT[2])
panel(paneltrim,rect(1.18,1.86),vent_center,VENT,.023,.008)
panel(panels,rect(1.12,1.80),point(vent_center,VENT,z=.019),VENT,.045,.02)
for z in (-.40,0,.40):
    panel(slots,rect(.77,.145,.023),point(vent_center,VENT,y=z,z=.067),VENT,.012,.003)
for x in (-.42,.42):
    for z in (-.72,.72): bolt(point(vent_center,VENT,x,z,.083),FRONT[2],.068,.04)
plain_center=(3.27,outer_fy(3.25)-.020,3.25)
bolt(point(plain_center,FRONT,.38,1.32,.075),FRONT[2],.085)

# Side grille panels: four slots and four bolts per side.
for s in (-1,1):
    sidebasis=((0,s,0),(-s*.173,0,.985),(s*.985,0,.173))
    center=(s*4.15,.226,3.57)
    panel(paneltrim,rect(2.35,2.44,.10),center,sidebasis,.025,.008)
    panel(panels,rect(2.29,2.38,.09),point(center,sidebasis,z=.024),sidebasis,.045,.018)
    for z in (-.65,-.22,.22,.65):
        panel(slots,rect(1.65,.18,.025),point(center,sidebasis,y=z,z=.071),sidebasis,.012,.003)
    for y in (-.94,.94):
        for z in (-1.00,1.00): bolt(point(center,sidebasis,y,z,.09),sidebasis[2],.085)

# Rear service door and four fasteners. Rear stripe remains uninterrupted.
REAR=((-1,0,0),(0,-.25867,.96597),(0,.96597,.25867))
rearcenter=(0,by(2.95)+.02,2.95)
panel(paneltrim,rect(4.8,2.20,.10),rearcenter,REAR,.022,.005)
panel(panels,rect(4.73,2.13,.09),point(rearcenter,REAR,z=.022),REAR,.045,.018)
for x in (-2.10,2.10):
    for z in (-.81,.81): bolt(point(rearcenter,REAR,x,z,.10),REAR[2],.105)

# Sparse seam strips on existing panel boundaries (no invented equipment).
seams=part('Seams_Charcoal','Charcoal')
for x in (-2.13,2.13):
    a=(x,fy(1.03)-.01,1.03); b=(x,fy(3.72)-.01,3.72)
    seams.hose([a,b],.012,4)
for s in (-1,1):
    # Rear cover's vertical side seams.
    a=(s*3.12,by(.95)+.018,.95); b=(s*3.12,by(5.03)+.018,5.03)
    seams.hose([a,b],.012,4)

# Housing seam strips and front/back/side corner fasteners.
sandtrim=part('HousingSeams_Sand','Sand')
for x,z in ((-1.71,7.86),(1.71,7.86),(-2.41,4.15),(2.41,4.15)):
    bolt((x,hy(z)-.035,z),HOUSING[2],.092)
# The rear's central sand cover extends below the side-shell shoulder.
rear_sand_basis=((-1,0,0),(0,-.2481,.9687),(0,.9687,.2481))
rear_sand_center=(0,1.086,6.26)
for x,z in ((-1.65,1.65),(1.65,1.65),(-2.31,-1.65),(2.31,-1.65)):
    p=point(rear_sand_center,rear_sand_basis,x,z,.03)
    p.y=1.588+(p.z-4.30)*(.584-1.588)/(8.22-4.30)+.035
    bolt(p,rear_sand_basis[2],.095)
for s in (-1,1):
    def side_x(y,z):
        bottom_z=3.85+.45*(y+2.318)/3.906
        return 2.58-.71*(z-bottom_z)/(8.22-bottom_z)
    for y in (-1.65,.25):
        bolt((s*(side_x(y,7.85)+.030),y,7.85),(s*.987,0,.161),.095)
    # Narrow rear vertical seams; sand edge beside a dark joint line.
    seams.hose([point(rear_sand_center,rear_sand_basis,s*1.38,1.97,.015),point(rear_sand_center,rear_sand_basis,s*2.07,-1.98,.015)],.010,4)
    seams.hose([(s*(side_x(hy(z)+.28,z)+.008),hy(z)+.28,z) for z in (4.05,8.05)],.009,4)

# Ring mounting tabs, separate rotating/removable bezel, trim and luminous dome.
ringcenter=Vector((0,hy(5.88)-.05,5.88))
tabs=part('BezelMount_Sand','Sand')
panel(tabs,[(-.80,-1.82),(.80,-1.82),(.92,-1.66),(.92,1.65),(.72,1.86),(-.72,1.86),(-.92,1.65),(-.92,-1.66)],
      ringcenter,HOUSING,.06,.025)
bezel=part('Anim_Bezel_Charcoal','Charcoal')
bezel.ring(ringcenter,[(1.24,.07),(1.77,.07),(1.82,.115),(1.82,.25),(1.78,.30),(1.25,.30),(1.24,.265)],HOUSING,48)
bezelbolts=part('BezelBolts_Metal','Bolts')
for i in range(6):
    a=math.pi/2+i*math.tau/6
    bolt(point(ringcenter,HOUSING,1.56*math.cos(a),1.56*math.sin(a),.37),HOUSING[2],.18,.15,6,bezelbolts)
rim=part('CoreRim_Metal','Steel')
rim.ring(ringcenter,[(1.09,.15),(1.255,.25),(1.255,.275),(1.15,.29),(1.09,.23)],HOUSING,48)
core=part('Anim_Core_Neon','Cyan')
corecenter=point(ringcenter,HOUSING,z=.16)
core.dome(corecenter,1.09,.27,HOUSING,48,7)
core_pivot=point(corecenter,HOUSING,z=.27*math.sin(math.pi/2-.015)/2)

# Emitter cap: chamfered rectangular bar with inset cyan strip on front only.
cap=part('EmitterCap_Charcoal','Charcoal')
cap.chamfered_prism([(8.22,1.60,-1.85,-.06,.12),(8.72,1.53,-1.79,-.11,.12),(8.81,1.48,-1.74,-.16,.12),
                     (8.85,1.41,-1.67,-.23,.12)])
capfront=((1,0,0),(0,0,1),(0,-1,0))
panel(slots,rect(2.57,.29,.025),(0,-1.854,8.49),capfront,.015,.005)
# Shallow lower-edge relief visible on the rear and both side references.
notch=[(-.46,0),(.46,0),(.40,.055),(-.40,.055)]
panel(slots,notch,(0,-.061,8.225),((-1,0,0),(0,-.10,.995),(0,.995,.10)),.008,0)
for s in (-1,1):
    panel(slots,[(-.28,0),(.28,0),(.24,.045),(-.24,.045)],
          (s*1.601,-.94,8.225),((0,s,0),(-s*.139,0,.990),(s*.990,0,.139)),.008,0)
strip=part('Anim_EmitterStrip_Neon','Cyan')
stripcenter=(0,-1.877,8.49)
strip.box(stripcenter,(2.40,.035,.15),.018)

# Mirrored hoses bow in the X/Z plane, each with two steel collars and sockets.
hoses=part('Hoses_Charcoal','Charcoal')
sockets=part('HoseSockets_Charcoal','Charcoal')
collars=part('HoseCollars_Metal','Collars')
for s in (-1,1):
    p0=(s*3.25,-.69,5.60); p1=(s*3.25,-.69,6.45)
    p2=(s*2.73,-.69,7.08); p3=(s*2.07,-.69,7.40)
    path=k.cubic_bezier(p0,p1,p2,p3,12)
    hoses.hose(path,.29,12)
    sockets.box((s*3.25,-.69,5.48),(.86,.80,.26),.08,segments=2)
    collars.cylinder((s*3.25,-.69,5.69),.34,.21,sides=12,bevel=.025)
    upper_axis=Vector((s*.76,0,-.65))
    sockets.box((s*2.13,-.69,7.43),(.20,.70,.58),.065,segments=2)
    sockets.cylinder((s*2.24,-.69,7.34),.32,.38,upper_axis,10,.025)
    collars.cylinder((s*2.45,-.69,7.16),.34,.23,upper_axis,12,.025)

# Projecting intake hood, jambs and safety guards. The tray pivots at its back edge.
intake=part('IntakeHood_Sand','Sand')
intake.loft([[(-1.58,-3.35,2.66),(1.58,-3.35,2.66),(1.58,-2.54,2.66),(-1.58,-2.54,2.66)],
             [(-1.53,-3.35,2.93),(1.53,-3.35,2.93),(1.43,-2.54,3.24),(-1.43,-2.54,3.24)]])
intake.bevel_edges(.12,2)
for x in (-1.46,1.46): intake.box((x,-2.90,2.20),(.13,.69,1.07),.025)
opening=part('Intake_Recess','Recess')
opening.box((0,-2.70,2.25),(2.80,.05,1.16),.015)
guards=part('Guards_Yellow','Yellow')
for s in (-1,1):
    guards.box((s*1.81,-3.02,1.99),(.49,.62,1.95),.12,segments=2)
    bolt((s*1.81,-3.365,2.52),(0,-1,0),.098,.07)
flap=part('Anim_IntakeFlap_Charcoal','Charcoal')
flap.box((0,-3.04,1.62),(2.91,1.09,.17),.055,segments=2)
flappivot=(0,-2.495,1.62)

# Three independent neon bars and a four-screw plate, on the front-right face.
indicator=part('IndicatorPanel_Charcoal','Charcoal')
icenter=(2.67,outer_fy(2.27)-.035,2.27)
panel(indicator,rect(.67,1.20,.05),icenter,FRONT,.08,.02)
for x in (-.23,.23):
    for z in (-.48,.48): bolt(point(icenter,FRONT,x,z,.108),FRONT[2],.048,.035,8)
barcenters={}
for name,z in (('Low',-.24),('Medium',0),('Full',.24)):
    center=point(icenter,FRONT,y=z,z=.092)
    p=part('Indicator_'+name+'_Neon','Cyan')
    p.box(center,(.34,.11,.035),.012,basis=FRONT)
    barcenters['GEN_Indicator_'+name+'_Neon']=center

# One vertical seam on the plain right panel; no enclosing cover outline.
seams.hose([(x,outer_fy(z)-.015,z) for x,z in ((3.15,1.03),(3.15,3.40),(3.02,3.68),(3.02,4.72))],.012,4)

objects=[housing_obj]
motions={
 'GEN_Anim_Core_Neon':(core_pivot,HOUSING,'pulse uniform scale 1.0 to 1.08 and brightness'),
 'GEN_Anim_EmitterStrip_Neon':(stripcenter,IDENT,'pulse brightness; optional scale local X'),
 'GEN_Anim_IntakeFlap_Charcoal':(flappivot,IDENT,f'hinge 0 to +{FLAP_OPEN_DEGREES} degrees about local X; positive lowers the front edge; stop before plinth contact'),
 'GEN_Anim_Bezel_Charcoal':(ringcenter,HOUSING,'optional service removal along local Z or rotation about local Z; six bolts follow'),
}
for name,center in barcenters.items(): motions[name]=(center,FRONT,'brightness enable bottom to top with power level')
for name,mesh in meshes.items():
    if name=='GEN_Housing_Sand': continue
    if not mesh.v: continue
    pivot,basis,_=motions.get(name,((0,0,0),IDENT,''))
    objects.append(mesh.finish(pivot,basis,MODEL_SCALE))
bpy.context.view_layer.update()
# Parent bolts without moving them. Roblox should tween this sibling with bezel.
boltobj=bpy.data.objects['GEN_BezelBolts_Metal']; bezelobj=bpy.data.objects['GEN_Anim_Bezel_Charcoal']
world=boltobj.matrix_world.copy(); boltobj.parent=bezelobj; boltobj.matrix_world=world
bpy.context.view_layer.update()

# Triangulate deterministically before either exporter; one object = one material.
for obj in objects:
    bpy.context.view_layer.objects.active=obj
    bevel_widths={'GEN_Body_Sage':.22}
    if obj.name=='GEN_Body_Sage':
        # Limit the wide bevel to real outer corners. The casing opening is a
        # thin rim; beveling its boundary edges opens holes in the shoulders.
        weights=obj.data.attributes.new('bevel_weight_edge','FLOAT','EDGE')
        outer=[Vector(p)*MODEL_SCALE for p in bottom+top]
        for edge_record in obj.data.edges:
            vs=[obj.data.vertices[i].co for i in edge_record.vertices]
            is_outer=all(any((v-p).length<1e-5 for p in outer) for v in vs)
            # The shoulder lip already has its own broad chamfer. Chamfer only
            # the long exterior corners here; beveling the saddle's nonplanar
            # upper rim creates the folded triangles seen in the aborted pass.
            is_outer=is_outer and abs(vs[0].z-vs[1].z)>2*MODEL_SCALE and all(abs(v.x)>3.5*MODEL_SCALE for v in vs)
            weights.data[edge_record.index].value=1 if is_outer else 0
    if obj.name in bevel_widths:
        edge=obj.modifiers.new('Measured two-segment edge chamfer','BEVEL')
        edge.width=bevel_widths[obj.name]*MODEL_SCALE; edge.segments=2
        edge.use_clamp_overlap=True; edge.limit_method='WEIGHT'
        edge.harden_normals=True
        bpy.ops.object.modifier_apply(modifier=edge.name)
        bm=bmesh.new(); bm.from_mesh(obj.data)
        bmesh.ops.dissolve_degenerate(bm,dist=1e-6,edges=list(bm.edges))
        bm.to_mesh(obj.data); bm.free()
    for polygon in obj.data.polygons:
        polygon.use_smooth=True
    obj.data.set_sharp_from_angle(angle=math.radians(65 if obj.name in ('GEN_Hoses_Charcoal','GEN_Anim_Core_Neon') else 15))
    if obj.name not in ('GEN_Hoses_Charcoal','GEN_Anim_Core_Neon'):
        normal=obj.modifiers.new('Area weighted panel normals','WEIGHTED_NORMAL')
        normal.keep_sharp=True; normal.weight=50
        bpy.ops.object.modifier_apply(modifier=normal.name)
    mod=obj.modifiers.new('Export triangles','TRIANGULATE')
    mod.keep_custom_normals=True
    bpy.ops.object.modifier_apply(modifier=mod.name)
# Clip the body triangles against the stripe's two horizontal boundaries.
# This follows the final chamfers as well as the panel taper, without warping.
stripe_obj=bpy.data.objects['GEN_Stripe_Orange']
paint=k.Mesh('GEN_Stripe_Orange',materials['Orange'],asset)
def clip_plane(poly,value,axis,above):
    result=[]
    for a,b in zip(poly,poly[1:]+poly[:1]):
        ina=(a[axis]>=value) if above else (a[axis]<=value)
        inb=(b[axis]>=value) if above else (b[axis]<=value)
        if ina: result.append(a)
        if ina!=inb: result.append(a+(b-a)*((value-a[axis])/(b[axis]-a[axis])))
    return result
shell=bpy.data.objects['GEN_Body_Sage']
for face in shell.data.polygons:
    poly=[shell.matrix_world@shell.data.vertices[i].co for i in face.vertices]
    if max(v.z for v in poly)<1.45*MODEL_SCALE or min(v.z for v in poly)>1.85*MODEL_SCALE: continue
    poly=clip_plane(clip_plane(poly,1.45*MODEL_SCALE,2,True),1.85*MODEL_SCALE,2,False)
    # The intake is an unpainted sage assembly in front/master; no orange sliver
    # should remain below its tray. The guards mask the ends of this paint break.
    pieces=[poly] if face.normal.y>-.8 else [clip_plane(poly,-2.055*MODEL_SCALE,0,False),clip_plane(poly,2.055*MODEL_SCALE,0,True)]
    for piece in pieces:
        if len(piece)>=3:
            piece=[v+face.normal*.008*MODEL_SCALE for v in piece]
            paint.add(piece,[(0,i,i+1) for i in range(1,len(piece)-1)])
old_data=stripe_obj.data
newpaint=paint.finish()
stripe_obj.data=newpaint.data
bpy.data.objects.remove(newpaint,do_unlink=True); bpy.data.meshes.remove(old_data)
bpy.context.view_layer.update()
report=k.object_report(objects)
report.update({'axis_convention':scene['AxisConvention'],'MODEL_SCALE':MODEL_SCALE,
               'rear_shell_plane_error_studs':rear_plane_error*MODEL_SCALE,
               'construction':'Single-material meshes. Applied bevels and triangles. No textures.',
               'approved_resolutions':['Pass 2 replaces resolution 1: 10 X by 7.19 Y; mirror-averaged side landmarks override the square top view.',
                   'Indicator on front face right of intake.','Front-left vent exactly three slots on front.',
                   '10-stud overall X width; front proportions with a slightly elevated orthographic camera.'],
               'reference_front_measurement':{'silhouette_bounds_px':k.bounds2(k.reference_mask(k.load_image(REF/'view-front.png'))),
                                               'physical_model_height':8.85*MODEL_SCALE}})
report['source_sha256']={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in (HERE/'build_mk1.py',HERE/'gen_kit.py',HERE/'run_mk1.py')}
report['build_parameters']={'resolution':RES,'samples':SAMPLES,'denoising':not LOW_MEMORY,'legacy_cameras':LEGACY_CAMERAS,'flap_open_degrees':FLAP_OPEN_DEGREES}
report['pass2_construction']={'housing_bevel_studs':.24,'housing_bottom_bevel_studs':.1008,
    'body_corner_bevel_studs':.22,'hood_bevel_studs':.12,'guard_bevel_studs':.12,'large_bevel_segments':2,
    'hose_diameter_studs':.58,'bezel_outer_radius_studs':1.82,'bezel_inner_radius_studs':1.24,
    'core_radius_studs':1.09,'stripe_z_range_studs':[1.45,1.85],
    'curved_surface_normals':'Smooth dome/hose normals; area-weighted normals baked on panels and hardware.',
    'front_right_panel':'Single kinked vertical seam and one upper-right fastener, no separate cover.',
    'foot_pockets':'Continuous mitred rim sloped from inboard wall to outer toe.'}
print('MESH REPORT',json.dumps({a:report[a] for a in ('object_count','triangles','dimensions')}),flush=True)
if report['triangles']>8000:
    print('BUDGET DETAIL',json.dumps({r['name']:r['triangles'] for r in report['objects']}),flush=True)
print('DEGENERATE DETAIL',json.dumps({r['name']:r['zero_area_triangles'] for r in report['objects'] if r['zero_area_triangles']}),flush=True)
assert report['triangles']<=8000,report['triangles']
assert report['bounds_min'][2]>=-1e-6
assert abs(report['dimensions'][0]-10*MODEL_SCALE)<1e-4
assert abs(report['dimensions'][1]-MODEL_DEPTH*MODEL_SCALE)<1e-4
assert all(len(o.data.materials)==1 for o in objects)
assert all(r['zero_area_triangles']==0 for r in report['objects'])
if not PREVIEW_ONLY: k.write_json(HERE/'mesh-report.json',report)
pivots={'axis_convention':scene['AxisConvention'],
        'rest_pose':'All animation removed before blend/export; transform values are Blender local-to-world.',
        'objects':[k.pivot_record(bpy.data.objects[name],motion) for name,(_,_,motion) in motions.items()],
        'followers':{'GEN_Anim_Bezel_Charcoal':['GEN_BezelBolts_Metal']},
        'Roblox_import_note':'FBX and GLB retain node origins. Verify importer custom pivots; pivots.json is authoritative. No Studio import was performed.'}
if not PREVIEW_ONLY: k.write_json(HERE/'pivots.json',pivots)

# Neutral, soft studio presentation, kept in a distinct non-exported collection.
scene.render.engine='CYCLES'
scene.cycles.samples=SAMPLES
scene.cycles.use_denoising=not LOW_MEMORY
scene.render.resolution_x=RES; scene.render.resolution_y=RES
scene.render.resolution_percentage=100
scene.render.image_settings.file_format='PNG'; scene.render.image_settings.color_mode='RGBA'
scene.render.film_transparent=True
scene.view_settings.view_transform='Standard'
scene.view_settings.look='Medium High Contrast' if False else 'None'
scene.view_settings.exposure=0; scene.view_settings.gamma=1
scene.world=bpy.data.worlds.new('GEN_PreviewWorld')
scene.world.use_nodes=True
scene.world.node_tree.nodes['Background'].inputs['Color'].default_value=(.70,.70,.70,1)
scene.world.node_tree.nodes['Background'].inputs['Strength'].default_value=.60
for name,location,energy,size in [('Key',(-7,-10,15),1300,8),('Fill',(7,-2,10),350,7),('Rim',(0,8,13),400,6)]:
    data=bpy.data.lights.new('GEN_Light_'+name,'AREA'); data.energy=energy*MODEL_SCALE**2; data.shape='DISK'; data.size=size*MODEL_SCALE
    obj=bpy.data.objects.new(data.name,data); preview.objects.link(obj); obj.location=Vector(location)*MODEL_SCALE
    k.aim(obj,Vector((0,0,4))*MODEL_SCALE)

camera_specs={
 'front':(0,3.5,(0,0,4.42),10.50),
 'back':(180,3.5,(0,0,4.42),10.50),
 'left':(-90,2.0,(0,0,4.58),10.50),
 'right':(90,2.0,(0,0,4.58),10.50),
 'top':(0,90,(0,0,0),10.90),
 'three-quarter':(25,20.5,(0,-.1,4.20),15.00),
}
if '--legacy-cameras' in sys.argv:
    camera_specs['front']=(0,1.5,(0,0,4.42),10.50)
    camera_specs['back']=(180,1.5,(0,0,4.42),10.50)
    camera_specs['three-quarter']=(21,20.5,(0,-.1,4.20),15.00)
cameras={}
for name,(az,el,target,scale) in camera_specs.items():
    cameras[name]=k.camera(preview,name,Vector(target)*MODEL_SCALE,az,el,scale*MODEL_SCALE)

# The master has converging verticals and much more visible foot tops than roof.
# Match its perspective: ground elevation ~29deg, roof elevation ~10deg.
master_cam=cameras['three-quarter']
master_target=Vector(camera_specs['three-quarter'][2])*MODEL_SCALE
master_cam.location=master_target+(master_cam.location-master_target)*.625
master_cam.data.type='PERSP'; master_cam.data.lens=58
if '--legacy-cameras' in sys.argv:
    master_cam.data.type='ORTHO'

def render(name,path=None):
    scene.camera=cameras[name]
    scene.render.filepath=str(path or EVIDENCE/('render-'+name+'.png'))
    bpy.ops.render.render(write_still=True)

def on_gray(im):
    alpha=im[:,:,3:4].astype(float)/255
    return np.uint8(np.clip(im[:,:,:3]*alpha+196*(1-alpha),0,255))

if '--geometry-only' not in sys.argv:
    comparisons={'method':{'alignment':'Uniform bounding-box longest-dimension fit, centered; no anisotropic warp. Comparisons do not change mesh.',
                           'reference_mask':'Saturation > 0.09 OR max RGB < 112/255; fill only enclosed highlight holes <=1000 source pixels. Preserve larger hose air gaps. Soft neutral ground shadows excluded.',
                           'model_mask':'Rendered alpha > 0.5; no floor, shadows or glow in silhouette mask.',
                           'limits':'IoU measures silhouette only, not panel/detail/palette accuracy. References are generated, inconsistent projections.'},
                 'views':{},'camera_parameters':camera_specs,'source_sha256':report['source_sha256'],
                 'build_parameters':report['build_parameters']}
    for name in VIEWS:
        render(name)
        comparisons['views'][name]=k.compare(REF/('view-'+name+'.png'),EVIDENCE/('render-'+name+'.png'),EVIDENCE/('compare-'+name+'.png'),name)
        assert comparisons['views'][name]['render_not_clipped'],name+' camera clips geometry'
        print('COMPARE',name,comparisons['views'][name]['silhouette_iou'],flush=True)
    front_box=comparisons['views']['front']['reference_bounds_px']
    baseline=json.loads((HERE/'pass1'/'compare.json').read_text())
    comparisons['pass1_before']={name:baseline['views'][name]['silhouette_iou'] for name in VIEWS}
    comparisons['pass2_changes']={
        'resolution_1':'Reviewer override: overall depth 7.19, using averaged mirrored side landmarks; square top view no longer governs depth.',
        'projection':'Front/back remain orthographic, elevation1.5->3.5deg to show measured roof/foot tops; left/right/top keep pass-1 angles. Master changed from orthographic 21deg/20.5deg to perspective azimuth25deg/elevation20.5deg, distance25, lens58mm to match converging edges and different roof/foot apparent elevations.',
        'metric_caution':'Front/back/three-quarter changes include camera correction as well as geometry; fixed-camera control retained separately; raw pass-1 and pass-2 scores are both retained. No mask dilation or nonuniform image warp.',
        'depth_studs':MODEL_DEPTH,'width_studs':10.0,'height_studs':8.85}
    comparisons['camera_projection']={name:('perspective, 58mm, distance25' if name=='three-quarter' and '--legacy-cameras' not in sys.argv else 'orthographic') for name in VIEWS}
    comparisons['legacy_camera_control']='--legacy-cameras' in sys.argv
    if LEGACY_CAMERAS:
        comparisons['pass2_changes']['projection']='All six cameras retain their original pass-1 orthographic angles and framing. Geometry-only control.'
        comparisons['pass2_changes']['metric_caution']='Geometry-only control; no camera/projection change from pass 1.'
    front_aspect=(front_box[2]-front_box[0])/(front_box[3]-front_box[1])
    for name in ('left','right'):
        box=comparisons['views'][name]['reference_bounds_px']
        side_aspect=(box[2]-box[0])/(box[3]-box[1])
        implied_depth=10*side_aspect/front_aspect
        comparisons['views'][name]['side_reference_depth']={
            'reference_depth_at_front_scale_studs':round(implied_depth,4),
            'authored_depth_studs':MODEL_DEPTH,'difference_studs':round(MODEL_DEPTH-implied_depth,4)}
    comparisons['exact_reference_match']=False
    comparisons['remaining_visible_differences']=[
        'Top reference retains a square footprint; the approved 7.19-stud depth deliberately produces a shallower overhead silhouette.',
        'Three-quarter housing, shoulder and plinth projections do not register exactly; the rendered body reads slightly taller and the reference camera is only approximated.',
        'Housing chamfer bands and the stepped shoulder contour remain approximate; generated highlights do not all describe consistent planar geometry.',
        'Foot nest wall shapes, intake hood corner profiles and tray thickness differ in small details.',
        'Panel seam trajectories, screw offsets, grille proportions and some collar facets remain approximate.',
        'The single Neon core has a physical shallow dome and metal inner lip; its cyan falloff and specular highlight differ from the reference.',
        'Flat materials and soft render lighting do not reproduce reference grain, fine edge highlights or every shadow.'
    ]
    k.write_json(HERE/('pass2-fixed-camera.json' if '--legacy-cameras' in sys.argv else 'compare.json'),comparisons)
    if '--compare-only' in sys.argv:
        print('COMPARISON PREVIEW COMPLETE',flush=True)
        sys.exit(0)
    # Add a neutral floor only after saving transparent object masks. Floor and
    # soft shadows never contribute to silhouette scores or exported meshes.
    floor_mat=k.material('PreviewGray','#DBDBDB','SmoothPlastic')
    floor=k.Mesh('GEN_Preview_Ground',floor_mat,preview)
    floor.add([(-2000,-2000,0),(2000,-2000,0),(2000,2000,0),(-2000,2000,0)],[(0,1,2,3)])
    floor_obj=floor.finish(scale=MODEL_SCALE)
    for name in VIEWS:
        render(name,HERE/('beauty-'+name+'.png'))
        k.compare(REF/('view-'+name+'.png'),HERE/('beauty-'+name+'.png'),HERE/('compare-'+name+'.png'),name,
                  mask_path=HERE/('render-'+name+'.png'))
    # Six labelled rendered views, each uniformly scaled without cropping.
    tile=600
    sheet=np.full((2*(tile+55),3*tile,3),214,np.uint8)
    for i,name in enumerate(('front','back','left','right','top','three-quarter')):
        xx=(i%3)*tile; yy=(i//3)*(tile+55)
        k.label(sheet,'MK1 / '+name,xx+18,yy+18,3)
        sheet[yy+55:yy+55+tile,xx:xx+tile]=k.resize(on_gray(k.load_image(HERE/('beauty-'+name+'.png'))),tile,tile)
    k.save_png(HERE/'mk1-sheet.png',sheet)
    k.save_png(HERE/'mk1-three-quarter.png',on_gray(k.load_image(HERE/'beauty-three-quarter.png')))

    # Actual Blender keyframes, rendered at four frames, then removed.
    # Each bar gets its own material copy for independent emission animation.
    bar_objects=[bpy.data.objects['GEN_Indicator_'+n+'_Neon'] for n in ('Low','Medium','Full')]
    neonobjects=[bpy.data.objects['GEN_Anim_EmitterStrip_Neon'],*bar_objects]
    originals={obj.name:obj.data.materials[0] for obj in neonobjects}
    rest={obj.name:(obj.location.copy(),obj.rotation_euler.copy(),obj.scale.copy()) for obj in objects}
    for obj in neonobjects:
        m=obj.data.materials[0].copy(); m.name=obj.data.materials[0].name+'_Demo_'+obj.name
        obj.data.materials[0]=m
    demo_frames=(1,9,17,25)
    coreobj=bpy.data.objects['GEN_Anim_Core_Neon']; flapobj=bpy.data.objects['GEN_Anim_IntakeFlap_Charcoal']
    demo_evidence=[]
    for i,frame in enumerate(demo_frames):
        coreobj.scale=(1+i*.08/3,)*3; coreobj.keyframe_insert('scale',frame=frame)
        flapobj.rotation_euler.x=math.radians(FLAP_OPEN_DEGREES*i/3); flapobj.keyframe_insert('rotation_euler',frame=frame)
        for j,obj in enumerate(neonobjects):
            bs=obj.data.materials[0].node_tree.nodes['Principled BSDF']
            strength=.15+1.3*i/3 if j==0 else (1.2 if i>=j else 0)
            bs.inputs['Emission Strength'].default_value=strength
            bs.inputs['Emission Strength'].keyframe_insert('default_value',frame=frame)
            if j>0:
                rgb=originals[obj.name].diffuse_color
                bs.inputs['Base Color'].default_value=rgb if i>=j else (.005,.025,.025,1)
                bs.inputs['Base Color'].keyframe_insert('default_value',frame=frame)
    scene.frame_start=1; scene.frame_end=25
    anim=np.full((565,4*500,3),216,np.uint8)
    for i,frame in enumerate(demo_frames):
        scene.frame_set(frame)
        bpy.context.view_layer.update()
        demo_evidence.append({'frame':frame,'flap_angle_degrees':math.degrees(flapobj.rotation_euler.x),
                              'flap_pivot_world':list(flapobj.matrix_world.translation),
                              'core_scale':list(coreobj.scale),
                              'bar_emission':[o.data.materials[0].node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value for o in bar_objects]})
        render('three-quarter',HERE/f'anim-frame-{frame:02d}.png')
        k.label(anim,'FRAME '+str(frame)+' / '+str(round(FLAP_OPEN_DEGREES*i/3))+' DEG',i*500+12,18,2)
        anim[55:555,i*500:(i+1)*500]=k.resize(on_gray(k.load_image(HERE/f'anim-frame-{frame:02d}.png')),500,500)
    k.save_png(HERE/'anim-check.png',anim)
    for obj in objects:
        obj.animation_data_clear()
        obj.location,obj.rotation_euler,obj.scale=rest[obj.name]
    for obj in neonobjects:
        temp=obj.data.materials[0]
        temp.node_tree.animation_data_clear()
        obj.data.materials[0]=originals[obj.name]
        bpy.data.materials.remove(temp)
    for action in list(bpy.data.actions): bpy.data.actions.remove(action)
    scene.frame_set(1); scene.frame_end=250
    bpy.context.view_layer.update()
    pivots['rendered_animation_demo']=demo_evidence
    assert all(np.allclose(d['flap_pivot_world'],np.array(flappivot)*MODEL_SCALE,atol=1e-6) for d in demo_evidence)
    assert np.allclose(demo_evidence[-1]['core_scale'],[1.08]*3,atol=1e-6)
    assert abs(demo_evidence[-1]['flap_angle_degrees']-FLAP_OPEN_DEGREES)<1e-4
    k.write_json(HERE/'pivots.json',pivots)

# Save the rest pose, then export only the MK1 mesh collection.
scene.camera=cameras['three-quarter']
for obj in bpy.context.selected_objects: obj.select_set(False)
for obj in objects: obj.select_set(True)
bpy.context.view_layer.objects.active=bpy.data.objects['GEN_Body_Sage']
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'Shield_Generator_MK1.blend'))
bpy.ops.export_scene.fbx(filepath=str(HERE/'Shield_Generator_MK1.fbx'),use_selection=True,
                         object_types={'MESH'},use_mesh_modifiers=True,mesh_smooth_type='FACE',
                         bake_anim=False,add_leaf_bones=False,axis_forward='-Y',axis_up='Z',
                         apply_unit_scale=False,global_scale=1.0,path_mode='AUTO',use_custom_props=True)
bpy.ops.export_scene.gltf(filepath=str(HERE/'Shield_Generator_MK1.glb'),export_format='GLB',
                          use_selection=True,export_apply=True,export_yup=True,export_animations=False,
                          export_extras=True,export_materials='EXPORT',export_normals=True)

# Fresh scene reimports of both files. Normalize their documented axis conversion
# through Blender's own importers; compare actual geometry, names and origins.
roundtrips={}
for ext in ('fbx','glb'):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if ext=='fbx': bpy.ops.import_scene.fbx(filepath=str(HERE/f'Shield_Generator_MK1.{ext}'),use_custom_normals=True)
    else: bpy.ops.import_scene.gltf(filepath=str(HERE/f'Shield_Generator_MK1.{ext}'))
    imported=[o for o in bpy.context.scene.objects if o.type=='MESH']
    bpy.context.view_layer.update()
    r=k.object_report(imported)
    source={o['name']:o for o in report['objects']}; dest={o['name']:o for o in r['objects']}
    checks={'object_count':len(imported)==report['object_count'],'names':set(source)==set(dest),
            'total_triangles':r['triangles']==report['triangles'],
            'per_object_triangles':all(n in dest and source[n]['triangles']==dest[n]['triangles'] for n in source),
            'bounds':all(np.allclose(source[n][b],dest[n][b],atol=2e-4) for n in source for b in ('bounds_min','bounds_max')),
            'origins':all(np.allclose(source[n]['origin'],dest[n]['origin'],atol=2e-4) for n in source),
            'single_material':all(len(o.data.materials)==1 for o in imported),
            'material_names':all(source[n]['materials']==dest[n]['materials'] for n in source),
            'bezel_bolt_parent':bpy.data.objects['GEN_BezelBolts_Metal'].parent is not None and bpy.data.objects['GEN_BezelBolts_Metal'].parent.name=='GEN_Anim_Bezel_Charcoal',
            'no_actions':len(bpy.data.actions)==0}
    roundtrips[ext]={'checks':checks,'object_count':r['object_count'],'triangles':r['triangles'],
                     'dimensions':r['dimensions'],'bounds_min':r['bounds_min'],'bounds_max':r['bounds_max']}
    print('ROUNDTRIP',ext,json.dumps(roundtrips[ext]),flush=True)
    assert all(checks.values()),roundtrips[ext]
report['export_roundtrips']=roundtrips
report['export_axis_conventions']={'fbx':'Z up, -Y forward, unit scaling disabled.','glb':'glTF standard Y up. Exporter maps Blender Z up; importer restores Blender coordinates.'}
# Reopen the actual deliverable, rather than trusting the pre-save scene.
bpy.ops.wm.open_mainfile(filepath=str(HERE/'Shield_Generator_MK1.blend'))
bpy.context.view_layer.update()
saved=[o for o in bpy.data.collections['MK1'].objects if o.type=='MESH']
rest_checks={'actions_in_saved_file':len(bpy.data.actions),
             'objects_with_animation':sum(o.animation_data is not None for o in saved),
             'animated_materials':sum(m.node_tree is not None and m.node_tree.animation_data is not None for m in bpy.data.materials),
             'remaining_modifiers':sum(len(o.modifiers) for o in saved),
             'rest_matrices_match_pivots':all(np.allclose(np.array(bpy.data.objects[p['name']].matrix_world),p['rest_transform']['matrix_world'],atol=1e-6) for p in pivots['objects'])}
rest_checks['pulse_origins_at_local_geometry_centres']=all(
    np.allclose(np.array([v.co for v in bpy.data.objects[n].data.vertices]).min(0)+
                np.array([v.co for v in bpy.data.objects[n].data.vertices]).max(0),0,atol=1e-5)
    for n in ('GEN_Anim_Core_Neon','GEN_Anim_EmitterStrip_Neon',*barcenters.keys()))
assert rest_checks['actions_in_saved_file']==0 and rest_checks['objects_with_animation']==0
assert rest_checks['animated_materials']==0 and rest_checks['remaining_modifiers']==0
assert rest_checks['rest_matrices_match_pivots']
assert rest_checks['pulse_origins_at_local_geometry_centres']
report['rest_pose_checks']=rest_checks
k.write_json(HERE/'mesh-report.json',report)

# README reflects the actual measured build. Historical sample files stay intact.
if '--geometry-only' not in sys.argv:
    rows='\n'.join(f"| {name} | {comparisons['pass1_before'][name]:.6f} | {comparisons['views'][name]['silhouette_iou']:.6f} | {'PASS' if comparisons['views'][name]['passes_0_92'] else 'BELOW TARGET'} |" for name in VIEWS)
    pivot_rows='\n'.join(f"| `{p['name']}` | ({', '.join(f'{v:.6f}' for v in p['pivot_studs'])}) | {p['suggested_motion']} |" for p in pivots['objects'])
    differences='\n'.join('- '+s for s in comparisons['remaining_visible_differences'])
    conflicts='\n'.join(f"- {n.title()}: reference depth {comparisons['views'][n]['side_reference_depth']['reference_depth_at_front_scale_studs']:.3f} studs; authored {MODEL_DEPTH:.3f}." for n in ('left','right'))
    README=f'''# Shield generator MK1 - measured reconstruction

**Status: pass 2 built and export-verified; NOT an exact reference match.**
Side-profile depth replaces the earlier square footprint. All six raw silhouette
scores and remaining visible differences are listed below. Not art-approved.

## MK1 build

- Bounds: `{report['bounds_min']}` to `{report['bounds_max']}` studs.
- Dimensions: **{report['dimensions'][0]:.3f} X x {report['dimensions'][1]:.3f} Y x {report['dimensions'][2]:.3f} Z studs**.
- **{report['triangles']:,} triangles; {report['object_count']} mesh objects**, each with exactly one material.
- Collection `MK1`; model ground origin `(0,0,0)`, front `-Y`, up `+Z`.
- Two-segment large-edge bevels and applied weighted normals; small trim uses simpler chamfers.
- No textures, grime, external dependencies or game code.
- `MK1_Preview` contains cameras, area lights and a ground plane excluded from exports/reports.

Sources: `build_mk1.py`, `mesh-report.json`, `palette.json`, `pivots.json`.

## Four approved resolutions

1. **CHANGED in pass 2 by reviewer instruction:** 10 x 7.19 stud footprint.
   Left/right profiles and the master agree on a shallower body; the square top
   reference is the outlier. Mirrored side landmarks govern Y positions and
   slopes. Overhead layout is compressed to the revised depth. Width and
   front-derived height remain unchanged. The raw square-top IoU is still reported.
2. Three-bar indicator on the front face, right of the intake.
3. Front-left vent has exactly three slots on the front face. Each side vent has four.
4. Overall feet-to-feet X width is 10 studs. The reference front silhouette measures
   {front_box[2]-front_box[0]} x {front_box[3]-front_box[1]} pixels (soft shadow excluded),
   giving about {10*(front_box[3]-front_box[1])/(front_box[2]-front_box[0]):.3f} studs projected height.
   Authored physical height is 8.85 studs, rather than the preliminary 9.2 estimate.

The master is preferred over the front for other conflicts, followed by remaining
views. A single `MODEL_SCALE` at the top of `build_mk1.py` uniformly scales geometry,
origins, camera placement and lights. Source: user brief and supplied concept PNGs.

## Rebuild headlessly

```powershell
python -B assets/models/shield-generator/run_mk1.py
```

The launcher runs Blender 4.4 with `--factory-startup --background --python
build_mk1.py`; config, extension, temp and log paths stay under this folder.
`--quick` uses 640px/16 samples; the default uses 1000px/48 samples.
`--low-memory` uses 1000px/128 samples without OpenImageDenoise and four render
threads. The final evidence used {SAMPLES} samples with denoising {'on' if not LOW_MEMORY else 'off'}.
This option avoids the observed denoiser allocation failure at 98% host memory
use (296 MiB available); it preserves resolution and mesh detail. The failure
log is retained as `pass2-denoiser-failure.log`.
`--geometry-only` skips rendered evidence and therefore does not refresh the PNGs,
comparison scores or this README. The default rebuild refreshes all deliverables.

`pass1/` preserves the prior source, comparisons and reports for the before values.
`pass2-measurements.json` records manual reference landmarks and chamfer estimates.
`--quick --compare-only` renders six diagnostic comparisons without final exports.
It leaves the final mesh/pivot/palette reports alone. Use `--compare-only --legacy-cameras`
for the original-camera control; its PNGs are isolated in `pass2-fixed-camera/`.
Run `python -B assets/models/shield-generator/verify_mk1.py` after a full build.

The interrupted 23:09 log is preserved in `pass2-resume-baseline/mk1-build.log`.
It ends at the first render's sample 1/16 with no Python exception. The identical
command completed on resumption; interruption is consistent with the evidence,
but the original termination cause is not recoverable from that log.

`gen_kit.py` contains reusable beveled boxes, chamfered/tapered lofts, rings,
hoses, bolts, single-material grouping, pivot reporting, PNG sheets, masking and
IoU tools. `fit_mk1.py` is an optional read-only camera-angle diagnostic; its
silhouette-only optimum is not used to disguise mismatched detail projections.

## Comparison evidence

| View | Before IoU | After IoU | 0.92 gate |
|---|---:|---:|---|
{rows}

Sources: `compare.json`, `compare-<view>.png`, `mask-<view>.png`.
Reference is left, render is centre, 50% overlay is right. Each silhouette is
uniformly fitted by its longest dimension and centred. There is no anisotropic
warp. Transparent model masks exclude floor/shadow; reference segmentation uses
colour/darkness and fills only small highlight holes, preserving hose air gaps.
The five tracing cameras are orthographic. Front/back elevation changes from
1.5 to 3.5 degrees to match the visible hood/foot tops; side/top angles stay fixed.
`pass2-fixed-camera.json` preserves a control against all original camera angles.
The master uses
a 58mm perspective camera at distance 25, azimuth 25 degrees, elevation 20.5
degrees. Its roof and foot edges imply different apparent elevations, unlike an
orthographic image. Front/back and three-quarter scores include camera
corrections as well as geometry changes. No view clips the model. IoU measures silhouette,
not detail accuracy. The six generated references are not consistent CAD views.

{conflicts}

## Pass 2 geometry and material corrections

- Side landmarks replace blanket Y scaling, preserving circular hoses, fasteners
  and the approximately 1.76-stud emitter depth.
- Main housing chamfer: 0.24 studs, bottom 0.101; main shell corner bevel request:
  0.22 (overlap-clamped locally); hood: 0.12; guards: 0.12. Two segments on
  these edges and applied weighted normals. Manual plinth top transition spans
  0.18 studs with two segments.
  BMesh bevels explicitly use profile 0.5; Blender 4.4's default 0.0 produced
  the stepped guard/hood outlines in the interrupted pass-2 previews.
- Thick plinth rises to 1.02. Feet span 1.44 X by 1.56 Y with raised nests
  to approximately 1.10; four yellow hex bolts are exposed above the chamfered foot blocks.
  Their pocket rims are continuous mitred surfaces, replacing intersecting slabs.
- A small sage step supports the housing bottom chamfer. Front-right cover
  outline removed; one seam and one upper screw retained.
- Hose diameter 0.58, collars at both ends and chamfered square sockets.
- Bezel outer radius 1.82, inner opening 1.24-1.25; six face bolts and metal
  inner lip. The core remains one separate Neon dome, radius 1.09.
- Embedded fastener backs omit an invisible chamfer to fund the 48-sided bezel
  and dome. Dark panel screws and brighter bezel bolts use separate materials.
- Smooth radial normals preserve dome/hose curvature; flat panels retain baked
  weighted normals. Small emitter lower-edge notches match the rear/side views.
- Orange stripe spans Z 1.45-1.85, clipped to the actual beveled shell triangles
  around all faces and hidden by the intake/indicator where appropriate.

Sources: `build_mk1.py`, `gen_kit.py`, `pass2-measurements.json`, comparison PNGs.

## Remaining visible differences

{differences}

Sources: inspected comparisons and `compare.json`; these limitations are retained
instead of labelling a visual approximation exact.

## Animation-ready parts and rest pivots

| Object | Pivot XYZ, studs | Suggested motion |
|---|---|---|
{pivot_rows}

`pivots.json` includes orthonormal local axes and complete rest matrices. The
bezel's six bolts are a separate material object parented to it; in Roblox, move
that follower with the bezel. No gameplay animation or Studio work is included.

`anim-check.png` contains actual renders of keyed frames 1, 9, 17 and 25: flap
0 to {FLAP_OPEN_DEGREES} degrees, core 1.0 to 1.08, strip pulse, then low/medium/full bars enabled
in order. The blend is saved at rest after keys/actions and temporary animated
materials are removed. Reopening the saved blend verifies zero actions, no
object/material animation, no unapplied modifiers, matching rest matrices, and
centred origins for every pulse/bar object. Sources: `pivots.json`, `mesh-report.json`.
The thicker pass-2 slab intersects the old 35-degree flap travel. The demo and
suggested range now stop at {FLAP_OPEN_DEGREES} degrees; `pivot-export-check.json`
records a sampled clearance audit of every integer degree against the actual
saved plinth mesh. This is offline Blender evidence, not a Roblox runtime test.

## Exports and files

- `Shield_Generator_MK1.blend`: rest-pose authoring scene.
- `Shield_Generator_MK1.fbx`: Z up / -Y forward, applied geometry, retained nodes/origins/materials.
- `Shield_Generator_MK1.glb`: standard glTF Y-up conversion; Blender reimport restores Z-up coordinates.
- Both reimports pass object names/counts, per-object/total triangles, bounds,
  origins, material names, one material per mesh, bezel-bolt hierarchy and no actions.
- `mk1-three-quarter.png`, `mk1-sheet.png`, `compare-*.png`, `anim-check.png`: visual evidence.
- `palette.json`, `pivots.json`, `mesh-report.json`, `compare.json`: measured metadata.

The exports use one authored unit per stud; Roblox importer scale/material/custom
pivot behaviour has not been tested because this job explicitly excludes Studio.
Material names and JSON identify intended Roblox materials; interchange PBR
materials are not a native Roblox enum assignment.

## Rejected earlier sample - preserved

**REJECTED:** `sample_mk1.py`, `sample-mk1-hero.png`, `sample-mk1-turn.png`,
`Shield_Generator.blend`. They belong to the earlier cage/column/dish design and
are retained unchanged for history. `run_sample.py`, old helper copies,
`verification.json` and `build.log` also refer to that rejected sample.
Do not use their old 10 x 10.7 x 11.8 dimensions or claims for this MK1 build.

No commit, push, Studio work, src edits or docs edits were performed for this build.
'''
    (HERE/'README.md').write_text(README,encoding='utf8')
print('MK1 BUILD COMPLETE',flush=True)
