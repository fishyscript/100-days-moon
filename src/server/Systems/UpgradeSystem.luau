--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local GeneratorRepairSystem = require(script.Parent.GeneratorRepairSystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local Oxygen = require(script.Parent.Oxygen)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

local UpgradeSystem = {
	Priority = 40,
}

local function canReceiveUpgrade(player: Player, itemType: string): boolean
	local definition = UpgradeCatalog.Get(itemType)
	if definition == nil or not UpgradeCatalog.IsUpgradeOutput(itemType) then
		return false
	elseif definition.family == "Oxygen" then
		return Oxygen.CanApplyCapacityUpgrade(player, itemType)
	elseif definition.family == "Repair" then
		return GeneratorRepairSystem.CanReceiveHammer(player)
	end
	return LoadoutSystem.CanReplaceItem(player, itemType)
end

local function applyUpgrade(player: Player, itemType: string): boolean
	local definition = UpgradeCatalog.Get(itemType)
	if definition == nil or not UpgradeCatalog.IsUpgradeOutput(itemType) then
		return false
	elseif definition.family == "Oxygen" then
		return Oxygen.TryApplyCapacityUpgrade(player, itemType)
	elseif definition.family == "Repair" then
		return GeneratorRepairSystem.TryGrantHammer(player)
	end
	return LoadoutSystem.TryReplaceItem(player, itemType)
end

function UpgradeSystem.Init()
	if not WorldItemSystem.RegisterUpgradeHandler(canReceiveUpgrade, applyUpgrade) then
		error("[UpgradeSystem] World-item upgrade handler was already registered", 2)
	end
end

return UpgradeSystem
