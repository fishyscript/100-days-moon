# Enemy health bars

Status: approved by the human on 2026-11-02 with three decisions (chat). Bars
show **always, within a set distance**, they **reuse the current art style**,
and they **include the enemy's name** above the bar. The sections below are
updated to match, and the combat-only rule is dropped.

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
- **Decision 1 (approved): always within range.** Every living enemy within
  `MAX_DISTANCE_STUDS` of the camera shows its bar, hurt or not and in combat
  or not. The combat-only option, which the human turned down, would have
  needed aim tracking, and the rifle doesn't track aim
  ([MeleeController:597](../../src/client/Controllers/MeleeController.luau),
  [RangedWeaponController:400](../../src/client/Controllers/RangedWeaponController.luau)).
  `EnemyHUDController` is unchanged.
- The enemy's name sits above the bar (decision 3).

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
  corpses. Each enemy gets one `BillboardGui` directly in `PlayerGui`, never
  inside the replicated model. The bar is adorned to the
  `HumanoidRootPart`, so it doesn't follow a flailing head.
- **Respawns:** each bar sets `ResetOnSpawn = false`, as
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
  If there's no Head, it uses `FALLBACK_HEIGHT_STUDS`.
- **Health updates:** these come from `Humanoid.HealthChanged` and
  `MaxHealth` changes, not a frame loop. The ratio is clamped to 0–1, and NaN,
  infinite or zero max health shows nothing. Health at 0 or below hides the bar
  at once, before `EnemyDead` or the tag swap arrives.
- **Never touching `Enabled`:** `CinematicVisibilityLease` owns
  `BillboardGui.Enabled` during cinematics and restores the value it saved.
  The controller leaves `Enabled` alone. It fades the bar's own elements
  through one opacity value instead, so the two never fight. A CanvasGroup
  isn't used, because it renders to a texture and can blur small text on
  phones.
- **Visibility:** a timer re-checks the rule every `VISIBILITY_POLL_SECONDS`
  (0.2 s). This is not a RunService callback. It checks at most 16 enemies and
  allocates nothing per pass. The same pass fades a bar out when its enemy is
  more than `MAX_DISTANCE_STUDS` away and back in when it returns.
  `BillboardGui.MaxDistance` is set a little beyond that, as a backstop.
- **Cleanup:** it unbinds and destroys the bar on tag removal, which also
  fires when a tagged model leaves the DataModel. `EnemyDead == true` and
  `Humanoid.Died` hide the bar at once. Living enemies are never moved out of
  Workspace while tagged, because only corpses move, after the tag swap
  ([EnemySystem:2278, 2359-2370](../../src/server/Systems/EnemySystem.luau)).
  All connections live in a per-enemy record and are cleared on unbind.
- **Hiding with the HUD:** bars hide whenever the HUD hides. `HUDController`
  gets a read-only `IsVisible()` that returns its existing `wholeVisible`, and
  the bars listen to its existing `Changed` signal
  ([HUDController:29, 516-548](../../src/client/Controllers/HUDController.luau)).
  Copying its attributes would miss cases: the HUD also hides when the run
  ends and when results show, and it stays on while a crafted item is
  collected. While spectating the bars follow the HUD too.
- **Name:** the label reads the `EnemyDisplayName` attribute the factory
  already sets, for example `BRUTE ALIEN`. If the attribute is missing, it
  falls back to the type's `displayName`
  ([EnemyFactory:336-343](../../src/server/Modules/EnemyFactory.luau)).

**Shared: `EnemyHealthBarRules`**
(`src/shared/Modules/EnemyHealthBarRules.luau`) holds the pure parts, so they
can be tested offline:

- the clamped health ratio, including bad input
- the visibility decision (in range with hysteresis, alive, HUD visible, root
  part present)
- each element's transparency at a given opacity
- the height offset from the Head top

## Ore bars (2026-11-05)

Release list item 10. The human said: "First do the alien health bars then use them on
the ores too" (chat, 2026-11-05). For when they show, the human picked "While aimed or
being mined (Recommended)": the ore under the crosshair with a pickaxe, plus any ore hit
in the last 3 s. Same size and style as the aliens, labelled with the ore name and the
current layer's health.
- **Shared bar:** [WorldHealthBar](../../src/client/UI/WorldHealthBar.luau) holds the
  BillboardGui, fade, fill and chip that used to live in the enemy controller. Both
  controllers own their own visibility rules.
