# Asset backlog

Every model, animation, effect, sound and icon the game still needs, or still fakes with a
stand-in. Started 2026-11-20 by Claude from a read-only survey of the code, the specs, the asset
briefs and the asset branch `claude/phase1-assets-34ae1f`. Work through it in any order. Tick an item
once its asset is uploaded and wired, and put the asset ID in its brief.

**How each kind gets made** (from [AGENTS.md](../../AGENTS.md)):
- **Hard-surface models:** scripted in Blender by an agent, with a sample for your look first.
- **Organic or hero models:** an agent writes reference prompts, and you generate the mesh.
- **Effects and animations:** the [roblox-vfx-animation](../../.claude/skills/roblox-vfx-animation/SKILL.md) skill.
- **Sounds:** the [sound-effects](../../.claude/skills/sound-effects/SKILL.md) skill. An agent writes
  the manifest entry and generates takes, and you pick one by ear.
- **HUD and menu art:** the UI artist.

Line numbers are left out where a file changes often; search for the config key instead.

## 1. Needed before exploration phase 2 ships (flags on)

The [phase 2 spec](../specs/exploration-phase-2.md#art-and-sound) asks for all of these.

### Burrower
- [x] **Model and rig upload.** Done 2026-11-20: model 105102800964875 installed, merged in a480457.
  Was: in progress in the asset session (branch
  `claude/phase1-assets-34ae1f`, uncommitted there): the FBX and eight clips are exported, nothing
  is uploaded yet. Plugs in as
  `ServerStorage.Assets.Enemies.BurrowerAlien`; then remove `codePlaceholder` from
  `ENEMIES.BurrowerAlien` in `src/shared/Config/GameConfig.luau`. Stand-in: a code-built box
  (`src/server/Modules/EnemyFactory.luau`). Brief: [burrower](burrower.md).
- [x] **Clips wired.** Done 2026-11-20 ([BurrowerSystem](../systems/BurrowerSystem.md#the-rig-and-its-clips-2026-11-20)).
  Fight clips go in `ENEMIES.BurrowerAlien` animations (Crawl also fills jump
  and fall). Buried-state clips go in `BURROWER.ANIMATIONS`
  (`src/shared/Config/BurrowerConfig.luau`): BuriedIdle, Bulge, Erupt, ExposedIdle, DigAway. Until
  then the code times the eruption itself (`ERUPT_STRIKE_FALLBACK_SECONDS`).
- [x] **Death clip.** Done 2026-11-20: `deathAnimationId` plays it instead of the ragdoll.
- [x] **Lobby Index model.** Done 2026-11-20 (merged in a480457). Was: in progress in the asset session (`assets/models/index/BurrowerAlien.rbxmx`
  plus a `lobby.project.json` mapping).

### Sites
- [x] **Alien Nest mound.** Done 2026-11-21 ([alien-nest](alien-nest.md)), wired with no Core part.
  Was: **Alien Nest mound with a glowing Core part.** Organic: reference prompts, then your mesh.
  Plugs in as `ServerStorage.Assets.POIs.AlienNest_<Variant>` (`src/shared/Config/POICatalog.luau`).
  It must keep the placeholder's sockets: `Core`, `Guard_01..03`, `Drop_01..04`, `Loot_01`
  (`NEST.PLACEHOLDER` in `src/shared/Config/ExplorationPhase2Config.luau`). Footprint 30 x 30; a
  different footprint needs a new world-generation sweep. No brief yet.
- [x] **Nest core.** Done 2026-11-21 ([nest-core](nest-core.md)): three looks, swapped at 2/3 and
  1/3 health. Was: **Nest core** (the target players destroy). Since step 4 it's its own enemy, `NestCore`, with
  a code stand-in: a 4.6-stud glowing ball around the mound's `Core` part
  (`placeholderBall` in `ENEMIES.NestCore`, `src/server/Modules/EnemyFactory.luau`). The real one
  installs as `ServerStorage.Assets.Enemies.NestCore` and needs a damaged look, or a state change
  as it loses health ([NestSystem](../systems/NestSystem.md)).
- [x] **Lava Tube kit.** Done 2026-11-21 as one model, `LavaTube_Main` ([lava-tube](lava-tube.md)), wired
  with no code change. Was: (entrance, straight, bend, end chamber). Hard-surface: a Blender sample
  first. Plugs in as `LavaTube_<Variant>`, keeping `Entrance_01`, `Loot_01`, `Ore_01..06` and
  `AirPocket` (`LAVA_TUBE.PLACEHOLDER`). Footprint 26 x 64, about 10 studs of headroom, within 40
  parts and 40 colliders ([poi-v4](poi-v4.md)). No brief yet. Since step 5
  ([LavaTubeSystem](../systems/LavaTubeSystem.md)):
  - its `Collision` parts must cover the roof and walls: the air pocket and the spectator camera
    both read them;
  - the ore sockets sit where six Small rocks fit with a walkway, about a quarter stud off the
    walls, so the end chamber must be at least as wide as the placeholder's (18 studs);
  - the mouth needs colliders on its frame and a ramp onto the floor.

### Effects
Built by the asset session as VFX templates and wired 2026-11-21 (BurrowerSystem, NestSystem and
LavaTubeSystem notes, "effects"; templates and brief: [exploration-effects](exploration-effects.md)).
The looks are unseen (locked screen; verify on a rendering client).
- [x] Rock dust wisp: the idle tell (`BurrowerRockWisp`).
- [x] Crack-and-debris eruption burst (`BurrowerEruption`).
- [x] Underground dust trail (`BurrowerTrail`).
- [x] Ground bulge before it surfaces (`BurrowerBulge`).
- [x] Nest core: hit and destroyed (`NestCoreHit`, `NestCoreDestroy`); its damage glow is the stages.
- [x] Lava Tube vent air (`LavaTubeVentAir`).

### Sounds
All ten were picked by the human by ear, uploaded and wired into
`src/shared/Config/SoundCueConfig.luau` on 2026-11-21 ([sound-effects](sound-effects.md#sounds)).
Volumes are first guesses, not yet heard in Play.
- [x] `burrower_scrape`, `burrower_rumble`, `burrower_erupt`.
- [x] `burrower_bite`, `burrower_dig`.
- [x] `burrower_hurt`, `burrower_death` (in place of the generic alien sounds,
  `CombatFeedbackConfig.ENEMY.CUES_BY_TYPE`).
- [x] `nest_core_hit`, `nest_core_destroyed`.
- [x] `lava_vent_hiss` (loop).

## 2. Stand-ins in features that already ship

- [x] **Run intro falling fireball** (shot 9). Done 2026-11-21: the authored wreck
  ([intro-shuttle-wreck](intro-shuttle-wreck.md), [RunIntro](../systems/RunIntro.md#the-falling-wreck-2026-11-21)). Was: a code sphere (`SKY_STAGE.FIREBALL` in
  `src/shared/Config/RunIntroConfig.luau`). The session log of 2026-11-05 calls it the last
  stand-in in the intro.
- [ ] **Run intro streak whoosh** (shot 5): no sound ([run-intro-cutscene](../specs/run-intro-cutscene.md),
  "not wired yet").
- [ ] **Opening sounds:** `EMERGENCY_ALARM`, `MOTION_PING` and `ALIEN_SCREECH` are blank in
  `ONBOARDING_V2` (`GameConfig.luau`). WAVs for them sit in `assets/audio/onboarding_v3/` but
  were never uploaded.
- [ ] **Shield hum** (`ONBOARDING_V2.SHIELD_HUM`): blank, no source file. Read by
  `CampPresentationSystem`.
- [ ] **Tutorial "objective received" sound** (`OBJECTIVE_RECEIVED_SOUND` in
  `src/shared/Config/FoundationConfig.luau`): `notify_tip` plays instead.
- [ ] **Run recap "data sealed" sound** (`RUN_DATA_SEALED_SOUND`): plays nothing.
- [ ] **Typing tick** (`ui_type_tick`): three takes from 2026-11-06 wait for your pick
  (`assets/audio/sfx/manifest.json`); an old sound stands in.
- [ ] **Raid presentation leftovers** ([RAID_TEMPORARY_ASSETS](../RAID_TEMPORARY_ASSETS.md)): the
  warning loop (a stock Roblox sound), drop impact, and the `RaidGrade` and `RaidBloom` lighting
  in `src/raid-placeholders/`. That checklist's names Flyover and SectorClear no longer match the
  code (verify).
- [ ] **Meteor impact sound** (optional): it reuses `raid_drop_impact` at a higher pitch
  (`src/shared/Config/MeteorConfig.luau`); [meteor-shower-vfx](meteor-shower-vfx.md) says it
  wasn't made. A new upload uses the monthly audio quota.
- [ ] **Rescued astronaut getting up:** `RECOVERY_ANIMATION_ID` is blank, so no clip plays
  (`GameConfig.luau`, read in `RescueSystem`).
- [ ] **Repair Hammer lobby Index model:** its Index card shows an empty viewport
  ([IndexSystem](../systems/IndexSystem.md)).

## 3. HUD and menu art (UI artist)

- [ ] Tutorial step-card and payoff icons: text only today ([FoundationUIController](../systems/FoundationUIController.md)).
- [ ] A Sapper marker on the generator fuel bar ([exploration-content](../specs/exploration-content.md)).
- [x] An Index button in the lobby HUD. Done in code 2026-11-21: a copy of the Quest button
  ([LobbyHUDController](../systems/LobbyHUDController.md#the-index-button-2026-11-21)). Still wanted: a
  colour Index icon from the artist.
- [ ] A warning icon over low vitals: a pulse only today ([new-game-hud](../specs/new-game-hud.md), "Later").
- [ ] Bismuth and Gold material icons, once a recipe uses them (`tools/ui/color_icons.mjs` covers
  seven ores).

## 4. Later phases

- [ ] **Stalker** (phase 3, not approved): modelled, rigged and animated in Blender only; it needs a
  Roblox export and its six clips. Brief: [stalker](stalker.md).
- [ ] **Stranded Excavator 05**: modelled 2026-10-18, not uploaded, not in `POICatalog`. Brief:
  [stranded-excavator-05](stranded-excavator-05.md).

## 5. Not new art: wiring and tidying

- The thrown Flare flies as a plain Neon block (`FLARE` part size in `GameConfig.luau`), though
  the Flare model exists. A code change.
- The Data Tape icon is uploaded (`98322360930278`), but nothing uses it ([field-items](field-items.md)).
- Out-of-date briefs: [fabricator](fabricator.md), [grinder](grinder.md) and
  [shield-generator](shield-generator.md) still say "not in Studio", but the camp machines were
  installed on 2026-10-20 (`tools/model-install/README.md`). The [signal-beacon](signal-beacon.md)
  title says "not built", though its body says installed.
- Manifest gaps: `pickaxe_swing` and `ore_hit_rock` have IDs but no manifest entry;
  `generator_low_fuel` and `oxygen_critical` are uploaded but not in the manifest; `dome_pass`,
  `ui_hover` and `ui_close` were picked by an agent and never auditioned by you.

## 6. Your call: keep or drop?

- The **IntroCrewLookUp** pose ([run-intro-cutscene](../specs/run-intro-cutscene.md): "cut if idle
  reads well enough") and the optional `camp_alarm_loop`.
- **Player animation overrides** (run, jump, crouch, interact, damage, death, climb, swim) in
  `src/shared/Config/PlayerAnimationConfig.luau`: Roblox defaults today, maybe on purpose.
- **Blank slots nothing reads:** `ONBOARDING_V2.GENERATOR_STARTUP`, `STEP_COMPLETE_SOUND`,
  `TUTORIAL_COMPLETE_SOUND`. Possibly dead.
- **The rescue effect** uses Roblox's stock sparkle texture and sound `6026984224`, while the
  manifest marks `rescue_chime` unused. Stand-in or final? (verify)
- **Touch buttons** for using a Flare, Med Gel or Scanner may reuse a generic action icon (verify).
