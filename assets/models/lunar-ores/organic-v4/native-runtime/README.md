# Native V4 ore files

These nine `.rbxm` files are exported with Studio's SerializationService from the preserved imported gallery. They are the production mappings. Local part frames and sizes were restored from the normalized source snapshot before export; native mesh state, appearance maps, glow masks and collider references were preserved.

The previous hand-captured property list omitted `MeshPart.MeshSize`, serialized as `InitialSize`. Recreated meshes had zero native size even though their visible `Size`, mesh IDs and transforms matched the source. This caused incorrect rendered scale and mineral placement. The earlier validation did not check this field and therefore missed the visual defect.

`CaptureSnapshot.luau`, `SaveSnapshot.py` and `InspectRuntime.luau` now reject missing, zero or nonfinite native mesh size. The legacy snapshot and generated `.model.json`/`.rbxmx` derivatives also contain the measured `InitialSize`; the production mapping uses these native binaries.

`export-report.json` records the original Studio mesh dimensions. Do not rebuild a MeshPart from Size and MeshId alone. Verify both its native MeshSize and its displayed Size after a fresh Rojo sync and Play session.

The September 28 reconnect exposed an additional sync limitation: the new scenery instances received their native dimensions, but Rojo retained zero MeshSize on the already-existing corrupted ore instances. Those 27 Edit-mode MeshParts were repaired with ApplyMesh from the preserved matching imports, while preserving Size, CFrame and SurfaceAppearance. Save the Studio place after this one-time instance repair; reconnecting alone did not replace the stale native state.

`studio-verification-2026-09-28.json` records the fresh Play result after the Edit repair. All 54 V4 ore nodes had valid native mesh dimensions on server and client; no runtime mesh patch was used. Mining stage replacement and nearby/distant Lunacite presentation were checked. Two existing Center-mode grounding fallbacks still exceed strict-fit contact/tilt thresholds and remain explicitly recorded as placement warnings.
