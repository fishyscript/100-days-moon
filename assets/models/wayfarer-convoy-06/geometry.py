"""Wayfarer Convoy 06: editable hard-surface art, Z-up and front -Y.

One source unit is intended to become two Roblox studs. Presentation is never
exported. No collision, sockets, gameplay behavior or Studio instances are made.
"""

from mathutils import Matrix
from math import sin, cos, pi


def panel(name, a, b, x0, x1, mat, thickness=.16):
    y0, z0 = a
    y1, z1 = b
    obj = box(name, ((x0+x1)/2, (y0+y1)/2, (z0+z1)/2),
              (x1-x0, math.hypot(y1-y0, z1-z0), thickness), mat, .025)
    obj.rotation_euler[0] = math.atan2(z1-z0, y1-y0)
    return obj


def rim_tire(name, center, radius=1.92, width=1.12, tilt=0):
    """Faceted closed tire profile with separately editable lug and hub pieces."""
    before = set(CURRENT.objects)
    # Local tire axis is X. A closed radial cross-section makes a genuine hole.
    profile = [(-width*.50, radius*.58), (-width*.56, radius*.80),
               (-width*.39, radius), (width*.39, radius),
               (width*.56, radius*.80), (width*.50, radius*.58)]
    sides = 16
    verts = [(x, r*cos(2*pi*i/sides), r*sin(2*pi*i/sides))
             for x, r in profile for i in range(sides)]
    faces = []
    for row in range(len(profile)):
        nxt = (row+1) % len(profile)
        for i in range(sides):
            j = (i+1) % sides
            faces.append((row*sides+i, row*sides+j, nxt*sides+j, nxt*sides+i))
    mesh(name+'_Tire', verts, faces, 'rubber')
    for i in range(sides):
        angle = 2*pi*i/sides
        lug = box(name+f'_Tread_{i:02}', (0, radius*cos(angle), radius*sin(angle)),
                  (width*.93, .22, radius*.39), 'dark', 0)
        lug.rotation_euler[0] = angle
    for side in (-1, 1):
        for label, rad, dep, off, material in [
            ('Rim', radius*.64, .15, width*.49, 'metal'),
            ('Ring', radius*.50, .17, width*.58, 'orange'),
            ('Hub', radius*.41, .18, width*.65, 'navy'),
            ('AxleCap', radius*.19, .20, width*.72, 'silver'),
        ]:
            obj = cyl(name+f'_{label}_{side}', (side*off,0,0), rad, dep, material, 12)
            obj.modifiers.clear()
            obj.rotation_euler[1] = pi/2
        for i in range(6):
            angle = 2*pi*i/6
            obj = cyl(name+f'_LugBolt_{side}_{i}',
                      (side*width*.77,radius*.31*cos(angle),radius*.31*sin(angle)),
                      .075, .075, 'silver', 6)
            obj.modifiers.clear()
            obj.rotation_euler[1] = pi/2
    rotation = Matrix.Rotation(tilt, 4, 'Y')
    transform = Matrix.Translation(Vector(center)) @ rotation
    for obj in set(CURRENT.objects)-before:
        obj.matrix_world = transform @ obj.matrix_world


group('Rover_Chassis')
box('Central chassis', (0,0,2.58), (7.45,17.8,.70), 'dark', .15)
box('Cabin floor foundation', (0,-.1,3.09), (8.8,18.9,.42), 'navy', .16)
box('Continuous walkable cabin floor', (0,-.1,3.32), (8.36,18.3,.18), 'metal', .03)
for x in (-3.1,3.1):
    box('Longitudinal chassis beam', (x,0,2.17), (.40,17.1,.48), 'metal', .07)
for y in (-7.2,3.2,7.3):
    box('Axle housing', (0,y,2.03), (9.2,.55,.50), 'metal', .10)
    for side in (-1,1):
        if side==1 and y==-7.2:
            continue
        beam('Suspension upper control arm', (side*3.15,y-.7,2.62),
             (side*4.85,y,2.03), .26, 'silver')
        beam('Suspension lower control arm', (side*3.15,y+.65,1.65),
             (side*4.85,y,2.03), .28, 'metal')
        beam('Orange suspension damper', (side*3.8,y-.40,3.2),
             (side*4.9,y-.35,1.77), .29, 'orange')
for x in (-2.35,2.35):
    box('Floor aisle safety stripe', (x,.8,3.425), (.10,13.6,.018), 'orange', .002)
