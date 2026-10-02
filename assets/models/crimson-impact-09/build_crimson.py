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

material('basalt',(.052,.065,.077))
material('fracture',(.10,.12,.14))
material('crimson',(.58,.008,.025),.22,.15)
material('ruby',(.91,.022,.043),.30,.12)
material('core',(.65,.002,.012),1.5)
material('redshadow',(.10,.003,.016),0,.12)

def rock(name, center, size, seed, mat='basalt'):
    rng=random.Random(seed);n=7;cx,cy,cz=center;sx,sy,sz=size
    vertices=[]
    angles=[i*math.tau/n+rng.uniform(-.10,.10) for i in range(n)]
    for level,(height,rad) in enumerate([(0,.65),(.2,1),(.63,.9),(.9,.55)]):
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
        if rng.random()<.19:poly.material_index=1
    return obj

def shard(name, base, radius, height, lean, seed, mat='crimson'):
    rng=random.Random(seed);n=5;verts=[]
    for level,z in enumerate((0,height*.68)):
        for i in range(n):
            a=i*math.tau/n
            r=radius*(1 if level==0 else .63)*rng.uniform(.9,1.12)
            verts.append((base[0]+math.cos(a)*r+lean[0]*level*.68,base[1]+math.sin(a)*r+lean[1]*level*.68,base[2]+z))
    verts.append((base[0]+lean[0],base[1]+lean[1],base[2]+height))
    faces=[tuple(reversed(range(n)))]+[(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]+[(n+i,n+(i+1)%n,2*n) for i in range(n)]
    obj=mesh(name,verts,faces,mat);obj.data.materials.append(MATS['ruby']);obj.data.materials.append(MATS['redshadow'])
    for poly in obj.data.polygons:poly.material_index=[0,0,1,0,2][poly.index%5]
    return obj

def basalt_slab(name,center,size,seed):
    rng=random.Random(seed);w,d,h=size
    profile=[(-w*.46,0),(-w*.56,h*.31),(-w*.3,h*.9),(w*.03,h),(w*.36,h*.77),(w*.51,h*.18),(w*.39,0)]
    obj=prism(name,profile,-d*.42,d*.42,'basalt');obj.location=center;obj.rotation_euler[2]=rng.uniform(-.45,.45)
    obj.data.materials.append(MATS['fracture'])
    for p in obj.data.polygons:
        if p.index in [2,4]:p.material_index=1
    return obj

group('Meteor_FracturedShell')
rock('Left fractured meteor mass',(-2.15,.6,-.05),(7.8,8.1,7.4),71)
rock('Right fractured meteor mass',(2.8,1.45,-.07),(6.4,7.6,6.7),73)
rock('Forward impact fragment',(-2.6,-3.3,-.08),(4.9,3.2,3.35),79)
rock('Rear ejected fragment',(1.8,4.8,-.08),(4.4,3.2,4.2),83)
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
        for j in range(9):
            t=j/8;p=av.lerp(bv,t)
            w=width*(.78+.22*math.sin(seg*2+j))
            for sign in [-1,1]:
                x=p.x+sign*w;y=front_surface(x,p.z)
                verts.append((x,(y if y is not None else p.y)-offset,p.z))
            if j:
                k=len(verts)-4;faces.append((k,k+1,k+3,k+2))
    return mesh(name,verts,faces,mat)
veinpath=[(-.45,-3.95,.2),(.55,-3.55,1.45),(-.48,-2.9,2.9),(.45,-2.2,4.0),(-.45,-1.4,5.1),(.55,-.4,6.35),(.28,.65,7.05)]
branches=[veinpath,[veinpath[2],(-1.45,-3.5,3.2),(-2.5,-3.9,2.85)],[veinpath[3],(1.5,-2.6,4.1),(2.5,-2.7,3.45)]]
for i,path in enumerate(branches):surface_ribbon('Dark fractured seam '+str(i),path,.27 if i==0 else .16,'redshadow',.025)
group('Crimson_CenterVein')
for i,path in enumerate(branches):surface_ribbon('Luminous central fracture '+str(i),path,.105 if i==0 else .045,'core',.06)
tube('Ground vein',[veinpath[0],(-.9,-4.8,.10),(-.25,-6,.08),(-1.35,-7,.06)],.075,'core')
for obj in CURRENT.objects:obj['StudioPulseRole']='CenterVein';obj['VisualOnly']=True
core=MATS['core'].node_tree.nodes.get('Principled BSDF').inputs['Emission Strength']
for frame,strength in [(1,.25),(37,1.5),(73,.25)]:
    core.default_value=strength;core.keyframe_insert('default_value',frame=frame)
for fc in MATS['core'].node_tree.animation_data.action.fcurves:
    fc.modifiers.new('CYCLES')

group('Crystals_CentralSpines')
for i,(p,r,h,lean) in enumerate([
    ((3.5,2.3,.3),1.45,10.8,(2.3,1.2)),
    ((-4,1,.2),.7,6.6,(-2,.5)),
    ((4.8,-.2,.05),.65,5.7,(2,-.6)),
    ((-3,-3,.05),.55,4.2,(-1.5,-1)),
    ((1,4,.2),.7,7.5,(.4,1.9)),
    ((5,3,.1),.48,4.8,(1.2,1.5)),
    ((-4.8,-1.5,.1),.48,3.5,(-1.5,-.2))]):
    shard('Primary ruby spine '+str(i),p,r,h,lean,200+i)
for i in range(17):
    a=i*2.399;r=random.uniform(4.2,6.8)
    p=(math.cos(a)*r,math.sin(a)*r,.02)
    shard('Impact crystal splinter '+str(i),p,random.uniform(.22,.46),random.uniform(1.0,2.9),(math.cos(a)*.7,math.sin(a)*.7),260+i)

# Sparse low cover ribs retain generous paths around the center and to the cave.
for section,points in [
 ('Basalt_West',[(-14,-5,4.2),(-16,-1,4.8),(-15,3.4,5.2),(-12,6,3.8)]),
 ('Basalt_East',[(13,-4,3.5),(15,0,4.6),(14,4,3.9)]),
 ('Basalt_Fore',[(-11,-12,2.5),(-7,-13,2.8),(15,-9,2.5)]),
 ('Basalt_Rear',[(-10,11,3.6),(-7,12,3.4),(11,11,3.4)])]:
    group(section)
    for i,(x,y,h) in enumerate(points):
        basalt_slab(section+' fracture '+str(i),(x,y,-.08),(4.5,3.4,h),310+i+len(section))
        if i%2==0:
            shard('Peripheral mineral',(x+.8,y-.8,.1),.35,h*.78,(.4,-.3),390+i)

group('Impact_FragmentScatter')
for i in range(22):
    a=i*2.399;r=random.uniform(7,12)
    x,y=math.cos(a)*r,math.sin(a)*r
    # Leave a clean front route and approach to the north-east cave.
    if (abs(x)<3.5 and y<-5) or (x>-.5 and x<8 and y>6):continue
    sz=random.uniform(.5,1.25)
    rock('Impact chunk '+str(i),(x,y,-.04),(sz*1.5,sz,sz*.8),450+i)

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
    basalt_slab('Portal side basalt '+str(i),(x,y,-.05),(w,d,h),500+i)
rock('Portal fractured lintel',(2.7,13.5,5.9),(10.3,3.8,2.4),510)
rock('Portal roof crown',(2.2,14.7,7.2),(6.1,2.4,1.65),515)
for x,y in [(-4,11.4),(9,12.2)]:
    shard('Portal crystal marker',(x,y,0),.35,2.2,(.3,0),540+int(x))
CURRENT['OptionalCaveDressing']=True
CURRENT['ClearOpeningSourceUnits']='x=-.2..5.6, z=0..5.5; final socket alignment required'

group('Presentation_Terrain')
pad=cyl('Moon inspection patch',(0,1,-.35),24,.6,'dust',64);pad.scale.y=.81
for i in range(75):
    a=random.uniform(0,math.tau);r=random.uniform(6,23);x=math.cos(a)*r;y=math.sin(a)*r*.8
    if abs(x)<3 and y<-5:continue
    rock('Presentation pebble '+str(i),(x,y,-.06),(.30,.22,.15),800+i,'rock')

exec(compile((OUT/'presentation_export.py').read_text(), 'presentation_export.py', 'exec'))
