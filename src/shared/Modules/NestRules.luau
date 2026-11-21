--!strict

-- The Alien Nest fight's pure rules (docs/specs/exploration-phase-2.md, "The Alien Nest"): when the
-- buried guards wake, how many reinforcements a crew faces and when one may be called, which types
-- come from the day's raid tier, which drop socket is next, which raid tier the Nest's relief picks,
-- and whether a landing sweeps a player's lighting. No requires, so RaidDirector and the client can
-- load it anywhere. Tested offline (NestRulesTests). Config: Shared.Config.NestConfig.

local Rules = {}

-- One enemy type of a raid tier and how many of it the tier's waves hold in all.
export type WeightedType = { enemyType: string, weight: number }

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- The guards wake once, while the core lives, when the nearest living player (nil: none) is
-- within the wake radius of the core.
function Rules.ShouldWake(coreDead: boolean, woken: boolean, nearestDistance: number?, wakeRadius: number): boolean
	return not coreDead
		and not woken
		and nearestDistance ~= nil
		and isFinite(nearestDistance)
		and isFinite(wakeRadius)
		and (nearestDistance :: number) <= wakeRadius
end

-- The most reinforcements that land in one fight: the base plus `perExtraPlayer` for each run
-- participant after the first. A count below one (or not a number) counts as one.
function Rules.ReinforcementTotal(base: number, perExtraPlayer: number, participants: number): number
	local crew = if isFinite(participants) then math.max(1, math.floor(participants)) else 1
	local safeBase = if isFinite(base) then math.max(0, math.floor(base)) else 0
	local extra = if isFinite(perExtraPlayer) then math.max(0, math.floor(perExtraPlayer)) else 0
	return safeBase + extra * (crew - 1)
end

-- A Nest alien's death calls in one more while the core lives and fewer than the total have landed
-- or are already on their way.
function Rules.ShouldCallReinforcement(coreDead: boolean, landed: number, pending: number, total: number): boolean
	return not coreDead and landed + pending < total
end

-- Room for another Nest alien: its own budget, and the global cap (`globalRoom`, from EnemySystem).
function Rules.HasRoom(living: number, budget: number, globalRoom: boolean): boolean
	return globalRoom and living < budget
end

-- The raid tier's enemy types and their counts across every wave, without the excluded types, in
-- name order (so a weighted pick is reproducible).
function Rules.ReinforcementComposition(waves: { { [string]: number } }, excluded: { string }): { WeightedType }
	local totals: { [string]: number } = {}
	for _, wave in waves do
		for enemyType, count in wave do
			if table.find(excluded, enemyType) == nil and isFinite(count) and count > 0 then
				totals[enemyType] = (totals[enemyType] or 0) + count
			end
		end
	end
	local composition: { WeightedType } = {}
	for enemyType, weight in totals do
		table.insert(composition, { enemyType = enemyType, weight = weight })
	end
	table.sort(composition, function(a: WeightedType, b: WeightedType): boolean
		return a.enemyType < b.enemyType
	end)
	return composition
end

