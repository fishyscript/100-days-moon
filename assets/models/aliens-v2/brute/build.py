"""Brute measured lofts and master-derived chitin, claws, spines and crystal club.

All primitives are rigid. Same-part/same-palette pieces are batched to keep the
single-material budget; original feature names remain in feature-inventory.json.
"""
import json
import numpy as np
from geometry import Mesh, ring_mesh
from details import spike, tusk, claw, eye_slit, blade, _taper
from loft import loft_segment
from paint import paint_segment

S=.0076
def x(p): return (p-997)*S
def z(p): return (1072-p)*S

def shell(points,center,depth,part,colour,region):
    """Closed faceted shell with an individually shaped perimeter, not a box."""
    p=np.array(points,float);c=np.array(center,float)
    inner=c+(p-c)*.55;inner[:,1]-=depth
    back=p.copy();back[:,1]+=.40
    vertices=np.concatenate([p,inner,back,[c+[0,-depth*1.12,0]]])
    n=len(p);faces=[]
    for i in range(n):
        j=(i+1)%n
        faces.extend([(i,j,n+j,n+i),(n+i,n+j,3*n),(2*n+i,2*n+j,j,i)])
    faces.append(tuple(reversed(range(2*n,3*n))))
    return Mesh(vertices,faces,part,colour,f'ALN_{part}{region}_{colour}')

def front_shell(outline,y,depth,part,colour,region):
    points=[[x(a),y,z(b)] for a,b in outline]
    return shell(points,np.mean(points,axis=0),depth,part,colour,region)

def ellipsoid(center,size,part,colour,region,sides=8):
    c=np.array(center);size=np.array(size)/2;theta=np.arange(sides)*2*np.pi/sides
    rings=[]
    profile=[(-1,.12),(-.6,.78),(0,1),(.65,.72),(1,.10)] if part=='ClubHandle' else [(-1,.12),(0,1),(1,.10)]
    for zz,rr in profile:
        rings.append(c+np.column_stack([np.cos(theta)*size[0]*rr,np.sin(theta)*size[1]*rr,np.full(sides,zz*size[2])]))
    return ring_mesh(rings,part,colour,f'ALN_{part}{region}_{colour}')

