"""Fabricator-specific helpers. gen_kit is imported read-only by the builder."""
import math
import bpy
import bmesh
import numpy as np
from mathutils import Vector, Matrix
import gen_kit as k

IDENT = ((1, 0, 0), (0, 1, 0), (0, 0, 1))
FRONT = ((1, 0, 0), (0, 0, 1), (0, -1, 0))
HINGE = ((0, -1, 0), (1, 0, 0), (0, 0, 1))


def fit_master_frame(points, targets, silhouette_vertices):
    """Fit camera and authored height to static hardware, not silhouette IoU."""
    p = np.array(points, float)
    target = np.array(targets, float)
    silhouette = np.array(silhouette_vertices, float)
    def evaluate(values):
        az, el, distance, zscale = values
        az, el = math.radians(az), math.radians(el)
        outward = np.array((math.sin(az)*math.cos(el), -math.cos(az)*math.cos(el), math.sin(el)))
        right = np.array((math.cos(az), math.sin(az), 0))
        up = np.cross(outward, right)
        location = np.array((0,0,3.2*zscale))+outward*distance
        world = p*np.array((1,1,zscale))-location
        depth = world@(-outward)
        xy = np.column_stack((world@right/depth, -world@up/depth))
        silhouette_world=silhouette*np.array((1,1,zscale))-location
        silhouette_depth=silhouette_world@(-outward)
        silhouette_xy=np.column_stack((silhouette_world@right/silhouette_depth,
                                        -silhouette_world@up/silhouette_depth))
        lo,hi=silhouette_xy.min(0),silhouette_xy.max(0)
        scale=1458/max(hi-lo)
        fitted=(xy-(hi+lo)/2)*scale+np.array((773,514.5))
        return np.sum((fitted-target)**2), fitted
    best = [24.,14.,24.,.9]
    # The cyan rim's ellipse in the master rules out the former 7-degree camera.
    limits = ((10,40),(14,24),(18,80),(.78,1.05))
    for factor in (1,.5,.25,.1,.04):
        for sweep in range(40):
            changed = False
            for i, step in enumerate((4,3,8,.04)):
                choices = []
                for direction in (0,-1,1):
                    trial = best.copy()
                    trial[i] = max(limits[i][0],min(limits[i][1],trial[i]+direction*step*factor))
                    choices.append((evaluate(trial)[0],trial))
                _, trial = min(choices,key=lambda r:r[0])
                changed |= trial != best
                best = trial
            if not changed:
                break
    loss, fitted = evaluate(best)
    return {"azimuth":best[0],"elevation":best[1],"distance":best[2],
            "height_scale":best[3],"rms_pixels":math.sqrt(loss/len(p)),
            "source_world_points":p.tolist(),"reference_pixels":target.tolist(),
            "projected_pixels":fitted.round(3).tolist()}


def point(origin, basis=IDENT, x=0, y=0, z=0):
    return Vector(origin) + Vector(basis[0])*x + Vector(basis[1])*y + Vector(basis[2])*z


def panel(mesh, w, h, origin, basis=FRONT, thickness=.06, bevel=.025, corner=.06):
    u, v, n = map(Vector, basis)
    o = Vector(origin)
    outline = k.chamfer_outline(-w/2, w/2, -h/2, h/2, corner)
    rows = []
    layers = ((0, bevel), (bevel, 0), (thickness-bevel, 0), (thickness, bevel))
    if bevel == 0:
        layers = ((0, 0), (thickness, 0))
    for d, inset in layers:
        rows.append([o + u*(x-math.copysign(inset, x)) +
                     v*(y-math.copysign(inset, y)) + n*d for x, y in outline])
    mesh.loft(rows)


def link(mesh, a, b, width, depth, bevel=.12):
    a, b = Vector(a), Vector(b)
    z = (b-a).normalized()
    y = Vector((0, 1, 0))
    x = y.cross(z).normalized()
    y = z.cross(x).normalized()
    mesh.box((a+b)/2, (width, depth, (b-a).length), bevel,
             basis=(x, y, z), segments=1)


def clip(poly, value, axis, above):
    result = []
    for a, b in zip(poly, poly[1:]+poly[:1]):
        ina = a[axis] >= value if above else a[axis] <= value
        inb = b[axis] >= value if above else b[axis] <= value
        if ina:
            result.append(a)
        if ina != inb:
            result.append(a+(b-a)*((value-a[axis])/(b[axis]-a[axis])))
    return result


def paint_band(mesh, source, z0, z1, offset=.007):
    for face in source.data.polygons:
        if abs(face.normal.z) > .8:
            continue
        poly = [source.matrix_world@source.data.vertices[i].co for i in face.vertices]
        poly = clip(clip(poly, z0, 2, True), z1, 2, False)
        if len(poly) >= 3:
            mesh.add([v+face.normal*offset for v in poly],
                     [(0, i, i+1) for i in range(1, len(poly)-1)])


