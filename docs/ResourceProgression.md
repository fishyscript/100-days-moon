# Resource Progression V3

World Generation V3 allocates exact, formation-derived deposits from the
current game economy before Terrain is written. This document describes the
economic and geological contract. `ResourceCatalog`, `RegionCatalog`, current
crafting recipes, generator levels, and mining rewards remain the executable
source of truth.

## Unlock and continuation order

| Reveal | Region | Newly reliable | Required continuing resources |
|---:|---|---|---|
| 1 | Landing Basin | Coal, Iron | None |
| 2 | Ejecta Fields | Silver, Rosalite | Coal, Iron |
| 3 | Fracture Belt | Bismuth, Veridite | Coal, Iron, Silver, Rosalite |
| 4 | Shattered Highlands | Gold, Lunacite | Coal, Iron, Silver, Rosalite, Bismuth, Veridite |
| 5 | Deep Frontier / Crimson Anomaly | Crimsonite | Every earlier resource |

An introduction is not enough by itself. The allocator validates every
configured continuation pair and retains it in the guaranteed Material core
after compaction. The later protected-Bonus continuation pass remains as
defensive redundancy; it is not the authoritative continuation guarantee.

## Habitat table

| Resource | Reliable level | Primary habitats | Secondary habitats |
|---|---:|---|---|
| Coal | 1 | Carbonaceous meteorite field; dark regolith basin | Shallow ejecta scatter |
| Iron | 1 | Basalt ridge; crater rim; metallic boulder | Ridge-base rockfall |
| Silver | 2 | Fresh crater wall; pale ejecta ridge | Broken crater rim |
| Rosalite | 2 | Fresh crater floor; pale ejecta pocket | Shallow impact fracture |
| Bismuth | 3 | Fractured rille wall; escarpment; drill excavation | Deep fracture pocket |
| Veridite | 3 | Dark rille; basalt fracture; trench wall | Drill-site chamber |
| Gold | 4 | Central uplift; large crater wall; highland exposure | Industrial excavation |
| Lunacite | 4 | Deep crater shadow; cave entrance; highland pocket | Subsurface chamber |
| Crimsonite | 5 | Major outer anomaly; altered impact chamber | Outer fracture pocket |

Formation sockets carry one of these habitat names. Allocation rejects any
resource/socket pairing that is not listed for that resource, even if the
position would otherwise be valid.

## Demand model

The demand model reads live configuration; it does not duplicate recipe costs
inside world generation.

Current mandatory personal recipes are:

| Per player | Coal | Iron |
|---|---:|---:|
| Space Knife | 0 | 3 |
| Energy Rifle | 2 | 1 |
| Combined | 2 | 4 |

The generator's post-opening shared raw-fuel requirement is 1,583 under the
configured audit horizon: Levels 1-4 require 1,325 raw fill after their level-up
fuel state, and one configured 120-second day of drain adds 258. The 1.5x
safety target is therefore 2,375 raw fuel. Four authored emergency cells cover
the separate opening Level 0-to-1 requirement.

Recipe material guarantees are also multiplied by 1.5 and then raised to the
non-economic content floor. With the current catalog that produces:

| Resource | Solo guaranteed units | Six-player guaranteed units |
|---|---:|---:|
| Coal | 12 | 18 |
| Iron | 12 | 36 |
| Silver | 9 | 9 |
| Rosalite | 8 | 8 |
| Bismuth | 7 | 7 |
| Veridite | 7 | 7 |
| Gold | 6 | 6 |
| Lunacite | 6 | 6 |
| Crimsonite | 4 | 4 |

The shared fuel reserve is not multiplied by party size. The allocator uses
the minimum complete-node reward as a conservative raw-fuel conversion: one
normalized yield unit is at least 18 raw for Coal, then uses each material's
configured fuel multiplier. Non-fuel crystals never count toward the fuel
target.

## Guaranteed and bonus allocation

Allocation is scarcity-first and deterministic:

1. Normalize all usable surface formation and POI-derived sockets.
2. Build and compact the maximum-party Material core until exact demand,
   introductions, every configured continuation, independent-deposit rules,
   sector spread, and Crimsonite's primary/backup contract pass.
3. Take a stable prefix for the current party size so solo and six-player
   worlds share the same core geography.
4. Protect Bonus sockets needed for per-resource targets, per-level discovery,
   defensive continuation redundancy, and party-size stability before fuel can
   consume those sockets.
5. Add a separate fuel-reserve role until the 2,375 raw safety target and the
   configured 65-75% guaranteed-yield band are both met.
6. Commit the protected bonuses, then fill any remaining overall bonus target.
7. Validate the complete set and freeze its stable IDs and socket provenance.

The 70/30 policy means guaranteed material plus fuel-reserve deposits are the
reliable core, while bonus deposits preserve discovery and seed variety. Bonus
selection never repairs a missing guarantee.

## Surface-decor resource-clearance proof

Resource allocation remains authoritative when final surface decor is placed.
Any formation, including a POI or cave host, may omit optional local surface
decor with `ResourceClearanceOccluded`, `PlacementConstraints`, or
`SelectionConstraints`. Seven records and a `0.16` share of all formations are
map-wide visual-quality targets. Exceeding either target warns rather than
discarding an otherwise playable resource layout. After the resource-aware
search fails, the builder checks complete resource-blind fallbacks. It recovers
any required semantic prefix that is genuinely clear, or stores a blocked prefix
in `witnessPlacements`, plus the witness family and first exact blocking resource
`sourceSocketId` in `witnessBlockerSourceSocketId`. It never moves, drops, or
reclassifies the blocking deposit. Placement- and selection-constraint omissions
carry no fabricated resource certificate.