- **Controller:** [OreHealthBarController](../../src/client/Controllers/OreHealthBarController.luau).
  Client only; no remotes, no server change, nothing saved. It reads `Health`,
  `MaxHealth`, `OreType`, `NodeId` and `Stage` on `OreNode` models.
- **Visibility:** aimed (from `MiningPresentationController`) or hit in the last
  `RECENT_HIT_SECONDS`, standing (health above 0, not `Depleted`), within 60 studs with
  the same hysteresis as the aliens, and the HUD visible. `Enabled` is never written.
- **Layers:** a new model under a known `NodeId` is that node's next layer. It counts as
  a hit and, when the old bar was up, shows at once at full health. Outcrops break in
  place instead; a `Stage` change counts as a hit and re-measures the height.
- **Height:** the highest drawn part plus `HEIGHT_MARGIN_STUDS`. The first Studio run
  measured the bounding box, which includes the invisible collider; that put the bar
  2.3 studs too high on a coal node, behind the DAY counter.
- **Config:** `MiningConfig.ORE_HEALTH_BAR`, including its own 70-stud engine cull
  (`WorldHealthBar.new` now takes the caller's backstop).
- **Checks:**
  - `tools/hud/run-ore-health-bar-tests.mjs` passes (87), and 18 mutants are caught.
  - `tools/vfx/run-mining-target-tests.mjs` passes (12) on the real target hook.
  - The enemy runner still passes (59) after the extraction.
  - Studio Play: the coal bar sat just above the rock, read `COAL`, stayed up while aimed
    with no hits, and followed a real pickaxe swing; a Buried Supplies outcrop read
    `BURIED SUPPLIES` at 25/60.
- **(verify):** phone and tablet sizes, and a real pickaxe swing on a phone.

## Look

**Size update (2026-11-05):** release list item 11. The human said the bars "are too
small and hard to see since the aliens are moving pretty quick" (chat). In a Studio
raid, the 64x7 bar under a 100x12 name read as a sliver at about 33 studs. The human
compared that with a live 2x preview and picked 2x.
- `BAR_SIZE_PIXELS` is now 128x14 and `LABEL_SIZE_PIXELS` 200x24.
- The padding, corners and label gap doubled with them.
- The phone scale, occlusion (not on top of walls) and 60-stud range are unchanged.

Agents don't design art; the UI artist does (`AGENTS.md`, UI). **Decision 2
(approved): reuse the current art style.** Everything comes from the artist's
generator panel style, `GameConfig.HUD.GENERATOR_BILLBOARD.STYLE`, read by
reference so it stays matched:

- the plate uses its `BACKING_COLOR` and `BACKING_TRANSPARENCY`, with a small
  corner of its own. The panel's 18-pixel corner would turn a 7-pixel bar into
  a pill.
- the track uses its `White` at `TRACK_TRANSPARENCY`.
- the fill uses its `Red`, the palette's danger colour. The HUD's own health
  fill is authored white (`HUD.Main.Bars.HealthH.Fill` in Studio, read
  2026-11-02), so white would read as a player's health, and HUDVitals tints
  that fill at runtime anyway
  ([HUDVitals:133-142](../../src/client/UI/HUD/HUDVitals.luau)).
- the chip is white at partial transparency.
- the name uses its `FONT` at `HEAVY_WEIGHT` in `TEXT_COLOR`, with a dark
  text stroke so it reads against the sky and terrain.

**Decision 3 (approved): include the name** above the bar, for example
`BRUTE ALIEN`.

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
| `ENABLED` | true | Turns the bars off without removing code |
| `MAX_DISTANCE_STUDS` | 60 | Fade-out distance from the camera |
| `DISTANCE_HYSTERESIS_STUDS` | 4 | A hidden bar returns this much closer, so it doesn't flicker at the edge |
| `MAX_DISTANCE_BACKSTOP_STUDS` | 70 | `BillboardGui.MaxDistance` |
| `BAR_SIZE_PIXELS` | 64 × 7 | Bar size before the phone scale |
| `PLATE_PADDING_PIXELS` | 1.5 | Plate edge around the track |
| `LABEL_SIZE_PIXELS` | 100 × 12 | Name area above the bar |
| `LABEL_GAP_PIXELS` | 2 | Space between name and bar |
| `LABEL_TRANSPARENCY` | 0 | Name text when fully shown |
| `LABEL_STROKE_TRANSPARENCY` | 0.4 | Name outline |
| `HEIGHT_MARGIN_STUDS` | 0.75 | Gap above the head |
| `FALLBACK_HEIGHT_STUDS` | 3 | Used when an enemy has no Head |
| `VISIBILITY_POLL_SECONDS` | 0.2 | How often the visibility rule runs |
| `FILL_TWEEN_SECONDS` | 0.15 | Fill shrink |
| `CHIP_DELAY_SECONDS` | 0.4 | When the chip starts catching up |
| `CHIP_TWEEN_SECONDS` | 0.25 | Chip catch-up |
| `FADE_SECONDS` | 0.2 | Show and hide fade |
| `EASING_STYLE` | `Quad` | Easing for the fill, chip and fades |
| `CORNER_PIXELS` | 2 | Plate and fill corners |
| `CHIP_COLOR`, `CHIP_TRANSPARENCY` | white, 0.35 | Chip look |
| `SHOW_LABEL` | true | Decision 3 |

The plate, track, fill and font are read from `GENERATOR_BILLBOARD.STYLE`, so
they stay matched to the artist's panel.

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

1. Every living alien within 60 studs shows its name and a bar, including an
   untouched POI alien at full health.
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
12. **Two players:** each sees bars for the enemies near their own camera.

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

## Studio results (2026-11-02)

Claude ran this in the dev place on seed 104729, solo, with `StudioFastMode`.
Studio's viewport was 1×1 the whole time, which looks like a locked or
minimized screen. Client tweens don't run in that state, so the opening skip's
construction camera never finished, `GeneratorConstructionCameraActive` stayed
on, and the HUD and bars stayed hidden, as designed. Two raids also killed the
idle player and ended the run. So the visual checks are still open, and the
logic was checked with stand-in models tagged `Enemy` on the server, plus real
raid aliens.

**Confirmed in the real engine:**
- Raid aliens got one bar each, named `SWORD ALIEN` or `RIFLE ALIEN`, about
  3.8–4 studs above the root.
- A stand-in with no `EnemyDisplayName` fell back to its type's name.
- The label used the panel font at Heavy weight.
- Setting a stand-in's health to 60/150 snapped the fill and chip to 0.40,
  with reduced HUD motion on.
- Health 0 hid the bar.
- Retagging a stand-in as a corpse, and destroying another, removed their
  bars.
- A bar survived `LoadCharacter`.
- Replacing the root part re-adorned the bar to the new part.
- No console errors or warnings from the bars.

**Still open (verify):**
- Acceptance checks 1, 3, 5, 6, 9 and 10 need a rendered viewport.
- Phone-scale size, the fades and the chip tween have only been checked
  offline (`tools/hud/run-enemy-health-bar-tests.mjs`, 59 assertions).

The rules tests pass 46 cases. All 57 offline runners and `stylua --check src`
pass.

## Code review (2026-11-02)

A separate Claude reviewer read the code diff and found no high or medium
bugs. It ran the controller and rules tests, the seven HUD runners that load
the real `HUDController`, and `luau-lsp analyze`. Fixes from its low findings:
- the label transparency moved into config (`LABEL_TRANSPARENCY`)
- this spec now says bars sit directly in PlayerGui and are cleaned up by tag
  removal
- the offline test now covers a root that arrives before the old one leaves,
  and checks every bar for `Enabled` writes

Left as is: luau-lsp flags assigning a `BasePart?` to `BillboardGui.Adornee`
([EnemyHealthBarController](../../src/client/Controllers/EnemyHealthBarController.luau)
`setRoot`). The same pattern is already in
[RescueUIController:49](../../src/client/Controllers/RescueUIController.luau),
and Studio's own analyzer is unchecked (verify).
