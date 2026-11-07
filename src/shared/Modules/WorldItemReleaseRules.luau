--!strict

export type Config = {
	minSampleSeconds: number,
	maxSampleSeconds: number,
	response: number,
	maxSpeed: number,
	minReleaseSpeed: number,
}

export type State = {
	position: Vector3,
	timestamp: number,
	velocity: Vector3,
}

export type SampleDisposition = "Accepted" | "Accumulating" | "Rebased" | "Rejected"

export type HandoffConfig = {
	minSeconds: number,
	catchUpStuds: number,
	settleSeconds: number,
	stillSeconds: number,
	stillAnyHeightSeconds: number,
}

export type GraceConfig = {
	minSeconds: number,
	maxSeconds: number,
	restSpeed: number,
}

local WorldItemReleaseRules = {}

local ZERO = Vector3.zero

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector3(value: Vector3): boolean
	return isFiniteNumber(value.X) and isFiniteNumber(value.Y) and isFiniteNumber(value.Z)
end

local function isValidState(state: State): boolean
	return isFiniteVector3(state.position) and isFiniteNumber(state.timestamp) and isFiniteVector3(state.velocity)
end

local function clampMagnitude(value: Vector3, maximum: number): Vector3
	local magnitude = value.Magnitude
	if magnitude <= maximum or magnitude == 0 then
		return value
	end

	return value * (maximum / magnitude)
end

local function newState(position: Vector3, timestamp: number, velocity: Vector3): State
	return table.freeze({
		position = position,
		timestamp = timestamp,
		velocity = velocity,
	}) :: State
end

function WorldItemReleaseRules.IsConfigValid(config: Config): boolean
	return isFiniteNumber(config.minSampleSeconds)
		and config.minSampleSeconds > 0
		and isFiniteNumber(config.maxSampleSeconds)
		and config.maxSampleSeconds >= config.minSampleSeconds
		and isFiniteNumber(config.response)
		and config.response > 0
		and isFiniteNumber(config.maxSpeed)
		and config.maxSpeed > 0
		and isFiniteNumber(config.minReleaseSpeed)
		and config.minReleaseSpeed >= 0
		and config.minReleaseSpeed <= config.maxSpeed
end

function WorldItemReleaseRules.Begin(position: Vector3, timestamp: number): State?
	if not isFiniteVector3(position) or not isFiniteNumber(timestamp) then
		return nil
	end

	return newState(position, timestamp, ZERO)
end

function WorldItemReleaseRules.Update(
	state: State,
	position: Vector3,
	timestamp: number,
	config: Config
): (State, SampleDisposition)
	if
		not WorldItemReleaseRules.IsConfigValid(config)
		or not isValidState(state)
		or not isFiniteVector3(position)
		or not isFiniteNumber(timestamp)
	then
		return state, "Rejected"
	end

	local deltaSeconds = timestamp - state.timestamp
	if not isFiniteNumber(deltaSeconds) or deltaSeconds <= 0 then
		return state, "Rejected"
	end

	-- Do not advance the anchor for undersized intervals. The next accepted
	-- sample therefore measures the accumulated movement over a stable window.
	if deltaSeconds < config.minSampleSeconds then
		return state, "Accumulating"
	end

	-- A stale drag sample is not safe evidence for a throw. Rebase at the
	-- authoritative position and require fresh movement before releasing again.
	if deltaSeconds > config.maxSampleSeconds then
		return newState(position, timestamp, ZERO), "Rebased"
	end

	local rawVelocity = clampMagnitude((position - state.position) / deltaSeconds, config.maxSpeed)
	local responseAlpha = 1 - math.exp(-config.response * deltaSeconds)
	local filteredVelocity = state.velocity:Lerp(rawVelocity, responseAlpha)
	filteredVelocity = clampMagnitude(filteredVelocity, config.maxSpeed)

	return newState(position, timestamp, filteredVelocity), "Accepted"
end

function WorldItemReleaseRules.ResolveVelocity(state: State?, config: Config): Vector3
	if state == nil or not WorldItemReleaseRules.IsConfigValid(config) or not isValidState(state) then
		return ZERO
	end

	local resolved = clampMagnitude(state.velocity, config.maxSpeed)
	if resolved.Magnitude < config.minReleaseSpeed then
		return ZERO
	end

	return resolved
