"""Rigid detail primitives in rest-world Blender studs (+X right, -Y front, +Z up).

Every helper returns a single-material Mesh with explicit part/colour ownership.
rotation is XYZ Euler degrees. plane maps two coordinates in written order;
thickness runs along their right-handed cross product. Curves are world offsets
at the centre of the arc, or a scalar bend in a deterministic perpendicular.
"""
import numpy as np
from geometry import Mesh,ring_mesh,euler_matrix


def _basis(direction):
    n=np.asarray(direction,float);length=np.linalg.norm(n)
    if length<1e-9: raise ValueError('zero-length direction')
    n/=length
    helper=np.eye(3)[int(np.argmin(abs(n)))]
    u=np.cross(helper,n);u/=np.linalg.norm(u);v=np.cross(n,u)
    return u,v,n


def _taper(base,tip,radius,curve,part,colour,region,sides=8,rings=7):
    if radius<=0 or sides<4 or rings<2: raise ValueError('positive radius and adequate tessellation required')
    base,tip=np.array(base,float),np.array(tip,float);u,v,n=_basis(tip-base)
    bend=u*curve if np.isscalar(curve) else np.asarray(curve,float)
    theta=np.arange(sides)*2*np.pi/sides
    result=[];previous_u=None
    for t in np.linspace(0,1,rings):
        center=base+(tip-base)*t+4*t*(1-t)*bend
        tangent=tip-base+4*(1-2*t)*bend
        tangent/=np.linalg.norm(tangent)
        if previous_u is None:
            uu,vv,_=_basis(tangent)
        else:
            # Transport the previous radial frame by projection. Choosing a new
            # least-aligned helper at each ring causes abrupt 90-120 degree twists.
            uu=previous_u-tangent*np.dot(previous_u,tangent)
            if np.linalg.norm(uu)<1e-8: raise ValueError('curve turns too sharply between rings')
            uu/=np.linalg.norm(uu);vv=np.cross(tangent,uu)
        previous_u=uu
        r=radius*max(.025,(1-t)**.8)
        result.append(center+r*(np.cos(theta)[:,None]*uu+np.sin(theta)[:,None]*vv))
    return ring_mesh(result,part,colour,f'ALN_{part}{region}_{colour}')


def claw(base,tip,width,curve=.15,*,part,colour='Bone',region='Claw'):
    """Curved taper; width is full base diameter and curve is mid-arc offset."""
    return _taper(base,tip,width/2,curve,part,colour,region)


def spike(base,tip,radius,*,part,colour='Bone',region='Spike'):
    return _taper(base,tip,radius,0,part,colour,region,rings=3)


def tusk(base,tip,radius,curve=.3,*,part,colour='Bone',region='Tusk'):
    return _taper(base,tip,radius,curve,part,colour,region)


def blade(points_2d,thickness,plane='xz',*,part,colour='Bone',region='Blade',center=(0,0,0)):
    """Extrude a simple (possibly concave) outline; points must not self-intersect."""
    if plane not in ('xy','xz','yz') or thickness<=0: raise ValueError('invalid blade plane/thickness')
    p=np.asarray(points_2d,float)
    if len(p)<3: raise ValueError('blade needs at least 3 outline points')
    area=np.sum(p[:,0]*np.roll(p[:,1],-1)-p[:,1]*np.roll(p[:,0],-1))
    if area<0: p=p[::-1]
    u=np.eye(3)['xyz'.index(plane[0])];v=np.eye(3)['xyz'.index(plane[1])];n=np.cross(u,v)
    rings=[np.array(center)+p[:,0:1]*u+p[:,1:2]*v+n*d for d in (-thickness/2,thickness/2)]
    return ring_mesh(rings,part,colour,f'ALN_{part}{region}_{colour}')


def plate(center,size,bevel=.04,rotation=(0,0,0),*,part,colour='Chitin',region='Plate'):
    """Box with a single flat chamfer on all edges, then world XYZ rotation."""
    size=np.asarray(size,float)
    if np.any(size<=0) or bevel<0: raise ValueError('invalid plate dimensions')
    x,y,z=size/2; b=min(float(bevel),min(size)*.45)
    if b==0:
        rings=[np.array([[-x,-y,d],[x,-y,d],[x,y,d],[-x,y,d]]) for d in (-z,z)]
        m=ring_mesh(rings,part,colour,f'ALN_{part}{region}_{colour}')
    else:
        # Four rings: inset end octagons, full octagonal side walls.
        def outline(hx,hy,c):
            return [(-hx+c,-hy),(hx-c,-hy),(hx,-hy+c),(hx,hy-c),(hx-c,hy),(-hx+c,hy),(-hx,hy-c),(-hx,-hy+c)]
        rings=[]
        for zz,hx,hy,c in [(-z,x-b,y-b,b*.3),(-z+b,x,y,b),(z-b,x,y,b),(z,x-b,y-b,b*.3)]:
            rings.append([(a,b_,zz) for a,b_ in outline(hx,hy,min(c,hx*.45,hy*.45))])
        m=ring_mesh(rings,part,colour,f'ALN_{part}{region}_{colour}')
    m.vertices=m.vertices@euler_matrix(rotation).T+np.array(center)
    return m


def glow_patch(center,size,normal,*,part,colour='Crimson',region='Glow',thickness=.025):
    """Neon slab: size=(width,height); normal points out of the glowing surface."""
    u,v,n=_basis(normal)
    m=plate([0,0,0],[size[0],size[1],thickness],min(thickness*.25,.005),part=part,colour=colour,region=region)
    m.vertices=m.vertices@np.column_stack((u,v,n)).T+np.array(center)
    return m


def eye_slit(center,width,height,normal=(0,-1,0),*,part='Head',colour='Crimson',region='Eye',thickness=.025):
    # Explicit screen-horizontal direction makes a front-facing slit span X.
    n=np.asarray(normal,float);n/=np.linalg.norm(n)
    u=np.cross(n,[0,0,1])
    if np.linalg.norm(u)<1e-8: u=np.array([1.,0,0])
    u/=np.linalg.norm(u);v=np.cross(n,u)
    m=plate([0,0,0],[width,height,thickness],0,part=part,colour=colour,region=region)
    m.vertices=m.vertices@np.column_stack((u,v,n)).T+np.array(center)
    return m
