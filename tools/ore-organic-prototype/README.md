# Organic ore prototype tools

Approved direction: a compact, asymmetric chipped boulder with embedded mineral pockets, a closed buried root, and ground contact checked around the footprint.

These tools are not in a Rojo project and do not change production ore placement. The nine art templates are in `assets/models/lunar-ores/organic-v4/`. Import approval and native mesh/texture review precede any replacement of the 45-template runtime library.

- `OreGrounding.luau`: pure deterministic surface-fit prototype. Its caller supplies the Terrain sampler, yaw-only anchor, authored contact ring, host height and all limits. It fits a capped tilt, resamples the tilted footprint, then lowers the root enough to close sampled gaps. Missing surfaces, excessive slopes, excessive burial and inadequate visible-height budget return an explicit unsupported result. It performs no placement search or mutations.
- `OreGroundingTests.luau`: native Luau regression tests for the old single-point contact gap, plane/yaw/translation/determinism, missing ground, steep steps, sink limits and uphill burial. `Run(solver)` runs the current suite. The two named regression methods retain the old-failure witnesses.
- `PrepareImport.luau`: preflights the nine imported HOST/MINERAL/COLLIDER sets and collider dimensions, then clones them into an unparented review folder. It records incomplete raw-import bindings and reapplies the corresponding saved native bedrock/mineral PBR maps. It does not replace runtime templates, remove the import, tag nodes for gameplay, or write script source. The caller must lay out the returned models before parenting their folder to Workspace.
- `ReviewConfig.luau`: review-only tilt, burial and exposure limits. Production promotion must place any adopted settings in the game's configuration and verify mining-stage continuity.
- `NativeTerrainCheck.luau`: isolated native Terrain fixtures and footprint measurements, with cleanup. Used by the agent's Studio command bridge; not an autoloaded game script.

The contact guarantee applies to the supplied samples, not every point between them. The height budget is a conservative scalar based on the deepest sampled burial; it is not proof that every mineral face is visible. Native visual inspection remains required on flat, sloped and uneven ground, followed by the current 60–100-stud mineral reveal and mining-stage tests before runtime promotion.

No scripts are to be pasted into live game containers. Source stays in this repository; the Studio bridge is used only to execute disposable QA, inspect instances and prepare non-script review models.
