# Item model workflow

Gameplay item models are Studio-authored templates under `ServerStorage.Assets`.
The runtime code never relocates templates and never edits their source models.

```text
ServerStorage
`-- Assets
    |-- Enemies
    |   |-- SwordAlien
    |   `-- RifleAlien
    |-- ItemModels
    |   |-- Tools
    |   |   |-- Pickaxe
    |   |   |-- LunarBraceletT1
    |   |   |-- LunarBraceletT2
    |   |   |-- LunarBraceletT3
    |   |   |-- LunarTechPickaxeT2
    |   |   |-- LunarTechPickaxeT3
    |   |   |-- LunarTechPickaxeT4
    |   |   |-- OxygenCapacityUpgradeT1
    |   |   |-- OxygenCapacityUpgradeT2
    |   |   |-- OxygenCapacityUpgradeT3
    |   |   |-- SpaceKnife
    |   |   `-- EnergyRifle
    |   `-- WorldItems
    |       |-- EmergencyFuelCell
    |       |-- RationBar
    |       |-- Battery
    |       `-- Lunar_MRE
    `-- Resources
        |-- Organics
        |   `-- Carbon_Meteorite
        |-- Metals
        |   |-- Coal
        |   |-- Iron
        |   |-- Silver
        |   |-- Bismuth
        |   `-- Gold
        `-- Crystals
            |-- Crimsonite
            |-- Rosalight
            |-- Veridite
            `-- Lunacite
```

Replace or edit a same-named template, then stop and restart Play. Resource
templates are validated together during server startup, so an invalid resource
asset intentionally stops mining initialization with one aggregated error.

## Tool templates

Every template under `ItemModels.Tools` must be a `Tool` with a direct
`BasePart` or `MeshPart` child named `Handle`. This includes the starter
`Pickaxe`, all Lunar Bracelet and Lunar Tech Pickaxe tiers, all Oxygen Capacity
Upgrade tiers, `SpaceKnife`, and `EnergyRifle`. Set held orientation with the
Tool's `Grip` properties. Extra physical parts are welded to `Handle` when the
Tool is cloned.

`EnergyRifle` also requires exactly one `Attachment` named `Muzzle`. Parent it
to the barrel's physical part and position it at the point where a bolt should
begin. Missing or invalid ranged art falls back to a simple usable block Tool
with its own `Muzzle`, so bad presentation art cannot create an unusable crafted
weapon.

Runtime Tool clones have every `Script`, `LocalScript`, and `ModuleScript`
removed before they enter the player's Backpack. This preserves the authored
template while preventing third-party model scripts from running. Remove those
scripts from the source model to avoid the corresponding startup warning.

## RifleAlien enemy template

`ServerStorage.Assets.Enemies.RifleAlien` is an Archivable, script-free R6
`Model`. It must contain a `Humanoid`, a `HumanoidRootPart`, and a direct
`BasePart` named `Right Arm`. The current placeholder may reuse the SwordAlien
body, but it must not include the authored `SwordHandle`; default R6 animations
provide its temporary movement and tool-hold presentation.

The rifle itself does not belong in the enemy template. At runtime,
`EnemyFactory` requests `ItemModelFactory.CreateTool("EnergyRifle")`, which
clones and sanitizes the canonical Tool under `Assets.ItemModels.Tools`, then
equips it through the RifleAlien's `Humanoid`. The resulting Tool must retain a
direct `Handle` and exactly one valid `Muzzle` Attachment so the right-arm grip
and projectile origin can be validated.

## Generic world-item templates

Non-resource items such as `RationBar`, `Lunar_MRE`, and `Battery` may be either a single `BasePart`/`MeshPart`
or a `Model` containing exactly one physical part named `Handle`. Multi-part
models are welded into one rigid object. The runtime owns collision, dragging,
identity, fuel value, and hunger restoration; template attributes cannot change
gameplay values.

These generic templates retain their existing generated fallback. Resource
nodes and resource pickups do not use that fallback.

### Emergency fuel cell

`ServerStorage.Assets.ItemModels.WorldItems.EmergencyFuelCell` is the V3 opening
fuel template. Its repository source is
`src/opening-assets/EmergencyFuelCell.model.json`. It must be Archivable and
script-free, with exactly one `BasePart` descendant named `Handle`. Additional
physical parts are welded to `Handle` by the standard world-item factory. A
missing or invalid template falls back to the generated world-item placeholder,
so bad presentation art cannot deadlock Restore Generator.

Gameplay values come from `GameConfig`, not template attributes. Each cell is a
non-storable, non-expiring world item worth 20 raw fuel. Four spawn per opening,
which supplies the three cells required to cross the 50-raw startup threshold
plus one spare. Consumed cells are never replaced; a still-required cell that is
destroyed or leaves the playable world is replenished until power is restored.
All unused opening cells are removed when Preparation begins.

The optional authored spawn folder is
`Workspace.GameMap.OpeningFuelSpawns`. Its `Attachment` and `BasePart` children
are sorted by name and the first four positions are used. Missing positions fall
back to the configured offsets around `Workspace.GameMap.GeneratorMarker`, so
the opening remains playable without authored markers.

