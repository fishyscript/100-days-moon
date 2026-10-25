"""Master-specific thin anatomy; no edits to rig pivots or animation sources."""
import importlib.util
from pathlib import Path
import numpy as np
from geometry import Mesh,ring_mesh
from surface import tapered_detail,raised_patch


def blade_meshes(ctx):
    # Paired outer spine/inner cutting-edge stations in the fixed front image.
    # A bevel ridge gives a thick spine and a knife edge, not an extrusion slab.
    outer=np.array([[435,239],[356,239],[280,269],[212,313],[160,365],[126,421],[107,479],[102,536],[107,585]],float)
    inner=np.array([[436,277],[398,308],[330,328],[267,357],[210,399],[161,451],[126,518],[112,558],[107.4,585]],float)
    scale=6.6/900
    def world(points):return np.column_stack(((points[:,0]-794)*scale,(963-points[:,1])*scale))
    out,ins=world(outer),world(inner);rings=[];edge_front=[];edge_back=[]
    for i,(a,b) in enumerate(zip(out,ins)):
        cx=(a[0]+b[0])/2
        extent=ctx.references['top'].extent('x',float(cx),{'y':[-1.0,.5]})
        cy=(sum(extent)/2 if extent else -.05)
        thickness=(min(.24,(extent[1]-extent[0])*.47) if extent else .14)
        thickness=max(.003,thickness*(1 if i<7 else .6 if i==7 else .025))
        ridge=a*.64+b*.36
        # In local longitudinal order this winding is corrected below.
        ea=ctx.references['top'].extent('x',float(a[0]),{'y':[-1.0,.5]}) or (-.1,.1)
        eb=ctx.references['top'].extent('x',float(b[0]),{'y':[-1.0,.5]}) or (-.1,.1)
        edge_y=eb[0]+.03
        rings.append([[a[0],ea[0]+.02,a[1]],[ridge[0],cy-thickness,ridge[1]],
                      [b[0],edge_y-.006,b[1]],[b[0],edge_y+.006,b[1]],
                      [ridge[0],cy+thickness,ridge[1]],[a[0],ea[1]-.02,a[1]]])
        groove=a*.04+b*.96;edge_front.append([groove[0],edge_y-.015,groove[1]])
        edge_back.append([groove[0],edge_y+.015,groove[1]])
    mesh=ring_mesh(rings,'SwordHandle','Bone','ALN_SwordHandleBlade_Bone')
    from geometry import mesh_stats
    if mesh_stats(mesh)['signed_volume']<0:mesh.faces=[tuple(reversed(f)) for f in mesh.faces]
    ctx.add(mesh)
    for name,path in [('EdgeFront',edge_front),('EdgeBack',edge_back)]:
        ctx.add(tapered_detail(path,[.019]*7+[.012,.002],part='SwordHandle',colour='Crimson',region=name,
                               sides=3,spacing=.40,u=[0,1,0],flatten=.55))
    return {'name':'bone crescent','part':'SwordHandle','spine_max_half_thickness':.24,
            'edge_half_thickness':.006,'neon_grooves':2}


