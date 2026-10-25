"""Lancer plates and retained anatomical inventory, using body-local helpers."""
import importlib.util
from pathlib import Path
import numpy as np
import math
from geometry import ring_mesh
from surface import raised_patch, tapered_detail
loader=importlib.util.spec_from_file_location('lancer_original_helpers',Path(__file__).with_name('build.py'))
legacy=importlib.util.module_from_spec(loader);loader.loader.exec_module(legacy)
X,Y,Z=legacy.X,legacy.Y,legacy.Z
claw,spike,blade,orb,ring=legacy.claw,legacy.spike,legacy.blade,legacy.orb,legacy.ring

def toe(cx,cy,part,region):
    # Elevated roots and a low tapered tip read as a nail from the front as
    # well as the side; the old flat-bottom rings read as round toe pebbles.
    rows=[]
    for yy,rx,zz,rz in [(cy+.50,.13,.34,.13),(cy+.25,.16,.26,.13),
                        (cy+.07,.095,.12,.075),(cy,.012,.018,.012)]:
        rows.append([[cx+rx*math.cos(t),yy,zz+rz*math.sin(t)] for t in np.arange(6)*2*math.pi/6])
    return ring_mesh(rows,part,'Bone',f'ALN_{part}{region}_Bone')

def add_details(ctx,surfaces,settings):
    records=[]
    def add(mesh):
        # Legacy helpers have mixed longitudinal directions. Closed details
        # must keep outward winding, including descending-X cannon ribs/rings.
        tri=mesh.vertices[mesh.triangles()]
        volume=np.einsum('ij,ij->i',tri[:,0],np.cross(tri[:,1],tri[:,2])).sum()/6
        if volume<0:
            mesh.faces=[tuple(reversed(face)) for face in mesh.faces]
        ctx.add(mesh); records.append({'name':mesh.name,'part':mesh.part,'colour':mesh.colour,'triangles':len(mesh.triangles())})
    def frontpoly(px,yp,part,col,region):
        outline=[[X(a),Y(yp),Z(b)] for a,b in px]
        if col=='Crimson':
            # Keep the visor on the head skin, not floating ahead of its beak.
            pieces,plates=raised_patch(surfaces[part],outline,colour='Chitin',region=region,depth=.04)
            for mesh in pieces:
                mesh.colour=col;mesh.name=f'ALN_{part}{region}_{col}';add(mesh)
            return
        pieces,plates=raised_patch(surfaces[part],outline,colour=col,region=region,depth=.055)
        for mesh in pieces: add(mesh)
        records.extend(plates)
    # Pectorals and overlapping side ribs, five abdominal/pelvic shell tiles.
    frontpoly([(659,477),(712,457),(761,485),(763,546),(740,571),(695,550),(671,529)],674,'UpperTorso','ChitinLight','PectoralR')
    frontpoly([(771,485),(824,457),(873,477),(861,529),(837,550),(792,571),(769,546)],674,'UpperTorso','ChitinLight','PectoralL')
    for side in [-1,1]:
        def mirror(p):return [(766+side*(a-766),b) for a,b in p]
        for i in range(2):
            frontpoly(mirror([(780,542+i*29),(850-i*12,526+i*27),(858-i*12,554+i*26),(825-i*12,600+i*17)]),670+i*9,'UpperTorso','ChitinLight',f'Rib{side}{i}')
        frontpoly(mirror([(884,401),(929,412),(982,440),(936,467),(878,451)]),735,('Left' if side==1 else 'Right')+'UpperArm','Chitin',f'Shoulder{side}')
        shoulder=('Left' if side==1 else 'Right')+'UpperArm'
        cap=[[side*x,y,5.65] for x,y in [(.64,-.24),(.85,-.39),(1.22,-.25),(1.27,.10),(.96,.35),(.65,.23)]]
        pieces,_=raised_patch(surfaces[shoulder],cap,colour='Chitin',region=f'ShoulderCap{side}',depth=.045,normal=(0,0,1))
        for mesh in pieces:add(mesh)
        # The rear enclosure is behind the neck. Conforming these outlines to
        # the front of UpperTorso created two detached collar horns.
        enclosure=legacy.shell([(X(a),Z(b)) for a,b in mirror([(809,416),(835,351),(870,329),(889,365),(908,418),(863,443)])],
            .44,'UpperTorso','Chitin',f'BackShoulder{side}',back=.10)
        # Legacy shell's rear cap repeats its front winding; the six seam
        # edges then point the same way on both incident faces.
        enclosure.faces[-1]=tuple(reversed(enclosure.faces[-1]))
        add(enclosure)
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
        add(claw([X(bx),Y(by),Z(bz)],[X(tx),Y(ty),Z(tz)],.235 if i<4 else .20,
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
        pieces,_=raised_patch(surfaces['Head'],[[s*.32,Y(a),Z(b)] for a,b in [(622,278),(641,260),(710,252),(676,276)]],
            colour='Chitin',region=f'VisorWrap{s}',depth=.04,normal=(s,0,0))
        for mesh in pieces:
            mesh.colour='Crimson';mesh.name=f'ALN_HeadVisorWrap{s}_Crimson';add(mesh)
    frontpoly([(743,278),(766,285),(789,278),(766,315)],620,'Head','ChitinLight','Beak')
    # Three pairs of smaller lateral nape points; the hidden side is inferred.
    for i in range(3):
        for sign in [-1,1]:
            add(spike([sign*.19,Y(786),Z(268+i*25)], [sign*.29,Y(876-i*35),Z(242+i*28)], .09-i*.013,
                      part='Head',colour='Chitin',region=f'Nape{sign}{i}'))
    # Central back bio-sac and its lower aperture. Shoulder red edges are one
    # connected organ; shell borders use the main loft, with raised dark ribs.
    add(orb([0,.50,5.48],[1.36,.80,1.56],'UpperTorso','Chitin','SacEnclosure',12,6))
    # Lateral sac shoulders wrap out of the enclosure, retaining one connected organ.
    add(orb([0,.51,5.62],[1.38,.84,1.15],'UpperTorso','Crimson','Sac',12,6))
    add(orb([0,.50,5.05],[1.03,.82,.16],'UpperTorso','Crimson','SacLowerAperture',8,3))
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
    add(orb([X(111),cy,cz],[.08,.41,.41],'CannonHandle','Crimson','Bore',16,4))
    # Four slender front neck tendons preserve the long flesh neck read.
    from mathutils import Vector
    from mathutils.bvhtree import BVHTree
    neck_tree=BVHTree.FromPolygons(surfaces['UpperTorso'].vertices.tolist(),surfaces['UpperTorso'].faces,all_triangles=True)
    for i,x in enumerate([-.22,-.08,.08,.22]):
        path=[]
        for xx,z in [(x*1.4,5.58),(x,5.94),(x*.85,6.34)]:
            hit,_,_,_=neck_tree.ray_cast(Vector((xx,-3,z)),Vector((0,1,0)),6)
            path.append([xx,float(hit.y)-.012 if hit is not None else -.30,z])
        add(tapered_detail(path,[.026,.022,.012],part='UpperTorso',colour='Flesh',region=f'NeckTendon{i}',sides=6,spacing=.25,u=(1,0,0)))
    # Relief stays close to the measured side silhouette. This continuous
    # 0.08-stud correction only removes excess depth; it does not carve a hull.
    for mesh in ctx.meshes:
        for vertex in mesh.vertices:
            bounds=ctx.references['left'].extent('z',vertex[2])
            if bounds is not None:
                target=np.clip(vertex[1],bounds[0]+.004,bounds[1]-.004)
                vertex[1]+=np.clip(target-vertex[1],-.08,.08)*.9
            # Front and mirrored back have genuinely different leg outlines.
            # Use a modest, explicit 40% rear-profile compromise, keeping the
            # original calibration, joints and smooth surface construction.
            if mesh.part.endswith(('UpperLeg','LowerLeg','Foot')) and vertex[2]>.48:
                side=-1 if mesh.part.startswith('Right') else 1
                clip={'x':[-1.7,-.12] if side<0 else [.12,1.7]}
                front=ctx.references['front'].extent('z',vertex[2],clip)
                back=ctx.references['back'].extent('z',vertex[2],clip)
                if front is not None and back is not None:
                    span=front[1]-front[0]
                    if span>.04:
                        t=np.clip((vertex[0]-front[0])/span,0,1)
                        desired=back[0]+t*(back[1]-back[0])
                        vertex[0]+=.40*np.clip(desired-vertex[0],-.16,.16)
            if mesh.part.endswith(('UpperArm','LowerArm','Hand')) and mesh.part!='RightHand':
                vertex[2]-=.035
            if mesh.part=='CannonHandle':
                vertex[2]-=.025*np.clip((vertex[0]-X(120))/(X(422)-X(120)),0,1)
    return records
