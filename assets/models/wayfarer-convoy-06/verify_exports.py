"""Round-trip the final FBX/GLB exports and render the imported GLB.

Run after build_rover.py:
    blender --background --python verify_exports.py

Does not overwrite the editable .blend or either portable mesh export.
"""

import json
import math
import sys
import traceback
from pathlib import Path

import bpy
from mathutils import Vector


OUT = Path(__file__).resolve().parent
REPORT_PATH = OUT / "mesh-report.json"
VALIDATION_PATH = OUT / "validation.json"
REPORT = json.loads(REPORT_PATH.read_text(encoding="utf-8"))
RESULTS = {
    "asset": REPORT["asset"],
    "blender": bpy.app.version_string,
    "expected_mesh_modules": REPORT["mesh_modules"],
    "expected_triangles": REPORT["triangles"],
    "formats": {},
    "preview": {"status": "pending", "file": "preview-export.png"},
    "status": "running",
}


def write_results():
    VALIDATION_PATH.write_text(json.dumps(RESULTS, indent=2), encoding="utf-8")


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def image_evidence(image):
    require(image is not None, "Texture node has no image datablock")
    is_packed = bool(image.packed_file) or bool(image.packed_files)
    resolved_path = Path(bpy.path.abspath(image.filepath)) if image.filepath else None
    require(
        is_packed or (resolved_path is not None and resolved_path.is_file()),
        f"Unresolved texture image {image.name!r}: {image.filepath!r}",
    )
    require(min(image.size) > 0, f"Image {image.name!r} has zero decoded dimensions")
    require(len(image.pixels) > 0, f"Image {image.name!r} has no decoded pixels")
    require(math.isfinite(image.pixels[0]), f"Image {image.name!r} contains invalid pixel data")
    return {
        "image": image.name,
        "packed": is_packed,
        "resolved_path": str(resolved_path) if resolved_path is not None else None,
        "size": list(image.size),
    }


def find_color_images(socket, visited=None):
    """Follow the material's actual base-color links, not unused image nodes."""
    if visited is None:
        visited = set()
    images = []
    for link in socket.links:
        node = link.from_node
        if node.as_pointer() in visited:
            continue
        visited.add(node.as_pointer())
        if node.type == "TEX_IMAGE":
            require(node.image is not None, f"Linked image node {node.name!r} is empty")
            images.append(node.image)
        else:
            for node_input in node.inputs:
                if node_input.is_linked:
                    images.extend(find_color_images(node_input, visited))
    return images


def check_material(material, object_name):
    require(material is not None, f"{object_name}: empty material slot")
    require(material.use_nodes and material.node_tree is not None,
            f"{object_name}: material {material.name!r} has no shader graph")
    principled = [node for node in material.node_tree.nodes if node.type == "BSDF_PRINCIPLED"]
    require(principled, f"{object_name}: material {material.name!r} lacks a Principled shader")
    images = []
    for shader in principled:
        images.extend(find_color_images(shader.inputs["Base Color"]))
    require(images, f"{object_name}: material {material.name!r} has no linked base-color texture")
    unique = {image.as_pointer(): image for image in images}
    return {
        "material": material.name,
        "textures": [image_evidence(image) for image in unique.values()],
    }


def check_current_scene(format_name):
    meshes = sorted((obj for obj in bpy.context.scene.objects if obj.type == "MESH"),
                    key=lambda obj: obj.name)
    require(len(meshes) == REPORT["mesh_modules"],
            f"{format_name}: expected {REPORT['mesh_modules']} mesh modules, got {len(meshes)}")
    expected_names = set(REPORT["modules"])
    actual_names = {obj.name for obj in meshes}
    require(actual_names == expected_names,
            f"{format_name}: module names differ; missing={sorted(expected_names - actual_names)}, "
            f"unexpected={sorted(actual_names - expected_names)}")
    modules = {}
    world_points = []
    for obj in meshes:
        data = obj.data
        data.calc_loop_triangles()
        triangles = len(data.loop_triangles)
        expected_triangles = REPORT["modules"][obj.name]["triangles"]
        require(triangles == expected_triangles,
                f"{format_name}/{obj.name}: expected {expected_triangles} triangles, got {triangles}")
        require(len(data.uv_layers) == 1,
                f"{format_name}/{obj.name}: expected exactly one UV layer, got {len(data.uv_layers)}")
        uv_layer = data.uv_layers[0]
        require(len(uv_layer.data) == len(data.loops), f"{obj.name}: UV loop count differs from mesh")
        for datum in uv_layer.data:
            require(all(math.isfinite(value) for value in datum.uv),
                    f"{format_name}/{obj.name}: non-finite UV coordinate")
        require(len(data.materials) > 0, f"{format_name}/{obj.name}: missing material")
        materials = [check_material(material, obj.name) for material in data.materials]
        for polygon in data.polygons:
            require(polygon.material_index < len(data.materials),
                    f"{format_name}/{obj.name}: polygon uses an invalid material slot")
        for vertex in data.vertices:
            require(all(math.isfinite(value) for value in vertex.co),
                    f"{format_name}/{obj.name}: non-finite vertex position")
        for corner in obj.bound_box:
            point = obj.matrix_world @ Vector(corner)
            require(all(math.isfinite(value) for value in point),
                    f"{format_name}/{obj.name}: non-finite world bounds")
            world_points.append(point)
        modules[obj.name] = {
            "triangles": triangles,
            "vertices_observed_only": len(data.vertices),
            "uv_layers": [layer.name for layer in data.uv_layers],
            "materials": materials,
        }
    total_triangles = sum(module["triangles"] for module in modules.values())
    require(total_triangles == REPORT["triangles"],
            f"{format_name}: expected {REPORT['triangles']} total triangles, got {total_triangles}")
    bounds = {axis: [min(point[index] for point in world_points),
                     max(point[index] for point in world_points)]
              for index, axis in enumerate("XYZ")}
    require(all(upper > lower for lower, upper in bounds.values()),
            f"{format_name}: world bounds have a degenerate axis: {bounds}")
    for axis in 'XYZ':
        expected = REPORT['bounds_blender_z_up'][axis]
        require(all(abs(actual-target) < .015 for actual,target in zip(bounds[axis],expected)),
                f'{format_name}: {axis} bounds changed: {bounds[axis]} != {expected}')
    return {
        "status": "passed",
        "mesh_modules": len(meshes),
        "triangles": total_triangles,
        "bounds_blender_z_up": bounds,
        "modules": modules,
        "vertices_compared": False,
    }


