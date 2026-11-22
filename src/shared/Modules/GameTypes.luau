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
export type StorageLoadoutItemType = "LunarBraceletT1" | "LunarBraceletT2" | "LunarBraceletT3"
export type PickaxeLoadoutItemType = "Pickaxe" | "LunarTechPickaxeT2" | "LunarTechPickaxeT3" | "LunarTechPickaxeT4"
export type OxygenUpgradeItemType = "OxygenCapacityUpgradeT1" | "OxygenCapacityUpgradeT2" | "OxygenCapacityUpgradeT3"
export type UpgradeItemType =
	"LunarBraceletT2"
	| "LunarBraceletT3"
	| "LunarTechPickaxeT2"
	| "LunarTechPickaxeT3"
	| "LunarTechPickaxeT4"
	| OxygenUpgradeItemType
export type WorldItemState = "World" | "Dragged" | "Locked" | "Stored" | "Consumed"
export type RecoveredFoodItemType =
	"RationBar"
	| "DriedFruitPouch"
	| "ProteinTin"
	| "NutrientPasteTube"
	| "CrackerPack"
	| "ExpeditionMealTray"
export type ItemType =
	ResourcePickupItemType
	| "Lunar_MRE"
	| RecoveredFoodItemType
	| "Battery"
	| "SpaceKnife"
	| "EnergyRifle"
	| StorageLoadoutItemType
	| PickaxeLoadoutItemType
	| OxygenUpgradeItemType
export type StorableItemType = ResourcePickupItemType | "Lunar_MRE" | "Battery" | RecoveredFoodItemType
export type ConsumableItemType = "Lunar_MRE" | RecoveredFoodItemType
export type LoadoutItemType = PickaxeLoadoutItemType | StorageLoadoutItemType | "SpaceKnife" | "EnergyRifle"

export type StoredWorldItem = {
	kind: "WorldItem",
	itemType: StorableItemType,
	-- Crew coal keeps its OpeningCoalSystem identity while in a bracelet
	-- (docs/specs/bracelet-crew-coal.md).
	openingCoalDropId: string?,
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
