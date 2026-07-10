--!strict

export type RunState = "Waiting" | "Active" | "Won" | "Lost"
export type OreStage = "Shell" | "Core" | "Depleted"
export type WorldItemState = "World" | "Dragged" | "Stored" | "Consumed"
export type ItemType = "Iron" | "Crystal"
export type LoadoutItemType = "Pickaxe" | "Sack"

export type StoredItem = {
	itemType: ItemType,
}

export type DamageResult = {
	applied: boolean,
	stage: OreStage?,
	destroyed: boolean,
}

return table.freeze({})
