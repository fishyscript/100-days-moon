# Fabricator balance — October 9, 2026

All costs are refined units from the shared team inventory. Fragments refine
into one unit and chunks into two. Each craft produces one item for one player;
existing predecessor requirements prevent skipping upgrade tiers.

| Shield | Item | Iron | Coal | Lunacite | Crimsonite |
|---:|---|---:|---:|---:|---:|
| 1 | Lunar Bracelet T1 (5 slots) | — | 3 | — | — |
| 1 | Space Knife | 1 | — | — | — |
| 1 | Oxygen Capacity T1 (90) | 1 | 1 | — | — |
| 2 | Lunar Tech Pickaxe T2 | 2 | 1 | — | — |
| 2 | Lunar Bracelet T2 (10 slots) | 1 | 2 | — | — |
| 2 | Energy Rifle | 2 | 3 | — | — |
| 2 | Rifle Battery (50 charge) | 1 | 2 | - | - |
| 3 | Lunar Tech Pickaxe T3 | 1 | 2 | — | — |
| 3 | Oxygen Capacity T2 (165) | 1 | 2 | — | — |
| 4 | Lunar Bracelet T3 (15 slots) | — | — | 2 | — |
| 4 | Oxygen Capacity T3 (300) | — | — | 2 | — |
| 5 | Lunar Tech Pickaxe T4 | — | — | 3 | 2 |
| 1 | Repair Hammer (2026-11-15) | — | 2 | — | — |

The first oxygen upgrade remains inexpensive to support early exploration.
Level 2 offers choices between carrying capacity, mining efficiency, and ranged
combat. Level 3 prepares players for longer expeditions. Level 4 uses reliably
available Lunacite, and the final mining upgrade rewards reaching Crimsonite.
Players acquire a ground pickaxe, then fabricate and equip their first bracelet.
No knife or bracelet is granted automatically.

One of every recipe totals 10 Iron, 16 Coal, 7 Lunacite, and 2 Crimsonite per
player. The existing allocator funds this demand for the party, applies its
1.5 safety multiplier, and reserves generator fuel separately. These are QA
starting values; elapsed progression still needs multiplayer playtesting.

Only Coal, Iron, Lunacite, and Crimsonite appear in the fabricator. Other ores
remain supported by mining, generation, and refining. Undiscovered names show
`???` in the material strip and recipe costs. A successful mining hit or a
positive shared refined balance reveals the name, which stays revealed after
spending. Discovery affects presentation only, never server craft validation.

The initial 34-Iron draft exceeded native map capacity on seed 104729. The
current path requires 90 guaranteed Iron units for six players (10 x 6 x 1.5),
replacing the infeasible 306-unit reservation. Resource safety checks and the
bounded recovery socket limit are unchanged.

Native verification before the battery recipe was added: seed 104729 reached Ready in the live Studio Play session
with all five bands ready. Separate full-crew manifest checks passed for
104729, 151091449, and 9302026; each retained 16 POIs and two caves. See
[verification evidence](crafting-balance-verification-2026-10-01.json).

The battery recipe adds a repeatable ammunition option at the rifle unlock.
Camp test batteries no longer spawn; expedition POI batteries remain loot.

## Expedition stock — October 8, 2026

Every recipe has its own shared cap on successful fabricator outputs.
Multiply the following allowances by the original expedition crew size:

| Recipe | Successful crafts per crew member |
|---|---:|
| Oxygen Capacity T1, T2, T3 (each) | 1 |
| Lunar Tech Pickaxe T2, T3, T4 (each) | 1 |
| Lunar Bracelet T1, T2, T3 (each) | 1 |
| Space Knife | 2 |
| Energy Rifle | 2 |
| Rifle Battery | 24 |
| Repair Hammer | 1 |

The original configured expedition roster fixes this multiplier when the run
becomes Active. Direct Studio runs snapshot admitted participants at that
transition. Death, disconnect, rejoin, and late arrival do not resize limits.
Using, losing, dropping, or destroying an output never replenishes stock.
Restoring a previously paid pending output spends neither stock nor materials.

Material costs and shield unlocks above remain unchanged. Weapon production
allows a physical spare even when the crafter owns that weapon or has a full
hotbar; pickup and equip still enforce the personal loadout rules. Permanent
upgrades retain their predecessor requirements. The hologram displays remaining
expedition stock separately from the quantity currently affordable; available
crafts are the smaller of affordability and remaining stock. Exhausted recipes
show `OUT OF STOCK FOR THIS EXPEDITION`.

These are initial tuning values. Twenty-four batteries restore 1,200 rifle
charge, equivalent to 240 additional shots at five charge per shot (it was ten
until the 2026-11-05 rifle buff; see
[RangedWeaponSystem](systems/RangedWeaponSystem.md)). Stock does
not guarantee enough ore to make every allowed output, and the resource allocator
still funds one configured recipe set per crew member with its existing safety
multiplier. Ground starter pickaxes and POI loot do
not spend fabricator stock. Full-expedition balance requires multiplayer
playtesting.

Grabbing an output frees the machine slot but keeps the output camera and drag
authorization active. Successful equip/use/store, explicit drop, destruction,
or menu exit ends that interaction; failed equip keeps the output view open.
The lifecycle uses a server-generated output ID and the exact dragged item and
revision so feedback from a previous output cannot close a later one.

## Personal bracelet access and shared Coal

Before personal bracelet acquisition, only T1 appears and passes server recipe
validation. Equipping a teammate-crafted T1 also unlocks the complete catalog.
T1 permits empty-slot equipment; higher tiers still require their predecessor.

Reserve 3 * max(0, U - P) Coal, where U is unfinished original participants and
P is paid unredeemed T1 outputs (including recoverable missing outputs). Other
recipes may spend only surplus Coal. Displayed quantities and server spending
use the same reserve. Existing paid outputs stop additional T1 production when
they cover demand. Lost paid outputs restore without another stock/material
spend, while old physical IDs become invalid.

Map generation separately reserves nearby Coal worth at least 3 refined units
per original crew member. Required raw drops cannot be burned or stored while
unfunded demand remains; the Material Grinder can process them normally.


Related system notes: [CraftingSystem](systems/CraftingSystem.md), [CraftingFlowSystem](systems/CraftingFlowSystem.md), [GrinderSystem](systems/GrinderSystem.md), [UpgradeSystem](systems/UpgradeSystem.md), [BraceletOnboardingSystem](systems/BraceletOnboardingSystem.md).

## Repair Hammer — November 15, 2026

The Repair Hammer ([spec](specs/repair-hammer.md)) costs 2 Coal at Shield Level 1, one per crew
member. Its price is the time to mine and grind the Coal, not scarce ore. One of every recipe now
totals 10 Iron, 18 Coal, 7 Lunacite and 2 Crimsonite per player; the allocator picks the new Coal
demand up from `CRAFTING.RECIPES` on its own ([ResourceAllocator](../src/server/Modules/ResourceAllocator.luau)).
Map capacity for the extra Coal on a full crew is (verify) in a native run.
