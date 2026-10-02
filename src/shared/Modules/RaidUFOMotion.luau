--!strict

export type Config = {
	ENTRY_SECONDS: number,
	EXIT_SECONDS: number,
	EXIT_RISE_SECONDS: number,
	EXIT_RISE_HEIGHT_STUDS: number,
	EXIT_RISE_EASING_POWER: number,
	EXIT_DRIFT_SECONDS: number,
	EXIT_DRIFT_DISTANCE_STUDS: number,
	EXIT_DRIFT_EASING_POWER: number,
	EXIT_BOOST_SECONDS: number,
	EXIT_BOOST_EASING_POWER: number,
	SIGMOID_SHARPNESS: number,
	ENTRY_BANK_DEGREES: number,
	EXIT_BANK_DEGREES: number,
	HOVER_BOB_AMPLITUDE_STUDS: number,
	HOVER_BOB_CYCLES_PER_SECOND: number,
	HOVER_YAW_DEGREES: number,
	HOVER_YAW_CYCLES_PER_SECOND: number,
	BEAM_DEPLOY_SECONDS: number,
	BEAM_RETRACT_SECONDS: number,
}

local HALF = 0.5
local TWO_PI = 2 * math.pi
local MIN_SIGMOID_SHARPNESS = 1e-5
local MIN_FACING_DISTANCE_SQUARED = 1e-8
local WORLD_UP = Vector3.new(0, 1, 0)

local RaidUFOMotion = {}

function RaidUFOMotion.NormalizedSigmoid(alpha: number, sharpness: number): number
	local clampedAlpha = math.clamp(alpha, 0, 1)
	if clampedAlpha == 0 or clampedAlpha == 1 then
		return clampedAlpha
	end

	local resolvedSharpness = math.abs(sharpness)
	if resolvedSharpness < MIN_SIGMOID_SHARPNESS then
		return clampedAlpha
	end

	local lower = 1 / (1 + math.exp(resolvedSharpness * HALF))
	local upper = 1 / (1 + math.exp(-resolvedSharpness * HALF))
	local raw = 1 / (1 + math.exp(-resolvedSharpness * (clampedAlpha - HALF)))
	return math.clamp((raw - lower) / (upper - lower), 0, 1)
end

function RaidUFOMotion.QuadraticBezier(start: Vector3, control: Vector3, finish: Vector3, alpha: number): Vector3
	local clampedAlpha = math.clamp(alpha, 0, 1)
	local inverse = 1 - clampedAlpha
	return start * (inverse * inverse) + control * (2 * inverse * clampedAlpha) + finish * (clampedAlpha * clampedAlpha)
end

local function getFacingFrame(position: Vector3, facingPosition: Vector3): CFrame
	local levelTarget = Vector3.new(facingPosition.X, position.Y, facingPosition.Z)
	local levelDirection = levelTarget - position
	return if levelDirection:Dot(levelDirection) > MIN_FACING_DISTANCE_SQUARED
		then CFrame.lookAt(position, levelTarget, WORLD_UP)
		else CFrame.new(position)
end

local function composePose(
	position: Vector3,
	facingPosition: Vector3,
	yawRadians: number,
	bankRadians: number,
	authoredRotation: CFrame
): CFrame
	local facingFrame = getFacingFrame(position, facingPosition)
	return facingFrame * CFrame.Angles(0, yawRadians, bankRadians) * authoredRotation
end

local function composeTurningPose(
	position: Vector3,
	facingPosition: Vector3,
	departureDirection: Vector3,
	turnAlpha: number,
	yawRadians: number,
	bankRadians: number,
	authoredRotation: CFrame
): CFrame
	local inboundFrame = getFacingFrame(position, facingPosition)
	local departureFrame = CFrame.lookAt(position, position + departureDirection, WORLD_UP)
	local facingFrame = inboundFrame:Lerp(departureFrame, math.clamp(turnAlpha, 0, 1))
	return facingFrame * CFrame.Angles(0, yawRadians, bankRadians) * authoredRotation
end

local function easeOutPower(alpha: number, power: number): number
	local bounded = math.clamp(alpha, 0, 1)
	return 1 - (1 - bounded) ^ math.max(power, MIN_SIGMOID_SHARPNESS)
end

local function easeInOutPower(alpha: number, power: number): number
	local bounded = math.clamp(alpha, 0, 1)
	local resolvedPower = math.max(power, MIN_SIGMOID_SHARPNESS)
	if bounded < HALF then
		return HALF * (bounded * 2) ^ resolvedPower
	end
	return 1 - HALF * ((1 - bounded) * 2) ^ resolvedPower
end

local function getHorizontalDepartureDirection(exitStart: Vector3, exitControl: Vector3, exitEnd: Vector3): Vector3
	local controlOffset = exitControl - exitStart
	local horizontal = Vector3.new(controlOffset.X, 0, controlOffset.Z)
	if horizontal:Dot(horizontal) <= MIN_FACING_DISTANCE_SQUARED then
		local endOffset = exitEnd - exitStart
		horizontal = Vector3.new(endOffset.X, 0, endOffset.Z)
	end
	return if horizontal:Dot(horizontal) > MIN_FACING_DISTANCE_SQUARED then horizontal.Unit else Vector3.zAxis
end

