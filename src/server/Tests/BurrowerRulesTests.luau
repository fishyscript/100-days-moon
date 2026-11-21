--!strict

-- The Burrower ore ambush (docs/specs/exploration-phase-2.md): rock eligibility, the seeded roll and
-- its rate, dives per encounter, the kill's bonus ore, where it bursts out, what it does after its
-- dazed window, leaving a fight, diving toward a player, damage by state, the eruption circle,
-- choosing a rock to move into, the enemy definition and budget, and config validation.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local Rules = require(ReplicatedStorage.Shared.Modules.BurrowerRules)

local BurrowerRulesTests = {}

local CONFIG = GameConfig.BURROWER
local ROCKS = CONFIG.ROCKS
local ENCOUNTER = CONFIG.ENCOUNTER
local STATES = CONFIG.STATES
local BURIED_STATES = { STATES.BURROWING, STATES.SURFACING, STATES.RETREATING }

local function rock(overrides: { [string]: any }?): Rules.RockInfo
	local value: { [string]: any } = {
		nodeId = "Deposit-1",
		position = Vector3.new(0, 0, 0),
		requiredLevel = 3,
		placementMode = "Deposit",
		transient = false,
		openingCoal = false,
		unmined = true,
		originalSize = "Medium",
		occupied = false,
	}
	if overrides then
		for key, entry in overrides do
			value[key] = entry
		end
	end
	return value :: any
end