def add_details(ctx,surfaces,settings):
    # Reuse authored landmark coordinates without changing or calling the legacy
    # loft/paint path. Suppress its final material merge to preserve detail names.
    path=Path(__file__).with_name('build.py')
    spec=importlib.util.spec_from_file_location('scythe_legacy_detail_landmarks',path)
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
    module.merge_materials=lambda c:None
    class Collector:
        def __init__(self):self.meshes=[];self.references=ctx.references
        def loft_segments(self):pass
        def add(self,m):self.meshes.append(m)
        def joint(self,*args):pass
        def equip(self,*args):pass
    collector=Collector();module.build(collector)
    records=[]
    for mesh in collector.meshes:
        name=mesh.name
        if any(word in name for word in ['Pectoral','Abdominal','Core','Tendon','JawProng','Tooth']):continue
        if mesh.part.endswith('Foot'):continue
        if 'Dorsal' in name and mesh.colour=='Bone':continue
        if mesh.part.endswith('UpperLeg') and 'Thigh' in name:continue
        shell=(len(mesh.vertices)-1)%2==0 and all(len(f)==3 for f in mesh.faces[::2][:-1])
        patch=(mesh.part=='UpperTorso' and 'Pectoral' in name)
        patch |= mesh.part.endswith('UpperArm') and 'Shoulder' in name and 'Rim' not in name
        patch |= mesh.part.endswith('LowerArm') and name.endswith('Plate_Chitin') and 'Dorsal' not in name
        patch |= mesh.part.endswith('UpperLeg') and 'Thigh' in name
        patch |= mesh.part.endswith('LowerLeg') and 'Shin' in name
        if patch:
            n=(len(mesh.vertices)-1)//2
            outline=mesh.vertices[:n].copy();center=outline.mean(axis=0)
            factor=1.0
            outline[:,[0,2]]=center[[0,2]]+(outline[:,[0,2]]-center[[0,2]])*factor
            pieces,plate_record=raised_patch(surfaces[mesh.part],outline,colour=mesh.colour,
                                             region=name.split('_')[1],depth=.065,references=ctx.references)
            for piece in pieces:ctx.add(piece)
            records.extend(plate_record);continue
        keep=(mesh.part=='Head' and any(word in name for word in ['Cheek','RearCrown','CrownUndercut','Tendon','JawProng','Tooth']))
        keep |= mesh.part=='UpperTorso' and any(word in name for word in ['Dorsal','Core','Abdominal'])
        keep |= mesh.part=='LowerTorso' and 'Abdominal' in name
        keep |= mesh.part.endswith('Foot') and any(word in name for word in ['Toe','Hock','HeelPad'])
        keep |= mesh.part.endswith('LowerLeg') and 'Knee' in name
        keep |= mesh.part.endswith('Hand') and any(word in name for word in ['Claw','Tucked'])
        keep |= mesh.part.endswith('UpperArm') and 'Cap_Chitin' in name
        keep |= mesh.part.endswith('LowerArm') and 'DorsalPlate' in name
        if not keep:continue
        if 'Dorsal' in name and mesh.colour=='Bone':mesh.vertices[:,0]*=1.4
        if mesh.part.endswith('UpperArm') and 'Cap_Chitin' in name:
            center=np.array([(-1 if mesh.part.startswith('Right') else 1)*.98,0,5.25])
            mesh.vertices=center+(mesh.vertices-center)*[1.0,1.3,1.3]
            mesh.vertices[:,2]-=.045
        if mesh.part=='LeftHand' and 'Claw' in name:
            index=int(name.split('Claw')[1].split('_')[0])-1
            rings=mesh.vertices.reshape(7,8,3)
            for j in range(7):rings[j,:,2]+=.08*(1-j/6)
            starts=[.10,-.05,-.25];ends=[-.02,-.32,-.60]
            for j in range(7):rings[j,:,1]+=starts[index]*(1-j/6)+ends[index]*j/6-rings[j,:,1].mean()
            mesh=ring_mesh(rings[:,[0,1,3,4,5,7]],mesh.part,mesh.colour,name)
        # Keep exactly three individual claws/toes, with enough rings for curvature.
        if len(mesh.vertices)==56 and any(word in name for word in ['Toe','Claw','Tucked','JawProng']):
            stations=[0,3,6] if 'ToeBase' in name or 'Tucked' in name else [0,2,4,6]
            sides=[0,2,4,6] if 'Tucked' in name else [0,1,3,4,5,7]
            mesh=ring_mesh(mesh.vertices.reshape(7,8,3)[stations][:,sides],mesh.part,mesh.colour,name)
        if mesh.part.endswith('Foot') and 'Toe' in name:mesh.vertices[:,1]-=.04
        if 'Tooth' in name:mesh=ring_mesh(mesh.vertices.reshape(3,8,3)[:,::2],mesh.part,mesh.colour,name)
        if 'Tucked' in name:mesh.colour='Bone';mesh.name=name.rsplit('_',1)[0]+'_Bone'
        if 'Tucked' in name:mesh.vertices[:,1]+=.22
        # Legacy input shell mirrored on -X had inward normals. Ensure outward
        # winding for all closed thin anatomy before exports and flat shading.
        from geometry import mesh_stats
        if mesh_stats(mesh)['signed_volume']<0:mesh.faces=[tuple(reversed(f)) for f in mesh.faces]
        if mesh.part.endswith('UpperArm') and 'Cap_Chitin' in name:
            from surface import split_colours
            normals=mesh.face_geometry()[1]
            labels=['ChitinLight' if n[2]>.2 or n[1]<-.35 else 'Chitin' for n in normals]
            for piece in split_colours(mesh,labels,'Pauldron'):ctx.add(piece)
        else:ctx.add(mesh)
        records.append({'name':mesh.name,'part':mesh.part,'triangles':len(mesh.triangles())})
    for side,s in [('Right',-1),('Left',1)]:
        part=side+'Foot';cx=s*.72
        outline=[[cx-.19,.49,1.50],[cx-.18,.13,.80],[cx-.27,-.22,.38],[cx,.0,.25],
                 [cx+.27,-.22,.38],[cx+.18,.13,.80],[cx+.19,.49,1.50]]
        # Sampled wrapped foot armour already supplies this region.
        part=side+'Hand'
        outline=[[s*x,y,z] for x,y,z in [(3.3,-.25,5.18),(3.63,-.26,5.22),(3.87,-.24,5.04),(3.68,-.28,4.75),(3.34,-.24,4.83)]]
        if side=='Right':outline=[[x,y,z-.32] for x,y,z in outline]
        pieces,record=raised_patch(surfaces[part],outline,region='HandBack',depth=.05,references=ctx.references)
        for piece in pieces:ctx.add(piece)
        records.extend(record)
    records.append(blade_meshes(ctx))
    # Continuous cheek/jaw rim and wrapped eye band follow the same crown arc.
    rings=[]
    for y,z,rx,rz in [(0,6.15,.17,.06),(-.5,5.94,.29,.08),(-1,5.78,.30,.06),(-1.4,5.76,.24,.045),(-1.6,5.78,.16,.03)]:
        rings.append([[rx*np.cos(a),y,z+rz*np.sin(a)] for a in np.arange(8)*np.pi/4])
    jaw=ring_mesh(rings,'Head','ChitinLight','ALN_HeadJawRim_ChitinLight');ctx.add(jaw)
    points=np.array([[-.30,-.97,5.90],[-.285,-1.30,5.83],[-.17,-1.57,5.825],[0,-1.63,5.825],
                     [.17,-1.57,5.825],[.285,-1.30,5.83],[.30,-.97,5.90]])
    from surface import path_frames
    centers,_,u,v=path_frames(points,.12,[0,0,1]);rings=[]
    for c,a,b in zip(centers,u,v):rings.append([c+a*.035+b*.01,c-a*.035+b*.01,c-a*.035-b*.01,c+a*.035-b*.01])
    ctx.add(ring_mesh(rings,'Head','Crimson','ALN_HeadWrappedEye_Crimson'))
    records.extend([{'name':'continuous jaw rim','part':'Head'},{'name':'single wrapped eye band','part':'Head'}])
    import sys
    if str(ctx.folder) not in sys.path: sys.path.insert(0,str(ctx.folder))
    from refinement_details import add_refinements
    records.extend(add_refinements(ctx,surfaces))
    return records
