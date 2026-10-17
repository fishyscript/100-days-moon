# CampPresentationSystem

## Purpose

Presents the authored onboarding camp's power, weapon and first-raid progress through effect groups, lights, audio and a blast door. See [opening QA/history](../OnboardingCombatQA.md) and [CampConstructionSystem](CampConstructionSystem.md) for the separate construction reveal. Source: [CampPresentationSystem](../../src/server/Systems/CampPresentationSystem.luau).

## Code

[CampPresentationSystem](../../src/server/Systems/CampPresentationSystem.luau) binds `GameMap.OnboardingSet` when present and validates anchored, script-free authored descendants plus required folders/anchors/sounds. It captures group state, toggles effects/parts, flickers emergency lights, starts/stops alarm/hum, and tweens the blast door. Shield startup audio is resolved separately and reconciled on power/level changes, including when the optional authored camp is absent.

[CampPresentationRules](../../src/shared/Modules/CampPresentationRules.luau) resolves `Offline` without active shield, otherwise `Clear` after first raid clear, `Armed` after a party weapon is secured, or `Online`. It selects group activation, emergency alarm/flicker, powered hum, blast-door opening and startup-audio conditions.

## Remotes and data

No direct remote/save write. The system reads shield callbacks, raid state/number Workspace attributes and players' hotbar item attributes; it latches a weapon when a configured ground-tool definition has `isWeapon`, and latches raid one clearance. Both latches reset when `RunState` changes to `Active`. The authored camp publishes `CampPresentationState`, and the blast door publishes its configured open attribute. Sources: [system](../../src/server/Systems/CampPresentationSystem.luau) and [rules](../../src/shared/Modules/CampPresentationRules.luau).

## Config

`ONBOARDING_CAMP` supplies root/group/anchor/sound names, state attribute, emergency flicker pattern/interval and blast-door offset/tween/easing/open attribute. Audio reads `AUDIO.ONBOARDING_V2` alarm/hum definitions and `AUDIO.SHIELD` startup folder/name. Progress reads `RAIDS.ATTRIBUTES/STATES`, `LOADOUT.HOTBAR_SIZE` and `GROUND_TOOLS` weapon definitions. Sources: [GameConfig](../../src/shared/Config/GameConfig.luau) and [CampPresentationSystem](../../src/server/Systems/CampPresentationSystem.luau).

## Known issues

- Missing `OnboardingSet` returns without binding camp effects; malformed present assets error. Verify the current authored set and sound permissions in Studio. Source: [configureAuthoredCamp](../../src/server/Systems/CampPresentationSystem.luau).
- (verify) Power/weapon/raid transitions, startup audio overlap and blast-door movement need gameplay/audio acceptance. This note is source inspection only.
