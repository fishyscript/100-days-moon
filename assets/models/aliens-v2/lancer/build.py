"""Lancer image-loft reconstruction with explicitly authored chitin anatomy.

Kit remains read-only. Local mesh grouping combines same-part/material islands
without merging across a joint; shaped shell facets avoid box-like armour.
"""
import json
import math
from collections import defaultdict
import numpy as np
from geometry import Mesh, ring_mesh
from details import claw as kit_claw, spike, blade, eye_slit

S=7.2/1280
def X(p):return (p-766)*S
def Y(p):return (p-770)*S
def Z(p):return (1440-p)*S

def claw(*args,**kwargs):
    m=kit_claw(*args,**kwargs)
    return ring_mesh(m.vertices.reshape(7,8,3)[[0,2,4,6]],m.part,m.colour,m.name)

def shell(points, depth, part, colour='Chitin', region='Shell', back=.04):
    """Faceted, closed raised shell on a hand-traced XZ outline at given Y."""
    pts=np.array(points,float); c=pts.mean(0)
    verts=[[a,depth,b] for a,b in pts]+[[a,depth+back,b] for a,b in pts]
    verts += [[c[0],depth-.11,c[1]]]
    n=len(pts); faces=[]
    for i in range(n):
        k=(i+1)%n
        faces += [(i,k,2*n),(i,n+i,n+k,k)]
    faces.append(tuple(range(n,2*n)))
    return Mesh(verts,faces,part,colour,f'ALN_{part}{region}_{colour}')

def orb(center,size,part,colour,region,sides=12,rings=7):
    center=np.array(center);rad=np.array(size)/2; rows=[]
    for phi in np.linspace(-math.pi/2+.035,math.pi/2-.035,rings):
        rows.append([center+rad*np.array([math.cos(phi)*math.cos(t),math.cos(phi)*math.sin(t),math.sin(phi)]) for t in np.arange(sides)*2*math.pi/sides])
    return ring_mesh(rows,part,colour,f'ALN_{part}{region}_{colour}')

def ring(center,radius,inner,thickness,part,colour,region):
    # Axis -X, closed annulus without a fake plug across the bore.
    cx,cy,cz=center; n=16; rows=[]
    for xx,r in [(cx+thickness/2,radius),(cx-thickness/2,radius),(cx-thickness/2,inner),(cx+thickness/2,inner)]:
        rows.append([[xx,cy+r*math.cos(t),cz+r*math.sin(t)] for t in np.arange(n)*2*math.pi/n])
    vs=np.array(rows).reshape(-1,3);fs=[]
    for j in range(4):
        for i in range(n):fs.append((j*n+i,j*n+(i+1)%n,((j+1)%4)*n+(i+1)%n,((j+1)%4)*n+i))
    return Mesh(vs,fs,part,colour,f'ALN_{part}{region}_{colour}')

def toe(cx, cy, part, region):
    rows=[]
    for yy,rr,zz,rz in [(cy+.50,.13,.19,.14),(cy+.25,.16,.18,.18),(cy+.07,.12,.12,.12),(cy,.025,.025,.025)]:
        rows.append([[cx+rr*math.cos(t),yy,zz+rz*math.sin(t)] for t in np.arange(8)*2*math.pi/8])
    return ring_mesh(rows,part,'Bone',f'ALN_{part}{region}_Bone')

def crown(outline,region):
    # Per-point taper produces an actual swept point, not a constant-width fin.
    # Tuples are side pixel X,row, Blender X centre and local half-width.
    n=len(outline);verts=[]
    for sign in [-1,1]:
        verts += [[cx+sign*w,Y(yy),Z(zz)] for yy,zz,cx,w in outline]
    faces=[tuple(reversed(range(n))),tuple(range(n,n*2))]
    faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
    return Mesh(verts,faces,'Head','ChitinLight',f'ALN_Head{region}_ChitinLight')

