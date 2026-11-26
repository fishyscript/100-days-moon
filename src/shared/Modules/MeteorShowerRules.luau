--!strict

-- Pure rules for meteor showers (docs/specs/exploration-content.md, phase 1 "Meteor shower").
-- No services: MeteorShowerSystem supplies the run's state, positions and a ground raycast, so
-- every rule here runs offline (MeteorShowerRulesTests). Config: Shared.Config.MeteorConfig.

local RaidScheduleRules = require(script.Parent.RaidScheduleRules)
local SeedUtil = require(script.Parent.SeedUtil)

local Rules = {}

export type ScheduleConfig = {
	FIRST_DAY: number,
	MIN_CHANGES_BETWEEN: number,
	MAX_CHANGES_BETWEEN: number,
	SLOT_CHANCE: number,
	SEED_NAMESPACE: string,
}

-- Day changes are numbered like RaidCadenceRules counts them: the first change after day 1 is 1.
export type ScheduleState = {
	-- The change the announced shower falls on.
	announcedChange: number?,
	-- The change of the last shower announced (spacing counts from it).
	lastShowerChange: number?,
	-- The first change that could hold a shower (from FIRST_DAY, not a raid change).
	firstEligibleChange: number?,
}

export type DayChange = {
	-- Changes counted so far, this one included (RaidDirector's normal cycle count).
	change: number,
	-- The displayed day after this change.
	day: number,
	-- Displayed days the next change adds: 1 plus the astronauts delivered.
	dayAdvance: number,
	-- This change started a raid.
	raidStarted: boolean,
	-- The fixed raid days (GameConfig.RAIDS.RECURRING_SCHEDULE) and the last one raided, this change
	-- included (RaidDirector's DayChangeRecord).
	raidSchedule: RaidScheduleRules.Schedule,
	raidedThroughDay: number,
	-- RunModeRules.GetRaidFinalDay and GetMaxDay for the run's mode.
	raidFinalDay: number,
	maxDay: number,
	-- The run's map seed.
	seed: number,
}

export type ScheduleDecision = {
	-- This change is a shower day: start the shower after the start delay.
	showerToday: boolean,
	-- Announce a shower for the next change now.
	announceTomorrow: boolean,
	-- Why nothing was announced ("" when one was).
	reason: string,
}

export type StartGates = {
	runActive: boolean,
	openingComplete: boolean,
	raidBusy: boolean,
	cinematic: boolean,
	critical: boolean,
}

export type LandingConfig = {
	BUBBLE_MARGIN_STUDS: number,
	BOUNDARY_INSET_STUDS: number,
	GENERATOR_CLEARANCE_STUDS: number,
	POI_CLEARANCE_STUDS: number,
	SPACING_STUDS: number,
	NEAR_PLAYER_MIN_STUDS: number,
	NEAR_PLAYER_MAX_STUDS: number,
	NEAR_PLAYER_ATTEMPTS: number,
	MAX_ATTEMPTS: number,
	MIN_GROUND_NORMAL_Y: number,
}

export type Site = {
	position: Vector3,
	radius: number,
}

export type LandingContext = {
	-- The air bubble's centre (the generator) and radius.
	center: Vector3,
	bubbleRadius: number,
	-- The reveal boundary.
	boundaryCenter: Vector3,
	boundaryRadius: number,
	sites: { Site },
	-- Landings already chosen this shower, and live meteor nodes.
	others: { Vector3 },
	-- Living crew members' positions.
	anchors: { Vector3 },
}

export type GroundHit = {
	position: Vector3,
	normal: Vector3,
	-- The hit is the ground: Terrain or a flat ground plate (GroundQuery.IsGround).
	terrain: boolean,
}

export type NodeEntry = {
	position: Vector3,
	expiresAt: number,
}

export type NodeLedger = {
	nodes: { [string]: NodeEntry },
	count: number,
}

export type TimingConfig = {
	DURATION_SECONDS: number,
	FIRST_IMPACT_SECONDS: number,
	MIN_IMPACT_GAP_SECONDS: number,
	START_DELAY_SECONDS: number,
}

local NODE_SIZES = { Large = true, Medium = true, Small = true }

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isInteger(value: any): boolean
	return isFinite(value) and value % 1 == 0
end

local function isFiniteVector(value: any): boolean
	return typeof(value) == "Vector3" and isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)
end

local function horizontalDistance(a: Vector3, b: Vector3): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end
Rules.HorizontalDistance = horizontalDistance

function Rules.NewScheduleState(): ScheduleState
	return { announcedChange = nil, lastShowerChange = nil, firstEligibleChange = nil }
end

-- Whether a day change landing on `dayAfter` starts a raid, given the raid days already held
-- (RaidScheduleRules: the next raid day has been reached or passed, before the raid final day).
function Rules.IsRaidChange(
	raidedThroughDay: number,
	dayAfter: number,
	raidSchedule: RaidScheduleRules.Schedule,
	raidFinalDay: number
): boolean
	return RaidScheduleRules.IsRaidChange(raidSchedule, raidedThroughDay, dayAfter, raidFinalDay)
end

-- The same seed and change always give the same answer.
function Rules.RollSlot(seed: number, namespace: string, change: number, chance: number): boolean
	if chance >= 1 then
		return true
	elseif chance <= 0 then
		return false
	end
	return SeedUtil.NewRandom(seed, `{namespace}:Slot:{change}`):NextNumber() < chance
end

local function isValidDayChange(input: DayChange): boolean
	return isInteger(input.change)
		and input.change >= 1
		and isInteger(input.day)
		and input.day >= 1
		and isInteger(input.dayAdvance)
		and input.dayAdvance >= 1
		and type(input.raidStarted) == "boolean"
		and RaidScheduleRules.Validate(input.raidSchedule) == nil
		and isFinite(input.raidedThroughDay)
		and type(input.raidFinalDay) == "number"
		and input.raidFinalDay == input.raidFinalDay
		and isFinite(input.maxDay)
		and isInteger(input.seed)
end

-- Called on every recorded day change. Returns the next state (the input is not changed) and
-- whether this change is a shower day and whether to announce one for the next change.
function Rules.OnDayChange(
	state: ScheduleState,
	input: DayChange,
	config: ScheduleConfig
): (ScheduleState, ScheduleDecision)
	local nextState: ScheduleState = table.clone(state)
	if not isValidDayChange(input) then
		nextState.announcedChange = nil
		return nextState, { showerToday = false, announceTomorrow = false, reason = "BadInput" }
	end
	-- The count went backwards: a new run (or a Studio cadence sync) starts over.
	local last = nextState.lastShowerChange
	if last ~= nil and last > input.change then
		nextState = Rules.NewScheduleState()
	end
	-- An announced shower is dropped if its change started a raid after all.
	local showerToday = nextState.announcedChange == input.change and not input.raidStarted and input.day < input.maxDay
	nextState.announcedChange = nil

	local decision: ScheduleDecision = { showerToday = showerToday, announceTomorrow = false, reason = "" }
	local nextChange = input.change + 1
	local nextDay = input.day + input.dayAdvance
	if Rules.IsRaidChange(input.raidedThroughDay, nextDay, input.raidSchedule, input.raidFinalDay) then
		decision.reason = "RaidTomorrow"
	elseif nextDay < config.FIRST_DAY then
		decision.reason = "TooEarly"
	elseif nextDay >= input.maxDay then
		decision.reason = "RunEnds"
	else
		local firstEligible = nextState.firstEligibleChange or nextChange
		nextState.firstEligibleChange = firstEligible
		-- Before the first shower, spacing counts from a virtual shower MIN changes before the
		-- first eligible change, so the first one falls within MAX - MIN changes of it.
		local anchor = nextState.lastShowerChange or (firstEligible - config.MIN_CHANGES_BETWEEN)
		local gap = nextChange - anchor
		if gap < config.MIN_CHANGES_BETWEEN then
			decision.reason = "Spacing"
		elseif
			gap >= config.MAX_CHANGES_BETWEEN
			or Rules.RollSlot(input.seed, config.SEED_NAMESPACE, nextChange, config.SLOT_CHANCE)
		then
			nextState.announcedChange = nextChange
			nextState.lastShowerChange = nextChange
			decision.announceTomorrow = true
		else
			decision.reason = "Roll"
		end
	end
	return nextState, decision
end

-- Why a shower can't start (or go on) right now; nil when it can.
function Rules.GetStartBlocker(gates: StartGates): string?
	if not gates.runActive then
		return "RunNotActive"
	elseif not gates.openingComplete then
		return "Opening"
	elseif gates.raidBusy then
		return "Raid"
	elseif gates.cinematic then
		return "Cinematic"
	elseif gates.critical then
		return "Critical"
	end
	return nil
end

function Rules.ChooseMeteorCount(random: Random, minimum: number, maximum: number): number
	return random:NextInteger(minimum, maximum)
end

-- Seconds from the shower's start to each impact, ascending. The span after the first impact is
-- cut into equal slots, one impact in each, kept clear of the slot's end, so consecutive impacts
-- are at least minGap apart and the last lands before durationSeconds.
function Rules.PlanImpactTimes(
	random: Random,
	count: number,
	durationSeconds: number,
	firstImpactSeconds: number,
	minGapSeconds: number
): { number }
	local times: { number } = {}
	if not isInteger(count) or count < 1 then
		return times
	end
	local slot = (durationSeconds - firstImpactSeconds) / count
	local spread = math.max(0, slot - minGapSeconds)
	for index = 1, count do
		local start = firstImpactSeconds + (index - 1) * slot
		table.insert(times, start + random:NextNumber(0, spread))
	end
	return times
end

-- A flat unit direction the meteors come from (cosmetic; the client faces the effect along it).
function Rules.ChooseFacing(random: Random): Vector3
	local angle = random:NextNumber(0, math.pi * 2)
	return Vector3.new(math.cos(angle), 0, math.sin(angle))
end

-- Nil when `point` (only X and Z are read) is a valid landing; otherwise the first rule it breaks.
function Rules.CheckLandingPoint(point: Vector3, context: LandingContext, config: LandingConfig): string?
	if not isFiniteVector(point) then
		return "NotFinite"
	end
	local fromCenter = horizontalDistance(point, context.center)
	if fromCenter < context.bubbleRadius + config.BUBBLE_MARGIN_STUDS then
		return "InsideAir"
	elseif fromCenter < config.GENERATOR_CLEARANCE_STUDS then
		return "NearGenerator"
	elseif horizontalDistance(point, context.boundaryCenter) > context.boundaryRadius - config.BOUNDARY_INSET_STUDS then
		return "OutsideBoundary"
	end
	for _, site in context.sites do
		if horizontalDistance(point, site.position) < site.radius + config.POI_CLEARANCE_STUDS then
			return "NearSite"
		end
	end
	for _, other in context.others do
		if horizontalDistance(point, other) < config.SPACING_STUDS then
			return "NearMeteor"
		end
	end
	return nil
end

-- One candidate point (Y = 0). The first NEAR_PLAYER_ATTEMPTS tries circle a random crew member;
-- the rest are spread evenly over the ring between the air margin and the boundary inset. Nil
-- when that ring is empty.
function Rules.SampleCandidate(
	random: Random,
	context: LandingContext,
	config: LandingConfig,
	attempt: number
): Vector3?
	local inner = context.bubbleRadius + config.BUBBLE_MARGIN_STUDS
	local outer = context.boundaryRadius - config.BOUNDARY_INSET_STUDS
	if not isFinite(inner) or not isFinite(outer) or outer <= inner then
		return nil
	end
	if attempt <= config.NEAR_PLAYER_ATTEMPTS and #context.anchors > 0 then
		local anchor = context.anchors[random:NextInteger(1, #context.anchors)]
		local angle = random:NextNumber(0, math.pi * 2)
		-- Uniform over the ring's area (square-root sampling): a plain uniform distance would put
		-- a sixth of these landings within 10 studs of the player's feet.
		local nearMin, nearMax = config.NEAR_PLAYER_MIN_STUDS, config.NEAR_PLAYER_MAX_STUDS
		local distance = math.sqrt(random:NextNumber(nearMin * nearMin, nearMax * nearMax))
		return Vector3.new(anchor.X + math.cos(angle) * distance, 0, anchor.Z + math.sin(angle) * distance)
	end
	local angle = random:NextNumber(0, math.pi * 2)
	local radius = math.sqrt(random:NextNumber(inner * inner, outer * outer))
	return Vector3.new(context.center.X + math.cos(angle) * radius, 0, context.center.Z + math.sin(angle) * radius)
end

-- Picks a landing on terrain. `raycast(x, z)` returns the ground under a point; `accept`, when
-- given, can refuse a grounded point (the node would not fit). Returns the grounded position and
-- unit normal, or nil after MAX_ATTEMPTS, with the attempts used and the last reason. Never errors.
function Rules.ChooseLanding(
	random: Random,
	context: LandingContext,
	config: LandingConfig,
	raycast: (number, number) -> GroundHit?,
	accept: ((Vector3) -> boolean)?
): (Vector3?, Vector3?, number, string)
	local lastReason = "NoAttempts"
	for attempt = 1, config.MAX_ATTEMPTS do
		local candidate = Rules.SampleCandidate(random, context, config, attempt)
		if candidate == nil then
			return nil, nil, attempt, "NoRoom"
		end
		local reason = Rules.CheckLandingPoint(candidate, context, config)
		if reason == nil then
			local ok, hit = pcall(raycast, candidate.X, candidate.Z)
			if not ok or type(hit) ~= "table" then
				reason = "NoGround"
			elseif not isFiniteVector(hit.position) or not isFiniteVector(hit.normal) or hit.normal.Magnitude <= 0 then
				reason = "BadGround"
			elseif hit.terrain ~= true then
				reason = "NotTerrain"
			else
				local normal = hit.normal.Unit
				local grounded = hit.position
				if normal.Y < config.MIN_GROUND_NORMAL_Y then
					reason = "Steep"
				else
					reason = Rules.CheckLandingPoint(grounded, context, config)
					if reason == nil and accept ~= nil then
						local accepted, result = pcall(accept, grounded)
						if not accepted or result ~= true then
							reason = "NodeBlocked"
						end
					end
					if reason == nil then
						return grounded, normal, attempt, ""
					end
				end
			end
		end
		lastReason = reason or lastReason
	end
	return nil, nil, config.MAX_ATTEMPTS, lastReason
end

-- How long before the day ends a shower must be over: the raid callout plays
-- RAIDS.WARNING.CALLOUT_SECONDS before a raid day change. Studio fast mode's 30 s day is all inside
-- that window, so there only the callout's own minimum (the day change itself) is kept clear.
function Rules.GetRaidClearance(fastMode: boolean, calloutSeconds: number, calloutMinSeconds: number): number
	return if fastMode then calloutMinSeconds else calloutSeconds
end

-- The server time by which a shower must be over (the day's end less the clearance), or nil
-- while the day isn't counting down (DayEndsAt is 0 while paused for a raid or outside a run).
function Rules.GetCutoff(dayEndsAt: any, clearanceSeconds: number): number?
	if not isFinite(dayEndsAt) or dayEndsAt <= 0 or not isFinite(clearanceSeconds) then
		return nil
	end
	return dayEndsAt - clearanceSeconds
end

-- "Open" when a shower of `durationSeconds` started `now` is over by the cutoff, "Closed" when it
-- would run past it (a scheduled shower then gives up), "Unknown" while the day isn't counting.
function Rules.GetStartWindow(now: number, cutoff: number?, durationSeconds: number): string
	if cutoff == nil or not isFinite(now) then
		return "Unknown"
	end
	return if now + durationSeconds <= cutoff then "Open" else "Closed"
end

-- A meteor is only published when its impact lands by the cutoff.
function Rules.ImpactFits(impactAt: number, cutoff: number?): boolean
	return cutoff ~= nil and isFinite(impactAt) and impactAt <= cutoff
end

-- Nil when a meteor node may go at `point`; otherwise why not. It keeps out of each deposit
-- keep-out (a used-up manifest deposit's anchor, so infinite-mode resupply can still place it)
-- and away from living crew members' positions by `playerClearance` (footprint plus a margin).
function Rules.CheckNodeSpot(point: Vector3, deposits: { Site }, players: { Vector3 }, playerClearance: number): string?
	if not isFiniteVector(point) then
		return "NotFinite"
	end
	for _, deposit in deposits do
		if horizontalDistance(point, deposit.position) < deposit.radius then
			return "NearDeposit"
		end
	end
	for _, position in players do
		if isFiniteVector(position) and horizontalDistance(point, position) < playerClearance then
			return "NearPlayer"
		end
	end
	return nil
end

-- Runs `body`; an error goes to `onError` with its traceback instead of escaping, so the caller's
-- clean-up always runs. True when the body finished.
function Rules.RunGuarded(body: () -> (), onError: (string) -> ()): boolean
	local ok, failure = xpcall(function()
		body()
	end, debug.traceback)
	if not ok then
		onError(tostring(failure))
	end
	return ok
end

-- Within the damage circle: horizontally inside the radius (edge included) and within the height
-- tolerance of the impact point.
function Rules.IsInBlast(impact: Vector3, position: Vector3, radius: number, heightTolerance: number): boolean
	if not isFiniteVector(impact) or not isFiniteVector(position) then
		return false
	end
	return horizontalDistance(impact, position) <= radius and math.abs(position.Y - impact.Y) <= heightTolerance
end

-- A player in the circle is hurt only when RunState.CanPlayerTakeDamage allows it (alive in an
-- active run, no cinematic, not in the protected opening).
function Rules.ShouldHurtPlayer(canTakeDamage: boolean, inBlast: boolean, health: number): boolean
	return canTakeDamage and inBlast and isFinite(health) and health > 0
end

-- Tags the damage's cause just before it, as every damage source does, so the death analytics
-- read it (PlayerLifeSystem clears it on death).
function Rules.HurtPlayer(player: Player, humanoid: Humanoid, damage: number, causeAttribute: string, cause: string): ()
	player:SetAttribute(causeAttribute, cause)
	humanoid:TakeDamage(damage)
end

-- The node's ore for a generator level; a level outside the table uses the nearest entry.
function Rules.GetNodeOre(oreByLevel: { string }, generatorLevel: number): string?
	local count = #oreByLevel
	if count == 0 then
		return nil
	end
	local level = if isFinite(generatorLevel) then math.floor(generatorLevel) else 1
	return oreByLevel[math.clamp(level, 1, count)]
end

function Rules.NewNodeLedger(): NodeLedger
	return { nodes = {}, count = 0 }
end

-- Records a new meteor node; false when the cap is reached or the id is taken.
function Rules.AddNode(
	ledger: NodeLedger,
	nodeId: string,
	position: Vector3,
	now: number,
	lifetimeSeconds: number,
	maxAlive: number
): boolean
	if nodeId == "" or ledger.nodes[nodeId] ~= nil or ledger.count >= maxAlive then
		return false
	end
	ledger.nodes[nodeId] = { position = position, expiresAt = now + lifetimeSeconds }
	ledger.count += 1
	return true
end

function Rules.CanAddNode(ledger: NodeLedger, maxAlive: number): boolean
	return ledger.count < maxAlive
end

-- Forgets a node (mined, expired or cleared); false when it wasn't recorded.
function Rules.RemoveNode(ledger: NodeLedger, nodeId: string): boolean
	if ledger.nodes[nodeId] == nil then
		return false
	end
	ledger.nodes[nodeId] = nil
	ledger.count -= 1
	return true
end

function Rules.IsExpired(ledger: NodeLedger, nodeId: string, now: number): boolean
	local entry = ledger.nodes[nodeId]
	return entry ~= nil and now >= entry.expiresAt
end

-- Ids of the recorded nodes whose time is up at `now`, sorted.
function Rules.GetExpired(ledger: NodeLedger, now: number): { string }
	local expired: { string } = {}
	for nodeId, entry in ledger.nodes do
		if now >= entry.expiresAt then
			table.insert(expired, nodeId)
		end
	end
	table.sort(expired)
	return expired
end

function Rules.GetNodePositions(ledger: NodeLedger): { Vector3 }
	local positions: { Vector3 } = {}
	for _, entry in ledger.nodes do
		table.insert(positions, entry.position)
	end
	return positions
end

local function checkTiming(
	errors: { string },
	label: string,
	timing: TimingConfig,
	shower: any,
	dayLength: number,
	clearance: number
)
	local duration, first, gap = timing.DURATION_SECONDS, timing.FIRST_IMPACT_SECONDS, timing.MIN_IMPACT_GAP_SECONDS
	if not isFinite(duration) or duration <= 0 then
		table.insert(errors, `{label}.DURATION_SECONDS must be positive`)
		return
	end
	if not isFinite(first) or first < shower.WARNING_SECONDS then
		table.insert(errors, `{label}.FIRST_IMPACT_SECONDS must be at least SHOWER.WARNING_SECONDS`)
		return
	end
	if not isFinite(gap) or gap <= shower.WARNING_SECONDS then
		table.insert(errors, `{label}.MIN_IMPACT_GAP_SECONDS must be longer than SHOWER.WARNING_SECONDS`)
		return
	end
	if isInteger(shower.MAX_METEORS) and shower.MAX_METEORS >= 1 and (duration - first) / shower.MAX_METEORS < gap then
		table.insert(errors, `{label}: MAX_METEORS impacts don't fit MIN_IMPACT_GAP_SECONDS apart`)
	end
	local delay = timing.START_DELAY_SECONDS
	if not isFinite(delay) or delay < 0 then
		table.insert(errors, `{label}.START_DELAY_SECONDS must be zero or more`)
	elseif not isFinite(dayLength) or not isFinite(clearance) or delay + duration > dayLength - clearance then
		table.insert(errors, `{label}: the start delay and duration must end before the raid callout`)
	end
end

local function requirePositive(errors: { string }, value: any, label: string)
	if not isFinite(value) or value <= 0 then
		table.insert(errors, `{label} must be positive`)
	end
end

local function requireText(errors: { string }, value: any, label: string)
	if type(value) ~= "string" or value == "" then
		table.insert(errors, `{label} must be non-empty text`)
	end
end

-- Every problem with a METEOR config, or an empty list. `knownOres` is MINING.RESOURCES, the day
-- lengths are RUN.DAY_LENGTH_SECONDS and STUDIO_TEST.DAY_LENGTH_SECONDS, and the callout times are
-- RAIDS.WARNING.CALLOUT_SECONDS and CALLOUT_MIN_SECONDS (see GetRaidClearance).
function Rules.ValidateConfig(
	config: any,
	knownOres: { [string]: any },
	dayLengthSeconds: number,
	studioDayLengthSeconds: number,
	calloutSeconds: number,
	calloutMinSeconds: number
): { string }
	local errors: { string } = {}
	if type(config) ~= "table" then
		return { "METEOR must be a table" }
	end
	local schedule, shower, landing = config.SCHEDULE, config.SHOWER, config.LANDING
	local hazard, nodes, text, studio = config.HAZARD, config.NODES, config.TEXT, config.STUDIO_FAST
	if
		type(schedule) ~= "table"
		or type(shower) ~= "table"
		or type(landing) ~= "table"
		or type(hazard) ~= "table"
		or type(nodes) ~= "table"
		or type(text) ~= "table"
		or type(studio) ~= "table"
		or type(config.STATE) ~= "table"
		or type(config.PRESENTATION) ~= "table"
	then
		return { "METEOR is missing a section" }
	end

	if not isInteger(schedule.FIRST_DAY) or schedule.FIRST_DAY < 2 then
		table.insert(errors, "SCHEDULE.FIRST_DAY must be an integer of at least 2")
	end
	if not isInteger(schedule.MIN_CHANGES_BETWEEN) or schedule.MIN_CHANGES_BETWEEN < 1 then
		table.insert(errors, "SCHEDULE.MIN_CHANGES_BETWEEN must be a positive integer")
	end
	if not isInteger(schedule.MAX_CHANGES_BETWEEN) or schedule.MAX_CHANGES_BETWEEN < schedule.MIN_CHANGES_BETWEEN then
		table.insert(errors, "SCHEDULE.MAX_CHANGES_BETWEEN must be an integer of at least MIN_CHANGES_BETWEEN")
	end
	if not isFinite(schedule.SLOT_CHANCE) or schedule.SLOT_CHANCE < 0 or schedule.SLOT_CHANCE > 1 then
		table.insert(errors, "SCHEDULE.SLOT_CHANCE must be between 0 and 1")
	end
	requireText(errors, schedule.SEED_NAMESPACE, "SCHEDULE.SEED_NAMESPACE")
	requirePositive(errors, config.START_RETRY_SECONDS, "START_RETRY_SECONDS")
	requirePositive(errors, config.ANNOUNCE_RETRY_SECONDS, "ANNOUNCE_RETRY_SECONDS")

	if
		not isInteger(shower.MIN_METEORS)
		or shower.MIN_METEORS < 1
		or not isInteger(shower.MAX_METEORS)
		or shower.MAX_METEORS < shower.MIN_METEORS
	then
		table.insert(errors, "SHOWER.MIN_METEORS and MAX_METEORS must be integers with 1 <= MIN <= MAX")
	end
	requirePositive(errors, shower.WARNING_SECONDS, "SHOWER.WARNING_SECONDS")
	if isFinite(shower.WARNING_SECONDS) then
		checkTiming(errors, "SHOWER", {
			DURATION_SECONDS = shower.DURATION_SECONDS,
			FIRST_IMPACT_SECONDS = shower.FIRST_IMPACT_SECONDS,
			MIN_IMPACT_GAP_SECONDS = shower.MIN_IMPACT_GAP_SECONDS,
			START_DELAY_SECONDS = config.START_DELAY_SECONDS,
		}, shower, dayLengthSeconds, Rules.GetRaidClearance(false, calloutSeconds, calloutMinSeconds))
		checkTiming(
			errors,
			"STUDIO_FAST",
			studio,
			shower,
			studioDayLengthSeconds,
			Rules.GetRaidClearance(true, calloutSeconds, calloutMinSeconds)
		)
	end

	for _, key in
		{
			"BUBBLE_MARGIN_STUDS",
			"BOUNDARY_INSET_STUDS",
			"GENERATOR_CLEARANCE_STUDS",
			"POI_CLEARANCE_STUDS",
			"SPACING_STUDS",
			"NEAR_PLAYER_MAX_STUDS",
		}
	do
		requirePositive(errors, landing[key], `LANDING.{key}`)
	end
	if
		not isFinite(landing.NEAR_PLAYER_MIN_STUDS)
		or landing.NEAR_PLAYER_MIN_STUDS < 0
		or landing.NEAR_PLAYER_MIN_STUDS > landing.NEAR_PLAYER_MAX_STUDS
	then
		table.insert(errors, "LANDING.NEAR_PLAYER_MIN_STUDS must be between 0 and NEAR_PLAYER_MAX_STUDS")
	end
	if not isInteger(landing.MAX_ATTEMPTS) or landing.MAX_ATTEMPTS < 1 then
		table.insert(errors, "LANDING.MAX_ATTEMPTS must be a positive integer")
	end
	if
		not isInteger(landing.NEAR_PLAYER_ATTEMPTS)
		or landing.NEAR_PLAYER_ATTEMPTS < 0
		or landing.NEAR_PLAYER_ATTEMPTS > landing.MAX_ATTEMPTS
	then
		table.insert(errors, "LANDING.NEAR_PLAYER_ATTEMPTS must be an integer from 0 to MAX_ATTEMPTS")
	end
	if
		not isFinite(landing.MIN_GROUND_NORMAL_Y)
		or landing.MIN_GROUND_NORMAL_Y <= 0
		or landing.MIN_GROUND_NORMAL_Y > 1
	then
		table.insert(errors, "LANDING.MIN_GROUND_NORMAL_Y must be in (0, 1]")
	end

	requirePositive(errors, hazard.RADIUS_STUDS, "HAZARD.RADIUS_STUDS")
	if not isFinite(hazard.HEIGHT_TOLERANCE_STUDS) or hazard.HEIGHT_TOLERANCE_STUDS < 0 then
		table.insert(errors, "HAZARD.HEIGHT_TOLERANCE_STUDS must be zero or more")
	end
	for _, key in { "PLAYER_DAMAGE", "ALIEN_DAMAGE" } do
		if not isFinite(hazard[key]) or hazard[key] < 0 then
			table.insert(errors, `HAZARD.{key} must be zero or more`)
		end
	end
	if type(hazard.DAMAGE_ALIENS) ~= "boolean" then
		table.insert(errors, "HAZARD.DAMAGE_ALIENS must be true or false")
	end
	requireText(errors, hazard.DAMAGE_CAUSE, "HAZARD.DAMAGE_CAUSE")

	requirePositive(errors, nodes.LIFETIME_SECONDS, "NODES.LIFETIME_SECONDS")
	if not isInteger(nodes.MAX_ALIVE) or nodes.MAX_ALIVE < 1 then
		table.insert(errors, "NODES.MAX_ALIVE must be a positive integer")
	end
	if type(nodes.SIZE) ~= "string" or NODE_SIZES[nodes.SIZE] == nil then
		table.insert(errors, "NODES.SIZE must be Large, Medium or Small")
	end
	if type(nodes.ORE_BY_LEVEL) ~= "table" or #nodes.ORE_BY_LEVEL == 0 then
		table.insert(errors, "NODES.ORE_BY_LEVEL must list at least one ore")
	else
		for level, ore in nodes.ORE_BY_LEVEL do
			if type(ore) ~= "string" or knownOres[ore] == nil then
				table.insert(errors, `NODES.ORE_BY_LEVEL[{level}] is not a mined resource`)
			end
		end
	end
	if not isFinite(nodes.PLAYER_CLEARANCE_STUDS) or nodes.PLAYER_CLEARANCE_STUDS < 0 then
		table.insert(errors, "NODES.PLAYER_CLEARANCE_STUDS must be zero or more")
	end
	requireText(errors, nodes.TAG, "NODES.TAG")
	requireText(errors, nodes.EXPIRES_AT_ATTRIBUTE, "NODES.EXPIRES_AT_ATTRIBUTE")
	requireText(errors, text.ANNOUNCE, "TEXT.ANNOUNCE")
	requireText(errors, text.STARTED, "TEXT.STARTED")
	if type(config.NOTICE) ~= "table" then
		table.insert(errors, "NOTICE must be a table")
	else
		requireText(errors, config.NOTICE.TEXT_ATTRIBUTE_NAME, "NOTICE.TEXT_ATTRIBUTE_NAME")
		requireText(errors, config.NOTICE.REVISION_ATTRIBUTE_NAME, "NOTICE.REVISION_ATTRIBUTE_NAME")
	end
	requireText(errors, config.STATE.FOLDER_NAME, "STATE.FOLDER_NAME")
	requireText(errors, config.STATE.ACTIVE_WORKSPACE_ATTRIBUTE, "STATE.ACTIVE_WORKSPACE_ATTRIBUTE")
	requirePositive(errors, config.STATE.CLEANUP_SECONDS, "STATE.CLEANUP_SECONDS")
	return errors
end

return table.freeze(Rules)
