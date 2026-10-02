# Recovered expedition food

Six sealed food pickups for the buried outcrop resources, modeled in the existing Frontier Utility style. These are editable Blender assets with portable GLB/FBX exports; food registration and loot behavior have not been added to the game.

[Browse the rendered collection](gallery.html) · [Open the editable Blender source](Outcrop_Food_Resources.blend) · [Combined GLB](Outcrop_Food_Resources.glb)

| Food | Distinctive details | Triangles | Individual exports |
|---|---|---:|---|
| Ration bar | Crimped wrapper, orange band, grain mark | 1,272 | [GLB](Ration_Bar.glb) / [FBX](Ration_Bar.fbx) |
| Dried-fruit pouch | Gusseted pouch, ribbed seal, fruit mark | 968 | [GLB](Dried_Fruit_Pouch.glb) / [FBX](Dried_Fruit_Pouch.fbx) |
| Protein tin | Rolled seams, sealed recessed lid, pull tab | 2,433 | [GLB](Protein_Tin.glb) / [FBX](Protein_Tin.fbx) |
| Nutrient-paste tube | Tapered body, folded crimp, capped neck | 2,366 | [GLB](Nutrient_Paste_Tube.glb) / [FBX](Nutrient_Paste_Tube.fbx) |
| Cracker pack | Folded packet, mustard band, biscuit mark | 1,100 | [GLB](Cracker_Pack.glb) / [FBX](Cracker_Pack.fbx) |
| Expedition meal tray | Sealed divided lid, bonded peel corner, meal mark | 3,656 | [GLB](Expedition_Meal_Tray.glb) / [FBX](Expedition_Meal_Tray.fbx) |

The set totals **11,795 triangles**, with one exported mesh per pickup and **300 editable component meshes** in the source. All materials use the shared embedded 256-by-16 `FoodPalette.png`. The file retains source components and hides the combined export copies in `EXPORT_ASSEMBLIES`; cameras, lighting and ground are in `PRESENTATION` and excluded from exports.

## Scale and origins

One Blender unit is one intended Roblox stud. Authoring is Z up. Individual files are centered horizontally on their actual exported bounds, with the lowest point at Z=0 and the object origin at `(0,0,0)`. Standard glTF/FBX axis conversion is checked by reimporting into Blender. `mesh-report.json` records exact bounds, triangles, editable part counts and the six display offsets used only by the combined collection.

Use the **individual** GLB/FBX files for pickups; the combined collection is spaced out for reviewing/editing the set. Raised markings and seams are stylized modeled detail. The packages remain sealed; no exposed edible contents are modeled as loose lunar surface food.

## Review and evidence

The gallery contains a collection lineup, reverse view, top view, six individual closeups, and a fresh imported-GLB render. Review repaired inherited primitive UV maps that sampled the wrong palette colors, normalized the bottom-center anchors, and corrected the cracker label's position. Source primitives are preserved; export cleanup removes subpixel degenerate triangles without changing the package silhouettes.

`validate.py` independently imports all six GLBs, all six FBXs and the combined GLB, and opens the saved source. Its `validation.json` checks actual geometry, triangle areas, finite normals/coordinates, UV values against the intended palette swatches, material assignments, texture pixels and embedding, object names/counts, bounds and origins. Hashes identify the audited files. Boundary edges in thin printed marks or the bonded peel tab are reported as diagnostics; the asset is not claimed to be one watertight solid.

Final validation: **PASS**, with no failures across 13 fresh exports and 300 editable source meshes. No degenerate triangles or incorrect palette UVs remain. Maximum GLB/FBX bounds difference is below 0.0000003 authored units. Parent and independent reviewer inspected the final closeups, reverse and reimport views. `completion-audit.json` and `delivery-manifest.json` record the final inventory and file hashes.

## Rebuild

Use Blender 4.4:

```text
blender --background --threads 3 --python-exit-code 1 --python build.py
blender --background --threads 3 --python-exit-code 1 --python validate.py
```

Run `make_gallery.py` with Python after rendering. `food_common.py` supplies shared material/geometry helpers; `food_rations.py` and `food_provisions.py` hold the individual modeled forms. Generation requires Blender but no external Python packages or downloaded textures.

Existing gameplay already supports physical food and `Lunar_MRE`. These models can be connected to those contracts during integration; filenames are proposed art IDs, not newly registered item types. Hunger values, regional drop chances, pickup collision, Studio importer behavior and mobile performance remain unchanged and untested by this model delivery.