end

function WorldItemReleaseRules.IsHandoffConfigValid(config: HandoffConfig): boolean
	return isFiniteNumber(config.minSeconds)
		and config.minSeconds >= 0
		and isFiniteNumber(config.catchUpStuds)
		and config.catchUpStuds >= 0
		and isFiniteNumber(config.settleSeconds)
		and config.settleSeconds >= 0
		and isFiniteNumber(config.stillSeconds)
		and config.stillSeconds >= config.minSeconds
		and isFiniteNumber(config.stillAnyHeightSeconds)
		and config.stillAnyHeightSeconds >= config.stillSeconds
end

-- Whether the releasing client can blend its stand-in (the predicted fall) into the real
-- item. Roblox shows the server's copy a few tenths of a second late, so the server's reply
-- alone comes too early: the copy may not be falling here yet.
-- - pinned: the server holds the item anchored (a refused release, a machine claimed it).
-- - heightAbove: from the prediction up to the real item, in studs.
-- - sinceSlow: seconds the real item has stayed under rest speed; nil until it has been
--   seen moving, so a copy still waiting to fall never counts as settled. One never seen
--   moving hands off after stillSeconds only if it already sits at the landing height
--   (set down at rest); stillSeconds outlasts the replay delay for anything about to fall.
--   After stillAnyHeightSeconds it hands off at any height (set down on a ledge the
--   prediction's single ray missed).
-- The prediction must have landed first: mid-air, the copy is always behind it in time.
function WorldItemReleaseRules.CanHandOff(
	sinceAcknowledged: number?,
	predictionLanded: boolean,
	pinned: boolean,
	heightAbove: number,
	sinceSlow: number?,
	config: HandoffConfig
): boolean
	if
		not WorldItemReleaseRules.IsHandoffConfigValid(config)
		or sinceAcknowledged == nil
		or not isFiniteNumber(sinceAcknowledged)
		or sinceAcknowledged < config.minSeconds
		or not isFiniteNumber(heightAbove)
	then
		return false
	end
	if pinned then
		return true
	end
	if not predictionLanded then
		return false
	end
	if sinceSlow == nil then
		return sinceAcknowledged >= config.stillAnyHeightSeconds
			or (sinceAcknowledged >= config.stillSeconds and math.abs(heightAbove) <= config.catchUpStuds)
	end
	if not isFiniteNumber(sinceSlow) then
		return false
	end
	-- Down at the landing (the blend follows it through any bounce), or at rest elsewhere.
	return heightAbove <= config.catchUpStuds or sinceSlow >= config.settleSeconds
end

-- Eased 0..1 progress of the blend from the prediction into the server's copy.
function WorldItemReleaseRules.ResolveBlendAlpha(elapsedSeconds: number, durationSeconds: number): number
	if not isFiniteNumber(elapsedSeconds) or not isFiniteNumber(durationSeconds) or durationSeconds <= 0 then
		return 1
	end
	local alpha = math.clamp(elapsedSeconds / durationSeconds, 0, 1)
	return alpha * alpha * (3 - 2 * alpha)
end

function WorldItemReleaseRules.IsGraceConfigValid(config: GraceConfig): boolean
	return isFiniteNumber(config.minSeconds)
		and config.minSeconds > 0
		and isFiniteNumber(config.maxSeconds)
		and config.maxSeconds >= config.minSeconds
		and isFiniteNumber(config.restSpeed)
		and config.restSpeed >= 0
end

-- A released item may collide with characters again only once it is clear of
-- every character and has either settled or exhausted the maximum grace.
function WorldItemReleaseRules.CanRestorePlayerCollision(
	elapsedSeconds: number,
	speed: number,
	overlapsCharacter: boolean,
	config: GraceConfig
): boolean
	if
		overlapsCharacter
		or not WorldItemReleaseRules.IsGraceConfigValid(config)
		or not isFiniteNumber(elapsedSeconds)
		or not isFiniteNumber(speed)
		or speed < 0
		or elapsedSeconds < config.minSeconds
	then
		return false
	end

	return speed <= config.restSpeed or elapsedSeconds >= config.maxSeconds
end

return table.freeze(WorldItemReleaseRules)
