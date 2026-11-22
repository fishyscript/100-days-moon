# Expedition classes — integration and verification

Implementation date: September 14, 2026. Provisional balance is intentionally conservative and centrally editable in `GameConfig.CLASSES` (`src/shared/Config/ClassConfig.luau`). Final Studio gameplay verification is pending; see the evidence section below.

## Current balance (October 8, 2026)

| Class | StarDust | Role benefit | Tradeoff |
|---|---:|---|---|
| Astronaut | Free | Standard generalist; always owned | No modifier |
| Medic | 750 | 1 HP every 2 seconds to nearby living crew, including self, within 10 studs after 10 seconds without damage; multiple Medics do not stack | 10% less mining damage |
| Prospector | 750 | 15% more mining damage | Hunger drains 10% faster |
| Engineer | 900 | Deposited fuel credits 15% more generator fuel | 10% less mining damage |
| Scout | 750 | Walk and sprint 8% faster | 10% less maximum health |
| Security | 900 | 10% more melee damage | Walk and sprint 8% slower |

All classes retain the existing starting pickaxe and bracelet and receive one Food ration per expedition. The kit is not an upgraded tool tier. The five menu bars are relative presentation ratings; the description gives the actual effects. Changing prices or effects requires updating the catalog description alongside the numeric value.

Rescues now award 25 StarDust per eligible participant; the one-time tutorial reward remains 50. Existing balances, pending rewards, owned classes, and abilities are unchanged. The provisional first paid-class target is 2-3 hours, based on the reported playtest earning pace.

## Ownership and shop

The profile stores `Classes.Owned`, `Classes.Equipped`, and `Classes.Revision`. Astronaut is the default owned/equipped class. Schema 2 uses the existing profile datastore name, preserves unrelated grant markers, and retains well-formed owned IDs for classes temporarily absent from the catalog. Only configured owned classes can equip.

`ClassRules` implements non-yielding unlock/equip rules. `PlayerDataService` owns profile access, active session identity and exact revision save confirmation. `ClassShopSystem` validates the player, NPC distance, queue/travel state, balance and ownership; it sends success after confirmation. An ambiguous save timeout keeps the change pending and retries confirmation without repeating the mutation.

`ClassNetwork` has one command packet and one snapshot packet. Clients must first send Sync so the server knows the packet reader is registered. `ClassShopController` keeps pending state independently of the menu view. A missing command response triggers a sync read, not a repeated purchase.

`ClassMenuView` renders real balance, ownership and action state using the existing SurfaceGui and image variants. Row selection is a preview. The primary action explicitly unlocks or equips. Opening while the profile is loading selects the saved equipped class once data arrives, unless the player has already chosen a preview. The lobby roster shows the replicated equipped class.

## Expedition boundary

Three values serve different purposes:

1. Previewed class: client-only menu choice.
2. Equipped class: server-owned profile selection for the next expedition.
3. Expedition class: immutable choice stored with that run's participant route.

The lobby copies validated equipped IDs into the route's string-keyed `participantClasses` map before the reservation yields. The teleport payload carries the run identifier. Game authorization reads the server route; client-supplied class IDs or bonuses are not authoritative. Missing legacy route entries fall back to Astronaut. Queue/rejoin cannot depart during an unconfirmed class save.

`ExpeditionClassState` binds the server's class before authorization and holds per-run/user kit receipts independently of character and Player instances. Personal-state restoration must finish before the class becomes ready. The state holder requires no gameplay Systems, so mining, hunger, sprint, melee and fuel code can read modifiers without creating dependency cycles. The replicated `ExpeditionClassId` is only a presentation notification.

`ClassSystem` runs a bounded server tick every two seconds. It delivers Food through `SackSystem.TryGrantStartingItem` and heals eligible nearby participants. Each successful item advances its receipt without yielding; partial failures retry only undelivered items. Death closes any unfinished kit before inventory spills. Class and receipt records survive supported same-server rejoin. Existing final-departure policy is unchanged; this does not add cross-server expedition recovery.

Maximum health uses each Humanoid's captured base value, with explicit application before restored health is clamped. Sprint always derives speed from configured walk/sprint values. Mining uses the same modified damage for capacity validation and the actual hit. Engineer's effective fuel amount is shared by intake acceptance, generator credit and tutorial events.

## Assets

The uploaded class icons and authored ExpeditionClassesUI are reused. (Since 2026-11-22 the class icons are coloured shield emblems: [class-emblems](assets/class-emblems.md).) Medic uses the existing white medkit asset (`rbxassetid://71862569603413`) in the class row, detail hero and temporary kit preview so its symbol matches the other white class icons. No new upload is required for this pass. The kit preview uses each class's existing icon as a temporary fallback because there is no dedicated Food icon in the current class asset set.

