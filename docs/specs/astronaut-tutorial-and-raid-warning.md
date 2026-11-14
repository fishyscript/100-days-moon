# Astronaut tutorial, astronaut placement, rescue prompt and raid warning

Status: **draft, waiting for approval.** Written 2026-11-14 by Claude from this chat
request (2026-11-14):

> "we need to replace the Rescue prompt on the astronauts. Also, make rescuing the first
> astronaut as part of the tutorial. guide the player to the first astronaut but then
> ensure that the rest are more spread out. Also edit it slightly so that there is 1
> astronaut in shield generator 2 (this one will be the tutorial one, guide the player to
> it after they craft the oxygen capacity tank), then 1 in shield level 3, then 2 in
> shield level 4, and then 3 in shield level 5. Also, can you make it more apparent when
> the raid is going to happen. The player won't know what days it happens on and will get
> confused."

The other items in the same message (smoother trail, raid music, fabricator auto-select,
mobile jump) were fixes and are recorded in the session log, not here.

## Goal

- A new player rescues one astronaut on Day 1 as a guided lesson, right after the oxygen
  tank, and learns why rescues matter (coins, faster days).
- The other astronauts are spread across the map, one per site, so finding them is
  exploration.
- Every player can tell, without reading the rules, that a raid is coming and when.
- The astronaut prompt looks and works like every other interaction in the game.

## What exists today

Sources: a code survey on 2026-11-14 of the files cited below.

- **Placement.** 10 astronauts, all spawned during map generation from POI sockets
  ([POICatalog](../../src/shared/Config/POICatalog.luau),
  [POIAllocationRules](../../src/shared/Modules/POIAllocationRules.luau) `GetContentProfileId`,
  [POIRuntimePublisher](../../src/server/Modules/POIRuntimePublisher.luau) `makeAstronautMarker`,
  [RescueSystem](../../src/server/Systems/RescueSystem.luau) `registerAstronautSpawns`):

  | Shield level zone | POI type | Rescue sites | Astronauts per site | Total |
  |---|---|---|---|---|
  | 2 | CrashedCargoLander (3 sites) | 2, seeded shuffle | 2 | 4 |
  | 3 | AbandonedDrillSite (3 sites) | 2, seeded shuffle | 2 | 4 |
  | 4 | RoverConvoyWreck (4 sites) | 2, seeded shuffle | 1 | 2 |
  | 5 | none | 0 | 0 | 0 |

  Pairs share a site, which is why they feel clumped. The Rescue prompt only works once
  the generator reaches the site's level (`RescueSystem` `TryRescue`).
  `RESCUE.SPAWN_COUNT = MAX_DELIVERED = 10` ([GameConfig](../../src/shared/Config/GameConfig.luau)).
- **Rescue value.** Each delivered astronaut gives every player 25 coins and +1 to every
  later day advance ([DESIGN, Astronaut rescues](../DESIGN.md)).
- **The prompt.** A stock `ProximityPrompt` that
  [RescueUIController](../../src/client/Controllers/RescueUIController.luau) restyles into
  its own `MoonRescuePrompt` billboard (hold ring, TAP or key glyph, its own touch
  button). Everything else (pickup, drag, insert, mine, eat, upgrade) goes through
  [InteractionController](../../src/client/Controllers/InteractionController.luau): a hover
  highlight, a label from `TouchActionPresentation`, the E key, and the one mobile Interact
  button by Jump.
- **Tutorial.** The Day 1 lessons run StoreOre → FuelGenerator → DomeAir → GeneratorLevel →
  OxygenCapacity → RaidWarning ([DayOneLessonRules](../../src/shared/Modules/DayOneLessonRules.luau)).
  DESIGN says training "never reveals an undiscovered astronaut location", and the goal
  line's rescue goal has no marks for that reason.
- **Raid timing.** Raids start at the day change after every second completed day
  (Days 3, 5, 7… unless rescues skip days), right after the "Day N" banner
  ([RaidDirector](../../src/server/Systems/RaidDirector.luau) `recordDayAdvance`,
  [RaidCadenceRules](../../src/server/Modules/RaidCadenceRules.luau)). **Nothing about the
  next raid is sent to clients**, and nothing warns before the raid's own cinematic. The
  `Warning` raid state exists but is never published.

## Proposed design

### 1. Astronaut placement: 7 astronauts, one per site

| Zone | Astronauts | Where |
|---|---|---|
| Level 2 | 1 | The CrashedCargoLander site **nearest the base**, so the tutorial walk is short. This is the tutorial astronaut. |
| Level 3 | 1 | One AbandonedDrillSite. |
| Level 4 | 2 | Two RoverConvoyWreck sites, the pair farthest apart around the base. |
| Level 5 | 3 | Both CrimsonImpactAnomaly sites plus one of BrokenMassDriver or CrimsonContainmentSite. |

- **Spread rule:** one astronaut per site. Where a zone has more sites than astronauts,
  pick the sites that maximise the smallest angle between them around the base, using the
  world seed only to break ties. Level 2 uses nearest-to-base instead.
- **Level 5 needs sockets.** None of the level 5 POI assets has an `Astronaut_01`
  socket today **(verify in Studio)**. Either add one to each asset (preferred: the
  artist places it), or fall back in code to a ground raycast near the site centre.
