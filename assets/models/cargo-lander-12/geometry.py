"""Selene Cargo 12 geometry; executed by build_lander.py with modeling helpers."""

def hull_panel(name, a, b, x0, x1, mat, thickness=.13):
    # Flat plate along two points of the ship's Y/Z cross-section.
    y0,z0=a; y1,z1=b
    p=box(name,((x0+x1)/2,(y0+y1)/2,(z0+z1)/2),
          (x1-x0,math.hypot(y1-y0,z1-z0),thickness),mat,.025)
    p.rotation_euler[0]=math.atan2(z1-z0,y1-y0)
    return p

def section(name,x,points,width,mat):
    for i,(a,b) in enumerate(zip(points,points[1:])):
        beam(name+str(i),(x,*a),(x,*b),width,mat)

cross=[(-3.5,1.3),(-4.4,2.1),(-4.4,5.05),(-2.9,6.7),(2.9,6.7),(4.4,5.05),(4.4,2.1),(3.5,1.3)]

group("Hull_Deck")
box("Keel and underfloor",(-1.1,0,1.02),(18.8,7.3,.46),"dark",.13)
box("Cargo floor",(-1.1,0,1.32),(18.8,7.0,.17),"metal",.035)
for x in [-9.9+i*1.1 for i in range(17)]:
    box("Floor seam",(x,0,1.413),(.035,6.85,.012),"dark",.002)
for y in (-2.25,2.25):
    box("Freight track",(-1,y,1.455),(18.3,.2,.085),"silver",.018)
    for x in [-9+i*2.1 for i in range(9)]:
        box("Tie down slot",(x,y,1.504),(.39,.10,.018),"dark",.006)
for x in (-7.8,3.5):
    for y in (-3.0,3.0):
        box("Crushed landing shoe",(x,y,.14),(2.3,1.6,.28),"dark",.16)
        beam("Landing piston",(x-.32,y,.27),(x+.1,y,.9),.30,"silver")

group("Hull_PortPanels")
for x0,x1 in [(-10.4,-3.3),(3.3,8.0)]:
    hull_panel("Lower impact chine",cross[0],cross[1],x0,x1,"dark")
    hull_panel("Port white plating",cross[1],cross[2],x0,x1,"ivory")
    hull_panel("Port roof shoulder",cross[2],cross[3],x0,x1,"ivory")
    box("Cargo orange belt",((x0+x1)/2,-4.485,3.1),(x1-x0,.025,.65),"orange",.005)
    for x in [x0+.35,x1-.35]:
        box("Exterior armor seam",(x,-4.52,3.67),(.14,.10,2.48),"dark",.01)
box("Cargo opening lintel",(0,-4.38,6.14),(6.8,.25,1.06),"dark",.055)
for x in (-3.25,3.25):
    box("Side hatch bright jamb",(x,-4.54,3.43),(.16,.25,4.1),"orange",.018)
    box("Side hatch handle",(x,-4.7,3.3),(.11,.08,.73),"silver",.014)
box("Side threshold",(0,-4.03,1.32),(6.45,.85,.17),"metal",.02)
box("Cargo number plate",(-7.3,-4.525,4.2),(3.2,.035,1.0),"navy",.035)
text("Hull identification","12",(-8.03,-4.556,3.88),.95,"ivory")
text("Cargo manifest label","SELENE / CARGO",(-9.45,-4.56,2.29),.24,"dark")
text("Door warning","MANUAL ACCESS",(-1.67,-4.53,6.01),.28,"ivory")
for i in range(8):
    x=-9.7+i*.68
    box("Engine side grille",(x,-4.565,1.98),(.39,.065,.095),"metal",.008)
# A few purposeful scars, rather than uniform noise over every panel.
for x,z,w in [(-8.9,5.0,.9),(-6.4,2.7,1.1),(5.7,4.2,1.4),(6.4,3.5,.7)]:
    scar=box("Paint impact scar",(x,-4.558,z),(w,.015,.10),"rust",.008)
    scar.rotation_euler[1]=-.25

group("Hull_StarboardPanels")
for x0,x1 in [(-10.4,-5.9),(-2.7,8.0)]:
    hull_panel("Starboard lower chine",cross[6],cross[7],x0,x1,"dark")
    hull_panel("Starboard plating",cross[5],cross[6],x0,x1,"ivory")
    hull_panel("Starboard shoulder",cross[4],cross[5],x0,x1,"ivory")
    box("Starboard rescue belt",((x0+x1)/2,4.49,3.2),(x1-x0,.03,.66),"orange",.006)
# Jagged rupture reveals the orange structural frame behind it.
prism("Peeled breach plate",[(-6.0,2.1),(-5.65,4.95),(-5.0,5.2),(-4.6,4.5),(-4.75,3.9),(-4.0,3.15),(-4.7,2.1)],4.45,4.61,"rust")
prism("Breach broken edge",[(-3.4,2.1),(-3.85,3.1),(-3.05,3.7),(-3.7,4.25),(-2.7,5.0),(-2.6,2.1)],4.45,4.61,"ivory")
for x in (-5.5,-3.4):
    beam("Exposed diagonal spar",(x,4.22,1.5),(x+.7,4.6,5.6),.18,"orange")