`Lunar_MRE` currently uses a Model with exactly one physical part named
`Handle`. The Organic Processor creates it at
`Workspace.GameMap.CraftArea.Organic_Processor.MRE1Att`; each occupied output
slot adds 0.5 studs along the attachment's local Y axis.

## Organic Processor and Carbon meteorite

The processor is a Studio-authored Model at
`Workspace.GameMap.CraftArea.Organic_Processor` with direct children named
`Hitbox`, `MRE1Att`, and `Visible`. `Hitbox` is the server-owned intake volume,
`MRE1Att` is the first output position, and `Visible` is authored at its maximum
height so runtime can scale it upward from zero while holding its bottom fixed.

The finite Carbon source belongs at this exact Game-place path:

```text
ServerStorage.Assets.Resources.Organics.Carbon_Meteorite
|-- COL_CARB_Meteorite_Simple
|-- Runtime_CARB_Graphite_Nodules
|-- Runtime_CARB_Unified_Core
`-- Shells
    |-- Runtime_CARB_Shell_01_LeftFront
    |-- Runtime_CARB_Shell_02_RightFront
    |-- Runtime_CARB_Shell_03_Crown
    |-- Runtime_CARB_Shell_04_LeftRear
    `-- Runtime_CARB_Shell_05_RightRear
```

The template must be Archivable and script-free. Every shell child is a Model
containing at least one BasePart. If this asset is missing or invalid, the
server warns once and disables only Carbon spawning; the rest of the run still
starts. Depleted Carbon nodes never respawn, and their released core is a large
draggable item that cannot enter bracelet storage.

## Resource template contract

Each material is an Archivable parent `Model` with exactly these configured
children (unrequested source extras are ignored):

```text
<Material>
|-- <Material>_Node_Large
|-- <Material>_Node_Medium
|-- <Material>_Node_Small
|-- <Material>_Fragment
`-- <Material>_Chunk
```

Each of those five children must be an Archivable, script-free `Model` with
exactly one direct `BasePart` named `GameplayCollider`. The authored model pivot
and `PrimaryPart` are not used as placement truth.

Gameplay uses the spelling `Rosalite`. Its authored folder and child names are
`Rosalight` and `Rosalight_*`; `GameConfig.MINING` owns that explicit mapping.
Do not rename the authored models.

## Runtime node behavior

The server clones the selected Large, Medium, or Small node, sets its direct
`GameplayCollider` as `PrimaryPart`, and aligns the collider's bottom-center to
the sampled ground anchor. This avoids the showcase-layout pivots in the source
models. Visual parts remain anchored and noninteractive; the collider owns
targeting, query, collision, placement clearance, and reach geometry.

A logical node keeps the same `NodeId`, material, original size, region slot,
and ground anchor through Large to Medium to Small replacement. All stages have
75 health. Final depletion permanently consumes that region slot for the run;
the finite-node policy and rewards are defined in `GameConfig.MINING`.

## Runtime resource pickups

Fragments and Chunks are cloned from the same material folder. The server sets
`GameplayCollider` as the handle and primary part, welds every visual part to
it, unanchors the rigid assembly, and applies the existing `WorldItem` and
`WorldItemRoot` tags, `WorldItemHandle` link, attributes, ownership, revision,
expiry, dragging, and bracelet-storage behavior.

The gameplay `ItemType` always preserves both material and form, for example
`Silver_Fragment`, `Gold_Chunk`, or `Rosalite_Chunk`. These IDs survive direct
storage, dragged storage, Drop Last, and death spill without conversion.

## Ground tool pickups

Ground tools and crafted Tool outputs use the templates in
`Assets.ItemModels.Tools`. The server creates a non-Tool world clone so Roblox's
automatic touch pickup cannot bypass validation. The authored `Handle` remains
visible art; runtime adds a separate invisible `WorldItemCollider`, clamps its
axes to the configured safe bounds, centers it on the visual bounding box, and
directly welds every massless, noncolliding visual part to it. Runtime warns
when any visual axis exceeds the cap because full coverage is then impossible.
The collider supports the assembly,
while rays that hit any queryable visual descendant resolve through the model's
`WorldItemHandle` link. Ordinary ground tools use `E` or the touch `PICK UP`
action to enter an empty hotbar slot. Crafted upgrades
instead show `PRESS E TO USE ITEM` or the touch `USE` action only when the exact
previous tier is owned. Bracelet and pickaxe upgrades replace that previous
item in the same hotbar slot. Oxygen upgrades disappear after use and raise
only the run's maximum oxygen; current oxygen is unchanged. These items cannot
enter bracelet storage and do not expire during the run.

Ground-tool fallback appearance and generator-relative spawn offsets live in
`GameConfig.GROUND_TOOLS`.

See `docs/RANGED_WEAPONS.md` for the ranged-weapon data and Battery contracts.


Related system notes: [WorldItemSystem](systems/WorldItemSystem.md), [LoadoutSystem](systems/LoadoutSystem.md), [UpgradeSystem](systems/UpgradeSystem.md), [CarbonMeteoriteSystem](systems/CarbonMeteoriteSystem.md), [RescueSystem](systems/RescueSystem.md), [PlayerAppearanceSystem](systems/PlayerAppearanceSystem.md).
