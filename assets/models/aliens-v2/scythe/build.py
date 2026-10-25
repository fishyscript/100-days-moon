"""Scythe: measured silhouette lofts and rigid master-specific chitin details.

Local merge helper groups disconnected details by part/material to respect the
40-object limit; it does not alter the shared kit or reference images.
"""
import numpy as np
from collections import defaultdict
from geometry import Mesh, ring_mesh
from details import claw, spike, blade, plate, glow_patch, eye_slit

S=6.6/900
def X(p):return (p-794)*S
def Y(p):return (p-819)*S
def Z(p):return (963-p)*S

def merge_materials(ctx):
    groups=defaultdict(list)
    for mesh in ctx.meshes:
        if any(tag in mesh.name for tag in ('ToeBase','Toe0','Toe1','Toe2','Claw','Tucked','JawProng')) and len(mesh.vertices)==56:
            stations=[0,3,6] if 'Toe' in mesh.name else [0,2,4,6]
            mesh=ring_mesh(mesh.vertices.reshape(7,8,3)[stations],mesh.part,mesh.colour,mesh.name)
        if 'Tooth' in mesh.name:
            mesh=ring_mesh(mesh.vertices.reshape(3,8,3)[:,::2],mesh.part,mesh.colour,mesh.name)
        if mesh.part.endswith('Foot') and mesh.colour=='ChitinLight':mesh.colour='Chitin'
        if mesh.part=='LowerTorso' and mesh.colour=='Flesh':mesh.colour='ChitinLight'
        if mesh.part.endswith('UpperArm') and mesh.colour=='ChitinLight':mesh.colour='Chitin'
        if mesh.part.endswith('UpperLeg') and mesh.colour=='Flesh':mesh.colour='ChitinLight'
        # Warm lit chitin in generated refs is mapped back to the two chitin
        # swatches; flesh is reserved for anatomical joints/tendons.
        groups[(mesh.part,mesh.colour)].append(mesh)
    ctx.meshes=[]
    for (part,colour),meshes in groups.items():
        verts=[];faces=[];offset=0
        for m in meshes:
            verts.extend(m.vertices);faces.extend(tuple(i+offset for i in f) for f in m.faces);offset+=len(m.vertices)
        ctx.add(Mesh(verts,faces,part,colour))

def shell(ctx,part,region,outline,depth,colour='ChitinLight'):
    """Ridged faceted plate over a front-plane anatomical outline."""
    pts=np.asarray(outline,float);center=pts.mean(axis=0);center[1]-=depth
    rear=pts.copy();rear[:,1]+=.045
    n=len(pts);vertices=np.vstack([pts,center,rear]);faces=[]
    for i in range(n):
        j=(i+1)%n;faces.extend([(i,j,n),(i,n+1+i,n+1+j,j)])
    faces.append(tuple(range(n+1,2*n+1)))
    ctx.add(Mesh(vertices,faces,part,colour,f'ALN_{part}{region}_{colour}'))

