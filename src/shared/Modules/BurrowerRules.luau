--!strict

-- The Burrower's pure rules (docs/specs/exploration-phase-2.md, "The Burrower"): which rocks can
-- hold one, the seeded roll, what a kill drops, where it surfaces and moves, what it does after its
-- dazed window, and how much damage it takes in each state. Tested offline (BurrowerRulesTests).
-- Config: Shared.Config.BurrowerConfig.

local SeedUtil = require(script.Parent.SeedUtil)

local Rules = {}

export type RockInfo = {
	nodeId: string,
	position: Vector3,
	requiredLevel: number,
	placementMode: string,
	transient: boolean,
	openingCoal: boolean,
	-- Still at its starting stage and full health.
	unmined: boolean,
	originalSize: string,
	occupied: boolean,
}

export type Decision = "Dive" | "Fight" | "Relocate"
export type EncounterOutcome = "Killed" | "PlayerDied" | "Escaped" | "Vanished" | "Ended"

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector(value: Vector3): boolean
	return isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)
end

local function horizontal(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

-- An ore-deposit rock from `minLevel` on, not a meteor node and not the opening's coal.
function Rules.IsEligibleRock(rock: RockInfo, minLevel: number): boolean
	return rock.placementMode == "Deposit"
		and not rock.transient
		and not rock.openingCoal
		and isFinite(rock.requiredLevel)
		and rock.requiredLevel >= minLevel
end

-- The same rock rolls the same way for the same world seed, so a run is reproducible.
function Rules.RollOccupied(seed: number, nodeId: string, chance: number, namespace: string): boolean
	if not isFinite(chance) or chance <= 0 then
		return false
	elseif chance >= 1 then
		return true
	end
	return SeedUtil.NewRandom(seed, `{namespace}:Rock:{nodeId}`):NextNumber() < chance
end

-- The pocket rock that always holds one while the Nest lives (the Lava Tube's ore pocket): one of
-- `nodeIds`, the same one for the same world seed whatever the list's order. Nil for no rocks.
function Rules.PickPinnedRock(seed: number, nodeIds: { string }, namespace: string): string?
	if #nodeIds == 0 then
		return nil
	end
	local sorted = table.clone(nodeIds)
	table.sort(sorted)
	local key = table.concat(sorted, "|")
	return sorted[SeedUtil.NewRandom(seed, `{namespace}:Pocket:{key}`):NextInteger(1, #sorted)]
end

function Rules.RollDives(seed: number, key: string, minimum: number, maximum: number, namespace: string): number
	if maximum <= minimum then
		return minimum
	end
	return SeedUtil.NewRandom(seed, `{namespace}:Dives:{key}`):NextInteger(minimum, maximum)
end

-- The fragments and chunks a whole rock drops from its starting size, walking MINING.REWARDS the way
-- mining does (one stage after another), times `multiplier`.
function Rules.FullRockItemCounts(
	rewards: { [string]: any },
	originalSize: string,
	multiplier: number
): (number, number)
	local fragments, chunks = 0, 0
	local size: string? = originalSize
	local guard = 0
	while size ~= nil and guard < 8 do
		local entry = rewards[size]
		if type(entry) ~= "table" then
			break
		end
		fragments += if isFinite(entry.fragmentCount) then entry.fragmentCount else 0
		local byInitial = entry.chunkCountByInitialSize
		if type(byInitial) == "table" and isFinite(byInitial[originalSize]) then
			chunks += byInitial[originalSize]
		end
		size = if type(entry.nextSize) == "string" then entry.nextSize else nil
		guard += 1
	end
	local scale = if isFinite(multiplier) and multiplier > 0 then multiplier else 0
	return math.floor(fragments * scale), math.floor(chunks * scale)
end

-- Where it bursts out: at the rock's base on its left as the miner faces it, clear of the rock by
-- `offset` plus half its body's width, a little toward the miner so it can face them. Its long body
-- never lands on a miner who stands close. Any side without a miner.
function Rules.SpawnPosition(
	rockPosition: Vector3,
	rockRadius: number,
	minerPosition: Vector3?,
	offset: number,
	halfWidth: number
): Vector3
	local toMiner = Vector3.xAxis
	if minerPosition ~= nil and isFiniteVector(minerPosition) then
		local offsetToMiner = horizontal(minerPosition - rockPosition)
		if offsetToMiner.Magnitude > 1e-3 then
			toMiner = offsetToMiner.Unit
		end
	end
	local side = Vector3.new(-toMiner.Z, 0, toMiner.X)
	local radius = math.max(0, rockRadius)
	return rockPosition + toMiner * (radius * 0.5) + side * (radius + math.max(0, offset) + math.max(0, halfWidth))
end

-- Its front (where the eruption lands and the bite comes from): `halfLength * fraction` ahead of its
-- centre along the way it faces.
function Rules.FrontPoint(center: Vector3, facing: Vector3, halfLength: number, fraction: number): Vector3
	local flat = horizontal(facing)
	if flat.Magnitude < 1e-3 then
		return center
	end
	return center + flat.Unit * (math.max(0, halfLength) * math.max(0, fraction))
end

-- After the dazed window, from the nearest living player's distance (nil: none in the run):
-- in contact and dives left, dive; anyone within the run-away radius, fight; otherwise move rocks.
function Rules.AfterExposed(
	nearestDistance: number?,
	divesLeft: number,
	contactRadius: number,
	runAwayRadius: number
): Decision
	if nearestDistance == nil or not isFinite(nearestDistance) or nearestDistance > runAwayRadius then
		return "Relocate"
	elseif nearestDistance <= contactRadius and divesLeft > 0 then
		return "Dive"
	end
	return "Fight"
end

-- In the fight, it leaves once nobody has been within the run-away radius for long enough.
function Rules.ShouldLeaveFight(lastPlayerNearAt: number, now: number, runAwaySeconds: number): boolean
	return now - lastPlayerNearAt >= runAwaySeconds
end

-- One underground step toward the target (horizontal only; the caller follows the ground).
-- Returns the new position and whether it is now close enough to surface.
function Rules.DiveStep(
	from: Vector3,
	toward: Vector3,
	elapsed: number,
	speed: number,
	surfaceDistance: number
): (Vector3, boolean)
	local offset = horizontal(toward - from)
	local distance = offset.Magnitude
	if distance <= surfaceDistance then
		return from, true
	end
	local step = math.max(0, speed * math.max(0, elapsed))
	local travel = math.min(step, distance - surfaceDistance)
	local nextPosition = from + offset.Unit * travel
	return nextPosition, distance - travel <= surfaceDistance + 1e-6
end

-- Damage it takes in a state it publishes: none underground, doubled while dazed.
function Rules.DamageScale(state: string, exposedState: string, exposedScale: number, buriedStates: { string }): number
	if state == exposedState then
		return exposedScale
	elseif table.find(buriedStates, state) ~= nil then
		return 0
	end
	return 1
end

function Rules.IsInEruption(center: Vector3, position: Vector3, radius: number, heightTolerance: number): boolean
	if not isFiniteVector(center) or not isFiniteVector(position) then
		return false
	end
	return horizontal(position - center).Magnitude <= radius and math.abs(position.Y - center.Y) <= heightTolerance
end

-- The nearest unmined, unoccupied rock it may move into, within the radius.
function Rules.ChooseRelocationRock(rocks: { RockInfo }, origin: Vector3, radius: number, minLevel: number): RockInfo?
	local best: RockInfo? = nil
	local bestDistance = math.huge
	for _, rock in rocks do
		if rock.unmined and not rock.occupied and Rules.IsEligibleRock(rock, minLevel) then
			local distance = horizontal(rock.position - origin).Magnitude
			if distance <= radius and distance < bestDistance then
				best = rock
				bestDistance = distance
			end
		end
	end
	return best
end

-- How an ambush encounter ended, for the BurrowerEncounter event, first match winning: Killed when
-- the Burrower died; PlayerDied when the player who set it off died during it; Escaped when it dug
-- away and marked another rock (set off again, that rock starts a new encounter); Vanished when it
-- dug away with no rock to hide in (the Nest dead, or none free), so it is gone for the run; Ended
-- when the run ended or its model was cleared.
function Rules.EncounterOutcome(
	died: boolean,
	minerDied: boolean,
	dugAway: boolean,
	rehidden: boolean
): EncounterOutcome
	if died and not dugAway then
		return "Killed"
	elseif minerDied then
		return "PlayerDied"
	elseif dugAway then
		return if rehidden then "Escaped" else "Vanished"
	end
	return "Ended"
end

-- The dives an encounter used: rolled minus left, never below 0 (0 for broken input).
function Rules.DivesUsed(rolled: number, left: number): number
	if not isFinite(rolled) or not isFinite(left) then
		return 0
	end
	return math.max(0, math.floor(rolled - left))
end

-- Every problem with the config, empty when it is usable.
function Rules.ValidateConfig(config: { [string]: any }): { string }
	local errors: { string } = {}
	local function positive(value: unknown, label: string)
		if not isFinite(value) or (value :: number) <= 0 then
			table.insert(errors, `{label} must be positive`)
		end
	end
	local function positiveInteger(value: unknown, label: string)
		if not isFinite(value) or (value :: number) <= 0 or (value :: number) % 1 ~= 0 then
			table.insert(errors, `{label} must be a positive integer`)
		end
	end
	positiveInteger(config.BUDGET, "BUDGET")
	positive(config.STEP_SECONDS, "STEP_SECONDS")
	local rocks = config.ROCKS
	local encounter = config.ENCOUNTER
	if type(rocks) ~= "table" or type(encounter) ~= "table" then
		table.insert(errors, "ROCKS and ENCOUNTER are required")
		return errors
	end
	positiveInteger(rocks.MIN_LEVEL, "ROCKS.MIN_LEVEL")
	if not isFinite(rocks.OCCUPIED_CHANCE) or rocks.OCCUPIED_CHANCE < 0 or rocks.OCCUPIED_CHANCE > 1 then
		table.insert(errors, "ROCKS.OCCUPIED_CHANCE must be in [0, 1]")
	end
	if not isFinite(rocks.MAX_OCCUPIED) or rocks.MAX_OCCUPIED < 0 or rocks.MAX_OCCUPIED % 1 ~= 0 then
		table.insert(errors, "ROCKS.MAX_OCCUPIED must be a non-negative integer")
	end
	if not isFinite(rocks.BONUS_ROCK_MULTIPLIER) or rocks.BONUS_ROCK_MULTIPLIER < 0 then
		table.insert(errors, "ROCKS.BONUS_ROCK_MULTIPLIER must be non-negative")
	end
	for _, key in
		{
			"WINDUP_SECONDS",
			"ERUPT_DAMAGE",
			"ERUPT_RADIUS_STUDS",
			"ERUPT_HEIGHT_TOLERANCE_STUDS",
			"ERUPT_STRIKE_FALLBACK_SECONDS",
			"ERUPT_CLIP_SECONDS",
			"EXPOSED_SECONDS",
			"EXPOSED_DAMAGE_SCALE",
			"DIG_SECONDS",
			"DIVE_SPEED_STUDS_PER_SECOND",
			"DIVE_MAX_SECONDS",
			"SURFACE_DISTANCE_STUDS",
			"BULGE_SECONDS",
			"CONTACT_RADIUS_STUDS",
			"RUN_AWAY_RADIUS_STUDS",
			"RUN_AWAY_SECONDS",
			"RELOCATE_RADIUS_STUDS",
			"ERUPT_FRONT_FRACTION",
			"GROUND_PROBE_HEIGHT_STUDS",
			"GROUND_PROBE_DEPTH_STUDS",
		}
	do
		positive(encounter[key], `ENCOUNTER.{key}`)
	end
	if not isFinite(encounter.SPAWN_OFFSET_STUDS) or encounter.SPAWN_OFFSET_STUDS < 0 then
		table.insert(errors, "ENCOUNTER.SPAWN_OFFSET_STUDS must be non-negative")
	end
	if
		not isFinite(encounter.DIVES_MIN)
		or not isFinite(encounter.DIVES_MAX)
		or encounter.DIVES_MIN < 0
		or encounter.DIVES_MIN % 1 ~= 0
		or encounter.DIVES_MAX % 1 ~= 0
		or encounter.DIVES_MAX < encounter.DIVES_MIN
	then
		table.insert(errors, "ENCOUNTER.DIVES_MIN and DIVES_MAX must be integers with MIN <= MAX")
	end
	if
		isFinite(encounter.CONTACT_RADIUS_STUDS)
		and isFinite(encounter.RUN_AWAY_RADIUS_STUDS)
		and encounter.CONTACT_RADIUS_STUDS > encounter.RUN_AWAY_RADIUS_STUDS
	then
		table.insert(errors, "ENCOUNTER.CONTACT_RADIUS_STUDS must not exceed RUN_AWAY_RADIUS_STUDS")
	end
	if type(encounter.DAMAGE_CAUSE) ~= "string" or encounter.DAMAGE_CAUSE == "" then
		table.insert(errors, "ENCOUNTER.DAMAGE_CAUSE must be a string")
	end
	local states = config.STATES
	if type(states) ~= "table" then
		table.insert(errors, "STATES is required")
	else
		local seen: { [string]: boolean } = {}
		for _, key in { "ERUPTING", "EXPOSED", "BURROWING", "SURFACING", "RETREATING" } do
			local value = states[key]
			if type(value) ~= "string" or value == "" or seen[value] then
				table.insert(errors, `STATES.{key} must be a unique string`)
			else
				seen[value] = true
			end
		end
	end
	local presentation = config.PRESENTATION
	if type(presentation) ~= "table" then
		table.insert(errors, "PRESENTATION is required")
	else
		for _, key in
			{ "WISP_EFFECT", "BULGE_EFFECT", "ERUPT_EFFECT", "TRAIL_EFFECT", "SCRAPE_CUE", "RUMBLE_CUE", "ERUPT_CUE" }
		do
			local value = presentation[key]
			if type(value) ~= "string" or value == "" then
				table.insert(errors, `PRESENTATION.{key} must be a name`)
			end
		end
		for _, key in
			{
				"TRAIL_EFFECT_SECONDS",
				"TRAIL_STEP_SECONDS",
				"TRAIL_FADE_SECONDS",
				"ROOT_WAIT_SECONDS",
				"GROUND_PROBE_STUDS",
			}
		do
			positive(presentation[key], `PRESENTATION.{key}`)
		end
		if
			isFinite(presentation.TRAIL_EFFECT_SECONDS)
			and isFinite(encounter.DIG_SECONDS)
			and isFinite(encounter.DIVE_MAX_SECONDS)
			and encounter.DIG_SECONDS + encounter.DIVE_MAX_SECONDS >= presentation.TRAIL_EFFECT_SECONDS
		then
			table.insert(errors, "PRESENTATION.TRAIL_EFFECT_SECONDS must outlast a dig plus the longest dive")
		end
	end
	if type(config.ANIMATIONS) ~= "table" then
		table.insert(errors, "ANIMATIONS is required")
	else
		for key, value in config.ANIMATIONS do
			if type(value) ~= "string" then
				table.insert(errors, `ANIMATIONS.{tostring(key)} must be a string (empty when not uploaded)`)
			end
		end
	end
	return errors
end

return Rules
