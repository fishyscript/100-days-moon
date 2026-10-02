# Chunk 2: distance-based ore presentation prototype

The user approved a distance-based reveal prototype after finding the ore specimens too subtle. This is ready for a Studio visual review in Game (114300851838412). Chunk 3 remains held. The detailed V2 kit is still not imported; review this behavior using the existing imported sample kit first.

## Behavior and ownership

- Beyond 100 studs from the character root, mineral surfaces use the host rock's neutral PBR material and tint.
- From 100 to 60 studs, a smooth distance curve reveals the mineral color. A 0.22-second exponential response smooths movement between distance samples.
- Within 60 studs, Coal is dark, Iron has a warm branching vein, and Lunacite is cyan. Mineral coverage is larger in these disposable samples.
- Host geometry, host color, collision and placement remain fixed while walking. No transparency swap or model swap is used for distance presentation.
- The controller runs only in Studio, only in this Game place, and only for Models tagged `OreRevealPreview`. No production ore tags, rewards, mining validation, remotes or spawn tables changed.

`GameConfig.ORE_REVEAL` owns tuning. `OreRevealRules` contains the pure fade and smoothing math. `OreRevealController` applies the Studio/place gate; `OreRevealPresentation` tracks tagged models, caches parts, samples distance at 10 Hz and interpolates transitioning minerals. The explicit `TerrainArtSampleReview` server fixture prepares neutral material instances and tags specimens. Clients tint their own visual copies; the server keeps neutral colors.

## Verification

- Six source scripts matched Studio by normalized byte count and Adler checksum before the first Play. The final material-removal fix and double-sided preview setting were then confirmed in Edit before a fresh Play.
- All 40 rule checks passed in Studio. Ten controlled approach/retreat distances gave exact settled results: 100/120 studs = 0; 90 = 0.15625; 80 = 0.5; 70 = 0.84375; 60/12 = 1. All nine Iron BaseParts kept their geometry/collision properties and all nine host color properties stayed unchanged.
- All 21 lifecycle checks passed after fixing a deferred `DescendantRemoving` event: late parts/attributes/materials, material removal and same-frame replacement, workspace exit/re-entry, missing/restored character root, tag removal/re-add, repeated instance replacement and full cleanup. The isolated presenter returned to zero connections, parts and models after destruction. Reparenting simulates streaming lifecycle; this is not a live multi-client streaming test.
- Six Large/Medium/Small fixture replacements preserved all five Iron host/collider parts exactly. The final fresh Play repeated Small/Large replacement (10 fixed-part comparisons), and all 10 server mineral colors remained neutral with no client alpha attribute replicated to the server. These are disposable lifecycle fixtures, not real mining-stage integration.
- A real server respawn recovered the controller. Normal navigation from the route start completed and reached Iron's fully revealed range (58.54 studs). A subsequent automated navigation target failed to find a route; full integrated traversal is not claimed by this prototype.
- Actual Game lighting and its flashlight were used. Near Coal, Iron and Lunacite were inspected at quality 21; Lunacite also at quality 1 and in the iPhone 17 Pro landscape emulator (749 x 361, game orientation LandscapeSensor). The mobile crystal remained visible. This is appearance evidence, not physical-mobile performance proof.
- StyLua checks and a full Rojo build pass. Focused Luau analysis has no diagnostics in the changed reveal code; the dependency graph still reports 25 existing DecorCatalog shape errors and two unrelated GameConfig errors at lines 1572/1575.

Studio review uses boosted health, enemies moved away, a temporary oxygen refill and real registered emergency fuel cells to restore exploration level 1. Stop Play discards all review instances and terrain/material overrides. Studio is left in Play at the route start, normal camera and movement restored, average-laptop viewport and quality 21. Iron is 125.08 studs away with reveal alpha 0.

## Iron face correction

Studio inspection exposed an existing art defect: V1 Iron's thin seam faces pointed inward, so single-sided rendering showed only the two small facets. The disposable fixture enables double-sided mineral faces. The V2 source had the same winding issue; the authoring script now fixes the front-face winding before export. Fresh individual GLB/FBX/OBJ and combined-bundle checks found 28 outward front faces and zero inward front faces. Triangle counts and collider envelopes are unchanged, and all 12 embedded texture pixel comparisons still pass.

Corrected V2 combined bundle SHA-256: `F8E40B6765A6CE571BD45086D20F2A90F4A9132827C5F3BE3BEE52B1FA48A363`. It supersedes the earlier V2 bundle hash; no native import or source-library replacement has occurred.

## User checkpoint

Walk toward and away from the three samples. Judge whether nearby ore is clear enough and whether the reveal feels gradual. Approval of this look is needed before proceeding with the remaining chunk-2 V2 import/texture verification and the later production integration. No commit or publish was made.

Compact engine results: [ore reveal evidence](terrain-rework-chunk-2-ore-reveal-evidence.json). Conversation capture IDs: `OreRevealFinalIronHigh`, `OreRevealFinalCoalHigh`, `OreRevealFinalLunaciteHigh`, `OreRevealFinalLunaciteLow`, `OreRevealFinalLunaciteMobileLow`.
