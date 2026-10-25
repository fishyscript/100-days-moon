"""Master plate layout, neck ridges, split jaw and digitigrade toe anatomy."""
import numpy as np
from geometry import Mesh, ring_mesh, mesh_stats
from surface import raised_patch, tapered_detail


def add_refinements(ctx, surfaces):
    records=[]
    def add(mesh):
        if mesh_stats(mesh)['signed_volume'] < 0:
            mesh.faces=[tuple(reversed(f)) for f in mesh.faces]
        ctx.add(mesh)
    def patch(part, name, points, colour='ChitinLight', depth=.065):
        pieces, evidence = raised_patch(surfaces[part], points, colour=colour,
                                       region=name, depth=depth)
        for mesh in pieces: add(mesh)
        records.extend(evidence)
    for s in [-1,1]:
        patch('UpperTorso',f'RefinedPectoral{s}',
              [[s*x,y,z] for x,y,z in [(.045,-.55,4.99),(.28,-.50,5.12),(.61,-.45,5.15),
              (.78,-.40,4.99),(.71,-.48,4.69),(.39,-.62,4.57),(.15,-.63,4.66)]])
        patch('UpperTorso',f'RefinedCollar{s}',
              [[s*x,y,z] for x,y,z in [(.055,-.45,5.12),(.30,-.28,5.29),(.43,-.23,5.33),
              (.65,-.37,5.19),(.44,-.48,5.04),(.22,-.53,4.99)]], 'Chitin', .06)
        patch('UpperTorso',f'RefinedRib{s}',
              [[s*x,y,z] for x,y,z in [(.27,-.61,4.57),(.68,-.43,4.68),(.72,-.33,4.49),
              (.51,-.48,4.32),(.33,-.54,4.39)]], 'ChitinLight', .055)
    for i, (h,w) in enumerate([(4.46,.32),(4.27,.29),(4.08,.265),(3.89,.27),(3.70,.29)]):
        part='UpperTorso' if h >= 4.08 else 'LowerTorso'
        points=[[-w,-.50,h+.10],[0,-.59,h+.04],[w,-.50,h+.10],
                [w*.79,-.53,h-.045],[0,-.61,h-.13],[-w*.79,-.53,h-.045]]
        patch(part,f'RefinedAb{i}',points,'ChitinLight',.06)
    # Closed faceted jewel with a deep central ridge and tapered lower point.
    rim=np.array([[0,-.745,4.99],[.205,-.745,4.76],[.105,-.745,4.58],
                  [0,-.745,4.36],[-.105,-.745,4.58],[-.205,-.745,4.76]])
    verts=np.vstack((rim,[0,-.84,4.75],[0,-.68,4.75]))
    faces=[(i,(i+1)%6,6) for i in range(6)]+[(i,7,(i+1)%6) for i in range(6)]
    add(Mesh(verts,faces,'UpperTorso','Crimson','ALN_UpperTorsoRefinedCore_Crimson'))
    # Five narrow tendons make the forward-sloping neck read as ridged flesh.
    for i,x in enumerate([-.23,-.12,0,.12,.23]):
        add(tapered_detail([[x,-.32,5.08],[x*.90,-.49,5.39],[x*.65,-.66,5.72],
                            [x*.55,-.77,5.92]], [.045,.052,.045,.022], part='Head',
                            colour='Flesh',region=f'RefinedTendon{i}',sides=5,spacing=.24))
    for side,s in [('Right',-1),('Left',1)]:
        part=side+'Foot';cx=s*.72
        patch(part,'RefinedInstep',[[cx-.145,.47,1.46],[cx-.15,.15,.76],
               [cx-.22,-.19,.33],[cx,-.31,.22],[cx+.22,-.19,.33],
               [cx+.15,.15,.76],[cx+.145,.47,1.46]],'ChitinLight',.05)
        for j,dx in enumerate([-.32,0,.32]):
            x=cx+dx; tip=-.96 if j==1 else -.77
            add(tapered_detail([[cx+dx*.65,-.12,.27],[x,-.37,.22],[x,tip+.24,.16]],
                    [.19,.19,.15],part=part,colour='Chitin',region=f'RefinedToeBase{j}',
                    sides=6,spacing=.24,u=[1,0,0]))
            add(tapered_detail([[x,tip+.33,.19],[x,tip+.14,.13],[x,tip,.008]],
                    [.205,.155,.008],part=part,colour='Bone',region=f'RefinedToeClaw{j}',
                    sides=6,spacing=.18,u=[1,0,0],flatten=.85))
        add(tapered_detail([[cx,.32,.25],[cx,.51,.16],[cx,.64,.045]],
                [.11,.09,.007],part=part,colour='Bone',region='RefinedDewClaw',sides=6,spacing=.18))
    for i,(h,d,length) in enumerate([(5.95,0,.42),(5.52,.32,.34),(5.10,.43,.30),(4.77,.46,.25),(4.47,.45,.19)]):
        base=np.array([0,d,h-.16]);tip=np.array([0,d+length,h+.26])
        middle=base*.45+tip*.55+np.array([0,-.075,.075])
        radius=.19-i*.018
        add(tapered_detail([base,middle,tip],[radius,radius*.77,.006],part='UpperTorso',
                region=f'RefinedDorsal{i}',sides=6,spacing=.20,u=[1,0,0],flatten=.85))
    # Two separate mandibles, with tooth sockets and space between the prongs.
    for s in [-1,1]:
        add(tapered_detail([[s*.25,-.79,5.80],[s*.27,-1.15,5.62],
                           [s*.24,-1.43,5.54],[s*.18,-1.58,5.34]],
                [.115,.115,.09,.008],part='Head',colour='ChitinLight',
                region=f'RefinedMandible{s}',sides=6,spacing=.21,u=[1,0,0],flatten=.8))
        for j in range(5):
            y=-1.40+j*.115;z=5.75+j*.032
            add(tapered_detail([[s*.22,y,z],[s*.22,y-.01,z-.085]], [.035,.003],
                    part='Head',region=f'RefinedTooth{s}_{j}',sides=4,spacing=.2))
    records.append({'refinement_counts':{'pectoral_plates':2,'collar_plates':2,'abdominal_plates':5,
                    'neck_tendons':5,'front_toe_claws':6,'dew_claws':2,'mandibles':2,'teeth':10}})
    return records
