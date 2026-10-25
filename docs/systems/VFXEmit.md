# VFXEmit (effect player and VFX workflow)

## Purpose and code

[VFXEmit](../../src/shared/Modules/VFXEmit.luau) plays effects authored as
instances with attributes (`EmitCount`, `EmitDelay`, `EmitDuration`,
`Start`/`End` mesh motion, `EffectDuration`), the convention VFX Editor,
VFX Forge and the agent VFX skill share. `VFXEmit.play(template, cframe)`
clones a template and destroys the copy when its last particle is gone;
`VFXEmit.emit(root)` plays effects already in place and restores them. The
returned handle has `freeze(seconds)` (hitstop), `setTimeScale(scale)`
(slow motion), `stop()`, `time`, `finished` and `root`. Each live handle
holds one Heartbeat connection that compacts its schedule in place.
Sources: [module](../../src/shared/Modules/VFXEmit.luau),
[skill reference](../../.claude/skills/roblox-vfx-animation/references/vfx-craft.md).

On a running client, burst counts go through
[GraphicsQuality](../../src/shared/Modules/GraphicsQuality.luau)
`ScaleParticleCount`, so Performance Mode applies. Edit-mode previews play
full counts. Safety caps (`MAX_EMIT_COUNT` 500, `MAX_EFFECT_SECONDS` 30)
and the mesh default duration are `GameConfig.VFX_EMIT`. Source:
[GameConfig](../../src/shared/Config/GameConfig.luau).

Templates live in `ReplicatedStorage.Shared.Assets.VFX`, beside the
existing fuel-burst, mining-hit and explosion attachments; they are
Studio-authored and kept by `Shared`'s `$ignoreUnknownInstances`. Sources:
[default.project.json](../../default.project.json),
[GeneratorFuelVfxController](../../src/client/Controllers/GeneratorFuelVfxController.luau).
The first game use is the once-per-raid landing in
[RaidPresentationController](../../src/client/Controllers/RaidPresentationController.luau):
it starts the `RaidLanding` Model at the drop timestamp minus its `ImpactTime`,
tracks the returned handle until `onDone`, and stops it on raid cleanup or
run cancellation. Missing or late landings fall back to the existing group
drop effect. Other VFX controllers keep their pooled emitters. Sources:
[raid system note](RaidDirector.md#raid-landing-presentation-2026-10-25),
[approved wiring spec](../specs/raid-landing-fx.md).
The authored template and full-speed timing/settings/mobile behavior remain
Studio checks (verify).

The second game use is shield collapse in [ShieldPowerFxController](../../src/client/Controllers/ShieldPowerFxController.luau), which prepares a scaled clone at the marker's falling edge and plays it through `VFXEmit` (native timing, placement and phone behavior: verify).

## Studio-only tools

[VFXBuild](../../src/shared/Modules/VFXBuild.luau) builds instances from
the skill's JSON steps in one undo step.
[VFXCapture](../../src/shared/Modules/VFXCapture.luau) holds a playing
handle at chosen effect times so `screen_capture` can see each moment.
Both are for edit-mode `execute_luau` calls; game code never requires them.

## Agent workflow

VFX and animation work follows the vendored skill
[roblox-vfx-animation](../../.claude/skills/roblox-vfx-animation/SKILL.md)
(upstream https://github.com/adnvli/vfxskill at `f17b9a6`, MIT) and its
project overrides in
[PROJECT.md](../../.claude/skills/roblox-vfx-animation/PROJECT.md): module
paths, no module installs through the MCP, one beat shown before the rest,
bloom and low-gravity notes, uploads through the group key.

## Checks and known issues

- The port fixes three upstream bugs found in Codex review and reproduced
  offline against `templates/vfx/emit.lua`: a mesh's `Start` stayed visible
  after its motion when `End` was not fully transparent (tracks now run
  before events); in-place plays never restored `SpecialMesh.Scale`; and
  `MAX_EFFECT_SECONDS` did not stop an effect with work still scheduled (it
  is now a hard deadline). A callback that stops the handle also ends the
  current step, so nothing overwrites the restored state.
- The three modules pass `luau-lsp analyze` (1.68.1, Roblox definitions)
  and StyLua. An offline harness with Instance and Heartbeat doubles
  passed 28 checks on VFXEmit: delays, bursts, streams, light fade,
  freeze/time scale, trail lifetime cap, mesh motion, restore, stop inside
  a callback, the deadline and finish (2026-10-25, scratch; not in the
  repo).
- (verify) Not yet run in Studio: the modules reach Studio only when this
  branch is served from the primary checkout.
- (verify) `animate.mjs` previews use
  `AnimationClipProvider:RegisterAnimationClip`, untested from this
  project's command context.
