--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.RunIntroRequestRules)
local Tests = {}

local function input(overrides: { [string]: any }): Rules.Input
	local base: { [string]: any } = {
		action = Rules.Action.Skip,
		state = "Playing",
		now = 105,
		startAt = 100,
		fadeOutAt = 124.3,
		eligible = true,
		alreadyReady = false,
		alreadySkipped = false,
		skipEnabledAfterSeconds = 1.5,
	}
	for key, value in overrides do
		base[key] = value
	end
	return base :: any
end

function Tests.Run(): { casesTested: number }
	local count = 0
	local function expect(condition: boolean, message: string): ()
		assert(condition, `[RunIntroRequestTests] {message}`)
		count += 1
	end
	local ready = Rules.Action.Ready
	local skip = Rules.Action.Skip
	local hostile: { any } = { 0, 3, 255, -1, 1.5, 0 / 0, math.huge, "Skip", true, {}, false }

	expect(Rules.Resolve(input({ action = ready, state = "Pending" })) == "Ready", "ready while pending")
	expect(
		Rules.Resolve(input({ action = ready, state = "Pending", alreadyReady = true })) == nil,
		"a repeat ready is ignored"
	)
	for _, state in { "Off", "Idle", "Playing", "Finished" } do
		expect(Rules.Resolve(input({ action = ready, state = state })) == nil, `no ready in {state}`)
	end

	expect(Rules.Resolve(input({ action = skip })) == "Skip", "skip while playing")
	expect(Rules.Resolve(input({ now = 101.5 })) == "Skip", "skip opens at 1.5 s")
	expect(Rules.Resolve(input({ now = 101.4 })) == nil, "no skip before 1.5 s")
	expect(Rules.Resolve(input({ now = 124.3 })) == nil, "no skip once the fade begins")
	expect(Rules.Resolve(input({ now = 125.5 })) == nil, "no skip after the fade")
	expect(Rules.Resolve(input({ alreadySkipped = true })) == nil, "a repeat skip is ignored")
	local noPlan = input({})
	noPlan.startAt = nil
	noPlan.fadeOutAt = nil
	expect(Rules.Resolve(noPlan) == nil, "skip needs a plan")
	for _, state in { "Off", "Idle", "Pending", "Finished" } do
		expect(Rules.Resolve(input({ state = state })) == nil, `no skip in {state}`)
	end

	expect(Rules.Resolve(input({ eligible = false })) == nil, "ineligible sender can't skip")
	expect(
		Rules.Resolve(input({ action = ready, state = "Pending", eligible = false })) == nil,
		"ineligible sender can't ready"
	)
	for _, action in hostile do
		expect(Rules.Resolve(input({ action = action })) == nil, "reject a hostile action value")
	end

	expect(not Rules.IsTooSoon(100, nil, 0.25), "a first request is never too soon")
	expect(Rules.IsTooSoon(100.1, 100, 0.25), "a request inside the interval is dropped")
	expect(not Rules.IsTooSoon(100.25, 100, 0.25), "a request after the interval counts")
	return { casesTested = count }
end
return Tests
