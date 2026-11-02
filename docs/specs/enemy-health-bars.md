# Enemy health bars

Status: draft for approval (Claude, 2026-11-02). Nothing is built.

## Goal

Show a simple health bar above aliens, so players can see how hurt an enemy
is and which one to finish off. This comes from a player suggestion on the
Discord, "Add just a simple healthbar on top of the aliens or any other mob"
(2026-10-22). The developer approved it in that thread on 2026-10-25
(screenshot shared in chat, 2026-11-02).

"Any other mob" means every enemy: all three alien types (`SwordAlien`,
`RifleAlien`, `BruteAlien`), whether they come from a raid, a POI or the
opening. Those are the only enemy types in `GameConfig.ENEMIES.TYPES`
([GameConfig](../../src/shared/Config/GameConfig.luau)).

## What exists today

- **No enemy health is shown anywhere.** The old `EnemyTargetPanel` was
  deleted with the old HUD, and its replacement was never built
  ([EnemyHUDController](../../src/client/Controllers/EnemyHUDController.luau)
  header; [new-game-hud spec](new-game-hud.md), `ENEMY_TARGET` row).
  `EnemyHUDController` still tracks which enemy you're aiming at, have just hit
  or are being targeted by, but nothing reads it.
- **Roblox's own bars are off.** `EnemyFactory` sets `HealthDisplayType =
  AlwaysOff` and both display distances to 0
  ([EnemyFactory:331-334](../../src/server/Modules/EnemyFactory.luau)).
- **Health already reaches clients.** Each enemy's `Humanoid` replicates
  `Health` and `MaxHealth`, and the model carries the `Enemy` tag while alive.
  The tag moves to `EnemyCorpse` on death, and the model gets `EnemyDead`
  ([EnemySystem note](../systems/EnemySystem.md#remotes-and-data)). The server
  builds each Humanoid from a cloned template and owns the parts
  ([EnemyFactory:290-316](../../src/server/Modules/EnemyFactory.luau)).
  Nothing heals an enemy after spawn. The opening raid can cap health lower
  ([OpeningRaidRules:8-10](../../src/shared/Modules/OpeningRaidRules.luau)), so
  the bar uses `Humanoid.MaxHealth`, not the config value.
- **Death order:** all of the death changes come from one server frame, but a
  client sees health reach 0 before `EnemyDead` and the tag swap
  ([EnemySystem:2355-2360, 2540-2542](../../src/server/Systems/EnemySystem.luau)).
  `EnemyDead` starts as `false`, not nil
  ([EnemyFactory:339](../../src/server/Modules/EnemyFactory.luau)). Opening fuel
  corpses get the tag and die in the same frame
  ([EnemySystem:2563-2576](../../src/server/Systems/EnemySystem.luau)).
- **Streaming is on** in the game place (`Workspace.StreamingEnabled` read in
  Studio, 2026-11-02). Enemies set no `ModelStreamingMode`, so a client can see
  the tagged model before its `HumanoidRootPart` arrives, and parts can stream
  out and back in.
- **Cinematics:** `CinematicVisibilityLease` disables every BillboardGui and
  ScreenGui in PlayerGui during a cinematic, then puts back the `Enabled` value
  it saved
  ([CinematicVisibilityLease:43-66, 196-205](../../src/client/Modules/CinematicVisibilityLease.luau)).
- **At most 16 enemies are alive at once** (`ENEMIES.GLOBAL_LIVING_CAP`), so
  there are never more than 16 bars.
- **A precedent:** the generator's world panel is a code-built SurfaceGui in
  the HUD's style, with a track, a clip and a fill
  ([GeneratorStatusPanel](../../src/client/UI/GeneratorStatusPanel.luau),
  mounted by [SurvivalHUDController:120-130](../../src/client/Controllers/SurvivalHUDController.luau),
  style in `GameConfig.HUD.GENERATOR_BILLBOARD.STYLE`; restyle in
  [ShieldGenerator](../systems/ShieldGenerator.md#status-panel-restyle-2026-10-19)).
  No enemy has a BillboardGui today.

## What players see

- A thin bar floats a little above each enemy's head. The fill shrinks when
  the enemy takes damage, with a short tween. A pale "chip" segment shows the
  health just lost, then catches up after a moment.
- The bar keeps the same size on screen at any distance, so it stays readable
  on a phone. It fades out as you walk past the maximum distance and fades back
  in when you return.
- Walls hide it (`AlwaysOnTop = false`), so it can't be used to spot enemies
  through terrain.
- It disappears the moment the enemy dies, before the ragdoll. Corpses never
  have a bar.
- **Decision 1** is when a bar shows. The recommendation is **in combat
  only**: a bar shows on an enemy that is damaged, or targeting you, or that
  you're aiming at with a melee weapon. The rifle doesn't track aim, so a
  rifle target gets its bar when you hit it
  ([MeleeController:597](../../src/client/Controllers/MeleeController.luau),
  [RangedWeaponController:400](../../src/client/Controllers/RangedWeaponController.luau)). It hides again a few seconds after none of those apply,
  unless the enemy is still damaged. Idle POI aliens at full health stay
  clean. The alternative is to always show bars on every enemy in range.

## Server and client split

**Server: no change.** Health, max health, the `Enemy` tag, `EnemyDead` and
`TargetUserId` already replicate. There's no new remote and nothing to
validate. The bar only displays state the server already decided, so a
client that edits its own bars changes nothing but its own screen.

**Client: a new `EnemyHealthBarController`**
(`src/client/Controllers/EnemyHealthBarController.luau`):

- **Binding:** it binds to every model with the `Enemy` tag, through
  `CollectionService`'s added and removed signals. It skips a model whose
  `EnemyDead == true` or whose health is 0 or less, which covers opening fuel
  corpses. Each enemy gets one `BillboardGui` under a controller-owned folder
  in `PlayerGui`, never inside the replicated model. The bar is adorned to the
  `HumanoidRootPart`, so it doesn't follow a flailing head.
- **Respawns:** the bars' container sets `ResetOnSpawn = false`, as
  [SurvivalHUDController:130](../../src/client/Controllers/SurvivalHUDController.luau)
  does. Players respawn through `LoadCharacterAsync`
  ([PlayerLifeSystem:191, 303](../../src/server/Systems/PlayerLifeSystem.luau)),
  and the default would destroy every bar while its record lived on.
- **Streaming:** if the root part hasn't arrived yet, the record waits on the
  model's `ChildAdded` and adorns when it does. If the root part streams out
  and a new one streams back in, the bar re-adorns to the new instance. The
  bar stays hidden while it has no root part. The other way to handle this is
  to make enemy models `Atomic`, a server change, which is left out of this
  spec.
- **Height:** this is measured from the top of the `Head` above the root,
  plus `HEIGHT_MARGIN_STUDS`, so a raised weapon or the Brute's club can't
  push the bar up ([EnemyFactory:253](../../src/server/Modules/EnemyFactory.luau)
  welds weapons into the model). It's re-measured each time the bar adorns.
  If there's no Head, it falls back to the bounding box with tools left out.
- **Health updates:** these come from `Humanoid.HealthChanged` and
  `MaxHealth` changes, not a frame loop. The ratio is clamped to 0–1, and NaN,
  infinite or zero max health shows nothing. Health at 0 or below hides the bar
  at once, before `EnemyDead` or the tag swap arrives.
- **Never touching `Enabled`:** `CinematicVisibilityLease` owns
  `BillboardGui.Enabled` during cinematics and restores the value it saved.
  The controller leaves `Enabled` alone and shows or hides an inner
  CanvasGroup through `GroupTransparency` instead, so the two never fight.
- **Visibility:** a timer re-checks the rule every `VISIBILITY_POLL_SECONDS`
  (0.2 s). This is not a RunService callback. It checks at most 16 enemies and
  allocates nothing per pass. The same pass fades a bar out when its enemy is
  more than `MAX_DISTANCE_STUDS` away and back in when it returns.
  `BillboardGui.MaxDistance` is set a little beyond that, as a backstop.
- **Cleanup:** it unbinds and destroys the bar on tag removal, `EnemyDead ==
  true`, `Humanoid.Died`, or the model leaving the workspace. All connections
  live in a per-enemy record and are cleared on unbind.
- **Hiding with the HUD:** bars hide whenever the HUD hides. `HUDController`
  gets a read-only `IsVisible()` that returns its existing `wholeVisible`, and
  the bars listen to its existing `Changed` signal
  ([HUDController:29, 516-548](../../src/client/Controllers/HUDController.luau)).
  Copying its attributes would miss cases: the HUD also hides when the run
  ends and when results show, and it stays on while a crafted item is
  collected. While spectating the bars follow the HUD too.
- **Aim target:** `EnemyHUDController` gets one read-only getter that returns
  the melee aim target and the enemy last hit, so the bars don't copy its
  selection logic. Its existing behaviour doesn't change.

**Shared: `EnemyHealthBarRules`**
(`src/shared/Modules/EnemyHealthBarRules.luau`) holds the pure parts, so they
can be tested offline:

- the clamped health ratio, including bad input
- the visibility decision (in combat, damaged, recently relevant, in range,
  dead, HUD hidden, no root part)
- the height offset from the Head top

## Look

Agents don't design art; the UI artist does (`AGENTS.md`, UI). **Decision 2**
is what the bar looks like. The recommendation is to reuse what the artist
already made instead of inventing a style:

- the dark plate colour and transparency from `GENERATOR_BILLBOARD.STYLE`,
  with a small corner of its own. The panel's 18-pixel corner would turn a
  7-pixel bar into a pill.
- the fill colour of the HUD's own health bar, copied once into config as
  `FILL_COLOR` from the artist's `HUD.Main.Bars.HealthH.Fill` in Studio. It's
  copied rather than read live, because HUDVitals tints that fill for its
  low-health pulse and damage flash
  ([HUDVitals:133-142, 196-198](../../src/client/UI/HUD/HUDVitals.luau)).
- a white chip segment at partial transparency

The alternative is to ask the artist for an enemy bar design first and wire
it in when it arrives.

**Decision 3** is whether the bar has a label. The recommendation is **no
label**, which matches the suggestion's "simple healthbar". The option is the
type's name above the bar, for example `BRUTE ALIEN`, from the type's
`displayName`.

Motion follows the UI rules: the fill tween is about 0.15 s, the chip catches
up after about 0.4 s, and the show and hide fades are about 0.2 s. With
reduced HUD motion, the fill snaps and the bars appear without fading.

## Phone

- The bar is a fixed pixel size, so a far alien's bar isn't a sliver. On
  phones it's scaled by `ResponsiveUIRules.GetPhoneHudScale` (1.3 when the
  screen's short side is 500 px or less), the same scale the hotbar and vitals
  use ([ResponsiveUIRules:80-94](../../src/shared/Modules/ResponsiveUIRules.luau)).
  The scale is applied again when the viewport changes.
- Bars aren't buttons and don't block touches (`Active = false`).
- Phone acceptance needs a screenshot at a phone size in a raid with several
  aliens, to check that the bars don't stack into clutter (see below).

## Data saved

None.

## Config keys

All of these go in `GameConfig.ENEMIES.HEALTH_BAR`
([GameConfig](../../src/shared/Config/GameConfig.luau)):

| Key | Starting value | What it does |
|-----|----------------|--------------|
| `SHOW_RULE` | `"Combat"` | `"Combat"` or `"Always"` (decision 1) |
| `MAX_DISTANCE_STUDS` | 60 | Fade-out distance |
| `MAX_DISTANCE_BACKSTOP_STUDS` | 70 | `BillboardGui.MaxDistance` |
| `SIZE_PIXELS` | 64 × 7 | Bar size before the phone scale |
| `HEIGHT_MARGIN_STUDS` | 0.75 | Gap above the model's top |
| `COMBAT_LINGER_SECONDS` | 4 | How long a bar stays after the enemy stops being relevant |
| `VISIBILITY_POLL_SECONDS` | 0.2 | How often the visibility rule runs |
| `FILL_TWEEN_SECONDS` | 0.15 | Fill shrink |
| `CHIP_DELAY_SECONDS` | 0.4 | When the chip starts catching up |
| `CHIP_TWEEN_SECONDS` | 0.25 | Chip catch-up |
| `FADE_SECONDS` | 0.2 | Show and hide fade |
| `EASING_STYLE` | `Quad` | Easing for the fill, chip and fades |
| `FILL_COLOR` | artist's HUD health fill | Copied once from Studio (decision 2) |
| `CORNER_PIXELS` | 2 | Plate and fill corners |
| `CHIP_COLOR`, `CHIP_TRANSPARENCY` | white, 0.35 | Chip look (decision 2) |
| `SHOW_LABEL` | false | Decision 3 |

The plate colour and transparency are read from `GENERATOR_BILLBOARD.STYLE`,
so they stay matched to the artist's panel.

## Tests

- `src/server/Tests/EnemyHealthBarRulesTests.luau` covers:
  - the ratio for 0, full, over-full, NaN, infinite and zero max health
  - the visibility rule for each input
  - the height offset

  [run-rules-tests.mjs](../../tools/expedition-integration/run-rules-tests.mjs)
  loads every module in `src/server/Tests` (lines 10-13), but its default run
  list is hard-coded (line 190), so the new test is added to that list.
- An offline controller test in `tools/hud/` with engine doubles covers:
  - bind and unbind on the tag signals
  - skipping models that are already dead, including `EnemyDead == false`
    being treated as alive
  - health reaching 0 hiding the bar before the tag swap
  - death and tag removal destroying the bar
  - a missing root part, then one arriving, then a replacement arriving
  - `Enabled` never being written
  - bars surviving a respawn
  - no leaked connections after unbind
  - `HUDController.IsVisible()` turning false hiding all bars
  - reduced motion snapping

## Studio testing

Use [StudioDebugHook](../systems/StudioDebugHook.md):

1. Set `StudioFastMode=true` before Play.
2. Run `SkipOpening`, then `StartRaid` (or `JumpToDay:95` for all three
   types).
3. Hit enemies with melee and the rifle.

## Playtest acceptance

1. In a raid, a bar appears on an alien when it targets you, when you aim at
   it with a melee weapon, and when you hit it with either weapon. Under the
   combat rule, an untouched POI alien that isn't targeting you shows no bar.
2. Hitting an alien shrinks the fill to the right share of its max health,
   checked against `Humanoid.Health` in the console. The chip follows.
3. A Brute's bar sits above its head, not inside it, and so do the smaller
   aliens'. This holds while walking, attacking and jumping.
4. Killing an alien removes its bar at once. The corpse has none, including
   while it's carried or stored and restored.
5. Bars don't show through walls or terrain. They fade out past 60 studs and
   fade back in on return.
6. Bars hide during the raid landing cinematic, the run intro, crafting, the
   results and the recap, and come back after. Nothing is left disabled once
   a cinematic ends.
7. **Streaming:** walk far enough from a group of aliens that they stream out,
   then come back. Their bars return in the right place.
8. **Respawn:** die and respawn mid-raid. Bars still appear and update.
9. **Phone (about 852×393, touch):** with 6 or more aliens on screen, the bars
   are readable and don't stack into a mess. They don't block touch controls,
   and nothing overlaps the HUD.
10. **Tablet and desktop:** same checks with screenshots.
11. No new console errors or warnings. Frame time during a full raid shows no
    visible change.
12. **Two players:** each sees bars, and one player's aim doesn't show bars on
    the other's screen beyond what the rule allows for them.

## Out of scope

- Player name or health tags over teammates.
- Damage numbers.
- Changing how the server deals damage.
- Making enemy models `Atomic` for streaming. The client handles streaming
  instead (see Streaming above).

## Review

A separate Claude reviewer checked an earlier draft against the code on
2026-11-02. It confirmed that health replicates, enemies never heal, dead
enemies never get bars and the run intro holds `CINEMATIC_ACTIVE`. Its 12
findings are folded in above: the HUD hide source, `Enabled` and the
cinematic lease, `ResetOnSpawn`, streaming, weapon height, the fill colour,
the SurfaceGui precedent, the distance fade, melee-only aim, death order,
health scaling, and the test run list with easing config.

## Build order

1. Rules module, its tests and config.
2. Controller with the approved look, then offline controller tests.
3. Playtest at phone, tablet and desktop, then fix what it finds.
4. Separate review, the `docs/systems/EnemySystem.md` note, the session log
   and a commit.
