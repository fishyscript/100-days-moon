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
	expect(near(Timeline.GetDurationSeconds(), 63.9), "the scene lasts 63.9 s")
	expect(near(Timeline.GetLatestSeconds(), 71.5), "the longest Blackout covers the ready wait")
	-- The loading screen holds until the plan is published, then leaves; the lead must cover
	-- its whole exit so the scene's first frame lands as it goes.
	local loading = GameConfig.HUD.LOADING_SCREEN
	local loaderExit = loading.READY_FILL_SECONDS
		+ loading.MOTION.DETAIL_OUT.DURATION
		+ loading.MOTION.EXIT.LINGER
		+ loading.MOTION.EXIT.DURATION
	expect(config.START_LEAD_SECONDS >= loaderExit, "the start lead covers the loading screen's exit")
	expect(config.START_LEAD_SECONDS <= loaderExit + 0.5, "the start lead adds no noticeable wait after it")
	expect(loading.INTRO_HOLD_SECONDS >= config.READY_TIMEOUT_SECONDS, "the loader holds through the ready wait")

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
	expect(near(plan.fadeOutAt, 161.9), "fade out at 61.9")
	expect(near(plan.restoreAt, 162.9), "camera returns under black at 62.9")
	expect(near(plan.returnFadeAt, 163.4), "fade in at 63.4")
	expect(near(plan.gameplayAt, 163.9), "control returns at 63.9")
	local phaseCases: { { any } } = {
		{ 99, "Lead" },
		{ 100, "Black" },
		{ 100.8, "Shots" },
		{ 161.8, "Shots" },
		{ 161.9, "FadeOut" },
		{ 162.9, "ReturnBlack" },
		{ 163.4, "ReturnFade" },
		{ 163.9, "Done" },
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
	expect(near(plan.fadeOutAt, 161.9), "a skip leaves the first plan alone")
	expect(Timeline.BuildSkip(plan, plan.fadeOutAt) == plan, "no skip once the fade has begun")
	expect(Timeline.BuildSkip(plan, 163) == plan, "no skip that would move the end back")
	expect(not Timeline.WasSkipped(plan), "a full scene isn't a skip")
	expect(Timeline.WasSkipped(skipped), "a skip reads as one")
	expect(Timeline.WasSkipped(Timeline.BuildSkip(plan, 161.8)), "even a skip just before the end reads as one")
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

	-- Sound cues.
	local sounds = config.SOUNDS
	local captions = { { startsAt = 0.6 }, { startsAt = 13.2 } }
	local cues = Timeline.BuildSoundCues(captions)
	expect(#cues == #sounds.CUES + #captions, "one cue per configured sound and caption")
	for index, cue in cues do
		local clip = (sounds.CLIPS :: any)[cue.clip]
		expect(clip ~= nil, `cue {index} names a known clip`)
		expect(cue.at >= 0 and cue.at < config.FADE_OUT_STARTS_AT, `cue {index} plays inside the scene`)
		if index > 1 then
			expect(cue.at >= cues[index - 1].at, `cue {index} is in start order`)
		end
		local fadeOutAt = cue.fadeOutAt
		if fadeOutAt then
			expect(fadeOutAt > cue.at and cue.fadeSeconds > 0, `cue {index} fades after it starts`)
		end
	end
	expect(cues[1].clip == sounds.CAPTION_CLIP and near(cues[1].at, 0.6), "the first caption's squelch leads")
	local hitAt = config.SKY_STAGE.HIT_AT
	local same = Timeline.BuildSoundCues({ { startsAt = hitAt } })
	local order = {}
	for _, cue in same do
		if near(cue.at, hitAt) then
			table.insert(order, cue.clip)
		end
	end
	expect(order[1] == "SkyExplosion", "the configured cue keeps its place in a tie")
	expect(order[2] == sounds.CAPTION_CLIP, "a caption at the same time comes after the config cues")

	-- Lined up with the picture (offsets from the decoded takes, manifest notes).
	local shuttle = config.SHUTTLE
	local function findCues(clip: string): { Timeline.SoundCue }
		local found: { Timeline.SoundCue } = {}
		for _, cue in cues do
			if cue.clip == clip then
				table.insert(found, cue)
			end
		end
		assert(#found > 0, `[RunIntroTimelineTests] no cue for {clip}`)
		return found
	end
	local function findCue(clip: string): Timeline.SoundCue
		return findCues(clip)[1]
	end
	expect(near(findCue("ShuttleDescent").at + 5.6, shuttle.THRUSTER_LIGHT.LANDS_AT), "the descent dies at touchdown")
	expect(near(findCue("Touchdown").at + 0.2, shuttle.THRUSTER_LIGHT.LANDS_AT), "the thud lands at touchdown")
	expect(near(findCue("ShuttleLiftoff").at, shuttle.THRUSTER_LIGHT.LIFTS_AT), "ignition with the lift jets")
	local liftoff = findCue("ShuttleLiftoff")
	expect(
		(liftoff.fadeOutAt :: number) + liftoff.fadeSeconds <= config.SKY_STAGE.HIT_AT + 1e-5,
		"liftoff is gone by the hit"
	)
	expect(near(findCue("SkyExplosion").at, config.SKY_STAGE.HIT_AT), "the explosion is on the hit")
	expect(near(findCue("RadioCut").at, config.SKY_STAGE.IMPACT.AT), "the radio cuts as the ship hits the ground")
	local ramps = findCues("RampHydraulics")
	expect(#ramps == 2, "the ramp sounds as it opens and as it closes")
	expect(near(ramps[1].at + 0.15, shuttle.RAMP.OPENS_AT), "the latch clunks as the ramp opens")
	expect(near(ramps[2].at + 0.15, shuttle.RAMP.CLOSES_AT), "the latch clunks as the ramp closes")
	expect((sounds.CLIPS :: any).CampPowerDown == nil, "the camp power-down is gone")
	local chaseShot = config.SHOTS[1]
	local flyby = findCue("ChaseFlyby")
	local chaseMiddle = (chaseShot.startsAt + chaseShot.endsAt) * 0.5
	expect(flyby.at + 2.15 >= chaseMiddle, "the flyby peaks late in the chase (take 1 envelope)")
	expect(flyby.at + 3.3 <= chaseShot.endsAt, "the flyby dies away inside the chase")
	local hum = findCue("CabinHum")
	expect(near(hum.at, chaseShot.endsAt), "the cabin hum starts with the cabin")
	expect(
		(hum.fadeOutAt :: number) + hum.fadeSeconds <= config.CREW.SEATED_UNTIL + 1e-5,
		"the hum is gone when the cabin shots end"
	)
	expect(near(findCue("CrashImpact").at, config.SKY_STAGE.IMPACT.AT), "the boom comes with the impact")
	local title = require(ReplicatedStorage.Shared.Config.HUDConfig).RUN_INTRO.TITLE
	expect(
		near(config.MUSIC.STARTS_AT + 5.6, title.FADE_IN_AT + title.FADE_IN_SECONDS),
		"the music peaks as the title is fully visible"
	)

	local oneShot: Timeline.SoundCue = { clip = "Touchdown", at = 10, seeks = false, fadeSeconds = 0 }
	expect(Timeline.GetCueOffset(oneShot, 2.5, 10) == 0, "an on-time one-shot starts at the top")
	expect(Timeline.GetCueOffset(oneShot, 2.5, 9) == 0, "an early call never seeks backwards")
	expect(near(Timeline.GetCueOffset(oneShot, 2.5, 10.2) :: number, 0.2), "a slightly late one-shot catches up")
	expect(
		Timeline.GetCueOffset(oneShot, 2.5, 10 + sounds.LATEST_START_SECONDS + 0.01) == nil,
		"a missed one-shot is skipped"
	)
	local long: Timeline.SoundCue = { clip = "ShuttleDescent", at = 1, seeks = true, fadeSeconds = 0 }
	expect(near(Timeline.GetCueOffset(long, 7, 4) :: number, 3), "a late client joins a long sound part-way")
	expect(Timeline.GetCueOffset(long, 7, 8.01) == nil, "not once the take has ended")
	local fading: Timeline.SoundCue =
		{ clip = "ShuttleLiftoff", at = 36.4, seeks = true, fadeOutAt = 41.9, fadeSeconds = 0.4 }
	expect(Timeline.GetCueOffset(fading, 6, 42) == nil, "not once its fade has begun")
	local fadesLate: Timeline.SoundCue =
		{ clip = "ShuttleLiftoff", at = 0, seeks = true, fadeOutAt = 9, fadeSeconds = 0.4 }
	expect(Timeline.GetCueOffset(fadesLate, 6, 6.5) == nil, "not past the end of the take, even before a late fade")

	-- Loops: joined part-way until the fade, wrapped on the take's length.
	expect(Timeline.GetJoinLength(8, true) == math.huge, "a loop can be joined any time")
	expect(Timeline.GetJoinLength(8, false) == 8, "a one-shot only within its take")
	expect(near(Timeline.GetTakePosition(10.2, 8, true), 2.2), "a loop wraps on its length")
	expect(Timeline.GetTakePosition(10.2, 8, false) == 10.2, "a one-shot doesn't wrap")
	expect(Timeline.GetTakePosition(3, 0, true) == 3, "an unknown length doesn't divide by zero")
	local humCue: Timeline.SoundCue = { clip = "CabinHum", at = 5.8, seeks = true, fadeOutAt = 18.4, fadeSeconds = 0.4 }
	local joined = Timeline.GetCueOffset(humCue, Timeline.GetJoinLength(8, true), 16) :: number
	expect(near(Timeline.GetTakePosition(joined, 8, true), 2.2), "a late client joins the hum mid-loop")
	expect(
		Timeline.GetCueOffset(humCue, Timeline.GetJoinLength(8, true), 18.5) == nil,
		"not once the hum has started fading"
	)

	-- The real cue list: every clip is complete, and everything is quiet before the fade out.
	local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
	local realCues = Timeline.BuildSoundCues(HUDConfig.RUN_INTRO.CAPTIONS)
	expect(#realCues == #sounds.CUES + #HUDConfig.RUN_INTRO.CAPTIONS, "a squelch for every real caption")
	for clipName, clip in sounds.CLIPS :: any do
		expect(type(clip.ASSET_ID) == "string", `{clipName} has an asset id field`)
		expect(type(clip.VOLUME) == "number" and clip.VOLUME > 0, `{clipName} has a volume`)
		expect(type(clip.LENGTH_SECONDS) == "number" and clip.LENGTH_SECONDS > 0, `{clipName} has a length`)
	end
	for index, cue in realCues do
		local clip = (sounds.CLIPS :: any)[cue.clip]
		if clip.LOOPED then
			expect(cue.fadeOutAt ~= nil, `real cue {index} ({cue.clip}) loops, so it must fade out`)
		end
		local quietAt = if cue.fadeOutAt then cue.fadeOutAt + cue.fadeSeconds else cue.at + clip.LENGTH_SECONDS
		expect(quietAt <= config.FADE_OUT_STARTS_AT + 1e-5, `real cue {index} ({cue.clip}) ends before the fade out`)
	end

	-- Captions: in order, inside the scene, and slow enough to read (the human found the first
	-- cut too fast, chat 2026-11-05).
	local captionList = HUDConfig.RUN_INTRO.CAPTIONS
	local captionEnd = 0
	for index, caption in captionList do
		expect(caption.startsAt >= captionEnd, `caption {index} starts after the one before`)
		expect(caption.endsAt > caption.startsAt, `caption {index} has length`)
		local perSecond = utf8.len(caption.text) :: number / (caption.endsAt - caption.startsAt)
		expect(perSecond <= 23, `caption {index} reads at {math.floor(perSecond)} characters a second`)
		captionEnd = caption.endsAt
	end
	expect(captionEnd <= title.FADE_IN_AT, "the captions are over before the title")
	-- Found from the end, not by place (three captions were cut on 2026-11-21).
	local pilotCut = captionList[#captionList - 1]
	expect(string.sub(pilotCut.text, -3) == "\u{2014}", "the second-last caption is the pilot's cut-off line")
	expect(near(pilotCut.endsAt, config.SKY_STAGE.HIT_AT), "the explosion cuts the pilot off")
	local lastCall = captionList[#captionList]
	expect(lastCall.endsAt <= config.SKY_STAGE.IMPACT.AT, "Control's last call is before the radio dies")
	expect(lastCall.startsAt >= config.SKY_STAGE.HIT_AT, "Control calls while the ship falls")
	return { casesTested = count }
end
return Tests
