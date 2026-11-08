# Storyline and pre-raid story cutscenes

Status: **on hold**, still a draft. The human in chat on 2026-11-08: "Hold off on the
storyline / cutscene stuff for now." See the review notes before the Decisions table.

Requested in chat on 2026-11-08: "We also need some sort of storyline which means
cutscenes before raids."

## Goal

The run tells one story from landing to Day 100, and raids feel like chapters in it
rather than random waves. Story beats are short, skippable and readable on a phone.
They never slow down a crew that has already seen them.

## What exists

- **The intro script** ([run-intro-cutscene](run-intro-cutscene.md#voice-script-draft-for-approval)):
  - the shuttle *Selene 12* is sent because "the signals from the basin haven't stopped";
  - a relief ship reaches the crew "in 100 days";
  - the shuttle is shot down, and Control's radio cuts out ("Selene 12, respond").
- **Captions:** speaker colours and a typewriter reveal
  ([RunIntroCaption](../../src/shared/Modules/RunIntroCaption.luau),
  `HUDConfig.RUN_INTRO.CAPTION_*`). Voices were dropped on 2026-11-05, so captions only.
- **Every raid already opens with a server-timed landing shot**, 8.6 s long
  ([RaidCutsceneSystem](../systems/RaidCutsceneSystem.md),
  [RaidCutsceneTimeline](../../src/shared/Modules/RaidCutsceneTimeline.luau)). Players are
  locked and the camera is leased.
- **Raids come every 2 normal days**, from Day 3, and difficulty tiers change on Days 3,
  7, 10, 20, 35, 50, 70, 85 and 95 (`RAIDS.SCHEDULE`, [RaidDirector](../systems/RaidDirector.md)).
- **First contact's prelude** has a screech, radio interference and a distant silhouette
  ([FirstContactPreludeSystem](../systems/FirstContactPreludeSystem.md)).
- **The world has five regions,** unlocked by generator level: Landing Basin, Ejecta
  Fields, Fracture Belt, Shattered Highlands, and Deep Frontier / Crimson Anomaly
  ([DESIGN](../DESIGN.md#world-geography-and-generator-reveals)).

## The story (draft, for approval)

Control lost the crew at the crash. The aliens aren't random raiders. They guard the
source of "the signal": the Crimson Anomaly at the edge of the map. The deeper the crew
pushes (generator levels), the harder the aliens push back. The relief ship is the
countdown.

| When | Beat | Lines (captions; speaker in caps) |
|---|---|---|
| Day 3 raid (first recurring) | Control is back | CONTROL: "Selene 12, this is Control. We have your shield on scope." / CONTROL: "Keep it powered. Relief is 97 days out." / CONTROL: "Movement near your camp… they're testing you." |
| Day 7 raid | Scouts become probes | CONTROL: "More of them this time. They're learning where you are." |
| Day 11 raid (day-10 tier) | The signal | CONTROL: "That signal from the basin just doubled." / CONTROL: "Whatever's sending it knows you're there." |
| Day 21 raid (day-20 tier, first Rifle Aliens) | They arm up | CONTROL: "Heat signatures… they're carrying weapons now." / CONTROL: "Those ones shoot. Stay near the dome." |
| Day 35 raid (first Brute) | Something big | CONTROL: "Large contact inbound. Bigger than anything we've seen." |
| Day 51 raid (day-50 tier) | Halfway | CONTROL: "Halfway, Selene 12. The relief ship has launched." / CONTROL: "We traced the signal. It's coming from the red crater." |
| Day 71 raid (day-70 tier) | Red alert | CONTROL: "They're pulling everything toward your camp." |
| Day 85 raid (day-85 tier) | Final approach | CONTROL: "Fifteen days. Relief has you on long-range." |
| Day 95 raid (day-95 tier) | Last stand | CONTROL: "Five days. Hold the line, Selene 12." |

Optional beats with no raid attached (decision 3), as a radio caption only with no
camera: when a generator level reveals a new region (one line each, e.g. "Ejecta Fields
are open. Watch for silver."), and the first astronaut rescue ("They're from Selene 11.
We lost them a year ago.").

## What players see

- **Story raid** (only the rows above): the screen fades as now, then a short story shot
  plays before the existing landing shot:
  - shot A (3–4 s): a slow push on the sky above the raid front, with the existing alien
    silhouette or glow;
  - two or three radio captions in the intro's caption style, with the squelch cue.

  Then the normal landing shot plays. That adds 5–8 s, set by the caption lengths.
- **Ordinary raid:** unchanged, just the 8.6 s landing shot.
- **Skip:** a Skip button (touch) or key (desktop) skips the story part for that player
  only. The landing shot still plays for everyone, because gameplay timing is
  server-owned. A story beat a player has seen before (saved) shows only its first
  caption.
- **Late joiners:** they seek into the shot by server time, as the landing shot does now.

## Server and client split

- **Server:** RaidDirector picks the story beat for the raid number or tier from config,
  and the publisher adds `StoryBeatId` and a `StoryEndAt` deadline to
  `Workspace.Runtime.RaidCutsceneState`. The gameplay deadline moves back by the story
  length. Players stay locked and protected, as they are during the landing shot.
- **Client:** `RaidCutsceneController` plays shot A and the captions from config when
  `StoryBeatId` is set, using the existing camera, visibility leases and caption module.

## Remotes and validation

- No new remote for playback. State is replicated through the existing owned state root.
- **Skip is local:** it ends the local story shot early and changes no server timing.
- **Seen beats:** reuse the tutorial command path (`TutorialCommand`) with a new action,
  `MarkStoryBeatSeen {beatId}`. The server accepts only a known beat ID whose raid has
  actually started this run, rate-limited by the existing command cooldown.

## Data saved

A set of seen story beat IDs, as bits in the existing tutorial observation mask or a
small new profile array **(decide; datastore change, needs approval)**. Only used to
shorten repeat beats.

## Config keys (new `RAIDS.STORY`)

- `BEATS`: beat ID → raid tier ID or day, shot A framing offsets, and lines.
- `REPEAT_LINES` (1).
- `SHOT_A_SECONDS`, `CAPTION_GAP_SECONDS`, `MAX_STORY_SECONDS` (10).
- `REGION_LINES` and `RESCUE_LINE` for the optional beats.

## Acceptance (Studio, phone, tablet and desktop)

1. `JumpToDay:3` then `StartRaid`: the Day 3 beat plays its captions, then the normal
   landing, and enemies spawn only after both.
2. An ordinary raid (Day 5) plays no story shot.
3. Skip ends the local story shot. The other client still sees it, and the raid starts
   on the server's clock.
4. A second run: seen beats show only their first line.
5. Captions fit in three rows on phone width.
6. Reduced motion: shot A is a still frame.
7. No console errors or warnings.

## Review notes (2026-11-08, not applied yet)

From the spec review in chat on 2026-11-08. Apply these before asking for approval
again:

- **Skip and repeat beats save no time.** The server keeps players locked until
  `StoryEndAt`, so a player who skips, or who sees only the first line of a repeat beat,
  waits on a still shot. That breaks the goal of never slowing down a crew that has seen
  a beat. Proposed fix:
  - the server uses the short length when every player in the server has seen the beat;
  - it ends the story early when every player presses Skip. That's a new `SkipStory`
    action on `TutorialCommand`, accepted only inside the story window and once per
    player.
- **The Day 51 line contradicts Day 3.** On Day 3 Control says "Relief is 97 days out",
  so on Day 51 "The relief ship has launched" doesn't fit. Proposed line: "Halfway,
  Selene 12. Relief is right on schedule."
- **Saving seen beats:** use bits in the existing tutorial mask rather than a new profile
  array, if it has 9 bits free **(verify)**.

## Decisions

| # | Question | Recommendation |
|---|---|---|
| 1 | The story premise and lines **(decide)** | Approve or edit the table above. The lines are easy to change in config. |
| 2 | Story on every raid or only milestones | Milestones only (9 beats over 100 days). Every 2 days would get old fast. |
| 3 | Radio lines on region reveals and the first rescue | Yes, captions only, with no camera takeover. |
| 4 | New art (an alien mothership, a commander model) | Not now. Shot A uses the sky, the existing silhouette and the drop glow. A mothership could come later with its own asset brief. |
| 5 | Victory cutscene on Day 100 (the relief ship lands) | Worth doing, but as its own spec after this one. |
| 6 | Saving seen beats | Store them, so repeat runs get one line, not three. |
