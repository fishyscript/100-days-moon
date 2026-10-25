# 100 Days on the Moon: how this skill runs here

Read this right after `SKILL.md`, before `references/tools.md`. Where this
file and the skill disagree, this file wins: the repo's `AGENTS.md` hard
rules come first.

Vendored from https://github.com/adnvli/vfxskill at `f17b9a6` (MIT, see
`LICENSE`). Keep upstream files unedited apart from the pointer in
`SKILL.md`, so a later update is a plain copy.

## 1. Paths

| The skill says | In this project |
| --- | --- |
| `game.ReplicatedStorage.VFX.Emit` | `game.ReplicatedStorage.Shared.Modules.VFXEmit` |
| `game.ReplicatedStorage.VFX.Build` | `game.ReplicatedStorage.Shared.Modules.VFXBuild` |
| `game.ReplicatedStorage.VFX.Capture` | `game.ReplicatedStorage.Shared.Modules.VFXCapture` |
| `game.ReplicatedStorage.VFX.<Effect>` (templates) | `game.ReplicatedStorage.Shared.Assets.VFX.<Effect>` |
| `templates/vfx/*.lua` | Upstream reference only. The ports are `src/shared/Modules/VFX*.luau`. |

`Shared.Assets.VFX` is where the existing authored effects already live
(fuel burst, mining hit, ranged explosion). `Shared` keeps unknown
instances, so Rojo leaves templates built there alone. If `Assets` or
`VFX` is missing, create the Folder first; `Build.run` only creates the
effect's own Model.

## 2. Never install or edit the modules through the MCP

Skip "Installing the player, builder and capture modules" in `tools.md`.
Setting a ModuleScript's `Source` through `execute_luau` or `multi_edit`
breaks hard rule 1.

- The three modules come from Rojo. If they are missing in Studio, Rojo is
  not serving a branch that has them: tell the user, don't create them.
- Rojo serves the primary checkout (`C:\Users\sreek\100-days-moon`), not a
  worktree. A module change made in a worktree reaches Studio only after
  the user OKs applying it there.
- To change how effects play, edit `src/shared/Modules/VFXEmit.luau` in the
  repo (`--!strict`, StyLua, `luau-lsp analyze`), then wait for Rojo.
- Edit mode keeps a module's first `require` result for the session. After
  Rojo pushes a change, require a fresh copy in the capture calls:
  `require(game.ReplicatedStorage.Shared.Modules.VFXEmit:Clone())`.
  `VFXCapture` keeps its state in `Workspace._VFXCapture`, so a cloned
  copy still steps a capture another call started.
- The cache also holds the modules VFXEmit requires. After Rojo pushes a
  `GameConfig` change, edit mode keeps the old config until the place is
  reopened (seen 2026-10-25: `VFX_EMIT` missing in edit mode while the
  synced source had it). Ask the user to reopen the place before
  edit-mode captures; a playtest always loads fresh code.

Effect templates, preview markers and textures are instances, not
scripts: building and tuning them with `execute_luau` and `VFXBuild` is
fine.

## 3. Show one beat before building the rest

The user wants a sample and a verdict before a whole asset gets built.
For an effect: write the design (the move, about five colours, the dark
layers, the beats and their times), build the first beat, capture it from
the close and player views, and show those frames. Build the remaining
beats after they agree.

## 4. Looking at it

- `screen_capture` times out while the PC is locked or Studio is
  minimized. When it does, stop the capture loop, don't call the effect
  done, and mark the look `(verify)` for the user.
- Read the place's bloom before choosing Brightness: `Lighting.Bloom`
  (`WorldLightingConfig`), plus `Lighting.RaidBloom` while a raid runs.
- The Moon is a black sky over a pale regolith floor. Ground impacts and
  dust need their darks (`vfx-design.md` section 3); sky-side effects
  already have a dark backing.
- Particle `Acceleration` ignores `Workspace.Gravity` and this game's low
  gravity. The references' debris fall (-15 to -27) is an Earth feel. Ask
  the user how heavy Moon debris and dust should read before settling it.
- Mobile first: the engine guide caps emission near 100 particles a second
  on mobile (`vfx-craft.md` section 5). A one-off hit can burst past that
  for a moment; anything always-on or frequent can't. The final look on a
  phone is a `(verify)` for the user unless you saw it there.

## 5. Wiring an effect into gameplay

- Building and tuning a template is art work. Wiring it into gameplay (a
  new packet, controller or config table) is a feature: write
  `docs/specs/<feature>.md` and wait for approval, as `AGENTS.md` says.
- Play effects on clients from a controller in `src/client/Controllers`
  (`Init`/`Start`), with `VFXEmit.play(template, cframe)`.
- The server says something happened through a `Network.Packets` (ByteNet)
  packet carrying the effect name and a position, like
  `GeneratorFuelBurst`. Don't add a raw `UnreliableRemoteEvent`. Damage,
  rewards and state never wait on an effect.
- Tunables the code reads (pool sizes, view distances, emit caps) go in a
  `GameConfig` `PRESENTATION` table. Per-layer look values (colours,
  sizes, lifetimes, `EmitDelay`) stay on the template instances.
- `VFXEmit` scales every `EmitCount` burst through
  `GraphicsQuality.ScaleParticleCount` on a running client, so Performance
  Mode applies. Edit-mode captures play full counts.
- Effects that fire constantly (footsteps, mining hits, shots) are pooled,
  like `MiningPresentationController` and `RangedExplosionController`.
  `VFXEmit.play` clones each time, which suits occasional effects.

## 6. Textures, meshes and uploads

- Blender runs headless:
  `"C:\Program Files\Blender Foundation\Blender 4.4\blender.exe" -b --factory-startup --python <SKILL_DIR>\scripts\blender_job.py -- job.py tmp\vfx\<Effect>`.
  The live Blender MCP is for looking only; never call
  `read_factory_settings` through it.
- Scratch output goes in `tmp/vfx/<Effect>/` (git-ignored). Once a
  texture is settled, keep its `job.py` and final PNGs in
  `assets/vfx/<Effect>/` so it can be redrawn.
- Preview with `node <SKILL_DIR>/scripts/texture-tool.mjs preview` before
  any upload.
- Uploads belong to the group that owns the place (`game.CreatorId`,
  751477154 as of 2026-10-24). The user
  runs them in their own terminal with `ROBLOX_API_KEY` and
  `ROBLOX_GROUP_ID=751477154` set; never ask for the key in chat. Say how
  many files you will upload first. Meshes can also go through
  `tools/model-install/upload_fbx_open_cloud.py`; Studio's
  `CreateAssetAsync` is not available.
- Replace every `rbxasset://textures/vfx-preview/` address with its
  `rbxassetid://` before calling an effect done.
- Each uploaded texture set or mesh gets a brief in `docs/assets/` with
  its asset IDs. `.glb` and `.blend` files go through Git LFS.

## 7. Animations

- `animate.mjs --out` registers its preview with
  `AnimationClipProvider:RegisterAnimationClip`, which is untested from
  this project's Studio command context. If it fails, register with
  `KeyframeSequenceProvider:RegisterKeyframeSequence` instead.
- Publishing goes through `upload_fbx_open_cloud.py --animations` (see
  `tools/model-install/README.md`), so the clip belongs to the group.