-- A type in proportion to its weight, from `roll` in [0, 1); the fallback when there is nothing to
-- pick from.
function Rules.PickReinforcementType(composition: { WeightedType }, roll: number, fallback: string): string
	local total = 0
	for _, entry in composition do
		total += entry.weight
	end
	if total <= 0 then
		return fallback
	end
	local target = math.clamp(if isFinite(roll) then roll else 0, 0, 1) * total
	local cumulative = 0
	for _, entry in composition do
		cumulative += entry.weight
		if target < cumulative then
			return entry.enemyType
		end
	end
	return composition[#composition].enemyType
end

-- Which of `socketCount` drop sockets the `sequence`th landing (from 1) uses: each in turn.
function Rules.DropSocketIndex(sequence: number, socketCount: number): number
	if not isFinite(socketCount) or socketCount < 1 then
		return 1
	end
	local step = if isFinite(sequence) then math.max(1, math.floor(sequence)) else 1
	return (step - 1) % math.floor(socketCount) + 1
end

-- The raid tier the Nest's relief picks: `reliefTiers` below the day's tier, never below the first
-- recurring tier (index `firstRecurringIndex` in RAIDS.SCHEDULE; the opening's First Contact sits
-- before it).
function Rules.RelievedTierIndex(naturalIndex: number, firstRecurringIndex: number, reliefTiers: number): number
	local steps = if isFinite(reliefTiers) then math.max(0, math.floor(reliefTiers)) else 0
	return math.max(firstRecurringIndex, naturalIndex - steps)
end

-- Seconds left of the chase a core hit started (0 when there is none or it has run out).
function Rules.ChaseSecondsLeft(chaseUntil: number, now: number): number
	if not isFinite(chaseUntil) or not isFinite(now) or chaseUntil <= now then
		return 0
	end
	return chaseUntil - now
end

-- How many of the core's damage stages its health has reached: 0 for the full-health look, else the
-- index of the last stage whose threshold the health is at or below. `fractions` runs from the
-- highest threshold down (NestConfig.CORE_STAGES.STAGES).
function Rules.CoreStageIndex(health: number, maxHealth: number, fractions: { number }): number
	if not isFinite(health) or not isFinite(maxHealth) or maxHealth <= 0 then
		return 0
	end
	local ratio = health / maxHealth
	local reached = 0
	for index, fraction in fractions do
		if ratio > fraction then
			break
		end
		reached = index
	end
	return reached
end

-- A landing sweeps the local player's lighting only when their character (nil: none) is close.
function Rules.ShouldSweepLighting(distance: number?, radius: number): boolean
	return distance ~= nil and isFinite(distance) and isFinite(radius) and (distance :: number) <= radius
end

-- Every problem with the config, empty when it is usable.
function Rules.ValidateConfig(config: { [string]: any }): { string }
	local errors: { string } = {}
	local function positive(value: unknown, label: string)
		if not isFinite(value) or (value :: number) <= 0 then
			table.insert(errors, `{label} must be positive`)
		end
	end
	local function nonNegativeInteger(value: unknown, label: string)
		if not isFinite(value) or (value :: number) < 0 or (value :: number) % 1 ~= 0 then
			table.insert(errors, `{label} must be a non-negative integer`)
		end
	end
	local function name(value: unknown, label: string)
		if type(value) ~= "string" or value == "" then
			table.insert(errors, `{label} must be a non-empty string`)
		end
	end
	name(config.CORE_ENEMY_TYPE, "CORE_ENEMY_TYPE")
	positive(config.CORE_HEALTH, "CORE_HEALTH")
	if not isFinite(config.CORE_HIDE_DELAY_SECONDS) or config.CORE_HIDE_DELAY_SECONDS < 0 then
		table.insert(errors, "CORE_HIDE_DELAY_SECONDS must be a non-negative number")
	end
	name(config.SOURCE_ID_PREFIX, "SOURCE_ID_PREFIX")
	positive(config.SCAN_SECONDS, "SCAN_SECONDS")
	positive(config.WAKE_RADIUS_STUDS, "WAKE_RADIUS_STUDS")
	positive(config.CORE_HIT_CHASE_SECONDS, "CORE_HIT_CHASE_SECONDS")
	name(config.RIFLE_GUARD_TYPE, "RIFLE_GUARD_TYPE")
	if not isFinite(config.BUDGET) or config.BUDGET < 1 or config.BUDGET % 1 ~= 0 then
		table.insert(errors, "BUDGET must be a positive integer")
	end
	nonNegativeInteger(config.RAID_RELIEF_TIERS, "RAID_RELIEF_TIERS")
	name(config.NOTICE_TEXT, "NOTICE_TEXT")
	local stages = config.CORE_STAGES
	if type(stages) ~= "table" then
		table.insert(errors, "CORE_STAGES is required")
	else
		name(stages.FOLDER, "CORE_STAGES.FOLDER")
		name(stages.PIVOT_NAME, "CORE_STAGES.PIVOT_NAME")
		local list = stages.STAGES
		if type(list) ~= "table" or #list == 0 then
			table.insert(errors, "CORE_STAGES.STAGES must list at least one stage")
		else
			local previous = 1
			for index, stage in list do
				local label = `CORE_STAGES.STAGES[{index}]`
				if type(stage) ~= "table" then
					table.insert(errors, `{label} must be a table`)
					continue
				end
				name(stage.model, `{label}.model`)
				local fraction = stage.atOrBelowHealthFraction
				if not isFinite(fraction) or fraction <= 0 or fraction >= previous then
					table.insert(
						errors,
						`{label}.atOrBelowHealthFraction must be in (0, 1) and below the stage before it`
					)
				else
					previous = fraction
				end
			end
		end
	end
	local spawn = config.SPAWN
	if type(spawn) ~= "table" then
		table.insert(errors, "SPAWN is required")
	else
		positive(spawn.LIFT_STUDS, "SPAWN.LIFT_STUDS")
		positive(spawn.PROBE_UP_STUDS, "SPAWN.PROBE_UP_STUDS")
		positive(spawn.PROBE_DOWN_STUDS, "SPAWN.PROBE_DOWN_STUDS")
	end
	local sockets = config.SOCKETS
	if type(sockets) ~= "table" then
		table.insert(errors, "SOCKETS is required")
	else
		name(sockets.FOLDER, "SOCKETS.FOLDER")
		name(sockets.CORE, "SOCKETS.CORE")
		name(sockets.RIFLE_GUARD, "SOCKETS.RIFLE_GUARD")
		for _, key in { "BURROWER_GUARDS", "DROPS" } do
			local list = sockets[key]
			if type(list) ~= "table" or #list == 0 then
				table.insert(errors, `SOCKETS.{key} must list at least one socket`)
			else
				for index, socketName in list do
					name(socketName, `SOCKETS.{key}[{index}]`)
				end
			end
		end
	end
	local reinforcements = config.REINFORCEMENTS
	if type(reinforcements) ~= "table" then
		table.insert(errors, "REINFORCEMENTS is required")
	else
		positive(reinforcements.DELAY_SECONDS, "REINFORCEMENTS.DELAY_SECONDS")
		nonNegativeInteger(reinforcements.BASE_TOTAL, "REINFORCEMENTS.BASE_TOTAL")
		nonNegativeInteger(reinforcements.PER_EXTRA_PLAYER, "REINFORCEMENTS.PER_EXTRA_PLAYER")
		positive(reinforcements.RETRY_SECONDS, "REINFORCEMENTS.RETRY_SECONDS")
		name(reinforcements.FALLBACK_TYPE, "REINFORCEMENTS.FALLBACK_TYPE")
		if type(reinforcements.EXCLUDED_TYPES) ~= "table" then
			table.insert(errors, "REINFORCEMENTS.EXCLUDED_TYPES must be a list")
		end
	end
	local arrival = config.ARRIVAL
	if type(arrival) ~= "table" then
		table.insert(errors, "ARRIVAL is required")
	else
		local seen: { [string]: boolean } = {}
		for _, key in { "POSITION_ATTRIBUTE", "AT_ATTRIBUTE", "FACING_ATTRIBUTE", "REVISION_ATTRIBUTE" } do
			local value = arrival[key]
			if type(value) ~= "string" or value == "" or seen[value] then
				table.insert(errors, `ARRIVAL.{key} must be a unique non-empty string`)
			else
				seen[value] = true
			end
		end
		positive(arrival.LEAD_SECONDS, "ARRIVAL.LEAD_SECONDS")
		positive(arrival.MIN_GAP_SECONDS, "ARRIVAL.MIN_GAP_SECONDS")
		positive(arrival.LIGHTING_RADIUS_STUDS, "ARRIVAL.LIGHTING_RADIUS_STUDS")
		if
			type(reinforcements) == "table"
			and isFinite(arrival.LEAD_SECONDS)
			and isFinite(reinforcements.DELAY_SECONDS)
			and arrival.LEAD_SECONDS > reinforcements.DELAY_SECONDS
		then
			table.insert(errors, "ARRIVAL.LEAD_SECONDS must not exceed REINFORCEMENTS.DELAY_SECONDS")
		end
	end
	return errors
end

return table.freeze(Rules)