function RaidUFOMotion.EvaluatePose(
	now: number,
	entryAt: number,
	leaveAt: number,
	entryStart: Vector3,
	entryControl: Vector3,
	hoverPosition: Vector3,
	facingPosition: Vector3,
	exitControl: Vector3,
	exitEnd: Vector3,
	authoredRotation: CFrame,
	hoverPhase: number,
	config: Config
): CFrame
	local entrySeconds = math.max(0, config.ENTRY_SECONDS)
	local entryEndAt = entryAt + entrySeconds
	if now <= entryAt then
		return composePose(entryStart, facingPosition, 0, 0, authoredRotation)
	end

	if entrySeconds > 0 and now <= entryEndAt then
		local alpha = (now - entryAt) / entrySeconds
		local easedAlpha = RaidUFOMotion.NormalizedSigmoid(alpha, config.SIGMOID_SHARPNESS)
		local position = RaidUFOMotion.QuadraticBezier(entryStart, entryControl, hoverPosition, easedAlpha)
		local bankRadians = math.rad(config.ENTRY_BANK_DEGREES) * math.sin(math.pi * easedAlpha)
		return composePose(position, facingPosition, 0, bankRadians, authoredRotation)
	end

	if now < leaveAt then
		local hoverElapsed = math.max(0, now - entryEndAt)
		local bobRadians = hoverPhase + hoverElapsed * config.HOVER_BOB_CYCLES_PER_SECOND * TWO_PI
		local yawRadians = hoverPhase + hoverElapsed * config.HOVER_YAW_CYCLES_PER_SECOND * TWO_PI
		local bobOffset = math.sin(bobRadians) * config.HOVER_BOB_AMPLITUDE_STUDS
		local yawOffset = math.sin(yawRadians) * math.rad(config.HOVER_YAW_DEGREES)
		local position = hoverPosition + WORLD_UP * bobOffset
		return composePose(position, facingPosition, yawOffset, 0, authoredRotation)
	end

	local exitSeconds = math.max(0, config.EXIT_SECONDS)
	local departureDirection = getHorizontalDepartureDirection(hoverPosition, exitControl, exitEnd)
	if exitSeconds == 0 or now >= leaveAt + exitSeconds then
		return composePose(exitEnd, exitEnd + departureDirection, 0, 0, authoredRotation)
	end

	local hoverElapsedAtLeave = math.max(0, leaveAt - entryEndAt)
	local leaveBobRadians = hoverPhase + hoverElapsedAtLeave * config.HOVER_BOB_CYCLES_PER_SECOND * TWO_PI
	local leaveYawRadians = hoverPhase + hoverElapsedAtLeave * config.HOVER_YAW_CYCLES_PER_SECOND * TWO_PI
	local exitStart = hoverPosition + WORLD_UP * (math.sin(leaveBobRadians) * config.HOVER_BOB_AMPLITUDE_STUDS)
	local exitStartYaw = math.sin(leaveYawRadians) * math.rad(config.HOVER_YAW_DEGREES)
	local riseSeconds = math.max(0, config.EXIT_RISE_SECONDS)
	local driftSeconds = math.max(0, config.EXIT_DRIFT_SECONDS)
	local boostSeconds = math.max(0, config.EXIT_BOOST_SECONDS)
	local exitElapsed = math.max(0, now - leaveAt)
	local riseEnd = exitStart + WORLD_UP * math.max(0, config.EXIT_RISE_HEIGHT_STUDS)
	local driftEnd = riseEnd + departureDirection * math.max(0, config.EXIT_DRIFT_DISTANCE_STUDS)

	if riseSeconds > 0 and exitElapsed <= riseSeconds then
		local alpha = easeOutPower(exitElapsed / riseSeconds, config.EXIT_RISE_EASING_POWER)
		return composeTurningPose(
			exitStart:Lerp(riseEnd, alpha),
			facingPosition,
			departureDirection,
			alpha,
			exitStartYaw * (1 - alpha),
			0,
			authoredRotation
		)
	end

	local driftElapsed = exitElapsed - riseSeconds
	if driftSeconds > 0 and driftElapsed <= driftSeconds then
		local alpha = easeInOutPower(driftElapsed / driftSeconds, config.EXIT_DRIFT_EASING_POWER)
		local position = riseEnd:Lerp(driftEnd, alpha)
		return composePose(position, position + departureDirection, 0, 0, authoredRotation)
	end

	if boostSeconds == 0 then
		return composePose(exitEnd, exitEnd + departureDirection, 0, 0, authoredRotation)
	end
	local boostElapsed = math.max(0, driftElapsed - driftSeconds)
	local easedAlpha = easeOutPower(boostElapsed / boostSeconds, config.EXIT_BOOST_EASING_POWER)
	local position = RaidUFOMotion.QuadraticBezier(driftEnd, exitControl, exitEnd, easedAlpha)
	local bankRadians = math.rad(config.EXIT_BANK_DEGREES) * math.sin(math.pi * easedAlpha)
	return composePose(position, position + departureDirection, 0, bankRadians, authoredRotation)
end

function RaidUFOMotion.EvaluateBeamAlpha(now: number, entryAt: number, leaveAt: number, config: Config): number
	local deployAt = entryAt + math.max(0, config.ENTRY_SECONDS)
	if now < deployAt then
		return 0
	end

	local deploySeconds = math.max(0, config.BEAM_DEPLOY_SECONDS)
	local deployedAlpha = if deploySeconds == 0 then 1 else math.clamp((now - deployAt) / deploySeconds, 0, 1)
	if now < leaveAt then
		return deployedAlpha
	end

	local retractSeconds = math.max(0, config.BEAM_RETRACT_SECONDS)
	local retractAlpha = if retractSeconds == 0 then 0 else 1 - math.clamp((now - leaveAt) / retractSeconds, 0, 1)
	return math.min(deployedAlpha, retractAlpha)
end

return table.freeze(RaidUFOMotion)
