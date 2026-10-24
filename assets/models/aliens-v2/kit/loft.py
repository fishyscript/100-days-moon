"""Faceted superellipse lofts sampled from calibrated reference silhouettes.

z-lofts use (u,v)=(x,y); x-lofts use (u,v)=(y,z), both right-handed.
For x-lofts front supplies z and top supplies y. Offset is applied AFTER
sampling, in world studs. Range and clip always refer to unshifted references.
"""
import numpy as np
from geometry import ring_mesh
from refs import BASES


def loft_segment(spec,references):
    axis=spec['axis']
    if axis not in ('x','z'): raise ValueError('loft axis must be x or z')
    count,sides=int(spec.get('rings',9)),int(spec.get('sides',10))
    n=float(spec.get('exponent',2))
    start,end=spec['range']
    if count<2 or sides<4 or n<=0 or not end>start: raise ValueError('invalid loft dimensions')
    stations=np.linspace(start,end,count)
    cross_axes=[0,1] if axis=='z' else [1,2]
    profiles={}
    for key in ('width_view','depth_view'):
        ref=references[spec[key]]
        visible={int(np.argmax(np.abs(b))) for b in BASES[ref.view][:2]}
        long_index='xyz'.index(axis)
        if long_index not in visible: raise ValueError(f'{ref.view} cannot sample {axis}')
        other=(visible-{long_index}).pop()
        if other in profiles: raise ValueError('width and depth must measure different axes')
        values=[ref.extent(axis,float(s),spec.get('clip')) for s in stations]
        valid=[i for i,v in enumerate(values) if v is not None]
        if not valid: raise ValueError(f"{spec['name']}: no foreground in {ref.view} within range/clip")
        values=np.array([v if v is not None else values[min(valid,key=lambda j:abs(j-i))] for i,v in enumerate(values)])
        centers=values.mean(axis=1);radii=(values[:,1]-values[:,0])/2
        smoothed=radii.copy()
        if len(radii)>2: smoothed[1:-1]=(radii[:-2]+2*radii[1:-1]+radii[2:])/4
        profiles[other]=(centers,np.maximum(smoothed,ref.studs_per_pixel*.25))
    if set(profiles)!=set(cross_axes): raise ValueError('incomplete cross-section axes')
    theta=np.arange(sides)*2*np.pi/sides
    cs=np.sign(np.cos(theta))*np.abs(np.cos(theta))**(2/n)
    sn=np.sign(np.sin(theta))*np.abs(np.sin(theta))**(2/n)
    rings=np.zeros((count,sides,3))
    rings[:,:,'xyz'.index(axis)]=stations[:,None]
    for ai,curve in zip(cross_axes,(cs,sn)):
        centers,radii=profiles[ai];rings[:,:,ai]=centers[:,None]+radii[:,None]*curve
    rings+=np.asarray(spec.get('offset',[0,0,0]))
    detail=spec.get('region','')
    name=f"ALN_{spec['part']}{detail}_{spec['colour']}"
    return ring_mesh(rings,spec['part'],spec['colour'],name,spec.get('cap',['start','end']))
