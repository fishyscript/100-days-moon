--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CONFIG = GameConfig.RUN_INTRO
local CREW = CONFIG.CREW
local LANDING = CONFIG.LANDING
local RAMP = CONFIG.SHUTTLE.RAMP
local PATH: { Vector3 } = CONFIG.CREW.PATH
local PATH_LENGTH = 0
for index = 2, #PATH do
	PATH_LENGTH += (PATH[index] - PATH[index - 1]).Magnitude
end

export type Shot = {
	id: string,
	startsAt: number,
	endsAt: number,
	fieldOfView: number,
	moveStartsAt: number?,
	followsWalk: boolean?,
	showsCamp: boolean?,
	fromPosition: Vector3,
	fromTarget: Vector3,
	toPosition: Vector3,
	toTarget: Vector3,
}
export type ShuttleKey = {
	at: number,
	position: Vector3,
	yaw: number,
	pitch: number,
	roll: number,
	hold: boolean?,
}
export type Site = {
	position: Vector3,
	outward: Vector3,
	distance: number,
	bearingRadians: number,
}

local Rules = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function smooth(alpha: number): number
	return alpha * alpha * (3 - 2 * alpha)
end

function Rules.GetShotAlpha(shot: Shot, elapsed: number, reducedMotion: boolean): number
	if reducedMotion then
		return 0.5
	end
	local movesFrom = shot.moveStartsAt or shot.startsAt
	return smooth(math.clamp((elapsed - movesFrom) / (shot.endsAt - movesFrom), 0, 1))
end

-- How long a shot that follows the crew has been following them.
function Rules.GetFollowSeconds(shot: Shot, elapsed: number, reducedMotion: boolean): number
	if not shot.followsWalk then
		return 0
	end
	local seconds = shot.endsAt - shot.startsAt
	return if reducedMotion then seconds * 0.5 else math.clamp(elapsed - shot.startsAt, 0, seconds)
end

function Rules.GetCameraFrame(shot: Shot, alpha: number, landing: CFrame, followSeconds: number?): CFrame
	local follow = Vector3.new(0, 0, (followSeconds or 0) * CREW.WALK_OUT_STUDS_PER_SECOND)
	local position = shot.fromPosition + (shot.toPosition - shot.fromPosition) * alpha + follow
	local target = shot.fromTarget + (shot.toTarget - shot.fromTarget) * alpha + follow
	return CFrame.lookAt(landing * position, landing * target, Vector3.yAxis)
end

-- Widens narrow screens so the width a shot was framed for stays in view.
function Rules.GetFieldOfView(fieldOfView: number, aspect: number, referenceAspect: number, maximum: number): number
	if not isFinite(aspect) or aspect <= 0 or aspect >= referenceAspect then
		return fieldOfView
	end
	local halfTangent = math.tan(math.rad(fieldOfView) * 0.5) * referenceAspect / aspect
	return math.min(math.deg(math.atan(halfTangent)) * 2, maximum)
end

local function keyTangent(keys: { ShuttleKey }, index: number, read: (ShuttleKey) -> any): any
	local key = keys[index]
	local before, after = keys[index - 1], keys[index + 1]
	if key.hold or before == nil or after == nil then
		return read(key) * 0
	end
	return (read(after) - read(before)) / (after.at - before.at)
end

-- Cubic Hermite, so the ship keeps its speed through a key instead of stopping at each one.
local function hermite(from: any, to: any, fromTangent: any, toTangent: any, seconds: number, u: number): any
	local u2, u3 = u * u, u * u * u
	return from * (2 * u3 - 3 * u2 + 1)
		+ fromTangent * ((u3 - 2 * u2 + u) * seconds)
		+ to * (3 * u2 - 2 * u3)
		+ toTangent * ((u3 - u2) * seconds)
end

local function readPosition(key: ShuttleKey): Vector3
	return key.position
end
local function readYaw(key: ShuttleKey): number
	return key.yaw
end
local function readPitch(key: ShuttleKey): number
	return key.pitch
end
local function readRoll(key: ShuttleKey): number
	return key.roll
end

