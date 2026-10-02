# Lunar Terrain and Reveal Rework — Design Brief

Status: proposed staged delivery design, 2026-09-22. The user approved the visual reference direction and the dust/reactive-boundary recommendation, then requested a readiness assessment and explicit review checkpoints. This document records the scope; no gameplay implementation is claimed.

## Outcome

Make exploration feel like crossing a varied lunar landscape: recognizable geological regions, meaningful changes in elevation, cohesive dusty materials, embedded ore, and a generator expansion that feels connected to the world. Keep the mobile survival loop readable and navigable.

## Accepted direction

- Use the references under assets/concepts/terrain-direction-2026-09-22 and assets/concepts/region-directions-2026-09-22 as composition and material targets, not exact engine promises.
- Retain Landing Basin, Ejecta Fields, Fracture Belt, Shattered Highlands, and Deep Frontier / Crimson Anomaly.
- Combine procedural walkable Terrain with a reusable Blender rock kit and shared texture families.
- Ores remain visible as host rocks at distance; exposed minerals become recognizable nearby. Preserve forgiving mobile targeting and avoid strict model pop-in.
- Replace the four visible SmoothPlastic fog layers with sparse drifting dust, a subtle terrain-following edge, and a local reactive shimmer as the player approaches.
- Show the exact boundary before physical contact. Dust is atmosphere, not the sole access cue; the edge and warning must remain readable at low graphics settings.
- Preserve distant silhouettes. Full concealment of all locked Terrain is outside this approach.
- Keep the outer exploration field visually distinct from the smaller cyan camp oxygen dome.
- On an eligible level increase, present a brief outward pulse, clear the previous visual frontier, and establish the next one only after server readiness permits it.
- Unlocks remain permanent for the run. Fuel depletion does not retract already unlocked exploration territory.

## Unchanged gameplay contracts

- All script changes live in the repository and sync through Rojo. Studio tools inspect/playtest and edit non-script instances only.
- Server-owned reveal levels, readiness gates, player containment, and the separate startup confinement remain authoritative.
- Enemy raids, projectiles, and world items retain their existing boundary passage rules.
- Preserve the existing reveal radii: 128, 256, 400, 640, and 1024 studs.
- Preserve the stable camp reserve, raid access, POI placement/collision/socket rules, chamber access, deterministic seeds, and guaranteed resource coverage.
- Preserve oxygen/travel constraints; added vertical travel must be tested during a real return-to-camp route.
- Preserve the nine-resource economy, mining rewards, stage health, Large/Medium/Small progression, Fragment/Chunk pickups, colliders, and server hit validation.
- Do not add monetization, persistence changes, new dependencies, new damage systems, or a new weather simulation.
- Keep the current imported-rock safety ceilings unless a separately reviewed design changes them: 420 imported instances, 1110 imported published parts, 1200 combined decor parts.
- All new Luau files use --!strict; tunable values belong under the existing GameConfig configuration structure.
- No publishing or automatic commits. The user reviews changes before commit and authorizes any publication separately.

## Readiness verified on 2026-09-22

- Blender 4.4.3, Rojo 7.7.0, and StyLua 2.5.2 execute successfully.
- The source contains the five region definitions, terrain sampler/writer, deterministic manifest, imported-rock registry/publisher, resource allocator, mining templates contract, reveal server system, and client reveal controller.
- Existing tests cover generation, terrain parity, shield-boundary terrain, imported rocks, resource allocation, reveal rules, and player-boundary rules.
- Source assets for several existing POIs are already mapped through default.project.json; their compatibility must be preserved.
- The new terrain and region deliverables are images and prompts. A production geology/material kit and replacement ore family have not been delivered.
- No Roblox Studio instance is connected. Current authored Rocks/Resources inventory, creator ownership/asset permissions, imports, and runtime presentation remain unverified.
- The workspace has substantial pre-existing changes. They must be preserved and included in the baseline; a clean HEAD checkout would omit relevant current work.
- Historical test reports are references only. New source/assets require current validation.

## Responsibility boundaries and data flow

1. Blender authoring produces source scenes, exported meshes, baked maps, simple collider definitions and export reports.
2. Roblox import assigns asset identities and creates source models under the existing asset hierarchy; accepted mappings are persisted with repository-managed artifacts.
3. WorldManifestBuilderV3 and TerrainHeightmap determine geography, material selection, placements and protected spaces.
4. TerrainWriter and existing publishers produce the world using those decisions and enforce safety/budget checks.
5. MapRevealSystem publishes the authoritative exploration radius/readiness. Client presentation renders the nearby edge, dust, warnings and upgrade transition without deciding access.
6. Existing mining systems use the imported authored stages and pickup models with their stable ground anchor and GameplayCollider contracts.

## Acceptance evidence

Every review gate must show current Studio footage/screenshots or a playable scene, the user-facing checks, automated checks completed, and remaining limitations. Blender renders and reference images cannot satisfy a Studio review gate. Gate completion requires the user's explicit acceptance; elapsed time or silence is not acceptance.

See ../plans/2026-09-22-terrain-and-reveal-rework.md for delivery order and checkpoints.

