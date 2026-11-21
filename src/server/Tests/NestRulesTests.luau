--!strict

-- The Alien Nest fight (docs/specs/exploration-phase-2.md, build step 4): config validation, the
-- core and guard definitions, the enemy budgets, the guards' wake, the reinforcement total and
-- calls, the types drawn from a raid tier, drop sockets, the raid relief's tier, the landing's
-- lighting rule, the core's damage stages, the fighters' spawn lift, and the held Crimson cache in
-- the site's content.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.NestRules)

local NestRulesTests = {}

local CONFIG = GameConfig.NEST
local REINFORCEMENTS = CONFIG.REINFORCEMENTS
local ARRIVAL = CONFIG.ARRIVAL
local SCHEDULE: { any } = GameConfig.RAIDS.SCHEDULE :: any

local function find(composition: { Rules.WeightedType }, enemyType: string): number?
	for _, entry in composition do
		if entry.enemyType == enemyType then
			return entry.weight
		end
	end
	return nil
end

function NestRulesTests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, label: string): ()
		cases += 1
		assert(condition, `[NestRulesTests] {label}`)
	end

	-- Config
	local errors = Rules.ValidateConfig(CONFIG :: any)
	check(#errors == 0, `real config validates: {table.concat(errors, "; ")}`)
	local function invalid(path: { string }, value: any, label: string)
		local copy = table.clone(CONFIG) :: any
		if #path == 2 then
			copy[path[1]] = table.clone(copy[path[1]])
			copy[path[1]][path[2]] = value
		else
			copy[path[1]] = value
		end
		check(#Rules.ValidateConfig(copy) > 0, `refuses {label}`)
	end
	invalid({ "BUDGET" }, 0, "a zero budget")
	invalid({ "BUDGET" }, 2.5, "a fractional budget")
	invalid({ "WAKE_RADIUS_STUDS" }, 0 / 0, "a NaN wake radius")
	invalid({ "CORE_HEALTH" }, -1, "negative core health")
	invalid({ "RAID_RELIEF_TIERS" }, -1, "negative relief")
	invalid({ "NOTICE_TEXT" }, "", "an empty notice")
	invalid({ "SOCKETS" }, nil, "missing sockets")
	invalid({ "REINFORCEMENTS", "DELAY_SECONDS" }, 0, "a zero reinforcement delay")
	invalid({ "REINFORCEMENTS", "BASE_TOTAL" }, 1.5, "a fractional base total")
	invalid({ "ARRIVAL", "LEAD_SECONDS" }, REINFORCEMENTS.DELAY_SECONDS + 1, "a landing lead past the delay")
	invalid({ "CORE_STAGES" }, nil, "missing core stages")
	invalid({ "CORE_STAGES", "FOLDER" }, "", "an empty stage folder")
	invalid({ "CORE_STAGES", "STAGES" }, {}, "no stages")
	invalid(
		{ "CORE_STAGES", "STAGES" },
		{ { model = "Stage2", atOrBelowHealthFraction = 1 / 3 }, { model = "Stage3", atOrBelowHealthFraction = 2 / 3 } },
		"stage thresholds out of order"
	)
	invalid(
		{ "CORE_STAGES", "STAGES" },
		{ { model = "Stage2", atOrBelowHealthFraction = 1 } },
		"a stage at full health"
	)
	invalid({ "CORE_STAGES", "STAGES" }, { { model = "", atOrBelowHealthFraction = 0.5 } }, "an unnamed stage")
	invalid({ "SPAWN", "LIFT_STUDS" }, 0, "no spawn lift")
	invalid({ "CORE_HIDE_DELAY_SECONDS" }, -1, "a negative hide delay")
	invalid({ "SPAWN", "PROBE_DOWN_STUDS" }, 0 / 0, "a NaN spawn probe")
	invalid({ "ARRIVAL", "AT_ATTRIBUTE" }, ARRIVAL.POSITION_ATTRIBUTE, "two arrival attributes with one name")

	-- The agreed numbers
	check(CONFIG.CORE_HEALTH == 300, "the core takes 300 damage")
	check(CONFIG.WAKE_RADIUS_STUDS == 18, "the guards wake at 18 studs")
	check(CONFIG.BUDGET == 4, "at most 4 Nest aliens alive")
	check(REINFORCEMENTS.DELAY_SECONDS == 2.5, "a reinforcement lands 2.5 s after a kill")
	check(REINFORCEMENTS.BASE_TOTAL == 6 and REINFORCEMENTS.PER_EXTRA_PLAYER == 2, "6 + 2 per extra crew member")
	check(table.find(REINFORCEMENTS.EXCLUDED_TYPES, "SapperAlien") ~= nil, "no Sappers")
	check(CONFIG.RAID_RELIEF_TIERS == 1, "the relief is one tier")
	check(ARRIVAL.LIGHTING_RADIUS_STUDS == 40, "the lighting sweep within 40 studs")
	check(
		CONFIG.NOTICE_TEXT == "Nest destroyed. The ground goes quiet, and the next raid will be lighter.",
		"the spec's notice"
	)

	-- The core and the guards' types
	local core = (GameConfig.ENEMIES :: any)[CONFIG.CORE_ENEMY_TYPE]
	check(core ~= nil and core.inert == true, "the core is an inert enemy")
	check(core.maxHealth == CONFIG.CORE_HEALTH, "its health is the Nest's")
	check(core.attackMode == "Melee" and core.equipment.kind == "None", "it carries nothing")
	check(core.walkSpeed == 0, "it never moves")
	check(table.find(GameConfig.ENEMIES.TYPES, CONFIG.CORE_ENEMY_TYPE) == nil, "it isn't a registered fighter")
	check(
		core.codePlaceholder == nil and core.placeholderBall == nil,
		"the authored core is required (no stand-in ball)"
	)
	for _, enemyType in { CONFIG.RIFLE_GUARD_TYPE, REINFORCEMENTS.FALLBACK_TYPE } do
		check(table.find(GameConfig.ENEMIES.TYPES, enemyType) ~= nil, `{enemyType} is a registered fighter`)
	end
	check(
		(GameConfig.ENEMIES :: any)[CONFIG.RIFLE_GUARD_TYPE].attackMode == "Projectile",
		"the third guard is a Rifle Alien"
	)

	-- Budgets: every source fits in the global cap, the Nest's 4 included
	check(
		GameConfig.RAIDS.GLOBAL_LIVING_ENEMY_CAP
				+ GameConfig.MAP_GENERATION.CONTENT.MAX_LIVING_POI_ENEMIES
				+ GameConfig.BEACON.ATTACKERS.ENEMY_BUDGET
				+ GameConfig.BURROWER.BUDGET
				+ CONFIG.BUDGET
			== GameConfig.ENEMIES.GLOBAL_LIVING_CAP,
		"raid 12 + POI 4 + beacon 3 + Burrower 2 + Nest 4 = the cap"
	)
	check(GameConfig.ENEMIES.GLOBAL_LIVING_CAP == 25, "the cap is 25")
	check(Rules.HasRoom(3, CONFIG.BUDGET, true), "room under the Nest's budget")
	check(not Rules.HasRoom(4, CONFIG.BUDGET, true), "no room at the Nest's budget")
	check(not Rules.HasRoom(0, CONFIG.BUDGET, false), "no room when the global cap is full")

	-- The guards' wake
	local radius = CONFIG.WAKE_RADIUS_STUDS
	check(Rules.ShouldWake(false, false, 17.9, radius), "a player inside 18 studs wakes them")
	check(Rules.ShouldWake(false, false, 18, radius), "exactly 18 studs wakes them")
	check(not Rules.ShouldWake(false, false, 18.1, radius), "just outside does not")
	check(not Rules.ShouldWake(false, false, nil, radius), "nobody near does not")
	check(not Rules.ShouldWake(false, false, 0 / 0, radius), "a NaN distance does not")
	check(not Rules.ShouldWake(false, true, 5, radius), "they wake once")
	check(not Rules.ShouldWake(true, false, 5, radius), "not after the core has died")

	-- A core hit's chase (2A: a rifle can't take the core from beyond the guards' reach)
	invalid({ "CORE_HIT_CHASE_SECONDS" }, 0, "a zero chase")
	invalid({ "CORE_HIT_CHASE_SECONDS" }, 0 / 0, "a NaN chase")
	check(CONFIG.CORE_HIT_CHASE_SECONDS == 8, "a core hit sets the Nest on the shooter for 8 s")
	check(Rules.ChaseSecondsLeft(18, 10) == 8, "seconds left of a chase")
	check(Rules.ChaseSecondsLeft(10, 10) == 0, "a chase that just ran out")
	check(Rules.ChaseSecondsLeft(-math.huge, 10) == 0, "no chase")
	check(Rules.ChaseSecondsLeft(0 / 0, 10) == 0, "a NaN end")
	check(Rules.ChaseSecondsLeft(18, 0 / 0) == 0, "a NaN clock")

	-- The core's damage stages: 300 health, a new look at 200 and at 100
	local fractions: { number } = {}
	for _, stage in CONFIG.CORE_STAGES.STAGES do
		table.insert(fractions, stage.atOrBelowHealthFraction)
	end
	check(#fractions == 2, "two damage stages after the full-health look")
	check(
		CONFIG.CORE_STAGES.STAGES[1].model == "Stage2" and CONFIG.CORE_STAGES.STAGES[2].model == "Stage3",
		"the installed stage names"
	)
	local maxHealth = CONFIG.CORE_HEALTH
	check(Rules.CoreStageIndex(maxHealth, maxHealth, fractions) == 0, "full health keeps the authored look")
	check(Rules.CoreStageIndex(201, maxHealth, fractions) == 0, "above two thirds")
	check(Rules.CoreStageIndex(200, maxHealth, fractions) == 1, "at two thirds: stage 2")
	check(Rules.CoreStageIndex(101, maxHealth, fractions) == 1, "above one third")
	check(Rules.CoreStageIndex(100, maxHealth, fractions) == 2, "at one third: stage 3")
	check(Rules.CoreStageIndex(1, maxHealth, fractions) == 2, "nearly dead")
	check(Rules.CoreStageIndex(0 / 0, maxHealth, fractions) == 0, "NaN health")
	check(Rules.CoreStageIndex(100, 0, fractions) == 0, "no max health")
	check(Rules.CoreStageIndex(100, maxHealth, {}) == 0, "no stages")

	-- The fighters spawn over the ground: above the tallest root over its feet (the Rifle Alien's
	-- 3.91, measured on the template 2026-11-21), with clearance
	check(CONFIG.SPAWN.LIFT_STUDS > 3.91, "the spawn lift clears the Rifle Alien's legs")
	check(
		CONFIG.CORE_HIDE_DELAY_SECONDS < GameConfig.ENEMIES.OBJECTIVE_CORPSE_SECONDS,
		"the dead core is hidden before EnemySystem removes it"
	)

	-- How many reinforcements
	local function totalFor(participants: number): number
		return Rules.ReinforcementTotal(REINFORCEMENTS.BASE_TOTAL, REINFORCEMENTS.PER_EXTRA_PLAYER, participants)
	end
	check(totalFor(1) == 6, "solo: 6")
	check(totalFor(2) == 8, "a pair: 8")
	check(totalFor(4) == 12, "four: 12")
	check(totalFor(6) == 16, "six: 16")
	check(totalFor(0) == 6, "nobody counted counts as one")
	check(totalFor(0 / 0) == 6, "a NaN count counts as one")
	check(totalFor(2.7) == 8, "a fractional count rounds down")

	-- When one is called
	check(Rules.ShouldCallReinforcement(false, 0, 0, 6), "the first kill calls one")
	check(Rules.ShouldCallReinforcement(false, 4, 1, 6), "one more while under the total")
	check(not Rules.ShouldCallReinforcement(false, 5, 1, 6), "pending ones count toward the total")
	check(not Rules.ShouldCallReinforcement(false, 6, 0, 6), "none once the total has landed")
	check(not Rules.ShouldCallReinforcement(true, 0, 0, 6), "none once the core has died")
	-- Simulated fight: each landed alien is killed in turn; exactly the total land.
	do
		local landed, pending, calls = 0, 0, 0
		local livingAliens = 3 -- two Burrower guards and the Rifle Alien
		while livingAliens > 0 do
			livingAliens -= 1
			if Rules.ShouldCallReinforcement(false, landed, pending, totalFor(1)) then
				calls += 1
				pending += 1
			end
			if pending > 0 then
				pending -= 1
				landed += 1
				livingAliens += 1
			end
		end
		check(landed == 6 and calls == 6, `a solo fight lands exactly 6 ({landed})`)
	end

	-- Types from the day's raid tier, without Sappers
	local scouts = SCHEDULE[2]
	local scoutsComposition = Rules.ReinforcementComposition(scouts.waves, REINFORCEMENTS.EXCLUDED_TYPES)
	check(#scoutsComposition == 1 and scoutsComposition[1].enemyType == "SwordAlien", "Scouts send only Sword Aliens")
	local sapperTier: any = nil
	for index = 2, #SCHEDULE do
		for _, wave in SCHEDULE[index].waves do
			if (wave :: any).SapperAlien ~= nil then
				sapperTier = sapperTier or SCHEDULE[index]
			end
		end
	end
	check(sapperTier ~= nil, "a tier with Sappers exists to test against")
	local mixed = Rules.ReinforcementComposition(sapperTier.waves, REINFORCEMENTS.EXCLUDED_TYPES)
	check(find(mixed, "SapperAlien") == nil, "Sappers are left out")
	check(#mixed >= 1, "the rest of the tier remains")
	for index = 2, #mixed do
		check(mixed[index - 1].enemyType < mixed[index].enemyType, "the composition is in name order")
	end
	local made = Rules.ReinforcementComposition({ { SwordAlien = 2, RifleAlien = 1 }, { SwordAlien = 1 } }, {})
	check(find(made, "SwordAlien") == 3 and find(made, "RifleAlien") == 1, "counts add across waves")
	check(
		#Rules.ReinforcementComposition({ { SwordAlien = 0 / 0, RifleAlien = -1 } }, {}) == 0,
		"bad counts are ignored"
	)
	check(Rules.PickReinforcementType(made, 0, "X") == "RifleAlien", "the low end picks the first type")
	check(Rules.PickReinforcementType(made, 0.24, "X") == "RifleAlien", "a quarter of the rolls are Rifles")
	check(Rules.PickReinforcementType(made, 0.26, "X") == "SwordAlien", "the rest are Swords")
	check(Rules.PickReinforcementType(made, 0.9999, "X") == "SwordAlien", "the high end picks the last type")
	check(Rules.PickReinforcementType(made, 5, "X") == "SwordAlien", "a roll past 1 is clamped")
	check(Rules.PickReinforcementType(made, 0 / 0, "X") == "RifleAlien", "a NaN roll is treated as 0")
	check(Rules.PickReinforcementType({}, 0.5, "Fallback") == "Fallback", "nothing to pick: the fallback")
	for index = 2, #SCHEDULE do
		local composition = Rules.ReinforcementComposition(SCHEDULE[index].waves, REINFORCEMENTS.EXCLUDED_TYPES)
		check(#composition > 0, `{SCHEDULE[index].id} leaves something to send`)
		for _, entry in composition do
			check(table.find(GameConfig.ENEMIES.TYPES, entry.enemyType) ~= nil, `{entry.enemyType} is a fighter`)
		end
	end

	-- Drop sockets in turn
	local dropCount = #CONFIG.SOCKETS.DROPS
	check(dropCount == 4, "four drop sockets")
	check(Rules.DropSocketIndex(1, dropCount) == 1, "the first landing uses Drop_01")
	check(Rules.DropSocketIndex(4, dropCount) == 4, "the fourth uses Drop_04")
	check(Rules.DropSocketIndex(5, dropCount) == 1, "then it wraps")
	check(Rules.DropSocketIndex(0 / 0, dropCount) == 1, "a NaN sequence uses the first")
	check(Rules.DropSocketIndex(3, 0) == 1, "no sockets: index 1 (never called)")

	-- The raid relief's tier
	local first = 2
	check(Rules.RelievedTierIndex(5, first, 1) == 4, "one tier lower")
	check(Rules.RelievedTierIndex(2, first, 1) == 2, "never below Scouts")
	check(Rules.RelievedTierIndex(3, first, 5) == 2, "a large relief still stops at Scouts")
	check(Rules.RelievedTierIndex(5, first, 0) == 5, "no relief keeps the tier")
	check(Rules.RelievedTierIndex(5, first, -1) == 5, "a negative relief keeps the tier")
	check(SCHEDULE[first].id == "Scouts", "the first recurring tier is Scouts")

	-- The landing's lighting sweep
	check(Rules.ShouldSweepLighting(39, ARRIVAL.LIGHTING_RADIUS_STUDS), "close by: the sweep")
	check(not Rules.ShouldSweepLighting(41, ARRIVAL.LIGHTING_RADIUS_STUDS), "further: no sweep")
	check(not Rules.ShouldSweepLighting(nil, ARRIVAL.LIGHTING_RADIUS_STUDS), "no character: no sweep")

	-- The site's content: no POI guards (NestSystem runs the fight), a held Crimson cache
	local definition: any = (GameConfig.POIS.DEFINITIONS :: any)[GameConfig.EXPLORATION_PHASE_2.NEST.POI_ID]
	local profile: any = (GameConfig.POIS.CONTENT_PROFILES :: any)[definition.contentProfileId]
	check(#profile.enemies == 0 and #profile.consumables == 0 and #profile.astronauts == 0, "no POI content")
	check(#profile.lootProfileIds == 1, "one loot profile")
	local loot: any = (GameConfig.POIS.LOOT_PROFILES :: any)[profile.lootProfileIds[1]]
	check(loot.spawnKind == "Cache" and loot.cacheId == "CrimsonCache", "a Crimson cache")
	check(#loot.socketNames == 1 and loot.socketNames[1] == "Loot_01", "at Loot_01")
	check(loot.heldUntilReleased == true, "held until the core dies")
	check(profile.encounterActivationRadiusStuds > CONFIG.WAKE_RADIUS_STUDS, "the site wakes before the guards can")
	local sockets = GameConfig.EXPLORATION_PHASE_2.NEST.PLACEHOLDER.REQUIRED_SOCKETS.GameplaySockets
	for _, socketName in { CONFIG.SOCKETS.CORE, CONFIG.SOCKETS.RIFLE_GUARD } do
		check(table.find(sockets, socketName) ~= nil, `the placeholder has {socketName}`)
	end
	for _, list in { CONFIG.SOCKETS.BURROWER_GUARDS, CONFIG.SOCKETS.DROPS } do
		for _, socketName in list do
			check(table.find(sockets, socketName) ~= nil, `the placeholder has {socketName}`)
		end
	end
	return { casesTested = cases }
end

return NestRulesTests