def build(ctx):
    for spec in json.loads((ctx.folder/'segments.json').read_text()):
        m=loft_segment(spec,ctx.references)
        v=m.vertices
        part=spec['part']
        colours=['Chitin','Flesh']
        if part=='UpperTorso':
            # The side image's head and the front's shoulder plates otherwise
            # contaminate the tall dorsal torso loft. Keep the rear hump separate.
            for ring in v.reshape(spec['rings'],spec['sides'],3):
                zz=ring[0,2];lo,hi=ring[:,1].min(),ring[:,1].max()
                front=max(lo,-.65) if zz>5.6 else lo+.1
                rear=float(np.interp(zz,[3.4,4.0,4.8,5.6,6.3,7.0],[.72,1.15,1.40,1.20,.85,.35]))
                ring[:,1]=front+(ring[:,1]-lo)/(hi-lo)*(rear-front)
                if zz>5.6:ring[:,0]*=np.clip((7.0-zz)/1.4,.25,1)
            colours=['Chitin','ChitinLight']
        elif part=='Head':
            # The side crown slopes down toward the brow. The raw image loft
            # includes the oblique skull cap and otherwise becomes a barrel.
            top=6.42+(v[:,1]+2.13)*.45
            weight=(v[:,2]-5.6164)/(6.9692-5.6164)
            v[:,2]=5.6164+weight*(top-5.6164)
            colours=['ChitinLight','Chitin']
        elif part=='LowerTorso':colours=['Flesh','Chitin']
        elif part.endswith('UpperLeg'):colours=['Flesh','ChitinLight']
        elif part.endswith(('Hand','UpperArm','LowerArm')):colours=['Flesh','ChitinLight']
        elif part.endswith('Foot'):
            low=v[:,2]<.45
            v[low,1]=np.maximum(v[low,1],-.79)
            colours=['Chitin']
        spec={**spec,'paint':True,'min_island_faces':1}
        for piece in paint_segment(m,ctx.references,{c:ctx.palette[c] for c in colours},spec):ctx.add(piece)
    for name,pos in json.loads((ctx.folder/'joints.json').read_text()).items():ctx.joint(name,pos)
    ctx.equip('ClubHandle','RightHand')
    # Domed shoulder shields, sloping forearm shells, hand plates and knuckles.
    for side,sgn in [('Right',-1),('Left',1)]:
        for joint,part,size in [('Elbow','LowerArm',[.52,.85,.85]),('Wrist','Hand',[.42,.70,.65])]:
            ctx.add(ellipsoid(ctx.joints[side+joint]['position'],size,side+part,'Flesh',joint+'Fold',6))
        def mirror(points):return [(997+sgn*(a-997),b) for a,b in points]
        for part,outline,y,depth in [
            ('UpperArm',[(1160,198),(1265,219),(1335,271),(1315,337),(1210,377),(1154,334)],-.20,.32),
            ('LowerArm',[(1427,273),(1514,247),(1618,288),(1740,318),(1642,358),(1488,386)],.02,.30),
            ('LowerArm',[(1455,386),(1560,412),(1679,382),(1616,464),(1499,441)],.10,.18),
            ('Hand',[(1691,333),(1757,322),(1802,354),(1788,396),(1720,390)],-.48,.14),
            ('UpperLeg',[(1108,637),(1159,622),(1199,676),(1188,748),(1152,787),(1091,756),(1082,694)],-.72,.24),
            ('LowerLeg',[(1103,787),(1153,769),(1182,801),(1166,840),(1118,849),(1100,820)],-.91,.13),
            ('LowerLeg',[(1107,842),(1171,843),(1203,827),(1192,892),(1168,922),(1133,900)],-.30,.24),
            ('Foot',[(1129,946),(1184,932),(1218,985),(1189,1003),(1158,982),(1127,999),(1110,984)],-.35,.25),
        ]:
            ctx.add(front_shell(mirror(outline),y,depth,side+part,'ChitinLight' if part in ('UpperLeg','UpperArm','LowerArm','Hand') else 'Chitin',f'Guard{len(ctx.meshes)}'))
        # Three forward toes per foot: bone tips replace the image-loft toe face.
        footx=x(1175)*sgn
        for i,dx in enumerate([-.47,0,.47]):
            ctx.add(_taper([footx+dx,-.75,.29],[footx+dx*1.12,-1.47,.025],.25,[0,-.08,.06],side+'Foot','Bone',f'Toe{i}',sides=6,rings=4))
        # Flesh knuckles on the empty left hand / closed right grip.
        for i in range(3):
            xx=(5.75 if side=='Left' else -5.96)
            yy=-.46+i*.38
            ctx.add(ellipsoid([xx,yy,5.18],[.48,.37,.44],side+'Hand','Flesh',f'Knuckle{i}',6))
    # Four distinct claw tips on the left: three fingers and opposing thumb.
    for i,(base,tip) in enumerate([
        ([6.05,-.36,5.39],[6.57,-.38,5.29]),
        ([6.08,.01,5.16],[6.50,.03,5.00]),
        ([5.99,.38,4.98],[6.36,.43,4.78]),
        ([5.63,-.42,4.91],[5.80,-.62,4.56])]):
        ctx.add(_taper(base,tip,.145,[0,-.02,.07],'LeftHand','Bone',f'Claw{i}',sides=6,rings=4))
    # Low broad crown; cheeks, jaw and closed zigzag tooth seam.
    ctx.add(ellipsoid([0,0,3.43],[2.08,1.60,.30],'LowerTorso','Flesh','WaistFold',6))
    ctx.add(ellipsoid([0,-1.15,5.72],[1.14,1.20,1.45],'UpperTorso','Flesh','Neck',8))
    theta=np.arange(8)*2*np.pi/8
    crown=[np.column_stack([np.cos(theta)*rx,np.full(8,yy),zz+np.sin(theta)*rz])
           for yy,zz,rx,rz in [(-.81,7.03,.09,.12),(-1.45,6.76,.60,.27),(-2.13,6.42,.57,.09)]]
    ctx.add(ring_mesh(crown,'Head','ChitinLight','ALN_HeadCrown_ChitinLight'))
    ctx.add(front_shell([(939,261),(970,276),(997,266),(1028,277),(1055,260),(1042,303),(998,329),(951,303)],-1.93,.13,'Head','ChitinLight','Jaw'))
    for s in [-1,1]:
        ctx.add(eye_slit([s*.247,-2.14,z(246)],.15,.072,part='Head',region=f'Eye{s}'))
        ctx.add(tusk([s*.48,-1.87,6.04],[s*.44,-2.27,5.33],.20,curve=[s*.13,-.18,0],part='Head',region=f'Tusk{s}'))
    for i in range(7):
        xx=-.29+i*.095
        ctx.add(spike([xx,-2.066,5.94],[xx+.015,-2.07,5.88 if i%2==0 else 5.90],.033,part='Head',region=f'Tooth{i}'))
    # Chest armor split into two substantial plates; master has asymmetric cracks.
    for side,sgn in [('L',1),('R',-1)]:
        outline=[(1000,415),(1058,376),(1118,344),(1160,378),(1180,461),(1148,514),(1062,536),(1003,513)]
        outline=[(997+sgn*(a-997),b) for a,b in outline]
        ctx.add(front_shell(outline,-1.50,.16,'UpperTorso','ChitinLight','Pectoral'+side))
    for idx,(outline,y,part) in enumerate([
        ([(840,492),(887,529),(955,540),(924,575),(862,555)],-1.17,'UpperTorso'),
        ([(1154,492),(1107,529),(1039,540),(1070,575),(1132,555)],-1.17,'UpperTorso'),
        ([(926,552),(997,576),(1071,552),(1050,605),(997,633),(949,609)],-1.05,'UpperTorso'),
        ([(941,613),(997,643),(1055,614),(1041,655),(998,676),(957,654)],-.86,'LowerTorso'),
        ([(919,673),(997,704),(1072,674),(1037,736),(1019,771),(974,770),(945,725)],-.84,'LowerTorso')]):
        ctx.add(front_shell(outline,y,.10,part,'ChitinLight' if idx==4 else 'Chitin',f'Abdomen{idx}'))
    # Crimson fissures: thin continuous irregular branches over pectoral surfaces.
    paths=[[(852,392),(879,419),(901,430),(912,461),(930,478),(938,510),(955,538)],
           [(1144,391),(1121,435),(1103,450),(1089,485),(1064,520),(1046,537)],
           [(998,416),(993,466),(1002,492),(990,523),(1006,542),(997,584)],
           [(955,538),(977,529),(990,523),(1022,530),(1046,537)]]
    chest=[m.vertices[m.triangles()] for m in ctx.meshes if m.part=='UpperTorso' and m.colour!='Bone']
    tris=np.concatenate(chest)
    def surface_y(xx,zz):
        a,b,c=tris[:,0],tris[:,1],tris[:,2]
        den=(b[:,2]-c[:,2])*(a[:,0]-c[:,0])+(c[:,0]-b[:,0])*(a[:,2]-c[:,2])
        valid=abs(den)>1e-9;den=np.where(valid,den,1)
        u=((b[:,2]-c[:,2])*(xx-c[:,0])+(c[:,0]-b[:,0])*(zz-c[:,2]))/den
        v=((c[:,2]-a[:,2])*(xx-c[:,0])+(a[:,0]-c[:,0])*(zz-c[:,2]))/den
        good=valid&(u>=0)&(v>=0)&(u+v<=1)
        yy=u*a[:,1]+v*b[:,1]+(1-u-v)*c[:,1]
        return float(yy[good].min())-.012 if good.any() else -1.5
    for j,path in enumerate(paths):
        for k,(a,b) in enumerate(zip(path,path[1:])):
            aa=np.array([x(a[0]),0,z(a[1])]);bb=np.array([x(b[0]),0,z(b[1])])
            cross=np.cross(bb-aa,[0,1,0]);cross=cross/np.linalg.norm(cross)*.021
            # Follow the shell between endpoints. A straight solid bar sinks
            # into the domed pectoral and breaks the connected fissure network.
            verts=[]
            for u in np.linspace(0,1,7):
                center=aa*(1-u)+bb*u
                for q in [center+cross,center-cross]:
                    q[1]=surface_y(q[0],q[2])-.018;verts.append(q)
            faces=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(6)]
            ctx.add(Mesh(np.array(verts),faces,'UpperTorso','Crimson',f'ALN_UpperTorsoCrack{j}_{k}_Crimson'))
    # Back shell and the one sagittal row of exactly six descending bone spines.
    for i,(zz,yy,width) in enumerate([(6.64,.12,2.2),(6.18,.70,2.68),(5.66,1.05,2.90),(5.13,1.30,2.85),(4.64,1.35,2.63),(4.20,1.30,2.25)]):
        ctx.add(ellipsoid([0,yy-.12,zz],[width,.76,.91],'UpperTorso','Chitin',f'BackPlate{i}',8))
        tipz=[7.60,7.06,6.41,5.78,5.27,4.94][i]
        tipy=[.55,1.28,1.63,1.83,1.80,1.73][i]
        basey=[-.05,.65,1.08,1.36,1.40,1.41][i]
        basez=[7.08,6.63,6.03,5.56,5.14,4.77][i]
        ctx.add(spike([0,basey,basez],[0,tipy,tipz],[.27,.25,.21,.18,.15,.12][i],part='UpperTorso',region=f'DorsalSpine{i+1}'))
    # One separate club: bone shaft, faceted pommel, irregular crystal cluster.
    wx=x(207);wy=.55
    theta=np.arange(8)*2*np.pi/8
    rings=[np.column_stack([wx+np.cos(theta)*r,wy+np.sin(theta)*r,np.full(8,zz)]) for zz,r in [(3.23,.18),(3.58,.13),(5.75,.10),(5.87,.16)]]
    ctx.add(ring_mesh(rings,'ClubHandle','Bone','ALN_ClubHandleShaft_Bone'))
    ctx.add(ellipsoid([wx,wy,z(306)],[.37,.33,.40],'ClubHandle','Bone','Pommel',6))
    ctx.add(ellipsoid([wx+.07,wy,z(723)],[.91,.85,1.46],'ClubHandle','CrimsonDark','Core',7))
    for i,(dx,dy,dz,sz) in enumerate([(-.30,-.20,.03,.74),(.34,-.13,-.02,.83),(.02,-.38,.43,.66),(-.04,.31,.16,.70),(.15,.12,-.48,.57)]):
        ctx.add(ellipsoid([wx+dx,wy+dy,z(723)+dz],[sz*.65,sz*.72,sz],'ClubHandle','Crimson',f'Crystal{i}',5))
    for i,(dx,dy) in enumerate([(-.43,0),(.38,.07),(0,-.36)]):
        ctx.add(_taper([wx+dx,wy+dy,z(744)],[wx+dx*1.15,wy+dy,z(623)],.125,[0,0,.12],'ClubHandle','Bone',f'Casing{i}',sides=6,rings=4))
    # One object per anatomical part and material (disconnected solid details allowed).
    inventory=[dict(name=m.name,part=m.part,colour=m.colour) for m in ctx.meshes]
    grouped={}
    for m in ctx.meshes:grouped.setdefault((m.part,m.colour),[]).append(m)
    ctx.meshes=[]
    for (part,colour),pieces in grouped.items():
        vertices=[];faces=[];offset=0
        for m in pieces:
            vertices.extend(m.vertices.tolist());faces.extend(tuple(i+offset for i in f) for f in m.faces);offset+=len(m.vertices)
        ctx.add(Mesh(vertices,faces,part,colour,f'ALN_{part}_{colour}'))
    (ctx.folder/'feature-inventory.json').write_text(json.dumps(inventory,indent=2)+'\n')
