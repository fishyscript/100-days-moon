--!strict

-- The Signal Beacon (docs/specs/exploration-content.md, phase 1): config validation and the
-- enemy budget, the mast's damage tuning, the hold (progress, grace, loss, success), activation
-- gates, site marking, spawn and pod spot order, the model contract and placeholder, the supply
-- pod's cache, and EnemySystem's objective rules (EnemyObjectiveRules).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AirZoneRules = require(ReplicatedStorage.Shared.Modules.AirZoneRules)
local CacheLootRules = require(ReplicatedStorage.Shared.Modules.CacheLootRules)
local Rules = require(ReplicatedStorage.Shared.Modules.SignalBeaconRules)
local EnemyObjectiveRules = require(script.Parent.Parent.Modules.EnemyObjectiveRules)

local SignalBeaconRulesTests = {}

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return setmetatable(copy, getmetatable(value))
end

function SignalBeaconRulesTests.Run(): { casesTested: number }
	local checks = 0
	local function expect(condition: boolean, label: string): ()
		checks += 1
		assert(condition, `[SignalBeaconRulesTests] {label}`)
	end
	local function near(actual: number, expected: number, tolerance: number?): boolean
		return math.abs(actual - expected) <= (tolerance or 1e-9)
	end

	local CONFIG = GameConfig.BEACON
	local HOLD: Rules.HoldConfig = CONFIG.HOLD
	local MAST = CONFIG.MAST
	local ATTACKERS = CONFIG.ATTACKERS
	local ENEMIES = GameConfig.ENEMIES
	local raidCap = GameConfig.RAIDS.GLOBAL_LIVING_ENEMY_CAP
	local poiCap = GameConfig.MAP_GENERATION.CONTENT.MAX_LIVING_POI_ENEMIES
	local caches = GameConfig.CACHES.DEFINITIONS

	-- Config and the dedicated enemy budget.
	local enemyInfo: { [string]: Rules.EnemyInfo } = {}
	for _, enemyType in ENEMIES.TYPES do
		local definition = (ENEMIES :: any)[enemyType]
		enemyInfo[enemyType] = {
			attackMode = definition.attackMode,
			isLatcher = definition.generatorFuelDrainPerSecond ~= nil,
			strikeReach = definition.attackRange + ENEMIES.ATTACK_RANGE_PADDING_STUDS,
			leashRadius = definition.leashRadius,
		}
	end
	local globalCap = ENEMIES.GLOBAL_LIVING_CAP
	local errors = Rules.ValidateConfig(CONFIG, enemyInfo, globalCap, raidCap, poiCap, caches)
	expect(#errors == 0, `the real config is valid: {table.concat(errors, "; ")}`)
	expect(raidCap + poiCap + ATTACKERS.ENEMY_BUDGET <= globalCap, "raid + POI + beacon fit under the cap")
	local swords, sappers = 0, 0
	for _, spawn in ATTACKERS.SPAWNS do
		swords += if spawn.enemyType == "SwordAlien" then 1 else 0
		sappers += if spawn.enemyType == "SapperAlien" then 1 else 0
	end
	expect(swords == 2 and sappers == 1, "two Sword Aliens (the spec's Scythes) and a Sapper")
	local function rejects(mutate: (any) -> (), label: string): ()
		local fixture: any = { config = deepCopy(CONFIG), enemies = deepCopy(enemyInfo), globalCap = globalCap }
		mutate(fixture)
		expect(
			#Rules.ValidateConfig(fixture.config, fixture.enemies, fixture.globalCap, raidCap, poiCap, caches) > 0,
			`rejects {label}`
		)
	end
	rejects(function(t: any)
		t.globalCap = raidCap + poiCap + ATTACKERS.ENEMY_BUDGET - 1
	end, "a cap without room for the beacon")
	rejects(function(t: any)
		t.config.ATTACKERS.ENEMY_BUDGET = #ATTACKERS.SPAWNS - 1
	end, "more attackers than the budget")
	rejects(function(t: any)
		t.config.HOLD.SECONDS = 0
	end, "a zero hold")
	rejects(function(t: any)
		t.config.HOLD.SECONDS = 44.5
	end, "a fractional hold (printed with %d)")
	rejects(function(t: any)
		t.config.HOLD.COOLDOWN_SECONDS = 60.5
	end, "a fractional cooldown (printed with %d)")
	rejects(function(t: any)
		t.config.REWARD.COINS = 30.5
	end, "fractional Coins (printed with %d)")
	rejects(function(t: any)
		t.config.HOLD.TICK_SECONDS = 0 / 0
	end, "a NaN tick")
	rejects(function(t: any)
		t.config.HOLD.MAX_STEP_SECONDS = 0
	end, "a zero step cap")
	rejects(function(t: any)
		t.config.MAST.STRIKE_DAMAGE = {}
	end, "a striker with no damage")
	rejects(function(t: any)
		t.config.MAST.DRAIN_PER_SECOND = {}
	end, "a latcher with no drain")
	rejects(function(t: any)
		t.config.ATTACKERS.SPAWNS[1].enemyType = "RifleAlien"
	end, "a ranged attacker")
	rejects(function(t: any)
		t.config.ATTACKERS.SPAWNS[1].enemyType = "Nobody"
	end, "an unknown attacker")
	rejects(function(t: any)
		t.config.ATTACKERS.OFFSETS[1] = Vector3.new(5, 0, 5)
	end, "a spawn point inside the ring")
	rejects(function(t: any)
		t.config.POD.CACHE_ID = "Missing"
	end, "an unknown pod cache")
	rejects(function(t: any)
		t.config.ATTACKERS.PLAYER_LEASH_RADIUS_STUDS = t.config.ATTACKERS.PLAYER_AGGRO_RADIUS_STUDS - 1
	end, "a leash shorter than the aggro radius")
	rejects(function(t: any)
		t.config.ATTACKERS.PLAYER_LEASH_RADIUS_STUDS = nil
	end, "a missing leash")
	rejects(function(t: any)
		t.config.ATTACKERS.PLAYER_ANCHOR_RADIUS_STUDS = HOLD.RING_RADIUS_STUDS + 1
	end, "an anchor reaching past the ring")
	rejects(function(t: any)
		t.enemies.SwordAlien.leashRadius = 60
	end, "an anchor past a Sword Alien's spawn leash")
	rejects(function(t: any)
		t.config.ATTACKERS.PLAYER_AGGRO_RADIUS_STUDS = 8
	end, "an aggro radius that misses a crew member hugging the far side of the mast")
	rejects(function(t: any)
		t.config.POD.MAX_RELANDS = 1.5
	end, "a fractional reland count")
	rejects(function(t: any)
		t.config.STUDIO.STAND_OFFSET = Vector3.new(0, 0, -60)
	end, "a debug stand point outside the ring")
	rejects(function(t: any)
		t.config.TEXT.LOST = ""
	end, "missing text")
	rejects(function(t: any)
		t.config.PROMPT.MAX_DISTANCE_STUDS = 40
	end, "a prompt reaching outside the ring")

	-- The air zone (docs/specs/beacon-oxygen-zone.md): approved numbers, its validation, and the
	-- circle covering the hold ring.
	local AIR = CONFIG.AIR_ZONE
	expect(AIR.RADIUS_STUDS == 30 and AIR.REFILL_SECONDS == 3, "the approved air zone: 30 studs, full in 3 s")
	expect(AIR.REFILL_SECONDS == GameConfig.OXYGEN.REFILL_SECONDS, "the air zone refills at the dome's rate")
	expect(AIR.HEIGHT_TOLERANCE_STUDS == HOLD.RING_HEIGHT_TOLERANCE_STUDS, "the air zone's height matches the ring")
	rejects(function(t: any)
		t.config.AIR_ZONE.RADIUS_STUDS = 0
	end, "a zero air radius")
	rejects(function(t: any)
		t.config.AIR_ZONE.RADIUS_STUDS = HOLD.RING_RADIUS_STUDS - 1
	end, "an air zone smaller than the hold ring")
	rejects(function(t: any)
		t.config.AIR_ZONE.REFILL_SECONDS = 0
	end, "a zero air refill time")
	rejects(function(t: any)
		t.config.AIR_ZONE.REFILL_SECONDS = 0 / 0
	end, "a NaN air refill time")
	rejects(function(t: any)
		t.config.AIR_ZONE.HEIGHT_TOLERANCE_STUDS = -1
	end, "a negative air height tolerance")
	rejects(function(t: any)
		t.config.AIR_ZONE.HEIGHT_TOLERANCE_STUDS = HOLD.RING_HEIGHT_TOLERANCE_STUDS - 1
	end, "an air zone lower than the hold ring")
	rejects(function(t: any)
		t.config.AIR_ZONE.FALLBACK_BEAM_HEIGHT_STUDS = math.huge
	end, "an infinite fallback column height")
	rejects(function(t: any)
		t.config.AIR_ZONE.ZONE_ID_PREFIX = ""
	end, "an empty air zone id prefix")
	local mastBase = Vector3.new(200, 12, -80)
	local airZone = Rules.BuildAirZone(mastBase, AIR)
	expect(AirZoneRules.ValidateZone(airZone) == nil, "the built air zone is valid")
	expect(
		airZone.center == mastBase
			and airZone.radius == AIR.RADIUS_STUDS
			and airZone.heightTolerance == AIR.HEIGHT_TOLERANCE_STUDS
			and airZone.refillSeconds == AIR.REFILL_SECONDS,
		"the air zone is centred on the mast base with the config's numbers"
	)
	for _, point in
		{
			Vector3.new(200 + HOLD.RING_RADIUS_STUDS, 12, -80),
			Vector3.new(200, 12 + HOLD.RING_HEIGHT_TOLERANCE_STUDS, -80 - HOLD.RING_RADIUS_STUDS),
			Vector3.new(218, 12 - HOLD.RING_HEIGHT_TOLERANCE_STUDS, -56),
		}
	do
		expect(
			Rules.IsInsideRing(mastBase, point, HOLD.RING_RADIUS_STUDS, HOLD.RING_HEIGHT_TOLERANCE_STUDS)
				and AirZoneRules.IsInside(airZone, point),
			"every point of the hold ring has air"
		)
	end
	expect(not AirZoneRules.IsInside(airZone, Vector3.new(231, 12, -80)), "past the radius has no air")

	-- The state machine: every sequence a mast can go through.
	local function run(events: { string }): Rules.State
		local state: Rules.State = "Dormant"
		for _, event in events do
			state = Rules.Transition(state, event :: Rules.Event)
		end
		return state
	end
	expect(run({ "Activate" }) == "Active", "switching on")
	expect(run({ "Activate", "Success" }) == "Done", "a held beacon is done")
	expect(run({ "Activate", "LeftRing" }) == "Cooldown", "leaving the ring starts the cooldown")
	expect(run({ "Activate", "MastDestroyed" }) == "Cooldown", "losing the mast starts the cooldown")
	expect(run({ "Activate", "LeftRing", "CooldownOver" }) == "Dormant", "the cooldown ends")
	expect(run({ "Activate", "LeftRing", "Activate" }) == "Cooldown", "no switching on during the cooldown")
	expect(run({ "Activate", "LeftRing", "CooldownOver", "Activate", "Success" }) == "Done", "a retry succeeds")
	expect(run({ "Activate", "Interrupted" }) == "Dormant", "an interrupted attempt is dropped")
	for _, event in { "Activate", "Success", "LeftRing", "MastDestroyed", "CooldownOver", "Interrupted" } do
		expect(run({ "Activate", "Success", event }) == "Done", `Done is final ({event})`)
	end
	expect(run({ "Activate", "Success", "Reset" }) == "Dormant", "only a run reset clears Done")
	expect(run({ "Activate", "LeftRing", "Interrupted" }) == "Cooldown", "a removed model keeps its cooldown")
	expect(run({ "Success" }) == "Dormant" and run({ "CooldownOver" }) == "Dormant", "nothing else moves Dormant")
	-- The same sequences driven by the hold step's outcomes.
	local function attempt(insideFor: number, outsideFor: number, damage: number): Rules.State
		local state: Rules.State = Rules.Transition("Dormant" :: Rules.State, "Activate" :: Rules.Event)
		local attemptHold = Rules.ApplyDamage(Rules.NewHold(MAST.MAX_HEALTH), damage)
		local result: Rules.Outcome = "Running"
		local elapsed = 0
		while result == "Running" and elapsed < 200 do
			local inside = elapsed < insideFor or elapsed >= insideFor + outsideFor
			attemptHold, result = Rules.StepHold(attemptHold, HOLD.TICK_SECONDS, inside, HOLD)
			elapsed += HOLD.TICK_SECONDS
		end
		if result ~= "Running" then
			state = Rules.Transition(state, result :: Rules.Event)
		end
		return state
	end
	expect(attempt(math.huge, 0, 0) == "Done", "held for the whole time: done")
	expect(attempt(10, HOLD.GRACE_SECONDS, 0) == "Done", "stepping out for the grace and back still succeeds")
	expect(attempt(10, HOLD.GRACE_SECONDS + 1, 0) == "Cooldown", "out past the grace: cooldown")
	expect(attempt(math.huge, 0, MAST.MAX_HEALTH) == "Cooldown", "a dead mast: cooldown")

	-- Damage tuning: two unattended Sword Aliens destroy a full mast in about 20 s; a latched
	-- Sapper alone in about 30 s.
	local sword = ENEMIES.SwordAlien
	local strikeInterval =
		math.max(sword.attackCooldownSeconds, sword.attackWindupSeconds + sword.attackRecoverySeconds)
	local twoSwordsPerSecond = 2 * MAST.STRIKE_DAMAGE.SwordAlien / strikeInterval
	expect(near(MAST.MAX_HEALTH / twoSwordsPerSecond, 20, 1.5), "two Sword Aliens: about 20 s")
	expect(near(MAST.MAX_HEALTH / MAST.DRAIN_PER_SECOND.SapperAlien, 30, 1.5), "a Sapper alone: about 30 s")
	expect(ENEMIES.SapperAlien.generatorFuelDrainPerSecond ~= nil, "the Sapper is a latcher")

	-- A modelled attempt (not the engine): strikes every strikeInterval from arrival, the Sapper
	-- latched from its arrival. Arrival = spawn delay + 45 studs at walk speed.
	local function simulate(swordStops: { number }, sapperLatched: { number }): (Rules.Outcome, number)
		local hold = Rules.NewHold(MAST.MAX_HEALTH)
		local tick = HOLD.TICK_SECONDS
		local swordArrive = 2 + 45 / sword.walkSpeed
		local nextStrike = { swordArrive, swordArrive + strikeInterval / 2 }
		local t = 0
		while t < 120 do
			t += tick
			for index = 1, 2 do
				while t >= nextStrike[index] and nextStrike[index] < swordStops[index] do
					hold = Rules.ApplyDamage(hold, MAST.STRIKE_DAMAGE.SwordAlien)
					nextStrike[index] += strikeInterval
				end
			end
			local latched = if t >= sapperLatched[1] and t < sapperLatched[2] then 1 else 0
			hold = Rules.ApplyDrain(hold, latched, MAST.DRAIN_PER_SECOND.SapperAlien, tick)
			local outcome: Rules.Outcome
			hold, outcome = Rules.StepHold(hold, tick, true, HOLD)
			if outcome ~= "Running" then
				return outcome, hold.health / hold.maxHealth
			end
		end
		return "Running", hold.health / hold.maxHealth
	end
	local sapperArrive = 12 + 45 / ENEMIES.SapperAlien.walkSpeed
	-- Who gets pulled off the mast, from EnemyObjectiveRules.ChooseNearbyPlayer and the geometry: a
	-- striking Sword Alien stands up to MAST.HIT_RADIUS + its reach from the mast's axis, on the side
	-- it came from (its first spawn offset). A crew member at `player` (mast frame, horizontal) pulls
	-- it if the rule takes them there.
	local swordReach = sword.attackRange + ENEMIES.ATTACK_RANGE_PADDING_STUDS
	local holdDistance = MAST.HIT_RADIUS_STUDS + swordReach
	local swordArrive = 2 + 45 / sword.walkSpeed
	local reachConfig = EnemyObjectiveRules.GetPlayerReach({
		id = "Model",
		position = Vector3.zero,
		hitRadius = MAST.HIT_RADIUS_STUDS,
		onStrike = function(_enemyType: string) end,
		playerAggroRadius = ATTACKERS.PLAYER_AGGRO_RADIUS_STUDS,
		playerLeashRadius = ATTACKERS.PLAYER_LEASH_RADIUS_STUDS,
		playerAnchorRadius = ATTACKERS.PLAYER_ANCHOR_RADIUS_STUDS,
	}, true)
	local function swordDirection(index: number): Vector3
		local offset: Vector3 = ATTACKERS.OFFSETS[ATTACKERS.SPAWNS[index].firstOffset]
		return Vector3.new(offset.X, 0, offset.Z).Unit
	end
	local function swordStops(player: Vector3): { number }
		local stops: { number } = {}
		for index = 1, 2 do
			local alien = swordDirection(index) * holdDistance
			local pulled = EnemyObjectiveRules.ChooseNearbyPlayer(reachConfig, nil, {
				{
					player = "Crew",
					alive = true,
					toAlien = (player - alien).Magnitude,
					toObjective = player.Magnitude,
				},
			}) ~= nil
			stops[index] = if pulled then swordArrive else math.huge
		end
		return stops
	end
	-- Hugging the mast on the far side from the first Sword Alien: the worst case for aggro.
	local hugging = swordDirection(1) * -(MAST.HIT_RADIUS_STUDS + ATTACKERS.PLAYER_HALF_WIDTH_STUDS)
	local huggingStops = swordStops(hugging)
	expect(huggingStops[1] == swordArrive and huggingStops[2] == swordArrive, "hugging the mast pulls both off it")
	-- In the ring but 20 studs out on the far side: neither is pulled, and the mast is lost.
	local away = swordDirection(1) * -20
	local awayStops = swordStops(away)
	expect(awayStops[1] == math.huge and awayStops[2] == math.huge, "a crew member far from the mast pulls neither")
	local lost = simulate(awayStops, { sapperArrive, math.huge })
	expect(lost == "MastDestroyed", "a mast nobody stands by is lost")
	-- Quick: both Sword Aliens killed by about 11 s, the Sapper 3 s after it latches.
	local quickOutcome, quickHealth = simulate(huggingStops, { sapperArrive, sapperArrive + 3 })
	expect(
		quickOutcome == "Success" and quickHealth > 0.8,
		`a quick defender at the mast keeps most of it ({quickHealth})`
	)
	-- Slow: still busy with the Sword Aliens until 17 s, the Sapper killed 8 s after that.
	local slowOutcome, slowHealth = simulate(huggingStops, { sapperArrive, 17 + 8 })
	expect(
		slowOutcome == "Success" and slowHealth > 0.5 and slowHealth < 0.8,
		`a slow defender at the mast keeps about two thirds ({slowHealth})`
	)

	-- The hold.
	local hold = Rules.NewHold(300)
	expect(hold.health == 300 and hold.maxHealth == 300 and hold.progressSeconds == 0, "a new hold")
	expect(Rules.NewHold(0 / 0).maxHealth == 1, "a bad max health is clamped")
	local outcome: Rules.Outcome
	local ticks = 0
	repeat
		hold, outcome = Rules.StepHold(hold, 0.25, true, HOLD)
		ticks += 1
	until outcome ~= "Running" or ticks > 1000
	expect(
		outcome == "Success" and ticks == HOLD.SECONDS / 0.25,
		`the whole hold in 0.25 s steps with someone inside succeeds ({ticks})`
	)
	expect(Rules.GetProgressRatio(hold, HOLD.SECONDS) == 1, "full progress")
	hold = Rules.NewHold(300)
	hold, outcome = Rules.StepHold(hold, 10, true, HOLD)
	expect(outcome == "Running" and hold.progressSeconds == 10, "progress while inside")
	for _ = 1, 12 do
		hold, outcome = Rules.StepHold(hold, 0.25, false, HOLD)
	end
	expect(outcome == "Running" and near(hold.outsideSeconds, 3), "exactly 3 s outside is still inside the grace")
	expect(hold.progressSeconds == 10, "no progress with nobody inside")
	hold, outcome = Rules.StepHold(hold, 0.25, false, HOLD)
	expect(outcome == "LeftRing", "past the grace the beacon is lost")
	hold = Rules.NewHold(300)
	hold = Rules.StepHold(hold, 2, false, HOLD)
	hold = Rules.StepHold(hold, 0.25, true, HOLD)
	expect(hold.outsideSeconds == 0 and hold.progressSeconds == 0.25, "coming back resets the grace")
	hold = Rules.ApplyDamage(Rules.NewHold(300), 1000)
	expect(hold.health == 0, "health never goes below zero")
	local _, destroyed = Rules.StepHold(hold, 0.25, true, HOLD)
	expect(destroyed == "MastDestroyed", "a destroyed mast fails")
	hold = Rules.NewHold(300)
	hold.progressSeconds = 44.9
	hold.health = 0
	local _, first = Rules.StepHold(hold, 0.25, true, HOLD)
	expect(first == "MastDestroyed", "losing the mast beats finishing in the same step")
	local base = Rules.NewHold(300)
	for _, bad in { 0, -5, 0 / 0, math.huge } do
		expect(Rules.ApplyDamage(base, bad).health == 300, `a bad strike ({bad}) changes nothing`)
		expect(Rules.ApplyDrain(base, 1, bad, 0.25).health == 300, "a bad drain rate changes nothing")
		expect(Rules.ApplyDrain(base, bad, 10, 0.25).health == 300, "a bad latched count changes nothing")
	end
	expect(near(Rules.ApplyDrain(base, 2, 10, 0.25).health, 295), "two latched drain together")
	expect(Rules.ApplyDamage(base, 12).health == 288 and base.health == 300, "strikes return a new hold")
	local _, nanStep = Rules.StepHold(Rules.NewHold(300), 0 / 0, true, HOLD)
	expect(nanStep == "Running", "a NaN step does nothing")

	-- The ring.
	local mast = Vector3.new(100, 10, -50)
	expect(Rules.IsInsideRing(mast, Vector3.new(130, 10, -50), 30, 20), "on the edge is inside")
	expect(not Rules.IsInsideRing(mast, Vector3.new(130.1, 10, -50), 30, 20), "past the edge is outside")
	expect(Rules.IsInsideRing(mast, Vector3.new(121, 12, -29), 30, 20), "diagonal inside")
	expect(not Rules.IsInsideRing(mast, Vector3.new(100, 40.5, -50), 30, 20), "far above is outside")
	expect(not Rules.IsInsideRing(mast, Vector3.new(0 / 0, 10, -50), 30, 20), "NaN is outside")
	expect(not Rules.IsInsideRing(mast, Vector3.new(100, 10, -50), 0, 20), "a zero ring holds nobody")

	-- Activation gates.
	local function activation(overrides: { [string]: any }): string?
		local input: { [string]: any } = {
			runActive = true,
			state = "Dormant",
			reachable = true,
			otherActive = false,
			cinematic = false,
			canAct = true,
			alive = true,
			distance = 6,
			maxDistance = 14,
			cooledDown = true,
		}
		for key, value in overrides do
			input[key] = value
		end
		return Rules.GetActivationRefusal(input :: any)
	end
	expect(activation({}) == nil, "a valid trigger switches it on")
	expect(activation({ runActive = false }) == "RunNotActive", "no run")
	for _, state in { "Active", "Cooldown", "Done" } do
		expect(activation({ state = state }) == `State:{state}`, `refused while {state}`)
	end
	expect(activation({ reachable = false }) == "Unreachable", "an unreachable site")
	expect(activation({ otherActive = true }) == "AnotherActive", "one beacon at a time")
	expect(activation({ cinematic = true }) == "Cinematic", "no switching on in a cinematic")
	expect(activation({ canAct = false }) == "CannotAct", "a player who can't act")
	expect(activation({ alive = false }) == "NotAlive", "a dead player")
	expect(activation({ cooledDown = false }) == "Cooldown", "per-player trigger cooldown")
	expect(activation({ distance = 14.01 }) == "TooFar", "out of range")
	expect(activation({ distance = 0 / 0 }) == "TooFar", "a NaN distance")
	expect(Rules.IsPromptEnabled(true, "Dormant", true, false), "the prompt shows on a ready mast")
	expect(not Rules.IsPromptEnabled(true, "Dormant", false, false), "not on an unreachable site")
	expect(not Rules.IsPromptEnabled(true, "Dormant", true, true), "not while another beacon charges")
	expect(not Rules.IsPromptEnabled(true, "Done", true, false), "not once done")
	expect(not Rules.IsPromptEnabled(true, "Cooldown", true, false), "not during the cooldown")
	expect(not Rules.IsPromptEnabled(false, "Dormant", true, false), "not outside a run")

	-- Presentation numbers.
	expect(Rules.QuantizeRatio(0.456, 0.01) == 0.45, "progress is quantized down")
	expect(Rules.QuantizeRatio(0.9999, 0.01) == 0.99 and Rules.QuantizeRatio(1, 0.01) == 1, "full is exactly 1")
	expect(Rules.QuantizeRatio(0 / 0, 0.01) == 0 and Rules.QuantizeRatio(-1, 0.01) == 0, "bad progress is 0")
	expect(Rules.GetLitSegments(0, 6) == 0 and Rules.GetLitSegments(1, 6) == 6, "segments at the ends")
	expect(Rules.GetLitSegments(0.5, 6) == 3 and Rules.GetLitSegments(0.49, 6) == 2, "segments light by sixths")
	expect(Rules.GetLitSegments(2 / 6, 6) == 2, "a segment lights exactly at its share")
	expect(Rules.GetLitSegments(0 / 0, 6) == 0, "NaN lights nothing")
	expect(near(Rules.GetPitch(0.5, 0.85, 1.35), 1.1) and Rules.GetPitch(2, 0.85, 1.35) == 1.35, "pitch rises")
	expect(Rules.GetHealthRatio(150, 300) == 0.5 and Rules.GetHealthRatio(nil, 300) == 0, "health ratio")
	expect(Rules.GetHealthRatio(400, 300) == 1 and Rules.GetHealthRatio(10, 0) == 0, "health ratio bounds")
	expect(Rules.GetCooldownSecondsLeft(160, 100) == 60, "60 s left")
	expect(Rules.GetCooldownSecondsLeft(100.2, 100) == 1, "a part second shows as 1")
	expect(Rules.GetCooldownSecondsLeft(90, 100) == 0 and Rules.GetCooldownSecondsLeft(nil, 100) == 0, "done")
	expect(Rules.IsCooldownOver(100, 100) and not Rules.IsCooldownOver(100.1, 100), "cooldown edge")

	-- Spawns and offsets.
	local due = Rules.GetDueSpawns(1.9, ATTACKERS.SPAWNS, {})
	expect(#due == 0, "nobody before 2 s")
	due = Rules.GetDueSpawns(2, ATTACKERS.SPAWNS, {})
	expect(#due == 2 and due[1] == 1 and due[2] == 2, "the Sword Aliens at 2 s")
	due = Rules.GetDueSpawns(12, ATTACKERS.SPAWNS, { [1] = true })
	expect(#due == 2 and due[1] == 2 and due[2] == 3, "an unspawned attacker stays due; the Sapper at 12 s")
	due = Rules.GetDueSpawns(30, ATTACKERS.SPAWNS, { [1] = true, [2] = true, [3] = true })
	expect(#due == 0, "each attacker spawns once")
	local order = Rules.GetOffsetOrder(7, 3)
	expect(#order == 7 and order[1] == 3 and order[5] == 7 and order[6] == 1 and order[7] == 2, "offsets wrap")
	expect(Rules.GetOffsetOrder(7, 99)[1] == 1 and Rules.GetOffsetOrder(7, 0 / 0)[1] == 1, "a bad start is 1")
	expect(#Rules.GetOffsetOrder(0, 1) == 0, "no offsets")
	for index, offset in ATTACKERS.OFFSETS do
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		expect(distance >= 40 and distance <= 50, `offset {index} is 40-50 studs out ({distance})`)
	end

	-- Site marking.
	local candidates: { Rules.SiteCandidate } = {
		{ id = "Self", x = 0, z = 0, visited = false, reachable = true, marked = false },
		{ id = "Visited", x = 5, z = 0, visited = true, reachable = true, marked = false },
		{ id = "Far", x = 200, z = 0, visited = false, reachable = true, marked = false },
		{ id = "Locked", x = 10, z = 0, visited = false, reachable = false, marked = false },
		{ id = "Marked", x = 12, z = 0, visited = false, reachable = true, marked = true },
		{ id = "Near", x = 0, z = 80, visited = false, reachable = true, marked = false },
		{ id = "Bad", x = 0 / 0, z = 1, visited = false, reachable = true, marked = false },
	}
	expect(Rules.ChooseSiteToMark(0, 0, candidates, "Self") == "Near", "nearest unvisited, reachable, unmarked")
	candidates[6].marked = true
	expect(Rules.ChooseSiteToMark(0, 0, candidates, "Self") == "Far", "then the next")
	candidates[3].visited = true
	expect(Rules.ChooseSiteToMark(0, 0, candidates, "Self") == nil, "none left")
	expect(Rules.ChooseSiteToMark(0, 0, {
		{ id = "B", x = 10, z = 0, visited = false, reachable = true, marked = false },
		{ id = "A", x = -10, z = 0, visited = false, reachable = true, marked = false },
	}, "Self") == "A", "ties go to the lower id")
	expect(Rules.ShouldClearMark(true, true) and not Rules.ShouldClearMark(true, false), "beam clears on visit")
	expect(not Rules.ShouldClearMark(false, true), "an unvisited beam stays")

	-- Supply pod spots.
	local center = Vector3.new(10, 5, 20)
	local generatorHalf = math.max(GameConfig.GENERATOR.COLLISION.SIZE.X, GameConfig.GENERATOR.COLLISION.SIZE.Z) / 2
	local spots = Rules.GetPodCandidates(center, CONFIG.POD, 1, generatorHalf)
	expect(#spots == #CONFIG.POD.RADII_STUDS * CONFIG.POD.ANGLE_STEPS, "every radius and bearing")
	local again = Rules.GetPodCandidates(center, CONFIG.POD, 1, generatorHalf)
	for index, spot in spots do
		local distance = Vector3.new(spot.X - center.X, 0, spot.Z - center.Z).Magnitude
		expect(distance >= 16 - 1e-6 and distance <= 24 + 1e-6, "pods land 16-24 studs out")
		expect(distance > generatorHalf + CONFIG.POD.CLEARANCE_SIZE.X / 2, "outside the generator collider")
		expect(spot == again[index], "spots are deterministic")
	end
	local second = Rules.GetPodCandidates(center, CONFIG.POD, 2, generatorHalf)
	expect(second[1] ~= spots[1], "the next pod starts on another bearing")
	local tight = deepCopy(CONFIG.POD)
	tight.RADII_STUDS = { 4, 20 }
	expect(#Rules.GetPodCandidates(center, tight, 1, generatorHalf) == tight.ANGLE_STEPS, "too-close rings are skipped")

	-- The supply pod's cache: 2 Coal Chunks and 1 food, no draws, no Coins.
	local pod = caches[CONFIG.POD.CACHE_ID]
	expect(pod ~= nil and pod.templateName == "SupplyCache", "the pod reuses the supply cache model")
	expect(pod.rolls.count == 0 and pod.starDust == 0, "no draws; the beacon pays the Coins")
	local coal, food = 0, 0
	for _, item in pod.guaranteed do
		if item.itemType == "Coal_Chunk" and item.spawnKind == "WorldItem" then
			coal += 1
		elseif item.spawnKind == "Consumable" then
			food += 1
		end
	end
	expect(coal == 2 and food == 1 and #pod.guaranteed == 3, "2 Coal Chunks and 1 food")
	local isRegistered = function(kind: string, itemType: string): boolean
		if kind == "Consumable" then
			return (GameConfig.CONSUMABLES :: any)[itemType] ~= nil
		end
		if (GameConfig.WORLD_ITEMS.DEFINITIONS :: any)[itemType] ~= nil then
			return true
		end
		for _, resource in GameConfig.MINING.RESOURCES :: any do
			for _, pickup in resource.pickupItemTypes do
				if pickup == itemType then
					return true
				end
			end
		end
		return false
	end
	expect(pcall(CacheLootRules.ValidateDefinition, pod, isRegistered), "the pod is a valid cache")
	expect(#CacheLootRules.Roll(pod :: any, Random.new(3), 1) == 3, "the pod always holds its three items")

	-- The mast model contract and the placeholder.
	local MODEL = CONFIG.MODEL
	local placeholderProblems = Rules.CheckPlaceholder(CONFIG.PLACEHOLDER, MODEL)
	expect(#placeholderProblems == 0, `the placeholder meets the contract: {table.concat(placeholderProblems, "; ")}`)
	local function placeholderRejects(mutate: (any) -> (), label: string): ()
		local copy = deepCopy(CONFIG.PLACEHOLDER)
		mutate(copy)
		expect(#Rules.CheckPlaceholder(copy, MODEL) > 0, `placeholder rejects {label}`)
	end
	placeholderRejects(function(copy: any)
		for index, spec in copy.PARTS do
			if spec.name == "Charge_3" then
				table.remove(copy.PARTS, index)
				break
			end
		end
	end, "a missing charge segment")
	placeholderRejects(function(copy: any)
		for _, spec in copy.PARTS do
			if spec.name == "Charge_2" then
				spec.attributes = { ChargeIndex = 5 }
			end
		end
	end, "a wrong charge index")
	placeholderRejects(function(copy: any)
		for _, spec in copy.PARTS do
			if spec.name == "TopLight" then
				spec.position = { 0, 30, 0 }
			end
		end
	end, "a mast over 18 studs")
	placeholderRejects(function(copy: any)
		for index = 1, 10 do
			table.insert(
				copy.PARTS,
				{ name = `Extra{index}`, shape = "Block", size = { 1, 1, 1 }, position = { 0, 1, 0 }, palette = "Sand" }
			)
		end
	end, "more than 30 parts")
	placeholderRejects(function(copy: any)
		copy.ATTACHMENTS = { copy.ATTACHMENTS[1] }
	end, "missing attachments")
	placeholderRejects(function(copy: any)
		for _, spec in copy.PARTS do
			spec.attributes = if spec.attributes and spec.attributes.AnimGroup then nil else spec.attributes
		end
	end, "no dish parts")
	placeholderRejects(function(copy: any)
		copy.PARTS[1].palette = "Pink"
	end, "an unknown colour")
	-- The installed mast as built (attachments under Root, two colliders, two dish parts).
	local function installedSummary(): Rules.ModelSummary
		return {
			isArchivableModel = true,
			rootName = "Root",
			rootIsPart = true,
			collisionParts = 2,
			chargeIndices = { 1, 1, 1, 1, 1, 1 },
			topLight = true,
			beaconLight = true,
			dishParts = 2,
			dishPivot = true,
			attachments = { PromptAnchor = true, HealthAnchor = true, BeamOrigin = true },
			forbidden = nil,
			partCount = 14,
			height = 17.1,
		}
	end
	expect(#Rules.CheckModelSummary(installedSummary(), MODEL) == 0, "the installed mast passes")
	local summaryMutations: { [string]: (Rules.ModelSummary) -> () } = {
		["not archivable"] = function(s)
			s.isArchivableModel = false
		end,
		["a wrong PrimaryPart"] = function(s)
			s.rootName = "Base"
		end,
		["no colliders"] = function(s)
			s.collisionParts = 0
		end,
		["a missing segment"] = function(s)
			s.chargeIndices[4] = nil
		end,
		["a doubled segment"] = function(s)
			s.chargeIndices[2] = 2
		end,
		["no top light"] = function(s)
			s.topLight = false
		end,
		["no PointLight"] = function(s)
			s.beaconLight = false
		end,
		["no dish"] = function(s)
			s.dishParts = 0
		end,
		["no dish pivot"] = function(s)
			s.dishPivot = false
		end,
		["no prompt anchor"] = function(s)
			s.attachments = { HealthAnchor = true, BeamOrigin = true }
		end,
		["a script"] = function(s)
			s.forbidden = "Script"
		end,
	}
	for label, mutate in summaryMutations do
		local summary = installedSummary()
		mutate(summary)
		expect(#Rules.CheckModelSummary(summary, MODEL) > 0, `the contract rejects {label}`)
	end

	-- EnemySystem objective rules.
	local function objective(overrides: { [string]: any }): any
		local value: { [string]: any } = {
			id = "Beacon/POI_1/1",
			position = Vector3.new(1, 2, 3),
			hitRadius = 1.5,
			model = nil,
			onStrike = function(_enemyType: string) end,
		}
		for key, item in overrides do
			value[key] = item
		end
		return value
	end
	expect(EnemyObjectiveRules.GetObjectiveError(objective({})) == nil, "a valid objective")
	expect(EnemyObjectiveRules.GetObjectiveError(nil) ~= nil, "no table")
	expect(EnemyObjectiveRules.GetObjectiveError(objective({ id = "" })) ~= nil, "an empty id")
	expect(EnemyObjectiveRules.GetObjectiveError(objective({ id = string.rep("x", 129) })) ~= nil, "a long id")
	expect(EnemyObjectiveRules.GetObjectiveError(objective({ position = "here" })) ~= nil, "a bad position")
	expect(EnemyObjectiveRules.GetObjectiveError(objective({ position = Vector3.new(0 / 0, 0, 0) })) ~= nil, "NaN")
	expect(EnemyObjectiveRules.GetObjectiveError(objective({ hitRadius = -1 })) ~= nil, "a negative radius")
	expect(EnemyObjectiveRules.GetObjectiveError(objective({ hitRadius = math.huge })) ~= nil, "an infinite radius")
	expect(EnemyObjectiveRules.GetObjectiveError(objective({ onStrike = 5 })) ~= nil, "no strike callback")
	expect(EnemyObjectiveRules.GetObjectiveError(objective({ model = "mast" })) ~= nil, "a model that isn't one")
	expect(EnemyObjectiveRules.GetSpawnError("Melee", nil, nil) == nil, "melee objective aliens")
	expect(EnemyObjectiveRules.GetSpawnError("Melee", false, false) == nil, "explicitly not at the generator")
	expect(EnemyObjectiveRules.GetSpawnError("Projectile", nil, nil) ~= nil, "no ranged objective aliens")
	expect(EnemyObjectiveRules.GetSpawnError("Melee", true, nil) ~= nil, "never forced at the generator")
	expect(EnemyObjectiveRules.GetSpawnError("Melee", nil, true) ~= nil, "never allowed the generator")
	expect(EnemyObjectiveRules.ChooseTarget(true, true) == "Player", "a provoked fighter turns on the player")
	expect(EnemyObjectiveRules.ChooseTarget(true, false) == "Objective", "an unprovoked one: proximity decides")
	expect(EnemyObjectiveRules.ChooseTarget(false, true) == "Objective", "a Sapper ignores the player who hit it")
	-- Unprovoked players: kept within the leash and the anchor, taken within the aggro radius and
	-- the anchor, nearest first; never without an objective or for a Sapper.
	local fullObjective = objective({ playerAggroRadius = 10, playerLeashRadius = 14, playerAnchorRadius = 30 })
	local reach = EnemyObjectiveRules.GetPlayerReach(fullObjective, true)
	expect(reach ~= nil and reach.aggro == 10 and reach.leash == 14 and reach.anchor == 30, "the objective's radii")
	expect(EnemyObjectiveRules.GetPlayerReach(nil, true) == nil, "never without an objective")
	expect(EnemyObjectiveRules.GetPlayerReach(fullObjective, false) == nil, "never for a Sapper")
	expect(EnemyObjectiveRules.GetPlayerReach(objective({}), true) == nil, "never for an objective without radii")
	local function candidate(name: string, toAlien: number, toObjective: number, alive: boolean?): any
		return { player = name, alive = alive ~= false, toAlien = toAlien, toObjective = toObjective }
	end
	local choose = EnemyObjectiveRules.ChooseNearbyPlayer
	local kept = candidate("A", 13, 20)
	expect(choose(reach, kept, { kept, candidate("B", 3, 5) }) == "A", "the current target within the leash stays")
	local stretched = candidate("A", 14.5, 20)
	expect(choose(reach, stretched, { stretched }) == nil, "beyond the leash it is dropped")
	local strayed = candidate("A", 5, 31)
	expect(choose(reach, strayed, { strayed }) == nil, "beyond the anchor it is dropped (the co-op lure)")
	expect(choose(reach, nil, { candidate("B", 10.5, 5) }) == nil, "a new player just outside the aggro is ignored")
	expect(choose(reach, nil, { candidate("B", 9.5, 5) }) == "B", "a new player inside the aggro is taken")
	expect(choose(reach, nil, { candidate("B", 5, 31) }) == nil, "a new player outside the anchor is ignored")
	expect(choose(reach, nil, { candidate("B", 9, 5), candidate("C", 4, 5) }) == "C", "the nearest is taken")
	local dead = candidate("A", 3, 3, false)
	expect(choose(reach, dead, { dead, candidate("B", 6, 4) }) == "B", "a dead target falls back to the nearest")
	expect(choose(reach, nil, { candidate("B", 6, 4) }) == "B", "a removed target falls back to the nearest")
	expect(choose(nil, kept, { kept }) == nil, "no reach (no objective, a Sapper): nobody")
	expect(EnemyObjectiveRules.GetObjectiveError(fullObjective) == nil, "an objective with player radii")
	expect(
		EnemyObjectiveRules.GetObjectiveError(objective({ playerAggroRadius = 10, playerLeashRadius = 14 })) ~= nil,
		"radii without an anchor"
	)
	expect(
		EnemyObjectiveRules.GetObjectiveError(
			objective({ playerAggroRadius = 10, playerLeashRadius = 8, playerAnchorRadius = 30 })
		) ~= nil,
		"a leash shorter than the aggro"
	)
	expect(EnemyObjectiveRules.GetAnchorError(fullObjective, 50, 4, 100) == nil, "an anchor inside the spawn leash")
	expect(EnemyObjectiveRules.GetAnchorError(fullObjective, 75, 0, 100) ~= nil, "an anchor past the spawn leash")
	expect(EnemyObjectiveRules.GetAnchorError(fullObjective, 69, 0, 100) == nil, "the same spot level with it fits")
	expect(EnemyObjectiveRules.GetAnchorError(fullObjective, 69, 20, 100) ~= nil, "measured in 3D, the height counts")
	expect(EnemyObjectiveRules.GetAnchorError(fullObjective, 0 / 0, 0, 100) ~= nil, "a NaN distance is refused")
	expect(EnemyObjectiveRules.GetAnchorError(objective({}), 500, 0, 100) == nil, "no anchor, nothing to check")
	-- The primitives EnemySystem's scan uses (ChooseNearbyPlayer composes the same two).
	local keeps, takes = EnemyObjectiveRules.KeepsTarget, EnemyObjectiveRules.CanTakeTarget
	expect(keeps(reach, true, 14, 30) and not keeps(reach, true, 14.1, 5), "kept up to the leash")
	expect(not keeps(reach, true, 2, 30.1) and not keeps(reach, false, 2, 2), "dropped past the anchor or dead")
	expect(takes(reach, true, 10, 30) and not takes(reach, true, 10.1, 5), "taken up to the aggro radius")
	expect(not takes(reach, true, 2, 30.1) and not takes(reach, false, 2, 2), "not past the anchor or dead")
	expect(not keeps(nil, true, 0, 0) and not takes(nil, true, 0, 0), "nothing without radii")
	expect(EnemyObjectiveRules.ShouldLatch(true, true, true), "a Sapper in reach latches")
	expect(not EnemyObjectiveRules.ShouldLatch(false, true, true), "a fighter never latches")
	expect(not EnemyObjectiveRules.ShouldLatch(true, false, true), "no latch out of reach")
	expect(not EnemyObjectiveRules.ShouldLatch(true, true, false), "no latch through a wall")
	-- Kill rewards: none for objective aliens (no farming through failed attempts); without an
	-- objective, the old behaviour (a fuel corpse, quest progress and the kill count).
	expect(EnemyObjectiveRules.GrantsKillRewards(false), "raid and POI kills keep their rewards")
	expect(not EnemyObjectiveRules.GrantsKillRewards(true), "beacon attackers give no kill rewards")
	expect(EnemyObjectiveRules.ShouldStrike(false, true, true), "a fighter in reach strikes")
	expect(not EnemyObjectiveRules.ShouldStrike(true, true, true), "a latcher never swings")
	expect(not EnemyObjectiveRules.ShouldStrike(false, false, true), "no strike out of reach")
	expect(not EnemyObjectiveRules.ShouldStrike(false, true, false), "no strike through a wall")
	local reach = ENEMIES.SwordAlien.attackRange + ENEMIES.ATTACK_RANGE_PADDING_STUDS
	local share = ENEMIES.GENERATOR_BREACH_FOCUS.APPROACH_REACH_SHARE
	local approach = EnemyObjectiveRules.GetApproachRadius(MAST.HIT_RADIUS_STUDS, reach, share, false)
	expect(near(approach, MAST.HIT_RADIUS_STUDS + reach * share), "approach to a share of reach")
	expect(approach - MAST.HIT_RADIUS_STUDS <= reach, "the approach point is within strike reach")
	expect(
		near(
			EnemyObjectiveRules.GetApproachRadius(MAST.HIT_RADIUS_STUDS, reach, share, true),
			MAST.HIT_RADIUS_STUDS + 1
		),
		"blocked: close in to a stud outside"
	)
	expect(EnemyObjectiveRules.GetApproachRadius(-1, -1, share, false) == 0, "never a negative radius")

	return { casesTested = checks }
end

return SignalBeaconRulesTests
