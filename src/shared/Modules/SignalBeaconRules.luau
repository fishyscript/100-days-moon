--!strict

-- Pure rules for the Signal Beacon (docs/specs/exploration-content.md, phase 1). No services:
-- SignalBeaconSystem supplies positions, health and time, so every rule here runs offline
-- (SignalBeaconRulesTests). Config: Shared.Config.SignalBeaconConfig.

local SignalBeaconConfig = require(script.Parent.Parent.Config.SignalBeaconConfig)
local AirZoneRules = require(script.Parent.AirZoneRules)

export type State = "Dormant" | "Active" | "Cooldown" | "Done"
export type Outcome = "Running" | "Success" | "LeftRing" | "MastDestroyed"
-- What can happen to a mast. "Interrupted" is an attempt cut off by its model going away;
-- "Reset" is the run leaving Active.
export type Event = "Activate" | "Success" | "LeftRing" | "MastDestroyed" | "CooldownOver" | "Interrupted" | "Reset"
export type Config = typeof(SignalBeaconConfig)
export type ModelConfig = typeof(SignalBeaconConfig.MODEL)
export type AirZoneConfig = typeof(SignalBeaconConfig.AIR_ZONE)
export type PlaceholderConfig = typeof(SignalBeaconConfig.PLACEHOLDER)
-- What config validation needs to know about an attacker's enemy definition.
export type EnemyInfo = { attackMode: string, isLatcher: boolean, strikeReach: number, leashRadius: number }

-- One attempt's hold. Progress counts only while someone is in the ring; `outsideSeconds` is how
-- long the ring has been empty.
export type Hold = {
	progressSeconds: number,
	outsideSeconds: number,
	health: number,
	maxHealth: number,
}

export type HoldConfig = {
	SECONDS: number,
	RING_RADIUS_STUDS: number,
	RING_HEIGHT_TOLERANCE_STUDS: number,
	GRACE_SECONDS: number,
	TICK_SECONDS: number,
	MAX_STEP_SECONDS: number,
	COOLDOWN_SECONDS: number,
}

export type ActivationInput = {
	runActive: boolean,
	state: State,
	reachable: boolean,
	otherActive: boolean,
	cinematic: boolean,
	canAct: boolean,
	alive: boolean,
	distance: number,
	maxDistance: number,
	cooledDown: boolean,
}

export type SiteCandidate = {
	id: string,
	x: number,
	z: number,
	visited: boolean,
	reachable: boolean,
	marked: boolean,
}

export type SpawnSpec = { enemyType: string, delaySeconds: number, firstOffset: number }

export type PodConfig = {
	RADII_STUDS: { number },
	ANGLE_STEPS: number,
	START_ANGLE_DEGREES: number,
	ANGLE_STAGGER_DEGREES: number,
	GENERATOR_MARGIN_STUDS: number,
	CLEARANCE_SIZE: Vector3,
}

-- What the server learns about a mast model (installed template or placeholder) before using it.
export type ModelSummary = {
	isArchivableModel: boolean,
	rootName: string?,
	rootIsPart: boolean,
	collisionParts: number,
	-- Charge index -> how many parts named CHARGE_PREFIX..index carry that ChargeIndex.
	chargeIndices: { [number]: number },
	topLight: boolean,
	beaconLight: boolean,
	dishParts: number,
	dishPivot: boolean,
	attachments: { [string]: boolean },
	-- The first scripted, prompt, sound or GUI descendant's class, if any.
	forbidden: string?,
	partCount: number,
	height: number,
}

local SignalBeaconRules = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isPositive(value: any): boolean
	return isFinite(value) and value > 0
end

-- The mast's state machine. Done is final for the run (only a reset clears it); anything not
-- listed leaves the state as it is.
function SignalBeaconRules.Transition(state: State, event: Event): State
	if event == "Reset" then
		return "Dormant"
	elseif state == "Dormant" and event == "Activate" then
		return "Active"
	elseif state == "Active" and event == "Success" then
		return "Done"
	elseif state == "Active" and (event == "LeftRing" or event == "MastDestroyed") then
		return "Cooldown"
	elseif state == "Active" and event == "Interrupted" then
		return "Dormant"
	elseif state == "Cooldown" and event == "CooldownOver" then
		return "Dormant"
	end
	return state
end