def build(ctx):
    ctx.loft_segments()
    for m in ctx.meshes:
        if m.colour=='Bone':m.colour='ChitinLight'
        if m.part=='Head' and m.colour=='Flesh' and 'Neck' not in m.name:m.colour='ChitinLight'
        if 'Neck' in m.name:
            for v in m.vertices:
                t=np.clip((v[2]-5.04)/.66,0,1)
                v[0]*=1-.35*t
                v[1]=-.04-.12*t+(v[1]+.06)*.87
        # The sampled arm profile includes the shoulder cap; the flesh underbody
        # occupies the inner 80%, with the raised shell outside it.
        if m.part.endswith('UpperArm'):
            m.vertices[:,2]=5.05+(m.vertices[:,2]-5.05)*.78
        if m.part.endswith('Foot'):
            m.vertices[:,1]-=.02*np.maximum(0,(.7-m.vertices[:,2])/.7)
    # The side image contains separated rear crown tips. A vertical silhouette
    # loft bridges those intervals into tiers; use a longitudinal wedge instead
    # so the master crown remains one continuous swept carapace.
    ctx.meshes=[m for m in ctx.meshes if m.part!='Head' or 'Neck' in m.name]
    crown=[]
    for yy,top,bottom,width in [(-1.59,5.9,5.78,.18),(-1.4,6.11,5.77,.31),(-1.,6.33,5.86,.36),(-.5,6.49,6.02,.33),(0.,6.59,6.25,.18),(.24,6.6,6.575,.012)]:
        cz=(top+bottom)/2;rz=(top-bottom)/2
        crown.append([[width*np.cos(a),yy,cz+rz*np.sin(a)] for a in -np.arange(8)*np.pi/4])
    ctx.add(ring_mesh(crown,'Head','Chitin','ALN_HeadCrown_Chitin'))
    ctx.add(blade([(-1.0,5.84),(-.5,5.73),(-.13,5.78),(-.2,6.10),(-.6,6.12)],.48,'yz',part='Head',colour='ChitinLight',region='Cheek'))
    ctx.add(blade([(-.60,6.06),(.46,6.52),(-.05,6.46),(-.70,6.22)],.36,'yz',part='Head',colour='Flesh',region='RearCrown'))
    ctx.add(blade([(-.38,5.99),(.12,6.20),(-.47,6.14)],.32,'yz',part='Head',colour='Chitin',region='CrownUndercut'))
    ctx.joint('Root',[0,0,Z(476)]);ctx.joint('Waist',[0,Y(809),Z(427)]);ctx.joint('Neck',[0,Y(803),Z(264)])
    for side,sgn in [('Right',-1),('Left',1)]:
        ctx.joint(side+'Shoulder',[sgn*.704,Y(824),Z(275)])
        ctx.joint(side+'Elbow',[sgn*1.973,Y(824),Z(275)])
        ctx.joint(side+'Wrist',[sgn*3.373,Y(824),Z(280)])
        ctx.joint(side+'Hip',[sgn*.33,0,Z(476)])
        ctx.joint(side+'Knee',[sgn*.605,Y(803),Z(641)])
        ctx.joint(side+'Ankle',[sgn*.642,Y(899),Z(755)])
        # Shoulder, forearm and thigh/shin armour follow the tapered anatomical
        # contour rather than a stack of box primitives.
        shell(ctx,side+'UpperArm','Shoulder',[[sgn*u,v,w] for u,v,w in [( .64,-.29,5.37),(1.06,-.35,5.53),(1.46,-.22,5.3),(1.12,-.43,5.02),(.7,-.28,5.05)]],.12,'Chitin')
        shell(ctx,side+'UpperArm','ShoulderRim',[[sgn*u,v,w] for u,v,w in [(.56,-.12,5.17),(.63,-.18,5.46),(1.1,-.15,5.5),(1.44,-.13,5.25),(1.04,-.27,5.02),(.65,-.2,5.01)]],.11,'ChitinLight')
        rings=[]
        for u,ry,rz,cz in [(.60,.21,.19,5.23),(.79,.31,.28,5.25),(1.08,.34,.23,5.28),(1.43,.08,.055,5.27)]:
            rings.append([[sgn*u,ry*np.cos(a),cz+rz*np.sin(a)] for a in np.arange(8)*np.pi/4])
        if sgn<0:rings=rings[::-1]
        ctx.add(ring_mesh(rings,side+'UpperArm','Chitin',f'ALN_{side}UpperArmCap_Chitin'))
        shell(ctx,side+'LowerArm','Plate',[[sgn*u,v,w] for u,v,w in [(1.92,-.2,5.15),(2.35,-.24,5.39),(3.32,-.14,5.13),(2.7,-.27,4.83),(2.12,-.2,4.81)]],.08,'Chitin')
        ctx.add(blade([(sgn*u,v) for u,v in [(2.04,.1),(2.24,.35),(2.67,.30),(3.32,.10),(2.72,-.05)]],.08,'xy',center=[0,0,5.15],part=side+'LowerArm',colour='Chitin',region='DorsalPlate'))
        # Three articulated-looking rigid toes, each with a single bone tip.
        foot=side+'Foot';cx=sgn*.72
        for j,dx in enumerate([-.32,0,.32]):
            ctx.add(claw([cx+dx*.75,Y(815),.37],[cx+dx,Y(715 if j==1 else 746),.055],.29,curve=[0,-.04,-.05],part=foot,colour='ChitinLight',region=f'ToeBase{j}'))
            ctx.add(claw([cx+dx,Y(760 if j==1 else 784),.25],[cx+dx,Y(692 if j==1 else 726),.018],.34,curve=[0,-.025,-.03],part=foot,region=f'Toe{j}'))
        shell(ctx,foot,'Hock',[[cx-.16,.57,1.39],[cx-.16,.78,1.82],[cx+.16,.8,1.65],[cx+.16,.62,1.31]],.03,'ChitinLight')
        ctx.add(blade([(.13,.0),(.69,.0),(.66,.23),(.45,.34),(.13,.25)],.43,'yz',center=[cx,0,0],part=foot,colour='Chitin',region='HeelPad'))
        shell(ctx,side+'UpperLeg','Thigh',[[sgn*.51,-.21,3.82],[sgn*.29,-.34,3.34],[sgn*.53,-.45,2.51],[sgn*.75,-.39,2.45],[sgn*.81,-.25,3.15]],.13,'Chitin')
        shell(ctx,side+'LowerLeg','Shin',[[sgn*.57,-.12,2.42],[sgn*.82,-.02,2.1],[sgn*.67,.43,1.53],[sgn*.44,.32,1.84],[sgn*.42,-.02,2.22]],.085,'Chitin')
        shell(ctx,side+'LowerLeg','Knee',[[sgn*.6,-.29,2.61],[sgn*.76,-.23,2.42],[sgn*.64,-.24,2.1],[sgn*.44,-.23,2.39]],.065,'ChitinLight')
    # Paired chest plates, abdomen chevrons, pointed core.
    for s in [-1,1]:
        shell(ctx,'UpperTorso',f'Pectoral{s}',[[s*.04,-.61,4.88],[s*.44,-.58,5.18],[s*.71,-.43,4.91],[s*.63,-.56,4.64],[s*.25,-.72,4.6]],.1,'Chitin')
    for i in range(4):
        h=4.51-i*.21;w=.39-i*.035
        shell(ctx,'UpperTorso' if h>3.93 else 'LowerTorso',f'Abdominal{i}',[[-w,-.40,h+.12],[0,-.51,h-.04],[w,-.40,h+.12],[w*.66,-.45,h-.1],[0,-.51,h-.23],[-w*.66,-.45,h-.1]],.055)
    shell(ctx,'UpperTorso','Core',[[.035,-.69,4.87],[.21,-.72,4.66],[-.075,-.66,4.28],[-.16,-.70,4.50],[-.21,-.72,4.66]],.20,'Crimson')
    # Overlapping basal socket closes the shoulder/neck seam during head turns.
    collar=[]
    for h,rx,ry in [(4.94,.37,.37),(5.12,.34,.34),(5.27,.28,.29)]:
        collar.append([[rx*np.cos(a),-.16+ry*np.sin(a),h] for a in np.arange(8)*np.pi/4])
    ctx.add(ring_mesh(collar,'UpperTorso','Chitin','ALN_UpperTorsoNeckSocket_Chitin'))
    # Four faceted tendon cords follow the forward-sloping neck and belong to
    # Head, so the whole neck/head unit remains connected at its basal pivot.
    for i,s in enumerate([-.27,-.10,.10,.27]):
        start=np.array([s,-.39,5.05]);end=np.array([s*.60,-.51,5.70]);axis=end-start;axis/=np.linalg.norm(axis)
        u=np.array([1.,0,0]);v=np.cross(axis,u);v/=np.linalg.norm(v);u=np.cross(v,axis)
        rings=[]
        for t in np.linspace(0,1,4):
            c=start*(1-t)+end*t;c[1]-=.06*np.sin(np.pi*t);r=.065*(.7+.3*np.sin(np.pi*t))
            rings.append([c+r*(u*np.cos(a)+v*np.sin(a)) for a in np.arange(6)*np.pi/3])
        ctx.add(ring_mesh(rings,'Head','Flesh',f'ALN_HeadTendon{i}_Flesh'))
    # Single dorsal row, precisely five graduated bone spines.
    for i,(h,d,l) in enumerate([(5.95,0,.42),(5.52,.32,.34),(5.10,.43,.3),(4.77,.46,.25),(4.47,.45,.19)]):
        ctx.add(spike([0,d,h-.16],[0,d+l,h+.26],.19-i*.018,part='UpperTorso',region=f'Dorsal{i+1}'))
    ctx.add(glow_patch([0,.20,5.65],[.24,.38],[0,1,0],part='UpperTorso',region='DorsalRoot'))
    # Continuous eye band wraps around the nose and both cheeks.
    ctx.add(eye_slit([0,-1.60,5.84],.43,.085,part='Head'))
    for s in [-1,1]:
        ctx.add(blade([[-1.51,5.80],[-.97,5.89],[-.88,5.99],[-1.51,5.88]],.026,'yz',center=[s*.23,0,0],part='Head',colour='Crimson',region=f'EyeSide{s}'))
        ctx.add(claw([s*.22,-.95,5.77],[s*.16,-1.58,5.32],.24,curve=[0,-.06,.02],part='Head',colour='ChitinLight',region=f'JawProng{s}'))
        for j in range(5):
            ctx.add(spike([s*.19,-1.43+j*.105,5.77+j*.028],[s*.19,-1.43+j*.105,5.69+j*.028],.032,part='Head',region=f'Tooth{s}_{j}'))
    # Three and only three long separated claws on the left hand.
    for i,(base,tip) in enumerate([([3.76,-.18,5.08],[4.70,-.12,4.67]),([3.88,.02,5.03],[4.49,-.05,4.35]),([3.66,.23,4.96],[3.99,.17,4.44])]):
        ctx.add(claw(base,tip,.24,curve=[.14,0,.13],part='LeftHand',region=f'Claw{i+1}'))
    # Tucked right hand inside the blade arc, no second weapon.
    for i in range(3):
        ctx.add(claw([-3.40+i*.09,-.05+i*.09,4.72],[-3.64+i*.1,-.12+i*.09,4.49],.12,curve=.025,part='RightHand',colour='ChitinLight',region=f'Tucked{i}'))
    ctx.equip('SwordHandle','RightLowerArm')
    # Crescent front silhouette measured in pixels; distal sweep follows the
    # top projection so it has true volume and remains fused to the forearm.
    outline=[(435,239),(356,239),(280,269),(212,313),(160,365),(126,421),(107,479),(102,536),(107,585),(126,518),(161,451),(210,399),(267,357),(330,328),(398,308),(436,277)]
    m=blade([(X(a),Z(b)) for a,b in outline],.13,'xz',part='SwordHandle')
    # Sweep forward as the crescent extends, keeping its root at forearm depth.
    for v in m.vertices:
        extent=ctx.references['top'].extent('x',float(v[0]),{'y':[-1.0,.45]})
        if extent is not None:v[1]=extent[0] if v[1]<0 else extent[1]
    ctx.add(m)
    channel=[(413,292),(330,315),(265,345),(208,386),(161,437),(126,500),(107,585),(134,498),(171,440),(217,394),(272,354),(335,325),(417,302)]
    m=blade([(X(a),Z(b)) for a,b in channel],.018,'xz',part='SwordHandle',colour='Crimson',region='Channel')
    for v in m.vertices:
        extent=ctx.references['top'].extent('x',float(v[0]),{'y':[-1.0,.45]})
        v[1]=(extent[0] if extent else -.18)-.016+v[1]
    ctx.add(m)
    # The crimson inset is visible on both sides of the rigid crescent.
    m=blade([(X(a),Z(b)) for a,b in channel],.018,'xz',part='SwordHandle',colour='Crimson',region='ChannelBack')
    for v in m.vertices:
        extent=ctx.references['top'].extent('x',float(v[0]),{'y':[-1.0,.45]})
        v[1]=(extent[1] if extent else .18)+.016+v[1]
    ctx.add(m)
    for side in ('Left','Right'):
        owned=[m for m in ctx.meshes if m.part==side+'Foot']
        lowest=min(float(m.vertices[:,2].min()) for m in owned)
        for m in owned:m.vertices[:,2]-=lowest
    merge_materials(ctx)