The game continues to use its existing Food world-item model and normal starting tools. Class outfits, special preview rigs, ability animations, healing effects and a custom Food thumbnail can be added as polish; they are not required by the initial backend design.

## Current follow-up checkpoint — September 14

The source fixes and independent checks are complete. Actual purchase/equip, additional gameplay effects, recovery/rejoin, and published cross-place persistence are still awaiting the manual engine test path below. Earlier checkpoints following this section are historical evidence, not the current list of defects.

- Landscape touch camera fitting now samples the actual camera rays at the GUI-safe edges. Roblox's `Camera.ViewportSize` excludes device cutouts while its FOV uses the fullscreen render area; assuming those sizes matched caused the first correction to under-fit. The final correction uses the actual projection. Reference: [Roblox Camera documentation](https://create.roblox.com/docs/reference/engine/classes/Camera).
- Native phone simulation passed touch prompt opening, Medic/Scout selection and the touch Close control. All eight display-plane corners fit the safe rectangle on both tested landscape devices:

| Preset | Camera viewport | Top GUI inset | Final FOV | Projected plane Y range |
|---|---|---:|---:|---|
| iPhone 17 Pro | 749 × 361 | 58 | 95.94764° | 63.83348–291.32718 |
| Samsung Galaxy A06 | 705 × 337 | 58 | 90.16529° | 63.76205–288.47012 |

