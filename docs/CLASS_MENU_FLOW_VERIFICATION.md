# Lobby class menu flow — September 13, 2026

Implemented in the lobby source and synced through the existing Rojo connection to place **92212675925524**. Verified in Studio Play; not published.

## Responsibilities

- `src/lobby/client/Controllers/ClassMenuController.luau`: prompt binding, local NPC pivot, camera/parallax, movement capture, light, cancellation and restoration.
- `src/lobby/client/UI/ClassMenuReveal.luau`: the existing fabricator glitch keyframes and panel staggering, reverse collapse, reduced motion and cancellation.
- `src/lobby/client/UI/ClassMenuView.luau`: class rows, selected/unselected variants, detail fields and independent native stat fill clips.
- `src/shared/Config/ClassMenuConfig.luau`, exposed as `GameConfig.LOBBY_CLASSES`: scene names, timing, camera tuning, class order and placeholder definitions.
- `src/lobby/client/Tests/ClassMenuFlowTests.luau`: callable Play-only lifecycle checks; not automatically run by the bootstrap.

## Behavior

Opening pivots the entire NPC locally to `ClassPreviewPosition`, preserving its original rotation, before the camera tween starts. After the camera arrives, the SurfaceGui reveals; the light enables after the reveal finishes. Closing disables the light, collapses and hides the GUI, returns the camera, then restores the original NPC pivot and captured controls.

The authored `ClassesCam` transform is used in landscape. Portrait centers the camera horizontally on the panel and adds configured distance/padding to keep the SurfaceGui visible. Touch and reduced motion keep parallax centered. Touch has a separate 112-by-48 close button; keyboard Q and gamepad B are bound as exits. Movement controls and the lobby HUD are restored after closing.

New entries in `ORDER` and `DEFINITIONS` reuse the authored row template. Each definition supplies its text, icon, cost, starting-item preview and stat values. The six initial classes use temporary 5/10 stats, a placeholder 500 cost, and preview balance 0. The action is disabled and reads `PREVIEW ONLY`; no purchases, ownership, saves, loadouts, abilities, remotes or expedition integration were added.

## Verification

- Lobby Rojo build and StyLua checks passed.
- Roblox-aware Luau analysis reported no diagnostics in the five new class-menu scripts. The full dependency graph still reports existing errors, including `DecorCatalog.luau`; this is not a clean whole-project typecheck.
- The callable flow checks passed all **25 assertions**, including duplicate opens, move-before-return ordering, delayed light, selection, normal close, immediate cancellation, reduced motion and restored root geometry.
- Additional Play check closed during `Opening` and verified no delayed reveal/light reactivation.
- Actual prompt activation, native Medic row selection, native SurfaceGui close, touch close and keyboard Q exit passed. Gamepad B is bound but was not device-tested.
- Server readbacks while the menu was open retained the original NPC pivot and disabled light, confirming the presentation changes were local.
- iPhone 17 Pro emulation was visually checked in landscape and portrait. The complete panel fits in both; the dense reference layout is naturally smaller in portrait. Touch movement controls are hidden while open.
- A temporary ten-class configuration produced a **636 px viewport / 1068 px canvas** with every row still **96 px** tall. Stat fills rendered 0, 1 and 0.75 correctly and clamped values beyond the configured range.
- Death during an actual prompt-open menu restored the NPC and cleared the UI, light, prompts and touch exit state. The prompt opened again after respawn.
- Play was stopped. Edit-mode NPC pivot remained `174.959381, 10.1199493, -123.201309` with original rotation, GUI disabled and light disabled. The original `hd_1080` landscape/FitToWindow simulator preset was restored. Temporary Play probes were discarded.
- Baseline comparison of existing files found exactly the `ClassMenuConfig` require and `LOBBY_CLASSES` entry added to `GameConfig`; `lobby.project.json` was unchanged. No existing Studio script Source was written through MCP.

The authored NPC already logs `msg is not a valid member of Script Workspace.ClassNPC.Animate` at line 514 and fails to load animation `891633237`. These are outside this presentation change and remain unresolved; no class-menu runtime errors were observed.

## Manual check

Play the lobby, approach and face the ClassNPC, activate its prompt, select several classes, and close with the X or Q. Reopen, close during the reveal, and try touch emulation. Edit `GameConfig.LOBBY_CLASSES` through its config module when the class values are decided. Purchasing and main-game class behavior are the next separate implementation step.