def build(ctx):
    ctx.loft_segments()
    # Projected palette uses reference illumination; restrict broad pieces to
    # family materials, then supply bright eyes, bone and sac as real geometry.
    allowed={
      'Head':{'Chitin','ChitinLight'},'UpperTorso':{'Chitin','ChitinLight','Flesh'},
      'LowerTorso':{'Chitin','Flesh'},'CannonHandle':{'Chitin'},
      'LeftHand':{'Chitin','Flesh'},'RightLowerArm':{'Flesh'},
      'LeftUpperArm':{'Chitin','Flesh'},'RightUpperArm':{'Chitin','Flesh'},
      'LeftLowerArm':{'Chitin','Flesh'}}
    for m in ctx.meshes:
        keep=allowed.get(m.part,{'Chitin','Flesh'})
        if m.colour not in keep:
            m.colour='Chitin' if m.colour!='Flesh' else 'Flesh'
    # Long striated neck is flesh; the master has no glowing chest core.
    for m in ctx.meshes:
        if 'Neck_' in m.name:m.colour='Flesh'
        if m.part=='CannonHandle':
            m.vertices[:,1]=Y(750)+(m.vertices[:,1]-Y(750))*.81
            m.vertices[:,2]=Z(497)+(m.vertices[:,2]-Z(497))*.72
        if m.part=='UpperTorso' and 'Neck_' not in m.name:
            m.vertices[:,1]=np.minimum(m.vertices[:,1],.34)
        if m.part.endswith(('UpperLeg','LowerLeg','Foot')) and m.colour=='Chitin':m.colour='ChitinLight'
        if m.part.endswith('UpperLeg'):
            # Round flesh volumes remain under overlapping separate shell plates.
            m.colour='ChitinLight'
            c=(m.vertices[:,0].max()+m.vertices[:,0].min())/2
            m.vertices[:,0]=c+(m.vertices[:,0]-c)*.98
    def add(m):ctx.meshes.append(m)
    add(crown([(606,276,.10,.33),(670,222,-.02,.39),(745,184,-.23,.24),
        (868,160,-.425,.016),(786,209,-.20,.20),(714,258,.02,.42)],'CrownPrimary'))
    add(crown([(669,268,-.16,.27),(733,226,-.25,.28),(829,193,-.42,.13),
        (932,177,-.62,.014),(819,239,-.34,.18),(755,278,-.11,.32)],'CrownSecondary'))
    def frontpoly(px,yp,part,col,region):
        m=shell([(X(a),Z(b)) for a,b in px],Y(yp),part,col,region)
        if part.endswith(('UpperLeg','LowerLeg','Foot')):
            for v in m.vertices:
                bounds=ctx.references['left'].extent('z',v[2])
                if bounds:v[1]+=bounds[0]-Y(yp)+.04
        add(m)
    # Pectorals and overlapping side ribs, five abdominal/pelvic shell tiles.
    frontpoly([(659,477),(712,457),(758,485),(759,535),(719,549),(671,529)],674,'UpperTorso','ChitinLight','PectoralR')
    frontpoly([(773,485),(824,457),(873,477),(861,529),(810,549),(773,535)],674,'UpperTorso','ChitinLight','PectoralL')
    for side in [-1,1]:
        def mirror(p):return [(766+side*(a-766),b) for a,b in p]
        for i in range(2):
            frontpoly(mirror([(780,542+i*29),(850-i*12,526+i*27),(858-i*12,554+i*26),(825-i*12,600+i*17)]),670+i*9,'UpperTorso','ChitinLight',f'Rib{side}{i}')
        frontpoly(mirror([(884,401),(929,412),(982,440),(936,467),(878,451)]),735,('Left' if side==1 else 'Right')+'UpperArm','Chitin',f'Shoulder{side}')
        frontpoly(mirror([(809,416),(835,351),(870,329),(889,365),(908,418),(863,443)]),808,'UpperTorso','Chitin',f'BackShoulder{side}')
        part=('Left' if side==1 else 'Right')+'UpperLeg'
        frontpoly(mirror([(851,690),(870,674),(892,721),(909,809),(883,923),(865,950),(822,916),(802,829),(826,742)]),700,part,'ChitinLight',f'Thigh{side}')
        part=('Left' if side==1 else 'Right')+'LowerLeg'
        frontpoly(mirror([(849,925),(871,911),(888,949),(880,983),(864,1014),(849,980)]),725,part,'ChitinLight',f'Knee{side}')
        frontpoly(mirror([(875,996),(912,1007),(925,1054),(912,1105),(900,1138),(870,1102),(864,1046)]),760,part,'ChitinLight',f'ShinHock{side}')
        part=('Left' if side==1 else 'Right')+'Foot'
        frontpoly(mirror([(891,1157),(920,1172),(916,1238),(937,1324),(925,1350),(910,1334),(891,1348),(875,1319),(895,1231)]),745,part,'ChitinLight',f'InstepGuard{side}')
    frontpoly([(1091,455),(1140,438),(1212,457),(1189,489),(1131,502),(1090,481)],730,'LeftLowerArm','Chitin','ForearmGuard')
    for i in range(4):
        row=605+i*40
        frontpoly([(714,row),(764,row+26),(813,row),(803,row+38),(764,row+65),(726,row+38)],706+(i*2), 'LowerTorso' if row>=640 else 'UpperTorso','Chitin',f'Abdomen{i}')
    # Five true claws, four long + opposing thumb; no continuous mitten web.
    fingers=[(1315,444,1424,484,804,791),(1320,468,1436,530,772,752),
             (1313,493,1406,582,734,708),(1297,512,1360,593,691,643),
             (1265,521,1315,579,680,629)]
    for i,(bx,bz,tx,tz,by,ty) in enumerate(fingers):
        add(claw([X(bx),Y(by),Z(bz)],[X(tx),Y(ty),Z(tz)],.155 if i<4 else .14,
            curve=[.05,0,.10],part='LeftHand',region=f'Finger{i+1}'))
    # Bone toe and rear heel geometry. Flatten only the sole plane at z=0.
    for side,c in [('Right',613),('Left',912)]:
        for i,dx in enumerate([-57,0,57]):
            add(toe(X(c+dx),Y(594+abs(dx)*.65),side+'Foot',f'Toe{i+1}'))
        add(orb([X(c),Y(785),.20],[.66,.91,.40],side+'Foot','ChitinLight','Sole',8,4))
        heel=spike([X(c),Y(865),.22],[X(c),Y(889),.02],.15,part=side+'Foot',region='Heel')
        heel.vertices[:,2]=np.maximum(heel.vertices[:,2],0);add(heel)
    # Visor pair follows swept cheeks; bridge remains dark.
    for s in [-1,1]:
        frontpoly([(766+s*13,265),(766+s*62,246),(766+s*57,268),(766+s*25,281)],615,'Head','Crimson',f'Visor{s}')
        frontpoly([(766+s*12,282),(766+s*76,266),(766+s*65,294),(766+s*30,307),(766,315)],630,'Head','ChitinLight',f'Cheek{s}')
        add(blade([(Y(622),Z(278)),(Y(641),Z(260)),(Y(710),Z(252)),(Y(676),Z(276))],.025,
            'yz',center=(s*.32,0,0),part='Head',colour='Crimson',region=f'VisorWrap{s}'))
    frontpoly([(743,278),(766,285),(789,278),(766,315)],620,'Head','ChitinLight','Beak')
    # Three pairs of smaller lateral nape points; the hidden side is inferred.
    for i in range(3):
        for sign in [-1,1]:
            add(spike([sign*.19,Y(786),Z(268+i*25)], [sign*.29,Y(876-i*35),Z(242+i*28)], .09-i*.013,
                      part='Head',colour='Chitin',region=f'Nape{sign}{i}'))
    # Central back bio-sac and its lower aperture. Shoulder red edges are one
    # connected organ; shell borders use the main loft, with raised dark ribs.
    add(orb([0,.50,5.48],[1.36,.80,1.56],'UpperTorso','Chitin','SacEnclosure',12,6))
    add(orb([0,.51,5.62],[1.04,.84,1.15],'UpperTorso','Crimson','Sac',12,6))
    add(orb([0,.50,5.05],[1.03,.82,.16],'UpperTorso','Crimson','SacLowerAperture',12,4))
    # Fused cannon: five longitudinal bone ribs, recessed energy seams, one bore.
    cy=Y(750);cz=Z(497)
    for i in range(5):
        t=2*math.pi*i/5+.22; radial=np.array([0,math.cos(t),math.sin(t)])
        tangent=np.cross([1,0,0],radial);rows=[]
        for xx,rr,rw in [(422,.39,.018),(365,.49,.17),(220,.44,.13),(122,.30,.016)]:
            c=np.array([X(xx),cy,cz])+radial*rr
            rows.append([c+rw*(.52*math.cos(a)*radial+math.sin(a)*tangent) for a in np.arange(8)*2*math.pi/8])
        rib=ring_mesh(rows,'CannonHandle','Bone',f'ALN_CannonHandleRib{i+1}_Bone')
        add(rib)
        seam=np.array([0,math.cos(t+math.pi/5),math.sin(t+math.pi/5)])
        add(claw(np.array([X(382),cy,cz])+seam*.43,np.array([X(160),cy,cz])+seam*.31,.045,
            curve=seam*.035,part='CannonHandle',colour='Crimson',region=f'Seam{i+1}'))
    add(ring([X(111),cy,cz],.31,.245,.09,'RightHand','Chitin','MuzzleCap'))
    add(ring([X(110),cy,cz],.255,.20,.035,'CannonHandle','Crimson','BoreRim'))
    add(orb([X(111),cy,cz],[.08,.41,.41],'CannonHandle','Crimson','Bore',16,7))
    ctx.equip('CannonHandle','RightLowerArm')
    ctx.attachment('Muzzle','CannonHandle',[X(101),cy,cz],[-1,0,0])
    for name,p in json.loads((ctx.folder/'joints.json').read_text()).items():ctx.joint(name,p)
    # Material islands remain disconnected closed detail solids, owned by one
    # rigid segment. This keeps the export below 40 single-material objects.
    # A three-view visual hull trims hidden outward thigh depth, where the
    # top reference occludes the legs behind the torso. Do not alter the toes.
    for m in ctx.meshes:
        if m.part.endswith(('UpperLeg','LowerLeg','Foot')) and m.colour!='Bone':
            for v in m.vertices:
                if v[2]<.7:continue
                bounds=ctx.references['top'].extent('x',v[0])
                if bounds:v[1]=v[1]*.55+np.clip(v[1],bounds[0],bounds[1])*.45
        if m.part=='CannonHandle':
            for v in m.vertices:
                bounds=ctx.references['top'].extent('x',v[0])
                if bounds:v[1]=v[1]*.12+np.clip(v[1],bounds[0],bounds[1])*.88
        # Elevation authority wins over the inconsistent top silhouette. A soft
        # boundary avoids collapsed faces on thin claws and armour tips.
        for v in m.vertices:
            bounds=ctx.references['left'].extent('z',v[2])
            if bounds:v[1]=v[1]*.08+np.clip(v[1],bounds[0],bounds[1])*.92
    groups=defaultdict(list)
    for mesh in ctx.meshes:groups[(mesh.part,mesh.colour)].append(mesh)
    ctx.meshes=[]
    for (part,colour),items in groups.items():
        vertices=[];faces=[];offset=0
        for m in items:
            vertices.extend(m.vertices);faces.extend(tuple(i+offset for i in f) for f in m.faces);offset+=len(m.vertices)
        ctx.add(Mesh(vertices,faces,part,colour,f'ALN_{part}_{colour}'))
