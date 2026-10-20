"""MK5-only helpers. Shared gen_kit remains read-only."""
import math
import bpy
import numpy as np
from mathutils import Vector, Matrix

IDENT = ((1, 0, 0), (0, 1, 0), (0, 0, 1))


def basis(angle, slope=0):
    """Tangent, up-slope, outward normal for a tapered radial face."""
    a = math.radians(angle)
    n = Vector((math.sin(a), -math.cos(a), 0))
    u = Vector((math.cos(a), math.sin(a), 0))
    v = (Vector((0, 0, 1)) - slope * n).normalized()
    return (u, v, u.cross(v).normalized())


def point(origin, axes, x=0, y=0, z=0):
    return Vector(origin) + axes[0] * x + axes[1] * y + axes[2] * z


def panel(mesh, outline, origin, axes, thickness=.08, bevel=.02):
    """Same four-layer panel construction used by MK1."""
    u, v, n = map(Vector, axes)
    origin = Vector(origin)
    cx = sum(p[0] for p in outline) / len(outline)
    cy = sum(p[1] for p in outline) / len(outline)
    rows = []
    layers = ((0, 0), (thickness, 0)) if bevel <= .005 else (
        (0, bevel), (bevel, 0), (thickness-bevel, 0), (thickness, bevel))
    for d, inset in layers:
        rows.append([
            origin + u * (x + math.copysign(inset, cx-x) if x != cx else x)
            + v * (y + math.copysign(inset, cy-y) if y != cy else y) + n*d
            for x, y in outline
        ])
    mesh.loft(rows)


def principled(material):
    return next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def apply_normals_triangles(objects):
    for obj in objects:
        bpy.context.view_layer.objects.active = obj
        smooth_curve = "Hoses" in obj.name
        flat_crystal = "Core_Neon" in obj.name
        if not flat_crystal:
            for p in obj.data.polygons:
                p.use_smooth = True
            obj.data.set_sharp_from_angle(angle=math.radians(65 if smooth_curve else 15))
        if not smooth_curve and not flat_crystal:
            mod = obj.modifiers.new("Area weighted panel normals", "WEIGHTED_NORMAL")
            mod.keep_sharp = True
            mod.weight = 50
            bpy.ops.object.modifier_apply(modifier=mod.name)
        mod = obj.modifiers.new("Export triangles", "TRIANGULATE")
        mod.keep_custom_normals = True
        bpy.ops.object.modifier_apply(modifier=mod.name)


def local_to_world(axes):
    return Matrix(axes).transposed()


def map_components(mesh, transform):
    """Transform a connected component as a whole; never split bolt vertices."""
    parents=list(range(len(mesh.v)))
    def root(i):
        while parents[i]!=i:
            parents[i]=parents[parents[i]]
            i=parents[i]
        return i
    for f in mesh.f:
        for v in f[1:]:
            parents[root(v)]=root(f[0])
    components={}
    for i in range(len(mesh.v)):
        components.setdefault(root(i),[]).append(i)
    for ids in components.values():
        center=sum((Vector(mesh.v[i]) for i in ids),Vector())/len(ids)
        for i in ids:
            mesh.v[i]=transform(mesh.v[i],center)


def reference_mask_notes(image):
    """Reference notes' chroma/darkness rule, with robust boundary flood fill.

    Never use a model-dependent mask. Padding keeps gen_kit's (0,0) seed outside
    the source image, even when an edge/background pixel passes the threshold.
    """
    import gen_kit as k
    rgb=image[:,:,:3].astype(np.int16)
    mask=(rgb.max(2)-rgb.min(2)>35)|(rgb.sum(2)<384)
    # Fill only small disconnected neutral highlights, as in MK1. A full
    # boundary padding fixes its seed-on-foreground failure for the left PNG.
    padded=np.pad(mask,1,constant_values=False)
    holes=k.fill_holes(padded)[1:-1,1:-1]&~mask
    seen=np.zeros_like(mask)
    h,w=mask.shape
    for yy,xx in zip(*np.where(holes)):
        if seen[yy,xx]:
            continue
        stack=[(int(yy),int(xx))]
        seen[yy,xx]=True
        component=[]
        while stack:
            y,x=stack.pop()
            component.append((y,x))
            for ny,nx in ((y-1,x),(y+1,x),(y,x-1),(y,x+1)):
                if 0<=ny<h and 0<=nx<w and holes[ny,nx] and not seen[ny,nx]:
                    seen[ny,nx]=True
                    stack.append((ny,nx))
        if len(component)<=1000:
            ys,xs=zip(*component)
            mask[ys,xs]=True
    return mask


def compare_notes(reference,rendered,output,view,mask_path=None):
    """Unchanged MK1 alignment/IoU, explicit reference-notes segmentation."""
    import gen_kit as k
    old=k.reference_mask
    try:
        k.reference_mask=reference_mask_notes
        return k.compare(reference,rendered,output,view,mask_path=mask_path)
    finally:
        k.reference_mask=old
