"""Build Crimson Impact 09. Run with Blender 4.4 --background --python this_file."""
from pathlib import Path
import sys
OUT = Path(__file__).resolve().parent
sys.path.insert(0, str(OUT))
exec(compile((OUT/'modeling.py').read_text(), 'modeling.py', 'exec'))
random.seed(909)

def material(name, rgb, emission=0, metallic=.05):
    COLORS[name]=rgb
    mat=bpy.data.materials.new(name); mat.diffuse_color=(*rgb,1);mat.use_nodes=True
    node=mat.node_tree.nodes.get('Principled BSDF')
    node.inputs['Base Color'].default_value=(*rgb,1)
    node.inputs['Roughness'].default_value=.67
    node.inputs['Metallic'].default_value=metallic
    node.inputs['Emission Color'].default_value=(*rgb,1)
    node.inputs['Emission Strength'].default_value=emission
    MATS[name]=mat
    return mat

material('basalt',(.070,.072,.078))
material('fracture',(.135,.137,.145))
material('crimson',(.43,.003,.016),.20,.40)
material('ruby',(.80,.010,.027),.28,.35)
material('core',(.72,.003,.016),2.2)
material('redshadow',(.10,.003,.016),0,.12)
material('crystalglow',(.68,.006,.018),1.1,.15)
for name in ['crimson','ruby']:
    MATS[name].node_tree.nodes.get('Principled BSDF').inputs['Roughness'].default_value=.26

def rock(name, center, size, seed, mat='basalt'):
    rng=random.Random(seed);n=9;cx,cy,cz=center;sx,sy,sz=size
    vertices=[]
    angles=[i*math.tau/n+rng.uniform(-.10,.10) for i in range(n)]
    for level,(height,rad) in enumerate([(0,.73),(.18,1),(.60,.93),(.90,.56)]):
        for a in angles:
            a+=level*.13;r=rad*rng.uniform(.85,1.13)
            vertices.append((cx+math.cos(a)*sx*.5*r,cy+math.sin(a)*sy*.5*r,cz+height*sz+rng.uniform(-.055,.055)*sz if level else cz))
    vertices.append((cx+sx*.08,cy-sy*.08,cz+sz))
    faces=[tuple(reversed(range(n)))]
    for lev in range(3):
        for i in range(n):
            a=lev*n+i;b=lev*n+(i+1)%n;c=(lev+1)*n+(i+1)%n;d=(lev+1)*n+i
            faces.extend([(a,b,c),(a,c,d)])
    for i in range(n):faces.append((3*n+i,3*n+(i+1)%n,4*n))
    obj=mesh(name,vertices,faces,mat)
    obj.data.materials.append(MATS['fracture'])
    for poly in obj.data.polygons:
        if rng.random()<.25:poly.material_index=1
    return obj

def shard(name, base, radius, height, lean, seed, mat='crimson'):
    rng=random.Random(seed);n=6;verts=[]
    for level,(z,rad) in enumerate([(0,1), (height*.53,.91), (height*.81,.48)]):
        for i in range(n):
            a=i*math.tau/n
            r=radius*rad*rng.uniform(.94,1.07)
            t=z/height
            verts.append((base[0]+math.cos(a)*r+lean[0]*t,base[1]+math.sin(a)*r*.73+lean[1]*t,base[2]+z))
    verts.append((base[0]+lean[0],base[1]+lean[1],base[2]+height))
    faces=[tuple(reversed(range(n)))]+[(lev*n+i,lev*n+(i+1)%n,(lev+1)*n+(i+1)%n,(lev+1)*n+i) for lev in range(2) for i in range(n)]+[(2*n+i,2*n+(i+1)%n,3*n) for i in range(n)]
    obj=mesh(name,verts,faces,mat);obj.data.materials.append(MATS['ruby']);obj.data.materials.append(MATS['redshadow'])
    for poly in obj.data.polygons:poly.material_index=[0,2,0,0,1,0][poly.index%6]
    obj['Mineable']=False
    if height>3 and radius>.48:
        owner=CURRENT.name
        group('Crystals_StaticGlow')
        a=(Vector(verts[4])+Vector(verts[5]))*.5
        b=(Vector(verts[n+4])+Vector(verts[n+5]))*.5
        c=(Vector(verts[2*n+4])+Vector(verts[2*n+5]))*.5
        offset=Vector((0,-.025,0))
        pts=[a+offset,a.lerp(b,.46)+Vector((radius*.23,-.025,0)),b+offset,c+offset,Vector(verts[-1])+offset]
        tube(name+' fine growth vein',pts,.025 if height<8 else .039,'crystalglow')
        tube(name+' branching growth seam',[pts[2],Vector(verts[n+4])+offset,Vector(verts[4]).lerp(Vector(verts[n+4]),.56)+offset],.017,'crystalglow')
        group(owner)
    return obj

