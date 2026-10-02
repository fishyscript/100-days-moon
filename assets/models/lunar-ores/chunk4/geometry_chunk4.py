"""Chunk 4 bold angular ore solids. Blender Z-up; the readable front is -Y."""

import math
import random

import bpy
import bmesh
from mathutils import Vector


STUDS_PER_TILE = 12.0


def faceted_solid(name, outline, front_y, back_y, seed, material):
    """Closed, low-poly bevelled prism from a convex x/z outline."""
    center_x = sum(point[0] for point in outline) / len(outline)
    center_z = sum(point[1] for point in outline) / len(outline)
    outline = sorted(outline, key=lambda point: math.atan2(point[1] - center_z, point[0] - center_x))
    rng = random.Random(seed)
    chipped = []
    for i, (x, z) in enumerate(outline):
        nx, nz = outline[(i + 1) % len(outline)]
        chipped.append((x, z))
        if math.hypot(nx - x, nz - z) > 0.68:
            t = rng.uniform(0.41, 0.59)
            inset = rng.uniform(0.055, 0.095)
            mx, mz = x + (nx - x) * t, z + (nz - z) * t
            chipped.append((mx + (center_x - mx) * inset, mz + (center_z - mz) * inset))
    outline = chipped
    n = len(outline)
    outer = [(x, front_y + rng.uniform(-0.035, 0.035), z) for x, z in outline]
    mid_front = [
        (center_x + (x - center_x) * 0.91, front_y - rng.uniform(0.035, 0.09), center_z + (z - center_z) * 0.91)
        for x, z in outline
    ]
    inner = [
        (center_x + (x - center_x) * 0.69, front_y - rng.uniform(0.11, 0.19), center_z + (z - center_z) * 0.69)
        for x, z in outline
    ]
    front_center = (center_x + rng.uniform(-0.10, 0.10), front_y - 0.14, center_z + rng.uniform(-0.10, 0.10))
    mid_side = [(center_x + (x - center_x) * 0.96, (front_y + back_y) * 0.5, center_z + (z - center_z) * 0.96) for x, z in outline]
    back = [(center_x + (x - center_x) * 0.79, back_y + rng.uniform(-0.04, 0.04), center_z + (z - center_z) * 0.85) for x, z in outline]
    back_center = (center_x, back_y + 0.02, center_z)
    vertices = outer + mid_front + inner + [front_center] + mid_side + back + [back_center]
    front_index = 3 * n
    side_start = front_index + 1
    back_start = side_start + n
    back_index = back_start + n
    faces = []
    for i in range(n):
        nxt = (i + 1) % n
        faces.extend((
            (i, nxt, n + nxt),
            (i, n + nxt, n + i),
            (n + i, n + nxt, 2*n + nxt),
            (n + i, 2*n + nxt, 2*n + i),
            (front_index, 2*n + i, 2*n + nxt),
            (i, side_start + i, side_start + nxt),
            (i, side_start + nxt, nxt),
            (side_start + i, back_start + i, back_start + nxt),
            (side_start + i, back_start + nxt, side_start + nxt),
            (back_index, back_start + nxt, back_start + i),
        ))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    mesh.materials.append(material)
    return obj


def finish_mesh(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.quads_convert_to_tris()
    bpy.ops.object.mode_set(mode="OBJECT")
    mesh = obj.data
    mesh.validate(clean_customdata=False)
    mesh.update()
    uv = mesh.uv_layers.new(name="WorldProjected12Studs")
    for polygon in mesh.polygons:
        normal = polygon.normal
        ax, ay, az = abs(normal.x), abs(normal.y), abs(normal.z)
        for loop_index in polygon.loop_indices:
            p = obj.matrix_world @ mesh.vertices[mesh.loops[loop_index].vertex_index].co
            if ax >= ay and ax >= az:
                u, v = p.y, p.z
            elif ay >= ax and ay >= az:
                u, v = p.x, p.z
            else:
                u, v = p.x, p.y
            uv.data[loop_index].uv = (0.5 + u / STUDS_PER_TILE, 0.5 + v / STUDS_PER_TILE)
        polygon.use_smooth = False
    return obj


def join_group(objects, name):
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]
    bpy.ops.object.join()
    joined = bpy.context.object
    joined.name = name
    joined.data.calc_loop_triangles()
    return joined


