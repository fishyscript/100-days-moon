# Organic ore V4 — review prototype

Nine templates: Coal, Iron and Lunacite, each in Large, Medium and Small mining stages. These use compact asymmetric chipped boulders, recessed mineral pockets and closed buried roots. Host textures reuse the terrain's rough bedrock maps at 12 studs per tile.

## Import into Game

1. Open Game, place ID **114300851838412**.
2. Import **MoonOrganicOrePrototypeV4.glb** with Studio's 3D Importer. Preserve the model/child names and use **1 authored unit = 1 Roblox stud**.
3. Leave the imported scene in Workspace and reply **imported**. The review preparation tool will audit imported texture bindings, normalize the gallery offsets and create a separate review set.

No Rojo reconnect is required for this asset import. Do not replace the current runtime templates yet.

## Verified before import

- Fresh Blender reimport: nine roots, 18 visual meshes and nine collider carriers; collider dimensions, closed meshes and host UV scale checked.
- Embedded color/normal pixels and sampled roughness channels match their source textures in the combined GLB and nine individual GLBs.
- A separate placement prototype passed 12 native Luau regression cases and 27 native Terrain footprint cases: all nine authored contact rings on flat, sloped and uneven Terrain. No positive gap was measured at the 32 ring samples per case.
- Import preparation passed a fixture test for nine models, missing texture repair and invalid collider rejection.

The contact check covers sampled points, not every point between them. The native Terrain tests used authored footprints, not the newly imported meshes. Actual Studio mesh appearance, import texture persistence, mineral distance reveal and mining-stage continuity remain pending. The production ore library and placement logic have not been replaced.

`contact_sheet.png` and `hero_iron_slope.png` are renders of the authored Blender meshes, not Studio screenshots. The placement and import review tools are in `tools/ore-organic-prototype/` and are not mapped into the game.

## Studio import verified

The imported Scene in Game contained all nine models and all 54 color/normal/roughness bindings on the 18 original visual meshes. The review copies use the already verified terrain-compatible native maps, with metalness removed. Preloading the Workspace review folder succeeded. Imported crown heights and buried root depths matched the authored manifest within 0.003 studs.

`native-prototype/` now preserves nine normalized JSON/RBXMX models, native mesh IDs, PBR texture IDs and collider PrimaryPart references. `verification.json` checks 72 instances and 900 serialized properties; `studio-review.json` records native inspection results. These assets are deliberately not mapped into production.

The gallery is at `Workspace.OreOrganicPrototypeReview`, around (4128, 22, 4128), on an isolated native Terrain patch. Neutral inspection lighting is temporary: `ReviewEnvironmentBackup` stores changed Lighting/effect properties plus the original Rock override and Terrain color. Original camera transforms are attributes on the review folder. Restore these backups before removing the review, then use `NativeTerrainCheck.Cleanup()` to clear the owned patch and its marker.

Stage continuity revealed that fitting only Large can bury Small too deeply. A common fit using all 96 contact points (three stages) and the smallest stage's exposure budget rejected that Iron position. A nearby position passed for every stage with the same anchor; all three resource families passed the sampled gap/exposure checks. Runtime integration must validate the full stage lifecycle, not just Large.

The current 60–100-stud distance rule was previewed on all nine Near/Far layer pairs at 40, 60, 80, 100 and 120 studs. Far material visually blends with the host without a mesh silhouette swap. This was an Edit-mode layer preview, not a running player-controller or mining test. Visual approval and a subsequent Play test remain required before runtime replacement.

## Approved shape and Lunacite pulse

The user approved the V4 shapes, then requested a faint close-range Lunacite pulse. The three saved Lunacite `MineralNear` surfaces now use the existing grayscale roughness texture as an emissive mask, with `OreGlowReady=true` and an idle strength of zero. Their color, normal, roughness maps and geometry remain unchanged. `PrepareImport` reapplies this authoring on future imports; no additional upload is needed.

The existing client `OreRevealPresentation` owns the effect. `GameConfig.ORE_REVEAL.LUNACITE_GLOW` controls the 3.2-second cycle, 0.08–0.30 strength, full proximity by 24 studs and smooth fade to zero at 40 studs. Only an authored Near surface on Lunacite qualifies. The host, Far surface and other resources stay unaffected. Cached scalar emission updates add no mesh, light or bloom objects.

`glow-verification.json` records 120 pure-rule assertions, 21 native Play-client lifecycle assertions, and an actual imported V4 mesh pulsing between approximately 0.080 and 0.300 at 14 studs. The actual mesh turned off at 50 studs and resumed on return; direct destruction restored the controlled surface and left no tracked models. Native JSON/RBXMX verification now checks 984 properties, including emission.

Studio has returned to Edit with `GlowPreview.luau` running a disposable camera-distance preview in the review folder. Invoke `StopLunaciteGlowPreview` there to stop it and restore zero strength. It also stops when the review is removed or Play starts. This helper is not mapped into production; the game uses player distance through its client controller. Full runtime ore-library replacement and the terrain placement integration remain separate work.
