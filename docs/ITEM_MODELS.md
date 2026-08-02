# Item model workflow

Gameplay item models are Studio-authored templates under `ServerStorage.Assets`.
The runtime code never relocates templates and never edits their source models.

```text
ServerStorage
`-- Assets
    |-- ItemModels
    |   |-- Tools
    |   |   |-- Pickaxe
    |   |   |-- Sack
    |   |   |-- SpaceKnife
    |   |   `-- EnergyRifle
    |   `-- WorldItems
    |       |-- Food
    |       `-- Battery
    `-- Resources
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

`Pickaxe`, `Sack`, `SpaceKnife`, and `EnergyRifle` must each be a `Tool` with a direct
`BasePart` or `MeshPart` child named `Handle`. Set held orientation with the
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

## Generic world-item templates

Non-resource items such as `Food` and `Battery` may be either a single `BasePart`/`MeshPart`
or a `Model` containing exactly one physical part named `Handle`. Multi-part
models are welded into one rigid object. The runtime owns collision, dragging,
identity, fuel value, and hunger restoration; template attributes cannot change
gameplay values.

These generic templates retain their existing generated fallback. Resource
nodes and resource pickups do not use that fallback.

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
75 health. Rewards and the 45-second respawn are defined in
`GameConfig.MINING`.

## Runtime resource pickups

Fragments and Chunks are cloned from the same material folder. The server sets
`GameplayCollider` as the handle and primary part, welds every visual part to
it, unanchors the rigid assembly, and applies the existing `WorldItem` and
`WorldItemRoot` tags, `WorldItemHandle` link, attributes, ownership, revision,
expiry, dragging, and sack behavior.

The gameplay `ItemType` always preserves both material and form, for example
`Silver_Fragment`, `Gold_Chunk`, or `Rosalite_Chunk`. These IDs survive direct
storage, dragged storage, Drop Last, and death spill without conversion.

## Ground tool pickups

Ground tools and crafted Tool outputs use the templates in
`Assets.ItemModels.Tools`. The server creates a non-Tool world clone so Roblox's
automatic touch pickup cannot bypass validation. A player can drag it like
another world item, then press `E` (or tap `PICK UP` on touch) to place a fresh
managed Tool into the first empty hotbar slot. Ground tools cannot be stored in
the sack and do not expire during the run.

Ground-tool fallback appearance and generator-relative spawn offsets live in
`GameConfig.GROUND_TOOLS`.

See `docs/RANGED_WEAPONS.md` for the ranged-weapon data and Battery contracts.
