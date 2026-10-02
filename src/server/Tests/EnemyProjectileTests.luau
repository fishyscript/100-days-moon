--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RangedWeaponCatalog = require(ReplicatedStorage.Shared.Modules.RangedWeaponCatalog)
local EnemyProjectileMath = require(script.Parent.Parent.Modules.EnemyProjectileMath)

export type TestReport = {
	intersectionsTested: number,
}

local EnemyProjectileTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[EnemyProjectileTests] {message}`, 3)
	end
end

local function expectNear(actual: number?, expected: number, message: string)
	expect(actual ~= nil and math.abs((actual :: number) - expected) <= 1e-5, message)
end

function EnemyProjectileTests.Run(): TestReport
	local config = GameConfig.ENEMIES.PROJECTILES
	expect(config.MAX_ACTIVE == 32, "global projectile cap changed")
	expect(config.MAX_PER_ENEMY == 2, "per-enemy projectile cap changed")
	expect(config.MAX_PER_ENEMY <= config.MAX_ACTIVE, "per-enemy cap exceeds the global cap")

	local rifle = RangedWeaponCatalog.Get("EnergyRifle")
	expect(rifle ~= nil, "EnergyRifle appearance definition is missing")
	if rifle then
		expect(rifle.projectileSpeedStudsPerSecond == 180, "player EnergyRifle speed must remain unchanged")
	end

	local intersectionsTested = 0
	local function testIntersection(
		start: Vector3,
		displacement: Vector3,
		center: Vector3,
		radius: number,
		expected: number?,
		message: string
	)
		local actual = EnemyProjectileMath.GetEnteringSegmentFraction(start, displacement, center, radius)
		if expected == nil then
			expect(actual == nil, message)
		else
			expectNear(actual, expected, message)
		end
		intersectionsTested += 1
	end

	testIntersection(Vector3.new(-10, 0, 0), Vector3.new(20, 0, 0), Vector3.zero, 5, 0.25, "direct entry")
	testIntersection(Vector3.new(-10, 5, 0), Vector3.new(20, 0, 0), Vector3.zero, 5, 0.5, "tangent entry")
	testIntersection(Vector3.new(-10, 5.01, 0), Vector3.new(20, 0, 0), Vector3.zero, 5, nil, "miss")
	testIntersection(Vector3.zero, Vector3.new(10, 0, 0), Vector3.zero, 5, nil, "inside start")
	testIntersection(Vector3.new(-10, 0, 0), Vector3.new(-5, 0, 0), Vector3.zero, 5, nil, "moving away")
	testIntersection(Vector3.new(-10, 0, 0), Vector3.new(4, 0, 0), Vector3.zero, 5, nil, "short segment")
	testIntersection(Vector3.new(-10, 0, 0), Vector3.zero, Vector3.zero, 5, nil, "zero displacement")
	testIntersection(Vector3.new(-10, 0, 0), Vector3.new(20, 0, 0), Vector3.zero, 0, nil, "invalid radius")

	local report: TestReport = table.freeze({
		intersectionsTested = intersectionsTested,
	})
	print(`[EnemyProjectileTests] Passed {report.intersectionsTested} shield intersection cases`)
	return report
end

return table.freeze(EnemyProjectileTests)
