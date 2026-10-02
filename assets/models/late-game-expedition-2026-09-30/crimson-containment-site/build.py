"""Reproducible Crimson Containment Site art; Blender 4.4, Z-up, units=studs."""
from pathlib import Path
import bpy, bmesh, json, math, random, sys
from mathutils import Vector, Matrix

HERE=Path(__file__).resolve().parent
REPO=HERE.parents[3]
MAPS=REPO/'assets/materials/lunar-terrain/bold-v3/rough-pass'
random.seed(93003)
COLORS={'ivory':(.58,.56,.48),'sage':(.29,.34,.29),'dark':(.047,.058,.066),
        'steel':(.20,.235,.25),'silver':(.45,.49,.50),'yellow':(.78,.46,.035),
        'orange':(.62,.185,.055),'cyan':(.025,.48,.60),'red':(.25,.004,.012),
        'rededge':(.64,.012,.024),'glass':(.022,.048,.065),'rubber':(.016,.020,.023),
        'rust':(.23,.13,.077),'dust':(.18,.18,.18),'pale':(.39,.38,.36),'white':(.78,.80,.77)}
MATS={}; CURRENT=None; COLLIDERS=[]; ROUTES=[]; ROOFS=[]

def group(name):
    global CURRENT
    CURRENT=bpy.data.collections.get(name)
    if CURRENT is None:
        CURRENT=bpy.data.collections.new(name);bpy.context.scene.collection.children.link(CURRENT)
    return CURRENT

def finish(o,name,mat,lod=1):
    o.name=name
    for c in list(o.users_collection):c.objects.unlink(o)
    CURRENT.objects.link(o)
    if mat:o.data.materials.append(MATS[mat])
    o['LODMax']=lod
    return o

def bevel(o,w=.08):
    if w:
        if o.type=='MESH' and o.data.vertices:
            spans=[max(v.co[i] for v in o.data.vertices)-min(v.co[i] for v in o.data.vertices) for i in range(3)]
            w=min(w,min(spans)*.20)
        m=o.modifiers.new('Machined edges','BEVEL');m.width=w;m.segments=1
        m=o.modifiers.new('Weighted normals','WEIGHTED_NORMAL');m.keep_sharp=True
    return o

def box(name,loc,size,mat='dark',w=.06,lod=1,rotation=0):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    o=finish(bpy.context.object,name,mat,lod);o.scale=size
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    o.rotation_euler.z=rotation
    return bevel(o,w)

def cyl(name,loc,radius,depth,mat='steel',n=16,lod=1):
    bpy.ops.mesh.primitive_cylinder_add(vertices=n,radius=radius,depth=depth,location=loc)
    return bevel(finish(bpy.context.object,name,mat,lod),min(.06,radius*.09))

def beam(name,a,b,width,mat='dark',lod=1):
    a,b=Vector(a),Vector(b)
    o=box(name,(a+b)/2,(width,width,(b-a).length),mat,min(.045,width*.15),lod)
    o.rotation_euler=(b-a).to_track_quat('Z','Y').to_euler();return o

def tube(name,points,r=.1,mat='rubber',lod=0):
    c=bpy.data.curves.new(name,'CURVE');c.dimensions='3D';c.resolution_u=1;c.bevel_depth=r;c.bevel_resolution=0
    s=c.splines.new('POLY');s.points.add(len(points)-1)
    for p,co in zip(s.points,points):p.co=(*co,1)
    o=bpy.data.objects.new(name,c);CURRENT.objects.link(o);o.data.materials.append(MATS[mat]);o['LODMax']=lod
    return o

def mesh(name,verts,faces,mat='dark',lod=1):
    d=bpy.data.meshes.new(name);d.from_pydata(verts,[],faces);d.update()
    bm=bmesh.new();bm.from_mesh(d);bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces));bm.to_mesh(d);bm.free()
    o=bpy.data.objects.new(name,d);CURRENT.objects.link(o);o.data.materials.append(MATS[mat]);o['LODMax']=lod
    return o

def prism(name,points,depth,mat='ivory',lod=2):
    n=len(points);v=[(x,-depth/2,z) for x,z in points]+[(x,depth/2,z) for x,z in points]
    f=[tuple(range(n-1,-1,-1)),tuple(range(n,n*2))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return bevel(mesh(name,v,f,mat,lod),.05)

def collider(name,loc,size,rot=0):
    previous=CURRENT.name;group('Collision')
    o=box('COL_'+name,loc,size,None,0,2,rot);o.display_type='WIRE';o.hide_render=True
    o['CollisionOnly']=True;COLLIDERS.append(o);group(previous);return o

def marker(name,loc):
    previous=CURRENT.name;group('Markers')
    o=bpy.data.objects.new(name,None);CURRENT.objects.link(o);o.location=loc;o.empty_display_size=1.4
    o['GuideOnly']=True;group(previous);return o

def rock(name,loc,scale,mat='basalt',lod=2):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1,radius=1,location=loc)
    o=finish(bpy.context.object,name,mat,lod)
    for v in o.data.vertices:
        v.co.x*=random.uniform(.85,1.15);v.co.y*=random.uniform(.87,1.13);v.co.z*=random.uniform(.9,1.1)
    o.scale=scale;o.rotation_euler.z=random.uniform(0,math.tau)
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return o

