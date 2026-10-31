--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Timeline = require(ReplicatedStorage.Shared.Modules.RunIntroTimeline)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local count = 0
	local function expect(condition: boolean, message: string): ()
		assert(condition, `[RunIntroTimelineTests] {message}`)
		count += 1
	end
	local function near(a: number, b: number): boolean
		return math.abs(a - b) < 1e-5
	end
	local config = GameConfig.RUN_INTRO
	expect(near(Timeline.GetDurationSeconds(), 33.4), "the scene lasts 33.4 s")
	expect(near(Timeline.GetLatestSeconds(), 39.75), "the longest Blackout covers the ready wait")

	local previousEnd = config.SHOTS[1].startsAt
	for _, shot in config.SHOTS do
		expect(near(shot.startsAt, previousEnd), `{shot.id} starts where the last shot ended`)
		expect(shot.endsAt > shot.startsAt, `{shot.id} has length`)
		expect(shot.fieldOfView > 0 and shot.fieldOfView < config.MAX_FIELD_OF_VIEW, `{shot.id} field of view`)
		previousEnd = shot.endsAt
	end
	expect(previousEnd >= config.FADE_OUT_STARTS_AT + config.FADE_OUT_SECONDS - 1e-5, "shots cover the fade out")

	local plan = Timeline.Build(100)
	expect(near(plan.firstShotAt, 100.8), "first shot after the black")
	expect(near(plan.fadeOutAt, 131.4), "fade out at 31.4")
	expect(near(plan.restoreAt, 132.4), "camera returns under black at 32.4")
	expect(near(plan.returnFadeAt, 132.9), "fade in at 32.9")
	expect(near(plan.gameplayAt, 133.4), "control returns at 33.4")
	local phaseCases: { { any } } = {
		{ 99, "Lead" },
		{ 100, "Black" },
		{ 100.8, "Shots" },
		{ 131.3, "Shots" },
		{ 131.4, "FadeOut" },
		{ 132.4, "ReturnBlack" },
		{ 132.9, "ReturnFade" },
		{ 133.4, "Done" },
		{ 900, "Done" },
	}
	for _, case in phaseCases do
		expect(Timeline.GetPhase(plan, case[1] :: number) == case[2], `phase at {case[1]}`)
	end

	local skipped = Timeline.BuildSkip(plan, 110)
	expect(skipped.startAt == plan.startAt, "a skip keeps the start")
	expect(near(skipped.fadeOutAt, 110), "a skip fades at once")
	expect(near(skipped.restoreAt, 110.4), "a skip restores under black")
	expect(near(skipped.gameplayAt, 111.4), "a skip returns within 1.4 s")
	expect(skipped.gameplayAt - 110 < 2, "a skip reaches gameplay in under 2 s")
	expect(Timeline.GetPhase(skipped, 110.1) == "FadeOut", "a skip goes straight to the fade")
	expect(near(plan.fadeOutAt, 131.4), "a skip leaves the first plan alone")
	expect(Timeline.BuildSkip(plan, plan.fadeOutAt) == plan, "no skip once the fade has begun")
	expect(Timeline.BuildSkip(plan, 133) == plan, "no skip that would move the end back")
	expect(not Timeline.WasSkipped(plan), "a full scene isn't a skip")
	expect(Timeline.WasSkipped(skipped), "a skip reads as one")
	expect(Timeline.WasSkipped(Timeline.BuildSkip(plan, 131.3)), "even a skip just before the end reads as one")
	expect(Timeline.BuildSkip(plan, 99.9) == plan, "no skip before the scene starts")

	local read = Timeline.FromTimestamps(plan.startAt, plan.fadeOutAt, plan.restoreAt, plan.gameplayAt)
	expect(read ~= nil and near((read :: Timeline.Plan).returnFadeAt, plan.returnFadeAt), "published plan reads back")
	local readSkip = Timeline.FromTimestamps(skipped.startAt, skipped.fadeOutAt, skipped.restoreAt, skipped.gameplayAt)
	expect(readSkip ~= nil, "published skip reads back")
	local malformed: { { any } } = {
		{ 0 / 0, 1, 2, 3 },
		{ 1, math.huge, 2, 3 },
		{ "a", 1, 2, 3 },
		{ 0, 1, 2, 3 },
		{ 100, 90, 95, 96 },
		{ 100, 110, 105, 112 },
		{ 100, 110, 111, 111.1 },
		{ 100, 131, 132, 500 },
	}
	for _, bad in malformed do
		expect(Timeline.FromTimestamps(bad[1], bad[2], bad[3], bad[4]) == nil, "reject malformed timestamps")
	end
	expect(not pcall(Timeline.Build, 0 / 0), "reject a NaN start")
	expect(not pcall(Timeline.BuildSkip, plan, math.huge), "reject an infinite skip time")

	local windows = { { startsAt = 1, endsAt = 2 }, { startsAt = 2, endsAt = 3 }, { startsAt = 5, endsAt = 6 } }
	expect(Timeline.FindWindow(windows, 0.5) == nil, "before every window")
	expect(Timeline.FindWindow(windows, 1) == 1, "window start is inclusive")
	expect(Timeline.FindWindow(windows, 2) == 2, "window end is exclusive")
	expect(Timeline.FindWindow(windows, 4) == nil, "gap between windows")
	expect(Timeline.FindWindow(windows, 6) == nil, "after every window")
	return { casesTested = count }
end
return Tests
