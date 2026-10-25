"""Reproducible measured segment definitions. Only writes this body folder."""
import json
from pathlib import Path
F=Path(__file__).resolve().parent
S=6.6/900
def z(row):return (963-row)*S
def x(col):return (col-794)*S
def y(col):return (col-819)*S
segments=[]
def seg(part,axis,lo,hi,clip,rings=10,sides=12,region='',paint=True,colour='Chitin'):
    segments.append(dict(name=part+region,part=part,region=region,axis=axis,range=[lo,hi],clip=clip,rings=max(6,round(rings*.8)),sides=sides,exponent=2.3,width_view='front',depth_view='left' if axis=='z' else 'top',colour=colour,paint=paint,min_island_faces=4,cap=['start','end']))
seg('Head','z',z(184),z(63),{'x':[-.5,.5],'y':[-1.65,.5]},12)
seg('UpperTorso','z',z(427),z(264),{'x':[-.76,.76],'y':[-.77,.47]},16)
seg('Head','z',z(275),z(170),{'x':[-.32,.32],'y':[-.54,.42]},10,12,'Neck',False,'Flesh')
seg('LowerTorso','z',z(515),z(427),{'x':[-.47,.47],'y':[-.47,.48]},9)
for side,sgn in [('Right',-1),('Left',1)]:
    a,b=sorted([sgn*.66,sgn*2.0]);seg(side+'UpperArm','x',a,b,{'z':[z(305),z(203)],'y':[-.5,.35]},12,12,paint=False,colour='Flesh')
    a,b=sorted([sgn*1.94,sgn*3.37]);seg(side+'LowerArm','x',a,b,{'z':[z(325),z(245)],'y':[-.28,.27]},12,12,paint=False,colour='Flesh')
    a,b=sorted([sgn*3.3,sgn*3.83]);seg(side+'Hand','x',a,b,{'z':[z(345),z(248)],'y':[-.35,.26]},7,8,paint=False,colour='Flesh')
    clip={'x':[-1.25,-.13] if sgn<0 else [.13,1.25]}
    seg(side+'UpperLeg','z',z(641),z(472),clip,15)
    seg(side+'LowerLeg','z',z(755),z(641),clip,12)
    seg(side+'Foot','z',z(925),z(755),clip,12,12,paint=False)
(F/'segments.json').write_text(json.dumps(segments,indent=2)+'\n')
