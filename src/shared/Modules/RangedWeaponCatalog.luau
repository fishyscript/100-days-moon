--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

export type WeaponDefinition = {
	id: string,
	damage: number,
	fireIntervalSeconds: number,
	projectileSpeedStudsPerSecond: number,
	projectileLifetimeSeconds: number,
	projectileMaximumDistanceStuds: number,
	detonationDistanceStuds: number,
	projectileRadiusStuds: number,
	projectileLengthStuds: number,
	projectileColor: Color3,
	explosionEffectName: string,
	maxCharge: number,
	chargePerShot: number,
	rechargeItemType: string,
}

export type RechargeDefinition = {
	itemType: string,
	chargeRestore: number,
}

type RawWeaponDefinition = {
	damage: number,
	fireIntervalSeconds: number,
	projectileSpeedStudsPerSecond: number,
	projectileLifetimeSeconds: number,
	detonationDistanceStuds: number,
	projectileRadiusStuds: number,
	projectileLengthStuds: number,
	projectileColor: Color3,
	explosionEffectName: string,
	maxCharge: number,
	chargePerShot: number,
	rechargeItemType: string,
}

type RawRechargeDefinition = {
	chargeRestore: number,
}

local CONFIG = GameConfig.RANGED_WEAPONS
local MAX_PACKET_INTEGER = 65535
local rawWeapons: { [string]: RawWeaponDefinition } = CONFIG.DEFINITIONS :: any
local rawRechargeItems: { [string]: RawRechargeDefinition } = CONFIG.RECHARGE_ITEMS :: any
local groundTools: { [string]: any } = GameConfig.GROUND_TOOLS :: any
local worldItems: { [string]: any } = GameConfig.WORLD_ITEMS.DEFINITIONS :: any

local definitionsById: { [string]: WeaponDefinition } = {}
local orderedDefinitions: { WeaponDefinition } = {}
local rechargeByItemType: { [string]: RechargeDefinition } = {}

