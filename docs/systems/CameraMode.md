# CameraMode

## Purpose

Owns local gameplay camera mode, cursor locking, first-person body/motion presentation, impact feedback, and token-based handoff to external or cinematic cameras. [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau)

## Code

- Client system: [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau); there is no corresponding server camera module.
- UI/helpers imported by the controller: [LunarControls.luau](../../src/client/UI/LunarControls.luau), [VisualSystem.luau](../../src/client/UI/VisualSystem.luau), [ResponsiveUIRules.luau](../../src/shared/Modules/ResponsiveUIRules.luau).
- Camera consumers include [CraftingFlowController.luau](../../src/client/Controllers/CraftingFlowController.luau) and [GeneratorConstructionCameraController.luau](../../src/client/Controllers/GeneratorConstructionCameraController.luau).
- Related: [crafting design](../DESIGN.md#crafting), [HelmetPresentation](HelmetPresentation.md), [RaidCutsceneSystem](RaidCutsceneSystem.md).

## Remotes and data

No packet listener or persistent write. Local APIs acquire/release external-camera tokens; cinematic acquisition rejects an existing cinematic or external owner, saves the camera snapshot, and requires the matching token for updates/release. The controller observes participant/life/sprint/oxygen/input state; reduced HUD motion suppresses camera impacts. Init binds V and middle mouse to its toggle action. [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `CAMERA` including `MOTION`, `NECK_COVER`, `FIRST_PERSON_BODY_CLEARANCE`, `CURSOR_TOGGLE`, and `FIRST_PERSON_FIELD_OF_VIEW`; `MINING.PRESENTATION`, `MELEE.FEEDBACK`, `RANGED_WEAPONS.PRESENTATION`, `RAIDS.PRESENTATION.CUTSCENE`, `FOUNDATION.HUD` colors, and tutorial guidance settings. [Controller reads](../../src/client/Controllers/CameraModeController.luau); responsive thresholds/scales come from `FOUNDATION.TUTORIAL` and `HUD` in [ResponsiveUIRules.luau](../../src/shared/Modules/ResponsiveUIRules.luau).

Additional direct config reads are `OXYGEN.MAX`, `OXYGEN.LOW_WARNING_RATIO`, `HUD.CONTROLS.CURSOR_SIZE`, `CRAFTING.ACTIVE_ATTRIBUTE_NAME`, and `CRAFTING.PRESENTATION_ATTRIBUTE_NAME`. [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau)

## Cinematic cursor (2026-11-05)

`applyCursorState` hides the system cursor while the helmet HUD's custom cursor is registered. During a cinematic that HUD is hidden, so when a cinematic camera (`activeCinematicCamera`) owns the view and the cursor is released (the run intro's Skip), the system cursor now shows. A locked cinematic still hides it. Other external cameras, such as the crafting station's, keep the helmet crosshair as their pointer, so the system cursor stays hidden there; a reviewer caught the double cursor in a first version keyed on any external camera. Checked in `tools/hud/hints-legacy-tests.luau`; the old code fails that check. The human reported "they can't see their cursor during the cutscene" (chat, 2026-11-05). Source: [CameraModeController](../../src/client/Controllers/CameraModeController.luau).

## Known issues

- First person hides the torso, legs, feet and anything welded under them
  (suit models, backpack) at every pitch, from
  `FIRST_PERSON_BODY_CLEARANCE.HIDDEN_BODY_PART_NAMES`. Arms and tools stay
  visible. There's no pitch gate, because the animated body only enters view
  about 9 degrees down and a gate would make its shadow pop. Sources:
  [controller](../../src/client/Controllers/CameraModeController.luau),
  [offline tests](../../tools/bug-reports/camera-tests.luau). Native visual QA
  is still needed (verify). Only BaseParts are hidden, and classification
  relies on suits being welded under `UpperTorso`, so check that no Decal on a
  suit part or suit Model directly under the character stays in view (verify).

- Camera yaw now turns about world up, and pitch and roll stay camera-local.
  `ControlModule` and `AutoRotate` read the decorated camera, and a
  camera-local yaw turned 3.25 degrees of lead into about 15 degrees of
  heading at -80 degrees pitch. Source:
  [controller](../../src/client/Controllers/CameraModeController.luau).

- Settings step 9: `PlayerSettingsClient.Get("CameraShake") == false` blocks
  the shared impact gate and its Changed event clears an active impact.
  Reduced motion keeps its existing gate/cleanup; walking bob, landing,
  breathing and cinematic ownership are unchanged. Sources:
  [controller](../../src/client/Controllers/CameraModeController.luau),
  [offline impact tests](../../tools/hud/settings-camera-tests.mjs),
  [HUD settings](HUDController.md#settings-applied-step-9).

- End-of-run results hold their own cursor claim
  (`SetResultsOpen`) next to `SetHudPanelOpen`. Either claim frees the
  cursor; HUDPanels closing a panel can't re-lock it under the results.
  Sources: [controller](../../src/client/Controllers/CameraModeController.luau),
  [HUD results](HUDController.md#end-of-run-results-2026-10-18).

- (verify) Check camera restoration across crafting, generator construction, raid cinematics, and spectating on touch and mouse. Token ownership is implemented, but cross-flow visual acceptance requires running those consumers. [CameraModeController.luau](../../src/client/Controllers/CameraModeController.luau)

## The Lava Tube's spectator camera (2026-11-20)

- Living players are always in first person (`applyCameraMode` sets `LockFirstPerson` unless
  spectating), so only a spectator's third-person camera can pass through a walk-in site's roof.
- `LavaTubeCameraController` keeps that camera in front of the Lava Tube's `Collision` parts while its
  subject is inside. See [LavaTubeSystem](LavaTubeSystem.md#how-it-works). Not checked in Studio
  (needs two clients).

## Dev panel camera owners (2026-11-22)

From the [dev-panel spec](../specs/dev-panel.md) ([DevPanel](DevPanel.md)).
- **Yieldable owners.** `AcquireYieldableCinematicCamera(owner, onPreempted)` (the dev free camera)
  and `AcquireYieldableExternalCamera(owner, onPreempted)` (the dev third-person view) take a token
  like any owner, but `AcquireCinematicCamera` and `AcquireExternalCamera` from any other owner first
  release it (the cinematic one restores its snapshot) and then run `onPreempted` deferred. So a
  cutscene or the fabricator never waits on a dev camera. `IsCameraFree()` is true when no owner holds
  the camera; the free camera polls it to come back after a cutscene.
- **Dev cursor claim.** `SetDevPanelOpen(open)` frees the first-person cursor while the dev panel is
  open, as a third claim beside HUD panels and results.
- Checked in Studio: the free camera 49 studs up gave way to raid 2's landing cinematic (camera at 10
  studs during it) and came back at 49 studs; with the panel open the cursor was `Default`.
