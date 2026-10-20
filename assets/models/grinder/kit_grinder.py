"""Grinder-only helpers. gen_kit is imported read-only from the sibling folder."""
import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector
import gen_kit as k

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
    rows = []
    for d, inset in layers:
        rows.append([origin + u*(x+math.copysign(inset, cx-x) if x != cx else x)
                     + v*(y+math.copysign(inset, cy-y) if y != cy else y) + n*d
                     for x, y in outline])
    mesh.loft(rows)


def rect(w, h, c=.06):
    return k.chamfer_outline(-w/2, w/2, -h/2, h/2, c)


def cog(mesh, center, width, root_radius=.45, tip_radius=.60, phase=0):
    """Eight thick block teeth, not eight isolated boxes. Chamfered axial edges."""
    cx, cy, cz = center
    outline = []
    for i in range(8):
        for fraction, radius in ((-.5, root_radius), (-.29, root_radius),
                                 (-.29, tip_radius), (.29, tip_radius),
                                 (.29, root_radius), (.5, root_radius)):
            a = phase + (i+fraction)*math.tau/8
            outline.append((cy+radius*math.cos(a), cz+radius*math.sin(a)))
    # One shared end of each angular sector, to prevent coincident edges.
    outline = [p for i,p in enumerate(outline) if i % 6 != 5]
    mesh.loft([[(cx+dx, cy+(y-cy)*inset, cz+(z-cz)*inset) for y,z in outline]
               for dx,inset in ((-width/2,.975),(-width/2+.018,1),
                                (width/2-.018,1),(width/2,.975))])


def finish_mesh(obj, smooth_radial=False):
    bpy.context.view_layer.objects.active = obj
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    obj.data.set_sharp_from_angle(angle=math.radians(65 if smooth_radial else 15))
    if not smooth_radial:
        normal = obj.modifiers.new("Area weighted panel normals", "WEIGHTED_NORMAL")
        normal.keep_sharp = True
        normal.weight = 50
        bpy.ops.object.modifier_apply(modifier=normal.name)
    mod = obj.modifiers.new("Export triangles", "TRIANGULATE")
    mod.keep_custom_normals = True
    bpy.ops.object.modifier_apply(modifier=mod.name)


def clip_plane(poly, value, axis, above):
    result = []
    for a,b in zip(poly, poly[1:]+poly[:1]):
        ina = a[axis] >= value if above else a[axis] <= value
        inb = b[axis] >= value if above else b[axis] <= value
        if ina:
            result.append(a)
        if ina != inb:
            result.append(a+(b-a)*((value-a[axis])/(b[axis]-a[axis])))
    return result


def surface_stripe(shell, mesh, low, high, scale):
    for face in shell.data.polygons:
        if abs(face.normal.z) > .95:
            continue
        poly = [shell.matrix_world @ shell.data.vertices[i].co for i in face.vertices]
        poly = clip_plane(clip_plane(poly, low*scale, 2, True), high*scale, 2, False)
        if len(poly) >= 3:
            mesh.add([(v+face.normal*.008*scale)/scale for v in poly],
                     [(0,i,i+1) for i in range(1,len(poly)-1)])


def gray(im):
    alpha = im[:,:,3:4].astype(float)/255
    return np.uint8(np.clip(im[:,:,:3]*alpha+196*(1-alpha), 0, 255))


def reference_mask_grinder(a):
    """MK1 segmentation with blue backdrop exclusion; no contour manipulation."""
    rgb = a[:,:,:3].astype(float)
    mx, mn = rgb.max(2), rgb.min(2)
    # Blender concept backgrounds are cool blue, unlike neutral MK1 references.
    # Exclude bright blue-gray from saturation foreground; cyan is still retained.
    blue_background = (rgb[:,:,2] > rgb[:,:,0]+5) & (rgb[:,:,2] > rgb[:,:,1]+3) & (mx > 112)
    normalized = a.copy()
    normalized[blue_background,:3] = 196
    return k.reference_mask(normalized)


def comparison(reference, rendered, output, view, size=640, legacy=False, mask_path=None):
    if legacy:
        return k.compare(reference, rendered, output, view, size=size, mask_path=mask_path)
    ref, ren = k.load_image(reference), k.load_image(rendered)
    rm, mm = reference_mask_grinder(ref), (k.load_image(mask_path) if mask_path else ren)[:,:,3]>127
    a,am,ar = k.aligned(ref,rm,size)
    b,bm,br = k.aligned(ren,mm,size)
    if mask_path is None: b[~bm] = 196
    score = float((am & bm).sum()/(am | bm).sum())
    masks = np.concatenate([np.repeat(am[:,:,None],3,2),np.repeat(bm[:,:,None],3,2)],axis=1)*255
    k.save_png(output.with_name("mask-"+view+".png"), masks)
    canvas = np.full((size+80,size*3+32,3),224,np.uint8)
    for i,(im,title) in enumerate(((a,"REFERENCE"),(b,"MODEL"),(
            np.uint8((a.astype(float)+b.astype(float))*.5),"50% OVERLAY"))):
        xx = i*(size+16)
        canvas[52:52+size,xx:xx+size] = im
        k.label(canvas,title,xx+16,18,3)
    k.label(canvas,view+" IOU "+format(score,".4f"),18,size+60,2)
    k.save_png(output,canvas)
    return {"silhouette_iou":round(score,6),"passes_0_92":score>=.92,
            "reference_bounds_px":k.bounds2(rm),"render_bounds_px":k.bounds2(mm),
            "reference_alignment_scale":ar,"render_alignment_scale":br,
            "reference_silhouette_pixels":int(rm.sum()),"render_silhouette_pixels":int(mm.sum()),
            "render_not_clipped":not(mm[0].any() or mm[-1].any() or mm[:,0].any() or mm[:,-1].any())}