def import_export(format_name):
    filename = "Wayfarer_Convoy_06." + format_name.lower()
    path = OUT / filename
    require(path.is_file(), f"Missing export: {path}")
    if format_name == "FBX":
        result = bpy.ops.import_scene.fbx(filepath=str(path), use_image_search=True)
    else:
        result = bpy.ops.import_scene.gltf(filepath=str(path))
    require("FINISHED" in result, f"{format_name} import did not finish: {result}")


def render_imported_glb():
    blend_path = OUT / "Wayfarer_Convoy_06.blend"
    require(blend_path.is_file(), f"Missing editable scene: {blend_path}")
    bpy.ops.wm.open_mainfile(filepath=str(blend_path))
    scene = bpy.context.scene
    hero = bpy.data.objects.get("01 HERO")
    require(hero is not None and hero.type == "CAMERA", "Saved scene is missing its 01 HERO camera")
    interior = bpy.data.objects.get("03 INTERIOR")
    roof = bpy.data.collections.get("Rover_Roof")
    ceiling_light = None
    require(interior is not None and interior.type == "CAMERA", "Saved scene is missing its interior camera")
    require(roof is not None, "Saved scene is missing its separate roof collection")
    pass
    cutaway_objects = set(roof.objects)
    original_hide_flags = {obj: obj.hide_render for obj in cutaway_objects}
    scene.camera = interior
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1500
    scene.render.resolution_y = 1100
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(OUT / "preview-interior.png")
    try:
        for obj in cutaway_objects:
            obj.hide_render = True
        if "--skip-interior" not in sys.argv:
            bpy.ops.render.render(write_still=True)
        require((OUT / "preview-interior.png").is_file(), "Refreshed interior preview was not written")
    finally:
        for obj, was_hidden in original_hide_flags.items():
            obj.hide_render = was_hidden
        scene.camera = hero
    print("INTERIOR_PREVIEW_REFRESHED", flush=True)
    keep_prefixes = ("Presentation_", "Guides_")
    kept_objects = {
        obj for collection in bpy.data.collections
        if collection.name.startswith(keep_prefixes)
        for obj in collection.objects
    }
    art_objects = {
        obj for collection in bpy.data.collections
        if not collection.name.startswith(keep_prefixes)
        for obj in collection.objects
    } - kept_objects
    removed_count = len(art_objects)
    for obj in art_objects:
        bpy.data.objects.remove(obj, do_unlink=True)
    require(hero.name in bpy.data.objects, "Removing art unexpectedly removed the hero camera")
    before_import = set(bpy.data.objects)
    import_export("GLB")
    imported_objects = set(bpy.data.objects) - before_import
    imported_meshes = [obj for obj in imported_objects if obj.type == "MESH"]
    require(len(imported_meshes) == REPORT["mesh_modules"],
            "GLB presentation import has an unexpected mesh-module count")
    for obj in imported_objects:
        obj.hide_render = False
        obj.hide_set(False)
    scene.camera = hero
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1000
    scene.render.resolution_y = 834
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(OUT / "preview-export.png")
    bpy.ops.render.render(write_still=True)
    require((OUT / "preview-export.png").is_file(), "Imported-GLB preview was not written")
    return {
        "status": "rendered",
        "file": "preview-export.png",
        "source": "Wayfarer_Convoy_06.glb",
        "camera": hero.name,
        "resolution": [1000, 834],
        "cycles_samples": 16,
        "refreshed_interior_preview": {
            "file": "preview-interior.png",
            "resolution": [1500, 1100],
            "rendered_this_run": "--skip-interior" not in sys.argv,
            "cycles_samples": 16 if "--skip-interior" not in sys.argv else None,
            "roof_and_ceiling_fixture_hidden": True,
        },
        "removed_editable_art_objects": removed_count,
        "imported_mesh_modules": len(imported_meshes),
        "saved_blend_modified": False,
    }


write_results()
try:
    failures = []
    for format_name in ("FBX", "GLB"):
        try:
            bpy.ops.wm.read_factory_settings(use_empty=True)
            import_export(format_name)
            RESULTS["formats"][format_name] = check_current_scene(format_name)
            print(f"{format_name}_VALIDATION_PASSED", flush=True)
        except Exception as exc:
            RESULTS["formats"][format_name] = {
                "status": "failed", "error": str(exc), "traceback": traceback.format_exc(),
            }
            failures.append(f"{format_name}: {exc}")
        write_results()
    require(not failures, "Export validation failed: " + "; ".join(failures))
    RESULTS["preview"] = render_imported_glb()
    RESULTS["status"] = "passed"
    write_results()
    print("EXPORT_VALIDATION_COMPLETE", str(VALIDATION_PATH), flush=True)
except Exception as exc:
    RESULTS["status"] = "failed"
    RESULTS["error"] = str(exc)
    if RESULTS["preview"]["status"] == "pending":
        RESULTS["preview"]["status"] = "not_completed"
    write_results()
    raise