The validator reconstructs the deterministic maximum-party allocation plus
protected targeted resource sockets before accepting that source-socket ID. It
then requires the witness root to remain inside the formation's configured
decor-anchor fallback domain or authored edge-socket band, using the shared
`0.01`-stud asset-position tolerance whose configuration must remain below
`0.1` stud. The blocker may intersect any certified placement using that
ordinal's exact influence radius. The complete witness still obeys slope, band,
camp, route, POI, and spacing rules. Another surface cluster in the same family
or reveal level is a visual goal rather than a resource-validity requirement.
The expected stamp families, generic rock assemblies, Tall Sightline, and
per-level decor coverage are reported and warned separately; resource, POI,
route, emitted-geometry, recipe, and hard-budget failures remain fatal.

## Deposit classes and runtime compatibility

| Class | Runtime node size | Yield units | Selection weight | Visible pieces |
|---|---|---:|---:|---:|
| Small | Small | 1 | 35 | 4-6 |
| Standard | Medium | 2 | 45 | 6-9 |
| Rich | Large | 3 | 20 | 9-12 |

Each `ResourceEntry` has a stable deposit ID, exact resource type, class,
source-socket ID, placement mode, reveal level, sector, formation, habitat,
guarantee flag, and normalized yield units. Surface entries retain exact X/Z
and yaw and resolve their final Y/normal from the validated heightfield.
Chamber entries instead carry an explicit Y, mount normal, cave ID, and
embedded socket provenance. After surface allocation, the guaranteed anomaly
primary is deterministically remapped to the Crimson focal socket, and the
drill chamber receives separate Standard Bismuth and Veridite bonus entries;
those bonuses never replace the resources' surface guarantees.

`OreSpawner` adapts both modes into the established `OreNode` runtime contract,
including the one queryable gameplay collider, staged mining rewards, target
radius, tags, and permanent per-run exhaustion at the stable anchor. Chamber
anchors are raycast only after their band is carved and must match the authored
surface normal.

Physical payout follows normalized yield exactly: Small deposits release one
Fragment and one Chunk, Standard deposits release two of each, and Rich
deposits release three of each across their staged lifecycle.

The V3 primitive library contains nine color/material-distinct preview families
in Small, Standard, and Rich variants, but startup deliberately does not install
them over the authored runtime ore library. Live nodes continue using the
validated `ServerStorage.Assets.Resources` Models; the 27 primitive templates
are opt-in previews and external-art fallbacks. Final meshes, textures, icons,
rare ambience, and authored VFX are tracked in
[WorldAssetManifest.md](WorldAssetManifest.md).

## Distribution and accessibility rules

Guaranteed material is distributed across at least three sectors, and no one
sector may exceed 45% of that resource's guaranteed yield. A mandatory
resource has at least two independent deposits. Crimsonite has an explicit
two-site rule: one primary anomaly/chamber site and one backup outer-fracture
site separated by at least two sectors.

Every selected deposit must:

- lie inside its exact reveal band;
- use an allowed habitat and appear no earlier than its reliable level;
- clear the full camp pad and blend by at least the configured 92 studs;
- clear curved raid routes, POI terrain blends, other deposits, and blocking
  decor;
- remain at or below 24 degrees final surface slope;
- declare the minimum standing radius and pass at least two of eight final
  Terrain approach samples at the configured slope and interaction-height
  limits;
- provide enough per-material guaranteed yield inside the conservative sprint
  round-trip oxygen budget; and
- preserve stable socket provenance through the manifest digest.

That placement budget uses `OXYGEN.PLANNED_CRAFTED_TANK_MAX` (150), not the
live 45-unit base tank. It preserves deterministic late-game geography for the
planned craftable tank progression; those upgrades are not implemented yet, so
the base tank alone is not expected to reach every later guarantee.

Fuel-reserve and bonus deposits may extend beyond that conservative radius.
They are optional risk/reward geography rather than the only way to satisfy a
material guarantee. Crimsonite is stricter: both its primary anomaly site and
its independent backup must be inside the budget.

The allocator samples the final height surface after formations, pads, and
route grading. Runtime publication waits for the matching Terrain band and
level readiness before creating the ore node.

## Anti-softlock rules

Generation fails before Terrain mutation if any of these are false:

- Coal and Iron have Level 1 introductions.
- Every cataloged introduction and continuation remains in the guaranteed
  Material core.
- Solo and six-player recipe guarantees meet their exact demand.
- The shared raw-fuel reserve reaches its safety target.
- Every resource meets both its guaranteed and per-resource bonus target.
- Every material demand target has enough oxygen-safe guaranteed yield.
- Sector spread, maximum share, independent-deposit, habitat, slope, camp,
  route, POI, spacing, and reveal-band rules pass.
- Crimsonite has both independent access sites.

Ore nodes are finite and never respawn during a run, so the first generated
world must remain viable without renewable mining. The final sampler records
the eight-direction approach count and requires two safe Terrain samples, but
this is not a collision-aware avatar path trace. Surface `ResourceEntry` data
does not include an authored Y or final ore-model bounds, so actual node
exposure, floating, and burial remain explicit `NotMeasured` report coverage
and mandatory Studio QA. Early trace deposits are also a configured future
policy and are not emitted by the current allocator. These limitations must
remain visible in [WorldGenerationQA.md](WorldGenerationQA.md) until the
published-model measurements become reportable.


Related system notes: [OreSpawner](systems/OreSpawner.md), [MiningSystem](systems/MiningSystem.md), [OutcropSystem](systems/OutcropSystem.md), [OpeningCoalSystem](systems/OpeningCoalSystem.md).
