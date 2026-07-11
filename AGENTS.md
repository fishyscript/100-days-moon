# 100 Days on the Moon — Agent Conventions

Read this before writing any code. These rules are not suggestions.
Game design reference: [docs/DESIGN.md](docs/DESIGN.md) — read it before
building anything gameplay-related.

## What this project is

A Roblox survival game (genre successor to *99 Nights in the Forest*): players
mine ore on the Moon to fuel a shield generator, manage personal oxygen,
rescue astronauts, survive alien raids, and win by reaching day 100.
Two places in one experience: **lobby** (parties, shops, queue) and **game**
(the survival run). Mobile is the first-class platform.

## Repository layout

| Path | Syncs to | Purpose |
|------|----------|---------|
| `src/shared/Config/` | ReplicatedStorage.Shared.Config | All tunable constants (GameConfig). No magic numbers anywhere else. |
| `src/shared/Modules/` | ReplicatedStorage.Shared.Modules | Pure utility modules usable by both sides. |
| `src/server/Systems/` | ServerScriptService.Server.Systems | One ModuleScript per game system (DayCycle, OreSpawner, Oxygen, Shield...). Auto-loaded by the bootstrap: optional `Init()` then optional `Start()`. |
| `src/server/Data/` | ServerScriptService.Server.Data | Player data / persistence layer. |
| `src/client/Controllers/` | StarterPlayerScripts.Client.Controllers | One ModuleScript per client concern (input, HUD, camera). Same Init/Start pattern. |
| `src/studio-ui/` | Explicit StarterGui script paths | Repo-owned scripts attached to Studio-authored UI. Keep `$ignoreUnknownInstances` on mapped UI ancestors so Rojo never removes authored descendants. |
| `src/lobby/` | (lobby place) | Lobby-only server/client code. `lobby.project.json`. |
| `Packages/` | ReplicatedStorage.Packages | Wally-installed dependencies. Never edit by hand; never commit. |

`default.project.json` = game place. `lobby.project.json` = lobby place.

## Hard rules

1. **The repo is the source of truth for all scripts.** Never edit script
   source through Studio or the Studio MCP — Rojo sync will overwrite it.
   MCP is for playtesting, reading output, inspecting instances, and
   non-script instance work only.
2. **Never trust the client.** Every RemoteEvent/RemoteFunction handler
   validates on the server: sender owns the thing, target is in range,
   cooldown respected, quantities sane. Assume exploiters fire remotes
   directly with hostile arguments.
3. **`--!strict` at the top of every file.** Fix type errors; do not delete
   the directive.
4. **All balance constants go in `GameConfig`** — never inline numbers for
   rates, radii, durations, or costs.
5. **Mobile first.** Any UI or input work must function on touch before it
   is considered done.
6. **Small diffs.** One system or one fix per change. The human reviews
   every diff before commit; write code to be reviewed.
7. **No per-frame allocations or expensive work in RunService callbacks**
   without justification in a comment.

## Patterns

- Systems/Controllers return a table with optional `Init()` (setup,
  synchronous, runs first) and optional `Start()` (loops, spawned in its
  own thread). See `src/server/Systems/DayCycle.luau` for the reference
  example.
- Format with StyLua (`stylua src`) before committing.