for y in [-8+i*1.15 for i in range(15)]:
    box('Inset floor seam', (0,y,3.423), (8.0,.035,.012), 'dark', .001)

group('Rover_CabinShell')
# The near wall consists of two solids separated by a real 4.8-unit hatch.
# The shell never spans the empty aperture y=-3.8..1.0, z=3.4..8.5.
for side in (-1,1):
    spans = [(-8.65,-3.95),(1.15,8.7)] if side==1 else [(-8.65,8.7)]
    for a,b in spans:
        center=(a+b)/2
        box('Lower navy hull belt', (side*4.28,center,3.92), (.34,b-a,1.02), 'navy', .06)
        box('Ivory cabin wall', (side*4.27,center,6.35), (.28,b-a,3.93), 'ivory', .055)
        box('Orange side identity band', (side*4.44,center,4.60), (.04,b-a,.34), 'orange', .012)
        box('Lower sill rail', (side*4.46,center,3.51), (.22,b-a,.17), 'metal', .03)
    # Angular corner at the front preserves the squat rover silhouette.
    prism('Front side cheek', [(side*4.43,4.1),(side*3.9,3.65),
                              (side*3.9,5.1),(side*4.43,5.2)], -9.82,-8.45,'ivory')
    for y in (-8.50,-4.17,1.32,5.15,8.5):
        if side==1 and -3.95<y<1.15:
            continue
        box('Armor panel seam', (side*4.455,y,6.05), (.03,.045,2.50), 'metal', .005)
box('Rear cabin wall', (0,8.86,5.89), (8.66,.30,5.03), 'ivory', .12)
box('Rear bumper', (0,9.20,3.15), (9.2,.58,.66), 'dark', .10)
box('Rear lower orange stripe', (0,9.035,4.52), (8.3,.04,.38), 'orange', .01)
panel('Front lower angular nose', (-10.15,3.80),(-9.87,5.16),-4.10,4.10,'ivory',.30)
panel('Front windshield structural backing', (-9.90,5.05),(-8.54,8.28),-4.15,4.15,'dark',.18)
panel('Wide front roof brow', (-8.58,8.24),(-8.22,8.91),-4.46,4.46,'ivory',.24)
for side in (-1,1):
    beam('Front A pillar', (side*4.22,-9.96,5.10),(side*4.22,-8.60,8.37), .22,'ivory')
box('Front guard bumper', (0,-10.38,3.44), (8.75,.52,.63),'navy',.11)
for x in (-3.25,3.25):
    beam('Front bumper upright',(x,-10.67,3.19),(x,-10.59,4.70),.23,'metal')
    box('Front tow anchor',(x,-10.48,2.96),(.65,.38,.20),'orange',.04)
for x in (-1.1,1.1):
    box('Front vent recess',(x,-10.145,4.42),(1.61,.15,.30),'navy',.035)
    for i in range(5):
        box('Front vent fin',(x-.6+i*.3,-10.235,4.42),(.08,.05,.25),'metal',.01)

group('Rover_CockpitGlazing')
for a,b in [(-3.94,-.16),(.16,3.94)]:
    panel('Front deep navy windshield',(-9.943,5.35),(-8.77,8.10),a,b,'navy',.065)
    panel('Windshield cool reflection',(-9.935,5.76),(-9.01,7.96),a+.28,a+.46,'metal',.02)
beam('Windshield center mullion',(0,-10,5.20),(0,-8.66,8.28),.17,'silver')
for side in (-1,1):
    for y,length in [(-6.25,3.87),(3.04,2.75),(6.67,2.57)]:
        box('Side window rubber gasket',(side*4.447,y,7.16),(.09,length,1.69),'dark',.08)
        box('Side blue pressure glazing',(side*4.503,y,7.16),(.035,length-.24,1.44),'navy',.05)
        box('Side window reflection',(side*4.527,y-length*.22,7.25),(.013,.14,1.05),'metal',.01)
        box('Interior window inset',(side*4.106,y,7.16),(.03,length-.2,1.44),'navy',.03)
box('Rear window gasket',(0,9.04,7.18),(4.8,.07,1.40),'dark',.08)
box('Rear pressure window',(0,9.088,7.18),(4.52,.025,1.17),'navy',.06)

