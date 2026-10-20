"""MK4-only clearance search. No renders, exports or shared-file writes."""
import sys
sys.dont_write_bytecode = True
import json
import math
import itertools
from pathlib import Path
import bpy
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE.parent))
import gen_kit as k

def geometry(yaw,tilt,radius,hr,offset,zo,side,dy):
    a,t=map(math.radians,(yaw,tilt))
    u=Vector((math.cos(a),math.sin(a),0))
    v=Vector((0,0,math.cos(t)))+Vector((-math.sin(a),math.cos(a),0))*math.sin(t)
    n=u.cross(v).normalized()
    normal=n if n.x>0 else -n
    center=normal*(side*offset)+Vector((0,dy,zo))
    basis=(u*(hr/radius),v,n)
    m=k.Mesh("search",None,None)
    m.ring(center,[(radius-.22,-.27),(radius-.06,-.27),(radius,-.20),
                   (radius,.20),(radius-.06,.27),(radius-.22,.27),
                   (radius-.31,.18),(radius-.31,-.18)],basis,48)
    m.ring(center,[(radius-.48,-.17),(radius-.30,-.225),
                  (radius-.30,.225),(radius-.48,.17)],basis,48)
    ba=math.pi-.23 if side<0 else .25
    boss=center+u*((hr-.10)*math.cos(ba))+v*((radius-.10)*math.sin(ba))
    axis=boss.normalized()
    m.cylinder(boss,.62,.44,axis,16)
    m.cylinder(boss+axis*.26,.51,.23,axis,16)
    faces=[(f[0],f[i],f[i+1]) for f in m.f for i in range(1,len(f)-1)]
    verts=list(map(Vector,m.v))
    tree=BVHTree.FromPolygons(verts,faces,all_triangles=True)
    return verts,faces,axis,tree,tree.find_nearest(Vector())[3]

def posed(g,degree):
    r=Matrix.Rotation(math.radians(degree),3,g[2])
    return BVHTree.FromPolygons([r@v for v in g[0]],g[1],all_triangles=True)

rows=[]
right=Vector((math.cos(math.radians(24)),math.sin(math.radians(24)),0))
up=Vector((-.139,.313,.940))
def score(g,side):
    pts=[(v.dot(right),v.dot(up)) for v in g[0]]
    top=max(pts,key=lambda p:p[1]); bottom=min(pts,key=lambda p:p[1])
    # Pixel landmarks from the selected master, relative to the sphere centre.
    goal=((-0.6,3.6),(-1.4,-2.6)) if side<0 else ((2.4,2.5),(.1,-3.0))
    return sum((p[i]-q[i])**2 for p,q in zip((top,bottom),goal) for i in (0,1))
lefts=[]
rights=[]
for yaw,tilt,r,hr,offset in itertools.product((85,),(-16,),(3.7,),(3.1,3.2,3.3),(2.1,2.2,2.3,2.4)):
    p=(yaw,tilt,r,hr,offset,-.60,-1,0)
    g=geometry(*p)
    if g[4]>2.735: lefts.append((p,g,(yaw-85)**2*.01+(r-3.7)**2*5+(hr-3.1)**2*5+(offset-2.1)**2*5))
for yaw,tilt,r,hr,offset in itertools.product((-35,),(42,),(3.4,),(3.1,),(1,)):
    p=(yaw,tilt,r,hr,offset,-.20,1,0)
    g=geometry(*p)
    if g[4]>2.735: rights.append((p,g,(yaw+35)**2*.01+(tilt-42)**2*.01+(r-3.4)**2*5+(hr-3.15)**2*5+(offset-1)**2*5))
for (pa,a,sa),(pb,b,sb) in itertools.product(lefts,rights):
    if a[3].overlap(b[3]): continue
    if any(posed(a,deg).overlap(posed(b,-deg)) for deg in (6,12,18)): continue
    row={"left":pa,"right":pb,"core_clearance":min(a[4],b[4])-2.71625,
         "cost":sa+sb}
    rows.append(row)
rows.sort(key=lambda r:r["cost"])
(HERE/"ring-fit.json").write_text(json.dumps(rows,indent=2))
print("CLEAR CANDIDATES",len(rows),json.dumps(rows[:12]),flush=True)
