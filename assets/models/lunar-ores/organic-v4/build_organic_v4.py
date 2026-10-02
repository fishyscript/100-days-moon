"""Build nine organic ore-node art prototypes. Run with Blender 4.4 in background mode."""

import bpy
import bmesh
import hashlib
import json
import math
import random
from pathlib import Path

from mathutils import Vector


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[3]
ROUGH = ROOT / "assets/materials/lunar-terrain/bold-v3/rough-pass"
OLD = ROOT / "assets/models/lunar-ores/chunk4"
OLD_MANIFEST = OLD / "manifest.json"
RESOURCES = ("Coal", "Iron", "Lunacite")
STAGES = ("Large", "Medium", "Small")
SIDES = 32
RING_LEVELS = (
    (-0.78, 0.27, 0.27),
    (0.0, 0.88, 0.84),
    (0.07, 0.98, 0.95),
    (0.22, 1.03, 1.02),
    (0.41, 1.0, 0.98),
    (0.59, 0.92, 0.93),
    (0.74, 0.82, 0.84),
    (0.87, 0.68, 0.71),
    (0.94, 0.44, 0.47),
    (0.96, 0.25, 0.27),
)
PROFILE = {
    "Coal": {"phase": 0.35, "lean": -0.12, "center": (23, 23, 23, 23, 24, 25, 26, 26, 26, 26), "depth": 0.44,
             "topScale": (0.70, 0.73, 0.67)},
    "Iron": {"phase": 1.65, "lean": 0.06, "center": (25, 25, 25, 24, 24, 23, 22, 22, 22, 22), "depth": 0.43,
             "topScale": (0.76, 0.76, 0.72)},
    "Lunacite": {"phase": 2.90, "lean": -0.15, "center": (22, 22, 22, 22, 23, 24, 25, 26, 26, 26), "depth": 0.39,
                 "topScale": (0.81, 0.80, 0.76)},
}
POCKETS = {
    "Coal": ((-0.20, 0.64, 0.55, 0.23, -0.23), (0.36, 0.24, 0.25, 0.14, 0.22)),
    "Iron": ((0.12, 0.65, 0.57, 0.23, 0.25), (-0.40, 0.25, 0.25, 0.14, -0.25)),
    "Lunacite": ((0.10, 0.64, 0.56, 0.24, -0.25), (-0.38, 0.23, 0.23, 0.14, 0.22)),
}


def pocket_distance(resource, x_fraction, z_fraction):
    distances = []
    for center_x, center_z, radius_x, radius_z, angle in POCKETS[resource]:
        dx, dz = x_fraction - center_x, z_fraction - center_z
        u = dx * math.cos(angle) + dz * math.sin(angle)
        v = -dx * math.sin(angle) + dz * math.cos(angle)
        distances.append((u / radius_x) ** 2 + (v / radius_z) ** 2)
    return min(distances)