def basalt_slab(name,center,size,seed):
    rng=random.Random(seed);w,d,h=size
    profile=[(-w*.48,0),(-w*.58,h*.36),(-w*.35,h*rng.uniform(.82,.98)),(-w*.15,h*rng.uniform(.89,.96)),(-w*.025,h),(w*.13,h*rng.uniform(.89,.98)),(w*.35,h*rng.uniform(.74,.87)),(w*.52,h*.18),(w*.43,0)]
    obj=prism(name,profile,-d*.42,d*.42,'basalt');obj.location=center;obj.rotation_euler[2]=rng.uniform(-.7,.7)
    obj.rotation_euler[1]=rng.uniform(-.18,.18)
    obj.data.materials.append(MATS['fracture'])
    for p in obj.data.polygons:
        if p.index in [2,4]:p.material_index=1
    return obj

group('Meteor_FracturedShell')
rock('Left fractured meteor mass',(-2.15,.6,-.05),(8.4,8.4,8.1),71)
rock('Right fractured meteor mass',(2.8,1.45,-.07),(6.6,7.8,7.4),73)
rock('Forward impact fragment',(-2.6,-3.3,-.08),(4.9,3.2,3.35),79)
rock('Rear ejected fragment',(1.8,4.8,-.08),(4.4,3.2,4.8),83)
for i,(pos,size) in enumerate([
    ((-4.5,-1.2,-.05),(3.4,4.2,5.4)),((5.2,1.5,-.06),(3.1,3.2,4.4)),
    ((-1.6,4.5,.05),(3.2,3.5,5.7)),((2.9,-3.6,-.06),(3.1,2.4,2.7))]):
    rock('Detached meteor armor plate '+str(i),pos,size,91+i)
# Project an irregular luminous ribbon onto the actual fractured surface.
# A wider dark seam below it makes this read as a fissure rather than a cable.
meteor_objects=list(CURRENT.objects)
deps=bpy.context.evaluated_depsgraph_get()
def front_surface(x,z):
    hits=[]
    origin=Vector((x,-20,z));direction=Vector((0,1,0))
    for obj in meteor_objects:
        inv=obj.matrix_world.inverted()
        ok,hit,normal,index=obj.evaluated_get(deps).ray_cast(inv@origin,inv.to_3x3()@direction)
        if ok:hits.append((obj.matrix_world@hit).y)
    return min(hits) if hits else None
def surface_ribbon(name,path,width,mat,offset):
    verts=[];faces=[]
    for seg,(a,b) in enumerate(zip(path,path[1:])):
        av,bv=Vector(a),Vector(b)
        previous=None;previous_center=None
        for j in range(9):
            t=j/8;p=av.lerp(bv,t)
            w=width*(.78+.22*math.sin(seg*2+j))
            center_y=front_surface(p.x,p.z)
            sides=[front_surface(p.x-w,p.z),front_surface(p.x+w,p.z)]
            if center_y is None or any(y is None or abs(y-center_y)>.65 for y in sides):
                previous=None;previous_center=None;continue
            current=len(verts);center=Vector((p.x,center_y,p.z))
            verts.extend([(p.x-w,sides[0]-offset,p.z),(p.x+w,sides[1]-offset,p.z)])
            if previous is not None and (center-previous_center).length<.9:
                faces.append((previous,previous+1,current+1,current))
            previous=current;previous_center=center
    return mesh(name,verts,faces,mat)
veinpath=[(-.45,-3.95,.2),(.55,-3.55,1.45),(-.48,-2.9,2.9),(.45,-2.2,4.0),(-.45,-1.4,5.1),(.55,-.4,6.35),(.28,.65,7.05)]
branches=[veinpath,[veinpath[2],(-1.45,-3.5,3.2),(-2.5,-3.9,2.85),(-3.2,-4.1,3.9)],
 [veinpath[3],(1.5,-2.6,4.1),(2.5,-2.7,3.45),(3.1,-3.1,2.5)],
 [veinpath[5],(-1.4,-1.0,6.7),(-2.8,-1.3,6.1),(-3.8,-2,6.45)],
 [(-3.4,-4.5,.3),(-4,-4.4,1.4),(-3.2,-4.0,2.1),(-4.3,-3.8,3.5)]]
for i,path in enumerate(branches):surface_ribbon('Dark fractured seam '+str(i),path,.27 if i==0 else .16,'redshadow',.025)
group('Crimson_CenterVein')
for i,path in enumerate(branches):surface_ribbon('Luminous central fracture '+str(i),path,.14 if i==0 else .055,'core',.065)
tube('Ground vein',[veinpath[0],(-.9,-4.8,.10),(-.25,-6,.08),(-1.35,-7,.06)],.075,'core')
for obj in CURRENT.objects:obj['StudioPulseRole']='CenterVein';obj['VisualOnly']=True
core=MATS['core'].node_tree.nodes.get('Principled BSDF').inputs['Emission Strength']
for frame,strength in [(1,.35),(37,2.2),(73,.35)]:
    core.default_value=strength;core.keyframe_insert('default_value',frame=frame)
