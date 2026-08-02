--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)

export type TestReport = {
	weaponsTested: number,
	rechargeItemsTested: number,
}

local RangedWeaponTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[RangedWeaponTests] {message}`, 3)
	end
end

function RangedWeaponTests.Run(): TestReport
	local definitions = RangedWeaponCatalog.GetOrdered()
	local rechargeItemsTested = 0
	local seenAttributes: { [string]: boolean } = {}
	expect(#definitions > 0, "catalog contains no weapons")
	expect(table.isfrozen(definitions), "ordered weapon list is mutable")

	for _, definition in definitions do
		expect(table.isfrozen(definition), `{definition.id} definition is mutable`)
		expect(GameConfig.GROUND_TOOLS[definition.id] ~= nil, `{definition.id} is not a registered loadout item`)
		expect(
			definition.projectileMaximumDistanceStuds
				== definition.projectileSpeedStudsPerSecond * definition.projectileLifetimeSeconds,
			`{definition.id} projectile range is not derived from speed and lifetime`
		)
		expect(
			definition.detonationDistanceStuds <= definition.projectileMaximumDistanceStuds,
			`{definition.id} detonation distance exceeds its lifetime range`
		)
		expect(definition.explosionEffectName ~= "", `{definition.id} has no explosion effect`)
		expect(
			definition.chargePerShot <= definition.maxCharge,
			`{definition.id} cannot afford one shot at full charge`
		)
		expect(definition.maxCharge <= 65535, `{definition.id} charge does not fit the network packet`)
		expect(
			definition.fireIntervalSeconds
				>= GameConfig.RANGED_WEAPONS.REQUEST_WINDOW_SECONDS
					/ GameConfig.RANGED_WEAPONS.MAX_REQUESTS_PER_SECOND,
			`{definition.id} legitimate fire rate exceeds the request limiter`
		)
		local rechargeDefinition = RangedWeaponCatalog.GetRechargeItem(definition.rechargeItemType)
		expect(rechargeDefinition ~= nil, `{definition.id} has no registered recharge item`)
		local worldItemDefinition = GameConfig.WORLD_ITEMS.DEFINITIONS[definition.rechargeItemType]
		expect(worldItemDefinition ~= nil, `{definition.id} recharge item is not a world item`)
		expect(worldItemDefinition.storable == true, `{definition.id} recharge item is not storable`)
		if rechargeDefinition then
			expect(
				rechargeDefinition.chargeRestore <= 65535,
				`{definition.id} recharge does not fit the network packet`
			)
		end
		rechargeItemsTested += 1

		local chargeAttribute = RangedWeaponCatalog.GetChargeAttributeName(definition.id)
		local maximumChargeAttribute = RangedWeaponCatalog.GetMaxChargeAttributeName(definition.id)
		expect(not seenAttributes[chargeAttribute], `duplicate attribute {chargeAttribute}`)
		expect(not seenAttributes[maximumChargeAttribute], `duplicate attribute {maximumChargeAttribute}`)
		seenAttributes[chargeAttribute] = true
		seenAttributes[maximumChargeAttribute] = true
	end

	expect(RangedWeaponCatalog.Get("EnergyRifle") ~= nil, "EnergyRifle is missing")
	expect(GameConfig.CRAFTING.ENTRY_KEY_CODE == Enum.KeyCode.T, "crafting entry must use T")
	expect(GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE == Enum.KeyCode.E, "world interaction must use E")
	local recipe = CraftingCatalog.GetRecipe("EnergyRifle")
	expect(recipe ~= nil, "EnergyRifle recipe is missing")
	if recipe then
		expect(recipe.outputItemType == "EnergyRifle", "EnergyRifle recipe output is incorrect")
		expect(recipe.costs.Coal == 2, "EnergyRifle recipe must cost 2 Coal")
		expect(recipe.costs.Iron == 1, "EnergyRifle recipe must cost 1 Iron")
	end

	local report: TestReport = table.freeze({
		weaponsTested = #definitions,
		rechargeItemsTested = rechargeItemsTested,
	})
	print(`[RangedWeaponTests] Passed {report.weaponsTested} weapons and {report.rechargeItemsTested} recharge links`)
	return report
end

return table.freeze(RangedWeaponTests)