def geometry_recipe(kind):
    # Individual exposed masses form the outer silhouette; there is no shared roof or shell.
    if kind == "Coal":
        host = [
            ("RearSlope", [(-2.88,0.0),(-2.76,1.72),(-1.76,3.64),(-0.56,3.03),(1.19,2.23),(2.82,1.45),(2.79,0.0)], -1.23, 2.08),
            ("HighLeftSplit", [(-2.88,0.02),(-2.81,1.67),(-1.79,3.72),(-0.91,3.80),(-0.33,3.04),(-1.09,2.19),(-1.16,0.86)], -1.72, 0.04),
            ("UpperRightShoulder", [(-0.19,1.92),(0.10,2.53),(1.17,2.44),(2.34,2.14),(2.76,1.62),(1.70,1.65),(0.78,2.17)], -1.27, 0.47),
            ("LowLeftBrokenFace", [(-2.83,0.0),(-2.86,1.13),(-1.82,1.83),(-0.60,1.52),(0.02,0.72),(-0.60,0.0)], -1.94, 0.12),
            ("LowRightBrokenFace", [(0.44,0.02),(1.26,0.54),(1.68,1.48),(2.55,1.66),(2.90,0.81),(2.77,0.0)], -1.69, 0.32),
            ("HighChip", [(-2.49,2.69),(-2.08,3.56),(-1.23,3.87),(-0.68,3.46),(-1.22,3.06)], -1.86, 0.19),
        ]
        mineral = [
            ("UpperCoalBed", [(-1.65,2.47),(-1.40,3.39),(-0.68,3.48),(0.12,2.94),(-0.22,2.39),(-0.91,2.13)], -1.87, 0.50),
            ("DiagonalCoalBed", [(-0.97,1.49),(-0.38,2.35),(0.24,2.66),(1.28,2.23),(1.61,1.53),(0.60,1.16)], -1.98, 0.53),
            ("LowerCoalBed", [(0.27,0.65),(0.75,1.32),(1.59,1.62),(2.38,1.19),(2.53,0.56),(1.64,0.33)], -1.91, 0.43),
        ]
    elif kind == "Iron":
        host = [
            ("RearBed", [(-2.90,0.0),(-2.81,1.80),(-1.90,3.33),(-0.77,3.61),(1.45,3.21),(2.88,2.44),(2.87,0.0)], -1.15, 2.00),
            ("HighLeftTerrace", [(-2.88,0.08),(-2.82,1.81),(-2.05,3.25),(-1.26,3.56),(-0.58,2.96),(-0.66,1.95),(-1.08,0.84)], -1.44, 0.15),
            ("BackUpperStep", [(-1.02,2.14),(-0.73,3.23),(0.52,3.57),(1.61,3.28),(2.24,2.47),(1.33,2.04)], -1.23, 0.45),
            ("LeftFrontPlinth", [(-2.85,0.0),(-2.72,1.16),(-1.75,1.87),(-0.54,1.64),(0.35,1.00),(-0.32,0.0)], -1.94, 0.10),
            ("RightFrontStep", [(0.76,0.03),(1.18,1.17),(1.76,2.10),(2.65,2.52),(2.91,1.69),(2.86,0.0)], -1.72, 0.22),
            ("CenterBrokenBlock", [(-0.43,1.47),(0.18,2.14),(1.16,2.21),(1.40,1.74),(0.72,1.38)], -1.51, 0.31),
        ]
        mineral = [
            ("UpperGunmetalRust", [(-0.66,2.29),(-0.49,3.19),(0.34,3.44),(1.30,3.08),(1.50,2.37),(0.53,2.04)], -1.73, 0.56),
            ("MiddleRustFracture", [(-0.47,1.25),(0.06,2.12),(1.02,2.52),(1.93,2.22),(2.13,1.58),(1.12,1.12)], -1.93, 0.45),
            ("LowerRustStep", [(0.42,0.48),(1.07,1.22),(1.94,1.47),(2.42,1.07),(2.39,0.31),(1.48,0.18)], -1.89, 0.36),
        ]
    else:
        host = [
            ("RearWedge", [(-2.72,0.0),(-2.78,1.63),(-1.66,3.76),(-1.24,3.90),(0.23,3.02),(1.79,1.97),(2.82,0.0)], -1.22, 2.06),
            ("TallLeftWedge", [(-2.70,0.0),(-2.76,1.72),(-1.73,3.79),(-1.22,3.92),(-0.48,3.18),(-0.89,2.10),(-0.96,0.57)], -1.78, 0.12),
            ("RearRightSlope", [(-0.17,2.18),(0.22,2.82),(0.69,2.98),(1.73,2.03),(2.73,0.54),(1.96,0.43),(0.83,1.66)], -1.04, 0.46),
            ("LowerLeftBrace", [(-2.69,0.0),(-2.66,1.13),(-1.86,1.73),(-0.80,1.55),(0.14,0.53),(-0.37,0.0)], -1.97, 0.10),
            ("RightBrokenButtress", [(1.31,0.0),(1.40,1.25),(1.96,2.02),(2.53,1.45),(2.84,0.0)], -1.62, 0.16),
            ("HighFractureLip", [(-1.86,3.23),(-1.47,3.78),(-1.13,3.90),(-0.65,3.31),(-0.28,2.77),(-0.83,2.53)], -1.81, 0.25),
        ]
        mineral = [
            ("UpperIceSlab", [(-0.92,2.34),(-0.79,3.38),(-0.13,3.65),(0.88,2.95),(0.84,2.35),(-0.08,2.08)], -1.82, 0.48),
            ("BroadIceFracture", [(-0.39,1.36),(-0.14,2.55),(0.83,2.87),(1.72,2.24),(1.89,1.47),(0.87,1.12)], -1.99, 0.46),
            ("LowerIceSlab", [(0.89,0.43),(1.26,1.09),(1.87,1.51),(2.38,1.07),(2.45,0.27),(1.78,0.18)], -1.88, 0.35),
        ]
    return host, mineral