for fc in MATS['core'].node_tree.animation_data.action.fcurves:
    fc.modifiers.new('CYCLES')

group('Crystals_CentralSpines')
for i,(p,r,h,lean) in enumerate([
    ((3.6,2.4,.1),2.15,15.8,(3.6,1.1)),
    ((-4,1,.1),1.25,8.8,(-2.8,.6)),
    ((5.0,-.5,.02),1.30,8.1,(3.1,-1.1)),
    ((-3,-3,.02),.92,5.5,(-2.1,-1.3)),
    ((.7,4,.1),1.20,10.5,(.5,2.6)),
    ((5.3,3,.1),1.05,7.1,(2.5,2.0)),
    ((-5.3,-1.7,.02),.88,5.2,(-2.2,-.6)),
    ((4.4,4.1,.08),.78,11.9,(3.2,2.1)),
    ((-1.5,3.9,.06),.8,6.9,(-1.8,1.8))]):
    shard('Primary ruby spine '+str(i),p,r,h,lean,200+i)
for i in range(39):
    a=i*2.399;r=random.uniform(4.5,8.2)
    p=(math.cos(a)*r,math.sin(a)*r,.02)
    shard('Impact crystal splinter '+str(i),p,random.uniform(.25,.64),random.uniform(1.2,3.9),(math.cos(a)*1.1,math.sin(a)*1.1),260+i)

# Sparse low cover ribs retain generous paths around the center and to the cave.
for section,points in [
 ('Basalt_West',[(-14,-5,4.2),(-16,-1,4.8),(-15,3.4,5.2),(-12,6,3.8)]),
 ('Basalt_East',[(13,-4,3.5),(15,0,4.6),(14,4,3.9)]),
 ('Basalt_Fore',[(-11,-12,2.5),(-7,-13,2.8),(15,-9,2.5)]),
 ('Basalt_Rear',[(-10,11,3.6),(-7,12,3.4),(11,11,3.4)])]:
    group(section)
    for i,(x,y,h) in enumerate(points):
        basalt_slab(section+' fracture '+str(i),(x,y,-.08),(4.1,2.7,h),310+i+len(section))
        for j,(dx,dy,scale) in enumerate([(-1.65,.25,.75),(1.35,-.65,.65),(.1,-1.25,.5)]):
            basalt_slab(section+' layered shear '+str(i)+' '+str(j),(x+dx,y+dy,-.06),(2.5,1.8,h*scale),350+i*4+j+len(section))
        shard('Peripheral mineral',(x+.6,y-1.8,.08),.54,h*.78,(.5,-.3),390+i)
        shard('Peripheral splinter',(x-.3,y-1.65,.04),.32,h*.46,(-.35,-.35),400+i)

group('Impact_FragmentScatter')
for i in range(90):
    a=i*2.399;r=random.uniform(7,16)
    x,y=math.cos(a)*r,math.sin(a)*r
    # Leave a clean front route and approach to the north-east cave.
    if (abs(x)<3.5 and y<-5) or (x>-.5 and x<8 and y>6):continue
    sz=random.uniform(.28,1.40)
    rock('Impact chunk '+str(i),(x,y,-.04),(sz*1.5,sz,sz*.8),450+i)

group('Impact_EjectaScar')
for i in range(20):
    a=i*math.tau/20
    if abs(math.cos(a))<.28:continue
    x,y=math.cos(a)*9.1,math.sin(a)*8.5
    fragment=basalt_slab('Radial impact plate '+str(i),(x,y,-.13),(2.8,2.1,random.uniform(.45,1.05)),900+i)
    fragment.rotation_euler[2]=a+math.pi/2

group('Survey_Tripod')
sx,sy=9,-8
for a in [0,math.tau/3,2*math.tau/3]:
    base=(sx+math.cos(a)*1.15,sy+math.sin(a)*1.15,.15)
    beam('Tripod leg',base,(sx,sy,2.5),.14,'silver')
    cyl('Tripod foot',base,.22,.12,'dark',8)
box('Sample sensor head',(sx,sy,2.7),(.9,.72,1.15),'ivory',.08)
box('Sensor glass',(sx,sy-.375,2.8),(.53,.045,.52),'navy',.03)
box('Sensor glow',(sx,sy-.402,2.8),(.27,.02,.24),'cyan',.01)
box('Sensor stripe',(sx,sy-.409,2.3),(.67,.025,.11),'orange',.01)

