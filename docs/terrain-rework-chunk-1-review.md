# Chunk 1 — reveal boundary prototype

Status: **accepted by the user on 2026-09-26**, with the requested dust increase completed and visually checked. Chunk 2 has reached its Studio art-review checkpoint; the account below records chunk 1 at acceptance. Nothing committed or published.

## Result

The tall transparent fog layers have been removed. The existing invisible server collision ring and periodic player correction remain authoritative. Clients show a thin warm-colored line along nearby Terrain, restrained dust, a proximity shimmer, and a warning before contact. Distant silhouettes stay visible; the cyan oxygen dome keeps its existing behavior.

An upgrade produces one outward ground wave from the previously accepted radius to the next radius, after that level's terrain readiness is confirmed. Stale publications cannot shrink the frontier; joining at an existing radius and respawning do not replay it. Startup confinement still uses the smaller 48-stud camp boundary.

## Verification

- Final fresh Play: **305 checks passed** — GeneratorRevealRulesTests 25, RevealBoundaryRulesTests 27, LevelBoundaryRulesTests 19, WorldGenerationReportTests 234.
- All 11 changed/new Luau files passed StyLua and Luau syntax compilation. The full default Rojo project built successfully. These checks are not a claim of a standalone Roblox type-analysis pass.
- All 11 final Studio script sources match the canonical files by normalized byte length and Adler-32 fingerprint; the integrated files also match the reviewed worktree by SHA-256. Git HEAD and index are unchanged.
- Seed **104729**, generation/assets **8/6**, manifest digest **16a0c29b**, matching chunk 0. Final fresh Play was playable at 13.07 s and fully ready at 17.75 s. Generation still exceeds the existing 10-second playable target; this chunk changes presentation, not generation timing.
- Three existing opening fuel cells restored level 1. Two existing coal deposits were mined through the normal validated mining remote, and their registered pickups were delivered to the real fuel intake. The server advanced from radius **128 to 256** and the client produced exactly one matching pulse.
- A temporary client readiness fixture held a 400-stud candidate at 256 until ready. Rapid 400 → 640 → 1024 updates left one pulse folder. A stale 256 update did not retract the accepted 1024 frontier. The server remained at its real level 2 / radius 256 throughout those client-only fixtures.
- A real server-triggered character respawn cancelled the active pulse without replay. Replacing the client marker with an existing-radius snapshot also produced no replay. A separate late-joining network client was not launched.
- Startup had 64 invisible collision segments across the normal and confinement rings; after restoration only the 32 exploration segments remained. All inspected segments were invisible, collidable, non-queryable, non-touchable, and pathfinding-pass-through. Only RunPlayers collided with MapRevealBoundary; enemies, rescue NPCs, items, and projectiles did not.
- A player placed outside radius 128 was corrected to distance 124 by the unchanged server containment loop.
- High/low graphics captures cover far, near, and contact views on the basin and an elevated frontier. The warning and line remain visible with dust disabled. Native warning text fits the inspected viewport.
- A Terrain-overhead probe passed; underground viewers retain the warning while the outdoor line is suppressed to avoid drawing a cave roof as the floor.

## Cost and limits

The persistent effect owns **72 client Parts and 8 ParticleEmitters**: 64 pooled edge segments and 8 invisible dust anchors. A pulse adds at most 49 Parts for up to 2.6 seconds, giving **121 Parts at peak**. No reveal geometry is added to the server beyond the existing containment rings.

Surface sampling uses 65 Terrain rays, capped at one moving sample per 0.2 seconds; stationary samples refresh every 2 seconds for streaming. Terrain-overhead detection adds one ray per active update. The edge is culled beyond 96 studs; a hidden edge performs no surface sampling and only hides/clears its pool on the transition. The temporary pulse samples at 10 Hz for 1.8 seconds. Particle effects are optional for readability.

At the fixed elevated frontier, 3-second desktop samples measured **160.4 FPS at quality 21** and **165.0 FPS at quality 1**, with worst sampled frames of 10.06 ms and 8.82 ms. Each sample observed 130 surface rays. These short capped desktop measurements are not a mobile performance benchmark or proof of zero overhead.

Captures use current game lighting and Terrain; the terrain/material/ore art rework has not started. The line follows outdoor Terrain and is naturally occluded by opaque rocks; it does not paint over imported rock surfaces. Full cave traversal, real-device mobile testing, and a multi-client late join remain later integration checks. The optional generator-reveal audio hook remains silent if no configured owned sound is present.

For controlled integration captures, NPCs were held away from camp, player health was temporarily increased, and the player/camera were positioned by the test harness. This proves reveal integration, not ordinary combat survivability. Stop discarded these fixtures. Studio was returned to Edit with its prior camera and graphics settings restored.

## Source and review

Seven existing files changed and four files were added. The canonical source paths were checked against the chunk-0 SHA-256 manifest before integration. Only this chunk's 11 source files were copied back; unrelated work was preserved. The isolated worktree retains the same source and the scoped Rojo server on **localhost:34872**.

- MapRevealSystem owns server containment and publishes radius/center; visible fog construction and fog touch handlers are gone.
- RevealBoundaryRules owns pure readiness/monotonic and warning/arc decisions.
- RevealBoundaryController owns the persistent pool, dust, warning, and accepted-radius event.
- RevealBoundarySurface owns terrain sampling and pooled ground geometry.
- GeneratorRevealPresentationController owns the short-lived upgrade pulse and cleanup.
- GameConfig / DecorCatalog hold presentation tuning; MapGenerationValidator checks the new fields.

Evidence: [runtime checks](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk1-evidence/runtime-checks.json), [final console](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk1-evidence/final-play-console.log), and [scoped source hashes](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk1-evidence/scoped-source-manifest.json).

## User checkpoint 1

Accepted by the user on 2026-09-26, with a request for noticeably more dust and authorization to begin chunk 2. The subsequent tuning keeps eight emitters and increases rate 1.2 to 4, lifetime 2.5 to 3.5 seconds, size 2-5 to 2.5-6.5 studs, and opacity from 10% to 22%. Nearby dust extends to 75 studs; reveal pulse emission increases from 12 to 24 particles. The steady emission estimate rises from 24 to 112 particles across all eight emitters. This is an estimate, not an engine particle-count measurement.

The revised configuration was formatted, built, synced and checked in a fresh Studio Play at high and lowest graphics. A three-second quality-1 desktop sample measured 165.0 FPS with an 8.56 ms worst sampled frame. The warning remained readable. GameConfig and DecorCatalog were copied back to canonical source, and Studio returned to Edit with its original camera and graphics settings. The prior full engine suite was not rerun for this isolated presentation tuning.

Dust revision captures: [high](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk2-evidence/chunk2-dust-increase-high.jpg), [low](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk2-evidence/chunk2-dust-increase-low.jpg).

Press Play in Game and approach the exploration edge. Check whether it is clear before collision, whether the dust feels restrained, and whether the outward upgrade pulse feels satisfying. Accept this direction or request tuning before chunk 2 begins.

Contact, high graphics:

![Contact, high graphics](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk1-evidence/chunk1-contact-high-final.jpg)

Contact, lowest graphics with dust disabled:

![Low graphics fallback](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk1-evidence/chunk1-contact-low-no-dust.jpg)

Elevated frontier:

![Elevated frontier](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk1-evidence/chunk1-ridge-contact-q21.jpg)

Actual fuel-driven upgrade:

![Actual upgrade](../.superpowers/sdd/2026-09-22-terrain-and-reveal-rework/chunk1-evidence/chunk1-upgrade-actual-q21.jpg)