function SignalBeaconRules.NewHold(maxHealth: number): Hold
	local health = if isPositive(maxHealth) then maxHealth else 1
	return { progressSeconds = 0, outsideSeconds = 0, health = health, maxHealth = health }
end

-- Why a crew member can't switch a mast on, or nil. Order matters only for the reported reason.
function SignalBeaconRules.GetActivationRefusal(input: ActivationInput): string?
	if not input.runActive then
		return "RunNotActive"
	elseif input.state ~= "Dormant" then
		return `State:{input.state}`
	elseif not input.reachable then
		return "Unreachable"
	elseif input.otherActive then
		return "AnotherActive"
	elseif input.cinematic then
		return "Cinematic"
	elseif not input.canAct then
		return "CannotAct"
	elseif not input.alive then
		return "NotAlive"
	elseif not input.cooledDown then
		return "Cooldown"
	elseif not (isFinite(input.distance) and input.distance <= input.maxDistance) then
		return "TooFar"
	end
	return nil
end

-- The prompt shows only where a trigger could succeed (the per-player checks happen on trigger).
function SignalBeaconRules.IsPromptEnabled(
	runActive: boolean,
	state: State,
	reachable: boolean,
	otherActive: boolean
): boolean
	return runActive and state == "Dormant" and reachable and not otherActive
end

-- Horizontal distance within the ring radius, and within the height tolerance of the mast base.
function SignalBeaconRules.IsInsideRing(
	mastPosition: Vector3,
	position: Vector3,
	radius: number,
	heightTolerance: number
): boolean
	if
		not isFinite(position.X)
		or not isFinite(position.Y)
		or not isFinite(position.Z)
		or not isPositive(radius)
		or not isFinite(heightTolerance)
	then
		return false
	end
	local dx = position.X - mastPosition.X
	local dz = position.Z - mastPosition.Z
	return dx * dx + dz * dz <= radius * radius and math.abs(position.Y - mastPosition.Y) <= heightTolerance
end

-- A finished beacon's air zone around its grounded base (docs/specs/beacon-oxygen-zone.md), for
-- Oxygen.SetAirZone.
function SignalBeaconRules.BuildAirZone(mastPosition: Vector3, config: AirZoneConfig): AirZoneRules.Zone
	return {
		center = mastPosition,
		radius = config.RADIUS_STUDS,
		heightTolerance = config.HEIGHT_TOLERANCE_STUDS,
		refillSeconds = config.REFILL_SECONDS,
	}
end

-- Damage from one strike; never below zero, never from a bad number.
function SignalBeaconRules.ApplyDamage(hold: Hold, amount: number): Hold
	if not isPositive(amount) then
		return hold
	end
	local nextHold = table.clone(hold)
	nextHold.health = math.max(0, hold.health - amount)
	return nextHold
end

-- `count` latched aliens draining `perSecond` each for `seconds`.
function SignalBeaconRules.ApplyDrain(hold: Hold, count: number, perSecond: number, seconds: number): Hold
	if not isPositive(count) or not isPositive(perSecond) or not isPositive(seconds) then
		return hold
	end
	return SignalBeaconRules.ApplyDamage(hold, count * perSecond * seconds)
end

-- One hold step of `seconds`. A destroyed mast fails first; then progress (only with someone in
-- the ring) can finish the hold; then an empty ring past the grace fails it.
function SignalBeaconRules.StepHold(
	hold: Hold,
	seconds: number,
	anyoneInside: boolean,
	config: HoldConfig
): (Hold, Outcome)
	if hold.health <= 0 then
		return hold, "MastDestroyed"
	end
	local step = if isPositive(seconds) then seconds else 0
	local nextHold = table.clone(hold)
	if anyoneInside then
		nextHold.progressSeconds = math.min(config.SECONDS, hold.progressSeconds + step)
		nextHold.outsideSeconds = 0
	else
		nextHold.outsideSeconds = hold.outsideSeconds + step
	end
	if nextHold.progressSeconds >= config.SECONDS then
		return nextHold, "Success"
	elseif nextHold.outsideSeconds > config.GRACE_SECONDS then
		return nextHold, "LeftRing"
	end
	return nextHold, "Running"
end

function SignalBeaconRules.GetProgressRatio(hold: Hold, holdSeconds: number): number
	if not isPositive(holdSeconds) then
		return 0
	end
	return math.clamp(hold.progressSeconds / holdSeconds, 0, 1)
end