def rail(a,b,lod=1):
    a,b=Vector(a),Vector(b);span=(b-a).length;n=max(1,math.ceil(span/5))
    for i in range(n+1):
        p=a.lerp(b,i/n);beam('Rail upright',p,p+Vector((0,0,3)),.16,'yellow',lod)
        box('Rail foot',p+Vector((0,0,.05)),(.6,.6,.1),'dark',.015,lod)
    beam('Rail top',a+Vector((0,0,3)),b+Vector((0,0,3)),.18,'yellow',lod)
    beam('Rail mid',a+Vector((0,0,1.5)),b+Vector((0,0,1.5)),.10,'steel',0)

def ramp(name,a,b,width=8,rails=True):
    a,b=Vector(a),Vector(b);delta=b-a;mid=(a+b)/2
    o=box(name,mid,(width,.34,delta.length),'steel',.04,2)
    # Local Z follows the ramp length, local X remains horizontal across it.
    o.rotation_euler=delta.to_track_quat('Z','Y').to_euler()
    side=Vector((delta.y,-delta.x,0)).normalized()*width/2
    # Closed wedge supports keep the ramp visibly grounded.
    verts=[tuple(a-side+Vector((0,0,-.16))),tuple(a+side+Vector((0,0,-.16))),
           tuple(b+side+Vector((0,0,-.16))),tuple(b-side+Vector((0,0,-.16))),
           tuple(Vector((a.x-side.x,a.y-side.y,-.2))),tuple(Vector((a.x+side.x,a.y+side.y,-.2))),
           tuple(Vector((b.x+side.x,b.y+side.y,-.2))),tuple(Vector((b.x-side.x,b.y-side.y,-.2)))]
    mesh(name+'_support',verts,[(0,1,2,3),(7,6,5,4),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)],'dark',2)
    for i in range(1,14):
        p=a.lerp(b,i/14)+Vector((0,0,.19))
        beam('Traction cleat',p-side*.92,p+side*.92,.06,'silver',0)
    if rails:
        rail(a+side,b+side);rail(a-side,b-side)
    # Export a properly oriented solid collision deck, independent of dressing.
    co=collider(name,mid,(width,.34,delta.length));co.rotation_euler=o.rotation_euler.copy()
    return o

def case(name,loc,scale=1):
    x,y,z=loc;w,d,h=3.5*scale,2.4*scale,2.25*scale
    box(name+'_body',(x,y,z+h/2),(w,d,h),'sage',.16,1)
    box(name+'_lid',(x,y,z+h+.03),(w+.12,d+.12,.28*scale),'ivory',.06,1)
    for sx in (-1,1):
        for sy in (-1,1):box(name+'_corner',(x+sx*w*.43,y+sy*d*.43,z+h/2),(.33*scale,.33*scale,h+.16),'dark',.045,0)
        box(name+'_latch',(x+sx*w*.29,y-d*.53,z+h*.76),(.31*scale,.13*scale,.58*scale),'yellow',.04,0)
    box(name+'_label',(x,y-d*.508,z+h*.46),(w*.5,.03,h*.20),'pale',.005,0)

def cabinet(name,loc,angle=0):
    x,y,z=loc;before=set(bpy.context.scene.objects)
    box(name+'_case',(x,y,z+2.7),(3.8,2.6,5.4),'sage',.19,2)
    box(name+'_frame',(x,y-1.34,z+2.75),(3.45,.18,4.9),'dark',.10,1)
    box(name+'_panel',(x,y-1.47,z+2.85),(3.12,.10,4.38),'ivory',.055,1)
    box(name+'_screen',(x,y-1.54,z+3.65),(1.95,.035,.9),'glass',.025,0)
    box(name+'_screen_line',(x-.1,y-1.57,z+3.65),(1.3,.025,.08),'cyan',.003,0)
    for i in range(5):box(name+'_vent',(x,y-1.55,z+1.0+i*.17),(2.5,.035,.055),'dark',.01,0)
    for dx in (-1.62,1.62):box(name+'_bumper',(x+dx,y-1.57,z+2.7),(.16,.10,4.75),'yellow',.025,0)
    if angle:
        rot=Matrix.Rotation(angle,4,'Z');origin=Vector((x,y,z))
        for o in set(bpy.context.scene.objects)-before:
            o.location=origin+rot@(o.location-origin);o.rotation_euler.z+=angle
    collider(name,(x,y,z+2.7),(3.8,2.6,5.4),angle)

def wall_piece(name,loc,size,mat='ivory',rotation=0):
    o=box(name,loc,size,mat,.10,2,rotation);collider(name,loc,size,rotation);return o