group('Rover_Roof')
box('Removable chamfered roof',(0,.12,8.73),(8.86,17.18,.55),'ivory',.23)
box('Roof center inset',(0,.60,9.025),(5.9,12.8,.08),'metal',.10)
for x in (-3.50,3.50):
    beam('Roof protective rail',(x,-7.1,9.22),(x,7.48,9.22),.20,'navy')
    for y in (-6.8,-.2,7.15):
        beam('Roof rail mounting foot',(x,y,8.95),(x,y,9.24),.24,'metal')
for y in (-4,3.9):
    box('Orange roof cross band',(0,y,9.081),(6.6,.28,.028),'orange',.005)
box('Roof climate equipment',(0,5.0,9.28),(3.4,2.5,.40),'navy',.12)
for x in (-1.22,-.81,-.40,.01,.42,.83,1.24):
    box('Climate module vent',(x,5,9.503),(.17,1.95,.04),'silver',.01)
for y in (-5.2,3.4):
    box('Interior roof light housing',(0,y,8.415),(1.45,1.95,.15),'dark',.05)
    box('Interior roof light lens',(0,y,8.32),(1.04,1.50,.04),'ivory',.035)

group('Rover_ExteriorDetails')
for side in (-1,1):
    for y in (-7.2,3.2,7.3):
        if side==1 and y==-7.2:
            continue
        box('Wheel arch top armor',(side*4.97,y,4.14),(1.62,3.40,.26),'navy',.10)
        for offset in (-1.61,1.61):
            guard=box('Wheel arch end guard',(side*4.97,y+offset,3.79),
                      (1.60,.24,.79),'metal',.045)
            guard.rotation_euler[0] = .35 if offset<0 else -.35
    box('Rear service radiator frame',(side*4.51,7.22,5.32),(.16,1.54,1.16),'dark',.045)
    for j in range(5):
        box('Service radiator slat',(side*4.61,7.22,4.91+j*.20),(.08,1.28,.08),'silver',.015)
for x in (-3.47,3.47):
    box('Front headlight mounting',(x,-10.008,4.96),(1.02,.28,.61),'dark',.09)
    box('Front amber headlamp',(x,-10.173,4.99),(.72,.04,.31),'amber',.035)
    box('Rear stop lamp',(x,9.11,4.88),(.71,.12,.32),'orange',.045)
for x in (-2.6,2.6):
    box('Roof front marker pod',(x,-7.79,9.08),(.80,.83,.27),'navy',.07)
    box('Roof amber marker',(x,-8.22,9.12),(.57,.035,.15),'amber',.035)
beam('Bent communications mast',(-3.25,5.8,9.22),(-3.38,5.8,11.20),.13,'metal')
beam('Bent communications mast tip',(-3.38,5.8,11.2),(-2.93,5.8,11.87),.11,'silver')
cyl('Antenna orange terminator',(-2.93,5.8,11.9),.18,.21,'orange',8)
for side in (-1,1):
    box('Side serial plaque',(side*4.52,-5.08,5.18),(.065,1.70,.70),'navy',.05)
    # Font local +Z points outward. Baseline runs along the vehicle side.
    rotation=(pi/2,0,pi/2) if side==1 else (pi/2,0,-pi/2)
    text('Vehicle number 06','06',(side*4.56,-5.57 if side==1 else -4.61,4.96),
         .58,'ivory',rotation)

# Restrained crash damage: a folded skin flap at the forward hatch corner and
# three shallow impact scars. They stay on closed body panels, outside the aisle.
def side_sheet(name, points, x0, x1, material):
    n=len(points)
    vertices=[(x,y,z) for x in (x0,x1) for y,z in points]
    faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return mesh(name,vertices,faces,material)

side_sheet('Exposed broken hatch corner backing',
           [(-4.84,8.32),(-4.16,8.28),(-4.05,7.95),(-4.24,7.61),
            (-4.04,7.24),(-4.48,7.43),(-4.66,7.91)],4.455,4.49,'dark')
beam('Bare torn hatch reinforcement',(4.54,-4.40,7.51),(4.62,-4.48,8.14),.10,'silver')
flap=mesh('Bent jagged ivory hatch skin',
    [(4.48,-4.91,8.40),(4.51,-4.19,8.36),(4.89,-4.03,8.09),
     (4.81,-4.30,7.97),(4.98,-4.38,7.72),(4.74,-4.61,7.99),
     (4.53,-4.95,8.35),(4.56,-4.22,8.31),(4.94,-4.06,8.04),
     (4.86,-4.33,7.92),(5.03,-4.41,7.67),(4.79,-4.64,7.94)],
    [(5,4,3,2,1,0),(6,7,8,9,10,11)] +
    [(i,(i+1)%6,(i+1)%6+6,i+6) for i in range(6)],'ivory')