local function sample(keys: { ShuttleKey }, index: number, read: (ShuttleKey) -> any, u: number): any
	local from, to = keys[index], keys[index + 1]
	return hermite(
		read(from),
		read(to),
		keyTangent(keys, index, read),
		keyTangent(keys, index + 1, read),
		to.at - from.at,
		u
	)
end

local function keyFrame(position: Vector3, yaw: number, pitch: number, roll: number): CFrame
	return CFrame.new(position)
		* CFrame.Angles(0, math.rad(yaw), 0)
		* CFrame.Angles(math.rad(pitch), 0, 0)
		* CFrame.Angles(0, 0, math.rad(roll))
end

-- The flat direction the shuttle falls in the landing frame: its nose direction, turned
-- toward the wreck but kept in frame.
function Rules.GetFallDirection(landing: CFrame, wreckYaw: number?, maxTurnDegrees: number): Vector3
	if wreckYaw == nil or not isFinite(wreckYaw) then
		return Vector3.new(0, 0, -1)
	end
	local toward = landing:Inverse():VectorToWorldSpace(Vector3.new(math.sin(wreckYaw), 0, math.cos(wreckYaw)))
	local limit = math.rad(maxTurnDegrees)
	local angle = math.clamp(math.atan2(toward.X, -toward.Z), -limit, limit)
	return Vector3.new(math.sin(angle), 0, -math.cos(angle))
end

