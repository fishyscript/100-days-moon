--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type UpgradeFamily = "Storage" | "Mining" | "Oxygen" | "Repair"

export type UpgradeDefinition = {
	family: UpgradeFamily,
	tier: number,
	previousItemType: string?,
	previousTier: number?,
	hotbarSlot: number?,
	storageCapacity: number?,
	miningDamage: number?,
	swingCooldownSeconds: number?,
	maxOxygen: number?,
}

export type PickaxeStats = {
	damage: number,
	swingCooldownSeconds: number,
}

type RawUpgradeDefinition = {
	family: string,
	tier: number,
	previousItemType: string?,
	previousTier: number?,
	hotbarSlot: number?,
	storageCapacity: number?,
	miningDamage: number?,
	swingCooldownSeconds: number?,
	maxOxygen: number?,
}

local CONFIG = GameConfig.UPGRADES
local rawDefinitions: { [string]: RawUpgradeDefinition } = CONFIG.DEFINITIONS :: any
local groundToolDefinitions: { [string]: any } = GameConfig.GROUND_TOOLS :: any

local definitionsByItemType: { [string]: UpgradeDefinition } = {}
local pickaxeStatsByItemType: { [string]: PickaxeStats } = {}
local oxygenMaxByTier: { [number]: number } = {
	[0] = GameConfig.OXYGEN.MAX,
}
local upgradeOutputsByItemType: { [string]: boolean } = {}

local startingStorageItemType: string? = nil
local startingPickaxeItemType: string? = nil

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isPositiveFinite(value: number): boolean
	return isFiniteNumber(value) and value > 0
end

local function isPositiveInteger(value: number): boolean
	return isPositiveFinite(value) and value % 1 == 0
end

local function isNonNegativeInteger(value: number): boolean
	return isFiniteNumber(value) and value >= 0 and value % 1 == 0
end

local function isUpgradeFamily(value: string): boolean
	return value == "Storage" or value == "Mining" or value == "Oxygen" or value == "Repair"
end

if
	type(CONFIG.OXYGEN_TIER_ATTRIBUTE_NAME) ~= "string"
	or CONFIG.OXYGEN_TIER_ATTRIBUTE_NAME == ""
	or type(CONFIG.DEFINITIONS) ~= "table"
	or not isPositiveFinite(GameConfig.OXYGEN.MAX)
then
	error("[UpgradeCatalog] Global upgrade configuration is invalid", 2)
end

