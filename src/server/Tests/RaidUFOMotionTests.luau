--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RaidUFOMotion = require(ReplicatedStorage.Shared.Modules.RaidUFOMotion)

export type TestReport = {
	casesTested: number,
}

local EPSILON = 1e-5

local RaidUFOMotionTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[RaidUFOMotionTests] {message}`, 3)
	end
end

local function expectNear(actual: number, expected: number, message: string)
	expect(math.abs(actual - expected) <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

local function expectVectorNear(actual: Vector3, expected: Vector3, message: string)
	expect((actual - expected).Magnitude <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

local function expectCFrameNear(actual: CFrame, expected: CFrame, message: string)
	expect(actual:FuzzyEq(expected, EPSILON), message)
end

local function expectedLevelPose(position: Vector3, facingPosition: Vector3, authoredRotation: CFrame): CFrame
	local levelTarget = Vector3.new(facingPosition.X, position.Y, facingPosition.Z)
	return CFrame.lookAt(position, levelTarget, Vector3.new(0, 1, 0)) * authoredRotation
end

local function expectedDeparturePose(position: Vector3, departureDirection: Vector3, authoredRotation: CFrame): CFrame
	return CFrame.lookAt(position, position + departureDirection, Vector3.new(0, 1, 0)) * authoredRotation
end

function RaidUFOMotionTests.Run(): TestReport
	local casesTested = 0
	local sharpness = 8
	expectNear(RaidUFOMotion.NormalizedSigmoid(0, sharpness), 0, "sigmoid start changed")
	expectNear(RaidUFOMotion.NormalizedSigmoid(1, sharpness), 1, "sigmoid finish changed")
	expectNear(RaidUFOMotion.NormalizedSigmoid(0.5, sharpness), 0.5, "sigmoid midpoint changed")
	casesTested += 3

	local previous = RaidUFOMotion.NormalizedSigmoid(0, sharpness)
	for index = 1, 10 do
		local current = RaidUFOMotion.NormalizedSigmoid(index / 10, sharpness)
		expect(current > previous, `sigmoid stopped increasing at sample {index}`)
		previous = current
		casesTested += 1
	end

	local bezierStart = Vector3.new(0, 0, 0)
	local bezierControl = Vector3.new(2, 4, 0)
	local bezierFinish = Vector3.new(4, 0, 0)
	expectVectorNear(
		RaidUFOMotion.QuadraticBezier(bezierStart, bezierControl, bezierFinish, 0),
		bezierStart,
		"Bezier start changed"
	)
	expectVectorNear(
		RaidUFOMotion.QuadraticBezier(bezierStart, bezierControl, bezierFinish, 0.5),
		Vector3.new(2, 2, 0),
		"Bezier midpoint changed"
	)
	expectVectorNear(
		RaidUFOMotion.QuadraticBezier(bezierStart, bezierControl, bezierFinish, 1),
		bezierFinish,
		"Bezier finish changed"
	)
	casesTested += 3

	local config: RaidUFOMotion.Config = {
		ENTRY_SECONDS = 4,
		EXIT_SECONDS = 2,
		EXIT_RISE_SECONDS = 0.5,
		EXIT_RISE_HEIGHT_STUDS = 3,
		EXIT_RISE_EASING_POWER = 1,
		EXIT_DRIFT_SECONDS = 0.5,
		EXIT_DRIFT_DISTANCE_STUDS = 2,
		EXIT_DRIFT_EASING_POWER = 1,
		EXIT_BOOST_SECONDS = 1,
		EXIT_BOOST_EASING_POWER = 3,
		SIGMOID_SHARPNESS = sharpness,
		ENTRY_BANK_DEGREES = 0,
		EXIT_BANK_DEGREES = 0,
		HOVER_BOB_AMPLITUDE_STUDS = 0,
		HOVER_BOB_CYCLES_PER_SECOND = 0,
		HOVER_YAW_DEGREES = 0,
		HOVER_YAW_CYCLES_PER_SECOND = 0,
		BEAM_DEPLOY_SECONDS = 1,
		BEAM_RETRACT_SECONDS = 0.5,
	}
	local entryAt = 10
	local leaveAt = 20
	local entryStart = Vector3.new(-10, 18, 0)
	local entryControl = Vector3.new(-4, 24, 2)
	local hoverPosition = Vector3.new(0, 16, 0)
	local facingPosition = Vector3.new(0, 0, -20)
	local exitControl = Vector3.new(6, 22, -2)
	local exitEnd = Vector3.new(14, 28, 0)
	local authoredRotation = CFrame.Angles(math.rad(90), 0, 0)
	local function evaluate(now: number): CFrame
		return RaidUFOMotion.EvaluatePose(
			now,
			entryAt,
			leaveAt,
			entryStart,
			entryControl,
			hoverPosition,
			facingPosition,
			exitControl,
			exitEnd,
			authoredRotation,
			0,
			config
		)
	end

	expectCFrameNear(
		evaluate(entryAt),
		expectedLevelPose(entryStart, facingPosition, authoredRotation),
		"entry pose start changed"
	)
	expectCFrameNear(
		evaluate(entryAt + config.ENTRY_SECONDS),
		expectedLevelPose(hoverPosition, facingPosition, authoredRotation),
		"entry pose finish changed"
	)
	expectCFrameNear(
		evaluate(entryAt + config.ENTRY_SECONDS + 1),
		expectedLevelPose(hoverPosition, facingPosition, authoredRotation),
		"zero-bob hover pose changed"
	)
	expectCFrameNear(
		evaluate(leaveAt),
		expectedLevelPose(hoverPosition, facingPosition, authoredRotation),
		"exit pose start changed"
	)
	local riseEnd = hoverPosition + Vector3.new(0, config.EXIT_RISE_HEIGHT_STUDS, 0)
	local horizontalDeparture = Vector3.new(exitControl.X - hoverPosition.X, 0, exitControl.Z - hoverPosition.Z).Unit
	local driftEnd = riseEnd + horizontalDeparture * config.EXIT_DRIFT_DISTANCE_STUDS
	local riseMidpoint = hoverPosition + Vector3.new(0, config.EXIT_RISE_HEIGHT_STUDS * 0.5, 0)
	local inboundMidpointFrame = CFrame.lookAt(
		riseMidpoint,
		Vector3.new(facingPosition.X, riseMidpoint.Y, facingPosition.Z),
		Vector3.new(0, 1, 0)
	)
	local departureMidpointFrame = CFrame.lookAt(riseMidpoint, riseMidpoint + horizontalDeparture, Vector3.new(0, 1, 0))
	expectCFrameNear(
		evaluate(leaveAt + config.EXIT_RISE_SECONDS * 0.5),
		inboundMidpointFrame:Lerp(departureMidpointFrame, 0.5) * authoredRotation,
		"exit rise did not turn smoothly toward departure"
	)
	expectCFrameNear(
		evaluate(leaveAt + config.EXIT_RISE_SECONDS),
		expectedDeparturePose(riseEnd, horizontalDeparture, authoredRotation),
		"exit rise did not finish facing outward at its authored height"
	)
	expectCFrameNear(
		evaluate(leaveAt + config.EXIT_RISE_SECONDS + config.EXIT_DRIFT_SECONDS),
		expectedDeparturePose(driftEnd, horizontalDeparture, authoredRotation),
		"exit drift did not move forward to its authored distance"
	)
	local boostMidpoint = 1 - (1 - 0.5) ^ config.EXIT_BOOST_EASING_POWER
	local boostMidpointPosition = RaidUFOMotion.QuadraticBezier(driftEnd, exitControl, exitEnd, boostMidpoint)
	expectCFrameNear(
		evaluate(leaveAt + config.EXIT_RISE_SECONDS + config.EXIT_DRIFT_SECONDS + config.EXIT_BOOST_SECONDS * 0.5),
		expectedDeparturePose(boostMidpointPosition, horizontalDeparture, authoredRotation),
		"exit boost lost its immediate ease-out acceleration"
	)
	expectCFrameNear(
		evaluate(leaveAt + config.EXIT_SECONDS),
		expectedDeparturePose(exitEnd, horizontalDeparture, authoredRotation),
		"exit pose finish changed"
	)
	casesTested += 9

	local deployAt = entryAt + config.ENTRY_SECONDS
	expectNear(RaidUFOMotion.EvaluateBeamAlpha(deployAt - 0.01, entryAt, leaveAt, config), 0, "beam deployed early")
	expectNear(RaidUFOMotion.EvaluateBeamAlpha(deployAt, entryAt, leaveAt, config), 0, "beam deploy start changed")
	expectNear(
		RaidUFOMotion.EvaluateBeamAlpha(deployAt + 0.5, entryAt, leaveAt, config),
		0.5,
		"beam deploy midpoint changed"
	)
	expectNear(RaidUFOMotion.EvaluateBeamAlpha(deployAt + 1, entryAt, leaveAt, config), 1, "beam deploy finish changed")
	expectNear(RaidUFOMotion.EvaluateBeamAlpha(leaveAt, entryAt, leaveAt, config), 1, "beam retract start changed")
	expectNear(
		RaidUFOMotion.EvaluateBeamAlpha(leaveAt + 0.25, entryAt, leaveAt, config),
		0.5,
		"beam retract midpoint changed"
	)
	expectNear(
		RaidUFOMotion.EvaluateBeamAlpha(leaveAt + 0.5, entryAt, leaveAt, config),
		0,
		"beam retract finish changed"
	)
	casesTested += 7

	local report: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[RaidUFOMotionTests] Passed {report.casesTested} motion cases`)
	return report
end

return table.freeze(RaidUFOMotionTests)
