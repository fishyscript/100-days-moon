--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local RangedAimAssistRules = require(ReplicatedStorage.Shared.Modules.RangedAimAssistRules)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local WorldItemPlacementRules = require(script.Parent.Parent.Modules.WorldItemPlacementRules)

export type TestReport = {
	weaponsTested: number,
	rechargeItemsTested: number,
	dropPlacementCasesTested: number,
	aimAssistCasesTested: number,
}

local RangedWeaponTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[RangedWeaponTests] {message}`, 3)
	end
end

local function expectVectorNear(actual: Vector3?, expected: Vector3, message: string)
	expect(actual ~= nil and ((actual :: Vector3) - expected).Magnitude <= 1e-5, message)
end

function RangedWeaponTests.Run(): TestReport
	local definitions = RangedWeaponCatalog.GetOrdered()
	local aimAssistConfig = GameConfig.RANGED_WEAPONS.TOUCH_AIM_ASSIST
	local presentationConfig = GameConfig.RANGED_WEAPONS.PRESENTATION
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
	-- The approved buff (release list item 2, 2026-11-05).
	local rifle = GameConfig.RANGED_WEAPONS.DEFINITIONS.EnergyRifle
	local enemies = GameConfig.ENEMIES
	local function shotsToKill(enemyType: string): number
		return math.ceil(enemies[enemyType].maxHealth / rifle.damage)
	end
	expect(shotsToKill("SwordAlien") == 3, "EnergyRifle must kill a SwordAlien in 3 shots")
	expect(shotsToKill("RifleAlien") == 3, "EnergyRifle must kill a RifleAlien in 3 shots")
	expect(shotsToKill("BruteAlien") == 6, "EnergyRifle must kill a BruteAlien in 6 shots")
	expect(rifle.maxCharge // rifle.chargePerShot == 20, "a full EnergyRifle charge must hold 20 shots")
	local battery = RangedWeaponCatalog.GetRechargeItem(rifle.rechargeItemType)
	expect(
		battery ~= nil and battery.chargeRestore // rifle.chargePerShot == 10,
		"a Battery must restore 10 EnergyRifle shots"
	)
	expect(
		rifle.damage / rifle.fireIntervalSeconds > GameConfig.MELEE.DAMAGE / GameConfig.MELEE.SWING_COOLDOWN_SECONDS,
		"EnergyRifle must out-damage the Space Knife"
	)
	expect(GameConfig.CRAFTING.ENTRY_KEY_CODE == Enum.KeyCode.T, "crafting entry must use T")
	expect(GameConfig.WORLD_ITEMS.CONTEXT_KEY_CODE == Enum.KeyCode.E, "world interaction must use E")
	expect(GameConfig.WORLD_ITEMS.COLLISION_GROUP_NAME == "Default", "world items must collide with terrain")
	expect(
		GameConfig.WORLD_ITEMS.DROP_FALLBACK_DISTANCE <= GameConfig.WORLD_ITEMS.DROP_DISTANCE,
		"loadout drop fallback cannot be farther than the preferred drop"
	)
	expect(GameConfig.GROUND_TOOLS.SpaceKnife.droppable == true, "SpaceKnife must remain droppable")
	expect(GameConfig.GROUND_TOOLS.EnergyRifle.droppable == true, "EnergyRifle must remain droppable")
	expect(aimAssistConfig.ENABLED == true, "touch aim assist must be enabled")
	expect(aimAssistConfig.SCREEN_RADIUS_PIXELS > 0, "touch aim-assist radius must be positive")
	expect(
		aimAssistConfig.MAX_DISTANCE_STUDS <= GameConfig.RANGED_WEAPONS.DEFINITIONS.EnergyRifle.detonationDistanceStuds,
		"touch aim assist cannot target beyond the rifle detonation distance"
	)
	expect(presentationConfig.POOL_SIZE >= 2, "local rifle presentation pool is too small")
	expect(
		presentationConfig.TRACER_LENGTH_STUDS
			< GameConfig.RANGED_WEAPONS.DEFINITIONS.EnergyRifle.detonationDistanceStuds,
		"local muzzle streak must not resemble a complete predicted projectile"
	)
	expect(
		presentationConfig.CAMERA_TOUCH_MULTIPLIER > 0 and presentationConfig.CAMERA_TOUCH_MULTIPLIER < 1,
		"touch recoil must remain reduced"
	)
	local recipe = CraftingCatalog.GetRecipe("EnergyRifle")
	expect(recipe ~= nil, "EnergyRifle recipe is missing")
	if recipe then
		expect(recipe.outputItemType == "EnergyRifle", "EnergyRifle recipe output is incorrect")
		-- 2 Iron and 3 Coal since 703b009 (2026-10-17), as in docs/CRAFTING_BALANCE.md.
		expect(recipe.costs.Coal == 3, "EnergyRifle recipe must cost 3 Coal")
		expect(recipe.costs.Iron == 2, "EnergyRifle recipe must cost 2 Iron")
	end

	local dropPlacementCasesTested = 0
	local clearance = GameConfig.WORLD_ITEMS.DROP_SURFACE_CLEARANCE_STUDS
	local flatPlacement = WorldItemPlacementRules.ResolveSurfacePosition(
		Vector3.zero,
		Vector3.yAxis,
		CFrame.new(),
		Vector3.new(2, 4, 6),
		clearance
	)
	expectVectorNear(flatPlacement, Vector3.new(0, 2 + clearance, 0), "flat-surface clearance is incorrect")
	dropPlacementCasesTested += 1

	local slopeNormal = Vector3.new(0, 1, 1).Unit
	local slopePlacement = WorldItemPlacementRules.ResolveSurfacePosition(
		Vector3.new(5, 7, 9),
		slopeNormal,
		CFrame.new(),
		Vector3.new(2, 2, 2),
		clearance
	)
	expectVectorNear(
		slopePlacement,
		Vector3.new(5, 7, 9) + slopeNormal * (math.sqrt(2) + clearance),
		"sloped-surface clearance is incorrect"
	)
	dropPlacementCasesTested += 1

	local rotatedPlacement = WorldItemPlacementRules.ResolveSurfacePosition(
		Vector3.zero,
		Vector3.yAxis,
		CFrame.Angles(0, 0, math.rad(90)),
		Vector3.new(2, 4, 2),
		clearance
	)
	expectVectorNear(rotatedPlacement, Vector3.new(0, 1 + clearance, 0), "rotated collider clearance is incorrect")
	dropPlacementCasesTested += 1

	expect(
		WorldItemPlacementRules.ResolveSurfacePosition(Vector3.zero, Vector3.zero, CFrame.new(), Vector3.one, clearance)
			== nil,
		"zero surface normal must be rejected"
	)
	dropPlacementCasesTested += 1

	local aimAssistCasesTested = 0
	local nearTarget = Instance.new("Model")
	nearTarget.Name = "NearTarget"
	local farTarget = Instance.new("Model")
	farTarget.Name = "FarTarget"
	local stableTarget = Instance.new("Model")
	stableTarget.Name = "StableTarget"
	local candidates: { RangedAimAssistRules.Candidate } = {
		{
			target = farTarget,
			aimPosition = Vector3.new(0, 0, 100),
			screenDistancePixels = 24,
			worldDistanceStuds = 100,
			stableId = "B",
		},
		{
			target = nearTarget,
			aimPosition = Vector3.new(0, 0, 40),
			screenDistancePixels = 12,
			worldDistanceStuds = 40,
			stableId = "C",
		},
		{
			target = stableTarget,
			aimPosition = Vector3.new(0, 0, 20),
			screenDistancePixels = 12,
			worldDistanceStuds = 40,
			stableId = "A",
		},
	}
	local selected = RangedAimAssistRules.SelectBest(
		candidates,
		aimAssistConfig.SCREEN_RADIUS_PIXELS,
		aimAssistConfig.MAX_DISTANCE_STUDS
	)
	expect(
		selected ~= nil and selected.target == stableTarget,
		"aim assist did not use deterministic nearest-screen selection"
	)
	aimAssistCasesTested += 1

	candidates[1].screenDistancePixels = aimAssistConfig.SCREEN_RADIUS_PIXELS + 1
	candidates[2].screenDistancePixels = aimAssistConfig.SCREEN_RADIUS_PIXELS + 1
	candidates[3].screenDistancePixels = aimAssistConfig.SCREEN_RADIUS_PIXELS + 1
	expect(
		RangedAimAssistRules.SelectBest(
			candidates,
			aimAssistConfig.SCREEN_RADIUS_PIXELS,
			aimAssistConfig.MAX_DISTANCE_STUDS
		) == nil,
		"aim assist selected a target outside the screen radius"
	)
	aimAssistCasesTested += 1

	candidates[1].screenDistancePixels = 0
	candidates[1].worldDistanceStuds = aimAssistConfig.MAX_DISTANCE_STUDS + 1
	expect(
		RangedAimAssistRules.SelectBest(
			{ candidates[1] },
			aimAssistConfig.SCREEN_RADIUS_PIXELS,
			aimAssistConfig.MAX_DISTANCE_STUDS
		) == nil,
		"aim assist selected a target outside the world-distance limit"
	)
	aimAssistCasesTested += 1
	nearTarget:Destroy()
	farTarget:Destroy()
	stableTarget:Destroy()

	local report: TestReport = table.freeze({
		weaponsTested = #definitions,
		rechargeItemsTested = rechargeItemsTested,
		dropPlacementCasesTested = dropPlacementCasesTested,
		aimAssistCasesTested = aimAssistCasesTested,
	})
	print(
		`[RangedWeaponTests] Passed {report.weaponsTested} weapons, {report.rechargeItemsTested} recharge links, {report.dropPlacementCasesTested} drop-placement cases, and {report.aimAssistCasesTested} aim-assist cases`
	)
	return report
end

return table.freeze(RangedWeaponTests)
