"""Package the frozen 12 geology and 45 ore prototypes into one Studio GLB.

The package has exactly 57 top-level prototype parents. Ore sources carry two
visual meshes and one COLLIDER_ mesh; geology sources carry one visual mesh and
no collider guide. Run in Blender 4.4 with --python.
"""

import hashlib
import json
from pathlib import Path

import bpy


HERE = Path(__file__).resolve().parent
ASSETS = HERE.parents[2]
GEO = ASSETS / "models" / "lunar-geology" / "chunk4"
ORE = ASSETS / "models" / "lunar-ores" / "chunk4"
MAPS = ASSETS / "materials" / "lunar-terrain" / "bold-v3" / "rough-pass"
OUTPUT = HERE / "LunarChunk4All57.glb"
BLEND = HERE / "LunarChunk4All57.blend"


def file_sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def mesh_bounds(root):
    points = [part.matrix_world @ vertex.co for part in root.children if part.type == "MESH"
              for vertex in part.data.vertices]
    return [[round(min(point[axis] for point in points), 6) for axis in range(3)],
            [round(max(point[axis] for point in points), 6) for axis in range(3)]]


def import_ore(ore_manifest):
    bpy.ops.import_scene.gltf(filepath=str(ORE / "LunarOreChunk4_All45.glb"))
    roots = {obj.name: obj for obj in bpy.context.scene.objects if obj.parent is None and obj.type == "EMPTY"}
    expected = {entry["templateName"] for entry in ore_manifest["templates"]}
    assert set(roots) == expected, (len(roots), sorted(set(roots) ^ expected))
    host_materials = [mat for mat in bpy.data.materials if mat.name.startswith("HOST_Bedrock_RoughPass_12Studs")]
    assert len(host_materials) == 1
    report = []
    for entry in ore_manifest["templates"]:
        root = roots[entry["templateName"]]
        children = [obj for obj in root.children if obj.type == "MESH"]
        names = {obj.name for obj in children}
        expected_children = set(entry["visualMeshes"]) | {entry["colliderMesh"]}
        assert names == expected_children, (root.name, names, expected_children)
        root["Resource"] = entry["resource"]
        root["Stage"] = entry["stage"]
        report.append({"name": root.name, "kind": "ore", "resource": entry["resource"], "stage": entry["stage"],
                       "parentTranslationBlender": [round(v, 6) for v in root.location],
                       "sourceVisualBoundsBlenderXYZ": entry["visualBoundsBlenderXYZ"],
                       "sourceColliderSizeRobloxXYZ": entry["studioColliderXYZ"],
                       "visualMeshNames": entry["visualMeshes"], "colliderMeshName": entry["colliderMesh"],
                       "sourceVisualTriangles": entry["triangleCountVisual"]})
    return host_materials[0], report


def import_geology(geo_manifest, bedrock_material):
    canonical = {"bedrock": bedrock_material}
    report = []
    for index, entry in enumerate(geo_manifest["assets"]):
        before = set(bpy.context.scene.objects)
        bpy.ops.import_scene.gltf(filepath=str(GEO / entry["visualGLB"]))
        created = [obj for obj in bpy.context.scene.objects if obj not in before]
        visuals = [obj for obj in created if obj.type == "MESH"]
        assert len(visuals) == 1 and len(created) == 1, (entry["name"], [obj.name for obj in created])
        visual = visuals[0]
        family = entry["LunarMaterialFamily"]
        assert len(visual.data.materials) == 1
        if family not in canonical:
            canonical[family] = visual.data.materials[0]
        visual.data.materials.clear()
        visual.data.materials.append(canonical[family])
        visual.name = "VISUAL_" + entry["name"]
        visual["LunarMaterialFamily"] = family
        visual["LunarSharedMaterial"] = True
        visual["GeologyProfile"] = entry["GeologyProfile"]
        root = bpy.data.objects.new(entry["name"], None)
        bpy.context.collection.objects.link(root)
        root.empty_display_type = "PLAIN_AXES"
        root.location = (-30 - (index // 2) * 28, (index % 2) * 26, 0)
        root["RockCategory"] = entry["category"]
        root["LunarMaterialFamily"] = family
        root["LunarSharedMaterial"] = True
        root["GeologyProfile"] = entry["GeologyProfile"]
        visual.parent = root
        report.append({"name": root.name, "kind": "geology", "category": entry["category"],
                       "LunarMaterialFamily": family, "LunarSharedMaterial": True,
                       "GeologyProfile": entry["GeologyProfile"],
                       "parentTranslationBlender": [round(v, 6) for v in root.location],
                       "sourceVisualDimensionsRobloxXYZ": entry["visual"]["dimensionsRoblox"],
                       "visualMeshNames": [visual.name], "colliderMeshName": None,
                       "sourceVisualTriangles": entry["visual"]["triangles"]})
    return report


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    geo_manifest = json.loads((GEO / "manifest.json").read_text(encoding="utf-8"))
    ore_manifest = json.loads((ORE / "manifest.json").read_text(encoding="utf-8"))
    assert len(geo_manifest["assets"]) == 12 and len(ore_manifest["templates"]) == 45
    assert geo_manifest["tileStuds"] == 12
    host_material, ore_entries = import_ore(ore_manifest)
    geology_entries = import_geology(geo_manifest, host_material)
    prototypes = geology_entries + ore_entries
    assert len(prototypes) == 57 and len({entry["name"] for entry in prototypes}) == 57
    roots = [obj for obj in bpy.context.scene.objects if obj.parent is None and obj.type == "EMPTY"]
    meshes = [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]
    colliders = [obj for obj in meshes if obj.name.startswith("COLLIDER_")]
    visuals = [obj for obj in meshes if obj not in colliders]
    assert len(roots) == 57 and len(visuals) == 102 and len(colliders) == 45
    assert len({id(obj.data.materials[0]) for obj in visuals if len(obj.data.materials) > 0}) == 12
    # Geology review colliders are deliberately absent: runtime adds those.
    assert all(not obj.name.startswith("COLLIDER_Formation") for obj in colliders)
    bpy.ops.file.pack_all()
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND))
    bpy.ops.export_scene.gltf(filepath=str(OUTPUT), export_format="GLB", export_yup=True,
                              export_apply=True, export_extras=True)
    report = {"version": "chunk4-all57", "name": OUTPUT.name,
              "sourceOreGLBSha256": file_sha(ORE / "LunarOreChunk4_All45.glb"),
              "sourceGeologyManifestSha256": file_sha(GEO / "manifest.json"),
              "sourceOreManifestSha256": file_sha(ORE / "manifest.json"),
              "roughMapSha256": geo_manifest["materialSha256"],
              "prototypeCount": len(roots), "geologyPrototypeCount": len(geology_entries),
              "orePrototypeCount": len(ore_entries), "visualMeshCount": len(visuals),
              "oreColliderMeshCount": len(colliders), "materialCount": 12,
              "sharedMaterialTileStuds": 12,
              "totalVisualTriangles": sum(entry["sourceVisualTriangles"] for entry in prototypes),
              "prototypes": prototypes, "outputGLBSha256": file_sha(OUTPUT)}
    (HERE / "manifest.json").write_text(json.dumps(report, indent=2) + "\n", encoding="utf-8")
    print("PASS bundled 57 prototype parents, 102 visuals, 45 ore colliders, 12 materials")


if __name__ == "__main__":
    main()