for number,side,y,z in [(1,1,2.73,5.80),(2,1,5.32,5.16),(3,-1,4.11,5.38)]:
    scar=[(y-.56,z+.18),(y-.10,z+.045),(y+.50,z-.12),(y+.13,z-.17),
          (y-.06,z-.08),(y-.47,z+.055)]
    side_sheet(f'Impact scar {number:02}',scar,side*4.465,side*4.489,'metal')
    slash=[(y-.41,z+.11),(y+.28,z-.10),(y+.06,z-.095)]
    side_sheet(f'Impact scar dark inset {number:02}',slash,side*4.49,side*4.501,'dark')
text('Rear fleet wordmark','WAYFARER',(2.8,9.095,5.67),.63,'navy',(pi/2,0,pi))
text('Rear convoy ID','CONVOY / 06',(2.11,9.101,5.03),.26,'navy',(pi/2,0,pi))
box('Rear hitch mount',(0,9.65,2.74),(1.15,1.05,.51),'metal',.07)
beam('Snapped rover hitch',(0,10.0,2.75),(.44,11.15,2.27),.34,'dark')
box('Bright hitch fracture',(.45,11.14,2.28),(.32,.13,.31),'silver',.015)

group('Rover_WheelsLeft')
for y in (-7.2,3.2,7.3):
    rim_tire('Left wheel '+str(y),(-5.08,y,2.02))
group('Rover_WheelsRight')
for y in (3.2,7.3):
    rim_tire('Right wheel '+str(y),(5.08,y,2.02))

group('Rover_BrokenSuspension')
beam('Sheared lower front arm',(3.30,-7.73,1.9),(6.01,-7.25,1.30),.39,'metal')
beam('Bent upper front arm',(3.27,-6.66,2.9),(5.27,-7.19,2.1),.34,'silver')
beam('Damaged orange front damper',(3.66,-7.52,3.19),(5.16,-7.44,1.66),.40,'orange')
beam('Exposed broken damper piston',(5.16,-7.44,1.66),(5.87,-7.40,.96),.16,'silver')
cyl('Missing wheel brake disc',(6.10,-7.23,1.32),.62,.19,'rust',12).rotation_euler[1]=pi/2
for point in [(5.12,-7.13,2.10),(6.19,-7.21,1.31)]:
    box('Bare snapped joint',point,(.28,.28,.22),'silver',.02)
tube('Severed hydraulic line',[(4.0,-8.1,2.6),(4.9,-8.30,2.4),
      (5.4,-8.01,1.2),(6.15,-8.00,.4),(6.56,-7.76,.21)],.075,'rubber')

group('Rover_DetachedWheel')
rim_tire('Detached front right wheel',(9.33,-8.02,1.43),tilt=-.83)
beam('Detached spindle',(8.70,-8.02,1.90),(7.53,-8.18,2.41),.36,'silver')
box('Detached hub linkage',(7.50,-8.18,2.38),(.36,.66,.39),'metal',.055)
bpy.context.view_layer.update()
detached_lowest=min((obj.matrix_world@Vector(corner)).z
                    for obj in CURRENT.objects for corner in obj.bound_box)
for obj in CURRENT.objects:
    obj.location.z += .015-detached_lowest

group('Rover_HatchRamp')
for y in (-3.86,1.06):
    box('Hatch deep navy jamb',(4.24,y,5.93),(.52,.20,5.07),'navy',.04)
    box('Hatch orange jamb',(4.52,y,5.93),(.07,.13,4.90),'orange',.02)
box('Hatch lintel',(4.20,-1.40,8.57),(.63,5.21,.20),'navy',.06)
box('Hatch cyan entry light',(4.56,-1.4,8.39),(.055,1.72,.075),'cyan',.008)
box('Wide entry threshold',(4.22,-1.4,3.38),(.70,4.79,.18),'silver',.025)
# A genuine solid ramp, 4.8 wide with 4.56 clear between low edge rails.
ramp_top=(4.43,-1.4,3.38)
ramp_bottom=(11.9,-1.4,.16)
ramp_mid=(Vector(ramp_top)+Vector(ramp_bottom))/2
ramp_len=(Vector(ramp_top)-Vector(ramp_bottom)).length
ramp_angle=math.atan2(3.22,7.47)
ramp=box('Hatch broad walkable ramp',ramp_mid,(ramp_len,4.8,.17),'metal',.025)
ramp.rotation_euler[1]=ramp_angle
for y in (-3.74,.94):
    a=(4.43,y,3.47);b=(11.9,y,.25)
    beam('Ramp low orange edge rail',a,b,.13,'orange')
