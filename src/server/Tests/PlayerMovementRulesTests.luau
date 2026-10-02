--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PlayerMovementRules = require(ReplicatedStorage.Shared.Modules.PlayerMovementRules)

export type TestReport = {
	casesTested: number,
}

local PlayerMovementRulesTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[PlayerMovementRulesTests] {message}`, 3)
	end
end

local function expectNear(actual: number, expected: number, message: string)
	if math.abs(actual - expected) > 0.000001 then
		error(`[PlayerMovementRulesTests] {message}: expected {expected}, got {actual}`, 3)
	end
end

function PlayerMovementRulesTests.Run(): TestReport
	local animationConfig = GameConfig.PLAYER_ANIMATIONS
	local lowGravityConfig = GameConfig.LOW_GRAVITY
	local casesTested = 0

	expectNear(PlayerMovementRules.GetHorizontalSpeed(Vector3.new(3, 80, 4)), 5, "horizontal speed ignores Y")
	casesTested += 1

	for _, state in
		{
			Enum.HumanoidStateType.Running,
			Enum.HumanoidStateType.RunningNoPhysics,
			Enum.HumanoidStateType.Landed,
		}
	do
		expect(
			PlayerMovementRules.IsGroundedStationary(
				state,
				100,
				animationConfig.IDLE_MOVEMENT_THRESHOLD,
				animationConfig.IDLE_HORIZONTAL_SPEED_THRESHOLD,
				false,
				animationConfig.IDLE_MOVEMENT_THRESHOLD,
				animationConfig.IDLE_HORIZONTAL_SPEED_THRESHOLD
			),
			`{state.Name} should allow idle recovery at the configured thresholds`
		)
		casesTested += 1
	end

	local rejectionCases = {
		{
			state = Enum.HumanoidStateType.Freefall,
			health = 100,
			move = 0,
			speed = 0,
			crouching = false,
			label = "airborne",
		},
		{
			state = Enum.HumanoidStateType.Running,
			health = 0,
			move = 0,
			speed = 0,
			crouching = false,
			label = "dead",
		},
		{
			state = Enum.HumanoidStateType.Running,
			health = 100,
			move = animationConfig.IDLE_MOVEMENT_THRESHOLD + 0.01,
			speed = 0,
			crouching = false,
			label = "input movement",
		},
		{
			state = Enum.HumanoidStateType.Running,
			health = 100,
			move = 0,
			speed = animationConfig.IDLE_HORIZONTAL_SPEED_THRESHOLD + 0.01,
			crouching = false,
			label = "physical slide",
		},
		{
			state = Enum.HumanoidStateType.Running,
			health = 100,
			move = 0,
			speed = 0,
			crouching = true,
			label = "crouching",
		},
	}
	for _, case in rejectionCases do
		expect(
			not PlayerMovementRules.IsGroundedStationary(
				case.state,
				case.health,
				case.move,
				case.speed,
				case.crouching,
				animationConfig.IDLE_MOVEMENT_THRESHOLD,
				animationConfig.IDLE_HORIZONTAL_SPEED_THRESHOLD
			),
			`{case.label} should not trigger idle recovery`
		)
		casesTested += 1
	end

	expect(
		not PlayerMovementRules.ShouldRecoverIdle(
			Enum.HumanoidStateType.Running,
			100,
			0,
			0,
			false,
			animationConfig.IDLE_RECOVERY_GRACE_SECONDS - 0.01,
			animationConfig.IDLE_MOVEMENT_THRESHOLD,
			animationConfig.IDLE_HORIZONTAL_SPEED_THRESHOLD,
			animationConfig.IDLE_RECOVERY_GRACE_SECONDS
		),
		"idle recovery ignored its grace period"
	)
	expect(
		PlayerMovementRules.ShouldRecoverIdle(
			Enum.HumanoidStateType.Running,
			100,
			0,
			0,
			false,
			animationConfig.IDLE_RECOVERY_GRACE_SECONDS,
			animationConfig.IDLE_MOVEMENT_THRESHOLD,
			animationConfig.IDLE_HORIZONTAL_SPEED_THRESHOLD,
			animationConfig.IDLE_RECOVERY_GRACE_SECONDS
		),
		"idle recovery did not begin at the configured grace boundary"
	)
	casesTested += 2

	expect(
		PlayerMovementRules.IsMovementAnimationId("rbxassetid://123893680459714", "123893680459714", nil, nil),
		"numeric and rbxasset animation IDs did not match"
	)
	expect(
		PlayerMovementRules.IsMovementAnimationId(
			"https://www.roblox.com/asset/?id=507767714",
			nil,
			"rbxassetid://507767714",
			nil
		),
		"legacy asset URL did not match its run animation"
	)
	expect(
		not PlayerMovementRules.IsMovementAnimationId(
			"rbxassetid://507766666",
			"rbxassetid://507777826",
			"rbxassetid://507767714",
			"rbxassetid://98875268491792"
		),
		"idle animation was classified as locomotion"
	)
	expect(
		PlayerMovementRules.IsAnimationIdOneOf(
			"rbxassetid://137027719381059",
			"137027719381059",
			"rbxassetid://102539063785572",
			nil
		),
		"configured idle animation was not recognized for restart cleanup"
	)
	casesTested += 4

	expect(PlayerMovementRules.ShouldRestartAnimate(true, true, false), "stale enabled Animate was not restarted")
	expect(
		not PlayerMovementRules.ShouldRestartAnimate(false, true, false),
		"Animate restarted without a stale movement track"
	)
	expect(
		not PlayerMovementRules.ShouldRestartAnimate(true, false, false),
		"an externally disabled Animate script was overridden"
	)
	expect(
		not PlayerMovementRules.ShouldRestartAnimate(true, true, true),
		"Animate restarted more than once in one stationary period"
	)
	casesTested += 4

	local jumpPower, jumpHeight = PlayerMovementRules.GetOutsideJumpValues(
		50,
		7.2,
		lowGravityConfig.OUTSIDE_SHIELD_JUMP_POWER_SCALE,
		lowGravityConfig.OUTSIDE_SHIELD_JUMP_HEIGHT_SCALE
	)
	expectNear(jumpPower, 36, "outside JumpPower scale")
	expectNear(jumpHeight, 3.744, "outside JumpHeight scale")
	expectNear(lowGravityConfig.OUTSIDE_SHIELD_JUMP_POWER_SCALE ^ 2, 0.5184, "JumpPower apex ratio")
	expect(
		math.abs(
			lowGravityConfig.OUTSIDE_SHIELD_JUMP_POWER_SCALE ^ 2 - lowGravityConfig.OUTSIDE_SHIELD_JUMP_HEIGHT_SCALE
		) < 0.01,
		"JumpPower and JumpHeight modes should receive nearly the same apex reduction"
	)
	casesTested += 4

	local report: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[PlayerMovementRulesTests] Passed {report.casesTested} movement cases`)
	return report
end

return table.freeze(PlayerMovementRulesTests)
