# Organic V4 runtime integration

The approved Coal, Iron and Lunacite Large/Medium/Small nodes are mapped into the game through `default.project.json`. Production now uses the corrected SerializationService exports in `native-runtime/*.rbxm`; the authored `organic-v4-prototype` revision remains for provenance. Other resource families and pickups retain their previous mappings.

The initial integration checks below missed a native mesh-size serialization defect. See `native-runtime/README.md` for the correction and its additional validation requirements. Listed Size and mesh IDs alone do not prove rendered visual scale.

`OrganicOreGeometry` contains generated contact rings tied to the frozen manifest and bundle hashes. `OreGrounding` fits a footprint to the native terrain. `OrganicOrePlacement` evaluates each reachable mining stage once, and `OreSpawner` caches the resulting anchors and preflights every stage's unchanged collider. The original center hit remains the spacing reference. Fixed deposit X/Z, the random stream, collider sizes, quantities, health and rewards are preserved.

Production tilt is capped at 24 degrees, matching the allocator's surface slope limit; the earlier isolated review used 18 degrees. Sink and exposed-height limits remain unchanged. A cosmetic fit rejection cannot remove a required deposit or prevent a region becoming ready: that stage uses the prior surface orientation and lowers it only within the remaining sink/exposure allowance. These instances expose `OrganicGroundingMode` and `OrganicGroundingFallbackReason` for inspection. Cave deposits retain their existing normal-directed placement; the current cave roster contains none of these three new resource families.

Lunacite's authored near-layer mask works with the existing client pulse: full effect within 24 studs, fading out by 40 studs, on a 3.2-second cycle. The 60-100 stud mineral reveal is unchanged. No runtime asset upload, point lights or extra renderable geometry is needed.

## Verification

See `runtime-verification.json` and `runtime-mapping-report.json` for exact evidence. Game place 114300851838412, seed 104729, reached Ready in all five regions with all 125 deposits and 54 V4 nodes. The nine native models retained their saved mesh/PBR/emissive references. Thirteen grounding cases, twelve stage fits and 120 reveal assertions passed. Full Rojo build, scoped module analysis and formatting passed; broader analysis still has pre-existing dependency errors.

Scripted server mining verified Coal and Iron Large-to-depleted and Lunacite Medium-to-depleted with unchanged reward results. This checks the actual OreSpawner lifecycle, not the player's input or pickup-spawn path. The real client showed the Lunacite pulse near the player, zero emission at 50 studs, distant rock appearance at 120 studs, and a return to the near layer on approach.

Two initial-stage placements in this seed use fallback seating. Iron is fully seated at a 39-degree native surface angle; one Coal footprint retains a 0.345-stud sampled perimeter gap after the bounded adjustment. These are explicit visual limitations, not an assertion that every contact point is flush on every seed. Mobile performance and a seed-wide visual sweep were not repeated for this asset integration.

The temporary review terrain was removed and inspection lighting restored. The approved gallery is retained under ServerStorage. This work has not been committed, pushed or published.
