# Late-game expedition asset build plan — 2026-09-30

User-approved scope: model the four reference POIs except Stranded Excavator; model five regional buried-expedition salvage/outcrop sets; inspect every result and repair visible/export defects. Food and gameplay/Studio integration are outside this batch. User expressly authorized execution until complete or blocked.

References: ../../concepts/late-game-pois-2026-09-30/01-buried-research-habitat.png through 04-broken-mass-driver.png.

## Delivery contract

- Work only in this new asset pack. Preserve all pre-existing and concurrent workspace changes. No commit, push, Studio writes or publication.
- Four distinct editable Blender sources: habitat, relay, containment, mass driver. Put each in its own named subdirectory.
- One authoring unit = one intended Roblox stud, Blender Z up; export conversion measured, not assumed.
- Match the approved silhouettes, topology of navigable areas, two ground approaches, interiors where visible, damaged industrial forms, restrained Frontier Utility palette.
- Export a near GLB and FBX, separate mid/far GLBs or explicit LOD geometry, simple collision proxies and marker manifests. Presentation terrain, cameras and lights never enter art exports.
- Shared ground textures come from the repository's lunar terrain sources, and must be embedded/resolvable in exports.
- Each POI has hero, reverse, overhead/cutaway and detail renders. Independently reimport exports and inspect a reimport render.
- Audit finite geometry, mesh topology/normals, UV/materials, export names/bounds, collision/route clearances, LOD silhouette and export counts. State offline evidence precisely.
- Five outcrop regions: Landing Basin, Ejecta Fields, Fracture Belt, Shattered Highlands, Deep Frontier. Three stages per region: intact, exposed, spent. Keep one ground anchor and a closed buried skirt; preserve visible human salvage clues.
- Outcrop previews include region lineup, stage lineup and flat/slope/uneven ground fit. Models only; no runtime loot tables or mining implementation.
- Use restrained geometry detail and material variation, not a field of random boxes. Model the actual distinctive structure in the reference.

## Task ownership and review

1. Buried Research Habitat: isolated modeler, self-review, parent image inspection and repair.
2. Broken Ridge Relay: isolated modeler, self-review, parent image inspection and repair.
3. Broken Mass Driver: isolated modeler, self-review, parent image inspection and repair.
4. Crimson Containment Site: root modeler, independent image review and repair.
5. Regional outcrop family: first available modeler, root ground/material/continuity review.
6. Final review: inspect every final image and fresh reimport report, repair material findings, produce a concise gallery/index and delivery manifest.

Modelers own only their subdirectories. No shared generated files or mutable helper dependency. Reuse existing code by copying only into the owned directory when helpful.

## Resource coordination

Windows host: 12 logical CPU threads, about 16 GiB RAM. Use Blender background mode and at most 3 threads per modeling/render process while three modelers work. Eevee previews; moderate resolution/samples. Avoid simultaneous high-resolution Cycles jobs. No visible helper windows.

## Rulings

- Direct execution is authorized by the user's explicit model request and approved reference images; no additional design/plan approval round.
- This is new art authoring in isolated asset directories, not a production gameplay branch. Existing checkout is preserved.
- Separate independent geometry deliveries allow parallel authoring. Parent conducts final quality review; an agent's completion alone is not acceptance.

