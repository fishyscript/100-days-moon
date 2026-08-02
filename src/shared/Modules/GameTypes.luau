--!strict

export type RunState = "Waiting" | "Active" | "Won" | "Lost"
export type NodeSize = "Large" | "Medium" | "Small"
export type ResourceType =
	"Coal"
	| "Iron"
	| "Silver"
	| "Bismuth"
	| "Gold"
	| "Crimsonite"
	| "Rosalite"
	| "Veridite"
	| "Lunacite"
export type ResourcePickupItemType =
	"Coal_Fragment"
	| "Coal_Chunk"
	| "Iron_Fragment"
	| "Iron_Chunk"
	| "Silver_Fragment"
	| "Silver_Chunk"
	| "Bismuth_Fragment"
	| "Bismuth_Chunk"
	| "Gold_Fragment"
	| "Gold_Chunk"
	| "Crimsonite_Fragment"
	| "Crimsonite_Chunk"
	| "Rosalite_Fragment"
	| "Rosalite_Chunk"
	| "Veridite_Fragment"
	| "Veridite_Chunk"
	| "Lunacite_Fragment"
	| "Lunacite_Chunk"
export type WorldItemState = "World" | "Dragged" | "Locked" | "Stored" | "Consumed"
export type ItemType = ResourcePickupItemType | "Food" | "Battery" | "SpaceKnife" | "EnergyRifle"
export type StorableItemType = ResourcePickupItemType | "Food" | "Battery"
export type ConsumableItemType = "Food"
export type LoadoutItemType = "Pickaxe" | "Sack" | "SpaceKnife" | "EnergyRifle"

export type StoredWorldItem = {
	kind: "WorldItem",
	itemType: StorableItemType,
}

export type StoredAstronaut = {
	kind: "Astronaut",
	astronautId: string,
}

export type StoredEnemyCorpse = {
	kind: "EnemyCorpse",
	corpseId: string,
	enemyType: string,
	fuelValue: number,
}

export type StoredItem = StoredWorldItem | StoredAstronaut | StoredEnemyCorpse

return table.freeze({})