def shelter(name,x,y):
    group(name+'_Structure');floor=1.8;w,d,h=18,13,10.4
    wall_piece(name+'_footing',(x,y,.6),(18.8,13.8,1.2),'dark')
    wall_piece(name+'_floor',(x,y,1.55),(18.3,13.3,.5),'steel')
    wall_piece(name+'_back',(x,y+6.35,floor+h/2),(18,.4,h))
    for side in (-1,1):
        wall_piece(name+'_side',(x+side*8.8,y,floor+h/2),(.4,13,h),'sage')
        wall_piece(name+'_front_cheek',(x+side*6.25,y-6.35,floor+h/2),(5.3,.4,h))
        box(name+'_corner_guard',(x+side*8.65,y-6.62,floor+h/2),(.65,.48,h+.2),'dark',.12,1)
        box(name+'_door_jamb',(x+side*3.6,y-6.71,floor+4.5),(.34,.5,9.0),'yellow',.055,1)
    wall_piece(name+'_lintel',(x,y-6.35,floor+9.65),(7.2,.6,1.5),'dark')
    box(name+'_doorlight',(x,y-6.71,floor+8.9),(4.8,.10,.19),'cyan',.025,0)
    for sx in (-1,1):
        box(name+'_stripe',(x+sx*6.1,y-6.59,floor+2.2),(4.8,.045,.42),'orange',.01,1)
        box(name+'_front_inset',(x+sx*6.15,y-6.60,floor+5.7),(3.2,.065,4.9),'sage',.06,1)
        for dz in (3.35,8.0):
            box(name+'_inset_lock',(x+sx*6.15,y-6.70,floor+dz),(.8,.18,.24),'yellow',.04,0)
    # Side windows are inset dark glass, not open holes in a pressure shell.
    for side in (-1,1):
        for off in (-5.9,5.9):
            box(name+'_side_corner',(x+side*9.05,y+off,floor+h/2),(.36,.60,h),'dark',.08,1)
        box(name+'_sill',(x+side*9.05,y,floor+3.9),(.2,12.0,.3),'silver',.03,1)
        for off in (-3.5,2):
            box(name+'_window_frame',(x+side*9.025,y+off,floor+6.7),(.12,3.9,2.9),'dark',.09,1)
            box(name+'_window',(x+side*9.10,y+off,floor+6.7),(.04,3.3,2.35),'glass',.06,0)
    group(name+'_Roof')
    roof=box(name+'_roof',(x,y,floor+h+.15),(19.1,14.2,.6),'ivory',.3,2);ROOFS.append(roof)
    for sx in (-1,1):
        o=box(name+'_roof_rib',(x+sx*6.0,y,floor+h+.56),(.7,14.4,.25),'dark',.04,1);ROOFS.append(o)
    vent=box(name+'_roof_vent',(x,y+2,floor+h+.65),(5.5,3.5,.45),'dark',.10,1);ROOFS.append(vent)
    for i in range(9):
        o=box(name+'_roof_fin',(x-2.1+i*.52,y+2,floor+h+.92),(.17,3,.15),'steel',.02,0);ROOFS.append(o)
    group(name+'_Interior')
    for i in range(7):box(name+'_floor_seam',(x-7.2+i*2.4,y,floor+.005),(.045,12,.01),'dark',0,0)
    box(name+'_bench',(x+5.6,y+4.6,floor+1.7),(5.5,2.1,.6),'sage',.12,1)
    for dx in (3.5,7.4):beam(name+'_bench_leg',(x+dx,y+4.6,floor),(x+dx,y+4.6,floor+1.45),.2,'dark',0)
    box(name+'_worktop',(x-2.5,y+4.5,floor+3.0),(7.5,2.5,.3),'steel',.06,1)
    for dx in (-5.6,.6):box(name+'_desk_support',(x+dx,y+4.5,floor+1.5),(.45,1.9,3),'dark',.04,1)
    box(name+'_monitor',(x-2.5,y+5.3,floor+4.2),(4.2,.32,2.25),'dark',.10,1)
    box(name+'_display',(x-2.5,y+5.10,floor+4.2),(3.65,.05,1.7),'glass',.03,0)
    for i in range(3):box(name+'_trace',(x-3.1,y+5.06,floor+3.8+i*.35),(2.1,.025,.05),'cyan',.004,0)
    case(name+'_supply',(x+5.6,y-2.8,floor),.83)
    cabinet(name+'_locker',(x-5.8,y+1.0,floor))
    group('Access')
    ramp(name+'_entry',(x,y-17,.12),(x,y-6.6,1.85),7.2,True)
    ROUTES.append({'name':name+'_door','points':[(x,y-19,.1),(x,y-17,.3),(x,y-6.2,2),(x,y-1.0,2)],'radius':2.1})
    marker('Entrance_'+name,(x,y-6.7,1.8));marker('Loot_'+name,(x+5.6,y-2.8,floor+2))