for step in range(13):
    t=(step+.5)/13
    x=4.43+7.47*t;z=3.38-3.22*t+.10
    strip=box('Ramp shallow grip strip',(x,-1.4,z),(.11,4.42,.035),'silver',.005)
    strip.rotation_euler[1]=ramp_angle
for y in (-3.65,.85):
    obj=cyl('Ramp hinge barrel',(4.44,y,3.37),.16,.75,'dark',12)
    obj.rotation_euler[0]=pi/2
# The door is a folded outer hatch panel held above the doorway, never in aisle.
door=box('Raised hatch canopy',(5.59,-1.40,8.95),(2.92,4.65,.19),'ivory',.07)
door.rotation_euler[1]=-.20
box('Hatch canopy outer stripe',(7.00,-1.40,9.235),(.14,4.52,.05),'orange',.008)
for y in (-3.58,.78):
    beam('Hatch lift piston',(4.50,y,7.81),(6.78,y,9.13),.13,'silver')

group('Rover_CabinInterior')
# Two forward seats; at the cockpit, the gap between their envelopes is 3.6.
for x in (-2.64,2.64):
    prefix='Driver' if x<0 else 'Navigator'
    box(prefix+' pedestal',(x,-5.50,3.85),(.82,1.15,.82),'dark',.08)
    box(prefix+' seat frame',(x,-5.50,4.30),(1.64,1.85,.20),'metal',.06)
    box(prefix+' orange seat cushion',(x,-5.58,4.49),(1.51,1.53,.29),'orange',.12)
    seat=box(prefix+' high seat back',(x,-4.67,5.45),(1.64,.30,2.06),'navy',.14)
    seat.rotation_euler[0]=-.09
    box(prefix+' headrest',(x,-4.58,6.45),(1.03,.39,.52),'dark',.12)
    for side in (-1,1):
        box(prefix+' armrest',(x+side*.85,-5.48,4.98),(.13,1.15,.15),'metal',.04)
        box(prefix+' harness',(x+side*.46,-4.85,5.57),(.105,.035,1.25),'silver',.008)
    box(prefix+' seat buckle',(x,-4.90,4.98),(.22,.08,.18),'orange',.02)
box('Sloping dashboard body',(0,-7.94,5.04),(7.52,1.27,1.10),'dark',.10)
dashboard=panel('Sloped dashboard fascia',(-7.19,5.13),(-7.83,5.74),-3.7,3.7,'metal',.08)
for i,x in enumerate((-2.68,-.88,.88,2.68)):
    panel('Dashboard screen bezel',(-7.30,5.26),(-7.67,5.61),x-.67,x+.67,'navy',.08)
    panel('Dashboard cyan screen',(-7.245,5.31),(-7.615,5.66),x-.53,x+.53,'cyan',.025)
    for j in range(3):
        box('Dashboard control button',(x-.37+j*.36,-7.164,5.23),(.15,.065,.095),
            'orange' if j==2 else 'silver',.014)
for x in (-2.64,2.64):
    beam('Control stick stalk',(x,-6.67,4.32),(x,-6.56,5.29),.13,'silver')
    box('Control stick grip',(x,-6.53,5.32),(.21,.22,.39),'navy',.045)
    for dx in (-.29,.29):
        pedal=box('Cockpit floor pedal',(x+dx,-7.06,3.69),(.33,.47,.09),'rubber',.025)
        pedal.rotation_euler[0]=-.26
# Rear bench sits against the far wall, allowing a broad path from the hatch.
box('Rear bench storage plinth',(-3.17,3.94,3.96),(1.73,5.37,1.04),'dark',.08)
box('Rear bench orange cushion',(-3.13,3.94,4.59),(1.83,5.18,.32),'orange',.10)
box('Rear bench high back',(-3.93,3.94,5.53),(.30,5.23,1.69),'navy',.09)
for y in (2.23,3.94,5.65):
    box('Bench cushion division',(-3.13,y,4.77),(1.75,.047,.02),'dark',.006)
    box('Bench stowed seat belt',(-3.66,y,5.25),(.17,.075,.95),'silver',.006)
    box('Under bench ivory storage door',(-2.285,y,4.02),(.04,1.49,.72),'ivory',.035)
    box('Under bench pull handle',(-2.24,y,4.17),(.06,.41,.095),'metal',.018)