local function isFiniteNumber(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function isPositiveFinite(value: number): boolean
	return isFiniteNumber(value) and value > 0
end

local function isPositiveInteger(value: number): boolean
	return isPositiveFinite(value) and value % 1 == 0
end

local function requireNonEmptyString(value: any, path: string)
	if type(value) ~= "string" or value == "" then
		error(`[RangedWeaponCatalog] {path} must be a non-empty string`, 3)
	end
end

for _, fieldName in
	{
		"CHARGE_ATTRIBUTE_PREFIX",
		"MAX_CHARGE_ATTRIBUTE_PREFIX",
		"TOOL_CHARGE_ATTRIBUTE_NAME",
		"TOOL_MAX_CHARGE_ATTRIBUTE_NAME",
		"MUZZLE_ATTACHMENT_NAME",
		"PROJECTILE_FOLDER_NAME",
		"PROJECTILE_COLLISION_GROUP_NAME",
		"MOBILE_BUTTON_NAME",
		"MOBILE_BUTTON_TEXT",
	}
do
	requireNonEmptyString(CONFIG[fieldName], `GameConfig.RANGED_WEAPONS.{fieldName}`)
end

if
	not isPositiveFinite(CONFIG.MAX_MUZZLE_DISTANCE_STUDS)
	or not isPositiveInteger(CONFIG.MAX_ACTIVE_PROJECTILES)
	or not isPositiveInteger(CONFIG.MAX_ACTIVE_PROJECTILES_PER_PLAYER)
	or CONFIG.MAX_ACTIVE_PROJECTILES_PER_PLAYER > CONFIG.MAX_ACTIVE_PROJECTILES
	or not isFiniteNumber(CONFIG.MAX_AIM_DISTANCE_PADDING_STUDS)
	or CONFIG.MAX_AIM_DISTANCE_PADDING_STUDS < 0
	or not isPositiveFinite(CONFIG.REQUEST_WINDOW_SECONDS)
	or not isPositiveInteger(CONFIG.MAX_REQUESTS_PER_SECOND)
	or not isFiniteNumber(CONFIG.SERVER_COOLDOWN_GRACE_SECONDS)
	or CONFIG.SERVER_COOLDOWN_GRACE_SECONDS < 0
then
	error("[RangedWeaponCatalog] Global ranged-weapon configuration is invalid", 2)
end

for itemType, rawDefinition in rawRechargeItems do
	local worldItemDefinition = worldItems[itemType]
	if
		type(itemType) ~= "string"
		or itemType == ""
		or type(rawDefinition) ~= "table"
		or not isPositiveInteger(rawDefinition.chargeRestore)
		or rawDefinition.chargeRestore > MAX_PACKET_INTEGER
		or type(worldItemDefinition) ~= "table"
		or worldItemDefinition.storable ~= true
	then
		error(`[RangedWeaponCatalog] Invalid recharge item definition for {tostring(itemType)}`, 2)
	end
	rechargeByItemType[itemType] = table.freeze({
		itemType = itemType,
		chargeRestore = rawDefinition.chargeRestore,
	})
end

for weaponId, rawDefinition in rawWeapons do
	if
		type(weaponId) ~= "string"
		or weaponId == ""
		or type(rawDefinition) ~= "table"
		or groundTools[weaponId] == nil
		or not isPositiveFinite(rawDefinition.damage)
		or not isPositiveFinite(rawDefinition.fireIntervalSeconds)
		or rawDefinition.fireIntervalSeconds < CONFIG.REQUEST_WINDOW_SECONDS / CONFIG.MAX_REQUESTS_PER_SECOND
		or CONFIG.SERVER_COOLDOWN_GRACE_SECONDS >= rawDefinition.fireIntervalSeconds
		or not isPositiveFinite(rawDefinition.projectileSpeedStudsPerSecond)
		or not isPositiveFinite(rawDefinition.projectileLifetimeSeconds)
		or not isPositiveFinite(rawDefinition.projectileSpeedStudsPerSecond * rawDefinition.projectileLifetimeSeconds)
		or not isPositiveFinite(rawDefinition.detonationDistanceStuds)
		or rawDefinition.detonationDistanceStuds > rawDefinition.projectileSpeedStudsPerSecond * rawDefinition.projectileLifetimeSeconds
		or not isPositiveFinite(rawDefinition.projectileRadiusStuds)
		or not isPositiveFinite(rawDefinition.projectileLengthStuds)
		or typeof(rawDefinition.projectileColor) ~= "Color3"
		or type(rawDefinition.explosionEffectName) ~= "string"
		or rawDefinition.explosionEffectName == ""
		or not isPositiveInteger(rawDefinition.maxCharge)
		or rawDefinition.maxCharge > MAX_PACKET_INTEGER
		or not isPositiveInteger(rawDefinition.chargePerShot)
		or rawDefinition.chargePerShot > rawDefinition.maxCharge
		or type(rawDefinition.rechargeItemType) ~= "string"
		or rechargeByItemType[rawDefinition.rechargeItemType] == nil
	then
		error(`[RangedWeaponCatalog] Invalid weapon definition for {tostring(weaponId)}`, 2)
	end

	local definition: WeaponDefinition = table.freeze({
		id = weaponId,
		damage = rawDefinition.damage,
		fireIntervalSeconds = rawDefinition.fireIntervalSeconds,
		projectileSpeedStudsPerSecond = rawDefinition.projectileSpeedStudsPerSecond,
		projectileLifetimeSeconds = rawDefinition.projectileLifetimeSeconds,
		projectileMaximumDistanceStuds = rawDefinition.projectileSpeedStudsPerSecond
			* rawDefinition.projectileLifetimeSeconds,
		detonationDistanceStuds = rawDefinition.detonationDistanceStuds,
		projectileRadiusStuds = rawDefinition.projectileRadiusStuds,
		projectileLengthStuds = rawDefinition.projectileLengthStuds,
		projectileColor = rawDefinition.projectileColor,
		explosionEffectName = rawDefinition.explosionEffectName,
		maxCharge = rawDefinition.maxCharge,
		chargePerShot = rawDefinition.chargePerShot,
		rechargeItemType = rawDefinition.rechargeItemType,
	})
	definitionsById[weaponId] = definition
	table.insert(orderedDefinitions, definition)
end

if #orderedDefinitions == 0 then
	error("[RangedWeaponCatalog] At least one ranged weapon is required", 2)
end

table.sort(orderedDefinitions, function(a, b)
	return a.id < b.id
end)
table.freeze(orderedDefinitions)

local RangedWeaponCatalog = {}

function RangedWeaponCatalog.Get(weaponId: string): WeaponDefinition?
	return definitionsById[weaponId]
end

function RangedWeaponCatalog.GetOrdered(): { WeaponDefinition }
	return orderedDefinitions
end

function RangedWeaponCatalog.GetRechargeItem(itemType: string): RechargeDefinition?
	return rechargeByItemType[itemType]
end

function RangedWeaponCatalog.GetChargeAttributeName(weaponId: string): string
	return CONFIG.CHARGE_ATTRIBUTE_PREFIX .. weaponId
end

function RangedWeaponCatalog.GetMaxChargeAttributeName(weaponId: string): string
	return CONFIG.MAX_CHARGE_ATTRIBUTE_PREFIX .. weaponId
end

return table.freeze(RangedWeaponCatalog)
