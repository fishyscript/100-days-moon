"""MK4-only additions to the read-only family mesh kit."""
import math
import bmesh
import numpy as np
from mathutils import Vector

IDENT = ((1, 0, 0), (0, 1, 0), (0, 0, 1))
FRONT = ((1, 0, 0), (0, 0, 1), (0, -1, 0))


def point(origin, basis, x=0, y=0, z=0):
    return Vector(origin) + Vector(basis[0])*x + Vector(basis[1])*y + Vector(basis[2])*z


def panel(mesh, outline, origin, basis=IDENT, thickness=.07, bevel=.02):
    u, v, n = map(Vector, basis)
    origin = Vector(origin)
    cx = sum(p[0] for p in outline)/len(outline)
    cy = sum(p[1] for p in outline)/len(outline)
    layers = ((0, 0), (thickness, 0)) if bevel <= .005 else (
        (0, bevel), (bevel, 0), (thickness-bevel, 0), (thickness, bevel))
    mesh.loft([[origin + u*(x+math.copysign(inset, cx-x) if x != cx else x)
                + v*(y+math.copysign(inset, cy-y) if y != cy else y) + n*d
                for x, y in outline] for d, inset in layers])


def truncated_icosahedron(mesh, center, radius):
    """32 planar pentagon/hexagon facets, not a triangulated smooth UV sphere."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1)
    bm.verts.ensure_lookup_table()
    bm.verts.index_update()
    vertices = [v.co.copy() for v in bm.verts]
    faces = [tuple(v.index for v in f.verts) for f in bm.faces]
    edges = set()
    for face in faces:
        for a, b in zip(face, face[1:]+face[:1]):
            edges.add((a, b)); edges.add((b, a))
    keys = sorted(edges)
    lookup = {edge: i for i, edge in enumerate(keys)}
    points = [(vertices[a]*2+vertices[b])/3 for a, b in keys]
    normal=(vertices[faces[0][0]]+vertices[faces[0][1]]+vertices[faces[0][2]]).normalized()
    face_axis=Vector((.06,-.87,.494)).normalized()
    orient=normal.rotation_difference(face_axis)
    points=[orient@p for p in points]
    scale = radius / max(p.length for p in points)
    polys = []
    for a, b, c in faces:
        polys.append([lookup[p] for p in ((a,b),(b,a),(b,c),(c,b),(c,a),(a,c))])
    for i, vert in enumerate(vertices):
        neighbors = [lookup[e] for e in keys if e[0] == i]
        n = orient @ vert.normalized()
        u = n.orthogonal().normalized()
        v = n.cross(u)
        neighbors.sort(key=lambda j: math.atan2(points[j].dot(v), points[j].dot(u)))
        polys.append(neighbors)
    mesh.add([Vector(center)+p*scale for p in points], polys)
    bm.free()


def on_gray(im):
    alpha = im[:, :, 3:4].astype(float)/255
    return np.uint8(np.clip(im[:, :, :3]*alpha + 196*(1-alpha), 0, 255))


def reference_mask_mk4(a):
    """Photometric adaptation for the supplied blue-grey reference backdrop.

    Retain the family colour/darkness classifier and its small-hole fill, but
    distinguish blue-grey background from neutral metal and pale cyan facets.
    No geometry, render, contour alignment or target IoU is used here.
    """
    import gen_kit as k
    rgb=a[:,:,:3].astype(float)
    r,g,b=rgb[:,:,0],rgb[:,:,1],rgb[:,:,2]
    mx=rgb.max(2); mn=rgb.min(2)
    sat=(mx-mn)/np.maximum(mx,1)
    blue_grey=(b-g>2)&(g-r>=-1)&(sat<.24)&(mx>112)
    metal=(np.abs(b-g)<=2)&(np.abs(g-r)<=7)&(mx<230)
    mask=((sat>.09)|(mx<112)|metal)&~blue_grey
    # Use the original family's fill rule by feeding a binary mask, which
    # leaves foreground unchanged and fills only <=1000px enclosed gaps.
    binary=np.repeat(np.where(mask,0,196)[:,:,None],4,axis=2).astype(np.uint8)
    return k.reference_mask(binary)


def clip_plane(poly, value, axis, above):
    result = []
    for a, b in zip(poly, poly[1:]+poly[:1]):
        ina = a[axis] >= value if above else a[axis] <= value
        inb = b[axis] >= value if above else b[axis] <= value
        if ina:
            result.append(a)
        if ina != inb:
            result.append(a+(b-a)*((value-a[axis])/(b[axis]-a[axis])))
    return result