def setup_materials():
    # Palette is a real embedded image. The near, mid, far and FBX exports share it.
    palette=bpy.data.images.new('Containment_Palette',128,128,alpha=True)
    pix=[];names=list(COLORS)
    for y in range(128):
        for x in range(128):
            rgb=COLORS[names[(y//32)*4+x//32]]
            rgb=[12.92*c if c<=.0031308 else 1.055*c**(1/2.4)-.055 for c in rgb]
            pix.extend([*rgb,1])
    palette.pixels.foreach_set(pix);palette.filepath_raw=str(HERE/'Containment_Palette.png');palette.file_format='PNG';palette.save();palette.pack()
    for name,rgb in COLORS.items():
        m=bpy.data.materials.new(name);m.use_nodes=True;m.diffuse_color=(*rgb,1)
        b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Base Color'].default_value=(*rgb,1)
        b.inputs['Roughness'].default_value=.68;b.inputs['Metallic'].default_value=.18 if name in ('steel','silver','dark') else .02
        MATS[name]=m
    for family in ('regolith','basalt'):
        m=bpy.data.materials.new(family);m.use_nodes=True;b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Metallic'].default_value=0
        for suffix,space,socket in [('color','sRGB','Base Color'),('roughness','Non-Color','Roughness'),('normal','Non-Color','Normal')]:
            image=bpy.data.images.load(str(MAPS/f'{family}_{suffix}.png'),check_existing=True);image.colorspace_settings.name=space;image.pack()
            tex=m.node_tree.nodes.new('ShaderNodeTexImage');tex.image=image
            if suffix=='normal':
                norm=m.node_tree.nodes.new('ShaderNodeNormalMap');m.node_tree.links.new(tex.outputs['Color'],norm.inputs['Color']);m.node_tree.links.new(norm.outputs['Normal'],b.inputs['Normal'])
            else:m.node_tree.links.new(tex.outputs['Color'],b.inputs[socket])
        MATS[family]=m
    return palette

def uv_project(d,transform=Matrix.Identity(4)):
    for uv in list(d.uv_layers):d.uv_layers.remove(uv)
    uv=d.uv_layers.new(name='AssetUV');uv.active_render=True
    for p in d.polygons:
        ax=max(range(3),key=lambda i:abs(p.normal[i]));u,v=[i for i in range(3) if i!=ax]
        for j in p.loop_indices:
            co=transform@d.vertices[d.loops[j].vertex_index].co;uv.data[j].uv=(co[u]/12,co[v]/12)

def build():
    group('Ring_Deck')
    # Raised service ring makes the center feel recessed without requiring a Terrain cut.
    for i in range(16):
        a0=math.tau*i/16;a1=math.tau*(i+1)/16;v=[]
        for z in (1.22,1.62):
            for r,a in ((15.7,a0),(24,a0),(24,a1),(15.7,a1)):v.append((r*math.cos(a),r*math.sin(a),z))
        o=mesh('Walkway_sector_%02d'%i,v,[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],'steel',2)
        for r in (16.0,23.7):beam('Walkway trim',(r*math.cos(a0),r*math.sin(a0),1.75),(r*math.cos(a1),r*math.sin(a1),1.75),.14,'yellow',1)
        ang=(a0+a1)/2
        collider('RingDeck_%02d'%i,(19.6*math.cos(ang),19.6*math.sin(ang),1.42),(8.1,8.7,.4),ang)
        if i not in (7,8,11,12):
            rail((24.25*math.cos(a0),24.25*math.sin(a0),1.65),(24.25*math.cos(a1),24.25*math.sin(a1),1.65))
        # Discrete engineering foundations, rather than a solid terrain plinth.
        for r in (17.0,22.6):
            box('Walkway pier',(r*math.cos(ang),r*math.sin(ang),.54),(1.2,1.2,1.45),'dark',.06,1)
    group('Access')
    ramp('South approach',(0,-39,.12),(0,-23.8,1.85),8)
    ramp('South descent',(0,-15.8,1.82),(0,-7.5,.18),8)
    ramp('West approach',(-40,0,.12),(-23.8,0,1.85),8)
    ramp('West descent',(-15.8,0,1.82),(-7.8,0,.18),8)
    ROUTES.extend([{'name':'South central approach','points':[(0,-43,.2),(0,-39,.4),(0,-24,2),(0,-16,2),(0,-9,.7)],'radius':2.2},
                   {'name':'West central approach','points':[(-44,0,.2),(-40,0,.4),(-24,0,2),(-16,0,2),(-10,0,.7)],'radius':2.2}])
    group('Containment_Frames')
    panels=[(5,17.5,12),(49,22,12.5),(95,20.5,14),(141,16,11.5),(218,7.5,12),(316,12,12)]
    for idx,(degrees,h,w) in enumerate(panels):
        a=math.radians(degrees);origin=Vector((20.1*math.cos(a),20.1*math.sin(a),1.68));rot=Matrix.Rotation(a+math.pi/2,4,'Z')
        before=set(bpy.context.scene.objects)
        for side in (-1,1):
            box('Shield_%d_stanchion'%idx,(side*(w/2+.44),0,h/2),(.75,1.2,h+1.4),'dark',.09,2)
            box('Shield_%d_foot'%idx,(side*(w/2+.4),-.1,-.55),(3.2,4.2,1.25),'steel',.14,1)
            box('Shield_%d_hydraulic'%idx,(side*(w/2+.5),-1.0,h*.36),(.26,.28,h*.42),'silver',.045,0)
            for z in (1.1,h*.5,h-.3):box('Shield_%d_yellow_clamp'%idx,(side*(w/2+.48),-.83,z),(1.18,.30,.63),'yellow',.055,1)
            # Short outside braces and layered rails make the shield an engineered assembly.
            beam('Shield_%d_brace'%idx,(side*(w/2+.44),-.5,h*.46),(side*(w/2+.44),-2.1,.2),.44,'dark',1)
            beam('Shield_%d_locking_rail'%idx,(side*(w/2+.44),-.82,2),(side*(w/2+.44),-.82,h-.9),.16,'silver',1)
            box('Shield_%d_actuator_housing'%idx,(side*(w/2+.65),-1.05,1.5),(1.2,.9,2.1),'yellow',.10,1)
        if idx in (1,3):
            points=[(-w/2,0),(w/2,0),(w/2,h-2),(w*.26,h-1.3),(w*.13,h-3.5),(-w*.1,h-2.9),(-w*.27,h),(-w/2,h+.2)]
        else:points=[(-w/2,0),(w/2,0),(w/2,h-1.1),(w*.3,h-.2),(w*.2,h-.5),(-w*.13,h+.25),(-w/2,h)]
        skin=prism('Shield_%d_torn_panel'%idx,points,.48,'ivory',2)
        # Recessed liner tiles with short ribs, leaving torn upper edges visibly exposed.
        for column in range(3):
            for row in range(3):
                z=1.0+(row+.5)*(h*.72/3)
                box('Shield_%d_liner_tile'%idx,((column-1)*w*.30,.43,z),(w*.29,.22,h*.72/3-.18),'sage' if (row+column)%3 else 'steel',.045,1)
                if row<2:
                    box('Shield_%d_tile_lock'%idx,((column-1)*w*.30,.585,z-h*.72/6+.22),(.55,.12,.18),'silver',.02,0)
        for column in (-1,0,1):
            box('Shield_%d_outer_seam'%idx,(column*w*.29,-.27,h*.48),(.065,.055,h*.74),'steel',.005,0)
        for z in (1.1,h*.82):
            beam('Shield_%d_crossbrace'%idx,(-w*.48,.62,z),(w*.48,.62,z),.30,'dark',1)
        for z in (h*.28,h*.61):box('Shield_%d_seam'%idx,(0,-.267,z),(w-.4,.045,.08),'steel',.008,0)
        for k in range(4):
            scar=box('Shield_%d_paint_scar'%idx,(-w*.31+k*w*.20,-.29,h*(.15+.12*((k+idx)%4))),(.8+.27*k,.03,.13),'rust',0,0);scar.rotation_euler.y=.35
        box('Shield_%d_safety_band'%idx,(0,-.292,h*.18),(w-.4,.025,.65),'orange',.008,1)
        for side in (-1,1):
            tube('Shield ground cable',[(side*w*.43,.85,h*.73),(side*w*.43,.85,1),(side*(w*.44+1),1.5,-1.6)],.16,'rubber',0)
        for o in set(bpy.context.scene.objects)-before:
            o.matrix_world=Matrix.Translation(origin)@rot@o.matrix_world
        collider('Shield_%d_panel'%idx,origin+Vector((0,0,h/2)),(w,1.2,h),a+math.pi/2)
    shelter('Observation_Northwest',-32,28)
    shelter('Sampling_Southeast',34,-19)
    group('Crimson_Exposure')
    for i,(x,y,sx,sy,sz) in enumerate([(-1.5,3,4.8,3.2,4), (4.4,3.7,4.5,3.5,5.7),(7,-2,3,3.8,3.4),(-4.8,5.9,3,2.8,3.7),(1,7.8,3.2,2.2,4.2)]):
        o=rock('Natural fractured basalt %d'%i,(x,y,sz*.59),(sx,sy,sz),'basalt',2)
        collider('Rock_%d'%i,(x,y,sz*.59),(sx*1.45,sy*1.45,sz*1.8))
    for i,(x,y,z,h) in enumerate([(1,-.7,.25,4.7),(4,-.8,.2,4.0),(-1.8,1,.2,3.5),(2.9,6,1.2,2.8),(7,-4.2,.1,3.2)]):
        bpy.ops.mesh.primitive_cone_add(vertices=5,radius1=.75,radius2=.19,depth=h,location=(x,y,z+h/2))
        o=finish(bpy.context.object,'Crimson mineral blade %d'%i,'red',2);o.scale.x=1.4;o.rotation_euler=(.1*i,.13*(-1)**i,.2*i)
        beam('Crimson exposed vein',(x-.15,y-.6,z+.4),(x+.12,y-.38,z+h*.92),.12,'rededge',1)
    group('Fallen_Sampler')
    # The probe lies on three real cradles; its drill nose faces the south approach.
    for z,r,d,mat in [(3.0,2.25,5.8,'ivory'),(3.0,2.38,.5,'dark')]:
        o=cyl('Probe pressure casing',(-5,-2,z),r,d,mat,20,2);o.rotation_euler.x=math.pi/2
    for y in (-4.6,-2.0,.6):
        o=cyl('Probe hoop',(-5,y,3),2.42,.4,'steel',20,1);o.rotation_euler.x=math.pi/2
        for sx in (-1,1):beam('Probe grounded support',(-5+sx*1.7,y,2.0),(-5+sx*2.6,y,.1),.55,'dark',1)
    o=cyl('Sampling motor',(-5,-5.65,3),1.44,1.5,'dark',16,2);o.rotation_euler.x=math.pi/2
    o=cyl('Sampling shaft',(-5,-7.0,3),.48,2.1,'silver',12,1);o.rotation_euler.x=math.pi/2
    for i in range(3):
        o=cyl('Sample cutter ring',(-5,-6.6-i*.50,3),.67,.16,'steel',10,1);o.rotation_euler.x=math.pi/2
    for a in [math.pi*i/3 for i in range(6)]:
        beam('Probe longitudinal rib',(-5+2.3*math.cos(a),-4.6,3+2.3*math.sin(a)),(-5+2.3*math.cos(a),.6,3+2.3*math.sin(a)),.16,'dark',1)
    for y in (-4.5,.45):
        for a in [math.pi*i/4 for i in range(8)]:
            box('Probe hoop latch',(-5+2.44*math.cos(a),y,3+2.44*math.sin(a)),(.27,.52,.27),'yellow',.04,0)
    box('Probe broken dorsal hatch',(-4.7,-1.8,5.45),(2.1,2.3,.16),'dark',.10,1)
    box('Probe service hatch lip',(-4.7,-1.8,5.57),(1.55,1.75,.08),'steel',.05,0)
    tube('Probe severed tether',[(-6.7,-3,1.7),(-7.8,-4.1,.23),(-8.5,-6,.18),(-7.1,-7.4,.18)],.14,'rubber',1)
    collider('FallenSampler',(-5,-2.1,3),(4.9,7.2,4.9))
    group('Service_Equipment')
    cabinet('Power_A',(30,9,0),math.radians(-90))
    cabinet('Power_B',(-33,-15,0),math.radians(90))
    case('Sample transport case',(13,28,0),1.1)
    case('Recovered instrument case',(-28,-12,0),.85)
    for x,y in [(13,28),(-28,-12)]:collider('Case',(x,y,1.3),(4.2,3.0,2.6))
    # Cable route skirts the ring and does not cross the two principal approaches.
    pts=[(31,7,.23),(28,6,.23),(27,12,.23),(20,25,.23),(12,28,.23)]
    tube('Primary service cable',pts,.24,'rubber',1)
    tube('Secondary service cable',[(p[0]+.55,p[1],p[2]) for p in pts],.12,'yellow',0)
    group('Local_Ground_Dressing')
    for i in range(45):
        a=random.uniform(0,math.tau);r=random.uniform(26,33)
        x,y=math.cos(a)*r,math.sin(a)*r
        if abs(x)<6 or (x<0 and abs(y)<6) or (x<0 and y>10) or (x>20 and y<0):continue
        rock('Local impact fragment',(x,y,-.15),(random.uniform(.4,1.3),random.uniform(.4,1.2),random.uniform(.25,1.0)),'basalt',1)
    group('Markers');marker('PlacementRoot',(0,0,0));marker('Loot_Central',(2,-5,.4));marker('Enemy_01',(-20,-7,1.8));marker('Enemy_02',(21,10,1.8));marker('Enemy_03',(-30,26,1.9))

def presentation():
    group('Presentation_Ground')
    # A single flat context surface uses the very same 12-stud maps as game Terrain.
    o=box('Context only ground',(0,0,-.50),(230,210,.6),'regolith',0,2)
    uv_project(o.data,o.matrix_world)
    for i in range(45):
        a=random.uniform(0,math.tau);r=random.uniform(48,78)
        rock('Context basalt',(math.cos(a)*r,math.sin(a)*r,-.8),(random.uniform(1,3),random.uniform(1,3),random.uniform(1,3)),'basalt')
    group('Presentation_Lights_Cameras')
    def area(name,loc,energy,color,size):
        data=bpy.data.lights.new(name,'AREA');data.energy=energy;data.shape='DISK';data.size=size;data.color=color
        o=bpy.data.objects.new(name,data);CURRENT.objects.link(o);o.location=loc;o.rotation_euler=(Vector((0,0,4))-o.location).to_track_quat('-Z','Y').to_euler()
    area('Large soft key',(-25,-35,65),4200,(1,.94,.85),42)
    area('Soft sky',(35,-5,45),3200,(.68,.78,1),40)
    area('Rim',(-10,45,50),4600,(1,.76,.48),35)
    data=bpy.data.lights.new('Lunar sun','SUN');data.energy=2.1;data.angle=.16
    o=bpy.data.objects.new('Lunar sun',data);CURRENT.objects.link(o);o.rotation_euler=(.48,-.6,-.55)
    sc=bpy.context.scene;sc.world.use_nodes=True
    sc.world.node_tree.nodes.get('Background').inputs[0].default_value=(.12,.15,.19,1)
    sc.world.node_tree.nodes.get('Background').inputs[1].default_value=.45
    sc.render.engine='CYCLES' if '--cycles' in sys.argv else 'BLENDER_EEVEE_NEXT'
    sc.render.resolution_x=1440;sc.render.resolution_y=1000;sc.render.resolution_percentage=100
    sc.render.image_settings.file_format='PNG';sc.render.film_transparent=False
    sc.view_settings.view_transform='AgX';sc.view_settings.look='AgX - Medium High Contrast'
    sc.render.threads_mode='FIXED';sc.render.threads=3
    if sc.render.engine=='CYCLES':sc.cycles.samples=20;sc.cycles.use_denoising=True
    def cam(name,loc,target,scale):
        d=bpy.data.cameras.new(name);d.type='ORTHO';d.ortho_scale=scale;d.clip_end=2000
        o=bpy.data.objects.new(name,d);CURRENT.objects.link(o);o.location=loc;o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler();return o
    return {'hero':cam('01 HERO',(-94,-119,91),(0,2,5),112),
            'reverse':cam('02 REVERSE',(100,104,85),(0,2,5),112),
            'layout':cam('03 CUTAWAY',(0,-.1,160),(0,0,0),160),
            'detail':cam('04 PROBE DETAIL',(-18,-36,37),(-1,1,4),34)}

def source_geometry_audit():
    bpy.context.view_layer.update();issues=[];stats=[]
    for o in bpy.context.scene.objects:
        if o.type!='MESH' or any(c.name.startswith(('Presentation','Collision','EXPORT')) for c in o.users_collection):continue
        if not all(math.isfinite(v) for vertex in o.data.vertices for v in vertex.co):issues.append(o.name+' nonfinite vertices')
        bm=bmesh.new();bm.from_mesh(o.data)
        bad=sum(1 for e in bm.edges if not e.is_manifold);deg=sum(1 for f in bm.faces if f.calc_area()<1e-8)
        if bad:issues.append(f'{o.name}: {bad} nonmanifold edges')
        if deg:issues.append(f'{o.name}: {deg} degenerate faces')
        bm.free();stats.append(o.name)
    return {'meshObjects':len(stats),'issues':issues}

def route_audit():
    # Samples a 4.2/4.4-stud-wide avatar corridor against simple collision boxes.
    bpy.context.view_layer.update();findings=[]
    for route in ROUTES:
        hits=set()
        for start,end in zip(route['points'],route['points'][1:]):
            a,b=Vector(start),Vector(end);steps=max(2,math.ceil((b-a).length/.5))
            for i in range(steps+1):
                p=a.lerp(b,i/steps)
                for o in COLLIDERS:
                    corners=[o.matrix_world@Vector(c) for c in o.bound_box]
                    if max(v.z for v in corners)<=p.z+.26:continue
                    # Floor/ramp proxies are traversable supports, not obstacles.
                    if any(k in o.name for k in ('approach','descent','_entry','RingDeck','_floor','_footing')):continue
                    q=o.matrix_world.inverted()@(p+Vector((0,0,3.8)))
                    bounds=[max(abs(v[j]) for v in o.bound_box) for j in range(3)]
                    if abs(q.x)<bounds[0]+route['radius'] and abs(q.y)<bounds[1]+route['radius'] and abs(q.z)<bounds[2]+3.5:
                        hits.add(o.name)
        findings.append({'route':route['name'],'clear':not hits,'obstacles':sorted(hits)})
    return findings

def export_assets(palette):
    sc=bpy.context.scene;dep=bpy.context.evaluated_depsgraph_get()
    source=[c for c in bpy.data.collections if not c.name.startswith(('Presentation','Collision','Markers','EXPORT','LOD'))]
    palette_mat=bpy.data.materials.new('Containment_Atlas');palette_mat.use_nodes=True
    b=palette_mat.node_tree.nodes.get('Principled BSDF');b.inputs['Roughness'].default_value=.68
    t=palette_mat.node_tree.nodes.new('ShaderNodeTexImage');t.image=palette
    palette_mat.node_tree.links.new(t.outputs['Color'],b.inputs['Base Color'])
    report={'asset':'Crimson Containment Site','authoringUnits':'1 Blender unit = 1 intended Roblox stud','lods':{},'runtimeIntegration':'Not imported or registered','groundMaps':'Existing lunar terrain rough-pass at 12 studs per UV tile'}
    for level in (0,1,2):
        group('EXPORT_LOD%d'%level);exports=[]
        for c in source:
            pieces=[]
            for src in c.objects:
                if src.type not in ('MESH','CURVE','FONT') or src.get('LODMax',1)<level:continue
                # Far geometry keeps whole authored solids, with small trim omitted.
                # Aggressive collapse made holes in broad ring sectors and distorted roofs.
                data=src.data.copy() if level==2 and src.type=='MESH' else bpy.data.meshes.new_from_object(src.evaluated_get(dep),preserve_all_data_layers=True,depsgraph=dep)
                data.validate(clean_customdata=False)
                if not data.polygons:continue
                o=bpy.data.objects.new(src.name+'_evaluated',data);CURRENT.objects.link(o);o.matrix_world=src.matrix_world.copy()
                is_terrain=len(data.materials)>0 and data.materials[0].name.split('.')[0] in ('basalt','regolith')
                if is_terrain:uv_project(data,o.matrix_world)
                else:
                    for old in list(data.uv_layers):data.uv_layers.remove(old)
                    uv=data.uv_layers.new(name='AssetUV');uv.active_render=True
                    names=list(COLORS)
                    for p in data.polygons:
                        m=data.materials[p.material_index] if len(data.materials)>p.material_index else MATS['dark']
                        key=m.name.split('.')[0];idx=names.index(key) if key in names else 2
                        for loop in p.loop_indices:uv.data[loop].uv=((idx%4+.5)/4,(idx//4+.5)/4)
                        p.material_index=0
                    data.materials.clear();data.materials.append(palette_mat)
                pieces.append(o)
            if not pieces:continue
            bpy.ops.object.select_all(action='DESELECT')
            for o in pieces:o.select_set(True)
            bpy.context.view_layer.objects.active=pieces[0];bpy.ops.object.join();o=bpy.context.object
            o.name=f'LOD{level}_{c.name}';sc.cursor.location=(0,0,0);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
            bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
            if level==1:
                dec=o.modifiers.new('LOD simplify','DECIMATE');dec.ratio=.60
                bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=dec.name)
            exports.append(o)
        bpy.ops.object.select_all(action='DESELECT')
        for o in exports:o.select_set(True)
        bpy.context.view_layer.objects.active=exports[0]
        path=HERE/f'Crimson_Containment_Site_LOD{level}.glb'
        bpy.ops.export_scene.gltf(filepath=str(path),export_format='GLB',use_selection=True,export_apply=True)
        if level==0:
            bpy.ops.export_scene.fbx(filepath=str(HERE/'Crimson_Containment_Site.fbx'),use_selection=True,object_types={'MESH'},axis_forward='-Z',axis_up='Y',path_mode='COPY',embed_textures=True,bake_anim=False,add_leaf_bones=False)
        stats={}
        pts=[]
        for o in exports:
            o.data.calc_loop_triangles();stats[o.name]={'triangles':len(o.data.loop_triangles),'uvLayers':len(o.data.uv_layers)}
            pts.extend(o.matrix_world@v.co for v in o.data.vertices)
            o.hide_render=True;o.hide_set(True)
        report['lods'][str(level)]={'file':path.name,'modules':stats,'triangles':sum(v['triangles'] for v in stats.values()),'bounds':[[min(p[i] for p in pts) for i in range(3)],[max(p[i] for p in pts) for i in range(3)]]}
    # Distinct collision delivery: never mixed into visible art GLBs.
    bpy.ops.object.select_all(action='DESELECT')
    for o in COLLIDERS:o.select_set(True)
    bpy.context.view_layer.objects.active=COLLIDERS[0]
    bpy.ops.export_scene.gltf(filepath=str(HERE/'Crimson_Containment_Collision.glb'),export_format='GLB',use_selection=True,export_apply=True)
    collision={'units':'Blender Z-up; studs','boxes':[{'name':o.name,'matrix':[list(r) for r in o.matrix_world],'size':list(o.dimensions)} for o in COLLIDERS]}
    (HERE/'collision-manifest.json').write_text(json.dumps(collision,indent=2))
    report['sourceGeometry']=source_geometry_audit();report['routeAudit']=route_audit()
    report['markers']=[{'name':o.name,'position':list(o.location)} for o in bpy.data.collections['Markers'].objects]
    report['footprintStuds']=[108,100]
    (HERE/'mesh-report.json').write_text(json.dumps(report,indent=2))
    return report

def main():
    HERE.mkdir(parents=True,exist_ok=True)
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
    for c in list(bpy.data.collections):bpy.data.collections.remove(c)
    palette=setup_materials();build()
    for o in bpy.context.scene.objects:
        if o.type=='MESH' and o.data.materials and o.data.materials[0].name in ('regolith','basalt'):uv_project(o.data,o.matrix_world)
    cams=presentation();sc=bpy.context.scene;sc.camera=cams['hero'];sc.unit_settings.system='NONE'
    report=export_assets(palette)
    # Export source copies live in hidden collections; original authored pieces stay editable.
    for c in bpy.data.collections:
        if c.name.startswith('EXPORT'):c.hide_render=True;c.hide_viewport=True
    for o in COLLIDERS:o.hide_set(True)
    for o in bpy.data.collections['Markers'].objects:o.hide_set(True)
    for scr in bpy.data.screens:
        for area in scr.areas:
            if area.type=='VIEW_3D':area.spaces.active.region_3d.view_perspective='CAMERA';area.spaces.active.clip_end=2000
    sc['Asset']='Crimson Containment Site';sc['Units']='1 unit = 1 intended Roblox stud; verify import scale'
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'Crimson_Containment_Site.blend'))
    print('SOURCE_AND_EXPORTS_SAVED',json.dumps({k:v['triangles'] for k,v in report['lods'].items()}),flush=True)
    if '--skip-renders' not in sys.argv:
        for key in ('hero','reverse','layout','detail'):
            sc.camera=cams[key]
            if key=='layout':
                for o in ROOFS:o.hide_render=True
            sc.render.filepath=str(HERE/f'preview-{key}.png');bpy.ops.render.render(write_still=True)
            for o in ROOFS:o.hide_render=False
            print('RENDERED',key,flush=True)
    sc.camera=cams['hero'];sc.render.filepath=str(HERE/'preview-hero.png')
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE/'Crimson_Containment_Site.blend'))
    print('BUILD_COMPLETE',flush=True)

if __name__=='__main__':main()
