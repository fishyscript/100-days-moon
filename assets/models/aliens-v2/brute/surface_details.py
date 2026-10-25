"""Master-derived Brute plates, fissures, six dorsal spines and crystal club."""
import json
import numpy as np
from geometry import Mesh, write_json, ring_mesh
from surface import raised_patch, tapered_detail, plate_relief

def add_details(ctx,surfaces,settings):
    details=json.loads((ctx.folder/'carve-details.json').read_text())['details']
    records=[]
    underbody=list(ctx.meshes)
    front_plates=[]
    for item in details:
        name=item['name'];part=item['part'];colour=item['colour']
        if any(tag in name for tag in ('Crack','BackPlate','Crown','Tusk','Eye')):continue
        if part.endswith('UpperArm') and 'Guard' in name:continue
        vertices=np.array(item['vertices'],float)
        is_plate=('Guard' in name or 'Pectoral' in name or 'Abdomen' in name or 'Jaw' in name)
        if is_plate:
            n=(len(vertices)-1)//3
            outline=vertices[:n]
            if part=='Head':
                ctx.add(Mesh(vertices,item['faces'],part,colour,name));continue
            pieces,_=raised_patch(surfaces[part],outline,colour=colour,
                region=name.split('_')[1].replace(part,''),depth=.06)
            for m in pieces:ctx.add(m);front_plates.append(m)
            records.append({'name':name,'kind':'conformed closed plate','depth':.06})
        elif any(tag in name for tag in ('Toe','Claw','Tusk','Tooth','DorsalSpine','Eye','Knuckle')) or part=='ClubHandle':
            ctx.add(Mesh(vertices,item['faces'],part,colour,name))
            records.append({'name':name,'kind':'preserved master detail'})

    # The carve capture omitted non-conforming equipment pieces; recover their
    # original full-volume geometry instead of retaining crystal fragments alone.
    import importlib.util
    spec=importlib.util.spec_from_file_location('brute_legacy',ctx.folder/'build.py')
    legacy=importlib.util.module_from_spec(spec);spec.loader.exec_module(legacy)
    for side in ['Left','Right']:
        for i in range(3):
            xx=5.85 if side=='Left' else -5.96
            ctx.add(legacy.ellipsoid([xx,-.46+i*.38,5.18],[.48,.37,.44],
                side+'Hand','Flesh',f'Knuckle{i}',6))
            records.append({'name':f'{side}HandKnuckle{i}','kind':'flesh finger joint'})
    for s in [-1,1]:
        ctx.add(legacy.tusk([s*.48,-1.50,6.18],[s*.44,-2.12,5.50],.20,
            curve=[s*.13,-.04,0],part='Head',region=f'Tusk{s}'))
        records.append({'name':f'Tusk{s}','kind':'curved bone tusk; front/side contour corrected'})
        ctx.add(legacy.ellipsoid([s*.247,-2.14,(1072-246)*.0076],[.13,.07,.105],
            'Head','Crimson',f'Eye{s}',6))
        part=('Left' if s>0 else 'Right')+'UpperArm'
        # One rounded pauldron canopy with a closed relief rim, not a traced
        # planar patch whose inboard tip becomes a spear when the arm lowers.
        center=np.array([s*1.90,.04,5.93])
        # Patch has degenerate poles if sampled exactly at 0/pi; inset those
        # stations to create a finite rim along the underside of the canopy.
        vertices=[];theta=np.linspace(.12,np.pi-.12,7)
        for a in np.linspace(-np.pi*.50,np.pi*.50,9):
            for b in theta:
                vertices.append(center+np.array([.81*np.cos(b),.88*np.sin(b)*np.sin(a),.72*np.sin(b)*np.cos(a)]))
        faces=[]
        for i in range(8):
            for j in range(6):
                a=i*7+j;b=a+1;c=a+8;d=a+7
                faces.extend([(a,b,c),(a,c,d)])
        skin=Mesh(vertices,faces,part,'Chitin')
        centers,normals,_=skin.face_geometry()
        if np.mean(np.einsum('ij,ij->i',normals,centers-center))<0:skin.faces=[tuple(reversed(f)) for f in skin.faces]
        pieces,_=plate_relief(skin,['Chitin']*len(faces),['RoundedPauldron']*len(faces),.06)
        for m in pieces:
            if m.colour!='Flesh':
                m.name=f'ALN_{part}RoundedPauldron_{m.colour}';ctx.add(m)
        records.append({'name':part+' RoundedPauldron','kind':'domed closed relief shell','depth':.06})
        outline=[[s*x,y,z] for x,y,z in [(.48,-.4,6.75),(1.02,-.18,6.67),(1.26,-.2,6.32),
            (1.05,-.55,5.72),(.75,-.8,5.44),(.57,-.65,5.72)]]
        pieces,_=raised_patch(surfaces['UpperTorso'],outline,colour='Chitin',region=f'Collar{s}',depth=.06)
        for m in pieces:ctx.add(m);front_plates.append(m)
    # Raised continuous carapace on the rear of the domed body.
    surf=surfaces['UpperTorso'];centers,normals,_=surf.face_geometry()
    labels=['Chitin' if c[1]>.25 and c[2]>4.05 else 'Flesh' for c in centers]
    pieces,_=plate_relief(surf,labels,['DorsalCarapace']*len(labels),.055)
    for m in pieces:
        if m.colour!='Flesh':
            m.name=m.name.replace('Plate','DorsalPlate');ctx.add(m)
    wx=(207-997)*.0076;wy=.55;cz=(1072-723)*.0076
    theta=np.arange(8)*2*np.pi/8
    rings=[np.column_stack([wx+np.cos(theta)*r,wy+np.sin(theta)*r,np.full(8,zz)])
        for zz,r in [(3.23,.18),(3.58,.13),(5.75,.10),(5.87,.16)]]
    ctx.add(ring_mesh(rings,'ClubHandle','Bone','ALN_ClubHandleShaft_Bone'))
    ctx.add(legacy.ellipsoid([wx,wy,(1072-306)*.0076],[.37,.33,.40],'ClubHandle','Bone','Pommel',6))
    ctx.add(legacy.ellipsoid([wx+.07,wy,cz],[.91,.85,1.46],'ClubHandle','CrimsonDark','Core',7))
    for i,(dx,dy) in enumerate([(-.43,0),(.38,.07),(0,-.36)]):
        ctx.add(legacy._taper([wx+dx,wy+dy,(1072-744)*.0076],
            [wx+dx*1.15,wy+dy,(1072-623)*.0076],.125,[0,0,.12],
            'ClubHandle','Bone',f'Casing{i}',sides=6,rings=4))
    records.append({'name':'Complete club','kind':'bone shaft/pommel, dark crystal core, five Neon crystals, three bone casing prongs'})

    # Broad low-poly armour faces must not be pierced by the denser curved skin
    # beneath them. Recess only that skin, inside the actual projected armour.
    for plate in front_plates:
        tri=plate.vertices[plate.triangles()]
        a,b,c=tri[:,0],tri[:,1],tri[:,2]
        den=(b[:,2]-c[:,2])*(a[:,0]-c[:,0])+(c[:,0]-b[:,0])*(a[:,2]-c[:,2])
        valid=abs(den)>1e-9;den=np.where(valid,den,1)
        for skin in underbody:
            if skin.part!=plate.part:continue
            for vtx in skin.vertices:
                xx,_,zz=vtx
                u=((b[:,2]-c[:,2])*(xx-c[:,0])+(c[:,0]-b[:,0])*(zz-c[:,2]))/den
                v=((c[:,2]-a[:,2])*(xx-c[:,0])+(a[:,0]-c[:,0])*(zz-c[:,2]))/den
                good=valid&(u>=0)&(v>=0)&(u+v<=1)
                if good.any():
                    yy=u*a[:,1]+v*b[:,1]+(1-u-v)*c[:,1]
                    vtx[1]=max(vtx[1],float(yy[good].min())+.028)

    # Project continuous thin crack ribbons onto the actual raised plate faces.
    # This replaces bars buried inside an unrelated carve hull.
    tris=np.concatenate([m.vertices[m.triangles()] for m in ctx.meshes if m.part=='UpperTorso'])
    def front_y(xx,zz):
        a,b,c=tris[:,0],tris[:,1],tris[:,2]
        den=(b[:,2]-c[:,2])*(a[:,0]-c[:,0])+(c[:,0]-b[:,0])*(a[:,2]-c[:,2])
        valid=abs(den)>1e-9;den=np.where(valid,den,1)
        u=((b[:,2]-c[:,2])*(xx-c[:,0])+(c[:,0]-b[:,0])*(zz-c[:,2]))/den
        v=((c[:,2]-a[:,2])*(xx-c[:,0])+(a[:,0]-c[:,0])*(zz-c[:,2]))/den
        good=valid&(u>=0)&(v>=0)&(u+v<=1)
        yy=u*a[:,1]+v*b[:,1]+(1-u-v)*c[:,1]
        return float(yy[good].min())-.018 if good.any() else -1.50
    paths=[[(852,392),(879,419),(901,430),(912,461),(930,478),(938,510),(955,538)],
           [(1144,391),(1121,435),(1103,450),(1089,485),(1064,520),(1046,537)],
           [(998,416),(993,466),(1002,492),(990,523),(1006,542),(997,584)],
           [(955,538),(977,529),(990,523),(1022,530),(1046,537)]]
    for j,path in enumerate(paths):
        vv=[]
        for k,(a,b) in enumerate(zip(path,path[1:])):
            aa=np.array([(a[0]-997)*.0076,0,(1072-a[1])*.0076])
            bb=np.array([(b[0]-997)*.0076,0,(1072-b[1])*.0076])
            cross=np.cross(bb-aa,[0,1,0]);cross=cross/np.linalg.norm(cross)*(.024 if j!=1 else .017)
            for t in np.linspace(0,1,4,endpoint=k==len(path)-2):
                center=aa*(1-t)+bb*t
                for q in [center+cross,center-cross]:
                    q[1]=front_y(q[0],q[2]);vv.append(q)
        faces=[(2*i,2*i+1,2*i+3,2*i+2) for i in range(len(vv)//2-1)]
        ctx.add(Mesh(vv,faces,'UpperTorso','Crimson',f'ALN_UpperTorsoFissure{j}_Crimson'))
    records.append({'name':'Chest fissures','branches':4,'kind':'surface conforming Neon'})
    for j,(zz,rx,rz) in enumerate([(4.17,.13,.17),(4.48,.075,.23)]):
        yy=front_y(0,zz)-.015
        vv=[[0,yy,zz+rz],[rx,yy,zz],[0,yy,zz-rz],[-rx,yy,zz],
            [0,yy-.10,zz],[0,yy+.018,zz]]
        ff=[(i,(i+1)%4,4) for i in range(4)]+[((i+1)%4,i,5) for i in range(4)]
        ctx.add(Mesh(vv,ff,'UpperTorso','Crimson',f'ALN_UpperTorsoFissureCore{j}_Crimson'))
    for mesh in ctx.meshes:
        if mesh.part=='ClubHandle':
            # Pitch the straight weapon about its actual grip, keeping the shaft
            # through the fist while its heavy head hangs behind in the side view.
            angle=np.radians(22);dy=mesh.vertices[:,1]-.55;dz=mesh.vertices[:,2]-5.18
            mesh.vertices[:,1]=.35+np.cos(angle)*dy-np.sin(angle)*dz
            mesh.vertices[:,2]=5.18+np.sin(angle)*dy+np.cos(angle)*dz
        if mesh.part.endswith('Foot'):
            front=mesh.vertices[:,1]<-.55
            mesh.vertices[front,1]=-.55+(mesh.vertices[front,1]+.55)*1.18
        if mesh.part.endswith('UpperLeg'):
            rear=mesh.vertices[:,1]>.1
            mesh.vertices[rear,1]=.1+(mesh.vertices[rear,1]-.1)*.78
    write_json(ctx.folder/'surface-feature-inventory.json',records)
    return records
