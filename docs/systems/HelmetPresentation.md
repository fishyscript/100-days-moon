# HelmetPresentation

## Purpose

Groups visor movement, helmet HUD/reticle presentation, and signal-driven post-processing. Visor state follows replicated shield/life attributes; visual interference uses generator exploration signal and local presentation state. [VisorController.luau](../../src/client/Controllers/VisorController.luau), [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau), [HelmetPostProcessingController.luau](../../src/client/Controllers/HelmetPostProcessingController.luau)

## Code

- Clients: [VisorController.luau](../../src/client/Controllers/VisorController.luau), [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau), [HelmetPostProcessingController.luau](../../src/client/Controllers/HelmetPostProcessingController.luau).
- Helpers: [GeneratorLink.luau](../../src/shared/Modules/GeneratorLink.luau) calculates signal/distance; [ResponsiveUIRules.luau](../../src/shared/Modules/ResponsiveUIRules.luau) supplies viewport rules; post-processing delegates rendering to [SurfacePostProcessing.luau](../../src/client/Effects/SurfacePostProcessing.luau).
- Authoritative oxygen/shield state is covered in [Oxygen](Oxygen.md) and [ShieldGenerator](ShieldGenerator.md); character artwork is covered in [PlayerAppearanceSystem](PlayerAppearanceSystem.md).
- Related: [oxygen design](../DESIGN.md#oxygen), [UI implementation reference](../UI_BATCH1_IMPLEMENTATION_2026-09-15.md).

## Remotes and data

No direct remote handler or save. VisorController watches each player's `IsInsideShield` and `IsAlive`, closes outside/dead, and delays opening confirmation inside. Helmet post-processing requires a living first-person character with closed visor, and supports cinematic suspension, diagnostic suppression, and reduced-motion handling. [VisorController.luau](../../src/client/Controllers/VisorController.luau), [HelmetPostProcessingController.luau](../../src/client/Controllers/HelmetPostProcessingController.luau)

The HUD exposes local target/combat/mining feedback methods and aim-position APIs. `GetAimViewportPosition` supplies camera viewport coordinates when its cursor/reticle state permits; `GetAimScreenPosition` is a compatibility alias. Generator signal reads `IsActive`, `ExplorationRadius`, and `ExplorationCenter`. [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau), [HelmetPostProcessingController.luau](../../src/client/Controllers/HelmetPostProcessingController.luau)

## Config

[GameConfig.luau](../../src/shared/Config/GameConfig.luau): `VISOR` rig/audio/tween names and timing, `VISOR.HUD`, `VISOR.POST_PROCESSING`, `HUD.CROSSHAIR_OVERLAY`, `MINING.PRESENTATION`, `MELEE.FEEDBACK`, and `WORLD_LIGHTING` diagnostic attributes/modes. HUD artwork also reads [MoonUIConfig.luau](../../src/shared/Config/MoonUIConfig.luau). [Visor reads](../../src/client/Controllers/VisorController.luau), [HUD reads](../../src/client/Controllers/HelmetVisorHUDController.luau), [effect reads](../../src/client/Controllers/HelmetPostProcessingController.luau)

## Known issues

- The old visor's teal bracket art around the reticle
  (`Reticle / Rangefinder.Frame`) is hidden once the reticle moves behind
  its overlay proxy. Source:
  [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau).

- Once `RunState` is Won or Lost, the permanent reticle is off. The
  end-of-run results cover the screen, and a centered reticle would sit on
  the stats. On desktop the system pointer returns for the results button.
  Sources: [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau),
  [HUD results](HUDController.md#end-of-run-results-2026-10-18).

- (verify) Confirm authored visor joints/poses and required GUI descendants. The visor warns about a missing rig; HelmetVisorHUDController errors on missing or wrongly typed UI instances. [VisorController.luau](../../src/client/Controllers/VisorController.luau), [HelmetVisorHUDController.luau](../../src/client/Controllers/HelmetVisorHUDController.luau)

## Aim marker, item tag and info card (2026-10-19)

Human request: the center "cursor" should be an animated aid for finding the
screen center and aiming at items, not a crosshair, plus a new item name
display and a new item info card.

- **Marker.**
  [HUDAimMarker](../../src/client/UI/HUD/HUDAimMarker.luau) draws on the
  crosshair overlay proxy. That proxy follows the aim point: the screen
  center, or the mouse while the cursor is free.
  - At rest: a small brush dot.
  - Over anything usable: a brush ring (36 px) opens (Back Out), the dot
    tucks in, and the ring breathes on an engine-repeated tween until the
    target is lost: 1.4 s each way, up to 1.06x.
  - The ring was 44 px with a 0.85 s, 1.1x breath. The human asked for a
    smaller ring and a smoother pulse (2026-10-19).
  - Tints: green when ready (mining or melee in reach), red when blocked.
  - Hits and mining strikes ease the marker out to its peak (0.05 s) and
    back (0.22 s, Sine) instead of snapping. Hits and refusals also flash a
    brush mark.
  - A hit mark's ticks are drawn at the ring's size and would cross its band.
    So while a hit mark shows, the ring opens just past the ticks (about 1.43x;
    `MOTION.RING_CLEAR`, 0.06 s Sine Out) and closes as the mark fades (0.3 s
    Quart In). The human asked for this on 2026-10-19 ("make the circular
    reticle grow in proportion with the hit reticle or else the two overlap").
    - The open scale comes from `RETICLE.ART_RADII`: where the white strokes
      sit in each 128 px image, measured from `assets/ui/icons/reticle`. The
      ring band's inside edge is at 0.625 of its half-width; the hit ticks
      reach 0.785 of theirs.
    - The ring sits in a `RingClear` holder with its own UIScale, so this
      composes with the ring's open and breathing scale.
    - Refusal and blocked marks leave the ring alone. Under reduced motion,
      the ring opens and closes instantly with the mark.
  - Reduced motion makes every change instant, with no breathing.

  HelmetVisorHUDController keeps the state logic (hover, mining, combat,
  pulses, docking) and calls the marker. The old glyph, its UIStroke ring
  and the per-frame label mirroring are gone.
- **Item tag.** A dark rounded card above the marker that pops in with the
  item name in Title Case. For keyboard players it adds a key line from
  `InteractionController._getDesktopActionPrompt`, such as "[E] Pick Up
  [C] Info".
  - The key line follows what E does: Pick Up, Eat, Recharge, the upgrade
    action or its requirement, or "[Click] Carry" for plain carryables.
  - The tag docks below or to one side near screen edges.
  - It hides while the info card is open.
- **Info card.** [ItemInfoOverlay](../../src/client/UI/ItemInfoOverlay.luau)
  keeps its API, so InteractionController's wiring is unchanged. It's
  redrawn as a dark card under the marker with:
  - the Title Case name
  - a brush divider
  - the description
  - "[C] Close" or "Tap to Close"

  It pops open and fades closed, clamps inside the screen and flips above
  when there's no room below. Touch players get a "Tap for Info" button
  (44 px tall). Gamepad players see a "[Y] Info" pill. The old teal arms
  and the "FIELD DATA" card are gone, along with their `WORLD_ITEMS.INFO`
  layout keys.
- **Config:**
  - `HUDConfig.RETICLE` (art ids, sizes, tints, motion, tag, prompt copy)
  - `HUDConfig.ITEM_INFO`

  The art comes from [reticles.py](../../tools/ui/reticles.py).
- **Tests:** [run-aim-marker-tests.mjs](../../tools/hud/run-aim-marker-tests.mjs)
  (54 assertions).
- **Studio (Claude, 2026-10-19)** on desktop and iPhone 17 Pro. The pickaxe
  showed the tag ("Pickaxe" / "[E] Pick Up   [C] Info"), the ring and the
  info card; the idle view showed just the dot. On touch, the tag is the
  name alone and the Tap for Info button sits below the marker.
- Ring clearance check (Claude, 2026-10-19): two markers were drawn side by
  side at desktop scale in a live client. At rest the ticks crossed the ring;
  opened to 1.434x, they sat clear inside it.
- (verify) Melee and ranged hit marks and the mining ready tint in a real
  fight and mining session.

## Visor hinge (2026-11-08)

Asked in chat: "When you look at your crew members, their visor is just up a stud
instead of actually rotating up."

- **Cause:** checked in Studio (game place, `StarterCharacter.Head.Helmet`), the
  authored `VisorOpenPose` is a pure slide from `VisorClosedPose`: 0.58 studs up and
  0.48 back in head space, with zero rotation.
  [VisorController](../../src/client/Controllers/VisorController.luau) tweened
  `VisorMotor.C0` straight to it. You can't see your own 3D visor in first person, which
  is why only crewmates showed it.
- **Fix:** the visor now pitches up about the head's X axis by
  `VISOR.OPEN_HINGE_DEGREES` (80).
  - The pivot is solved from the two authored poses, on the visor part's frames
    (`C0 * C1^-1`), so the open end lands exactly on the authored open position even
    with a C1 offset (error 0 in a Studio check).
  - The pivot comes out at head-space (0.01, 0.289, 0.218), behind the face. The
    mid-path arcs over the forehead (y 0.66, z −0.23).
  - A per-player `NumberValue` (0 closed to 1 open) is tweened, and each change re-poses
    C0. It is destroyed when the player leaves.
  - `OPEN_HINGE_DEGREES = 0` restores the old slide. Studio data is unchanged.
- **Studio playtest (2026-11-08):**
  - inside the dome, the live character's visor sat 0.000005 studs from the authored
    open position, rotated 80.0° about the head's X axis;
  - walking out, it closed 80 → 53 → 15 → 0° in about 0.2 s;
  - walking back in, it waited the 0.45 s confirm, then opened 3 → 17 → 56 → 75 → 80°.
  - **(verify)** How it looks from a crewmate's view, and that 80° doesn't clip the
    helmet shell. Screenshots time out on this machine.
