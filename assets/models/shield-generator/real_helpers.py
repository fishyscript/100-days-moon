"""Plate, flange and hose helpers copied from the realistic excavator sample."""
from mathutils import Vector
import mesh_kit as b

def plate(name, color, bevel=0.08):
    """A Mesh with the small, crisp edge bevel used for welded steel plate."""
    return b.Mesh(name, color, bevel=bevel, seg=2, angle=30.0, flat=True)


def offset(pts, dist):
    """Offset an open 2D polyline along its left normal, with mitred joints."""
    pts = [Vector(p) for p in pts]
    out = []
    for i, p in enumerate(pts):
        if 0 < i < len(pts) - 1:
            d1, d2 = (p - pts[i - 1]).normalized(), (pts[i + 1] - p).normalized()
            n1, n2 = Vector((-d1.y, d1.x)), Vector((-d2.y, d2.x))
            n = (n1 + n2).normalized()
            s = 1 / max(0.3, n.dot(n1))
        else:
            d = (pts[1] - pts[0]).normalized() if i == 0 else (pts[-1] - pts[-2]).normalized()
            n, s = Vector((-d.y, d.x)), 1.0
        out.append(p + n * dist * s)
    return out


def band(pts, dist):
    """Closed strip between a polyline and its offset (flanges, ribs)."""
    return [tuple(p) for p in [Vector(q) for q in pts] + offset(pts, dist)[::-1]]


def along(a, c, f):
    return Vector(a).lerp(Vector(c), f)


def hoses(name, path, count=3, r=0.16, gap=0.42, clamps=()):
    """A bundle of hoses following a 3D path, with clamps at chosen points."""
    path = [Vector(p) for p in path]
    with b.Mesh(name, "black", bevel=0.0) as m:
        for k in range(count):
            dy = (k - (count - 1) / 2) * gap
            m.tube([p + Vector((0, dy, 0)) for p in path], r, sides=8)
    if clamps:
        with plate(name + "_Clamps", "steel", bevel=0.04) as m:
            for p in clamps:
                m.cbox(p, (0.5, count * gap + 0.5, 0.55))