group("Hull_Ribs")
for x in (-10.45,-8.7,-5.6,-2.7,3.3,7.8):
    section("Pressure frame",x,cross,.21,"dark")
    # The front edge is open at the cargo side door.
    if abs(x)>3.3:
        beam("Deck rim",(x,-3.5,1.4),(x,3.5,1.4),.12,"orange")
for y in (-3.2,3.2):
    beam("Interior upper longeron",(-10.3,y,6.28),(7.7,y,6.28),.14,"orange")
    tube("Exposed service loom",[(-10,y,5.9),(-7,y,5.9),(-5,y-.18,5.7),(-1,y,5.9),(7.5,y,5.9)],.065,"rubber")

group("Hull_RemovableRoof")
box("Aft crown panel",(-7.2,0,6.77),(6.25,5.85,.18),"ivory",.065)
box("Fore crown panel",(4.8,0,6.77),(5.9,5.85,.18),"ivory",.065)
for y in (-2.3,2.3):
    box("Aft roof band",(-7.2,y,6.876),(6.12,.42,.035),"orange",.005)
    box("Fore roof band",(4.8,y,6.876),(5.8,.42,.035),"orange",.005)
# Ruptured crown has bent edges and an open center, with no hidden lid.
prism("Torn crown lip",[(-4.0,6.72),(-3.5,7.20),(-2.8,7.05),(-2.3,7.6),(-1.6,7.2),(-1.9,6.75)],-2.75,-2.58,"rust")
box("Roof thermal grille",(4.7,0,6.94),(3.7,2.5,.16),"dark",.05)
for x in [3.1+i*.32 for i in range(11)]:
    box("Radiator blade",(x,0,7.06),(.10,2.27,.16),"silver",.012)
text("Roof call sign","SELENE 12",(-9.5,-1.2,6.889),.70,"navy",rotation=(0,0,0))

group("Cockpit_Nose")
rings=[(7.85,[(-3.5,1.3),(-4.4,2.1),(-4.4,5.05),(-2.9,6.7),(2.9,6.7),(4.4,5.05),(4.4,2.1),(3.5,1.3)]),
       (11.8,[(-2.8,.65),(-3.45,1.35),(-3.15,3.65),(-1.9,4.85),(1.9,4.85),(3.15,3.65),(3.45,1.35),(2.8,.65)]),
       (13.3,[(-1.9,.27),(-2.65,.7),(-2.25,2.15),(-1.5,2.75),(1.5,2.75),(2.25,2.15),(2.65,.7),(1.9,.27)])]
for j in range(2):
    ax,aa=rings[j];bx,bb=rings[j+1]
    for i in range(8):
        n=(i+1)%8
        mesh("Angular cockpit skin",[(ax,*aa[i]),(bx,*bb[i]),(bx,*bb[n]),(ax,*aa[n])],[(0,1,2,3)],"ivory" if i in(1,2,3,4,5) else "dark")
for x,points in rings[1:]:section("Nose armor seam",x,points+[points[0]],.10,"metal")
mesh("Crushed nose face",[(13.32,*p) for p in rings[-1][1]], [tuple(reversed(range(8)))],"dark")
# Paired sloped forward windows, separate from the white pressure hull.
for side in (-1,1):
    verts=[(8.35,side*2.90,6.48),(11.25,side*1.99,5.09),(11.25,side*3.08,3.95),(8.35,side*4.36,5.02)]
    glass=mesh("Recessed cockpit glass",verts,[(0,1,2,3)],"navy")
    for a,b in zip(verts,verts[1:]+verts[:1]):beam("Cockpit gasket",a,b,.105,"dark")
    beam("Cockpit mullion",(9.75,side*2.46,5.8),(9.75,side*3.72,4.48),.12,"metal")
    beam("Window reflection",(8.7,side*3.01,6.25),(10.3,side*2.51,5.49),.034,"silver")
    prism("Cockpit impact stripe",[(8.2,2.6),(11.4,1.55),(11.5,1.0),(8.2,2.1)],side*4.41,side*4.43,"orange")
box("Interior flight bulkhead",(7.55,0,3.6),(.22,7.0,4.4),"metal",.04)
box("Flight access sealed hatch",(7.40,0,3.1),(.08,2.4,3.4),"navy",.08)
for y in (-1.23,1.23):beam("Hatch edge",(7.31,y,1.45),(7.31,y,4.77),.1,"orange")

group("Ramp_Access")
# Rear cargo door is lowered into a broad walkable ramp.
ramp=box("Rear boarding ramp",(-13.4,0,.74),(6.1,6.85,.24),"metal",.065)
ramp.rotation_euler[1]=-.20
for y in (-3.18,3.18):
    beam("Ramp edge rail",(-16.4,y,.22),(-10.45,y,1.44),.18,"orange")
for i in range(13):
    x=-16.15+i*.435; z=.20+(x+16.4)*.205
    tread=box("Boarding ramp traction cleat",(x,0,z+.13),(.07,6.12,.05),"silver",.008)
    tread.rotation_euler[1]=-.20
