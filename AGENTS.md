# 100 Days on the Moon — Agent Rules

Rules for every AI agent working in this repo (Claude Code, Codex). Read
this whole file at the start of each session.

## Read first

1. The last few entries of [docs/session-log.md](docs/session-log.md) —
   where the previous session stopped and what's next.
2. [docs/00-index.md](docs/00-index.md) — map of all project docs.
3. The `docs/systems/` note for the system you are touching.
4. [docs/DESIGN.md](docs/DESIGN.md) before any gameplay work.
5. For "where is X" or "what calls Y", run `graphify query "<question>"`
   before grepping. The graph covers `src/` only.

## The game

Roblox survival game. Players mine ore on the Moon to fuel a shield
generator, manage personal oxygen, rescue astronauts, survive alien raids,
and win by reaching day 100. Two places in one experience: **lobby**
(parties, shops, queue) and **game** (the survival run). Mobile is the main
platform.

## Repo map

| Path | What it is |
|------|------------|
| `src/server/Systems/` | One module per server game system. |
| `src/client/Controllers/` | One module per client concern (input, HUD, camera, presentation). |
| `src/shared/Config/` | Tunable constants (`GameConfig` and friends). |
| `src/shared/Modules/` | Pure rules and utilities shared by both sides. |
| `src/shared/UI/` | Shared UI code. |
| `src/studio-ui/` | Scripts attached to Studio-authored UI. |
| `src/lobby/` | Lobby-place server and client code. |
| `src/server-shared/` | Code used by both places' servers (player data, vendored ProfileStore). |
| `assets/` | Blender and FBX sources (Git LFS), audio, concept art. |
| `tools/` | Build, import and test scripts. |
| `docs/` | Obsidian vault of project knowledge. |

`default.project.json` builds the game place; `lobby.project.json` the
lobby place. `Packages/` comes from `wally install`; never edit it.

## Commands

```bash
rokit install                   # pinned rojo, wally, stylua
wally install                   # creates Packages/
rojo serve                      # game place
rojo serve lobby.project.json   # lobby place
stylua src                      # format before every commit
node tools/expedition-integration/run-rules-tests.mjs   # shared rules tests
python -B tools/audio/generate_sfx.py --dry-run          # sound-effect takes (needs ELEVENLABS_API_KEY)
```

## Hard rules

1. **Scripts are edited only as files in `src/`.** Never change script
   source through Studio or a Studio MCP; Rojo overwrites it on the next
   sync.
2. **Work in the dev place only**, never the published place with live
   DataStores. `execute_luau` and Blender Python run whatever you write.
3. **The server is authoritative.** Every remote handler validates sender,
   ownership, range, cooldown and quantities. Treat every client argument
   as hostile, including NaN, wrong types and spoofed instances.
4. **`--!strict` in every Luau file**, with typed function signatures. Fix
   type errors instead of loosening types.
5. **Tunable numbers live in `src/shared/Config/`**: rates, radii,
   durations, costs. No magic numbers in systems or controllers.
6. **Mobile first.** Anything players touch must work on a phone before
   it is done.
7. **No per-frame allocations or expensive work in RunService callbacks**
   unless a comment explains why it is needed.
8. **No new dependencies** without asking.
9. **Commit finished work yourself; don't push unless the human asks.**
   One focused commit per change, after it passes its tests and review.
   Never commit raw transcripts, secrets or `Packages/`.

## Two Studio MCP servers

Both are registered. Use **`Roblox_Studio`** (official) by default: it
handles playtests, console output, screenshots, input simulation, asset
insertion and mesh generation. Use **`robloxstudio`** (community) only for
work that needs its extra tools, such as building UI trees in Studio. Never
use either to edit script source.

### Studio debug hook

