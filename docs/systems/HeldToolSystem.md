# HeldToolSystem (held hotbar tools)

## Purpose

"Use the tool I'm holding" for hotbar tools that aren't weapons or pickaxes: the Repair Hammer
(swung at the generator) and, from part 3, the Scanner. Built 2026-11-22 from
[playtest-2026-11-22-features](../specs/playtest-2026-11-22-features.md), parts 2 and 3 (approved
as written). Sources: [HeldToolSystem](../../src/server/Systems/HeldToolSystem.luau),
[HeldToolController](../../src/client/Controllers/HeldToolController.luau),
[HeldToolRules](../../src/shared/Modules/HeldToolRules.luau).

## Item model

- Each held tool is a `GROUND_TOOLS` entry with `droppable = true`, not a weapon and not an
  `UPGRADES` entry, listed in `GameConfig.HELD_TOOLS.ITEM_KINDS` (item type -> kind). Its
  fabricator output is a loadout pickup ("PICK UP"); `LoadoutSystem.TryAddItem` puts it in the
  first free slot after the pickaxe and bracelet slots (3–5), one of each type, so it can never
  block the starter pickaxe or the T1 bracelet. A full hotbar refuses the pickup (`DragReason.Busy`). Q or
  the touch Drop Item button drops it ([LoadoutSystem](LoadoutSystem.md)).
- The fabricator refuses one while the crafter's hotbar holds one
  (`CraftingSystem.canReceiveRecipeOutput` -> `UpgradePrerequisite`, "YOU ALREADY HAVE ONE"), and
  the menu row reads Owned from the hotbar attributes (`CraftingUIController._isUpgradeOwned`).

## Remote and validation

`HeldToolRequest { sequence: uint16 }` (Network). The server reads its own equipped item, so the
client never names a tool. Per request: sender still in the server; at most
`HELD_TOOLS.MAX_REQUESTS_PER_SECOND` (10) a second (`HeldToolRules.AllowRequest`); run active,
participant, alive, `RunState.CanPlayerAct`; not carrying a world item; equipped kind from
`ITEM_KINDS`. Then the tool's own checks.

## Repair Hammer

- `GeneratorRepairSystem.TrySwing`: hammer equipped, the shared pickaxe/melee swing cooldown
  (`ToolSwingCooldown.Reserve`, `HAMMER.SWING_SECONDS` 0.6, grace 0.2 for network jitter), the same checks as a
  prompt tick (participant, may act, within `REPAIR_RANGE_STUDS` 18), then
  `HeldToolRules.CanHammerRepair` (damaged, active level) and
  `ShieldGenerator.RepairGeneratorByPercent(HAMMER.REPAIR_PERCENT_PER_SWING)` (2.7 % of the
  maximum: 4.5 % a second, as the hammer gave before).
- The Repair prompt repairs at the bare-hands rate only; `Tick` skips a holder with the hammer
  equipped or who swung it within `SWING_SECONDS` (so putting it away between swings can't stack
  the two), and the client hides the prompt locally while the hammer is out (restored from the
  server's own rule when it is put away).
- Client: left mouse, R2 or the touch primary button swings (`PickaxeSwing` animation); holding
  repeats every `SWING_SECONDS`. A swing the client expects to repair plays the mining hit spark
  (`Assets.VFX.HitAtt` through `VFXEmit`) and the `ore_hit_metal` cue at the generator's face.
  Touch label `REPAIR` near a damaged generator, `SWING` elsewhere.
- `HasRepairHammer` and `REPAIR_PERCENT_PER_SECOND_HAMMER` are gone; `GeneratorRepairSystem.HasHammer`
  reads the hotbar. The [repair-hammer spec](../specs/repair-hammer.md)'s upgrade-output design is
  superseded.

## Debug

`CraftAndUse:12` crafts the hammer and picks it up; `UseHeldTool` takes out the first held tool in
the hotbar and sends one request for the first living participant
([StudioDebugHook](StudioDebugHook.md#held-tools-2026-11-22)).

## Checks (2026-11-22)

- `HeldToolRulesTests` (kinds, rate limit, repair rule, labels, shipped config);
  `run-held-tool-tests.mjs` (20: the real request handler's refusals for a wrong tool, the dead,
  non-participants, cinematics, carrying, a finished run, a departed player and a flood; the
  listener; Init's config check; the slot rule);
  `run-generator-repair-tests.mjs` (42: swing refusals, share, cooldown, prompt not stacking,
  including putting the hammer away between swings);
  `run-fuel-tests.mjs` (repair by percent and critical recovery); fabricator menu suites (Owned from
  the hotbar); `UpgradeCatalogTests` (the hammer is not an upgrade).
- Studio (game place, fast mode): `CraftAndUse:12` put the hammer in slot 3; after `DrainShield`,
  12 `UseHeldTool` swings beside the generator added 6.75 each (2.7 % of 250) and ended Life
  Support Critical at 30 %; a swing 30 studs away added nothing; holding R2 for 2 s on the real
  client swung 4 times (81 -> 108); the Repair prompt read `Enabled=false` on the client while the
  server had it on; no errors in either console.
- **Review:** full (default model). Fixed: the prompt stacking by putting the hammer away between
  swings, held tools taking slot 1 or 2, the grace for jitter, an offline test of the request
  checks. The fixes had no second review (small, test-backed); the Studio run was before them.
- Touch (Galaxy A06 emulation in Studio, 2026-11-22): with the hammer out beside the damaged
  generator the primary button read "Repair" with the hammer's image, Drop Item showed beside it,
  and the Repair prompt was hidden; putting the hammer away brought the prompt back. With the
  scanner out after a scan the button read "Scan 27s", counting down, with the "SUPPLY CACHE 73m"
  marker on screen. (The dev panel's DEV button, shown only to allowed accounts, overlaps the
  primary button's corner on this phone.)
- **(verify):** the hammer in hand from third person (the Tool template has the default grip, so
  it is held at the middle of its 2.76-stud mesh); the hotbar icons (Studio's stalled HTTP queue
  didn't load images); the spark and sound by eye; a real phone.

## Scanner (2026-11-22, part 3)

- `HELD_TOOLS.ITEM_KINDS.Scanner = "Scanner"`; `HeldToolSystem` calls `FieldItemSystem.TryScan`
  ([FieldItemSystem](FieldItemSystem.md#the-scanner-is-a-held-hotbar-tool-2026-11-22)).
- Client: one scan per press (left mouse, R2, touch); the touch label is `SCAN`, or `SCAN <n>S`
  from the player's `ScannerReadyAt` while recharging. No swing animation.
- Tests: `run-held-tool-tests.mjs` (21, with the scanner dispatch).
