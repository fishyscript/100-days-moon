--!strict

export type RunState = "Waiting" | "Active" | "Won" | "Lost"
export type OreStage = "Shell" | "Core" | "Depleted"
export type WorldItemState = "World" | "Dragged" | "Stored" | "Consumed"
export type ItemType = "Iron" | "Crystal" | "Food"
export type StorableItemType = "Iron" | "Crystal" | "Food"
export type ConsumableItemType = "Food"
export type LoadoutItemType = "Pickaxe" | "Sack"

export type StoredItem = {
	itemType: StorableItemType,
}

export type DamageResult = {
	applied: boolean,
	stage: OreStage?,
	destroyed: boolean,
}

return table.freeze({})
