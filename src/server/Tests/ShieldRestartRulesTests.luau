--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShieldFuelRules = require(ReplicatedStorage.Shared.Modules.ShieldFuelRules)

local ShieldRestartRulesTests = {}

function ShieldRestartRulesTests.Run(): { casesTested: number }
	local checks = 0
	local function expect(condition: boolean, message: string)
		checks += 1
		assert(condition, `[ShieldRestartRulesTests] {message}`)
	end
	local function near(actual: number, expected: number): boolean
		return math.abs(actual - expected) < 0.000001
	end
	local generator = GameConfig.GENERATOR
	expect(type(ShieldFuelRules.ResolveEnemyShieldDamage) == "function", "enemy shield damage must use a pure rule")
	local swordDamage = GameConfig.ENEMIES.SwordAlien.shieldDamageRawUnits
	local levelOneDamage = ShieldFuelRules.ResolveEnemyShieldDamage(swordDamage, generator.LEVELS[1])
	expect(near(levelOneDamage, 1.05), "level 1 SwordAlien strike consumes 1.05 raw fuel")
	expect(
		near(levelOneDamage / generator.LEVELS[1].fuelRequirement * generator.MAX_FUEL_PERCENT, 1.05),
		"level 1 SwordAlien strike consumes 1.05 percent of 100 raw capacity"
	)
	local levelTwoDamage = ShieldFuelRules.ResolveEnemyShieldDamage(swordDamage, generator.LEVELS[2])
	expect(near(levelTwoDamage, 3), "level 2 SwordAlien strike still consumes 3 raw fuel")
	expect(
		near(levelTwoDamage / generator.LEVELS[2].fuelRequirement * generator.MAX_FUEL_PERCENT, 1),
		"level 2 SwordAlien strike still consumes 1 percent of 300 raw capacity"
	)
	for level = 3, 5 do
		expect(
			ShieldFuelRules.ResolveEnemyShieldDamage(swordDamage, generator.LEVELS[level]) == 3,
			`level {level}: SwordAlien shield damage is unchanged`
		)
	end
	expect(ShieldFuelRules.ResolveEnemyShieldDamage(swordDamage, {}) == 3, "missing multiplier preserves raw damage")
	for _, multiplier in { -1, math.huge, -math.huge, 0 / 0 } do
		expect(
			ShieldFuelRules.ResolveEnemyShieldDamage(swordDamage, { enemyShieldDamageMultiplier = multiplier }) == 3,
			"invalid multiplier falls back to unchanged raw damage"
		)
	end
	expect(
		ShieldFuelRules.ResolveEnemyShieldDamage(swordDamage, { enemyShieldDamageMultiplier = 0 }) == 0,
		"zero multiplier is valid"
	)
	expect(
		near(
			ShieldFuelRules.ResolveEnemyShieldDamage(
				GameConfig.ENEMIES.RifleAlien.shieldDamageRawUnits,
				generator.LEVELS[1]
			),
			0.7
		),
		"level 1 RifleAlien shield hit consumes 0.7 raw fuel"
	)
	expect(generator.RESTART_FUEL_REQUIREMENT == 50, "normal restart must retain its separate 50-raw requirement")
	expect(generator.ONBOARDING_FUEL_REQUIREMENT == 20, "opening startup must require only one corpse")
	for level = 1, 5 do
		expect(ShieldFuelRules.IsRestartRequired(level, 0, 1), `level {level}: empty shield needs restart`)
		expect(not ShieldFuelRules.IsRestartRequired(level, 0.01, 1), `level {level}: powered shield is not restarting`)
		expect(ShieldFuelRules.CanAcceptFuel(level, 0, 1, 5, 100), `level {level}: broken shield accepts fuel`)
		local progress, fuel, restarted =
			ShieldFuelRules.ResolveRestartAddition(0, 20, generator.RESTART_FUEL_REQUIREMENT, 100, 20)
		expect(near(progress, 40) and fuel == 0 and not restarted, `level {level}: partial restart stays offline`)
		progress, fuel, restarted =
			ShieldFuelRules.ResolveRestartAddition(progress, 29.5, generator.RESTART_FUEL_REQUIREMENT, 100, 20)
		expect(near(progress, 99) and fuel == 0 and not restarted, `level {level}: 99 percent stays offline`)
		expect(not ShieldFuelRules.IsActive(level, fuel, 1), `level {level}: partial charge gives no active shield`)
		progress, fuel, restarted =
			ShieldFuelRules.ResolveRestartAddition(progress, 0.5, generator.RESTART_FUEL_REQUIREMENT, 100, 20)
		expect(progress == 100 and fuel == 20 and restarted, `level {level}: exactly 50 raw fuel restores 20 percent`)
		expect(ShieldFuelRules.IsActive(level, fuel, 1), `level {level}: completed restart restores power`)
	end
	expect(not ShieldFuelRules.IsRestartRequired(0, 0, 1), "onboarding is not a broken shield")
	-- Level 5 burns fuel (playtest 2026-11-22, part 4): it takes fuel until its bar is full.
	expect(ShieldFuelRules.CanAcceptFuel(5, 20, 1, 5, 100), "a powered max-level generator below full takes fuel")
	expect(ShieldFuelRules.CanAcceptFuel(5, 99.9, 1, 5, 100), "a nearly full max-level generator still takes fuel")
	expect(not ShieldFuelRules.CanAcceptFuel(5, 100, 1, 5, 100), "a full max-level generator refuses fuel")
	expect(ShieldFuelRules.CanAcceptFuel(4, 100, 1, 5, 100), "a full lower level still takes fuel (it levels up)")
	expect(ShieldFuelRules.CanAcceptFuel(4, 20, 1, 5, 100), "normal level still accepts upgrade fuel")
	local maxLevel, maxFuel, maxLeveledUp = ShieldFuelRules.ResolveAddition(5, 50, 750, 1500, 100, 50, 5)
	expect(maxLevel == 5 and near(maxFuel, 100) and not maxLeveledUp, "filling the level-5 tank never levels up")
	maxLevel, maxFuel, maxLeveledUp = ShieldFuelRules.ResolveAddition(5, 90, 600, 1500, 100, 50, 5)
	expect(maxLevel == 5 and maxFuel == 100 and not maxLeveledUp, "level-5 overflow caps at a full bar")
	maxLevel, maxFuel, maxLeveledUp = ShieldFuelRules.ResolveAddition(5, 10, 56.25, 1500, 100, 50, 5)
	expect(maxLevel == 5 and near(maxFuel, 13.75) and not maxLeveledUp, "a Coal Chunk adds 3.75 percent at level 5")
	-- A piece goes into the level-5 tank only if it fits whole (full review, 2026-11-22).
	expect(ShieldFuelRules.FitsWhole(5, 96.25, 56.25, 1500, 5, 100), "a Coal Chunk fits with exactly its room left")
	expect(not ShieldFuelRules.FitsWhole(5, 96.3, 56.25, 1500, 5, 100), "a Coal Chunk waits when it would overflow")
	expect(not ShieldFuelRules.FitsWhole(5, 99.95, 56.25, 1500, 5, 100), "a drain tick's sliver doesn't eat a piece")
	expect(ShieldFuelRules.FitsWhole(4, 99, 750, 1500, 5, 100), "below the max level fuel always fits")
	for _, amount in { 0, -1, 0 / 0, math.huge } do
		expect(not ShieldFuelRules.FitsWhole(5, 10, amount, 1500, 5, 100), "an invalid amount never fits")
	end
	expect(not ShieldFuelRules.FitsWhole(5, 10, 5, 0, 5, 100), "a zero tank never fits")
	local progress, fuel, restarted =
		ShieldFuelRules.ResolveRestartAddition(90, 500, generator.RESTART_FUEL_REQUIREMENT, 100, 20)
	expect(progress == 100 and fuel == 20 and restarted, "oversized restart deposit is clamped")
	for _, amount in { 0, -1, math.huge, -math.huge, 0 / 0 } do
		progress, fuel, restarted =
			ShieldFuelRules.ResolveRestartAddition(40, amount, generator.RESTART_FUEL_REQUIREMENT, 100, 20)
		expect(progress == 40 and fuel == 0 and not restarted, "invalid restart fuel is rejected")
	end
	local level, normalFuel, upgraded =
		ShieldFuelRules.ResolveAddition(0, 0, 20, generator.ONBOARDING_FUEL_REQUIREMENT, 100, 50, 5)
	expect(level == 1 and normalFuel == 50 and upgraded, "onboarding still advances to level 1 at half fuel")
	level, normalFuel, upgraded = ShieldFuelRules.ResolveAddition(3, 90, 75, 750, 100, 50, 5)
	expect(level == 4 and normalFuel == 50 and upgraded, "normal level upgrade is preserved")
	local _, startupCredit =
		ShieldFuelRules.ResolveAddition(0, 0, 10 * 1.15, generator.ONBOARDING_FUEL_REQUIREMENT, 100, 50, 5)
	local restartCredit =
		ShieldFuelRules.ResolveRestartAddition(0, 10 * 1.15, generator.RESTART_FUEL_REQUIREMENT, 100, 20)
	expect(
		near(
			startupCredit * generator.ONBOARDING_FUEL_REQUIREMENT / 100,
			restartCredit * generator.RESTART_FUEL_REQUIREMENT / 100
		),
		"class multiplier must grant the same raw fuel toward distinct startup and restart requirements"
	)
	return { casesTested = checks }
end

return ShieldRestartRulesTests