-- Rounded down to `step`, so a replicated value changes only when it moves a whole step. Full
-- progress is always exactly 1.
function SignalBeaconRules.QuantizeRatio(ratio: number, step: number): number
	if not isFinite(ratio) or ratio <= 0 then
		return 0
	elseif ratio >= 1 then
		return 1
	elseif not isPositive(step) then
		return ratio
	end
	return math.floor(ratio / step + 1e-9) * step
end

function SignalBeaconRules.GetHealthRatio(health: any, maxHealth: any): number
	if not isFinite(health) or not isPositive(maxHealth) then
		return 0
	end
	return math.clamp(health / maxHealth, 0, 1)
end

-- Segment i (1-based) lights once the hold is i / count done.
function SignalBeaconRules.GetLitSegments(ratio: number, count: number): number
	if not isFinite(ratio) or count < 1 then
		return 0
	end
	return math.clamp(math.floor(math.clamp(ratio, 0, 1) * count + 1e-9), 0, count)
end

function SignalBeaconRules.GetPitch(ratio: number, startPitch: number, endPitch: number): number
	local t = if isFinite(ratio) then math.clamp(ratio, 0, 1) else 0
	return startPitch + (endPitch - startPitch) * t
end

-- Whole seconds left on a cooldown, at least 0.
function SignalBeaconRules.GetCooldownSecondsLeft(endsAt: any, now: number): number
	if not isFinite(endsAt) then
		return 0
	end
	return math.max(0, math.ceil(endsAt - now - 1e-9))
end

function SignalBeaconRules.IsCooldownOver(endsAt: number, now: number): boolean
	return not isFinite(endsAt) or now >= endsAt
end

-- Attackers whose time has come and that haven't spawned yet, in spawn order.
function SignalBeaconRules.GetDueSpawns(
	elapsedSeconds: number,
	spawns: { SpawnSpec },
	spawned: { [number]: boolean }
): { number }
	local due: { number } = {}
	for index, spawn in spawns do
		if not spawned[index] and elapsedSeconds >= spawn.delaySeconds then
			table.insert(due, index)
		end
	end
	return due
end

-- Offset indices to try, starting at `first` and wrapping round the list.
function SignalBeaconRules.GetOffsetOrder(count: number, first: number): { number }
	local order: { number } = {}
	if count < 1 then
		return order
	end
	local start = if isFinite(first) and first >= 1 and first <= count and first % 1 == 0 then first else 1
	for step = 0, count - 1 do
		table.insert(order, (start - 1 + step) % count + 1)
	end
	return order
end

-- The nearest site to (x, z) that is unvisited, reachable, not the beacon's own site and not
-- marked yet; nil when there is none. Ties go to the lower id, so the choice is stable.
function SignalBeaconRules.ChooseSiteToMark(
	x: number,
	z: number,
	candidates: { SiteCandidate },
	excludeId: string
): string?
	local bestId: string? = nil
	local bestDistance = math.huge
	for _, candidate in candidates do
		if
			candidate.id == excludeId
			or candidate.visited
			or not candidate.reachable
			or candidate.marked
			or not isFinite(candidate.x)
			or not isFinite(candidate.z)
		then
			continue
		end
		local dx = candidate.x - x
		local dz = candidate.z - z
		local distance = dx * dx + dz * dz
		if distance < bestDistance or (distance == bestDistance and bestId ~= nil and candidate.id < bestId) then
			bestId = candidate.id
			bestDistance = distance
		end
	end
	return bestId
end

-- A marked site's beam goes out once the crew has been there, when the config says so.
function SignalBeaconRules.ShouldClearMark(visited: boolean, clearOnVisit: boolean): boolean
	return clearOnVisit and visited
end

-- Camp spots for the `serial`-th pod around the generator at `center`, in the order to try them:
-- each radius in turn at evenly spaced bearings, rotated a little more for every pod so pods
-- don't stack. Spots inside the generator collider plus the margin are left out.
function SignalBeaconRules.GetPodCandidates(
	center: Vector3,
	config: PodConfig,
	serial: number,
	generatorHalfWidth: number
): { Vector3 }
	local spots: { Vector3 } = {}
	local steps = math.max(1, math.floor(config.ANGLE_STEPS))
	local stagger = if isFinite(serial) then serial * config.ANGLE_STAGGER_DEGREES else 0
	local podHalf = math.max(config.CLEARANCE_SIZE.X, config.CLEARANCE_SIZE.Z) / 2
	local minimum = generatorHalfWidth + config.GENERATOR_MARGIN_STUDS + podHalf
	for _, radius in config.RADII_STUDS do
		if not isPositive(radius) or radius < minimum then
			continue
		end
		for step = 0, steps - 1 do
			local angle = math.rad(config.START_ANGLE_DEGREES + stagger + step * 360 / steps)
			table.insert(
				spots,
				Vector3.new(center.X + math.cos(angle) * radius, center.Y, center.Z + math.sin(angle) * radius)
			)
		end
	end
	return spots
