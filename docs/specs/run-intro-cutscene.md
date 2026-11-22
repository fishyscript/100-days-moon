# Run intro cutscene: dropped off, then stranded

Status: **revision 2 approved 2026-11-05** ("Approve, start building", chat). Build step 1,
timing pass v2, is in progress; see [Timing pass v2 results](#timing-pass-v2-results-2026-11-05). Revision 1
was approved 2026-10-30 and built through its sounds (results below). Where the two
disagree, [Revision 2](#revision-2-proposed-2026-11-05) wins; the rest of this spec
describes revision 1 as built.

## Revision 2 (proposed 2026-11-05)

### Why

The human played revision 1 with its sounds and asked for a new flow (chat, 2026-11-05):

- **The crew are blocks.** A box with a sphere stands in for each player. They want to
  see their own character.
- **It's too fast.** There isn't time to understand what's happening.
- **The camp ending makes no sense.** There's no camp, only red light and a few glowing
  parts that die.
- **New opening:** the camera follows the ship at speed, then cuts inside, where one
  astronaut per party member sits and a conversation explains why they're going: to
  investigate the aliens.
- **New middle:** after the explosion, the screen shakes and blurs for a few seconds.
  Then the fireball falls and is seen hitting the ground. While it falls, Control asks
  for a response, then the radio cuts off.
- **New ending:** no camp and no power-down. The crew walks into the unknown Moon. The
  camera starts close to the centre astronaut (the local player) and pulls back while
  the current title animation plays.
- **Loading screen:** drop "Landing the Shuttle…" and keep the tips.

Their answers to four questions, same chat:

- **Voice:** lines are voiced (ElevenLabs text-to-speech) and captioned. **Dropped on 2026-11-05:**
  the human heard the 21 voices on the account and liked none of them ("scrap that idea", chat).
  The lines are captions only. The captions lost their grey box and got a typewriter reveal
  instead (see [Captions](#captions-2026-11-05)).
- **Speakers:** the pilot and Control. The pilot is an NPC who goes down with the ship.
  The players' astronauts listen, so the scene is the same for a party of 1 or 6.
- **Replay:** every run, with Skip, as now.
- **Cabin:** a new cabin set, sampled first like the shuttle.

### Shots

As built in timing pass v2, the explosion lands at 43.2 s, not 42.8. That keeps the 1.9 s the
streak takes to arrive inside the hit shot, as in revision 1, so the shake, blur and radio
times below move with it. The pilot's cut-off line starts at 41.3.

About 64 s from black to control, up from 33.4. Most landing beats get 1.4–1.6 times
their old length. All times are drafts for the timing pass, and the voice takes set the
final cabin timing.

| Shot | Time | Beat | Camera | Sound, caption and effect |
|---|---|---|---|---|
| Black | 0.0–0.8 | Radio squelch over black | None | Squelch |
| 1. The chase | 0.8–5.8 | The Selene 12 streaks toward the Moon, engines burning | Chase camera behind and beside the ship, shaking slightly, falling back as the ship pulls ahead | Engine roar flyby (new); engine trails |
| 2. Cabin, crew | 5.8–12.3 | The crew sits strapped in, one seat per party member, facing each other | Wide from the cockpit end, slow push | Cabin hum and rattle (new); voice lines 1–2 |
| 3. Cabin, cockpit | 12.3–18.8 | The pilot flies; the Moon fills the window | Over the pilot's shoulder | Voice lines 3–4 |
| 4. Final approach | 18.8–24.8 | Today's approach shot, slower | As today | Descent (reused); line 5 |
| 5. Touchdown | 24.8–28.3 | As today | As today | Touchdown (reused) |
| 6. The ramp | 28.3–35.3 | The ramp lowers, and the crew walks down and out | As today, slower push | Ramp (reused) |
| 7. Liftoff | 35.3–41.3 | The ramp closes, and the ship lifts off | Over the crew's shoulders | Ramp again on close, liftoff (reused); line 6 |
| 8. The hit | 41.3–45.8 | The green streak hits; the explosion at 42.8 | Low, looking up past the helmets | Sky explosion (reused) at 42.8; line 7 cut off there. Shake and blur 42.8–45.8 |
| 9. The fall | 45.8–52.3 | The fireball arcs to the horizon and hits the ground near the wreck's bearing at 51.0 | Held, then a slow pan following the fall | Line 8 from 46.4; radio cut (reused) and a distant impact boom (new) at 51.0; ground impact flash and dust plume (new) |
| 10. Into the unknown | 52.3–61.9 | The crew walks forward into the empty Moon | Starts close behind the local player in the centre, then pulls back and up from 54.0 | Title 56.7–59.9 with the line, as today; ending music (reused) |
| Black and return | 61.9–63.9 | As today | First person | As today |

**Removed:** the stand-in camp lights and their flicker, the walk toward the camp's red
glow, and the `camp_power_down` cue. Its upload (`78989453096654`) stays unused.

### Voice script (draft, for approval)

| # | Shot | Speaker | Line |
|---|---|---|---|
| 1 | 2 | CONTROL | Selene 12, Control. The signals from the basin haven't stopped. |
| 2 | 2 | PILOT | Copy. Crew, that's why you're here. Something's down there, and it isn't human. |
| 3 | 3 | CONTROL | Set up camp, find out what they are, and keep the shield running. |
| 4 | 3 | PILOT | Relief ship reaches you in 100 days. Hold on, we're going in. |
| 5 | 4 | CONTROL | Selene 12, you're clear to land. |
| 6 | 7 | PILOT | Good luck down there. |
| 7 | 8 | PILOT | Control, something's coming up fast— |
| 8 | 9 | CONTROL | Selene 12, respond. Selene 12? |

Each line shows as a caption with its speaker, as today, and plays the squelch first. (Voices
were dropped on 2026-11-05, so the script lives on as captions only.)

**Cut to five on 2026-11-21** (human, chat: too much text in the first five minutes): lines 1, 5
and 6 are gone, and line 2 reads "Crew, something's down there, and it isn't human. That's why
you're here." See [RunIntro](../systems/RunIntro.md#five-captions-2026-11-21) and
`HUDConfig.RUN_INTRO.CAPTIONS`.

### Captions (2026-11-05)

The human didn't like the grey box behind the text and asked for a typewriter animation (chat,
2026-11-05).
- **No box.** Bold white text with a black `UIStroke` outline, 16–30 px, anchored to the bottom.
- **Speaker colour.** The speaker is coloured: CONTROL cyan, PILOT amber
  (`HUDConfig.RUN_INTRO.CAPTION_SPEAKER_COLORS`).
- **Typewriter.** The speaker shows at once, then the line types out at
  `CAPTION_TYPE_CHARS_PER_SECOND` (40) through `MaxVisibleGraphemes`.
  [RunIntroCaption](../../src/shared/Modules/RunIntroCaption.luau) works out how much is visible
  from scene time, so a late client sees as much as everyone else. Reduced motion shows the
  whole line at once.
- **Timing.** A test checks that every caption finishes typing with at least 1 s left to read,
  except the pilot's line, which is cut off on purpose.
- **Phones.** The caption minimum is 14 px, so the longest line fits in three rows on a
  667 × 375 phone (not yet checked on a device, verify).

(Before voices were dropped: Control was to be a radio voice, through an EqualizerSoundEffect
and a light DistortionSoundEffect. That was never built.)

### Crew and pilot

- **The crew are the party's own characters.** When it publishes the plan, the server
  clones each participant's character into `ReplicatedStorage.RunIntroCrew`: suit,
  avatar and accessories, with scripts, tools and sounds stripped, anchored, in
  participant order. The client copies them into its scene and destroys them when the
  intro ends. The server clears the folder at `GameplayAt`. A character that isn't
  loaded yet falls back to `RescueAstronautTemplate`.
- **Order:** the local player sits and walks in the centre slot, and the others fill the
  side slots in participant order. So every client's last shot starts on its own player.
- **Seats:** the cabin has 6 seats. A party of 1 fills the centre seat, and the empty
  seats are part of the story.
- **Animation:** a seated pose in the cabin, and the `PlayerAnimationConfig` walk and
  idle outside, as today.
- **The pilot** is a copy of `RescueAstronautTemplate` with a different visor and suit
  trim, seated in the cockpit. It's never seen outside the ship.

### Cabin set

New model, `Cabin_Selene12`: a crew bay with 6 facing seats and harness bars, plus a
cockpit with two seats and a wide window. It uses the shuttle's camp-machine palette and
panel language. It's built in Blender headless like the shuttle, starting from a sample
render for the human's verdict. Same 1 stud per unit and Z-up contract, with its brief at
`docs/assets/cabin-selene-12.md`. The client places it at a fixed height far above the
map, so the window looks out on the stars, with a Moon backdrop part (verify how the sky
reads).

### Effects

| Effect | Status | Notes |
|---|---|---|
| Engine trails for the chase | **New** `ShuttleChaseTrail` | Trails on the main nozzles; lift jets off |
| Shake and blur after the hit | **New**, code only | A time-based camera shake from `RunIntroShotRules`, deterministic so every client matches, and a client `BlurEffect` that rises to `BLUR.SIZE` and eases back over 3 s |
| Fire trail and fall | **Reused** `ShuttleFireTrail`, with a longer fall path | The fall now ends on the ground at the wreck's bearing |
| Ground impact | **New** `ShuttleGroundImpact` | A flash and a rising dust plume on the horizon, on the sky stage like the hit |
| Thrusters, ground dust, sky streak and hit | **Reused** | Re-timed |

Reduced motion means no shake, the blur at half strength, and fixed poses as today. With
`CameraShake` off there's no shake.

### Sound and voice

| Sound | Status |
|---|---|
| Squelch, descent, touchdown, ramp, liftoff, sky explosion, radio cut, ending music | **Reused**, re-timed. The ramp also plays on close |
| `intro_chase_flyby`, `intro_cabin_hum` (loop), `intro_crash_impact` (distant boom) | **New**, through the `sound-effects` skill |
| 8 voice lines, `vo_intro_01` to `vo_intro_08` | **Dropped** (2026-11-05). `generate_sfx.py` keeps its `"kind": "voice"` and `--voices` page for later |

- **Uploads:** about 11 new audio uploads plus re-takes, against the monthly quota.
  November has used 8 so far. The quota is 100 with ID verification and 10 without
  (verify which applies).
- **Licence (verify before launch):** the commercial-use terms for text-to-speech on the
  human's ElevenLabs plan, as for the music.
- **Language:** the voices are English. Captions are text, so Roblox auto-translation
  covers them.

### Loading screen

`STATUS_LOADING_TEXT` becomes empty, so the status shows the percentage alone ("42%")
and then "Ready!". The tips stay. Source: [GameConfig](../../src/shared/Config/GameConfig.luau)
`STATUS_LOADING_TEXT` and `STATUS_FORMAT`.

### Server and client changes

- **Server (`RunIntroSystem`):** builds `RunIntroCrew` when the plan is published and
  clears it at `GameplayAt` or on cancel. Timings come from the new shot table, so
  `Timeline` and the Blackout budget (`GetLatestSeconds`) grow with it. The opening's
  Blackout and the movement lock must still cover the longer scene (verify).
- **Client (`RunIntroController`):** new shots and camera keys, the cabin scene, crew
  clones in place of the stand-in, the shake and blur, the new fall path, voice cues (one
  more kind of sound cue), and no camp lights.
- **Remotes:** unchanged. `RunIntroRequest` keeps its Ready and Skip validation.
- **Replicated data:** the crew folder only. Clients treat it as untrusted: a model is
  used only if it's a Model with a Humanoid and a part count under a config cap.
  Otherwise the template stands in.
- **Data saved:** none.

### New config keys

| Key | Value |
|---|---|
| `SHOTS` | The table above, with new camera keys for the chase, the cabin and the fall |
| `CABIN` | Template name, height above the map, seat attachments, window backdrop |
| `CREW.SOURCE_FOLDER`, `CREW.MAX_PARTS`, `CREW.CENTRE_SLOT` | `RunIntroCrew`, 400, the middle seat and stand point |
| `PILOT` | Template, visor and trim colours, seat |
| `SHAKE` | Start, duration, amplitude in studs and degrees, frequency |
| `BLUR` | Start, peak size, rise and fall seconds |
| `FALL` | Path to the ground, impact time, impact effect |
| `SOUNDS.CLIPS`, `SOUNDS.CUES` | New clips and voice cues; `CampPowerDown` removed |
| `VOICE` | The speaker for each line, and the radio filter values for Control |
| `STAND_IN.CAMP_LIGHTS` | Removed |

### Build order

Each step is its own commit, review and playtest:

1. **Timing pass v2 and the loading text.** The new shot table, a stand-in cabin box,
   real crew clones, shake and blur, the new fall, no camp, and temporary captions for
   the voice lines. The human plays it and judges the pacing.
2. **Cabin set.** Sample render, verdict, build, upload by the human, install. **Done**
   2026-11-05 ([brief](../assets/cabin-selene-12.md)).
3. **Pilot.** The template copy with its trim, seated.
4. **Effects.** Chase trails, then the ground impact.
5. **Voice.** Dropped on 2026-11-05; the captions were restyled instead. Was: script approval, voice audition, takes, the human's picks and upload,
   then wiring with the radio filter.
6. **New sounds.** Flyby, cabin hum and distant impact: takes, picks, upload, wiring.
7. **Close out.** Full acceptance, system notes, `DESIGN.md`, session log.

### Playtest acceptance (revision 2)

1. Solo and with 2 clients: each client's last shot starts on its own character, and
   every crew member wears their own avatar and suit.
2. A party of 1 and a party of 6 both fit the cabin and the ramp, with no clipping.
3. Every caption is readable at its pace on a phone (844 × 390), and Skip stays clear of
   the captions there.
4. The shake and blur end by 45.8 s, and reduced motion has no shake.
5. The fireball is seen hitting the ground, and the radio cuts at the impact.
6. No camp lights or power-down remain.
7. Skip at any point fades every sound and voice out and returns control within 1.4 s,
   as today.
8. The loading screen shows the tips and the percentage, without "Landing the Shuttle…".
9. A late client joins on the right shot, with its crew present.
10. No intro errors or warnings, and the frame time on a phone stays within the raid
    cinematic's budget (verify the number).

### Risks

- **Length:** 64 s every run is long for returning players. Skip covers it, and the
  human chose every run. A veteran cut stays out of scope.
- **Avatars:** large or layered avatars may clip the seats or helmets. Mitigation: scale
  the clones to the seat, and test with big bundles.
- **Characters not loaded:** the template stand-in keeps the scene whole.
- **Voice cost and quota:** about 8 lines × 3 takes plus re-takes in ElevenLabs credits,
  plus the audio uploads above.
- **Bandwidth:** up to 6 character clones replicate once at the start, behind the loader.

## Goal

The human asked for "a cutscene that happens at the start of the game", and
expects it to need several models, VFX and sounds (chat, 2026-10-30). Their
answers to the story questions, same day:

- **Story:** dropped off, then stranded. The shuttle lands and the crew walks
  out. It lifts off, gets shot down, and the camp loses power.
- **Tone:** tense and lonely. Slow shots, sparse sound, then sudden violence.
- **Words:** three or four short radio captions, including the 100-day goal.
- **Replay:** every run, about 33 seconds, skippable (25 seconds before the new
  ending).

After playing the timing pass, the human kept the pacing but changed the ending
(chat, 2026-10-31). The last shot is now the crew walking slowly forward into the
unknown. The camera starts in third person and pulls out while the title fades in
big at the centre of the screen, with a line under it and a musical crescendo that
rises as the title becomes visible. Then the screen fades to black and the game
starts. Their answers: this replaces the lights-out shot, the crew walks toward the
camp, and the music is AI-generated.

The game has no written backstory yet. This gives it one and explains four
things players already see: why the camp is dark, why nothing is built, why
aliens arrive within a minute, and why they have to last 100 days. The
"Landing the Shuttle…" loading text
([GameConfig](../../src/shared/Config/GameConfig.luau) `STATUS_LOADING_TEXT`)
already fits, so it stays.

**Not in this spec:** lobby boarding shots, a scorch mark or wreck left near
camp, voiced lines, a shorter veteran cut, or any change to the opening's
gameplay after the cutscene.

## What exists today

| Piece | What it does | Source |
|---|---|---|
| Opening phases | `Blackout → CollectPickaxes → FirstContact → RestoreGenerator → NormalRun`. Blackout lasts 1 s, protects vitals, confines players and hides the HUD. | [RunOpeningSystem](../systems/RunOpeningSystem.md), [RunOpeningRules](../../src/shared/Modules/RunOpeningRules.luau), [RunOpeningPresentationRules](../../src/shared/Modules/RunOpeningPresentationRules.luau) |
| Start of a run | `RunState` waits for the world and the roster, then goes Active. `beginRunOpening` starts Blackout and places each original participant on a ring 18 studs from the generator. The 30 s pickaxe clock starts when Blackout ends. | [RunState](../../src/server/Systems/RunState.luau), [RunOpeningSystem](../../src/server/Systems/RunOpeningSystem.luau) |
| Camp at the start | Generator and machines are hidden until after First Contact, and pickaxes appear when CollectPickaxes begins. `GameMap.OnboardingSet` is absent; only `OpeningPresentation` light and audio anchors exist. | [DESIGN](../DESIGN.md#shared-run-opening-and-adaptive-onboarding), Studio read, 2026-10-30 |
| Mandatory cinematics | `RunState.SetCinematicActive(true)` blocks actions, and `RaidCinematicMovementSystem` anchors every participant, including late arrivals. Generator construction is the small example to copy; it uses Workspace timestamps only. | [RunState](../../src/server/Systems/RunState.luau), [movement lock](../../src/server/Systems/RaidCinematicMovementSystem.luau), [construction camera](../../src/client/Controllers/GeneratorConstructionCameraController.luau) |
| Client leases | Camera token, `CinematicVisibilityLease` (hides everything except layers marked `RaidCutsceneOverlay`), crafting, interaction, spectate and helmet suspension. | [CameraMode](../systems/CameraMode.md), [lease](../../src/client/Modules/CinematicVisibilityLease.luau) |
| Black fade overlay | `RaidCutsceneStore` drives black, vignette and a full-screen input blocker in a preserved ScreenGui, drawn above the loading screen. | [overlay](../../src/shared/UI/Foundation/RaidCutsceneOverlay.luau), [mount](../../src/shared/UI/Foundation/FoundationUIClient.luau) |
| Raid landing cinematic | Server-timed, absolute timestamps, late clients seek, reduced motion holds a fixed pose, no client ack. Its camera search (raycast, try both sides, raise) is the pattern for checking shots on seeded terrain. | [RaidCutsceneSystem](../systems/RaidCutsceneSystem.md), [spec](raid-landing-cinematic.md) |
| Loading screen | Dismisses once `RunState` is Active and the client has a character. It sits in PlayerGui, suppresses CoreGui until it finishes, and fades out over whatever is behind it. | [LoadingScreen](../systems/LoadingScreen.md), [bootstrap](../../src/loading/init.client.luau) |
| Wreck to pay off | Crashed Cargo Lander POI at reveal level 2: sand hull, sage skirt, charcoal frame rings, two flank engine pods, rear ramp, side hatch. | [V4 model](../../assets/models/poi-v4/crashed-cargo-lander/README.md) |

## Story and shots

Times are seconds from `StartAt`. Every shot is a pure function of server
time, so a late client lands on the right frame. The ship's rear ramp faces
camp and its nose points away from camp.

| Shot | Time | Beat | Camera | Sound and effect |
|---|---|---|---|---|
| Black | 0.0–0.8 | Radio crackle over black | None | Radio squelch; caption 1 at 0.6 |
| 1. Final approach | 0.8–5.3 | The shuttle comes down out of the stars toward the basin | Low on the ground on the camp side, tilted up, slow tilt down as it descends. Wide. | Descent rumble, thruster flame, first dust at the end |
| 2. Touchdown | 5.3–8.3 | Legs hit, dust rolls out, engines cut, silence | Side-on at ground level, close on a leg and an engine pod. Small kick on contact. | Touchdown, landing dust ring, thrusters off |
| 3. The ramp | 8.3–12.8 | Ramp lowers, the crew walks down and out onto the Moon | Three-quarter view from the camp side, slow push in. | Ramp hydraulics; crew actors staggered 0.4 s apart |
| 4. Liftoff | 12.8–17.3 | The crew turns back and watches their ride leave | Over the shoulders of the crew, tilting up as the shuttle climbs. | Liftoff, dust, caption 2 at 13.2 |
| 5. The hit | 17.3–21.8 | A green streak crosses the sky and strikes the shuttle, which breaks into a burning fall toward the horizon | Low, looking up past the helmets. Holds still. | Caption 3 at 17.6, cut by static at the hit (19.2); streak, sky explosion, fire trail, distant boom |
| 6. The walk | 21.8–32.4 | The crew walks slowly toward the camp's red emergency glow while Control calls for the lost shuttle. The camp's work lights ahead flicker out. The title fades in | Third person close behind the crew, following them. From 25.2 it pulls back and up until they're small in the dark. | Caption 4 at 22.2; lights fail 23.0–24.4; music from 23.8, first heard about 25.1; title 26.2–29.4 with the line drawing out from 28.2 |
| Black and return | 31.4–33.4 | Fade to black 1 s with the title still up, title fades out, hold 0.5 s (camera released here), fade in 0.5 s at the player's camp spot | First person | Music dies away; control returns at 33.4, then `COLLECT A PICKAXE` |

**Captions (draft, for approval):**

1. `CONTROL: Selene 12, you're clear to land.`
2. `CONTROL: Relief ship reaches you in 100 days. Keep the shield running.`
3. `PILOT: Control, something's coming up fast—`
4. `CONTROL: Selene 12, respond. Selene 12?`

Selene 12 comes from the wreck's first model name
([Selene Cargo 12](../../assets/models/cargo-lander-12/README.md)), so the
site players reach later is this shuttle.

**Green, not red.** The story question said "red streak". This spec uses the
green of the raid landing effect
([palette](../assets/test-raid-drop-landing.md)), because players see that same
streak about a minute later and will recognise it. See decision 2.

**Keeping the real characters out of frame.** They stand on their ring at camp the
whole time, and we don't want them on screen before the crew has landed. Shots 1–5
look outward from the camp side, and a rule test checks that no spawn slot falls
inside those shots' view. Shot 6 walks straight toward camp, so its characters are
hidden locally with `LocalTransparencyModifier`, as the construction reveal does
for its parts, and shown again under black. The shot is marked `showsCamp`.

**Title.** "100 DAYS" and "ON THE MOON" in the loading screen's font and layout,
but larger: the human asked for big and centred (chat, 2026-10-31). It sits in the
same safe-area overlay as the captions. The brush line under it draws out from the
centre, and everything fades with `TweenService`. Skip goes away when the title
starts at 26.2, so the title has the screen to itself. The last 7 seconds can't be
skipped.

**Crescendo.** The human picked take 2 (chat, 2026-10-31). It's audible from 1.3 s
to 8.7 s and peaks at 5.6 s, so it starts at 23.8: the peak lands on the title at
29.4, its first notes arrive as the camera starts to pull out, and it dies away as
the screen goes black at 32.4. The radio call has the first part of the walk to
itself.

## How it fits the opening

```
Lobby teleport
→ Loading screen ("Landing the Shuttle…")
→ RunState Active, Blackout begins
→ Pending: everyone locked, screen black, up to 6 s for clients to get ready
→ Playing: the 33.4 s cutscene (or a skip)
→ CollectPickaxes, exactly as today
```

- **No new phase.** The cutscene runs inside Blackout, which already protects
  vitals, confines players, hides the HUD and blocks fuel. `RunOpeningRules`
  doesn't change. The intro's last 1.6 s stands in for the 1 s Blackout hold;
  `BLACKOUT_SECONDS` applies only when no intro plays.
- **The 30 s pickaxe clock is untouched,** because it starts at CollectPickaxes.
- **Pickaxes, First Contact, tutorial and guidance don't change.** They key off
  the phase, and Blackout has no cue text
  ([rules](../../src/shared/Modules/RunOpeningPresentationRules.luau)).
- **HUD:** already hidden in Blackout, and the visibility lease also covers
  Roblox's own UI for the shots.
- **Loading screen:** see "Client" below. The order matters.
- **Alarm:** `AUDIO.ONBOARDING_V2.EMERGENCY_ALARM` has a blank asset ID, so the
  camp alarm is silent today ([GameConfig](../../src/shared/Config/GameConfig.luau)).
  If we fill it, `OpeningAudioController` must wait for the intro to finish,
  because it starts in Blackout.

## Server and client split

### Server: `RunIntroSystem`

A new system at priority 101, before RunOpeningSystem. It owns one small state
machine: `Off` or `Idle → Pending → Playing → Finished`. Nothing in the world
changes: every model and effect in the cutscene is client-local.

1. **Decide first.** Before Blackout's first publish, `beginRunOpening` calls
   `RunIntroSystem.ShouldPlay()`: config on, template present, not Studio fast
   mode unless forced. If it's false, publish state `Off`, so clients know not
   to wait, and run today's opening unchanged.
2. **One Blackout revision only.** If it's true, Blackout publishes the latest
   possible end (ready timeout, lead and duration added together). Nothing
   republishes Blackout, because `StudioDebugHook` treats a second Blackout
   revision as a restart ([hook](../../src/server/Systems/StudioDebugHook.luau)).
3. **Begin:** set `RunState.SetCinematicActive(true)` straight away, so nobody
   can walk around before the shots start. Choose the landing site, publish it
   with state `Pending`.
4. **Wait** until every required participant has sent Ready, or
   `READY_TIMEOUT_SECONDS` (6) has passed since Begin. Required means connected,
   participating and not `RejoiningRun`.
5. **Publish** `StartAt = now + START_LEAD_SECONDS` and the later timestamps,
   state `Playing`.
6. **On skip** by everyone required, republish shorter timestamps (below).
7. **At `GameplayAt`:** clear the cinematic flag, state `Finished`.

The wait in `beginRunOpening` changes too. Today it waits on a fixed timestamp
(`waitUntil(currentSnapshot.phaseEndsAt or now, …)`), which can't follow a skip.
With an intro, it loops on `RunIntroSystem.IsFinished()` with the same
lifecycle checks, retrying `placeInitialParticipant` each pass. Today that retry
only starts after Blackout, so a late arrival would otherwise stand at a map
SpawnLocation until the intro ends. Placement is a `PivotTo`, which works on an
anchored character. When the loop ends, the opening moves to CollectPickaxes.

**The intro must never hold a run hostage.** Every wait is bounded by a timeout
or a timestamp. If no landing site has ground, the server warns, finishes the
intro at once and the client restores from black. A run ending or a new
lifecycle token clears the state and releases the flag.

**Landing site.** `RunIntroSystem` scores, with `RunIntroShotRules`, 12 bearings at
`DISTANCE_STUDS` (80, 88, 96) from the generator, outside the 48-stud opening
ring and inside the 128-stud reveal radius. Heights come from
`MapGenerationSystem.GetSurfaceHeight` at the hull centre and four feet. It
prefers the flattest footprint, then a bearing within 60° of the wreck, and
checks each camera against terrain with rays, as `RaidArrival.GetLandingShot`
does. A low score only means a little clipping, so it picks the best candidate
instead of failing. The wreck bearing is the direction to the nearest
`CrashedCargoLander` in `MapGenerationSystem.GetManifest()` (verify the
published manifest field; the builder's `POIReservation` has `poiId` and
`point`).

### Client: `RunIntroController`

A new controller after the other cinematic controllers (priority 97), following
[GeneratorConstructionCameraController](../../src/client/Controllers/GeneratorConstructionCameraController.luau).
The order at the start is the risky part, for four reasons found in the code:

- The fade overlay draws **above** the loading screen, so showing it early would
  cover the loader.
- The loading screen fades out over whatever is **behind** it, so the world
  would flash through.
- `CinematicVisibilityLease` would disable the loader, because it isn't a
  preserved layer. It also snapshots CoreGui, and during loading that snapshot
  is "all off", which it would then restore at the end of the intro.
- `LifecycleReady`, which the loader needs, is set only after every controller's
  `Init` returns ([client bootstrap](../../src/client/init.client.luau)), so
  `Init` can't wait for anything.

So:

1. **`Init`, no yielding:** unless the run is already past the intro, create a
   plain black ScreenGui `RunIntroBackdrop` one order below the loading screen,
   marked as a preserved layer. Start the rest in a spawned thread.
2. **Continue only on `Pending` or `Playing`.** On `Off`, `Finished`, or a phase
   past Blackout, destroy the backdrop and stop: no black, no input block. Treat
   `RejoiningRun` the same way. Reconcile when `RunParticipant` changes, because
   late original crew briefly read false while they're admitted
   ([RunSessionSystem](../../src/server/Systems/RunSessionSystem.luau)).
3. **On `Pending`, behind the loader:** clone the shuttle and crew actors and
   start `ContentProvider:PreloadAsync` and `RequestStreamAroundAsync` on the
   landing site, bounded by `PRELOAD_TIMEOUT_SECONDS`. The loader's exit takes
   1.45–3.25 s ([GameConfig](../../src/shared/Config/GameConfig.luau)), so
   preloading after it would use up most of the 6 s. Nothing in `src` uses
   streaming requests yet, and `Workspace.StreamingEnabled` is true in the place
   (Studio read, 2026-10-30).
4. Wait for `GameLoadingScreen` to leave PlayerGui, bounded by the loader's own
   failsafe. If the loader times out while the state is still `Idle`, destroy
   the backdrop, so a stalled world load doesn't end on a black screen.
5. Turn on the overlay's black and input blocker through `RaidCutsceneStore`.
   Its effects apply through React, so remove the backdrop one RenderStepped
   after the overlay is enabled.
6. Acquire the camera, the visibility lease and the suspensions, and sink input
   as the construction camera does. Set the local `RaidCutsceneActive` flag.
7. Send Ready once steps 3–6 are done.
8. On `Playing`, bind one render step that samples the camera, shuttle pose and
   crew from server time. Plans are built once, with no per-frame allocations,
   and a comment says why it runs every frame (hard rule 7).
9. At `RestoreAt`, under black, release the camera and leases and destroy every
   clone. Fade in and release input at `GameplayAt`.

**Cues.** Each cue in `CUES` has a start time, and sustained ones also have an
end. One-shots (touchdown, the hit) fire once as server time passes them, and a
client that seeks past one skips it. Sustained ones (thrusters, the drone) start
seeked into their window, so a late client doesn't lose them. If the shuttle
can't be cloned or preloaded, the client stays on black with captions and audio
until `RestoreAt`. It never waits on anything else.

**Other things to quiet during the intro:**

- `RevealBoundaryController` draws a ground line and dust at the 48-stud opening
  ring during Blackout, close to these shots. Add a suspend that calls its
  `hide()`.
- `BreathingAudioController` plays whenever the player is outside an active
  shield, so breathing would run under the silent beats. Add the local flag to
  its `shouldPlay()`.
- `CameraFlashlightController` follows the camera, so its beam drifts across the
  shots. It turns off under the same flag (found in the timing pass).

**Motion.** The shuttle and camera use keyed splines in `RunIntroConfig`,
relative to the landing CFrame. That keeps them seekable and tunable without an
animation upload. The ramp and legs are separate rigid parts moved the same way.
Crew actors are anchored, with their roots moved along short paths and the
existing Walk clip seeked with `TimePosition`.

## Remotes and validation

One new client-to-server packet, `RunIntroRequest`, defined in
[Network.luau](../../src/shared/Modules/Network.luau) like `WorldItemAction`:
`value = ByteNet.uint8`, reliable, with `RunIntroAction = { Ready = 1, Skip = 2 }`.
It carries no positions, instances or strings. The server checks:

| Check | Rule |
|---|---|
| Sender | Connected, `RunState.IsParticipant`, `RunParticipant == true`, not `RejoiningRun` |
| Value | Exactly 1 or 2; anything else is dropped (treat NaN and wrong types as hostile) |
| Ready | Only in `Pending`; one per user per run; repeats are ignored |
| Skip | Only in `Playing`, from `StartAt + SKIP_ENABLED_AFTER_SECONDS` until `FadeOutAt`; one per user per run |
| Rate | Requests from a sender inside `REQUEST_MIN_INTERVAL_SECONDS` are dropped before any other work |

**What a cheat can do:** press Ready early, which only starts the shots sooner;
withhold Ready, which costs at most 6 s; or skip their own view, which ends the
cutscene only if everyone else skipped too. The pickaxe clock and raid timing
don't depend on either action.

This is a deliberate step away from the raid rule that no client ack may delay
anything. It's limited to this pre-gameplay window and exists so a phone that
loads slowly still sees the start. See decision 4.

Server-to-client state is written on Workspace, payload before revision, as the
generator construction does. The client checks finite numbers, ordered
timestamps and a matching revision.

| Attribute | Type |
|---|---|
| `RunIntroState` | `Off`, `Idle`, `Pending`, `Playing`, `Finished` |
| `RunIntroRevision` | number |
| `RunIntroStartAt`, `RunIntroFadeOutAt`, `RunIntroRestoreAt`, `RunIntroGameplayAt` | server time |
| `RunIntroLandingCFrame` | CFrame |
| `RunIntroWreckYaw` | number |
| `RunIntroCrewCount` | number, 1–6 |
| `RunIntroSkipCount`, `RunIntroSkipNeeded` | number |

## Data saved

None. The cutscene plays every run, so it needs no "seen" flag.

## Skipping

- A **Skip** button appears at `SKIP_ENABLED_AFTER_SECONDS` (1.5), so a tap
  meant for the loading screen can't trigger it. It works for everyone,
  including first-time players.
- Solo, one press ends it. In a party, it ends when everyone connected has
  pressed. The button then shows `Waiting for Crew 2/4`.
- A press can't be undone, and the button goes away when the title starts at
  26.2. A party vote already in stays counted until `FadeOutAt`.
- On skip the server republishes: `FadeOutAt = now`, `RestoreAt = now + 0.4`,
  `GameplayAt = RestoreAt + 1.0`. The client follows the new revision, stopping
  shots and sounds under the fade.
- Keyboard `Space` and gamepad `ButtonB` also work.

## Parties and late joiners

Everyone sees the same shot at the same moment. `RunIntroCrewCount` is the
participant count when the plan is published, so a solo player sees one lonely
astronaut and a party of six sees six. Actors are generic suits, because helmets
hide faces and real characters may not be loaded yet.

| Who | What happens |
|---|---|
| Original crew, in during Pending | Normal. Their Ready counts, but the 6 s limit doesn't extend |
| Original crew, in during Playing | Seeks to the current shot; locked by the existing movement system; counts toward skip |
| Client still loading when Playing starts | Plays behind the loader and picks up at the current shot when it clears |
| Arrives after `GameplayAt` | No cutscene, same as today |
| Legacy rejoin (`RejoiningRun`) | No cutscene. Not counted for Ready or skip. Stays held by the movement lock until `GameplayAt` |
| Not a participant | No cutscene |
| Leaves during the intro | Drops out of `RunIntroSkipNeeded`; the skip check reruns |

## Reduced motion, camera shake and graphics

- `ReducedHudMotion`: each shot holds one fixed pose, sampled at its midpoint,
  with hard cuts, no camera kick, a softer flash and instant captions. The
  shuttle still moves, because that's the story. Timing doesn't change. This
  follows the raid shot's fixed pose.
- `CameraShake` off: no kick in shot 2.
- Performance Mode: bursts scale through `VFXEmit`; always-on emitters use the
  `GraphicsQuality` enabled path ([PROJECT.md](../../.claude/skills/roblox-vfx-animation/PROJECT.md)).

## Phone

- **Framing:** shots frame by the narrower half-angle, as the construction
  camera's `targetFrame` does, so a subject stays in view from about 4:3 to
  21:9. Portrait doesn't apply: the place is `LandscapeSensor`
  ([default.project.json](../../default.project.json)).
- **Layer:** captions and Skip live in a new ScreenGui, `RunIntroOverlay`, one
  order above the fade overlay and marked `RaidCutsceneOverlay = true`, so the
  visibility lease leaves it on. Unlike the fade overlay, it keeps the safe-area
  insets. Foundation mounts it beside `RaidCutscene`. The lobby mounts Foundation
  too, so it has to stay inert there.
- **Captions:** bottom centre, inside the safe area, at most two lines on an
  844×390 frame, never below 14 px. The artist's scale-only layout falls to
  8 px on phones ([figma-workflow](../ui/figma-workflow.md)), so captions need a
  floor.
- **Skip:** bottom right, inside the safe area, 64 px tall to match the
  secondary-action size in [figma-workflow](../ui/figma-workflow.md). Its layer
  sits above the fade overlay's input blocker.
- **Cost:** always-on emission stays near 100 particles a second; short bursts
  may go over ([PROJECT.md](../../.claude/skills/roblox-vfx-animation/PROJECT.md)).
  One shuttle plus up to six actors, all anchored, with collision, query and
  touch off. The shuttle budget is below.

## Assets

Effort is mostly here. Everything visual gets one sample and a verdict before
the rest is built (the human's asset feedback, chat, 2026-10-18;
[PROJECT.md](../../.claude/skills/roblox-vfx-animation/PROJECT.md) section 3).
Each asset set gets a brief in `docs/assets/`, as `AGENTS.md` requires.

### Models

| Asset | Status | Workflow |
|---|---|---|
| `Shuttle_Selene12`: intact version of the wreck. Sand hull, sage skirt, charcoal frames, orange stripe, plus separate `Ramp`, four `Leg_*`, `Beacon` and two `EnginePod_*`. About 62 studs long, ≤ 12,000 triangles, ≤ 16 meshes, one shared palette. Closer-up detail than the wreck. | **New** | Blender, headless, built from [poi_kit](../../assets/models/poi-kit/) and the [wreck's build script](../../assets/models/poi-v4/crashed-cargo-lander/build.py). Brief at `docs/assets/shuttle-selene-12.md`. Sample render first: the human has rejected stacked-parts, soft cartoon and chunky looks. The human runs the upload. |
| Break-up in shot 5 | **No new model.** The shuttle is too far away to need a damaged version: `EnginePod_L` detaches and tumbles, and `ShuttleSkyExplosion` adds debris | Keyed in `RunIntroConfig` |
| `CrewActor` | **Reused** `ServerStorage.Assets.RescueAstronautTemplate` (R15), copied into the cutscene folder | Studio instance copy; check it matches the player suit (verify) |
| Terrain, stars, sky | **Reused** | Nothing to build |
| Crashed Cargo Lander POI | **Reused**, unchanged | Optional `SELENE 12` marking later |

As built, the shuttle differs from this table: see
[Changes from the spec](../assets/shuttle-selene-12.md#changes-from-the-spec).

The cutscene folder is `ReplicatedStorage.Shared.Assets.Cinematics.RunIntro`.
It's Studio-owned like `Shared.Assets.VFX`, so Rojo leaves it alone.

### Animation

| Asset | Status | Workflow |
|---|---|---|
| Crew walk | **Reused** `PlayerAnimationConfig.Resolve("Walk")` | None |
| Crew idle | **Reused** | None |
| `IntroCrewLookUp`, a held pose for shots 5 and 6 | **New**, cut if idle reads well enough | `roblox-vfx-animation` with its PROJECT.md; brief at `docs/assets/run-intro-crew.md` and a row in `docs/assets/animations.md` |

### VFX

All through `roblox-vfx-animation`, then
[PROJECT.md](../../.claude/skills/roblox-vfx-animation/PROJECT.md), played with
`VFXEmit` from `Shared.Assets.VFX`. Brief at `docs/assets/run-intro-vfx.md`.

| Effect | Shots | Status |
|---|---|---|
| `ShuttleThruster`: flame and heat glow at each engine | 1, 2, 4 | **New** |
| `ShuttleGroundDust`: rolling dust ring, grey only; same template at two strengths for landing and liftoff | 1, 2, 4 | **New**, reusing the landing dust layers and textures |
| `SkyStreakHit`: green streak across the sky ending in a flash | 5 | **New**, reusing the `RaidLanding` streak layers |
| `ShuttleSkyExplosion`: distant flash, fireball, sparks, debris | 5 | **New**; check the existing `Explosion` template first |
| `ShuttleFireTrail`: fire and smoke behind the fall, with a dim glow on the horizon | 5, 6 | **New** |
| Emergency flicker on the crew | 6 | **Reused** flicker pattern on local PointLights; no template |

As built, the sky shot's effects are in [run-intro-vfx](../assets/run-intro-vfx.md). The hit is
one template, `SkyStreakHit`, in place of `SkyStreakHit` and `ShuttleSkyExplosion`, and there
was no need for new textures.

New textures, if needed, are drawn in headless Blender and uploaded by the human.
The place's Atmosphere washes out distant effects
([landing brief](../assets/test-raid-drop-landing.md)), so test sky shots first.

### Sounds

Through the `sound-effects` skill. The human picks every take by ear.

| Sound | Shots | Status |
|---|---|---|
| `intro_radio_squelch` | Captions | **Wired**, take 1 (2026-11-05) |
| `intro_shuttle_descent` | 1, 2 | **Wired**, take 1 (2026-11-05) |
| `intro_touchdown` | 2 | **Wired**, take 1 (2026-11-05) |
| `intro_ramp_hydraulics` | 3 | **Wired**, take 3 (2026-11-05) |
| `intro_shuttle_liftoff` | 4 | **Wired**, take 3 (2026-11-05) |
| Streak whoosh | 5 | **Not wired yet.** Planned reuse of `RaidAudio.incoming`; new only if it doesn't fit |
| `intro_sky_explosion`, distant and muffled | 5 | **Wired**, take 3 (2026-11-05). `Temp.BIG IMPACT HIT 11` was not compared |
| `intro_radio_cut`, also fills the blank `RADIO_INTERFERENCE` slot | 5, 6 | **Wired**, take 2 (2026-11-05) |
| `camp_power_down` | 6 | **Wired**, take 1 (2026-11-05) |
| `intro_ending_music`, take 2, a 12 s instrumental that builds to a crescendo on the title, in place of the earlier score drone | 6 | **New, AI music.** Through `generate_sfx.py` with `"kind": "music"`, which calls `POST /v1/music` ([API reference](https://elevenlabs.io/docs/api-reference/music/compose), read 2026-10-31). The human picks a take by ear. |
| `camp_alarm_loop`, fills the blank `EMERGENCY_ALARM` slot | After | **Optional** |

That's up to 10 new sounds at 3 takes each, so 30 ElevenLabs requests in a first
round. Roblox allows 10 audio uploads a month without ID verification, and audio
can't be replaced in place ([brief](../assets/sound-effects.md)). See decision 6.
Commercial use on the human's ElevenLabs plan is still (verify).

### UI

Captions and the Skip button are new UI, so they follow
[figma-workflow](../ui/figma-workflow.md): phone frame first, reviewed by the
human, built from the existing Pill and button art. No new art is expected.
Motion stays within the 0.1–0.3 s rule in `AGENTS.md`.

## Config keys

New `src/shared/Config/RunIntroConfig.luau`, exposed as `GameConfig.RUN_INTRO`,
like `WORLD_LIGHTING`.

| Key | Value |
|---|---|
| `ENABLED` | `true` |
| `ATTRIBUTES` | The names in the table above |
| `READY_TIMEOUT_SECONDS` | 6 |
| `PRELOAD_TIMEOUT_SECONDS` | 4 |
| `START_LEAD_SECONDS` | 0.35 |
| `REQUEST_MIN_INTERVAL_SECONDS` | 0.25 |
| `SKIP_ENABLED_AFTER_SECONDS` | 1.5 |
| `SKIP_FADE_SECONDS`, `RETURN_HOLD_SECONDS`, `RETURN_FADE_SECONDS` | 0.4, 0.5, 0.5 |
| `SHOTS` | Start, end, field of view and camera keys per shot |
| `SHUTTLE` | One position and rotation track across the scene, plus `FALL` and `RAMP` |
| `CREW` | Stagger, ramp path, stand points, facing |
| `LANDING.DISTANCE_STUDS`, `BEARING_COUNT`, `WRECK_PREFERENCE_DEGREES` | {80, 88, 96}, 12, 60 |
| `CUES` | Start time, end time for sustained cues, template or sound name, for every VFX and sound |
| `SOUNDS` | Asset IDs, volumes, roll-off |
| `TEMPLATE_PATH` | `Assets.Cinematics.RunIntro` |
| `STUDIO_FORCE_ATTRIBUTE` | `StudioPlayRunIntro` |

`HUDConfig.RUN_INTRO` holds caption copy and timing, skip copy, text floors and
motion. No numbers go in code (hard rule 5).

## Studio testing

`StudioFastMode` turns the intro off, so `SkipOpening` keeps its 7–8 s run and
no existing hook timing changes. Setting `StudioPlayRunIntro` before Play forces
it on, and it still plays at full speed. A new `SkipIntro` hook command calls the
same server path as an all-crew skip. It obeys the hook's usual fast-mode gate
([StudioDebugHook](../systems/StudioDebugHook.md)), so tests that use it set both
attributes. Send it before `SkipOpening`, since the hook runs one command at a
time.

## Tests

- `RunIntroTimelineTests`: shot order, total 33.4 s, skip plans, seek times,
  one-shot and sustained cues, bad inputs.
- `RunIntroShotRulesTests`: finite poses, site choice on sloped and empty ground,
  wreck preference, and **no spawn slot in view in any shot** across aspect
  ratios from 4:3 to 21:9.
- `RunIntroRequestTests`: every row of the validation table, including wrong
  types, repeats, wrong state, early skip and skip after `FadeOutAt`.
- `StudioDebugCommandRulesTests`: `SkipIntro` parsing and gates.
- Runner registration in
  [run-rules-tests.mjs](../../tools/expedition-integration/run-rules-tests.mjs).

## Build order

Each step is its own commit and review, and art follows timing:

1. **Timing pass (animatic).** Server states, packet, client order, camera,
   stand-in box shuttle, stand-in captions, skip. The human plays it and judges
   pacing before any art is made.
2. **Shuttle.** Sample render, verdict, full model, upload, install, swap in.
3. **VFX.** One beat at a time with captures, starting with the sky shot.
4. **Sounds.** Manifest, dry run, takes, audition, upload, wire. Sound timing is
   last, so it can be cut to the finished picture.
5. **UI.** Figma draft, review, build the captions and Skip.
6. **Close out.** Full acceptance below, system notes, `DESIGN.md`, session log.

The human's part: approve this spec, play step 1, give verdicts on samples,
audition takes, and run the upload commands in their own terminal.

## Playtest acceptance

Dev Game place, `StudioPlayRunIntro` on, at normal speed unless stated.

1. Loading screen fades to black with **no flash of the world**. The first shot
   follows, and the HUD stays hidden throughout.
2. All six shots and four captions play in order and control returns at about
   33 s, at the player's camp spot, in first person, with the normal HUD and
   `COLLECT A PICKAXE`. The full 30 s pickaxe clock remains.
3. Nobody can move, swing, drag or open anything during the intro, and vitals
   don't drop.
4. No real character, pickaxe, generator or boundary line is visible in any shot,
   on at least five seeds, and no breathing plays. The shuttle sits on the ground
   without obvious floating.
5. **Skip, solo:** tap Skip, reach gameplay in under 2 s, nothing left behind,
   no leftover sound. Skip doesn't appear in the first 1.5 s or after the final
   fade starts.
6. **Skip, party (two or more clients):** one press shows `Waiting for Crew 1/2`;
   the second ends it for both. If the other player leaves, it ends then.
7. Two clients see the same shot at the same time, with the right crew count.
8. A client joining during Pending and during Playing seeks in cleanly. A late
   arrival after `GameplayAt` sees no cutscene. A rejoin sees none.
9. **Failure paths:** missing template, and a run ending mid-intro. Both give a
   normal opening or clean exit, with camera, leases, CoreGui and the movement
   lock all restored and no console errors.
10. First Contact, the construction camera, raid cinematics and the lobby behave
    as before. CoreGui items that were on before the intro are on after it.
11. With the intro off, a run opens exactly as it does today, with no black
    screen or blocked input. `SkipOpening` in fast mode still reaches NormalRun
    in about 8 s.
12. **Phone and touch:** on a real phone, or at minimum the 844×390 Studio device:
    Skip is easy to hit and inside the safe area, captions are readable and
    fit, shots frame the subject, and frame rate holds through shots 2 and 5.
    Then tablet and desktop.
13. Reduced motion holds a still camera on every shot; camera shake off removes
    the kick; Performance Mode reduces effects.
14. Slow-load check: delay one client's load. The start still lines up within the
    6 s limit, and past it the client picks up mid-shot without errors.

Headless Studio can check the server timeline but not the visuals, so those stay
(verify) until someone watches them
([StudioDebugHook](../systems/StudioDebugHook.md)).

## Timing pass results (2026-10-31)

Played in Studio on the Game place, seed 104729, solo at 1365×768, with the
stand-in shuttle and no sound. These results are for the first ending, which ran
to 25.9 s and has since been replaced.

| Check | Result |
|---|---|
| Client ready to shots | `Pending` to `Playing` in 1.76 s |
| Length | `Playing` plus lead to `CollectPickaxes`: 25.9 s, on schedule |
| Hand-back | First person at the spawn slot, unanchored, leases, camera and CoreGui restored, pickaxe clock intact |
| Shots | Shots 2, 3, 4, 5 and 6 captured; shot 1 not captured in a usable frame |
| Skip, Space | Vote 1/1, fade at once, gameplay 1.4 s later |
| Skip, mouse | Click on the button registered, same result |
| `SkipIntro` hook | Gameplay in 1.41 s, then `SkipOpening` reached Day 1; refused when nothing is playing |
| Intro off (fast mode) | State `Off`, `SkipOpening` reached Day 1 in 10 s |
| Reduced motion | The camera stops travelling within a shot when it's turned on |
| Console | No intro errors or warnings |

Found and fixed during the pass:

- The player's flashlight beam drifted across the shots.
- Shot 6 tilted the crew out of frame. It sits closer now, and
  `lockFieldOfView` stops narrow screens widening it into camp, which a rule test
  caught at 4:3.
- `CraftingUIController.Init` waited on `GetTextBoundsAsync` with the HUD font.
  That call hung in some Studio sessions, so no later controller started and the
  loader stayed up, which is the cause of the old `LifecycleReady` stall. The menu
  now builds on its own thread ([FabricatorMenu](../systems/FabricatorMenu.md)).

Not checked yet: two clients, late joins, a rejoin, a run ending mid-intro, phone
and tablet, and other seeds.

## New ending results (2026-10-31)

Played in Studio on the Game place, seed 104729, solo at 1365×768, with the
stand-in crew and no music yet.

| Check | Result |
|---|---|
| Walk | Third person behind the crew, camp lights ahead, no real character in frame |
| Pull-out and title | Title big and centred, line under it, crew small below it, red glow behind |
| Hand-back | `Collect a Pickaxe`, first person, nothing left over |
| Skip during the walk | Vote 1/1, faded at once, title never appeared, scene and overlay gone |
| Console | No intro errors or warnings |

Two things came up. Roblox stops rendering 3D while the Studio window is minimized,
so screen captures show a flat grey frame with only the 2D interface. And `TextScaled`
stops at 100 px, so the title uses a `UIScale`.

Not checked yet: the walk with other players' characters, phone and tablet sizes,
and the music in the scene, since no take was chosen at the time.

## Music wiring results (2026-10-31)

Take 2 is uploaded as `139804600403543`, and `RUN_INTRO.MUSIC.ASSET_ID` points at it.
The hash in [uploaded-assets.json](../../tools/model-install/uploaded-assets.json)
matches the file, and Open Cloud reports the asset `Active` and `Approved`.

| Check | Result |
|---|---|
| Sound | Created under `SoundService.RunIntroMusic`, routed to the Music group at volume 2 |
| Loading | Loaded 3.2 s into the scene, well before its cue |
| Cue | `IsPlaying` went true at 23.9 s, for the 23.8 s cue |
| Sync | Track position stayed within 0.02 s of scene time from 24 s to 33 s |
| Peak | `PlaybackLoudness` was highest at 29.5 s in both Plays, at position 5.7 s. The title is fully visible at 29.4 |
| Late load | Forced by emptying `SoundId` before the cue and restoring it at 26 s. It sat at position 0.01, reloaded at 26.29 s at position 2.50, then matched scene time and still peaked at 29.5 s |
| Clean-up | The Sound was gone once the intro finished |
| Console | No intro errors or warnings |

These results are from the Client through the Studio MCP on seed 104729, measured and
not heard.

The first two Plays could not load anything, and the cause was Studio, not the track.
This track and 77 of the session's other 80 sounds stayed `Loading`,
`ContentProvider.RequestQueueSize` held at about 382, and the console showed
`HttpError: Timedout`. Studio's log has requests timing out across hosts from 16:43
UTC, including `localhost` ones with under 2 ms of network time, and the previous
Studio session's log ends the same way. Restarting Studio cleared it.

The human then played it and approved volume 2 by ear (chat, 2026-10-31).

## Shuttle swap results (2026-10-31)

The [Selene 12](../assets/shuttle-selene-12.md) replaced the stand-in hull. Played in Studio
on the Game place, seed 104729, solo, with the crew and hit still stand-ins.

| Check | Result |
|---|---|
| Install | All 16 meshes arrived, and `verify_shuttle` printed PASS with every part within 0.05 studs of Blender |
| Descent and touchdown | Thruster light on the ground coming in. Lettering, crew door, rail and portholes read in the side view |
| Ramp | Closed against the door before it opens. Opens onto the lit hold, and the crew walks out of it |
| Liftoff | Ramp shut, warm thruster light on the nozzles and belly |
| The hit | The flash lands on the ship on time. It's too far away in the still to confirm the left pod separating (verify) |
| Hand-back | `CollectPickaxes`, scene gone, camera back to Custom |
| Console | No intro errors or warnings |

Rules tests cover the ramp reaching the ground, the crew walking on its deck, and the last of
the crew leaving the ramp before it closes. That last check found a real overlap: with six
crew the ramp closed on the last one, so `STAGGER_SECONDS` went from 0.4 to 0.3. The pass had
one player, so six crew walking out together hasn't been seen.

Not checked yet: other landing sites, where a rock can sit in front of the touchdown camera as
it does on this seed, and phone and tablet sizes.

## Hiding the wrecks (2026-11-01)

Seed 104729 has three `CrashedCargoLander` POIs, and the nearest is 102 studs from the landing
site, so the wreck of this ship could be seen on the horizon before it crashed. The human
chose to hide them (chat, 2026-11-01). Each client hides them for the intro and shows them
again under black. This overrides "Reused, unchanged" for the wreck in [Models](#models) only
for the length of the intro.

In Play, all 83 parts on all three wrecks were hidden at 8.5 s, and all were back after a full
run and after a skip at 4 s.

## Sound wiring results (2026-11-05)

The human picked takes by ear (chat, 2026-11-05) and uploaded all eight; the IDs are in
[uploaded-assets.json](../../tools/model-install/uploaded-assets.json). Start times come
from each take's envelope, decoded in headless Blender (see
[sound-effects](../assets/sound-effects.md)), and the tests check them against the
shuttle and sky-stage config. Played on the Game place in Studio, seed 104729, solo, with
`StudioFastMode` and `StudioPlayRunIntro`, measured from the Client through the Studio MCP.

| Check | Result |
|---|---|
| Loading | All 11 cue Sounds (8 clips, the squelch four times) were loaded by 2.6 s, under `SoundService.RunIntroSounds` in the SFX group |
| Cues | Squelch 0.63, descent 0.83, touchdown 6.22, ramp 8.38, squelch 13.21, liftoff 13.61, squelch 17.60, sky explosion 19.20, radio cut 19.20, squelch 22.21, power-down 23.01, against cues at 0.6, 0.8, 6.2, 8.35, 13.2, 13.6, 17.6, 19.2, 19.2, 22.2 and 23.0 |
| Late join | The probe that first saw the descent at 2.62 s found it at position 1.82, in step with the scene |
| Skip at 10.5 s | No cue started after it; every Sound was gone at 11.96 s, when control returned |
| Skip at 15.5 s | Liftoff's volume went from 0.80 to 0 in 0.4 s, and no cue started after it |
| Full run | Every Sound was gone at 33.41 s, when control returned |
| First contact | `RADIO_INTERFERENCE` now uses the radio cut, so the startup warning lists only `MOTION_PING` and `ALIEN_SCREECH` |
| Console | No intro errors or warnings. One Play logged `Unexpected error occurred` for 18 unrelated asset IDs, none of them these sounds; the next Play didn't |

Measured, not heard. The volumes are first guesses from the decoded levels, for the
human to judge by ear (verify). Not checked: liftoff's own fade at 18.8 s (covered by
tests), phones, and two clients.

## Timing pass v2 results (2026-11-05)

Build step 1 of revision 2. Played four times on the Game place in Studio, seed 104729, solo at
1365×768, with `StudioFastMode` and `StudioPlayRunIntro`. Measured from the Client through the
Studio MCP, with `screen_capture` frames of each beat.

| Check | Result |
|---|---|
| Crew copies | The server copied the player's character (`Crew_<userId>`, `Order` 1) and a `Pilot` before Pending. The client seated both with the sit clip, walked the player out with the walk clip, idled them at the stand point and walked them on in the last shot |
| Chase | The ship flies nose first with its main engines lit, the first Control line over it |
| Cabin | The player sits on the left bench, in the centre seat. In the cockpit shot the pilot's helmet sits lower left and the Moon backdrop fills the window |
| Landing beats | Ramp, walk-out and liftoff all play at the slower times. The ramp is fully open before the first step |
| Hit | Streak, explosion, a blur of 22 at 43.6 s that clears by 47 s, and the camera shake |
| Fall | The camera turns to follow the ship. On the first pass the real ship was lost in the haze, so a stand-in fireball was added on a nearer stage. It reads, and the impact flash shows on the horizon at 51 s as the ship disappears |
| Ending | The crew walks away from camp. The first pass walked toward camp, and the camp's red emergency light filled the frame, so the walk was turned around. The shot starts close behind the player, and the title and music play as before |
| Clean-up | The scene, blur and crew copies were gone at the end, the server folder was empty, and the opening went on to `CollectPickaxes` |
| Console | No intro errors or warnings |

**Changes made during the pass:**
- **Cabin:** it was too cramped, so it was enlarged to 16 × 10 × 26 and the camera pulled back. The cockpit camera was moved off the pilot's helmet. The benches and seated height were lowered.
- **Moon backdrop:** it was too dark, so it was brightened. The cabin is now shown only during the cabin shots, because the chase flies toward the backdrop.

**The human's verdict (chat, 2026-11-05):** "I like all of it except for the abrupt transition
from Selene 12 crashing to the character walking away". Fixed:
- **The cut is now one camera move.** The impact holds for 1.3 s on the horizon, then the walk
  shot glides for 2.4 s from the fall camera up onto the local player's shoulder as the crew
  start walking. It holds close for a moment, and the pull-back starts at 55.5, not 54. Played
  in Studio: there was no step over 2 studs or 8° from 50 to 57 s, and the largest per-frame
  move in the glide was 0.09 studs. Frames show the impact hold, then the camera settling behind
  the player with nothing in the way.
- **Crew slot 6** moved from directly behind the centre to ahead of it (0, 0, 45). Behind the
  centre, it would have stood between the walk camera and the local player in a full party.

**Review:** a fresh Claude reviewer read the diff and found nothing high. Fixed from its
findings:
- **Medium:** `TheFall` jumped to centre the ship at the cut. It now opens on the hit's framing
  and eases onto the ship over 1.2 s.
- **Seats:** an actor whose slot changed after it sat kept its old seat. It's now moved again.
- **Late copies:** new crew copies are picked up 0.5 s after they arrive, so their parts have
  replicated.
- **Leaks and leftovers:**
  - the shuttle model is destroyed after the impact, which had taken it out of the folder;
  - the impact flash ends before the walk;
  - the crew folder is cleared when a run ends some other way than Won or Lost.
- **Server copies:** a template stand-in is swapped for the real character at the second copy.
- **Hostile data:** a NaN crew order and a model that clones to nil are handled.
- **Tests:**
  - the fall camera's real tracking is tested against the spawn slots;
  - the crew must finish walking by liftoff itself;
  - crew ordering has its own cases.
- **Tunables and clean-up:** the hidden offset, track fade and cabin wall sizes moved to config.
  The unread `RunIntroCampDistance` attribute was dropped. Shake follows `PlayerSettingsClient`,
  like the camera.

The review fixes were checked by the rules tests and luau-lsp only. They weren't played in
Studio, because the human was using it.

**Not checked yet:**
- the human's verdict on pacing;
- the eased turn into the fall, by eye;
- two or more clients, large or layered avatars, and a crew member without a loaded character;
- phones and other seeds;
- a skip during the new shots;
- the chase's sense of speed (trails come in step 4).

## Captions, sounds and effects results (2026-11-05)

Played on the Game place in Studio, seed 104729, solo, with `StudioFastMode` and
`StudioPlayRunIntro`. Measured with a Client probe, plus `screen_capture` frames.

| Check | Result |
|---|---|
| Captions | No box, outlined white text, CONTROL in cyan. The typewriter showed 8, then 21, then 54 characters across the pilot's first line, and a frame caught "…keep the shield runn" mid-type |
| Sounds | ChaseFlyby 1.43 s, CabinHum 5.83 s (looped), CrashImpact 51.01 s with the radio cut; all loaded |
| Chase exhaust | All 6 emitters on during the chase, off after it |
| Ground impact | Played at 51 s. The smoke plume rises on the horizon through the glide into the walk |
| Crew | The player's copy keeps the face cover all scene. The template pilot sits whole in the cockpit |
| Console | No intro errors or warnings |

**Found:** the moon haze the polish session added (`cbc751c`) fills the chase sky and the
cabin window with purple mist, so the chase no longer reads as space. The human chose to keep the
haze as it is (chat, 2026-11-05).

## Risks

- **Scene lighting.** The Moon's global light is zero, so an unlit model is close
  to invisible in shots 1-3 (seen in the pass). The real shuttle needs its own
  lights, such as a beacon, cabin glow and thruster light on the ground.
- **Music licence.** The human's ElevenLabs Starter plan includes the music API
  (17 generated minutes a month), but self-serve plans exclude "Studio Games": any
  public, monetized game, including one on a third-party platform, unless it's an
  "Indie Game". That means under $500,000 lifetime revenue for the game and under
  $1,000,000 a year for the developer, net of platform fees. Past those caps there
  are 60 days to move to a plan that allows it, or the music has to come out. These
  terms also ask for platform AI-content disclosures to be followed, and Starter is
  "for individual use only", while the game is group-owned. The human should check
  these before launch (verify). Source:
  [Music terms](https://elevenlabs.io/music-terms), read 2026-10-31.
- **First-session drop-off.** New players wait about 33 s more before they can
  act, on the platform where patience is shortest. Log started, skipped and
  finished through the onboarding analytics path, without renumbering the funnel
  (verify the API at build).
- **Haze on sky shots.** Shot 5 is the key moment and is the most exposed to the
  Atmosphere washing out far objects. That's why VFX starts there.
- **Seeded terrain.** Ridges and craters near camp vary, and the camera checks
  have to hold up. Check at least five seeds.
- **Streaming.** Terrain around the site and horizon on phones is unproven; the
  bounded stream request is the mitigation (verify).
- **Docs mismatch.** [DESIGN](../DESIGN.md) describes visible fog Part layers at
  the reveal edge, but [MapRevealSystem](../../src/server/Systems/MapRevealSystem.luau)
  appears to build only invisible colliders, and the visible boundary is the
  client's ground line (verify). If fog parts do exist, low shots 1–4 will show
  them.
- **Overlay naming.** Reusing `RaidCutsceneStore` for a non-raid scene is a small
  naming wart. Renaming it touches several files for no player gain, so leave it.
  Confirm at build that `RaidCutsceneController` doesn't reset the store while the
  intro owns it (verify).

## Decisions (approved 2026-10-30)

1. **Story sheet:** the six shots and four captions stand. Pacing gets judged in
   the timing pass.
2. **Streak colour:** green, like the raid landing.
3. **Party skip:** everyone connected must press, so a new player in a veteran
   party still sees it.
4. **Start gate:** one new packet and a wait of up to 6 s, so slow phones see
   the start.
5. **Score:** at first, a generated low drone. Replaced on 2026-10-31 by an
   AI-generated track for the ending, with its crescendo on the title.
6. **Audio quota:** complete Roblox ID verification for 100 uploads a month. The
   human does this; until then, the limit is 10 a month.
