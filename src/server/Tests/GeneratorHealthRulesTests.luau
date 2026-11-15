--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.GeneratorHealthRules)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end
	local function close(a: number, b: number): boolean
		return math.abs(a - b) < 1e-9
	end
	local maxByLevel = { 250, 450, 700, 1000, 1400 }

	check(Rules.GetMaxHealth(1, maxByLevel) == 250 and Rules.GetMaxHealth(5, maxByLevel) == 1400, "max by level")
	check(Rules.GetMaxHealth(0, maxByLevel) == 0, "the onboarding level has no health")
	check(Rules.GetMaxHealth(6, maxByLevel) == 0 and Rules.GetMaxHealth(0 / 0, maxByLevel) == 0, "bad levels")
	check(Rules.GetMaxHealth(2.7, maxByLevel) == 450, "a fractional level floors")

	local health, removed = Rules.ApplyDamage(100, 3, 1)
	check(health == 97 and removed == 3, "a Sword hit removes 3")
	health, removed = Rules.ApplyDamage(100, 3, 0.35)
	check(close(health, 98.95) and close(removed, 1.05), "level 1 scales hits by 0.35")
	health, removed = Rules.ApplyDamage(2, 5, 1)
	check(health == 0 and removed == 2, "a hit never takes health below 0")
	health, removed = Rules.ApplyDamage(0, 5, 1)
	check(health == 0 and removed == 0, "a destroyed generator takes no more damage")
	health, removed = Rules.ApplyDamage(50, 0 / 0, 1)
	check(health == 50 and removed == 0, "NaN damage does nothing")
	health, removed = Rules.ApplyDamage(50, -4, 1)
	check(health == 50 and removed == 0, "negative damage cannot heal")
	health, removed = Rules.ApplyDamage(50, 4, 0 / 0)
	check(health == 46 and removed == 4, "a bad multiplier falls back to 1")

	health, removed = Rules.ApplyRepair(10, 250, 4, 0.25)
	check(health == 11 and removed == 1, "hands repair 4 per second")
	health, removed = Rules.ApplyRepair(248, 250, 12, 1)
	check(health == 250 and removed == 2, "repair stops at the maximum")
	health, removed = Rules.ApplyRepair(100, 250, 12, -1)
	check(health == 100 and removed == 0, "negative time repairs nothing")
	health, removed = Rules.ApplyRepair(300, 250, 12, 1)
	check(health == 250 and removed == 0, "health over a lowered maximum clamps")
	health, removed = Rules.ApplyRepair(10, 0, 12, 1)
	check(health == 10 and removed == 0, "no maximum, no repair")

	check(Rules.GetRepairRate(false, 4, 12) == 4 and Rules.GetRepairRate(true, 4, 12) == 12, "hammer rate")
	check(Rules.GetRepairRate(true, 4, 0 / 0) == 0, "a bad rate repairs nothing")

	check(Rules.IsDestroyed(0) and Rules.IsDestroyed(-1) and Rules.IsDestroyed(0 / 0), "destroyed at 0")
	check(not Rules.IsDestroyed(0.01), "any health left is alive")
	check(Rules.HasRecovered(75, 250, 30) and not Rules.HasRecovered(74.9, 250, 30), "recovers at 30 percent")
	check(not Rules.HasRecovered(75, 0, 30), "no maximum, no recovery")

	check(Rules.HasCriticalExpired(60, 60) and not Rules.HasCriticalExpired(59.9, 60), "the deadline")
	check(not Rules.HasCriticalExpired(100, nil) and not Rules.HasCriticalExpired(100, 0 / 0), "no deadline")

	check(Rules.GetRatio(125, 250) == 0.5 and Rules.GetRatio(400, 250) == 1, "bar ratio")
	check(Rules.GetRatio("x", 250) == 0 and Rules.GetRatio(10, 0) == 0, "bad bar values")

	check(close(Rules.ResolveRestartFuelPercent(50, 300, 100), 50 / 3), "restart credits the fuel paid")
	check(Rules.ResolveRestartFuelPercent(50, 1500, 100) < 20, "level 4 no longer refills 20 percent")
	check(Rules.ResolveRestartFuelPercent(500, 300, 100) == 100, "restart caps at a full bar")
	check(Rules.ResolveRestartFuelPercent(50, 0, 100) == 0, "no capacity, nothing credited")
	check(close(Rules.ResolveRestartFuelPercent(50, 1500, 100), 10 / 3), "level 5 uses its capacity")
	check(Rules.ResolveRestartFuelPercent(0 / 0, 300, 100) == 0, "a NaN payment credits nothing")
	return { casesTested = cases }
end

return Tests
