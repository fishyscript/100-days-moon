# Supply cache

The sealed loot chest that spawns at every POI's `Loot_01` socket. A player
holds the prompt, the lid swings open, the loot lands on an arc in front of
the chest and the party is paid StarDust. Spec:
[poi-supply-caches](../specs/poi-supply-caches.md); runtime:
[LootCacheSystem](../systems/LootCacheSystem.md).

## Look

- Camp-machine family, same palette as the
  [shield generator](shield-generator.md): charcoal base on four bolted foot
  nests, sage body with recessed seams and an orange stripe, cyan Neon status
  strip, yellow latches and handle, sand lid with a charcoal trim on a steel
  rear hinge. An asymmetric ID plate on the +X side lets the import fitter
  reject mirrored imports.
- Renders: `assets/models/supply-cache/beauty-*.png`; `beauty-open.png`
  shows the lid at its open angle.

## Units and contract

- 1 Blender unit = 1 stud, Z up, front (prompt face) −Y, origin at the base
  centre on the ground. Roblox: front −Z.
- Template contract kept by the install tool:
  `ServerStorage.Assets.Caches.SupplyCache` is an Archivable Model with
  `Root` PrimaryPart, a `Collision` folder with one invisible box, a
  `PromptAnchor` Attachment on the front face, `StatusStrip` (Neon) with a
  `StatusLight` PointLight, and the lid parts tagged with the
  `AnimGroup = "Lid"` attribute plus an `AnimPivot` Attachment on the rear
  hinge. Opening rotates the lid 105° about the pivot's local X axis. No
  scripts or authored prompts. Marker data: `assets/models/supply-cache/markers.json`
  (schema `cache-markers-1`).
- Installer: `tools/model-install/install_cache.luau` from
  `build_cache_install_spec.py`.

## Status (2026-10-21)

From `assets/models/supply-cache/mesh-report.json` and `markers.json`:

- 6.0 × 4.5 × 2.99 studs, 1,312 triangles, 14 single-material objects.
- Exported to FBX and GLB; installed in Studio on 2026-10-24 (below). Before that, a stand-in built from the
  markers was installed in the dev place (unsaved) and playtested: three
  caches spawned Sealed at the cargo landers, the `OpenCache` debug command
  opened one through the real prompt path (state Open, prompt removed, 15
  StarDust pending, RationBar plus two pool items on the arc, light off,
  strip sand). The client lid tween could not be observed because client
  tweens do not step without rendering in a headless Studio session (verify).

## In Studio (2026-10-24)

Uploaded through Open Cloud with `tools/model-install/upload_fbx_open_cloud.py`,
inserted into the dev place and installed with `install_cache.luau` in
`import` mode; `verify_cache` passed (3 lid parts). In a fast-mode playtest
three mesh caches spawned Sealed at the cargo landers and `OpenCache` opened
one (state Open, prompt removed). Source: session log 2026-10-24.

- **Uploaded asset ID (Model asset, group 751477154):** `115185356363086`
  (`tools/model-install/uploaded-assets.json`).
- (verify) Lid swing on a rendering client, sound, touch prompt.

Sources: `assets/models/supply-cache/README.md`, `build.py`, `markers.json`,
`tools/model-install/cache-install-spec.json`.
