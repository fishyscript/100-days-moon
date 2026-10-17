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
	expect(generator.RESTART_FUEL_REQUIREMENT == 50, "normal restart must retain its separate 50-raw requirement")
	expect(generator.ONBOARDING_FUEL_REQUIREMENT == 20, "opening startup must require only one corpse")
	for level = 1, 5 do
		expect(ShieldFuelRules.IsRestartRequired(level, 0, 1), `level {level}: empty shield needs restart`)
		expect(not ShieldFuelRules.IsRestartRequired(level, 0.01, 1), `level {level}: powered shield is not restarting`)
		expect(ShieldFuelRules.CanAcceptFuel(level, 0, 1, 5), `level {level}: broken shield accepts fuel`)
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
	expect(not ShieldFuelRules.CanAcceptFuel(5, 20, 1, 5), "powered max-level shield does not consume fuel")
	expect(ShieldFuelRules.CanAcceptFuel(4, 20, 1, 5), "normal level still accepts upgrade fuel")
	local progress, fuel, restarted =
		ShieldFuelRules.ResolveRestartAddition(90, 500, generator.RESTART_FUEL_REQUIREMENT, 100, 20)
	expect(progress == 100 and fuel == 20 and restarted, "oversized restart deposit is clamped")
	for _, amount in { 0, -1, math.huge, -math.huge, 0 / 0 } do
		progress, fuel, restarted =
			ShieldFuelRules.ResolveRestartAddition(40, amount, generator.RESTART_FUEL_REQUIREMENT, 100, 20)
		expect(progress == 40 and fuel == 0 and not restarted, "invalid restart fuel is rejected")
	end
	local level, normalFuel, upgraded =
		ShieldFuelRules.ResolveAddition(0, 0, 20, generator.ONBOARDING_FUEL_REQUIREMENT, 100, 50)
	expect(level == 1 and normalFuel == 50 and upgraded, "onboarding still advances to level 1 at half fuel")
	level, normalFuel, upgraded = ShieldFuelRules.ResolveAddition(3, 90, 75, 750, 100, 50)
	expect(level == 4 and normalFuel == 50 and upgraded, "normal level upgrade is preserved")
	local _, startupCredit =
		ShieldFuelRules.ResolveAddition(0, 0, 10 * 1.15, generator.ONBOARDING_FUEL_REQUIREMENT, 100, 50)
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