def sha(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def image(path, colorspace):
    assert path.is_file(), f"Required existing map missing: {path}"
    value = bpy.data.images.load(str(path), check_existing=True)
    value.colorspace_settings.name = colorspace
    return value


def material(name, color, normal, rough):
    value = bpy.data.materials.new(name)
    value.diffuse_color = (1, 1, 1, 1)
    value.use_nodes = True
    nodes = value.node_tree.nodes
    links = value.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (1, 1, 1, 1)
    bsdf.inputs["Metallic"].default_value = 0
    bsdf.inputs["Roughness"].default_value = 0.91
    bsdf.inputs["Emission Strength"].default_value = 0
    for label, bitmap, socket in (("ColorMap", color, "Base Color"), ("RoughnessMap", rough, "Roughness")):
        node = nodes.new("ShaderNodeTexImage")
        node.name = label
        node.image = bitmap
        links.new(node.outputs["Color"], bsdf.inputs[socket])
    normal_node = nodes.new("ShaderNodeTexImage")
    normal_node.name = "NormalMap"
    normal_node.image = normal
    converter = nodes.new("ShaderNodeNormalMap")
    converter.inputs["Strength"].default_value = 1
    links.new(normal_node.outputs["Color"], converter.inputs["Color"])
    links.new(converter.outputs["Normal"], bsdf.inputs["Normal"])
    return value


def recalc(obj):
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bad = sum(not edge.is_manifold for edge in bm.edges)
    bm.to_mesh(mesh)
    bm.free()
    assert bad == 0, f"{obj.name} has {bad} nonmanifold edges"
    mesh.update()
    for polygon in mesh.polygons:
        polygon.use_smooth = False


def uv_project(obj):
    mesh = obj.data
    uv = mesh.uv_layers.active or mesh.uv_layers.new(name="WorldProjected12Studs")
    for face in mesh.polygons:
        normal = face.normal
        ax, ay, az = abs(normal.x), abs(normal.y), abs(normal.z)
        for loop in face.loop_indices:
            p = mesh.vertices[mesh.loops[loop].vertex_index].co
            if ax >= ay and ax >= az:
                u, v = p.y, p.z
            elif ay >= ax and ay >= az:
                u, v = p.x, p.z
            else:
                u, v = p.x, p.y
            uv.data[loop].uv = (0.5 + u / 12, 0.5 + v / 12)


def mesh_object(name, vertices, faces, mat):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    recalc(obj)
    uv_project(obj)
    return obj


def wrapped_delta(index, center):
    return (index - center + SIDES // 2) % SIDES - SIDES // 2


def make_host(resource, stage, size, mat):
    width, height, depth = size
    profile = PROFILE[resource]
    root_depth = min(profile["depth"], height * 0.13)
    top = height * profile["topScale"][STAGES.index(stage)]
    rng = random.Random(2370 + RESOURCES.index(resource) * 173)
    ring = []
    for k, (z_fraction, x_fraction, y_fraction) in enumerate(RING_LEVELS):
        row = []
        z_base = z_fraction * top if z_fraction >= 0 else -root_depth * 0.78
        for j in range(SIDES):
            angle = math.tau * j / SIDES
            ridge = (
                1
                + 0.10 * math.sin(angle * 3 + profile["phase"] + k * 0.32)
                + 0.065 * math.sin(angle * 5 - profile["phase"] * 0.7 + k * 0.25)
                + 0.024 * math.sin(angle * 9 + k * 1.3)
            )
            taper = 1 + (0.06 if resource == "Iron" else -0.03) * math.cos(angle * 2 + 0.3)
            x_center = profile["lean"] * width * max(0, z_fraction) ** 1.35
            y_center = 0.05 * depth * math.sin(k * 0.58 + profile["phase"])
            x = x_center + math.cos(angle) * width * 0.40 * x_fraction * ridge
            y = y_center + math.sin(angle) * depth * 0.39 * y_fraction * ridge * taper
            z = z_base
            if k not in (0, 1):
                raw_jitter = (
                    0.055 * math.sin(angle * 4 + profile["phase"] + k * 0.64)
                    + 0.018 * math.sin(angle * 9 - k * 1.7)
                    + 0.011 * ((j + 2 * k) % 3 - 1)
                )
                jitter_limit = {2: 0.02, 7: 0.02, 8: 0.005, 9: 0.005}.get(k, 0.055)
                z += top * max(-jitter_limit, min(jitter_limit, raw_jitter))
                if k >= 7:
                    z -= top * 0.045 * max(0, math.cos(angle - profile["phase"]))
            # Two irregular recesses share the host rock without making a full-height stripe.
            distance = pocket_distance(resource, x / (width * 0.5), z / top)
            if y < 0 and distance < 2.2:
                y += min(0.48, 0.10 * height) * max(0, 1 - distance / 2.2)
            row.append((x, y, z))
        ring.append(row)
    # Keep the changed shoulder cadence inside the authored collider envelope.
    xs = [p[0] for row in ring for p in row]
    ys = [p[1] for row in ring for p in row]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    sx = min(1, width * 0.88 / (max(xs) - min(xs)))
    sy = min(1, depth * 0.88 / (max(ys) - min(ys)))
    ring = [[((x-cx)*sx, (y-cy)*sy, z) for x, y, z in row] for row in ring]
    vertices = [point for row in ring for point in row]
    bottom_index = len(vertices)
    vertices.append((0, 0, -root_depth))
    top_index = len(vertices)
    vertices.append((profile["lean"] * width * 0.8, 0, top * 0.965))
    faces = []
    for k in range(len(ring) - 1):
        for j in range(SIDES):
            nxt = (j + 1) % SIDES
            a, b = k * SIDES + j, k * SIDES + nxt
            c, d = (k + 1) * SIDES + nxt, (k + 1) * SIDES + j
            faces.extend(((a, b, c), (a, c, d)))
    for j in range(SIDES):
        nxt = (j + 1) % SIDES
        faces.append((bottom_index, nxt, j))
        faces.append((top_index, (len(ring)-1)*SIDES + j, (len(ring)-1)*SIDES + nxt))
    obj = mesh_object(f"HOST_{resource}_{stage}_OrganicBedrock", vertices, faces, mat)
    contact_ring = [[round(x, 6), 0.0, round(-y, 6)] for x, y, _ in ring[1]]
    assert len(contact_ring) == SIDES
    return obj, ring, root_depth, top, contact_ring


def make_mineral(resource, stage, host, mat, size, top):
    selected = []
    for face in host.data.polygons:
        if face.normal.y >= -0.28:
            continue
        point = face.center
        distance = pocket_distance(resource, point.x / (size[0] * 0.5), point.z / top)
        if distance < 0.70:
            selected.append(tuple(face.vertices))
    assert selected, f"{resource}/{stage} has no exposed mineral faces"
    # Face-selected pockets may touch at one vertex. Keep each edge-connected shell
    # topologically separate within the same exported MINERAL_ mesh.
    edge_faces = {}
    for index, face in enumerate(selected):
        for a, b in ((face[0], face[1]), (face[1], face[2]), (face[2], face[0])):
            edge_faces.setdefault(tuple(sorted((a, b))), []).append(index)
    neighbors = [set() for _ in selected]
    for indices in edge_faces.values():
        for a in indices:
            neighbors[a].update(i for i in indices if i != a)
    components = []
    unseen = set(range(len(selected)))
    while unseen:
        start = unseen.pop()
        component = {start}
        fringe = [start]
        while fringe:
            for next_index in neighbors[fringe.pop()] & unseen:
                unseen.remove(next_index)
                component.add(next_index)
                fringe.append(next_index)
        components.append([selected[index] for index in sorted(component)])
    vertices, faces = [], []
    for component_index, component in enumerate(components):
        # Separate touching shells after glTF splits and re-welds material/UV seams.
        used = sorted({v for face in component for v in face})
        remap = {old: new for new, old in enumerate(used)}
        n, base = len(used), len(vertices)
        for old in used:
            v = host.data.vertices[old]
            point = v.co + v.normal * 0.032
            vertices.append((point.x, point.y + component_index * 0.002, point.z))
        for old in used:
            v = host.data.vertices[old]
            point = v.co - v.normal * 0.064
            vertices.append((point.x, point.y + component_index * 0.002, point.z))
        front_faces = [tuple(remap[v] for v in face) for face in component]
        edge_count = {}
        for face in front_faces:
            for a, b in ((face[0], face[1]), (face[1], face[2]), (face[2], face[0])):
                key = tuple(sorted((a, b)))
                edge_count[key] = edge_count.get(key, 0) + 1
        faces.extend(tuple(base + v for v in face) for face in front_faces)
        faces.extend(tuple(base + n + v for v in reversed(face)) for face in front_faces)
        for a, b in edge_count:
            if edge_count[(a, b)] == 1:
                faces.extend(((base+a, base+b, base+n+b), (base+a, base+n+b, base+n+a)))
    obj = mesh_object(f"MINERAL_{resource}_{stage}_RecessedFace", vertices, faces, mat)
    return obj


def collider(resource, stage, size):
    width, height, depth = size
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, 0, height / 2))
    obj = bpy.context.object
    obj.name = f"COLLIDER_{resource}_{stage}"
    obj.dimensions = (width, depth, height)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    recalc(obj)
    obj.hide_render = True
    return obj


