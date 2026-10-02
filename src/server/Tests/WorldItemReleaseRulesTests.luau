--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WorldItemReleaseRules = require(ReplicatedStorage.Shared.Modules.WorldItemReleaseRules)

export type TestReport = {
	casesTested: number,
}

local WorldItemReleaseRulesTests = {}

local EPSILON = 1e-5

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[WorldItemReleaseRulesTests] {message}`, 3)
	end
end

local function expectNear(actual: number, expected: number, message: string)
	expect(math.abs(actual - expected) <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

local function expectVectorNear(actual: Vector3, expected: Vector3, message: string)
	expect((actual - expected).Magnitude <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

function WorldItemReleaseRulesTests.Run(): TestReport
	local config: WorldItemReleaseRules.Config = {
		minSampleSeconds = 0.05,
		maxSampleSeconds = 0.25,
		response = math.log(2) / 0.1,
		maxSpeed = 30,
		minReleaseSpeed = 2,
	}
	local casesTested = 0

	expect(WorldItemReleaseRules.IsConfigValid(config), "valid caller configuration was rejected")
	expect(not WorldItemReleaseRules.IsConfigValid({
		minSampleSeconds = config.minSampleSeconds,
		maxSampleSeconds = config.maxSampleSeconds,
		response = config.response,
		maxSpeed = config.maxSpeed,
		minReleaseSpeed = config.maxSpeed + 1,
	}), "release threshold above the speed cap was accepted")
	expect(not WorldItemReleaseRules.IsConfigValid({
		minSampleSeconds = config.minSampleSeconds,
		maxSampleSeconds = config.maxSampleSeconds,
		response = math.huge,
		maxSpeed = config.maxSpeed,
		minReleaseSpeed = config.minReleaseSpeed,
	}), "non-finite response was accepted")
	casesTested += 3

	local state = WorldItemReleaseRules.Begin(Vector3.zero, 10)
	expect(state ~= nil, "finite initial sample was rejected")
	expect(WorldItemReleaseRules.Begin(Vector3.new(0 / 0, 0, 0), 10) == nil, "NaN initial position was accepted")
	expect(WorldItemReleaseRules.Begin(Vector3.zero, math.huge) == nil, "infinite initial time was accepted")
	casesTested += 3

	local initialState = state :: WorldItemReleaseRules.State
	local accumulatedState, accumulatedDisposition =
		WorldItemReleaseRules.Update(initialState, Vector3.new(0.2, 0, 0), 10.02, config)
	expect(accumulatedDisposition == "Accumulating", "undersized sample was not accumulated")
	expect(accumulatedState == initialState, "undersized sample advanced the authoritative anchor")
	casesTested += 2

	local filteredState, filteredDisposition =
		WorldItemReleaseRules.Update(accumulatedState, Vector3.new(1, 0, 0), 10.1, config)
	expect(filteredDisposition == "Accepted", "valid sample was rejected")
	-- The configured response gives an exact 0.5 blend over 0.1 seconds.
	expectVectorNear(filteredState.velocity, Vector3.new(5, 0, 0), "exponential response changed")
	casesTested += 2

	local clampedState, clampedDisposition =
		WorldItemReleaseRules.Update(filteredState, Vector3.new(101, 0, 0), 10.2, config)
	expect(clampedDisposition == "Accepted", "high-speed sample was rejected instead of clamped")
	-- Raw speed clamps to 30, then the same 0.5 response blends from 5 to 30.
	expectVectorNear(clampedState.velocity, Vector3.new(17.5, 0, 0), "raw drag speed was not clamped before filtering")
	casesTested += 2

	local staleState, staleDisposition =
		WorldItemReleaseRules.Update(clampedState, Vector3.new(200, 0, 0), 10.5, config)
	expect(staleDisposition == "Rebased", "sample outside the maximum window was not rebased")
	expectVectorNear(staleState.position, Vector3.new(200, 0, 0), "stale sample did not update the safe anchor")
	expectVectorNear(staleState.velocity, Vector3.zero, "stale sample retained throw velocity")
	casesTested += 3

	local rejectedState, rejectedDisposition =
		WorldItemReleaseRules.Update(staleState, Vector3.new(math.huge, 0, 0), 10.6, config)
	expect(rejectedDisposition == "Rejected", "non-finite drag position was accepted")
	expect(rejectedState == staleState, "rejected sample mutated the filter state")
	casesTested += 2

	local lowSpeedState: WorldItemReleaseRules.State = {
		position = Vector3.zero,
		timestamp = 0,
		velocity = Vector3.new(config.minReleaseSpeed - 0.01, 0, 0),
	}
	expectVectorNear(
		WorldItemReleaseRules.ResolveVelocity(lowSpeedState, config),
		Vector3.zero,
		"sub-threshold release speed was retained"
	)

	local cappedReleaseState: WorldItemReleaseRules.State = {
		position = Vector3.zero,
		timestamp = 0,
		velocity = Vector3.new(0, 0, config.maxSpeed * 2),
	}
	local cappedRelease = WorldItemReleaseRules.ResolveVelocity(cappedReleaseState, config)
	expectNear(cappedRelease.Magnitude, config.maxSpeed, "release speed exceeded the authoritative cap")
	expectVectorNear(cappedRelease.Unit, Vector3.new(0, 0, 1), "release clamp changed direction")
	expectVectorNear(
		WorldItemReleaseRules.ResolveVelocity(nil, config),
		Vector3.zero,
		"missing release state produced velocity"
	)
	casesTested += 4

	local report: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[WorldItemReleaseRulesTests] Passed {report.casesTested} release-filter cases`)
	return report
end

return table.freeze(WorldItemReleaseRulesTests)
