# 100 Days on the Moon

Roblox survival game — mine ore, fuel the shield generator, manage oxygen,
survive 100 days. Two places: lobby + game.

Conventions and architecture rules: see [AGENTS.md](AGENTS.md).

## Setup (new machine)

```bash
rokit install        # installs pinned tool versions (rojo, wally, stylua)
wally install        # creates Packages/ from wally.toml
```

## Daily workflow

```bash
rojo serve                        # serve the GAME place (default.project.json)
rojo serve lobby.project.json     # or serve the LOBBY place
```

Then in Studio: Plugins → Rojo → Connect. Edit code in `src/`, it syncs live.

Format before committing:

```bash
stylua src
```

Studio-authored gameplay item templates are documented in
[`docs/ITEM_MODELS.md`](docs/ITEM_MODELS.md).
Temporary raid presentation assets and their final replacement checklist are
documented in
[`docs/RAID_TEMPORARY_ASSETS.md`](docs/RAID_TEMPORARY_ASSETS.md).

## Structure

```
src/
  shared/    → ReplicatedStorage.Shared   (Config, Modules — both places)
  server/    → ServerScriptService.Server (Systems/, Data/ — game place)
  client/    → StarterPlayerScripts.Client (Controllers/ — game place)
  lobby/     → lobby place server/client code
Packages/    → wally dependencies (generated, not committed)
```
