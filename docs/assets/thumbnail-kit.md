# Thumbnail kit

One `.rbxm` of the game's core models and effects for the thumbnail artist
being hired. Asked for in chat on 2026-11-07: "only include 3d models, don't
include any scripts", and only "core ones that he'd like such as our shield
generator VFX, shield generator levels, fabricator, grinder, etc.". The agent
picked the list below.

## Build

1. With the game dev place (114300851838412) in **Edit**, not Play, run
   [build_thumbnail_kit.luau](../../tools/thumbnail-kit/build_thumbnail_kit.luau)
   through the Studio MCP `execute_luau`. It clones every source, cleans the
   copies, checks them, and leaves the result selected at
   `ServerStorage.100DaysMoon_ThumbnailKit`. Nothing else in the place changes.
2. In Studio's Explorer, right-click that folder and choose **Save to File**.
   Save it as `tmp/thumbnail-kit/100DaysMoon_ThumbnailKit.rbxm` (`tmp/` is
   gitignored).
3. Delete the folder from ServerStorage.

The save is manual because Studio can't write files, and on 2026-11-07 the
Studio MCP refused `HttpService` calls to `127.0.0.1` and `localhost` ("not in
the Assistant HTTP allowlist"). The localhost POST that saved
[ShieldCollapse.rbxm](shield-collapse.md) on 2026-10-25 no longer works.

Don't build it during a playtest. The running game resizes and hides the dome
and adds parts to the fabricator and grinder (seen in the Server DataModel,
2026-11-07).

## What's in it

The 2026-11-07 build has 1,621 instances: 640 MeshParts and 124
ParticleEmitters, with no scripts, sounds or prompts. It serializes to
2,484,274 bytes (script output).

| Folder | Contents | Source in the game place |
|---|---|---|
| `ShieldGenerator` | `ShieldGenerator_MK1`–`MK5`, `GeneratorFuelBurstVFX`, `ShieldDome`, `ShieldCollapseVFX` | `ServerStorage.Assets.HighFidelityPipeline`; `ReplicatedStorage.Shared.Assets.VFX.FuelAtt`; `Workspace.GameMap.ShieldVisual`; `VFX.ShieldCollapse` |
| `CampMachines` | `Fabricator`, `Grinder`, `SupplyCache` | `Workspace.GameMap.CraftArea`, `ServerStorage.Assets.Caches` |
| `Characters` | `Astronaut`, `Alien_Scythe`, `Alien_Brute`, `Alien_Lancer` | `StarterPlayer.StarterCharacter`; `ServerStorage.Assets.Enemies` (`SwordAlien`, `BruteAlien`, `RifleAlien`) |
| `Tools` | `Pickaxe_T1`–`T4`, `EnergyRifle`, `SpaceKnife`, `LunarBracelet_T1`–`T3` | `ServerStorage.Assets.ItemModels.Tools` |
| `Ores` | Coal, Iron, Silver, Gold, Bismuth, Lunacite, Crimsonite, Veridite and Rosalight, each with every node size, chunk, fragment and nugget or loose cluster | `ServerStorage.Assets.Resources` |
| `Vehicles` | `Shuttle_Selene12` | `ReplicatedStorage.Shared.Assets.Cinematics.RunIntro` |
| `RaidVFX` | `RaidLandingVFX`, `ExplosionVFX` | `ReplicatedStorage.Shared.Assets.VFX` |

- **The astronaut** is `StarterCharacter`, the suit that both players and
  rescued astronauts wear. `AstronautFactory.EnsureTemplate` prefers it over
  `RescueAstronautTemplate`.
- **Left out on purpose:** POIs, rocks and outcrops, food and other pickups,
  the cabin interior, and the shuttle's thruster and trail effects.
- **Layout:** each folder's items are packed into rows on the ground plane
  (Y = 0), starting at the origin, with gaps worked out from each item's
  bounds. The whole kit spans about 177 × 527 studs.

## What the script changes

- **Every item loses** scripts, sounds and audio objects, prompts, click and
  drag detectors, touch transmitters, remotes and bindables, keyframe
  sequences and pathfinding modifiers. Parts are unlocked.
- **Static models** (generators, machines, cache, tools, ores, shuttle):
  - invisible collision boxes, hitboxes, prompt anchors and roots are removed;
  - an invisible part is kept if it holds a light, an effect, a visible part
    or a bone, or if an effect points at it;
  - attributes and tags are removed, since they are install metadata;
  - every part is anchored, and the pivot sits at the base centre;
  - tools become plain Models.
- **Rigs** keep their joints, and only `HumanoidRootPart` is anchored, so they
  can be posed.
  - The aliens use Motor6Ds, rest in a T-pose, and their weapons are already
    welded to the arm or hand they spawn on.
  - The astronaut uses Motor6Ds and keeps its suit models, helmet lamp and
    "EMERGENCY" label.
- **Effects** keep their invisible parts and their attributes:
  - `VFXEmit` reads `EmitCount`, `EmitDelay`, `EmitDuration` and the tween
    timings from attributes ([VFXEmit](../systems/VFXEmit.md));
  - each effect's pivot is placed on the ground.

## Notes for the artist

- **Effects are mostly bursts.** Most emitters fire from code, so in the file
  they are disabled or have a zero `Rate`. To see one, enable it or use
  `Emit`; the `EmitCount` attribute gives the in-game count. `ShieldDome` has
  a few looping emitters that are on.
- **The dome's size.** In the game, the dome's centre sits on the ground at the
  generator, and the dome grows with the generator level (`ShieldGenerator.luau`
  `resizeShieldVisual`). The kit has the 75-stud dome from the edit place.
- **Asset access.** Meshes and textures load from uploaded assets. If a part
  shows up invisible for someone outside the group (751477154), that's an
  asset permission problem, not a broken file (verify).

## Sent copy (2026-11-07)

- **The file:** the human saved it as `Downloads\thumbnailAssets.rbxm`
  (1,840,220 bytes, 1,300 instances) and removed the `Tools` and `Ores`
  folders before saving. Everything else in the table is in it.
- **Checked:** a reader for the binary format (scratch, not kept) confirmed
  the characters' body parts are in the file at Transparency 0, with their
  mesh IDs and positions.
- **Bodies showed only joints in the lobby Studio window.** That window's
  asset downloads were stalled: its `ContentProvider` queue was stuck at 334,
  the generator and Lancer meshes reported `Failure`, and its log
  (`%LOCALAPPDATA%\Roblox\logs\…_Studio_AC894_last.log`) had about 290
  `HttpError: Timedout` lines since 21:30 UTC. A MeshPart whose mesh never loads draws as nothing, so
  only the joint and attachment gizmos show. The Game Studio window had the
  same meshes loaded (queue 0, `Success`). The fix is restarting Studio, not
  rebuilding the file.