- **Counts:** `RESCUE.SPAWN_COUNT = MAX_DELIVERED = 7`. Effects to accept:
  - the most extra days per day change drops from +10 to +7;
  - the end-of-run rescue count and the quest "rescue" counters cap at 7;
  - the goal line's `Rescue1` goal still works.
- `MapGenerationValidator` and the POI tests change with the counts.

### 2. Rescue prompt: use the game's standard interaction

**Recommended:** remove the custom billboard and stock prompt. A stranded astronaut
becomes a normal interactable in `InteractionController`:

- it gets the hover highlight;
- the action label is "RESCUE";
- the player holds E or the mobile Interact button, with hold progress shown on the
  button, like other hold actions;
- before its generator level, the label says "SHIELD LV N" and the action is refused,
  as the fabricator does for locked recipes.

The server keeps every check `TryRescue` does today (state, range, line of sight,
generator level). The client sends the request through a validated remote instead of
the prompt's `Triggered` event.

**Question for you:** is this what "replace the Rescue prompt" means? Or do you want a
new look for the billboard, or something else?

### 3. The first rescue as a Day 1 lesson

- **New lesson `RescueAstronaut`**, after OxygenCapacity and before RaidWarning. It has
  three cards:
  1. "Find the Stranded Astronaut" (or "Upgrade the Generator to Lv 2" if it isn't);
  2. "Carry Them Inside the Shield", once they're rescued and picked up;
  3. a payoff: "Astronaut Rescued: +25 Coins, Days Pass Faster".
- **Marks:** the trail, arrow and edge chevron point at the tutorial astronaut **from
  the start of the lesson**, not after a stall, because finding it is the lesson. Once
  it's picked up they point back at the generator.
- **Only the tutorial astronaut is ever revealed.** The rest stay unmarked, and so does
  the goal line's rescue goal. DESIGN's rule changes to: "Training reveals the tutorial
  astronaut only."
- **Server and client:**
  - the server marks the tutorial astronaut with a `TutorialAstronaut` attribute and
    `ModelStreamingMode = Persistent`, so a far client still has it;
  - it publishes its id in `Workspace.TutorialAstronautId`;
  - no new remote is needed.
- **Oxygen:** the level 2 band is 128–256 studs out. With the T1 tank (90 s) that's a
  safe round trip at walk speed. The existing low-oxygen cue pauses the lesson marks as
  it does today.
- **Returning players:** the lesson is part of the Day 1 lessons bit, so it shows once
  per player, like the others. In a party, a teammate's rescue of that astronaut
  completes the lesson for everyone.

### 4. Raid warning

- **Server:** publish `Workspace.RaidCyclesUntilNext`, the number of day changes left
  before the next raid, from `recordDayAdvance`. 0 means the raid starts at the next day
  change; there's no value during the opening.
- **HUD clock:** on the day before a raid, the top-left "NEXT DAY m:ss" becomes
  "RAID IN m:ss" in the raid red. It pulses (a tween) in the last 10 seconds. On other
  days, a small "RAID IN 2 DAYS" line sits under the clock.
- **Callout:** 30 seconds before a raid, an objective-style notice ("Aliens Land at the
  End of This Day — Stay Near the Shield") with the existing `approachLoop` warning
  sound, once per raid.
- **Day banner:** a raid day's banner subtitle becomes "Raid Incoming!".
- **Lesson:** the RaidWarning lesson's payoff fires on the first "RAID IN" day instead of
  after the raid starts, so the tip arrives before the danger.

## Config keys (new or changed)

- `RESCUE.SPAWN_COUNT`, `RESCUE.MAX_DELIVERED` → 7.
- `POICatalog`: the rescue site counts and astronaut sockets above.
- `RESCUE.TUTORIAL_ASTRONAUT_ATTRIBUTE_NAME`, `TUTORIAL_ASTRONAUT_ID_ATTRIBUTE_NAME`.
- `FOUNDATION.TUTORIAL.DAY_ONE_LESSONS`: the RescueAstronaut lesson copy keys in
  `HUDConfig.NOTIFICATIONS.COPY`.
- `RAIDS.WARNING`: `CYCLES_ATTRIBUTE_NAME`, `CALLOUT_SECONDS` (30), `PULSE_SECONDS`
  (10), copy in `HUDConfig`.

## Data saved

None new. The lesson rides the existing Day 1 lessons bit.

## Tests and playtest acceptance

- **Rules tests:**
  - site choice (nearest for level 2, spread elsewhere, deterministic per seed);
  - the counts per zone;
  - the lesson order and completion;
  - the cycles-until-raid value across rescue day skips.
- **Studio, solo, `StudioFastMode`:**
  - after OxygenCapacity, the trail leads to the level 2 astronaut;
  - holding Rescue works with E;
  - carrying it in gives the payoff;
  - the clock shows "RAID IN" on Day 2 and the callout plays at 30 s;
  - the raid starts on Day 3.
- **Phone (touch):** Rescue from the Interact button, and the trail is readable.
- **Two players:** a teammate's rescue completes the lesson for both.

## Open questions

1. What should replace the Rescue prompt? (Recommendation in section 2.)
2. Level 5 sockets: should the artist add `Astronaut_01` to the three level 5 assets, or
   should I place them in code?
3. Is 7 astronauts (down from 10) intended, with the day bonus capped at +7?
4. Raid warning wording and the 30-second callout: keep, or change?