- Desktop HD 1080 retains FOV 70 and working parallax. Q closes the menu; camera returns to Custom, NPC scale returns exactly to `1.3423972129821778`, and the preview light switches off. Portrait was left unchanged as requested. The authored two-column panel remains dense on phones: these checks establish framing and functional taps, not a physical-device readability sign-off or larger touch targets.
- The lobby bootstrap registers Foundation, main and class packet readers before loading controller dependencies. A controlled regression now passes when Foundation traffic arrives during slow controller loading. Two fresh lobby starts after this change had no ByteNet reader error. The original intermittent packet's identity was not captured, so this is verified startup-order hardening, not conclusive attribution of that original packet.
- The existing NPC Animate Script required a missing `StringValue` named `msg`. That child was added with an empty value; exact source comparison against the captured baseline confirms no animation script edit. Both fresh lobby starts were free of the previous Animate error.
- Both Rojo builds passed. StyLua and Luau compilation passed for the 37 scoped source/test files. The final four-file follow-up review passed with no actionable findings; the original 34-file integration review also remains available. The whole dirty checkout has not been approved for publication.
- **123 standalone checks passed:** 91 existing rule/route/controller/state checks, 22 additional real-source profile/shop checks with controlled storage/packet/scheduler boundaries, and 10 camera projection checks. The separate lobby startup-order fixture also passed. Profile checks include exact funds, duplicates, pending travel, timeout/retry, wrong revision and stale session confirmation. These are not Roblox engine or production datastore tests.
- Live source readback matches the repository for `ClassConfig`, `ProfileTemplate` and `PlayerDataService` in both running places. Lobby bootstrap, controller and camera helper also matched Edit immediately before the final Play run. This proves source compatibility in the connected sessions, not publication or teleport success.
- The fresh game session authorized Astronaut with 100 HP and one Food. The user then ran both tests in the Server Command Bar. Lobby rule tests passed 62 cases (33 class, 7 route and 22 expedition), but its profile wait timed out and no currency was granted. The game test stopped at `State.IsReady` before fixture mutation. This was a test-environment mistake: the Command Bar has independent ModuleScript return values from ordinary server Scripts, so it loaded uninitialized module tables despite the actual server player being ready. [Roblox's ModuleScript reference](https://github.com/Roblox/creator-docs/blob/main/content/en-us/reference/engine/classes/ModuleScript.yaml) documents this independence. The tests require ordinary server Script execution; repeating them in the Command Bar cannot fix it.

Evidence and review artifacts are under `tmp/class-integration/`: `followup-landscape-report.md`, `followup-projection-review.md`, `followup-startup-diagnosis.md`, `profile-boundary-results.txt`, `lobby-startup-results.txt`, `followup-studio-parity.json`, and `followup-cross-place-source-parity.json`.

## Earlier integration evidence

- Final game and lobby Rojo builds passed, and StyLua checks passed for all 34 touched source/test files.
- Catalog/backend, shop UI, and expedition game changes passed scoped static reviews. The final review of all 34 files found no confirmed actionable implementation defect. Source is ready for user review; release verification remains incomplete.
- All 91 standalone Luau checks pass: 33 class rules, 7 existing Studio routing-adapter checks, 18 shop-controller checks, 22 expedition rules, and 11 server-state checks. The runner executes unmodified source with explicit module-resolution, packet/scheduler and Player/Humanoid doubles; it does not simulate the Roblox engine. Evidence: `tmp/class-integration/pure-tests.txt`.
- Scoped analysis found no new diagnostics in the class modules or gameplay hook lines. Existing project/dependency type diagnostics remain; this is not a clean whole-project typecheck.
- Lobby Edit source readback confirmed the new catalog/network, first-Sync handshake and delayed-ready UI selection fix. The authored GUI remains disabled at rest and the NPC retains its original scale.
- The server suppresses class snapshots until the client's first Sync. One fresh native lobby startup had no ByteNet reader error, but a second reproduced `process.read:41` before controllers finished loading. The class snapshot still arrived and the menu worked; the remaining packet-registration issue needs attribution and resolution.
- Native lobby smoke checks passed: E opens the actual NPC prompt, Astronaut shows EQUIPPED with zero StarDust, clicking Medic selects its details and gray NOT ENOUGH STARDUST action, and the X button restores the normal lobby view. No purchase was attempted. Native Stop restored Edit and the temporary test camera position was restored to its captured original value.
- Earlier Assistant plugin/runtime connection failures are superseded by the reconnection verification below. No capability/security settings were changed.
- No live profile was charged, no place was published, and no commit was made. Studio profile code uses the existing mock profile adapter.

### Reconnection and Medic verification — September 14 follow-up

- Both intended places now answer MCP: lobby `92212675925524`, game `114300851838412`. Ordinary Luau inspection works in both PlayClient and PlayServer contexts in both places.
- Actual lobby prompt, class selection, Q and surface X close passed. Client NPC scale changes from `1.3423972129821778` to `1.2081575393676758`, then restores exactly. The user's current preview-position attribute is honored. Server NPC transform/scale remain unchanged. Camera returns to Custom, GUI disables and preview light turns off on close.
- Six class rows remain 96 canvas pixels high. Four temporary client-only rows produced a 1068-pixel scroll canvas inside the unchanged 636-pixel window; all temporary rows were removed and the canvas returned to 636.
- Medic selection shows the gray unaffordable action. Clicking it at zero StarDust left server balance at zero, equipped class Astronaut and mutation pending false. Preview selection alone did not equip a class.
- The corrected white medical-kit image loaded in all four runtime icon slots: selected and unselected Medic rows, hero icon and starter-item icon. Exactly three authored Image properties changed; the authored starter-item icon was already white. Baseline: `tmp/class-integration/medic-fix-studio-baseline.json`. Both Rojo builds and the ClassConfig StyLua check passed after the fix. Medic still receives Food, not a medical-kit gameplay item.
- iPhone 17 Pro simulation exercised landscape and portrait. A native tap selected Scout with PreferredInput Touch, enabled the 112-by-48 close overlay, and tapping CLOSE restored NPC/camera/light. Layout is not approved: the fixed two-column panel is too small in portrait, and the Roblox top bar overlaps the heading in landscape. The simulator was restored to its original `hd_1080` preset.
- Game startup authorized the Studio player as Astronaut with 100 max health, configured walk speed 10, standard pickaxe/bracelet and exactly one Food ration (`SackCount=1`, `SackTopItemType=Food`), confirmed on server and client. A test-character death spilled the ration and reduced SackCount to zero; the solo run ended Lost. This does not prove revive/rejoin kit behavior.
- The two fresh lobby sessions in this follow-up did not show the earlier ByteNet reader error. Because it was intermittent previously, resolution is not established. The existing Studio-authored `Workspace.ClassNPC.Animate:514` missing `msg` error remains outside this source patch.
- Direct calls to project test ModuleScripts remain blocked by Studio's execution capability boundary: the MCP thread cannot require a module with additional capabilities (reported `LoadUnownedAsset` and three others). No capabilities were changed and no alternate script execution route was created. The normal game bootstraps run successfully, but controlled profile fixtures and direct engine tests still need an appropriately authorized test path.
- Both Studios were returned to Edit. No place was published, no commit was made and no real profile was charged.

Before release, complete these remaining checks (updated after the follow-up):

1. Check physical-phone readability and the real purchase target. Landscape topbar overlap, touch selection/Close and desktop restoration have passed the emulator checks above; portrait is explicitly deferred.
2. On a Studio mock profile, test insufficient funds, exact funds, unlock once, equip, duplicate clicks, close/reopen while saving, timeout/retry and disconnect during confirmation. Confirm currency/ownership survive the intended persistence test path.
3. Queue with a purchased class; inspect the reserved participant class map. Confirm a pending save prevents departure and a later lobby selection cannot change the captured run class.
4. Verify all six numeric effects in the game, including damage/cooldown/range limits for Medic and authoritative Engineer fuel credit.
5. Verify the ration is added once, consumed/dropped normally, and not replenished after death, recovery or supported rejoin. Test a partial kit delivery retry if additional starter items are configured later.
6. Test a published lobby-to-game expedition and return after both places are deployed with compatible profile code. Standalone tests and Rojo builds do not establish cross-place persistence behavior.

Deployment must coordinate both places' schema-aware code; old servers that only accept schema 1 must not be left serving players after migration begins.

## Resume point

Both intended Studios remain in Play for the corrected user-run tests. The lobby simulator is restored to its original HD 1080 preset, its menu is closed, and its mock profile still has zero StarDust. The game is an authorized solo participant in the protected RestoreGenerator opening with one Food. No place was published, no commit was made, and no live profile was charged.

1. Import `tmp/class-integration/LobbyClassQA.rbxmx` under the lobby's `ServerScriptService`, then manually set its Script's `Enabled` property to true during Play. Source: `tmp/class-integration/studio-class-qa-setup.luau`. It runs existing rule modules and grants exactly 250 StarDust once to the disposable Studio mock profile. Then exercise actual Medic unlock/equip, duplicate clicks, close/reopen and queue capture through normal controls.
2. Import `tmp/class-integration/GameClassQA.rbxmx` under the game's `ServerScriptService`, then manually set its Script's `Enabled` property to true during Play, while idle and before fueling the generator. Source: `tmp/class-integration/studio-game-class-qa.luau`. Leave controls untouched for approximately 30 seconds. It checks actual Humanoid properties, Sack receipt behavior and the real Medic self-heal loop, then restores temporary state. The corrected preflight preserves Studio's nil active route and restores its actual `studio:` class binding; it does not require a published run ID. Its companion `followup-game-qa-report.md` describes guards, cleanup, and additional actual mining/melee/fuel/hunger, multiplayer healing, death/recovery and rejoin checks. A completed script does not itself prove those additional paths.

Both model builds were inspected: exactly one Script each, `Enabled=false`, `RunContext=Server`, and exact source parity with the reviewed files. Both scripts passed syntax/format validation, and 19 extracted preflight/identity fixture cases passed. Those checks validate the corrected test artifacts; they do not claim their game assertions have run. Evidence: `tmp/class-integration/corrected-qa-validation.txt`.

MCP's ordinary runtime inspection works, but direct project-module calls remain capability-blocked. The revised tests are finite, disabled model artifacts outside both normal Rojo projects. They are not installed or enabled by MCP and provide no arbitrary execution endpoint. The user must import and enable them in the ordinary server environment. No capabilities were changed. Do not rerun the earlier Command Bar instructions. Capture any test/cleanup error before stopping the disposable session; mock state and Play-only test instances disappear when its server ends. Diagnosis: `tmp/class-integration/commandbar-qa-diagnosis.md`.

After engine QA, review the bounded class changes and authored instance changes, then coordinate compatible lobby/game publication and a real client journey. Source/build tests cannot establish cross-place teleport or persistent reconnect behavior. Publication still requires explicit approval, especially because unrelated dirty work is present. Keep the schema-2 reader in any rollback after schema-2 profiles have been written; reverting to a schema-1-only reader is not a safe rollback.

No additional user art is blocking this implementation. Optional later assets are a Food thumbnail, class-specific outfits and Medic presentation effects. Roster, prices and modifiers remain provisional and can be tuned after playtests.


## 2026-10-13 authored class shop integration

Current acceptance evidence is recorded in [LOBBY_CLASS_UI_VERIFICATION.md](LOBBY_CLASS_UI_VERIFICATION.md); earlier six-class/shop and schema-2 acceptance notes above describe historical runs, not the current shop roster or latest proof.

The current lobby exposes Recruit (`Astronaut`) and Salvager (`Prospector`). A confirmed permanent 100-Coin purchase auto-equips Salvager; its next authorized run freezes mining 1.15 / hunger 1.10. Recruit freezes 1 / 1. Internal StarDust keys and hidden legacy ownership remain intact. The composed mock-store fixture now confirms purchase saving, captures `GetEquippedClassId`, reserves/activates the authorized route, and binds the immutable expedition state. A later confirmed Recruit equip leaves the old Salvager route/state unchanged and applies Recruit only to a new run. Schema-2 hidden Medic ownership/equipment remains saved; new lobby selection is Recruit, while historical frozen Medic runs retain their definition through same-run rebind.

These fixtures exercise public data/routing/state APIs, not the actual queue bootstrap or published teleport. Real MiningRequest/MiningFeedback/ore-health and timed HungerSystem consumer observations require the finite opted-in repo QA scripts under `tools/class-shop/`, ordinary Play execution, a ready living authorized participant, and completed opening for hunger. Command Bar module copies do not provide that runtime proof. No build or fixture is publication evidence.


Related system notes: [ClassSystem](systems/ClassSystem.md), [LobbyClassShopSystem](systems/LobbyClassShopSystem.md).
