# Models to make

The human's list of models and animations still to make, written by Claude on 2026-11-20 from the
[asset backlog](asset-backlog.md) (the source for each line, with its config keys). The human
makes these with a different AI. Effects, sounds and HUD art aren't on this list. Generator prompts
for each one: [prompts](../../assets/concepts/models-to-make-2026-11-20/prompts.md).

## Needed before the new sites go live

1. **Alien Nest mound.** An organic alien hive mound with a raised top where the core sits, about 7
   studs up. Footprint 30 × 30 studs; a different footprint needs a new world-generation check.
   It needs spots for three guard posts, four landing spots for reinforcements, and a loot spot on
   the pad in front. Socket names to keep: `Core`, `Guard_01..03`, `Drop_01..04`, `Loot_01`.
2. **Nest Core.** The glowing crimson orb on top of the mound that players destroy, 4 to 5 studs
   across. It needs a damaged look as it loses health (cracks, dimming, or a few stages).
3. **Lava Tube kit.** A rock tunnel in four pieces:
   - an entrance mouth with a ramp down to the floor;
   - a straight section;
   - a bend;
   - an end chamber at least 18 studs wide, with an air vent in the back wall.

   The whole site fits in 26 × 64 studs, with about 10 studs of headroom, at most 40 parts and 40
   colliders, and collision on the roof and walls. Socket names to keep: `Entrance_01`, `Loot_01`,
   `Ore_01..06` (six small ore rocks with a walkway past them), `AirPocket`.

## Placeholders in features that already ship

4. **Intro fireball.** The burning object that streaks down in the run intro. It's a plain sphere
   today.
5. **Astronaut get-up animation.** A rescued astronaut standing back up. No animation plays today.
6. **Repair Hammer display model** for the lobby Index card, which is empty today. A copy of the
   in-game hammer may be enough.

## Later

7. **Stalker.** The phase 3 night creature, already modelled, rigged and animated in Blender
   ([brief](stalker.md)). It needs exporting to Roblox with its six animations. Phase 3 isn't
   approved yet.
8. **Stranded Excavator 05.** A site model that was made but never uploaded or added to the game
   ([brief](stranded-excavator-05.md)).

## Optional, your call

- **Player animation set:** run, jump, crouch, interact, damage, death, climb, swim. Roblox's
  defaults play today.
- **The intro's "crew looks up" pose.** It can be cut if the idle reads well enough.

## Already done

- **Lava Tube** (one model) and the **intro shuttle wreck**: made by the human, cleaned up and
  installed by the asset session, wired 2026-11-21 ([lava-tube](lava-tube.md),
  [intro-shuttle-wreck](intro-shuttle-wreck.md)).
- **Alien Nest mound and Nest Core** (three damage stages): made by the human, cleaned up and
  installed by the asset session, wired 2026-11-21 ([alien-nest](alien-nest.md),
  [nest-core](nest-core.md)).

- **Burrower:** model, eight animations, death animation and lobby Index model, installed and wired
  2026-11-20 ([burrower](burrower.md)).
