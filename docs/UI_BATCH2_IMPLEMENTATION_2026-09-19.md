# Game HUD batch 2 implementation — September 19

Implemented the four approved Figma families: hotbar/bracelet, cursor control, mobile contextual actions, and compact action hints. Fourteen PNG icons were exported from the approved Figma components and uploaded through Moon Game Studio. Asset files and IDs are in `assets/ui/game-hud-batch2`.

## Structure and behavior

- `GameConfig.HUD.CONTROLS` owns asset IDs and major control dimensions. Existing lunar palette/fonts are reused.
- `LunarControls` handles native shells, labels, icons, hotbar states, capacity fills and responsive layout. Existing HotbarController and InteractionController still own equip and action dispatch; no remote protocol or server gameplay changes.
- `HUDControlRules` computes capacity fractions. The meter always has five tracks, supports partial fill, and turns amber at full capacity. Exact count remains separate.
- `MobileActionButton` preserves lifecycle, touch visibility and input handling, with a 96px contextual action and 64px secondary actions positioned around Roblox's jump control. Store/drop retain their original DragControls hierarchy because melee/ranged initialization uses its button templates. That container is transparent and unclipped.
- The React `DropActionHint` portals into a dock under the actual hotbar, inheriting position and visibility. It displays the configured drop key/gamepad glyph or RMB with short action text. Store/eat/pickup prompts are reduced to short key/action copy.
- Compact slots use a selected-item caption above the row. Small phones use 48×58 targets; larger touch layouts use 56×64; desktop uses 88×96, switching to compact controls on narrow windows. Portrait leaves 22px between the hotbar and primary action in the tested iPhone 7 layout.
- Fabricator, generator, radial vitals and lobby presentation were not restyled. The two shared source modules/config additions are present in both places through existing Rojo mappings.

## Verification

- Game place `114300851838412` and lobby `92212675925524` identified through Studio MCP. Unrelated FAB Studio was not touched.
- Ten source files synced to `C:/Users/sreek/100-days-moon` using pre-write hashes; Studio source readback confirmed final changes in Game and shared modules in lobby.
- Both Rojo builds pass. StyLua check passes on all ten files. Scoped Luau analysis has 27 distinct pre-existing diagnostics and **zero added diagnostics**, compared with task-start source snapshots. This is not a claim that the entire repository typechecks cleanly.
- Pure capacity checks pass for empty, overfull, invalid capacity, equivalent upgraded capacities, and partial fills. Engine checks confirmed exactly five segments for 3/5, 12/20, 5/20, 17/20 and 50/50, including quarter-filled segments and amber full state.
- All fourteen PNGs eventually reported `ImageLabel.IsLoaded = true` in a temporary client asset sheet. Direct MCP-thread PreloadAsync initially returned Failure for those IDs, so actual rendered ImageLabels were used to verify availability.
- Desktop mouse selection equipped Pickaxe; number key 2 equipped LunarBraceletT1, verified on the server. V toggled free/locked cursor state. Existing handler bindings were retained.
- Desktop full HUD screenshot inspected: drop hint dock at x580.5/y548, 204×40; vitals at x30.1/y468.26, 322×211.6, without overlap. Bracelet label shortened to BRACELET after review to avoid truncation.
- Studio device simulation inspected iPhone 13 landscape, iPhone 7 landscape, and iPhone 7 portrait. Contextual MINE, secondary DROP LAST and sprint rendered with the approved icons. Final portrait hotbar y330–388, primary action y410–506, gap22; StoreButton icon ZIndex22 above button20, and container unclipped.
- Final client initialization reported LifecycleReady=true and Controllers running. No new HUD errors in the final run. Existing warnings remain for unconfigured onboarding audio, ambience ordering, and generation timing.
- Independent fresh-context review found no important regressions. Runtime QA caught and fixed an intermediate melee initialization failure caused by moving its template button; final code keeps that hierarchy.

## Scope of proof

Touch layout was checked in Studio emulation, not on physical phones. A physical touch/gamepad session and ordinary mining, carrying, eating, recharging and firing playthrough are still useful acceptance checks; this task did not rebalance those actions. Client-only attribute previews used for capacity/operational HUD checks were discarded by stopping Play. Original desktop device restored; Game Studio left in Edit. No place published and no commit made.

Task baselines, sync hashes, capacity test and diagnostics comparison are retained under `tmp/game-ui-batch2`.
