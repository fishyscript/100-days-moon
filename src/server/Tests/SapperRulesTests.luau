--!strict

-- The Sapper alien (docs/specs/exploration-content.md, phase 1): targeting and latching rules,
-- the raw fuel drain at every generator level, config validation, and its place in the raid
-- schedule at every party size.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShieldFuelRules = require(ReplicatedStorage.Shared.Modules.ShieldFuelRules)
local EnemyLatchRules = require(script.Parent.Parent.Modules.EnemyLatchRules)
local RaidWaveScaling = require(script.Parent.Parent.Modules.RaidWaveScaling)

type RaidWave = { [string]: number }

local SapperRulesTests = {}

local SAPPER = "SapperAlien"
local SWORD = "SwordAlien"
-- Sappers in a whole raid, by the tier's first day. They are unscaled, so every party size matches.
local EXPECTED_SAPPERS_BY_DAY: { [number]: number } = {
	[2] = 0,
	[3] = 0,
	[7] = 0,
	[10] = 0,
	[20] = 0,
	[25] = 1,
	[35] = 1,
	[50] = 2,
	[70] = 2,
	[85] = 2,
	[95] = 2,
}
-- Raid totals by party size 1, 2, 4 and 6 (audit-threat-death-coop.md, section 2). The day-25
-- tier copies day 20, and no total may move when a Sapper takes a Sword Alien's place.
local CHECKED_PARTY_SIZES = { 1, 2, 4, 6 }
local EXPECTED_TOTALS_BY_DAY: { [number]: { number } } = {
	[20] = { 7, 9, 11, 14 },
	[25] = { 7, 9, 11, 14 },
	[35] = { 11, 14, 17, 22 },
	[50] = { 13, 16, 20, 26 },
	[70] = { 15, 18, 24, 30 },
	[85] = { 18, 21, 29, 34 },
	[95] = { 21, 24, 32, 36 },
}