for x in (-2.84,2.85):
    box('Rear wall tall storage locker',(x,7.75,5.53),(1.78,1.42,4.14),'metal',.11)
    box('Rear wall locker ivory door',(x,6.999,5.53),(1.58,.065,3.84),'ivory',.06)
    box('Rear locker orange top stripe',(x,6.952,6.68),(1.40,.028,.29),'orange',.01)
    box('Locker recessed latch',(x+.49,6.905,5.25),(.21,.11,.64),'navy',.035)
box('Rear emergency equipment panel',(0,8.64,5.81),(2.50,.14,2.34),'navy',.10)
box('First aid orange cover',(0,8.52,5.88),(1.38,.13,1.24),'orange',.07)
box('First aid cross horizontal',(0,8.43,5.9),(.84,.025,.24),'ivory',.008)
box('First aid cross vertical',(0,8.429,5.9),(.24,.028,.82),'ivory',.008)
text('Rear emergency label','EMERGENCY',(-.98,8.40,4.91),.22,'ivory')
for y in (-2.6,3.4):
    for side in (-1,1):
        box('Cabin wall structure rib',(side*3.97,y,6.06),(.17,.17,4.88),'metal',.028)
        # Near-side hatch remains completely clear.
        if side==1 and y==-2.6:
            bpy.data.objects.remove(bpy.context.object,do_unlink=True)
for y in (1.61,6.26):
    box('Interior utility sill',(3.88,y,4.88),(.38,1.70,.16),'metal',.04)


# Trailer is built upright locally then overturned as one rigid assembly.
group('Trailer_Shell')
trailer_shell=CURRENT
box('Trailer armored cargo floor',(0,0,1.81),(5.80,7.33,.43),'navy',.12)
box('Trailer cargo bed',(0,0,2.07),(5.49,7.05,.12),'metal',.03)
box('Trailer rear wall',(0,3.43,3.80),(5.81,.28,3.95),'ivory',.10)
box('Trailer left side wall',(-2.78,0,3.80),(.25,6.8,3.90),'ivory',.07)
box('Trailer right side wall',(2.78,0,3.80),(.25,6.8,3.90),'ivory',.07)
box('Trailer roof',(0,0,5.71),(5.82,7.12,.25),'ivory',.13)
for side in (-1,1):
    box('Trailer orange side band',(side*2.936,0,3.12),(.035,6.75,.40),'orange',.005)
    for y in (-2.86,0,2.86):
        box('Trailer dark side reinforcing rib',(side*2.957,y,3.87),(.11,.18,3.20),'metal',.025)
    box('Trailer entry jamb',(side*2.75,-3.56,3.87),(.25,.28,3.7),'dark',.05)
box('Trailer entry lintel',(0,-3.54,5.59),(5.48,.27,.34),'navy',.05)
# The ripped open loading end is an actual opening, with fractured door strips.
for x,z,height in [(-2.21,4.56,1.94),(-1.67,5.15,.86),(2.26,4.18,2.70)]:
    strip=box('Trailer torn hatch remnant',(x,-3.58,z),(.51,.18,height),'ivory',.025)
    strip.rotation_euler[0]=-.19
for x in (-2.37,2.37):
    beam('Trailer roof grab rail',(x,-2.4,5.94),(x,2.4,5.94),.14,'navy')
box('Trailer number plaque',(0,3.585,3.86),(2.82,.05,1.12),'navy',.045)
text('Trailer unit number','06 / CARGO',(1.18,3.624,3.66),.30,'ivory',(pi/2,0,pi))

group('Trailer_Undercarriage')
trailer_under=CURRENT
for x in (-1.88,1.88):
    box('Trailer undercarriage rail',(x,0,1.30),(.29,7.26,.57),'metal',.06)
for y in (-2.13,2.13):
    box('Trailer axle',(0,y,1.18),(7.12,.38,.36),'metal',.04)
    for side in (-1,1):
        rim_tire('Trailer wheel '+str(side)+' '+str(y),(side*3.16,y,1.39),1.29,.78)
        beam('Trailer shock',(side*2.01,y+.39,1.80),(side*3.08,y,1.20),.19,'orange')