function Rules.GetShuttleFrame(elapsed: number, fallDirection: Vector3): CFrame
	local keys: { ShuttleKey } = CONFIG.SHUTTLE.KEYS
	local fall = CONFIG.SHUTTLE.FALL
	local last = keys[#keys]
	if elapsed >= fall.STARTS_AT then
		local alpha = math.clamp((elapsed - fall.STARTS_AT) / (fall.ENDS_AT - fall.STARTS_AT), 0, 1)
		local position = last.position + fallDirection * (fall.DISTANCE_STUDS * alpha)
		local height = last.position.Y + (fall.END_HEIGHT_STUDS - last.position.Y) * math.pow(alpha, fall.DROP_EXPONENT)
		local pitch = last.pitch + (fall.END_PITCH_DEGREES - last.pitch) * alpha
		local roll = (elapsed - fall.STARTS_AT) * fall.ROLL_DEGREES_PER_SECOND
		return keyFrame(Vector3.new(position.X, height, position.Z), last.yaw, pitch, roll)
	end
	if elapsed <= keys[1].at then
		local first = keys[1]
		return keyFrame(first.position, first.yaw, first.pitch, first.roll)
	end
	for index = 1, #keys - 1 do
		local from, to = keys[index], keys[index + 1]
		if elapsed < to.at then
			local u = (elapsed - from.at) / (to.at - from.at)
			return keyFrame(
				sample(keys, index, readPosition, u),
				sample(keys, index, readYaw, u),
				sample(keys, index, readPitch, u),
				sample(keys, index, readRoll, u)
			)
		end
	end
	return keyFrame(last.position, last.yaw, last.pitch, last.roll)
end

-- Scales a point toward the camera, which keeps it on the same line of sight.
function Rules.GetSkyStagePoint(cameraPosition: Vector3, point: Vector3, scale: number): Vector3
	return cameraPosition + (point - cameraPosition) * scale
end

function Rules.GetRampRadians(elapsed: number): number
	local opening = smooth(math.clamp((elapsed - RAMP.OPENS_AT) / RAMP.OPEN_SECONDS, 0, 1))
	local closing = smooth(math.clamp((elapsed - RAMP.CLOSES_AT) / RAMP.CLOSE_SECONDS, 0, 1))
	local open = opening * (1 - closing)
	return math.rad(RAMP.CLOSED_DEGREES + (RAMP.OPEN_DEGREES - RAMP.CLOSED_DEGREES) * open)
end

local function getPathPoint(walked: number): Vector3
	local remaining = walked
	for index = 2, #PATH do
		local from: Vector3 = PATH[index - 1]
		local leg: Vector3 = PATH[index] - from
		local length = leg.Magnitude
		if remaining < length then
			return from + leg * (remaining / length)
		end
		remaining -= length
	end
	return PATH[#PATH]
end

function Rules.GetCrewStartsAt(index: number): number
	return CREW.FIRST_STEP_AT + (index - 1) * CREW.STAGGER_SECONDS
end

function Rules.GetWalkOutStuds(): number
	return (CREW.WALK_OUT_ENDS_AT - CREW.WALK_OUT_AT) * CREW.WALK_OUT_STUDS_PER_SECOND
end

function Rules.GetWalkOutAlpha(elapsed: number): number
	return math.clamp((elapsed - CREW.WALK_OUT_AT) / (CREW.WALK_OUT_ENDS_AT - CREW.WALK_OUT_AT), 0, 1)
end

-- A crew member's frame in the landing frame, how far along their walk they are (0 to 1),
-- and whether they have left the ship yet.
function Rules.GetCrewFrame(index: number, elapsed: number): (CFrame, number, boolean)
	local foot: Vector3 = PATH[#PATH]
	local stand: Vector3 = CREW.STAND_POINTS[index]
	if elapsed >= CREW.WALK_OUT_AT then
		-- The cut into the last shot hides the turn back toward camp.
		local walkedOut = Vector3.new(0, 0, Rules.GetWalkOutAlpha(elapsed) * Rules.GetWalkOutStuds())
		return CFrame.new(stand + walkedOut) * CFrame.Angles(0, math.pi, 0), 1, true
	end
	local groundLength = (stand - foot).Magnitude
	local total = PATH_LENGTH + groundLength
	local startsAt = Rules.GetCrewStartsAt(index)
	local walked = math.clamp((elapsed - startsAt) * CREW.WALK_STUDS_PER_SECOND, 0, total)
	local position = if walked < PATH_LENGTH
		then getPathPoint(walked)
		else foot + (stand - foot) * ((walked - PATH_LENGTH) / groundLength)
	local arrivedAt = startsAt + total / CREW.WALK_STUDS_PER_SECOND
	local turn = smooth(math.clamp((elapsed - math.max(CREW.TURN_AT, arrivedAt)) / CREW.TURN_SECONDS, 0, 1))
	-- Facing +Z walks toward camp; a half turn faces the ship.
	local yaw = math.pi * (1 - turn)
	return CFrame.new(position) * CFrame.Angles(0, yaw, 0), walked / total, elapsed >= startsAt
end

function Rules.GetLandingFrame(position: Vector3, outward: Vector3): CFrame
	return CFrame.lookAt(position, position + outward, Vector3.yAxis)
end

function Rules.GetCandidateSites(center: Vector3, distances: { number }, bearingCount: number): { Site }
	local sites: { Site } = {}
	for _, distance in distances do
		for index = 0, bearingCount - 1 do
			local bearing = index / bearingCount * math.pi * 2
			local outward = Vector3.new(math.sin(bearing), 0, math.cos(bearing))
			table.insert(sites, {
				position = center + outward * distance,
				outward = outward,
				distance = distance,
				bearingRadians = bearing,
			})
		end
	end
	return sites
end

-- Flat yaw from one point to another, matching GetFallDirection's convention.
function Rules.GetYawToward(from: Vector3, to: Vector3): number
	return math.atan2(to.X - from.X, to.Z - from.Z)
end

function Rules.GetBearingOffsetDegrees(bearingRadians: number, yaw: number): number
	local difference = (yaw - bearingRadians + math.pi) % (math.pi * 2) - math.pi
	return math.abs(math.deg(difference))
end

-- Lower is better. `wreckOffsetDegrees` is nil when the map has no wreck to point at.
function Rules.ScoreSite(heights: { number }, blockedCameras: number, wreckOffsetDegrees: number?): number
	local lowest, highest = math.huge, -math.huge
	for _, height in heights do
		lowest = math.min(lowest, height)
		highest = math.max(highest, height)
	end
	local overshoot = math.max(0, (wreckOffsetDegrees or 0) - LANDING.WRECK_PREFERENCE_DEGREES)
		/ LANDING.WRECK_PREFERENCE_DEGREES
	return (highest - lowest) * LANDING.SCORE.HEIGHT_SPREAD
		+ blockedCameras * LANDING.SCORE.BLOCKED_CAMERA
		+ overshoot * LANDING.SCORE.WRECK_OVERSHOOT
end

return table.freeze(Rules)