def finalize(obj, smooth_curve=False):
    bpy.context.view_layer.objects.active = obj
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.dissolve_degenerate(bm, dist=1e-7, edges=list(bm.edges))
    bm.to_mesh(obj.data)
    bm.free()
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    obj.data.set_sharp_from_angle(angle=math.radians(65 if smooth_curve else 15))
    if not smooth_curve:
        normal = obj.modifiers.new("MK1 area weighted normals", "WEIGHTED_NORMAL")
        normal.keep_sharp = True
        normal.weight = 50
        bpy.ops.object.modifier_apply(modifier=normal.name)
    mod = obj.modifiers.new("Export triangles", "TRIANGULATE")
    mod.keep_custom_normals = True
    bpy.ops.object.modifier_apply(modifier=mod.name)


def parent_keep_world(child, parent):
    world = child.matrix_world.copy()
    child.parent = parent
    child.matrix_parent_inverse = Matrix.Identity(4)
    child.matrix_world = world
    bpy.context.view_layer.update()


def bsdf(material):
    return next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")


def on_gray(im):
    alpha = im[:, :, 3:4].astype(float)/255
    return np.uint8(np.clip(im[:, :, :3]*alpha+196*(1-alpha), 0, 255))


def sheet(paths, labels, output, columns=3, tile=460):
    rows = math.ceil(len(paths)/columns)
    canvas = np.full((rows*(tile+45), columns*tile, 3), 214, np.uint8)
    for i, (path, title) in enumerate(zip(paths, labels)):
        xx, yy = i % columns*tile, i//columns*(tile+45)
        k.label(canvas, title, xx+12, yy+13, 2)
        canvas[yy+45:yy+45+tile, xx:xx+tile] = k.resize(on_gray(k.load_image(path)), tile, tile)
    k.save_png(output, canvas)


def ring_strip(mesh, center, radius, thickness, height, sides=64):
    mesh.ring(center, [(radius-thickness/2, -height/2),
                      (radius+thickness/2, -height/2),
                      (radius+thickness/2, height/2),
                      (radius-thickness/2, height/2)], IDENT, sides, True)


def pose_comparison(reference, rendered, output, size=680):
    ref, ren = k.load_image(reference), k.load_image(rendered)
    a, _, _ = k.aligned(ref, k.reference_mask(ref,saturation=.16,dark=125), size)
    b, bm, _ = k.aligned(ren, ren[:, :, 3] > 127, size)
    b[~bm] = 196
    canvas = np.full((size+65, 2*size+16, 3), 224, np.uint8)
    canvas[50:50+size, :size] = a
    canvas[50:50+size, size+16:] = b
    k.label(canvas, "ARMS POSE REFERENCE", 16, 16, 3)
    k.label(canvas, "RIG CRAFT / FIXED LENGTHS", size+32, 16, 3)
    k.save_png(output, canvas)


def compare(reference, rendered, output, view, size=640, mask_path=None):
    """MK1 alignment/IoU with explicit threshold calibration for these backgrounds."""
    ref, ren = k.load_image(reference), k.load_image(rendered)
    rm = k.reference_mask(ref, saturation=.16, dark=125)
    mm = (k.load_image(mask_path) if mask_path else ren)[:, :, 3] > 127
    a, am, ar = k.aligned(ref, rm, size)
    b, bm, br = k.aligned(on_gray(ren), mm, size)
    if mask_path is None:
        b[~bm] = 196
    iou = float(np.count_nonzero(am & bm)/np.count_nonzero(am | bm))
    masks = np.concatenate((np.repeat(am[:, :, None], 3, 2)*255,
                            np.repeat(bm[:, :, None], 3, 2)*255), axis=1)
    k.save_png(output.with_name("mask-"+view+".png"), masks)
    canvas = np.full((size+80, size*3+32, 3), 224, np.uint8)
    overlay = np.uint8((a.astype(float)+b.astype(float))*.5)
    for i, (im, title) in enumerate(((a, "REFERENCE"), (b, "MODEL"), (overlay, "50% OVERLAY"))):
        xx = i*(size+16)
        canvas[52:52+size, xx:xx+size] = im
        k.label(canvas, title, xx+16, 18, 3)
    k.label(canvas, view+" IOU "+format(iou, ".4f"), 18, size+60, 2)
    k.save_png(output, canvas)
    return {"silhouette_iou": round(iou, 6), "passes_0_92": iou >= .92,
            "reference_bounds_px": k.bounds2(rm), "render_bounds_px": k.bounds2(mm),
            "reference_alignment_scale": ar, "render_alignment_scale": br,
            "reference_silhouette_pixels": int(rm.sum()), "render_silhouette_pixels": int(mm.sum()),
            "render_not_clipped": not(mm[0].any() or mm[-1].any() or mm[:, 0].any() or mm[:, -1].any())}