def add_edge_fragments(kind, material):
    """Small cuts at the base and split edge, behind the major rock silhouette."""
    fragments = []
    positions = {
        "Coal": [(-2.12,0.35),(-1.84,1.35),(2.15,0.39),(2.35,1.71),(-0.75,3.60),(1.79,2.03)],
        "Iron": [(-2.24,0.35),(-1.88,1.18),(2.20,0.49),(2.43,1.43),(-0.97,3.39),(1.54,3.22)],
        "Lunacite": [(-2.16,0.32),(-1.93,1.32),(2.19,0.47),(2.23,1.72),(-1.43,3.56),(1.43,2.16)],
    }[kind]
    for i, (x, z) in enumerate(positions):
        width = 0.40 + (i % 3) * 0.07
        height = 0.33 + (i % 2) * 0.10
        outline = [(x-width,z-height*0.48),(x-width*0.40,z+height),(x+width*0.54,z+height*0.68),(x+width,z-height*0.42)]
        fragments.append(faceted_solid(f"HOST_EdgeCut_{i+1}", outline, -1.75, -0.62, 402 + i * 13, material))
    return fragments


def front_coverage(host, mineral, bounds, samples_x=160, samples_z=112):
    """Front orthographic ray test: first visible material per x/z pixel."""
    def first_hit(obj, x, z):
        origin = obj.matrix_world.inverted() @ Vector((x, -10.0, z))
        direction = obj.matrix_world.inverted().to_3x3() @ Vector((0, 1, 0))
        hit, position, normal, _ = obj.ray_cast(origin, direction.normalized())
        if not hit:
            return None
        return ((obj.matrix_world @ position).y, (obj.matrix_world.to_3x3() @ normal).normalized().y)
    visible = 0
    mineral_pixels = 0
    outward_pixels = 0
    for ix in range(samples_x):
        x = bounds[0] + (ix + 0.5) * (bounds[1] - bounds[0]) / samples_x
        for iz in range(samples_z):
            z = bounds[2] + (iz + 0.5) * (bounds[3] - bounds[2]) / samples_z
            host_hit = first_hit(host, x, z)
            mineral_hit = first_hit(mineral, x, z)
            if host_hit is None and mineral_hit is None:
                continue
            visible += 1
            if mineral_hit is not None and (host_hit is None or mineral_hit[0] < host_hit[0]):
                mineral_pixels += 1
                if mineral_hit[1] < -0.05:
                    outward_pixels += 1
    return {
        "visibleSamples": visible,
        "mineralSamples": mineral_pixels,
        "mineralFraction": round(mineral_pixels / visible, 4),
        "outwardMineralSamples": outward_pixels,
        "outwardMineralFraction": round(outward_pixels / mineral_pixels, 4),
    }


