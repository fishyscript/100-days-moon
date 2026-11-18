# Stranded Excavator 05

Late-game POI: a huge mining excavator, abandoned on the Moon, with its bucket
grounded in rubble and an open engine bay players can walk into to salvage.

- **Reference:** [05-stranded-excavator.png](../../assets/concepts/late-game-pois-2026-09-30/05-stranded-excavator.png),
  from the late-game POI set (`assets/concepts/late-game-pois-2026-09-30/README.md`).
  That set proposes it for shield level 4–5. It was left out of the
  2026-09-30 modeling batch (`assets/models/late-game-expedition-2026-09-30/BUILD_PLAN.md`).
- **Style:** cartoon take on Frontier Utility. It keeps the late-game POIs'
  ten-color palette (sage and sand panels, charcoal structure, yellow safety
  hardware, faded orange stripes, a few cyan lights), from
  `assets/models/late-game-expedition-2026-09-30/broken-mass-driver/build.py`.
  The shapes are soft and toy-like: rounded edges, curved boom, cut-in windows
  and painted stripes. The user asked for "less like it was made up of parts in
  studio" and "a bit more cartoony" (chat, 2026-10-18).
- **Units:** 1 Blender unit = 1 stud, Z up, front −Y, ground at Z = 0, origin
  at the slew ring. Same contract as the late-game pack's README.
- **Size target:** about 80 × 60 studs footprint, boom top about 45 studs.
  Engine bay doorway at least 8 studs wide and 7 high; ramp no steeper than
  about 32°.
- **Triangle budget:** 35k or fewer for the near model, split into about 15
  named assemblies. Rubble and props are a separate dressing export.
- **Texture:** one shared palette image (Frontier Utility, 512 × 512, 4 × 4
  tiles). Each assembly uses one material with palette UVs.
- **Not in this pass:** mid/far LODs, Studio import, sockets, loot and enemy
  markers. Those come after the model is approved.
- **Uploaded asset ID:** none yet.

Source files: `assets/models/stranded-excavator-05/`.

## Status (2026-10-18)

Modeled and exported for review; not yet in Studio. Measured in
`assets/models/stranded-excavator-05/mesh-report.json`:

- v2, cartoon style: near art is 32,926 triangles in 8 assemblies, 86.3 ×
  55.5 × 51.7 studs. Dressing: 5,824 triangles. Collision: 28 boxes. The
  first, blocky version (10,708 triangles) is kept only as
  `preview-v1-blocky.png`.
- Engine bay door 12.0 × 7.4 studs; ramp 7.6 wide at 30.1°.
- The upper house is slewed −10° against the tracks, as in the concept's
  layout view. The bucket is tipped 16° so its teeth dig into the rubble.
- GLB and FBX reimport with matching counts and bounds, the palette texture
  resolves, and the rounded shading survives export. Details and remaining
  work are in that folder's README.md.