function BurrowerRulesTests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, label: string): ()
		cases += 1
		assert(condition, `[BurrowerRulesTests] {label}`)
	end

	-- Config
	local errors = Rules.ValidateConfig(CONFIG :: any)
	check(#errors == 0, `real config validates: {table.concat(errors, "; ")}`)
	check(CONFIG.ENABLED == false, "the ambush stays off until phase 2 is finished")
	local function invalid(path: { string }, value: any, label: string)
		local copy = table.clone(CONFIG) :: any
		if #path == 2 then
			copy[path[1]] = table.clone(copy[path[1]])
			copy[path[1]][path[2]] = value
		else
			copy[path[1]] = value
		end
		check(#Rules.ValidateConfig(copy) > 0, `rejects {label}`)
	end
	invalid({ "BUDGET" }, 0, "a zero budget")
	invalid({ "ROCKS", "OCCUPIED_CHANCE" }, 1.5, "a chance above 1")
	invalid({ "ROCKS", "MAX_OCCUPIED" }, -1, "a negative rock cap")
	invalid({ "ROCKS", "BONUS_ROCK_MULTIPLIER" }, -1, "a negative bonus multiplier")
	invalid({ "ENCOUNTER", "WINDUP_SECONDS" }, 0, "a zero windup")
	invalid({ "ENCOUNTER", "DIVES_MAX" }, 0, "fewer max dives than min")
	invalid({ "ENCOUNTER", "CONTACT_RADIUS_STUDS" }, 40, "a contact radius past the run-away radius")
	invalid({ "STATES", "SURFACING" }, STATES.BURROWING, "duplicate states")
	invalid({ "ANIMATIONS", "ERUPT" }, false, "a non-string clip")
	invalid({ "PRESENTATION", "ERUPT_EFFECT" }, "", "an unnamed eruption effect")
	invalid({ "PRESENTATION", "ROOT_WAIT_SECONDS" }, 0, "no root wait")
	invalid({ "PRESENTATION", "TRAIL_EFFECT_SECONDS" }, 3, "a trail shorter than a dig and the longest dive")

	-- The agreed numbers (exploration-content decisions, 2026-11-19/20)
	check(ENCOUNTER.WINDUP_SECONDS == 1.2, "a 1.2 s hard shake before it erupts")
	check(ENCOUNTER.ERUPT_DAMAGE == 30 and ENCOUNTER.ERUPT_RADIUS_STUDS == 6, "30 damage in a 6-stud circle")
	check(ENCOUNTER.EXPOSED_SECONDS == 3 and ENCOUNTER.EXPOSED_DAMAGE_SCALE == 2, "3 s dazed at double damage")
	check(ENCOUNTER.DIVES_MIN == 1 and ENCOUNTER.DIVES_MAX == 2, "one or two dives")
	-- Roblox's default 100 health, times the lowest class multiplier (ExpeditionClassState).
	local lowestMultiplier = 1
	for _, class in require(ReplicatedStorage.Shared.Config.ClassConfig).DEFINITIONS :: any do
		lowestMultiplier = math.min(lowestMultiplier, class.modifiers.maxHealthMultiplier)
	end
	check(ENCOUNTER.ERUPT_DAMAGE < 100 * lowestMultiplier, "one eruption cannot kill any class from full health")
	check(ROCKS.MIN_LEVEL == 3, "level-3 ring and beyond")
	check(ROCKS.BONUS_ROCK_MULTIPLIER == 1, "a kill drops one full rock's worth of ore")

	-- The enemy definition and its budget
	local definition = GameConfig.ENEMIES[CONFIG.ENEMY_TYPE]
	check(definition ~= nil, "the Burrower enemy type exists")
	check(table.find(GameConfig.ENEMIES.TYPES, CONFIG.ENEMY_TYPE) ~= nil, "the Burrower is a registered type")
	check(definition.maxHealth == 120, "120 health")
	check(definition.attackMode == "Melee" and definition.equipment.kind == "None", "a melee biter with no weapon")
	check(definition.attackDamage == 15 and definition.attackRange == 5.5, "a 15-damage bite with 5.5 reach")
	check(definition.damageCause == ENCOUNTER.DAMAGE_CAUSE, "its bite and eruption share a death cause")
	check(AnalyticsBuckets.DeathCause(ENCOUNTER.DAMAGE_CAUSE) == "Burrower", "deaths to it report the Burrower cause")
	check(definition.agentCanJump == false, "it never jumps")
	check(
		GameConfig.RAIDS.GLOBAL_LIVING_ENEMY_CAP
				+ GameConfig.MAP_GENERATION.CONTENT.MAX_LIVING_POI_ENEMIES
				+ GameConfig.BEACON.ATTACKERS.ENEMY_BUDGET
				+ CONFIG.BUDGET
			<= GameConfig.ENEMIES.GLOBAL_LIVING_CAP,
		"raid, POI, beacon and Burrower budgets fit in the global cap"
	)

	-- Eligibility
	check(Rules.IsEligibleRock(rock(), 3), "a level-3 deposit rock is eligible")
	check(Rules.IsEligibleRock(rock({ requiredLevel = 5 }), 3), "a level-5 deposit rock is eligible")
	check(not Rules.IsEligibleRock(rock({ requiredLevel = 2 }), 3), "a level-2 rock is not")
	check(not Rules.IsEligibleRock(rock({ placementMode = "Transient", transient = true }), 3), "meteor nodes are not")
	check(not Rules.IsEligibleRock(rock({ placementMode = "LegacyRegion" }), 3), "legacy region rocks are not")
	check(not Rules.IsEligibleRock(rock({ openingCoal = true }), 3), "the opening's coal is not")
	check(not Rules.IsEligibleRock(rock({ requiredLevel = 0 / 0 }), 3), "a NaN level is not")

	-- The roll: reproducible, and near its chance over many rocks
	local seed = 104729
	local first = Rules.RollOccupied(seed, "Deposit-77", ROCKS.OCCUPIED_CHANCE, CONFIG.SEED_NAMESPACE)
	check(
		Rules.RollOccupied(seed, "Deposit-77", ROCKS.OCCUPIED_CHANCE, CONFIG.SEED_NAMESPACE) == first,
		"a rock rolls the same way for the same seed"
	)
	local hits = 0
	local samples = 4000
	for index = 1, samples do
		if Rules.RollOccupied(seed, `Deposit-{index}`, ROCKS.OCCUPIED_CHANCE, CONFIG.SEED_NAMESPACE) then
			hits += 1
		end
	end
	-- The offline Random is a simple stand-in whose first draw clusters, so only a sanity range is
	-- checked here; Roblox's Random lands near the chance (Studio check).
	check(hits > 0 and hits < samples / 2, `some rocks are occupied and most are not ({hits}/{samples})`)
	check(not Rules.RollOccupied(seed, "x", 0, CONFIG.SEED_NAMESPACE), "a zero chance never occupies")
	check(Rules.RollOccupied(seed, "x", 1, CONFIG.SEED_NAMESPACE), "a chance of 1 always does")
	check(not Rules.RollOccupied(seed, "x", 0 / 0, CONFIG.SEED_NAMESPACE), "a NaN chance never does")

	-- The ore pocket's pinned rock: one of the pocket's, the same for a seed in any list order
	local pocket = {
		"LavaTube/LavaTube_01/Ore_01",
		"LavaTube/LavaTube_01/Ore_02",
		"LavaTube/LavaTube_01/Ore_03",
		"LavaTube/LavaTube_01/Ore_04",
		"LavaTube/LavaTube_01/Ore_05",
		"LavaTube/LavaTube_01/Ore_06",
	}
	local pinned = Rules.PickPinnedRock(seed, pocket, CONFIG.SEED_NAMESPACE)
	check(pinned ~= nil and table.find(pocket, pinned :: string) ~= nil, "the pinned rock is one of the pocket's")
	check(Rules.PickPinnedRock(seed, pocket, CONFIG.SEED_NAMESPACE) == pinned, "the same seed pins the same rock")
	local reversed: { string } = {}
	for index = #pocket, 1, -1 do
		table.insert(reversed, pocket[index])
	end
	check(Rules.PickPinnedRock(seed, reversed, CONFIG.SEED_NAMESPACE) == pinned, "the list's order doesn't matter")
	check(Rules.PickPinnedRock(seed, {}, CONFIG.SEED_NAMESPACE) == nil, "an empty pocket pins nothing")
	check(Rules.PickPinnedRock(seed, { "Only" }, CONFIG.SEED_NAMESPACE) == "Only", "a one-rock pocket pins that rock")
	local pinnedSeen: { [string]: boolean } = {}
	for index = 1, 60 do
		pinnedSeen[Rules.PickPinnedRock(index, pocket, CONFIG.SEED_NAMESPACE) :: string] = true
	end
	local pinnedVariety = 0
	for _ in pinnedSeen do
		pinnedVariety += 1
	end
	check(pinnedVariety > 1, `different seeds pin different rocks ({pinnedVariety} of {#pocket})`)

	-- Dives
	local seenOne, seenTwo = false, false
	for index = 1, 200 do
		local dives = Rules.RollDives(seed, `Encounter-{index}`, ENCOUNTER.DIVES_MIN, ENCOUNTER.DIVES_MAX, "Burrower")
		check(dives >= ENCOUNTER.DIVES_MIN and dives <= ENCOUNTER.DIVES_MAX, "dives stay in range")
		seenOne = seenOne or dives == 1
		seenTwo = seenTwo or dives == 2
	end
	check(seenOne and seenTwo, "both one and two dives happen")
	check(Rules.RollDives(seed, "k", 2, 2, "Burrower") == 2, "a fixed dive count")

	-- Bonus ore: a full rock's worth from MINING.REWARDS, 6, 4 or 2 items (the agreed numbers)
	local rewards = GameConfig.MINING.REWARDS :: any
	local function total(size: string, multiplier: number): (number, number, number)
		local fragments, chunks = Rules.FullRockItemCounts(rewards, size, multiplier)
		return fragments + chunks, fragments, chunks
	end
	local large, largeFragments, largeChunks = total("Large", ROCKS.BONUS_ROCK_MULTIPLIER)
	check(large == 6 and largeFragments == 3 and largeChunks == 3, `a large rock's Burrower drops 6 ({large})`)
	check((total("Medium", ROCKS.BONUS_ROCK_MULTIPLIER)) == 4, "a medium rock's drops 4")
	check((total("Small", ROCKS.BONUS_ROCK_MULTIPLIER)) == 2, "a small rock's drops 2")
	check((total("Large", 2)) == 12, "the multiplier scales it")
	check((total("Huge", 1)) == 0, "an unknown size drops nothing")
	check((total("Large", 0 / 0)) == 0, "a NaN multiplier drops nothing")

	-- Where it bursts out
	-- Rock radius 3 at the origin, miner 2 studs off its edge on +X, body 8 long and 5 wide.
	local rockAt = Vector3.new(0, 5, 0)
	local miner = Vector3.new(5, 6, 0)
	local spawn = Rules.SpawnPosition(rockAt, 3, miner, 1.5, 2.5)
	check(
		math.abs(spawn.X - 1.5) < 1e-6 and math.abs(spawn.Z - 7) < 1e-6 and spawn.Y == 5,
		"it bursts out beside the rock"
	)
	check(
		(Vector3.new(spawn.X, 0, spawn.Z) - Vector3.new(miner.X, 0, miner.Z)).Magnitude > 4,
		"its centre is clear of the miner"
	)
	local front = Rules.FrontPoint(spawn, miner - spawn, 4, ENCOUNTER.ERUPT_FRONT_FRACTION)
	check(
		Rules.IsInEruption(
			front,
			Vector3.new(miner.X, spawn.Y, miner.Z),
			ENCOUNTER.ERUPT_RADIUS_STUDS,
			ENCOUNTER.ERUPT_HEIGHT_TOLERANCE_STUDS
		),
		"a close miner is inside the eruption at its head"
	)
	local noMiner = Rules.SpawnPosition(rockAt, 3, nil, 1.5, 2.5)
	check(math.abs((noMiner - rockAt).Magnitude - math.sqrt(1.5 ^ 2 + 7 ^ 2)) < 1e-6, "any side without a miner")
	local onTop = Rules.SpawnPosition(rockAt, 3, Vector3.new(0, 9, 0), 1.5, 2.5)
	check(math.abs((onTop - rockAt).Magnitude - math.sqrt(1.5 ^ 2 + 7 ^ 2)) < 1e-6, "a miner standing on the rock")
	-- After a dive it surfaces SURFACE_DISTANCE + half its length from the player, facing them.
	local surfaced = Vector3.new(0, 0, 0)
	local player = Vector3.new(ENCOUNTER.SURFACE_DISTANCE_STUDS + 4, 0, 0)
	check(
		Rules.IsInEruption(
			Rules.FrontPoint(surfaced, player - surfaced, 4, ENCOUNTER.ERUPT_FRONT_FRACTION),
			player,
			ENCOUNTER.ERUPT_RADIUS_STUDS,
			ENCOUNTER.ERUPT_HEIGHT_TOLERANCE_STUDS
		),
		"a player who stays put is inside the eruption after a dive"
	)
	check(Rules.FrontPoint(surfaced, Vector3.new(0, 1, 0), 4, 0.75) == surfaced, "facing straight up: its centre")

	-- After the dazed window
	local contact, runAway = ENCOUNTER.CONTACT_RADIUS_STUDS, ENCOUNTER.RUN_AWAY_RADIUS_STUDS
	check(Rules.AfterExposed(5, 2, contact, runAway) == "Dive", "in contact with dives left: dive")
	check(Rules.AfterExposed(5, 0, contact, runAway) == "Fight", "in contact with no dives left: fight")
	check(Rules.AfterExposed(20, 2, contact, runAway) == "Fight", "near but not in contact: fight")
	check(Rules.AfterExposed(30, 2, contact, runAway) == "Relocate", "everyone ran: move rocks")
	check(Rules.AfterExposed(nil, 2, contact, runAway) == "Relocate", "nobody left in the run: move rocks")
	check(Rules.AfterExposed(0 / 0, 2, contact, runAway) == "Relocate", "a NaN distance: move rocks")

	-- The BurrowerEncounter event's outcome and dives (docs/specs/exploration-phase-2.md, "Analytics")
	check(Rules.EncounterOutcome(true, false, false, false) == "Killed", "a kill is Killed")
	check(Rules.EncounterOutcome(true, true, false, false) == "Killed", "a kill after the miner died is still Killed")
	check(Rules.EncounterOutcome(false, true, true, true) == "PlayerDied", "the miner died, then it dug away")
	check(Rules.EncounterOutcome(false, true, false, false) == "PlayerDied", "the miner died, then the run ended")
	check(Rules.EncounterOutcome(false, false, true, true) == "Escaped", "it dug into another rock")
	check(Rules.EncounterOutcome(false, false, true, false) == "Vanished", "it dug away with no rock to hide in")
	check(Rules.EncounterOutcome(true, false, true, true) == "Escaped", "a dug-away model never counts as a kill")
	check(Rules.EncounterOutcome(false, false, false, false) == "Ended", "cleared with the run")
	check(Rules.DivesUsed(2, 0) == 2 and Rules.DivesUsed(2, 1) == 1, "dives used are rolled minus left")
	check(Rules.DivesUsed(1, 1) == 0 and Rules.DivesUsed(0, 0) == 0, "no dives used")
	check(Rules.DivesUsed(1, 3) == 0, "never below 0")
	check(Rules.DivesUsed(0 / 0, 1) == 0 and Rules.DivesUsed(2, math.huge) == 0, "broken counts give 0")
	check(AnalyticsConfig.EVENTS.BurrowerEncounter == "BurrowerEncounter", "the encounter event name")

	-- Leaving a fight
	check(not Rules.ShouldLeaveFight(10, 12, ENCOUNTER.RUN_AWAY_SECONDS), "not yet after 2 s away")
	check(Rules.ShouldLeaveFight(10, 13, ENCOUNTER.RUN_AWAY_SECONDS), "leaves after 3 s with nobody near")

	-- Diving toward a player
	local speed, surface = ENCOUNTER.DIVE_SPEED_STUDS_PER_SECOND, ENCOUNTER.SURFACE_DISTANCE_STUDS
	local stepped, arrived = Rules.DiveStep(Vector3.new(0, 0, 0), Vector3.new(30, 2, 0), 0.5, speed, surface)
	check(math.abs(stepped.X - speed * 0.5) < 1e-6 and stepped.Y == 0 and not arrived, "a step moves at dive speed")
	local closing, closed = Rules.DiveStep(Vector3.new(20, 0, 0), Vector3.new(30, 0, 0), 1, speed, surface)
	check(math.abs(closing.X - (30 - surface)) < 1e-6 and closed, "it stops at the surfacing distance")
	local already, alreadyArrived = Rules.DiveStep(Vector3.new(28, 0, 0), Vector3.new(30, 0, 0), 1, speed, surface)
	check(already.X == 28 and alreadyArrived, "already close: surface where it is")
	local walked = Vector3.new(0, 0, 0)
	local done = false
	local steps = 0
	while not done and steps < 100 do
		walked, done = Rules.DiveStep(walked, Vector3.new(0, 0, 40), ENCOUNTER.STEP_SECONDS or 0.1, speed, surface)
		steps += 1
	end
	check(done and steps * 0.1 <= 40 / speed + 0.2, "a 40-stud dive arrives in about 40/speed seconds")

	-- Damage by state
	local function scale(state: string): number
		return Rules.DamageScale(state, STATES.EXPOSED, ENCOUNTER.EXPOSED_DAMAGE_SCALE, BURIED_STATES)
	end
	check(scale(STATES.EXPOSED) == 2, "double damage while dazed")
	check(scale(STATES.BURROWING) == 0, "no damage underground")
	check(scale(STATES.SURFACING) == 0, "no damage while surfacing")
	check(scale(STATES.RETREATING) == 0, "no damage while digging away")
	check(scale(STATES.ERUPTING) == 1, "normal damage while erupting")
	check(scale("Chasing") == 1, "normal damage in the fight")

	-- The eruption circle
	local center = Vector3.new(0, 10, 0)
	check(Rules.IsInEruption(center, Vector3.new(5.9, 12, 0), 6, 6), "inside the circle")
	check(not Rules.IsInEruption(center, Vector3.new(6.1, 10, 0), 6, 6), "just outside the circle")
	check(not Rules.IsInEruption(center, Vector3.new(0, 17, 0), 6, 6), "far above it")
	check(not Rules.IsInEruption(center, Vector3.new(0 / 0, 10, 0), 6, 6), "a NaN position is never hit")

	-- Choosing a rock to move into
	local origin = Vector3.new(0, 0, 0)
	local candidates = {
		rock({ nodeId = "far", position = Vector3.new(50, 0, 0) }),
		rock({ nodeId = "near-mined", position = Vector3.new(5, 0, 0), unmined = false }),
		rock({ nodeId = "near-taken", position = Vector3.new(6, 0, 0), occupied = true }),
		rock({ nodeId = "near-low", position = Vector3.new(7, 0, 0), requiredLevel = 1 }),
		rock({ nodeId = "good", position = Vector3.new(20, 0, 0) }),
		rock({ nodeId = "out-of-range", position = Vector3.new(80, 0, 0) }),
	}
	local chosen = Rules.ChooseRelocationRock(candidates, origin, ENCOUNTER.RELOCATE_RADIUS_STUDS, ROCKS.MIN_LEVEL)
	check(chosen ~= nil and chosen.nodeId == "good", "the nearest unmined, free, eligible rock in range")
	local lowChosen = Rules.ChooseRelocationRock(candidates, origin, ENCOUNTER.RELOCATE_RADIUS_STUDS, 1)
	check(lowChosen ~= nil and lowChosen.nodeId == "near-low", "a debug rock at a low level allows low rocks")
	check(
		Rules.ChooseRelocationRock({ candidates[6] }, origin, ENCOUNTER.RELOCATE_RADIUS_STUDS, 3) == nil,
		"nothing in range: no rock"
	)

	-- The uploaded rig's clips (docs/assets/burrower.md, "Clips"): every slot filled, and the rig
	-- is required now (no code stand-in, no missing clips).
	local function isAssetId(value: unknown): boolean
		return type(value) == "string" and string.match(value, "^rbxassetid://%d+$") ~= nil
	end
	for _, key in { "BURIED_IDLE", "BULGE", "ERUPT", "EXPOSED_IDLE", "DIG_AWAY" } do
		check(isAssetId((CONFIG.ANIMATIONS :: any)[key]), `BURROWER.ANIMATIONS.{key} holds an uploaded clip`)
	end
	local enemy = (GameConfig.ENEMIES :: any)[CONFIG.ENEMY_TYPE]
	for _, key in
		{
			"idleAnimationId",
			"attackAnimationId",
			"walkAnimationId",
			"jumpAnimationId",
			"fallAnimationId",
			"deathAnimationId",
		}
	do
		check(isAssetId(enemy[key]), `ENEMIES.BurrowerAlien.{key} holds an uploaded clip`)
	end
	check(
		enemy.walkAnimationId == enemy.jumpAnimationId and enemy.walkAnimationId == enemy.fallAnimationId,
		"Crawl fills jump and fall"
	)
	check(enemy.idleAnimationId == CONFIG.ANIMATIONS.EXPOSED_IDLE, "its fight idle is the ExposedIdle clip")
	check(enemy.codePlaceholder == nil and enemy.allowMissingAnimations == nil, "the rig and its clips are required")
	check(
		type(enemy.hipHeight) == "number" and enemy.hipHeight > 0,
		"a HipHeight above 0, or the non-colliding rig falls through the ground"
	)
	check(enemy.attackAnimationMarker == CONFIG.STRIKE_MARKER, "the bite lands on the Strike marker")
	check(enemy.attackWindupSeconds == 0.45, "the bite's windup matches its Strike marker at 0.45 s")
	check(ENCOUNTER.ERUPT_CLIP_SECONDS == 0.85, "the eruption waits out the 0.85 s Erupt clip")
	check(ENCOUNTER.ERUPT_STRIKE_FALLBACK_SECONDS == 0.5, "the fallback matches Erupt's Strike at 0.5 s")
	local deathClip = GameConfig.ENEMIES.DEATH_CLIP
	check(deathClip.FADE_SECONDS > 0 and deathClip.HOLD_BEFORE_END_SECONDS > 0, "the death clip's fade and hold")

	return { casesTested = cases }
end

return BurrowerRulesTests