end

-- Problems with a mast model's contract (docs/assets/signal-beacon.md); empty when it is usable.
function SignalBeaconRules.CheckModelSummary(summary: ModelSummary, model: ModelConfig): { string }
	local problems: { string } = {}
	if not summary.isArchivableModel then
		table.insert(problems, "not an Archivable Model")
	end
	if summary.rootName ~= model.ROOT_NAME or not summary.rootIsPart then
		table.insert(problems, `PrimaryPart must be the {model.ROOT_NAME} part`)
	end
	if summary.collisionParts < 1 then
		table.insert(problems, `{model.COLLISION_FOLDER_NAME} folder needs at least one part`)
	end
	for index = 1, model.CHARGE_COUNT do
		if summary.chargeIndices[index] ~= 1 then
			table.insert(
				problems,
				`needs exactly one {model.CHARGE_PREFIX}{index} with {model.CHARGE_INDEX_ATTRIBUTE} = {index}`
			)
		end
	end
	if not summary.topLight then
		table.insert(problems, `missing {model.TOP_LIGHT_NAME} part`)
	elseif not summary.beaconLight then
		table.insert(problems, `{model.TOP_LIGHT_NAME} needs a PointLight named {model.LIGHT_NAME}`)
	end
	if summary.dishParts < 1 then
		table.insert(problems, `no part with {model.ANIM_GROUP_ATTRIBUTE} = {model.DISH_GROUP_NAME}`)
	end
	if not summary.dishPivot then
		table.insert(problems, `missing {model.DISH_PIVOT_NAME} Attachment`)
	end
	for _, name in { model.PROMPT_ANCHOR_NAME, model.HEALTH_ANCHOR_NAME, model.BEAM_ORIGIN_NAME } do
		if not summary.attachments[name] then
			table.insert(problems, `missing {name} Attachment`)
		end
	end
	if summary.forbidden ~= nil then
		table.insert(problems, `may not contain a {summary.forbidden}`)
	end
	return problems
end

-- The placeholder's own checks: the contract plus the brief's size and part budget.
function SignalBeaconRules.CheckPlaceholder(placeholder: PlaceholderConfig, model: ModelConfig): { string }
	local problems: { string } = {}
	local summary: ModelSummary = {
		isArchivableModel = true,
		rootName = model.ROOT_NAME,
		rootIsPart = true,
		collisionParts = #placeholder.COLLIDERS,
		chargeIndices = {},
		topLight = false,
		beaconLight = false,
		dishParts = 0,
		dishPivot = false,
		attachments = {},
		forbidden = nil,
		-- Root, visuals and colliders.
		partCount = 1 + #placeholder.PARTS + #placeholder.COLLIDERS,
		height = 0,
	}
	local names: { [string]: boolean } = {}
	for _, spec in placeholder.PARTS do
		if names[spec.name] then
			table.insert(problems, `duplicate part name {spec.name}`)
		end
		names[spec.name] = true
		if placeholder.PALETTE[spec.palette] == nil then
			table.insert(problems, `{spec.name} uses unknown palette entry {spec.palette}`)
		end
		local attributes = spec.attributes or {}
		local chargeIndex = attributes[model.CHARGE_INDEX_ATTRIBUTE]
		if type(chargeIndex) == "number" and spec.name == `{model.CHARGE_PREFIX}{chargeIndex}` then
			summary.chargeIndices[chargeIndex] = (summary.chargeIndices[chargeIndex] or 0) + 1
		end
		if attributes[model.ANIM_GROUP_ATTRIBUTE] == model.DISH_GROUP_NAME then
			summary.dishParts += 1
		end
		if spec.name == model.TOP_LIGHT_NAME then
			summary.topLight = true
			summary.beaconLight = spec.light == true
		end
		-- The top of the part's box. With CFrame.fromEulerAnglesYXZ the yaw keeps world Y, so the
		-- box's vertical half-extent comes from the pitch and roll alone (row 2 of Rx * Rz).
		local rotation = spec.rotation or { 0, 0, 0 }
		local pitch, roll = math.rad(rotation[1]), math.rad(rotation[3])
		local halfHeight = math.abs(math.cos(pitch) * math.sin(roll)) * spec.size[1] / 2
			+ math.abs(math.cos(pitch) * math.cos(roll)) * spec.size[2] / 2
			+ math.abs(math.sin(pitch)) * spec.size[3] / 2
		summary.height = math.max(summary.height, spec.position[2] + halfHeight)
	end
	for _, attachment in placeholder.ATTACHMENTS do
		if not names[attachment.part] then
			table.insert(problems, `{attachment.name} names unknown part {attachment.part}`)
		end
		if attachment.name == model.DISH_PIVOT_NAME then
			summary.dishPivot = true
		else
			summary.attachments[attachment.name] = true
		end
	end
	for _, problem in SignalBeaconRules.CheckModelSummary(summary, model) do
		table.insert(problems, problem)
	end
	if summary.partCount > model.MAX_PLACEHOLDER_PARTS then
		table.insert(problems, `{summary.partCount} parts, more than {model.MAX_PLACEHOLDER_PARTS}`)
	end
	if summary.height < model.MIN_HEIGHT_STUDS or summary.height > model.MAX_HEIGHT_STUDS then
		table.insert(
			problems,
			`height {summary.height} outside {model.MIN_HEIGHT_STUDS}-{model.MAX_HEIGHT_STUDS} studs`
		)
	end
	return problems