for x in (-1.9,1.9):
    beam('Trailer A frame hitch',(x,-3.42,1.36),(0,-6.63,1.31),.24,'dark')
beam('Trailer snapped tow coupling',(0,-6.6,1.31),(-.43,-7.32,.92),.25,'silver')
box('Trailer coupling fracture',(-.43,-7.31,.92),(.38,.17,.21),'rust',.015)

trailer_transform=Matrix.Translation(Vector((13.00,10.3,3.1))) @ Matrix.Rotation(-.24,4,'Z') @ Matrix.Rotation(1.38,4,'Y')
for collection in (trailer_shell,trailer_under):
    for obj in collection.objects:
        obj.matrix_world=trailer_transform @ obj.matrix_world
# Ground the full overturned envelope without assuming the artistic tilt.
bpy.context.view_layer.update()
trailer_objs=list(trailer_shell.objects)+list(trailer_under.objects)
lowest=min((obj.matrix_world@Vector(corner)).z for obj in trailer_objs for corner in obj.bound_box)
for obj in trailer_objs:
    obj.location.z-=lowest-.04

group('Cargo_Debris')

def cargo_case(name,x,y,w,d,h,material='ivory',yaw=0):
    before=set(CURRENT.objects)
    box(name+' body',(0,0,h/2+.10),(w,d,h),material,.08)
    box(name+' navy lid',(0,0,h+.13),(w+.04,d+.04,.18),'navy',.06)
    for side in (-1,1):
        box(name+' orange cargo strap',(side*w*.29,0,h+.238),(.17,d+.05,.04),'orange',.012)
        for end in (-1,1):
            box(name+' corner guard',(side*(w/2-.045),end*(d/2-.045),h/2+.12),
                (.21,.21,h+.09),'metal',.03)
        box(name+' lower skid',(0,side*d*.30,.085),(w*.9,.20,.17),'dark',.025)
        box(name+' corner latch',(side*w*.32,-d/2-.06,h*.70),(.18,.08,.29),'silver',.02)
    box(name+' inset handle',(0,-d/2-.055,h*.7),(w*.31,.07,.20),'navy',.026)
    box(name+' ID plate',(0,-d/2-.10,h*.32),(w*.52,.025,.24),'orange',.015)
    transform=Matrix.Translation(Vector((x,y,0))) @ Matrix.Rotation(yaw,4,'Z')
    for obj in set(CURRENT.objects)-before:
        obj.matrix_world=transform @ obj.matrix_world

cargo_case('Spilled medical case',14.6,3.92,2.55,1.81,1.71,yaw=-.1)
cargo_case('Spilled industrial case',18.5,6.10,2.15,1.59,1.32,'orange',.22)
cargo_case('Spilled power case',17.56,2.85,1.80,1.50,.97,'navy',-.15)
cargo_case('Cargo visible in trailer mouth',16.50,8.15,1.82,1.31,1.40,'ivory',-.24)
for name,loc,size,yaw in [
    ('Broken front fender',(7.02,-10.20,.22),(2.58,.86,.28),-.40),
    ('Fender orange trim',(7.01,-10.23,.39),(2.21,.17,.045),-.40),
    ('Trailer torn door sheet',(19.1,10.6,.15),(2.8,2.16,.20),.27),
]:
    box(name,loc,size,'orange' if 'trim' in name else 'ivory',.035).rotation_euler[2]=yaw
beam('Dropped hitch shard',(12.20,5.4,.20),(11.23,4.70,.28),.27,'metal')


group('Presentation_Stage')
# Large matte backdrop only; excluded from both portable geometry exports.
box('Lunar display plinth',(3.5,1.9,-.23),(44,33,.40),'dust',.36)
box('Infinite studio backdrop',(0,0,-.51),(2000,2000,.10),'dark',0)
random.seed(6006)
for i in range(45):
    x=random.uniform(-17,24)
    y=random.uniform(-13.5,17)
    # Keep the main geometry and approach area free of presentation rocks.
    if (-7<x<13 and -12<y<11) or (10<x<23 and 1<y<16):
        continue
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=1,
                                        location=(x,y,.10))
    rock=finish(bpy.context.object,'Presentation lunar rock','rock')
    scale=random.uniform(.15,.55)
    rock.scale=(scale,scale*.8,scale*.45)
