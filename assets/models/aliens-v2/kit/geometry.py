"""World-space rigid meshes: +X right, -Y front, +Z up, one unit per stud.

Faces wind outward (right-hand rule). Blender origins/parenting are added only
after geometry is measured; numpy vertices always stay in the rest world frame.
"""
from dataclasses import dataclass
from collections import Counter
import json
from pathlib import Path
import numpy as np


@dataclass
class Mesh:
    vertices: np.ndarray
    faces: list
    part: str
    colour: str
    name: str = ''

    def __post_init__(self):
        self.vertices = np.asarray(self.vertices, dtype=float).reshape((-1, 3))
        self.faces = [tuple(int(i) for i in f) for f in self.faces]
        if not np.isfinite(self.vertices).all():
            raise ValueError('non-finite vertices')
        if any(len(f) < 3 or min(f) < 0 or max(f) >= len(self.vertices) for f in self.faces):
            raise ValueError('invalid face indices')
        if not self.name:
            self.name = f'ALN_{self.part}_{self.colour}'

    def triangles(self):
        """Triangulate polygons, including concave blade caps, via ear clipping."""
        triangles = []
        for face in self.faces:
            if len(face) == 3:
                triangles.append(face)
                continue
            pts = self.vertices[list(face)]
            normal = np.sum(np.cross(pts, np.roll(pts, -1, axis=0)), axis=0)
            drop = np.argmax(np.abs(normal))
            q = np.delete(pts, drop, axis=1)
            area = np.sum(q[:,0]*np.roll(q[:,1],-1)-q[:,1]*np.roll(q[:,0],-1))
            sign = 1 if area >= 0 else -1
            work = list(range(len(face)))
            while len(work) > 3:
                found = False
                for k, b in enumerate(work):
                    a, c = work[k-1], work[(k+1)%len(work)]
                    def cross(u, v):
                        return u[0]*v[1]-u[1]*v[0]
                    if sign*cross(q[b]-q[a], q[c]-q[b]) <= 1e-12:
                        continue
                    if any(all(sign*cross(q[v]-q[u], q[p]-q[u]) >= -1e-10 for u,v in [(a,b),(b,c),(c,a)])
                           for p in work if p not in (a,b,c)):
                        continue
                    triangles.append((face[a],face[b],face[c]))
                    work.pop(k)
                    found = True
                    break
                if not found:
                    raise ValueError(f'{self.name}: degenerate or self-intersecting polygon')
            triangles.append(tuple(face[i] for i in work))
        return np.asarray(triangles, dtype=int).reshape((-1,3))

    def face_geometry(self):
        centers, normals, areas = [], [], []
        for face in self.faces:
            p = self.vertices[list(face)]
            n = np.sum(np.cross(p, np.roll(p,-1,axis=0)), axis=0)
            length = np.linalg.norm(n)
            centers.append(p.mean(axis=0))
            normals.append(n/max(length,1e-15))
            areas.append(length/2)
        return np.array(centers), np.array(normals), np.array(areas)


def mesh_stats(mesh):
    v = mesh.vertices
    t = v[mesh.triangles()]
    area = np.linalg.norm(np.cross(t[:,1]-t[:,0],t[:,2]-t[:,0]), axis=1)/2
    edges = Counter(tuple(sorted((a,b))) for f in mesh.faces for a,b in zip(f,f[1:]+f[:1]))
    lo, hi = v.min(axis=0), v.max(axis=0)
    return {'name':mesh.name, 'part':mesh.part, 'colour':mesh.colour,
            'vertices':len(v), 'faces':len(mesh.faces), 'triangles':len(t),
            'bounds_min':lo.tolist(), 'bounds_max':hi.tolist(),
            'center':((lo+hi)/2).tolist(), 'size':(hi-lo).tolist(),
            'surface_area':float(area.sum()), 'zero_area_triangles':int((area<1e-10).sum()),
            'boundary_edges':sum(n==1 for n in edges.values()),
            'nonmanifold_edges':sum(n>2 for n in edges.values()),
            'signed_volume':float(np.einsum('ij,ij->i',t[:,0],np.cross(t[:,1],t[:,2])).sum()/6)}


def ring_mesh(rings, part, colour, name='', caps=('start','end')):
    rings = np.asarray(rings,float)
    count, sides, _ = rings.shape
    faces = []
    for j in range(count-1):
        for i in range(sides):
            k = (i+1)%sides
            faces.append((j*sides+i,j*sides+k,(j+1)*sides+k,(j+1)*sides+i))
    if 'start' in caps:
        faces.append(tuple(reversed(range(sides))))
    if 'end' in caps:
        faces.append(tuple((count-1)*sides+i for i in range(sides)))
    return Mesh(rings.reshape((-1,3)),faces,part,colour,name)


def euler_matrix(degrees):
    """Euler XYZ on column vectors: Rz @ Ry @ Rx; degrees in Blender axes."""
    x,y,z = np.radians(degrees)
    cx,cy,cz = np.cos([x,y,z]); sx,sy,sz = np.sin([x,y,z])
    return np.array([[cz*cy,cz*sy*sx-sz*cx,cz*sy*cx+sz*sx],
                     [sz*cy,sz*sy*sx+cz*cx,sz*sy*cx-cz*sx],[-sy,cy*sx,cy*cx]])


def transform_points(vertices, matrix):
    return np.asarray(vertices) @ matrix[:3,:3].T + matrix[:3,3]


def write_json(path, value):
    Path(path).parent.mkdir(parents=True,exist_ok=True)
    Path(path).write_text(json.dumps(value,indent=2,allow_nan=False)+'\n',encoding='utf8')