To get a dev-place Play session past the opening, or to a day or raid, use
[StudioDebugHook](docs/systems/StudioDebugHook.md). Command-bar module
copies don't share the running server's state. Set `StudioFastMode=true`
before Play. Then, from the server context, set `StudioDebugCommand`:
`SkipOpening`, `SkipOpening:RestoreGenerator`, `EndDay`, `JumpToDay:<n>`,
`StartRaid[:<index>]`, `DeliverCoal[:<n>]`, `AddFuel:<n>`, `SetFuel:<percent>` (sets the current
level's bar; 0 needs a restart), `UseHeldTool` (swings the hammer or uses the scanner in the first
player's hotbar), `DeliverFuel`, `DrainShield` (destroys the
generator: Life Support Critical), `RepairGenerator:<seconds>`, `CraftAndUse:<recipe index>`
(crafts and uses an upgrade output, or picks up a held tool, e.g. `12` for the Repair Hammer), `OpenFabricator` (opens a
real fabricator session; prompts never show on a locked screen), `OpenCache`, `MeteorShower`
(starts a meteor shower now, skipping the schedule), `StartBeacon` (switches on the Signal Beacon
nearest the first player, skipping reachability, and stands them in its ring), `CompleteBeacon`
(forces the active beacon's success), `OccupyNearestRock` (marks the ore rock nearest the first
player as hiding a Burrower, at any level and with the flag off), `TriggerBurrower` (the first
pickaxe hit on the nearest occupied rock), `BurrowerStatus`, `GoToSite:<POIId>` (stands the first
player just outside the first site of that type), `NestStatus`, `WakeNest` (wakes the Alien Nest's
buried guards), `DestroyNestCore` (kills the Nest's core through the real damage path),
`HitNestCore` (one 1-point hit on the core as the first player: the wake and the chase),
`LavaTubeStatus` (the Lava Tube's rocks, which one hides a Burrower, its cache and each player's
air pocket), `SkipIntro` or `IndexStatus`. Poll `StudioDebugRevision`,
`StudioDebugStatus` and `StudioDebugDetail` for the result.

## How work flows

1. **Spec.** Any feature bigger than a bug fix starts as
   `docs/specs/<feature>.md`: goal, server/client split, remotes and their
   validation, data saved, config keys, and playtest acceptance checks
   (including touch). Wait for approval before coding.
2. **Build** in small, reviewable steps. One system or one fix per change.
3. **Test.** Run the rules tests if you touched shared rules. Playtest
   through the Studio MCP, read the console and fix every error and
   warning you caused.
4. **Review.** A separate reviewer checks the diff, sized to the risk (none,
   quick or full; see `CLAUDE.md`); fix what it finds.
5. **Close out.** Update the `docs/systems/` note for what changed, append
   to [docs/session-log.md](docs/session-log.md) (date, agent, what changed,
   open issues), run `stylua src`, then commit.

## Wrapping up a session

When the human says "wrap up" (or runs `/wrap-up`), even mid-task:

1. Update the `docs/systems/` note for every system touched this session.
2. Append a session-log entry: date, agent, what changed, **status**
   (done, or exactly where unfinished work stands), **next steps**, and
   open questions. Write it so a fresh session can continue from it alone.
3. Run `stylua src` if any Luau changed.
4. Commit. Unfinished work gets a `WIP:` prefix in the commit message.

## UI

A UI artist designs and builds the screens. Agents do not redesign
layouts, colors or art. Agents do add motion and polish:

- Tweens for opening, closing, hover, press and value changes, using
  `TweenService`. Keep durations and easing styles in config.
- Short and readable: about 0.1–0.3 s for feedback, never blocking input.
- Respect the existing layout; animate properties, don't restructure the
  artist's hierarchy.
- Check every change on phone, tablet and desktop sizes with Studio
  screenshots.

## VFX and animation

Load the [roblox-vfx-animation](.claude/skills/roblox-vfx-animation/SKILL.md)
skill for any effect or animation, then its
[PROJECT.md](.claude/skills/roblox-vfx-animation/PROJECT.md), which
overrides the skill's paths and install steps for this repo. Effects play
through `Shared.Modules.VFXEmit`; templates live in
`ReplicatedStorage.Shared.Assets.VFX`. See
[VFXEmit](docs/systems/VFXEmit.md).

## Sound effects

Load the [sound-effects](.claude/skills/sound-effects/SKILL.md) skill to
make or replace a sound effect. Sounds are generated with ElevenLabs from
[assets/audio/sfx/manifest.json](assets/audio/sfx/manifest.json) by
`tools/audio/generate_sfx.py`. The human picks a take by ear, and the
chosen take is uploaded with
`tools/model-install/upload_fbx_open_cloud.py --audio`. The
`ELEVENLABS_API_KEY` lives only in the human's user environment, never in
chat, files or a `.env`, so don't run the ElevenLabs CLI's `onboard init`.
See [docs/assets/sound-effects.md](docs/assets/sound-effects.md).

## Assets

- `.blend`, `.fbx` and `.glb` are stored in Git LFS.
- Each model, rig or animation set gets a brief in `docs/assets/`, with its
  uploaded asset ID once it is in Studio.
- Agents do well on hard-surface and modular pieces; organic and hero
  models need a manual pass.

## Docs rules

- Every claim in `docs/` cites its source: a file path, commit, spec or
  chat transcript.
- Mark anything unconfirmed `(verify)`.
- Raw chat history lives outside the repo in `C:\Users\sreek\AI-Archive`.
  Never copy raw transcripts or secrets into the repo.