for y in (-3.45,3.45):
    cyl("Ramp hinge",(-10.45,y,1.3),.24,.22,"silver").rotation_euler[0]=math.pi/2
    tube("Broken cargo door actuator",[(-10.25,y,3.8),(-11.2,y,2.7),(-12.1,y,1.4)],.11,"dark")
side=box("Side access deck",(0,-5.3,.78),(6.35,2.15,.25),"metal",.035)
side.rotation_euler[0]=.44
for i in range(7):
    y=-6.15+i*.26
    box("Side ramp cleat",(0,y,.43+(y+6.15)*.45),(6.15,.055,.045),"silver",.005)

def nozzle(name,center,radius,length,broken=False):
    cx,cy,cz=center; n=16
    levels=[(0,radius*.67),(-length*.18,radius*.70),(-length*.82,radius),(-length,radius*.98),(-length+.10,radius*.83),(-length*.35,radius*.31)]
    verts=[]
    for dx,r in levels:
        for i in range(n):
            a=2*math.pi*i/n
            dent=(.80 if broken and i in(9,10,11) else 1)
            verts.append((cx+dx,cy+r*math.cos(a)*dent,cz+r*math.sin(a)*dent))
    faces=[]
    for ring in range(len(levels)-1):
        for i in range(n):faces.append((ring*n+i,ring*n+(i+1)%n,(ring+1)*n+(i+1)%n,(ring+1)*n+i))
    obj=mesh(name,verts,faces,"dark")
    # Reinforcing rings and deep turbine face make these read as hollow bells.
    for dx,r in [levels[2],levels[3]]:
        pts=[(cx+dx,cy+r*math.cos(2*math.pi*i/n),cz+r*math.sin(2*math.pi*i/n)) for i in range(n+1)]
        tube(name+" lip",pts,.065,"rust" if broken else "silver")
    cap=cyl(name+" recessed turbine",(cx-length*.32,cy,cz),radius*.32,.12,"metal",16)
    cap.rotation_euler[1]=math.pi/2
    for i in range(10):
        a=2*math.pi*i/10
        beam(name+" turbine spoke",(cx-length*.40,cy,cz),(cx-length*.40,cy+radius*.30*math.cos(a),cz+radius*.30*math.sin(a)),.075,"silver")

for side in (-1,1):
    group("Engine_Port" if side==-1 else "Engine_Starboard")
    y=side*5.75
    pod=cyl("Armored engine casing",(-7.65,y,2.63),1.40,4.8,"metal",16)
    pod.rotation_euler[1]=math.pi/2
    for x in(-9.5,-6.6,-5.5):
        ring=cyl("Engine service band",(x,y,2.63),1.455,.16,"orange",16)
        ring.rotation_euler[1]=math.pi/2
    nozzle("Damaged exhaust" if side==-1 else "Main exhaust",(-9.75,y,2.63),1.63,2.8,side==-1)
    for x in (-8.7,-6.1):
        beam("Engine thrust mount",(x,side*3.8,1.0),(x,y,2.6),.32,"dark")
    for i in range(7):
        a=-1.1+i*.35
        beam("Cooling rib",(-9.3,y+1.43*math.cos(a),2.63+1.43*math.sin(a)),(-5.4,y+1.43*math.cos(a),2.63+1.43*math.sin(a)),.095,"silver")

group("Broken_Stabilizers")
prism("Starboard torn outrigger",[(1.8,1.55),(6.2,1.5),(8.6,.9),(7.3,.3),(4.5,.4)],4.2,8.6,"dark")
mesh("White outrigger skin",[(1.8,4.2,1.63),(6.2,4.2,1.57),(8.6,8.6,.96),(4.5,8.6,.46)],[(0,1,2,3)],"ivory")
beam("Broken outrigger orange spar",(3.0,4.5,1.1),(6.2,9.0,.4),.23,"orange")
prism("Port stub stabilizer",[(2,1.1),(6.3,1.1),(7,.4),(3.3,.25)],-6.3,-4.2,"dark")
group("Hull_RemovableRoof")
prism("Bent dorsal tail",[(-8.5,6.75),(-7.7,8.8),(-6.7,8.45),(-4.2,6.75)],-.20,.20,"orange")
box("Dark tail marking",(-7.2,-.222,7.47),(1.0,.035,.38),"navy",.012)

from props import build_props
build_props({k:globals()[k] for k in ("group","box","cyl","beam","tube","text")})

group("Presentation_Terrain")
pad=cyl("Lunar inspection plinth",(0,0,-.38),23,.7,"rock",64)
pad.scale.y=.73
for i in range(58):
    a=random.uniform(0,math.tau);r=random.uniform(12,21)
    x,y=math.cos(a)*r,math.sin(a)*r*.70
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=random.uniform(.12,.48),location=(x,y,-.02))
    p=finish(bpy.context.object,"Loose regolith","dust");p.scale.z=.5
for y in(-3.4,3.4):
    for i in range(7):
        box("Impact skid groove",(13.8+i*.75,y,0),(.57,.25,.025),"dark",.008)

group("Presentation_Lights_Cameras")