def bounds(*objects):
    points = [v.co for obj in objects for v in obj.data.vertices]
    return [[round(min(p[i] for p in points), 6), round(max(p[i] for p in points), 6)] for i in range(3)]


def triangles(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def front_coverage(host, mineral, bounds_xz):
    x0, x1, z0, z1 = bounds_xz
    samples_x, samples_z = 112, 100
    hits, mineral_hits = 0, 0
    for ix in range(samples_x):
        x = x0 + (ix + 0.5) * (x1 - x0) / samples_x
        for iz in range(samples_z):
            z = z0 + (iz + 0.5) * (z1 - z0) / samples_z
            ray = Vector((x, -20, z))
            hit_h, ph, _, _ = host.ray_cast(ray, Vector((0, 1, 0)))
            hit_m, pm, _, _ = mineral.ray_cast(ray, Vector((0, 1, 0)))
            if hit_h or hit_m:
                hits += 1
                if hit_m and (not hit_h or pm.y < ph.y):
                    mineral_hits += 1
    return round(mineral_hits / hits, 4), hits, mineral_hits


def select_root(root):
    bpy.ops.object.select_all(action="DESELECT")
    root.select_set(True)
    for child in root.children:
        child.select_set(True)
    bpy.context.view_layer.objects.active = root


def export_glb(root, path):
    saved = root.location.copy()
    root.location = (0, 0, 0)
    bpy.context.view_layer.update()
    select_root(root)
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", use_selection=True, export_yup=True)
    root.location = saved
    bpy.context.view_layer.update()


def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    source = json.loads(OLD_MANIFEST.read_text())
    sizes = {entry["templateName"]: entry["studioColliderXYZ"] for entry in source["templates"]}
    host_color = image(ROUGH / "bedrock_color.png", "sRGB")
    host_normal = image(ROUGH / "bedrock_normal.png", "Non-Color")
    host_rough = image(ROUGH / "bedrock_roughness.png", "Non-Color")
    host_mat = material("OrganicBedrock_RoughPass", host_color, host_normal, host_rough)
    mineral_mats = {
        resource: material(
            f"{resource}_Mineral_RoughPass",
            image(OLD / f"{resource.lower()}_mineral_color.png", "sRGB"),
            host_normal,
            host_rough,
        )
        for resource in RESOURCES
    }
    entries, roots = [], []
    for resource_index, resource in enumerate(RESOURCES):
        for stage_index, stage in enumerate(STAGES):
            name = f"{resource}_Node_{stage}"
            size = sizes[name]
            host, _, root_depth, top, contact_ring = make_host(resource, stage, size, host_mat)
            mineral = make_mineral(resource, stage, host, mineral_mats[resource], size, top)
            carrier = collider(resource, stage, size)
            root = bpy.data.objects.new(name, None)
            bpy.context.scene.collection.objects.link(root)
            for child in (host, mineral, carrier):
                child.parent = root
            visual_bounds = bounds(host, mineral)
            assert visual_bounds[0][0] >= -size[0] / 2 - 1e-5
            assert visual_bounds[0][1] <= size[0] / 2 + 1e-5
            assert visual_bounds[1][0] >= -size[2] / 2 - 1e-5
            assert visual_bounds[1][1] <= size[2] / 2 + 1e-5
            assert visual_bounds[2][0] >= -root_depth - 1e-5
            assert visual_bounds[2][1] <= size[1] + 1e-5
            fraction, pixels, mineral_pixels = front_coverage(
                host, mineral, (visual_bounds[0][0], visual_bounds[0][1], 0, visual_bounds[2][1])
            )
            assert 0.20 <= fraction <= 0.30, f"{name} front mineral coverage {fraction}"
            filename = HERE / f"{name}.glb"
            export_glb(root, filename)
            root.location = (resource_index * 11, stage_index * 10, 0)
            roots.append(root)
            entries.append({
                "resource": resource,
                "stage": stage,
                "templateName": name,
                "studioColliderXYZ": size,
                "visualMeshes": [host.name, mineral.name],
                "colliderMesh": carrier.name,
                "visualBoundsBlenderXYZ": visual_bounds,
                "contactRingLocal": contact_ring,
                "rootDepthStuds": round(root_depth, 6),
                "abovegroundTopStuds": visual_bounds[2][1],
                "frontCoverage": {"fraction": fraction, "visiblePixels": pixels, "mineralPixels": mineral_pixels},
                "triangleCountVisual": triangles(host) + triangles(mineral),
                "triangleCountCollider": triangles(carrier),
                "individualGlb": filename.name,
                "individualGlbSha256": sha(filename),
                "galleryOffsetBlenderXYZ": list(root.location),
            })
    for bitmap in bpy.data.images:
        if bitmap.source == "FILE":
            bitmap.pack()
    bpy.ops.wm.save_as_mainfile(filepath=str(HERE / "MoonOrganicOrePrototypeV4.blend"))
    bpy.ops.object.select_all(action="DESELECT")
    for root in roots:
        root.select_set(True)
        for child in root.children:
            child.select_set(True)
    bpy.context.view_layer.objects.active = roots[0]
    bpy.ops.export_scene.gltf(
        filepath=str(HERE / "MoonOrganicOrePrototypeV4.glb"),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
    )
    required = [
        ROUGH / f"bedrock_{suffix}.png" for suffix in ("color", "normal", "roughness")
    ] + [OLD / f"{resource.lower()}_mineral_color.png" for resource in RESOURCES]
    manifest = {
        "revision": "organic-v4-prototype",
        "units": "1 Blender unit = 1 Roblox stud",
        "coordinateContract": "Blender (X,Y,Z) -> Roblox local (X,Z,-Y); contactRingLocal is Roblox XYZ at local Y=0",
        "groundBlenderZ": 0,
        "sharedMaps": {path.name: sha(path) for path in required},
        "hostUvStudsPerTile": 12,
        "opaque": True,
        "metallicFactor": 0,
        "emission": 0,
        "templates": entries,
        "combinedGlb": "MoonOrganicOrePrototypeV4.glb",
        "combinedGlbSha256": sha(HERE / "MoonOrganicOrePrototypeV4.glb"),
    }
    (HERE / "manifest.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    print(json.dumps({"templates": len(entries), "coverage": [e["frontCoverage"]["fraction"] for e in entries]}))


if __name__ == "__main__":
    main()