def build_geometry(kind, host_material, mineral_material):
    host_recipe, mineral_recipe = geometry_recipe(kind)
    hosts = [faceted_solid(f"HOST_{name}", outline, front, back, 100+i*17, host_material)
             for i, (name, outline, front, back) in enumerate(host_recipe)]
    hosts.extend(add_edge_fragments(kind, host_material))
    minerals = [faceted_solid(f"MINERAL_{kind}_{name}", outline, front, back, 600+i*23, mineral_material)
                for i, (name, outline, front, back) in enumerate(mineral_recipe)]
    hosts = [finish_mesh(obj) for obj in hosts]
    minerals = [finish_mesh(obj) for obj in minerals]
    host = join_group(hosts, "HOST_BoldAngularBedrock")
    mineral = join_group(minerals, f"MINERAL_{kind}_ExposedFace")
    coverage = front_coverage(host, mineral, (-3.0, 3.0, 0.0, 4.0))
    assert 0.25 <= coverage["mineralFraction"] <= 0.35, f"{kind} coverage {coverage} outside 25–35%"
    assert coverage["outwardMineralFraction"] >= 0.99, f"{kind} visible mineral faces wind inward: {coverage}"
    for obj in (host, mineral):
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bad_edges = sum(not edge.is_manifold for edge in bm.edges)
        bm.free()
        assert bad_edges == 0, f"{obj.name} has {bad_edges} nonmanifold edges"
    return [host, mineral], coverage


_REFERENCE_RECIPE = geometry_recipe


def resource_recipe(resource):
    """Derive nine distinct fracture directions from the three accepted V3 rock motifs."""
    variants = {
        "Coal": ("Coal", 1.0, 1.0, 0.0, False),
        "Iron": ("Iron", 1.0, 1.0, 0.0, False),
        "Silver": ("Coal", 1.06, 0.83, -0.12, True),
        "Bismuth": ("Iron", 0.94, 0.94, 0.19, False),
        "Gold": ("Iron", 1.05, 0.79, -0.11, True),
        "Rosalight": ("Lunacite", 1.06, 0.76, 0.08, True),
        "Veridite": ("Coal", 0.92, 0.91, 0.20, False),
        "Lunacite": ("Lunacite", 1.0, 1.0, 0.0, False),
        "Crimsonite": ("Iron", 0.90, 1.08, -0.18, True),
    }
    base, width, height, shear, flip = variants[resource]
    host, mineral = _REFERENCE_RECIPE(base)

    def transform(chunks):
        transformed = []
        for index, (name, outline, front, back) in enumerate(chunks):
            # A different front-depth cadence makes the broken faces read as geology,
            # not one shared shell with nine colors. The affine x/z change preserves
            # closed, outward-wound prisms because faceted_solid re-sorts each outline.
            points = []
            for x, z in outline:
                handed_x = -x if flip else x
                points.append((handed_x * width + shear * (z - 1.8), z * height))
            stagger = (index % 3 - 1) * 0.045
            transformed.append((name, points, front + stagger, back))
        return transformed

    return base, transform(host), transform(mineral)
