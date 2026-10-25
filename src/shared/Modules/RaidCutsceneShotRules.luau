--!strict

local RaidLandingRules = require(script.Parent.RaidLandingRules)

export type Config = {
	CAMERA_BACK_STUDS: number,
	CAMERA_HEIGHT_STUDS: number,
	TARGET_HEIGHT_STUDS: number,
	SIDE_ANGLE_DEGREES: number,
}

local RaidCutsceneShotRules = {}

local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Flat direction from the drop toward the camera: the drop-to-shield axis turned
-- SIDE_ANGLE_DEGREES to one side (side 1 or -1), so near fronts do not put the camp
-- between the camera and the landing.
function RaidCutsceneShotRules.GetShotDirection(towardShield: Vector3, side: number, config: Config): Vector3
	assert(
		RaidLandingRules.IsValidFacing(towardShield),
		"[RaidCutsceneShotRules] Shield direction must be a flat unit vector"
	)
	assert(side == 1 or side == -1, "[RaidCutsceneShotRules] Side must be 1 or -1")
	assert(
		isFinite(config.SIDE_ANGLE_DEGREES) and config.SIDE_ANGLE_DEGREES >= 0 and config.SIDE_ANGLE_DEGREES < 180,
		"[RaidCutsceneShotRules] Side angle must be from 0 to below 180 degrees"
	)
	local angle = math.rad(config.SIDE_ANGLE_DEGREES) * side
	local cosine, sine = math.cos(angle), math.sin(angle)
	local turned =
		Vector3.new(towardShield.X * cosine + towardShield.Z * sine, 0, towardShield.Z * cosine - towardShield.X * sine)
	return turned.Unit
end

-- `direction` points from the drop toward the camera; `raise` lifts the camera further
-- when the line of sight from the default height is blocked.
function RaidCutsceneShotRules.Build(
	drop: Vector3,
	direction: Vector3,
	groundHeight: number,
	config: Config,
	raise: number?
): (CFrame, Vector3)
	local facing = direction
	local extra = raise or 0
	assert(isFinite(extra) and extra >= 0, "[RaidCutsceneShotRules] Raise must be a finite non-negative number")
	assert(
		typeof(drop) == "Vector3" and isFinite(drop.X) and isFinite(drop.Y) and isFinite(drop.Z),
		"[RaidCutsceneShotRules] Drop must be finite"
	)
	assert(RaidLandingRules.IsValidFacing(facing), "[RaidCutsceneShotRules] Facing must be a flat unit vector")
	assert(isFinite(groundHeight), "[RaidCutsceneShotRules] Ground height must be finite")
	assert(
		isFinite(config.CAMERA_BACK_STUDS) and config.CAMERA_BACK_STUDS > 0,
		"[RaidCutsceneShotRules] Camera distance must be positive"
	)
	assert(
		isFinite(config.CAMERA_HEIGHT_STUDS) and config.CAMERA_HEIGHT_STUDS > 0,
		"[RaidCutsceneShotRules] Camera clearance must be positive"
	)
	assert(
		isFinite(config.TARGET_HEIGHT_STUDS) and config.TARGET_HEIGHT_STUDS >= 0,
		"[RaidCutsceneShotRules] Target height must be non-negative"
	)
	local candidate = drop + facing * config.CAMERA_BACK_STUDS
	local position =
		Vector3.new(candidate.X, math.max(drop.Y, groundHeight) + config.CAMERA_HEIGHT_STUDS + extra, candidate.Z)
	local target = drop + Vector3.yAxis * config.TARGET_HEIGHT_STUDS
	assert(
		isFinite(position.X) and isFinite(position.Y) and isFinite(position.Z) and isFinite(target.Y),
		"[RaidCutsceneShotRules] Pose overflowed"
	)
	return CFrame.lookAt(position, target, Vector3.yAxis), target
end

return table.freeze(RaidCutsceneShotRules)
