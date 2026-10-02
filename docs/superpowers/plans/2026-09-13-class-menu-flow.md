# Lobby Class Menu Flow Implementation Plan

**Goal:** Make the authored lobby ClassNPC prompt open the class SurfaceGui and reverse the presentation cleanly on close. The user's approved flow is the spec for this pass.

**Architecture:** Repo-owned lobby controller owns the camera, local NPC pivot, controls, prompt state and lifecycle. A separate view module binds the existing authored UI to placeholder class definitions. All tuning and defaults are exposed through GameConfig.LOBBY_CLASSES. The current checkout and its active lobby Rojo connection are retained so existing uncommitted work remains the source of truth; unrelated files are not replaced or committed.

**Constraints:** Target place 92212675925524 only for live QA. No Studio script Source writes. No purchases, saves, rewards, class loadouts, remotes or main-game integration. Preserve authored NPC orientation and all restored camera/control state. Mouse, gamepad exit, touch close and reduced-motion behavior must work. Async completions must be invalidated on close, death, respawn and loss of scene objects.

## 1. Authored setup and regression checks
- [x] Verify ClassNPC.UpperTorso.ClassPrompt, Vector3 ClassPreviewPosition, GameMap.Cams.ClassesCam, ClassDisplayPlane.PointLight and ExpeditionClassesUI in the lobby.
- [x] Establish missing-controller baseline and preserve current GameConfig/lobby mapping before edits.
- [x] Add Play-copy integration tests for move-before-camera ordering, light-after-reveal ordering, normal reverse close, rapid cancellation, class selection, reduced motion and restored original pivots.

## 2. Presentation implementation
- [x] Add src/shared/Config/ClassMenuConfig.luau and expose it through GameConfig.LOBBY_CLASSES.
- [x] Add src/lobby/client/UI/ClassMenuView.luau: reuse row templates/variants; update labels, icons and individual stat clips from defaults; keep purchase action inert.
- [x] Add src/lobby/client/Controllers/ClassMenuController.luau: bind only the authored prompt, resolve streamed objects, pivot NPC locally first, tween camera, play the fabricator's glitch keyframes, then enable light. Close disables light, reverses the reveal, returns camera, restores NPC and releases controls.
- [x] Preserve snapshots and invalidate transitions on cancellation; use centered parallax for touch/reduced motion and an accessible touch exit.

## 3. Verification and delivery
- [x] Format changed scripts, run the lobby Rojo build and check added script types.
- [x] Verify automatic Rojo source readback in the intended lobby.
- [x] Run actual prompt open and native close input; compare server NPC/light state to prove local-only changes.
- [x] Run Play-copy lifecycle tests and touch/reduced-motion checks; remove temporary probes by stopping Play.
- [x] Review the final diff and record exact evidence and any remaining limits. No commit or publish in this task.
