# Expedition class integration

User-approved scope: implement lobby purchasing/equipping and game integration, choose provisional balanced values, reuse/create assets as needed, continue until genuine external input is required. No publishing or commits.

## Global constraints

- Work in the current Rojo-connected checkout, preserving unrelated dirty changes. Snapshot touched files before changes; review against those snapshots.
- Scripts are repo-owned, strict Luau, synced through Rojo. Studio MCP is for inspection, non-script assets and testing.
- Server authority for StarDust, ownership, equipped class, expedition class and kits. Use the existing profile and routing systems.
- Preview selection, saved equipped selection and locked expedition selection are distinct.
- Class prices buy different roles, not superior tiers. Astronaut remains viable. Display numerical benefits and drawbacks; the five bars are relative presentation ratings.
- Starting kits are modest and granted once per expedition; death, revive and rejoin never replenish them.
- All tuning in configuration exposed through GameConfig. Touch input works. Preserve the existing surface GUI, camera and NPC flow.

## Task 1: Catalog, persistence and server shop

Create shared ClassConfig exposed as GameConfig.CLASSES. Keep ClassMenuConfig presentation values but use the shared catalog definitions/order. Six classes: Astronaut free; Medic 250; Prospector 250; Engineer 300; Scout 250; Security 300 StarDust.

Provisional effects (neutral multiplier is 1): Astronaut neutral. Medic heals nearby living teammates including self for 1 HP every 2 seconds within 10 studs, only after target has avoided damage for 10 seconds; multiple medics do not stack; mining damage 0.90. Prospector mining damage 1.15 and hunger drain 1.10. Engineer credited generator fuel 1.15 and mining damage 0.90. Scout walk/sprint speed 1.08 and maximum health 0.90. Security melee damage 1.10 and movement speed 0.92. All classes start with the normal pickaxe/storage plus one Food ration, not upgraded tools; describe this accurately. Reuse existing class icons and existing Food icon if available, otherwise the class icon for the kit preview. Do not advertise unimplemented abilities.

Create a pure shared ClassRules module for ID validation, safe profile normalization, atomic no-yield unlock/equip mutations and modifier lookup. Add dedicated Classes = {Owned = {Astronaut=true}, Equipped='Astronaut', Revision=0} to the profile; schema 2 while retaining the same datastore name. Preserve unrelated Unlocks grant markers and unknown owned IDs for future/temporarily disabled classes, but only configured owned IDs can equip. Hostile data cannot grant ownership. Add server PlayerDataService APIs for class snapshot, equipped class, purchase and equip with active-session checks. Confirm specific class revision persistence using existing SaveAndConfirm marker mechanism. Never undo a mutation on an ambiguous save timeout; keep it pending and retry safely.

Add a minimal separate ClassNetwork ByteNet namespace with ClassCommand {action:uint8,requestId:uint32,classId:string} and ClassSnapshot {requestId:uint32,revision:uint32,ready:bool,starDust:float64,equippedClassId:string,ownedClassIds:array(string),busy:bool,message:string}. Actions Sync=1 Unlock=2 Equip=3. ClassShopSystem lobby-only handles rate limits, validation, nearby NPC check using ORIGINAL server NPC (client preview moves locally), no actions while queued/teleporting, and save confirmation. StarDust debit + ownership update happen together, repeated unlock never charges twice; success waits for confirmed class revision save. Server-owned ClassMutationPending attribute blocks queue/rejoin while an unconfirmed change exists. Profile changes push fresh snapshots; expose EquippedClassId safe player attribute for lobby roster. Initialize snapshot on sync and after profile ready. Session cleanup must not mutate a replaced profile. Bind any retry loop to the original session identity/revision. Add pure rules tests for migration, invalid IDs, insufficient funds, duplicate unlocks, equip ownership, revision/idempotency, unknown-owned preservation. Use callable Studio test modules and repo verification, no live player grants for testing.

## Task 2: Lobby presentation

Wire ClassNetwork snapshot/commands into a cohesive client shop controller and ClassMenuView with explicit snapshot/action callbacks. Real balance, ownership, equipped state; labels LOADING / UNLOCK CLASS / NOT ENOUGH STARDUST / EQUIP CLASS / EQUIPPED / SAVING plus server errors and retry path. Busy state survives close/reopen. Keep preview selection client-only. Do not automatically charge on row click. Native Activated for touch. Reuse existing selected/unselected and affordable/gray variants; hide price/currency ornaments when irrelevant. Keep primary click tween within existing padding, respect reduced motion. Update lobby player list class labels from replicated EquippedClassId. Preserve camera/reveal/NPC behavior and authored UI dimensions. Refresh existing lifecycle tests for new snapshot-driven view.

## Task 3: Expedition binding, effects and kits

Freeze validated equipped IDs per participant into the server MemoryStore run route at departure. Normalize/copy this map through route helpers, including old routes falling back safely to Astronaut. Teleport payload remains a run identifier; ignore client class/effect values. Reject departure/rejoin during pending class saves. Bind each authorized game participant to the route class, retain across rejoin; Studio/direct local test sessions may use saved equipped class. Never change an active run's class when the profile changes.

Add server class state/module and integrate modifiers narrowly at existing mining, hunger, movement, maximum health, melee and credited fuel calculation points. Avoid require cycles; pure modifier access must not require gameplay systems. Medic tick is server timed, living authorized run participants only, bounded and non-stacking, with damage cooldown tracking and no dead-player resurrection. Preserve sprint/client prediction and recovery rules. Apply health from a captured base once per character, before snapshot health restoration, never compound modifiers.

Grant one Food ration through the existing authoritative sack/loadout path after initialization. Record delivery by run/user independently of character and Player identity; reconnect restores inventory and never repeats grant. Persist the receipt in run participant state for the supported server rejoin lifetime. No starting-kit replay on respawn. Add meaningful route/modifier/kit tests and runtime checks.

## Task 4: Verification and report

Run formatter on touched files, both Rojo builds, focused Luau analysis, pure tests and actual lobby/game Studio flows when connected. Exercise insufficient funds, purchase once, equip, UI close/reopen, queue race, future list growth, class effect correctness and no kit replenishment. Use Studio mock profiles only for economy tests. Review each task then final integration; fix findings. Distinguish source/build/mock Studio verification from published cross-place proof. Document actual balance and asset contracts. Stop only for concrete missing external access/assets/input; finish all independent work first.
