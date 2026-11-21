--!strict

local PlayerMovementRules = {}

local GROUNDED_LOCOMOTION_STATES: { [Enum.HumanoidStateType]: boolean } = {
	[Enum.HumanoidStateType.Running] = true,
	[Enum.HumanoidStateType.RunningNoPhysics] = true,
	[Enum.HumanoidStateType.Landed] = true,
}

local function isFiniteNumber(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function resolveAnimationAssetId(animationId: string?): string?
	if animationId == nil then
		return nil
	end

	local normalized = string.lower(string.match(animationId, "^%s*(.-)%s*$") or "")
	if normalized == "" then
		return nil
	end
	return string.match(normalized, "^rbxassetid://(%d+)$")
		or string.match(normalized, "^%d+$")
		or string.match(normalized, "[?&]id=(%d+)")
end

function PlayerMovementRules.GetHorizontalSpeed(velocity: Vector3): number
	return math.sqrt(velocity.X * velocity.X + velocity.Z * velocity.Z)
end

function PlayerMovementRules.IsGroundedStationary(
	humanoidState: Enum.HumanoidStateType,
	health: number,
	moveDirectionMagnitude: number,
	horizontalSpeed: number,
	isCrouching: boolean,
	movementThreshold: number,
	horizontalSpeedThreshold: number
): boolean
	return health > 0
		and isFiniteNumber(health)
		and not isCrouching
		and GROUNDED_LOCOMOTION_STATES[humanoidState] == true
		and isFiniteNumber(moveDirectionMagnitude)
		and moveDirectionMagnitude <= movementThreshold
		and isFiniteNumber(horizontalSpeed)
		and horizontalSpeed <= horizontalSpeedThreshold
end

function PlayerMovementRules.ShouldRecoverIdle(
	humanoidState: Enum.HumanoidStateType,
	health: number,
	moveDirectionMagnitude: number,
	horizontalSpeed: number,
	isCrouching: boolean,
	stationaryDurationSeconds: number,
	movementThreshold: number,
	horizontalSpeedThreshold: number,
	idleGraceSeconds: number
): boolean
	return stationaryDurationSeconds >= idleGraceSeconds
		and PlayerMovementRules.IsGroundedStationary(
			humanoidState,
			health,
			moveDirectionMagnitude,
			horizontalSpeed,
			isCrouching,
			movementThreshold,
			horizontalSpeedThreshold
		)
end

function PlayerMovementRules.IsAnimationIdOneOf(
	animationId: string,
	firstAnimationId: string?,
	secondAnimationId: string?,
	thirdAnimationId: string?
): boolean
	local assetId = resolveAnimationAssetId(animationId)
	if assetId == nil then
		return false
	end
	return assetId == resolveAnimationAssetId(firstAnimationId)
		or assetId == resolveAnimationAssetId(secondAnimationId)
		or assetId == resolveAnimationAssetId(thirdAnimationId)
end

function PlayerMovementRules.IsMovementAnimationId(
	animationId: string,
	walkAnimationId: string?,
	runAnimationId: string?,
	sprintAnimationId: string?
): boolean
	return PlayerMovementRules.IsAnimationIdOneOf(animationId, walkAnimationId, runAnimationId, sprintAnimationId)
end

function PlayerMovementRules.ShouldRestartAnimate(
	staleMovementTrackObserved: boolean,
	animateEnabled: boolean,
	secondsSinceLastRestart: number,
	retrySeconds: number
): boolean
	return staleMovementTrackObserved
		and animateEnabled
		and secondsSinceLastRestart == secondsSinceLastRestart
		and secondsSinceLastRestart >= retrySeconds
end

function PlayerMovementRules.GetOutsideJumpValues(
	baselineJumpPower: number,
	baselineJumpHeight: number,
	jumpPowerScale: number,
	jumpHeightScale: number
): (number, number)
	return math.max(0, baselineJumpPower * jumpPowerScale), math.max(0, baselineJumpHeight * jumpHeightScale)
end

return table.freeze(PlayerMovementRules)