for itemType, rawDefinition in rawDefinitions do
	if
		type(itemType) ~= "string"
		or itemType == ""
		or type(rawDefinition) ~= "table"
		or type(rawDefinition.family) ~= "string"
		or not isUpgradeFamily(rawDefinition.family)
		or type(rawDefinition.tier) ~= "number"
		or not isPositiveInteger(rawDefinition.tier)
	then
		error(`[UpgradeCatalog] Invalid upgrade definition for {tostring(itemType)}`, 2)
	end

	local family: UpgradeFamily
	if rawDefinition.family == "Storage" then
		family = "Storage"
	elseif rawDefinition.family == "Mining" then
		family = "Mining"
	elseif rawDefinition.family == "Repair" then
		family = "Repair"
	else
		family = "Oxygen"
	end
	if family == "Storage" or family == "Mining" then
		if
			type(rawDefinition.hotbarSlot) ~= "number"
			or not isPositiveInteger(rawDefinition.hotbarSlot)
			or (rawDefinition.previousItemType ~= nil and (type(rawDefinition.previousItemType) ~= "string" or rawDefinition.previousItemType == ""))
			or rawDefinition.previousTier ~= nil
			or rawDefinition.maxOxygen ~= nil
		then
			error(`[UpgradeCatalog] Invalid {family} progression fields for {itemType}`, 2)
		end

		if family == "Storage" then
			if
				rawDefinition.hotbarSlot ~= GameConfig.LOADOUT.STORAGE_SLOT
				or type(rawDefinition.storageCapacity) ~= "number"
				or not isPositiveInteger(rawDefinition.storageCapacity)
				or rawDefinition.miningDamage ~= nil
				or rawDefinition.swingCooldownSeconds ~= nil
			then
				error(`[UpgradeCatalog] Invalid storage stats for {itemType}`, 2)
			end
		else
			if
				rawDefinition.hotbarSlot ~= GameConfig.LOADOUT.PICKAXE_SLOT
				or rawDefinition.storageCapacity ~= nil
				or type(rawDefinition.miningDamage) ~= "number"
				or not isPositiveFinite(rawDefinition.miningDamage)
				or type(rawDefinition.swingCooldownSeconds) ~= "number"
				or not isPositiveFinite(rawDefinition.swingCooldownSeconds)
			then
				error(`[UpgradeCatalog] Invalid mining stats for {itemType}`, 2)
			end
		end
	elseif family == "Repair" then
		-- One owned tool per run: no tiers to climb, no slot, no stats in this catalog.
		if
			rawDefinition.tier ~= 1
			or rawDefinition.previousItemType ~= nil
			or rawDefinition.previousTier ~= nil
			or rawDefinition.hotbarSlot ~= nil
			or rawDefinition.storageCapacity ~= nil
			or rawDefinition.miningDamage ~= nil
			or rawDefinition.swingCooldownSeconds ~= nil
			or rawDefinition.maxOxygen ~= nil
		then
			error(`[UpgradeCatalog] Invalid repair tool fields for {itemType}`, 2)
		end
	else
		if
			type(rawDefinition.previousTier) ~= "number"
			or not isNonNegativeInteger(rawDefinition.previousTier)
			or rawDefinition.previousTier ~= rawDefinition.tier - 1
			or type(rawDefinition.maxOxygen) ~= "number"
			or not isPositiveFinite(rawDefinition.maxOxygen)
			or rawDefinition.previousItemType ~= nil
			or rawDefinition.hotbarSlot ~= nil
			or rawDefinition.storageCapacity ~= nil
			or rawDefinition.miningDamage ~= nil
			or rawDefinition.swingCooldownSeconds ~= nil
		then
			error(`[UpgradeCatalog] Invalid oxygen progression fields for {itemType}`, 2)
		end
	end

	if
		(family == "Oxygen" or family == "Repair" or rawDefinition.previousItemType ~= nil or family == "Storage")
		and groundToolDefinitions[itemType] == nil
	then
		error(`[UpgradeCatalog] Upgrade model {itemType} is missing from GROUND_TOOLS`, 2)
	end

	local definition: UpgradeDefinition = table.freeze({
		family = family,
		tier = rawDefinition.tier,
		previousItemType = rawDefinition.previousItemType,
		previousTier = rawDefinition.previousTier,
		hotbarSlot = rawDefinition.hotbarSlot,
		storageCapacity = rawDefinition.storageCapacity,
		miningDamage = rawDefinition.miningDamage,
		swingCooldownSeconds = rawDefinition.swingCooldownSeconds,
		maxOxygen = rawDefinition.maxOxygen,
	})
	definitionsByItemType[itemType] = definition

	if family == "Mining" then
		pickaxeStatsByItemType[itemType] = table.freeze({
			damage = rawDefinition.miningDamage :: number,
			swingCooldownSeconds = rawDefinition.swingCooldownSeconds :: number,
		})
	elseif family == "Oxygen" then
		if oxygenMaxByTier[rawDefinition.tier] ~= nil then
			error(`[UpgradeCatalog] Oxygen tier {rawDefinition.tier} is duplicated`, 2)
		end
		oxygenMaxByTier[rawDefinition.tier] = rawDefinition.maxOxygen :: number
	end

	if
		family == "Storage"
		or family == "Repair"
		or rawDefinition.previousItemType ~= nil
		or rawDefinition.previousTier ~= nil
	then
		upgradeOutputsByItemType[itemType] = true
	end
end

for itemType, definition in definitionsByItemType do
	if definition.family == "Storage" or definition.family == "Mining" then
		local previousItemType = definition.previousItemType
		if previousItemType == nil then
			if definition.tier ~= 1 then
				error(`[UpgradeCatalog] Starting {definition.family} item {itemType} must be tier 1`, 2)
			elseif definition.family == "Storage" then
				if startingStorageItemType ~= nil then
					error("[UpgradeCatalog] Storage progression has multiple starting items", 2)
				end
				startingStorageItemType = itemType
			else
				if startingPickaxeItemType ~= nil then
					error("[UpgradeCatalog] Mining progression has multiple starting items", 2)
				end
				startingPickaxeItemType = itemType
			end
		else
			local previousDefinition = definitionsByItemType[previousItemType]
			if
				previousDefinition == nil
				or previousDefinition.family ~= definition.family
				or previousDefinition.tier ~= definition.tier - 1
				or previousDefinition.hotbarSlot ~= definition.hotbarSlot
			then
				error(`[UpgradeCatalog] Invalid predecessor {previousItemType} for {itemType}`, 2)
			end

			if definition.family == "Storage" then
				if (definition.storageCapacity :: number) <= (previousDefinition.storageCapacity :: number) then
					error(`[UpgradeCatalog] Storage capacity must increase at {itemType}`, 2)
				end
			else
				if
					(definition.miningDamage :: number) <= (previousDefinition.miningDamage :: number)
					or definition.swingCooldownSeconds :: number
						>= (previousDefinition.swingCooldownSeconds :: number)
				then
					error(`[UpgradeCatalog] Mining stats must improve at {itemType}`, 2)
				end
			end
		end
	elseif definition.family == "Oxygen" then
		local previousTier = definition.previousTier :: number
		local previousMaximum = oxygenMaxByTier[previousTier]
		if previousMaximum == nil or (definition.maxOxygen :: number) <= previousMaximum then
			error(`[UpgradeCatalog] Oxygen maximum must increase at tier {definition.tier}`, 2)
		end
	end