end

-- Problems with GameConfig.BEACON, given the enemy config and the caps it must fit under; empty
-- when valid. SignalBeaconSystem refuses to load with any.
function SignalBeaconRules.ValidateConfig(
	config: Config,
	enemies: { [string]: EnemyInfo },
	globalCap: number,
	raidCap: number,
	poiCap: number,
	cacheDefinitions: { [string]: any }
): { string }
	local errors: { string } = {}
	local function check(condition: boolean, message: string): ()
		if not condition then
			table.insert(errors, message)
		end
	end
	local function isWhole(value: any): boolean
		return isPositive(value) and value % 1 == 0
	end
	local hold = config.HOLD
	-- Notices print these with %d, which throws on a fraction.
	check(isWhole(hold.SECONDS), "HOLD.SECONDS must be a positive whole number")
	check(isPositive(hold.RING_RADIUS_STUDS), "HOLD.RING_RADIUS_STUDS must be positive")
	check(isPositive(hold.RING_HEIGHT_TOLERANCE_STUDS), "HOLD.RING_HEIGHT_TOLERANCE_STUDS must be positive")
	check(isFinite(hold.GRACE_SECONDS) and hold.GRACE_SECONDS >= 0, "HOLD.GRACE_SECONDS must be at least 0")
	check(isPositive(hold.TICK_SECONDS) and hold.TICK_SECONDS <= 1, "HOLD.TICK_SECONDS must be in (0, 1]")
	check(isWhole(hold.COOLDOWN_SECONDS), "HOLD.COOLDOWN_SECONDS must be a positive whole number")
	check(isPositive(hold.MAX_STEP_SECONDS), "HOLD.MAX_STEP_SECONDS must be positive")
	check(
		isPositive(config.PROMPT.HOLD_SECONDS) and isPositive(config.PROMPT.MAX_DISTANCE_STUDS),
		"PROMPT hold and distance must be positive"
	)
	check(
		isFinite(config.PROMPT.DISTANCE_PADDING_STUDS) and config.PROMPT.DISTANCE_PADDING_STUDS >= 0,
		"PROMPT.DISTANCE_PADDING_STUDS must be at least 0"
	)
	check(config.PROMPT.MAX_DISTANCE_STUDS < hold.RING_RADIUS_STUDS, "the prompt must sit inside the ring")
	local mast = config.MAST
	check(isPositive(mast.MAX_HEALTH), "MAST.MAX_HEALTH must be positive")
	check(isFinite(mast.HIT_RADIUS_STUDS) and mast.HIT_RADIUS_STUDS >= 0, "MAST.HIT_RADIUS_STUDS must be at least 0")
	local attackers = config.ATTACKERS
	check(
		isPositive(attackers.ENEMY_BUDGET) and attackers.ENEMY_BUDGET % 1 == 0,
		"ATTACKERS.ENEMY_BUDGET must be a positive integer"
	)
	check(#attackers.SPAWNS >= 1, "ATTACKERS.SPAWNS is empty")
	check(#attackers.SPAWNS <= attackers.ENEMY_BUDGET, "ATTACKERS.SPAWNS needs more than the enemy budget")
	check(#attackers.OFFSETS >= #attackers.SPAWNS, "ATTACKERS.OFFSETS needs one point per attacker")
	for index, spawn in attackers.SPAWNS do
		local definition = enemies[spawn.enemyType]
		check(definition ~= nil, `ATTACKERS.SPAWNS[{index}] names unknown enemy {spawn.enemyType}`)
		check(isFinite(spawn.delaySeconds) and spawn.delaySeconds >= 0, `ATTACKERS.SPAWNS[{index}] delay`)
		check(
			isFinite(spawn.firstOffset) and spawn.firstOffset >= 1 and spawn.firstOffset <= #attackers.OFFSETS,
			`ATTACKERS.SPAWNS[{index}] firstOffset is out of range`
		)
		check(spawn.delaySeconds < hold.SECONDS, `ATTACKERS.SPAWNS[{index}] arrives after the hold ends`)
		if definition ~= nil then
			check(definition.attackMode == "Melee", `{spawn.enemyType} must be a melee alien`)
			if definition.isLatcher then
				check(
					isPositive(mast.DRAIN_PER_SECOND[spawn.enemyType]),
					`MAST.DRAIN_PER_SECOND.{spawn.enemyType} is missing`
				)
			else
				check(
					isPositive(mast.STRIKE_DAMAGE[spawn.enemyType]),
					`MAST.STRIKE_DAMAGE.{spawn.enemyType} is missing`
				)
			end
		end
	end
	for index, offset in attackers.OFFSETS do
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		check(distance > hold.RING_RADIUS_STUDS, `ATTACKERS.OFFSETS[{index}] is inside the ring`)
	end
	check(isFinite(attackers.SPAWN_LIFT_STUDS) and attackers.SPAWN_LIFT_STUDS >= 0, "ATTACKERS.SPAWN_LIFT_STUDS")
	-- Unprovoked-player targeting: the three radii, the far-side hug, and the anchor inside both
	-- the ring and every fighter's spawn leash (so targeting and its strikes agree).
	local aggro, leash = attackers.PLAYER_AGGRO_RADIUS_STUDS, attackers.PLAYER_LEASH_RADIUS_STUDS
	local anchor, halfWidth = attackers.PLAYER_ANCHOR_RADIUS_STUDS, attackers.PLAYER_HALF_WIDTH_STUDS
	local radiiValid = isPositive(aggro) and isFinite(leash) and isPositive(anchor) and isFinite(halfWidth)
	check(radiiValid and leash >= aggro, "ATTACKERS player radii must be finite, with the leash at least the aggro")
	check(radiiValid and anchor <= hold.RING_RADIUS_STUDS, "ATTACKERS.PLAYER_ANCHOR_RADIUS_STUDS must fit in the ring")
	local farthestOffset = 0
	for _, offset in attackers.OFFSETS do
		farthestOffset = math.max(farthestOffset, Vector3.new(offset.X, 0, offset.Z).Magnitude)
	end
	for _, spawn in attackers.SPAWNS do
		local definition = enemies[spawn.enemyType]
		if definition == nil or definition.isLatcher or not radiiValid then
			continue
		end
		check(
			aggro >= mast.HIT_RADIUS_STUDS * 2 + definition.strikeReach + halfWidth,
			`ATTACKERS.PLAYER_AGGRO_RADIUS_STUDS must reach a crew member hugging the far side of the mast from a {spawn.enemyType} striking it`
		)
		-- canHitPlayer measures 3D from the spawn point, which is lifted SPAWN_LIFT_STUDS; terrain
		-- height inside the anchor isn't counted (the margin today is about 23 studs).
		check(
			math.sqrt((farthestOffset + anchor) ^ 2 + attackers.SPAWN_LIFT_STUDS ^ 2) <= definition.leashRadius,
			`the anchor must fit inside the {spawn.enemyType}'s spawn leash from every spawn point`
		)
	end
	check(
		isFinite(attackers.CLEARANCE_LIFT_STUDS) and attackers.CLEARANCE_LIFT_STUDS >= 0,
		"ATTACKERS.CLEARANCE_LIFT_STUDS must be at least 0"
	)
	check(
		raidCap + poiCap + (if isFinite(attackers.ENEMY_BUDGET) then attackers.ENEMY_BUDGET else math.huge) <= globalCap,
		"raid + POI + beacon enemy budgets exceed ENEMIES.GLOBAL_LIVING_CAP"
	)
	check(
		isFinite(config.REWARD.COINS) and config.REWARD.COINS >= 0 and config.REWARD.COINS % 1 == 0,
		"REWARD.COINS must be a whole number of at least 0"
	)
	check(type(config.REWARD.CLEAR_BEAM_ON_VISIT) == "boolean", "REWARD.CLEAR_BEAM_ON_VISIT must be a boolean")
	local air = config.AIR_ZONE
	local airProblem = AirZoneRules.ValidateZone(SignalBeaconRules.BuildAirZone(Vector3.new(0, 0, 0), air))
	check(airProblem == nil, `AIR_ZONE: {airProblem}`)
	-- The air covers the circle the crew defended, so the success effect's ring and the air agree.
	check(
		isFinite(air.RADIUS_STUDS) and air.RADIUS_STUDS >= hold.RING_RADIUS_STUDS,
		"AIR_ZONE.RADIUS_STUDS must be at least HOLD.RING_RADIUS_STUDS"
	)
	check(
		isFinite(air.HEIGHT_TOLERANCE_STUDS) and air.HEIGHT_TOLERANCE_STUDS >= hold.RING_HEIGHT_TOLERANCE_STUDS,
		"AIR_ZONE.HEIGHT_TOLERANCE_STUDS must be at least HOLD.RING_HEIGHT_TOLERANCE_STUDS"
	)
	check(
		isFinite(air.FALLBACK_BEAM_HEIGHT_STUDS) and air.FALLBACK_BEAM_HEIGHT_STUDS >= 0,
		"AIR_ZONE.FALLBACK_BEAM_HEIGHT_STUDS must be at least 0"
	)
	check(type(air.ZONE_ID_PREFIX) == "string" and air.ZONE_ID_PREFIX ~= "", "AIR_ZONE.ZONE_ID_PREFIX is missing")
	local pod = config.POD
	check(cacheDefinitions[pod.CACHE_ID] ~= nil, `POD.CACHE_ID {pod.CACHE_ID} is not a CacheCatalog definition`)
	check(#pod.RADII_STUDS >= 1 and isPositive(pod.ANGLE_STEPS), "POD needs radii and angle steps")
	check(isPositive(pod.FALL_SECONDS) and isPositive(pod.WAIT_RETRY_SECONDS), "POD timings must be positive")
	check(isFinite(pod.MAX_WAIT_SECONDS) and pod.MAX_WAIT_SECONDS >= 0, "POD.MAX_WAIT_SECONDS must be at least 0")
	check(isFinite(pod.MAX_RELANDS) and pod.MAX_RELANDS >= 0 and pod.MAX_RELANDS % 1 == 0, "POD.MAX_RELANDS")
	local stand = config.STUDIO.STAND_OFFSET
	check(
		Vector3.new(stand.X, 0, stand.Z).Magnitude < hold.RING_RADIUS_STUDS,
		"STUDIO.STAND_OFFSET must be inside the ring"
	)
	check(
		isFinite(config.PLACEHOLDER.SHADOW_MINIMUM_STUDS) and config.PLACEHOLDER.SHADOW_MINIMUM_STUDS >= 0,
		"PLACEHOLDER.SHADOW_MINIMUM_STUDS must be at least 0"
	)
	local text = config.TEXT
	for key, value in
		{
			SWITCHED_ON = text.SWITCHED_ON,
			SIGNAL_SENT = text.SIGNAL_SENT,
			NO_SITE = text.NO_SITE,
			LOST = text.LOST,
			POD_LANDED = text.POD_LANDED,
		}
	do
		check(type(value) == "string" and value ~= "", `TEXT.{key} is missing`)
	end
	for _, problem in SignalBeaconRules.CheckPlaceholder(config.PLACEHOLDER, config.MODEL) do
		table.insert(errors, `PLACEHOLDER: {problem}`)
	end
	return errors
end

return table.freeze(SignalBeaconRules)