function SapperRulesTests.Run(): { casesTested: number }
	local checks = 0
	local function expect(condition: boolean, message: string)
		checks += 1
		assert(condition, `[SapperRulesTests] {message}`)
	end
	local function near(actual: number, expected: number): boolean
		return math.abs(actual - expected) < 1e-9
	end

	local enemies = GameConfig.ENEMIES
	local sapper = enemies.SapperAlien

	-- Definition: the approved starting values.
	expect(sapper.maxHealth == 40, "Sapper health is 40")
	expect(sapper.walkSpeed == 16, "Sapper walk speed is 16")
	expect(sapper.generatorFuelDrainPerSecond == 3, "Sapper drains 3 fuel per second")
	expect(sapper.attackDamage == 0 and sapper.shieldDamageRawUnits == 0, "Sapper deals no damage")
	expect(sapper.corpseFuelValue == enemies.SwordAlien.corpseFuelValue, "Sapper corpse fuels like a Sword Alien's")
	expect(sapper.templateName == enemies.SwordAlien.templateName, "Sapper reuses the Scythe rig")
	expect(sapper.modelScale == 0.7, "Sapper is the Scythe rig at 0.7 scale")
	expect(sapper.walkSpeed > GameConfig.SPRINT.WALK_SPEED, "a walking player cannot outpace a Sapper")
	expect(sapper.walkSpeed < GameConfig.SPRINT.SPRINT_SPEED, "a sprinting player catches a Sapper")
	local knifeDamage = GameConfig.MELEE.DAMAGE
	expect(math.ceil(sapper.maxHealth / knifeDamage) == 2, "two knife hits kill a Sapper")
	local found = false
	for _, enemyType in enemies.TYPES do
		found = found or enemyType == SAPPER
	end
	expect(found, "SapperAlien is a registered enemy type")
	expect(
		type(enemies.LATCH.COUNT_ATTRIBUTE_NAME) == "string" and enemies.LATCH.COUNT_ATTRIBUTE_NAME ~= "",
		"the latched count attribute is named in config"
	)
	expect(enemies.LATCH.STATE_NAME == "Latched", "the latched enemy state is named in config")

	-- Targeting: only the Sapper is a latcher, and a latcher never targets a player.
	for _, enemyType in enemies.TYPES do
		local definition = (enemies :: any)[enemyType]
		local isLatcher = EnemyLatchRules.IsLatcher(definition.generatorFuelDrainPerSecond)
		expect(isLatcher == (enemyType == SAPPER), `{enemyType} latcher flag`)
		expect(EnemyLatchRules.CanTargetPlayers(isLatcher) == (enemyType ~= SAPPER), `{enemyType} player targeting`)
		expect(
			EnemyLatchRules.GetDefinitionError(
				definition.generatorFuelDrainPerSecond,
				definition.attackMode,
				definition.attackDamage,
				definition.shieldDamageRawUnits
			) == nil,
			`{enemyType} passes latch validation`
		)
	end
	expect(not EnemyLatchRules.CanTargetPlayers(true), "a latcher never targets a player")
	expect(EnemyLatchRules.CanTargetPlayers(false), "other aliens still target players")

	-- Latching: every condition is required.
	expect(EnemyLatchRules.ShouldLatch(true, true, true, false, true, true, false), "a Sapper in reach latches")
	expect(not EnemyLatchRules.ShouldLatch(false, true, true, false, true, true, false), "other aliens never latch")
	expect(not EnemyLatchRules.ShouldLatch(true, false, true, false, true, true, false), "no latch after the run ends")
	expect(
		not EnemyLatchRules.ShouldLatch(true, true, false, false, true, true, false),
		"no latch before the generator first powers up"
	)
	expect(
		not EnemyLatchRules.ShouldLatch(true, true, true, true, true, true, false),
		"no latch while the generator is destroyed"
	)
	expect(not EnemyLatchRules.ShouldLatch(true, true, true, false, false, true, false), "no latch out of reach")
	expect(not EnemyLatchRules.ShouldLatch(true, true, true, false, true, false, false), "no latch through a wall")
	expect(not EnemyLatchRules.ShouldLatch(true, true, true, false, true, true, true), "a hit knocks a Sapper off")

	-- Config validation.
	local function definitionError(overrides: { [string]: any }): string?
		local definition: { [string]: any } = {
			attackMode = "Melee",
			attackDamage = 0,
			shieldDamageRawUnits = 0,
			generatorFuelDrainPerSecond = 3,
		}
		for key, value in overrides do
			definition[key] = value
		end
		return EnemyLatchRules.GetDefinitionError(
			definition.generatorFuelDrainPerSecond,
			definition.attackMode,
			definition.attackDamage,
			definition.shieldDamageRawUnits
		)
	end
	expect(definitionError({}) == nil, "a valid latcher passes")
	for _, drain in { 0, -1, math.huge, 0 / 0, "3" :: any } do
		expect(definitionError({ generatorFuelDrainPerSecond = drain }) ~= nil, "an invalid drain is rejected")
	end
	expect(definitionError({ attackMode = "Projectile" }) ~= nil, "a ranged latcher is rejected")
	expect(definitionError({ attackDamage = 5 }) ~= nil, "a latcher with player damage is rejected")
	expect(definitionError({ shieldDamageRawUnits = 1 }) ~= nil, "a latcher with generator damage is rejected")

	-- Fuel drain: raw units become a share of the level's fuel requirement.
	local generator = GameConfig.GENERATOR
	local firstActive = generator.FIRST_ACTIVE_LEVEL
	local maxLevel = #generator.LEVELS
	local maxPercent = generator.MAX_FUEL_PERCENT
	local drainPerSecond: number = sapper.generatorFuelDrainPerSecond
	local function drained(level: number, fuelPercent: number, rawUnits: number): number
		return ShieldFuelRules.ResolveRawDrain(
			level,
			fuelPercent,
			rawUnits,
			if level == maxLevel
				then generator.MAX_LEVEL_SHIELD_RAW_CAPACITY
				else generator.LEVELS[level].fuelRequirement,
			firstActive,
			maxLevel,
			0,
			maxPercent
		)
	end
	local expectedPercentPerSecond = { 3, 1, 0.4, 0.2 }
	for level = firstActive, maxLevel - 1 do
		local nextPercent = drained(level, 50, drainPerSecond)
		expect(
			near(50 - nextPercent, expectedPercentPerSecond[level]),
			`level {level}: one Sapper second costs {expectedPercentPerSecond[level]} percent`
		)
		expect(
			near((50 - nextPercent) / maxPercent * generator.LEVELS[level].fuelRequirement, drainPerSecond),
			`level {level}: one Sapper second costs 3 raw fuel`
		)
		expect(
			near(50 - drained(level, 50, drainPerSecond * 2), expectedPercentPerSecond[level] * 2),
			"two Sappers add"
		)
		expect(drained(level, 0.01, drainPerSecond * 100) == 0, `level {level}: the drain stops at zero`)
		expect(drained(level, 0, drainPerSecond) == 0, `level {level}: an unpowered generator stays at zero`)
		for _, rawUnits in { 0, -3, math.huge, 0 / 0 } do
			expect(drained(level, 50, rawUnits) == 50, `level {level}: an invalid drain changes nothing`)
		end
	end
	-- Level 5 burns fuel from its tank (playtest 2026-11-22, part 4), so a Sapper drains it too.
	expect(maxLevel == 5 and generator.MAX_LEVEL_SHIELD_RAW_CAPACITY == 1500, "level 5 has a 1500-fuel tank")
	expect(near(50 - drained(maxLevel, 50, drainPerSecond), 0.2), "level 5: one Sapper second costs 0.2 percent")
	expect(drained(maxLevel, 0, drainPerSecond) == 0, "level 5: zero fuel stays zero")
	expect(
		ShieldFuelRules.ResolveRawDrain(maxLevel + 1, 50, drainPerSecond, 1500, firstActive, maxLevel, 0, maxPercent)
			== 50,
		"a level above the maximum drains nothing"
	)
	expect(
		ShieldFuelRules.ResolveRawDrain(0, 50, drainPerSecond, 20, firstActive, maxLevel, 0, maxPercent) == 50,
		"no drain before the generator's first active level"
	)
	expect(
		ShieldFuelRules.ResolveRawDrain(1, 50, drainPerSecond, 0, firstActive, maxLevel, 0, maxPercent) == 50,
		"a zero fuel requirement never divides"
	)

	-- Raid schedule.
	local raids = GameConfig.RAIDS
	local unscaled: { [string]: boolean } = raids.UNSCALED_ENEMY_TYPES
	expect(unscaled[SAPPER] == true, "Sappers keep their count at every party size")
	local schedule: { any } = raids.SCHEDULE :: any
	local daysSeen = 0
	for _, raid in schedule do
		local expectedSappers = EXPECTED_SAPPERS_BY_DAY[raid.day]
		expect(expectedSappers ~= nil, `day {raid.day} tier is listed in this test`)
		daysSeen += 1
		local baseSappers = 0
		for waveIndex, rawWave in raid.waves do
			local wave = rawWave :: RaidWave
			baseSappers += wave[SAPPER] or 0
			expect((wave[SAPPER] or 0) <= 1, `day {raid.day} wave {waveIndex} holds at most one Sapper`)
			expect(
				RaidWaveScaling.GetMinimumTotal(wave, unscaled) <= raid.maxAlive,
				`day {raid.day} wave {waveIndex} fits its base maxAlive`
			)
		end
		expect(baseSappers == expectedSappers, `day {raid.day} has {expectedSappers} Sappers`)

		for partySize = 1, GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE do
			local multiplier = raids.PARTY_MULTIPLIERS[partySize]
			local effectiveCap = math.min(raids.GLOBAL_LIVING_ENEMY_CAP, raid.maxAlive + partySize - 1)
			local raidSappers = 0
			local raidTotal = 0
			for waveIndex, rawWave in raid.waves do
				local wave = rawWave :: RaidWave
				local scaled, total = RaidWaveScaling.Scale(wave, multiplier, effectiveCap, unscaled)
				local label = `day {raid.day} wave {waveIndex} party {partySize}`
				expect((scaled[SAPPER] or 0) == (wave[SAPPER] or 0), `{label}: Sapper count is not scaled`)
				local sum = 0
				for enemyType, count in scaled do
					sum += count
					expect(wave[enemyType] ~= nil and count >= 1, `{label}: {enemyType} is a configured type`)
				end
				expect(sum == total, `{label}: the total matches the wave`)
				expect(total <= raids.GLOBAL_LIVING_ENEMY_CAP, `{label}: within the raid living cap`)

				-- Put the Sword Aliens back: the wave total must be what it was before Sappers.
				local original: RaidWave = table.clone(wave)
				local sappers = original[SAPPER]
				if sappers ~= nil then
					original[SAPPER] = nil
					original[SWORD] = (original[SWORD] or 0) + sappers
				end
				local _, originalTotal = RaidWaveScaling.Scale(original, multiplier, effectiveCap)
				expect(total == originalTotal, `{label}: the Sapper did not change the wave total`)
				raidSappers += scaled[SAPPER] or 0
				raidTotal += total
			end
			expect(raidSappers == expectedSappers, `day {raid.day} party {partySize}: {expectedSappers} Sappers`)
			local expectedTotals = EXPECTED_TOTALS_BY_DAY[raid.day]
			local checkedIndex = table.find(CHECKED_PARTY_SIZES, partySize)
			if expectedTotals ~= nil and checkedIndex ~= nil then
				expect(
					raidTotal == expectedTotals[checkedIndex],
					`day {raid.day} party {partySize}: raid total {raidTotal}, expected {expectedTotals[checkedIndex]}`
				)
			end
		end
	end
	expect(daysSeen == 11, "the schedule has eleven tiers, with day 25 added")

	-- Scaling rule itself.
	local scaledWave, scaledTotal = RaidWaveScaling.Scale({ SwordAlien = 2, SapperAlien = 1 }, 2, 12, unscaled)
	expect(scaledTotal == 6 and scaledWave.SapperAlien == 1 and scaledWave.SwordAlien == 5, "others fill the wave")
	local proportional = RaidWaveScaling.Scale({ SwordAlien = 2, SapperAlien = 1 }, 2, 12)
	expect(proportional.SapperAlien == 2, "without the unscaled set, the old proportional rule applies")
	local onlySappers, onlyTotal = RaidWaveScaling.Scale({ SapperAlien = 2 }, 2, 12, unscaled)
	expect(onlyTotal == 2 and onlySappers.SapperAlien == 2, "a wave of only unscaled types does not grow")
	expect(
		not pcall(RaidWaveScaling.Scale, { SwordAlien = 1, SapperAlien = 3 }, 1, 3, unscaled),
		"a cap below the unscaled count is rejected"
	)
	expect(RaidWaveScaling.GetMinimumTotal({ SwordAlien = 4, SapperAlien = 2 }, unscaled) == 3, "minimum total")
	expect(RaidWaveScaling.GetMinimumTotal({ SwordAlien = 4, RifleAlien = 2 }, nil) == 2, "minimum without a set")

	return { casesTested = checks }
end

return SapperRulesTests