end

if startingStorageItemType == nil or startingPickaxeItemType == nil then
	error("[UpgradeCatalog] Storage and mining progressions both need a starting item", 2)
end

local maximumOxygenTier = 0
for tier in oxygenMaxByTier do
	maximumOxygenTier = math.max(maximumOxygenTier, tier)
end
-- World generation places required content within reach of PLANNED_CRAFTED_TANK_MAX; a bigger final
-- tank only adds slack, a smaller one could strand content.
if oxygenMaxByTier[maximumOxygenTier] < GameConfig.OXYGEN.PLANNED_CRAFTED_TANK_MAX then
	error("[UpgradeCatalog] Final oxygen tier must be at least the planned crafted oxygen maximum", 2)
end

table.freeze(definitionsByItemType)
table.freeze(pickaxeStatsByItemType)
table.freeze(oxygenMaxByTier)
table.freeze(upgradeOutputsByItemType)

local STARTING_STORAGE_ITEM_TYPE = startingStorageItemType :: string
local STARTING_PICKAXE_ITEM_TYPE = startingPickaxeItemType :: string

local UpgradeCatalog = {}

function UpgradeCatalog.Get(itemType: string): UpgradeDefinition?
	return definitionsByItemType[itemType]
end

function UpgradeCatalog.IsUpgradeOutput(itemType: string): boolean
	return upgradeOutputsByItemType[itemType] == true
end

function UpgradeCatalog.IsStorageItem(itemType: string): boolean
	local definition = definitionsByItemType[itemType]
	return definition ~= nil and definition.family == "Storage"
end

function UpgradeCatalog.IsPickaxe(itemType: string): boolean
	local definition = definitionsByItemType[itemType]
	return definition ~= nil and definition.family == "Mining"
end

function UpgradeCatalog.IsRepairTool(itemType: string): boolean
	local definition = definitionsByItemType[itemType]
	return definition ~= nil and definition.family == "Repair"
end

function UpgradeCatalog.CanApplyLoadoutUpgrade(currentItemType: string?, upgradeItemType: string): boolean
	local definition = definitionsByItemType[upgradeItemType]
	return definition ~= nil
		and (definition.family == "Storage" or definition.family == "Mining")
		and (definition.previousItemType ~= nil or definition.family == "Storage")
		and definition.previousItemType == currentItemType
end

function UpgradeCatalog.CanApplyOxygenUpgrade(currentTier: number, upgradeItemType: string): boolean
	local definition = definitionsByItemType[upgradeItemType]
	return definition ~= nil and definition.family == "Oxygen" and definition.previousTier == currentTier
end

function UpgradeCatalog.GetOxygenMaxForTier(tier: number): number?
	return oxygenMaxByTier[tier]
end

function UpgradeCatalog.GetStorageCapacity(itemType: string): number?
	local definition = definitionsByItemType[itemType]
	if definition == nil or definition.family ~= "Storage" then
		return nil
	end
	return definition.storageCapacity
end

function UpgradeCatalog.GetPickaxeStats(itemType: string): PickaxeStats?
	return pickaxeStatsByItemType[itemType]
end

function UpgradeCatalog.GetStartingStorageItemType(): string
	return STARTING_STORAGE_ITEM_TYPE
end

function UpgradeCatalog.GetStartingPickaxeItemType(): string
	return STARTING_PICKAXE_ITEM_TYPE
end

function UpgradeCatalog.GetOxygenTierAttributeName(): string
	return CONFIG.OXYGEN_TIER_ATTRIBUTE_NAME
end

return table.freeze(UpgradeCatalog)