group('Survey_DamagedMast')
mx,my=12,-7
box('Survey mast base',(mx,my,.18),(1.6,1.3,.35),'dark',.08)
beam('Sensor mast lower',(mx,my,.3),(mx,my,3.9),.24,'ivory')
beam('Bent mast upper',(mx,my,3.9),(mx+.6,my,5.5),.21,'orange')
panel=box('Damaged solar sensor',(mx+.7,my,5.4),(2,.14,1.3),'navy',.04);panel.rotation_euler[1]=-.35
for dx in [-.66,0,.66]:
    beam('Sensor panel rib',(mx+.7+dx,my-.10,4.88),(mx+1.10+dx,my-.10,5.93),.045,'silver')
tube('Loose survey cable',[(mx,my,3.7),(mx-.5,my-.1,2.2),(mx+.3,my-.4,.2),(10,-8.9,.12)],.055,'rubber')

group('Survey_SampleCase')
box('Dropped sample case',(10.1,-10.5,.52),(2.65,1.4,1),'ivory',.16)
for x in [9.2,11]:box('Case orange brace',(x,-10.5,.55),(.25,1.44,1.07),'orange',.04)
box('Case recessed lid',(10.1,-10.5,1.045),(1.35,.98,.07),'dark',.02)
box('Case handle',(10.1,-11.24,.63),(.65,.12,.18),'silver',.035)
text('Case ID','09',(9.87,-11.24,.26),.29,'navy')

# Optional entrance surround: genuinely open on both sides, not a blind facade.
group('Optional_CavePortal')
for i,(x,y,w,d,h) in enumerate([(-2.4,12.8,4.0,4.0,6.9),(-4.2,14,3.3,3.9,4.9),(7.8,13.7,4.3,3.8,6.8),(10,14,3.8,3.4,4.5)]):
    portal=basalt_slab('Portal side basalt '+str(i),(x,y,-.05),(w,d,h),500+i)
    portal.rotation_euler[1]=0
for i,(x,y,h) in enumerate([(-5.1,12.8,4.5),(-4.2,15,6.2),(10.3,12.5,3.4),(10.1,15,5.7)]):
    basalt_slab('Portal fractured outer rib '+str(i),(x,y,-.05),(2.4,2.8,h),550+i)
rock('Portal fractured lintel',(2.7,13.5,5.9),(10.3,3.8,2.4),510)
rock('Portal roof crown',(2.2,14.7,7.2),(6.1,2.4,1.65),515)
for x,y in [(-4,11.4),(9,12.2)]:
    shard('Portal crystal marker',(x,y,0),.35,2.2,(.3,0),540+int(x))
CURRENT['OptionalCaveDressing']=True
CURRENT['ClearOpeningSourceUnits']='x=-.2..5.6, z=0..5.5; final socket alignment required'

group('Presentation_Terrain')
# Irregular flat inspection patch: contextual regolith, excluded from all exports.
n=80;vertices=[(0,1,-.18)]
for i in range(n):
    a=i*math.tau/n;r=25*(1+.055*math.sin(a*7)+.035*math.sin(a*13))
    vertices.append((math.cos(a)*r,1+math.sin(a)*r*.79,-.18))
pad=mesh('Organic lunar impact ground',vertices,[(0,1+i,1+(i+1)%n) for i in range(n)],'dust')
ground_mat=MATS['dust'];ground_mat.use_nodes=True;nodes=ground_mat.node_tree.nodes;links=ground_mat.node_tree.links
noise=nodes.new('ShaderNodeTexNoise');noise.inputs['Scale'].default_value=17;noise.inputs['Detail'].default_value=2
coords=nodes.new('ShaderNodeTexCoord');links.new(coords.outputs['Object'],noise.inputs['Vector'])
ramp=nodes.new('ShaderNodeValToRGB');ramp.color_ramp.elements[0].color=(.105,.11,.12,1);ramp.color_ramp.elements[1].color=(.30,.30,.30,1)
bump=nodes.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.34;bump.inputs['Distance'].default_value=.065
links.new(noise.outputs['Fac'],ramp.inputs[0]);links.new(ramp.outputs[0],nodes.get('Principled BSDF').inputs['Base Color']);links.new(noise.outputs['Fac'],bump.inputs['Height']);links.new(bump.outputs[0],nodes.get('Principled BSDF').inputs['Normal'])
for i in range(140):
    a=random.uniform(0,math.tau);r=random.uniform(6,24);x=math.cos(a)*r;y=math.sin(a)*r*.8
    if abs(x)<3 and y<-5:continue
    rock('Presentation pebble '+str(i),(x,y,-.06),(.30,.22,.15),800+i,'rock')

exec(compile((OUT/'presentation_export.py').read_text(), 'presentation_export.py', 'exec'))
