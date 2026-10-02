--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local DayProgressionRules = require(ReplicatedStorage.Shared.Modules.DayProgressionRules)
local RaidCutsceneTimeline = require(ReplicatedStorage.Shared.Modules.RaidCutsceneTimeline)

export type TestReport = {
	casesTested: number,
}

local RaidCutsceneTimelineTests = {}

local EPSILON = 1e-5

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[RaidCutsceneTimelineTests] {message}`, 3)
	end
end

local function expectNear(actual: number, expected: number, message: string)
	expect(math.abs(actual - expected) <= EPSILON, `{message}: expected {expected}, got {actual}`)
end

local function buildConfig(studioFastMode: boolean): RaidCutsceneTimeline.Config
	local raids = GameConfig.RAIDS
	local ufo = raids.PRESENTATION.UFO
	local cutscene = ufo.CUTSCENE
	local timings = if studioFastMode then cutscene.STUDIO_FAST_MODE else cutscene
	local motion = if studioFastMode then ufo.STUDIO_FAST_MODE else ufo
	return {
		prepareLeadSeconds = timings.PREPARE_LEAD_SECONDS,
		openingFadeOutSeconds = timings.OPENING_FADE_OUT_SECONDS,
		openingBlackHoldSeconds = timings.OPENING_BLACK_HOLD_SECONDS,
		openingFadeInSeconds = timings.OPENING_FADE_IN_SECONDS,
		cameraTravelSeconds = timings.CAMERA_TRAVEL_SECONDS,
		cameraSettleSeconds = timings.CAMERA_SETTLE_SECONDS,
		entrySeconds = motion.ENTRY_SECONDS,
		beamDeploySeconds = motion.BEAM_DEPLOY_SECONDS,
		shotHoldSeconds = timings.SHOT_HOLD_SECONDS,
		finalFadeOutSeconds = timings.FINAL_FADE_OUT_SECONDS,
		restoreBlackHoldSeconds = timings.RESTORE_BLACK_HOLD_SECONDS,
		finalFadeInSeconds = timings.FINAL_FADE_IN_SECONDS,
		minimumDurationSeconds = if studioFastMode
			then raids.STUDIO_FAST_MODE.WARNING_SECONDS
			else raids.WARNING_SECONDS,
	}
end

local function getWarningSeconds(studioFastMode: boolean): number
	return if studioFastMode
		then GameConfig.RAIDS.STUDIO_FAST_MODE.WARNING_SECONDS
		else GameConfig.RAIDS.WARNING_SECONDS
end

local function getDropLeadSeconds(studioFastMode: boolean): number
	return if studioFastMode
		then GameConfig.RAIDS.STUDIO_FAST_MODE.DROP_LEAD_SECONDS
		else GameConfig.RAIDS.DROP_LEAD_SECONDS
end

local function isWithinRaidFailsafe(timeline: RaidCutsceneTimeline.Timeline): boolean
	return timeline.gameplayAt - timeline.sequenceStartAt < GameConfig.RAIDS.FAILSAFE_SECONDS
end

function RaidCutsceneTimelineTests.Run(): TestReport
	local casesTested = 0
	local publishedAt = 100
	local normalConfig = buildConfig(false)
	local ufoConfig = GameConfig.RAIDS.PRESENTATION.UFO
	local cutsceneConfig = ufoConfig.CUTSCENE
	expect(
		ufoConfig.MAX_CARRIERS == GameConfig.RAIDS.MAX_ATTACK_DIRECTIONS,
		"configured carrier maximum diverged from the attack-direction maximum"
	)
	expect(
		cutsceneConfig.WORKSPACE_ACTIVE_ATTRIBUTE_NAME == GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME,
		"cutscene and RunState no longer share the authoritative cinematic attribute"
	)
	expectNear(cutsceneConfig.CAMERA_TRAVEL_SECONDS, 0.7, "production camera travel lost its quicker pacing")
	expectNear(cutsceneConfig.SHOT_HOLD_SECONDS, 0.25, "production shot hold lost its quicker pacing")
	expectNear(cutsceneConfig.FINAL_FADE_IN_SECONDS, 0.35, "production final fade lost its quicker pacing")
	local tunedProductionTimeline = RaidCutsceneTimeline.Build(publishedAt, ufoConfig.MAX_CARRIERS, normalConfig)
	expectNear(
		tunedProductionTimeline.gameplayAt - tunedProductionTimeline.sequenceStartAt,
		GameConfig.RAIDS.WARNING_SECONDS,
		"production cutscene did not actually end at the shortened warning boundary"
	)
	expectNear(
		tunedProductionTimeline.gameplayAt - publishedAt,
		8.6,
		"production cutscene wall-clock duration drifted from the quicker pacing target"
	)
	expect(GameConfig.RAIDS.WARNING_SECONDS < 9, "production cutscene warning was not shortened")
	casesTested += 8

	for _, carrierCount in { 1, 2, 5 } do
		local timeline = RaidCutsceneTimeline.Build(publishedAt, carrierCount, normalConfig)
		expect(#timeline.carriers == carrierCount, `carrier count {carrierCount} was not preserved`)
		expect(
			timeline.gameplayAt + EPSILON >= timeline.sequenceStartAt + normalConfig.minimumDurationSeconds,
			`carrier count {carrierCount} shortened the cinematic minimum`
		)
		expect(timeline.sequenceStartAt > publishedAt, "prepare lead disappeared")
		expect(timeline.openingBlackAt >= timeline.sequenceStartAt, "opening blackout moved before sequence start")
		expect(timeline.openingFadeInAt >= timeline.openingBlackAt, "opening fade-in moved before blackout")
		expect(timeline.restoreAt >= timeline.finalFadeOutAt, "restore moved before the final fade")
		expect(timeline.finalFadeInAt >= timeline.restoreAt, "final fade-in moved before restore")
		expect(timeline.gameplayAt >= timeline.finalFadeInAt, "gameplay moved before the final fade-in")

		for directionIndex, carrier in timeline.carriers do
			expect(carrier.directionIndex == directionIndex, "carrier direction order changed")
			expect(carrier.entryAt > carrier.cameraAt, "UFO entry did not wait for its camera move")
			if directionIndex > 1 then
				local previous = timeline.carriers[directionIndex - 1]
				local previousShotFinishedAt = previous.entryAt
					+ normalConfig.entrySeconds
					+ normalConfig.beamDeploySeconds
					+ normalConfig.shotHoldSeconds
				expectNear(carrier.cameraAt, previousShotFinishedAt, "carrier shots stopped being sequential")
			end
		end
		casesTested += 1
	end

	local studioTimeline = RaidCutsceneTimeline.Build(publishedAt, 2, buildConfig(true))
	expect(studioTimeline.gameplayAt > publishedAt, "Studio cinematic ended before publication")
	expect(studioTimeline.carriers[2].entryAt > studioTimeline.carriers[1].entryAt, "Studio carriers overlap")
	casesTested += 1

	for _, studioFastMode in { false, true } do
		local modeName = if studioFastMode then "Studio" else "production"
		local config = buildConfig(studioFastMode)
		local warningSeconds = getWarningSeconds(studioFastMode)
		local dropLeadSeconds = getDropLeadSeconds(studioFastMode)
		local maximumTimeline = RaidCutsceneTimeline.Build(publishedAt, ufoConfig.MAX_CARRIERS, config)
		local hostilesNotBefore = DayProgressionRules.GetHostilesNotBefore(publishedAt, warningSeconds, dropLeadSeconds)

		expect(#maximumTimeline.carriers == ufoConfig.MAX_CARRIERS, `{modeName} maximum-carrier timeline changed count`)
		expectNear(config.minimumDurationSeconds, warningSeconds, `{modeName} warning floor diverged from config`)
		expect(
			maximumTimeline.gameplayAt + EPSILON >= maximumTimeline.sequenceStartAt + warningSeconds,
			`{modeName} maximum-carrier timeline shortened the warning floor`
		)
		expect(
			maximumTimeline.gameplayAt + dropLeadSeconds + EPSILON >= hostilesNotBefore,
			`{modeName} first hostile could appear before the warning and drop lead elapsed`
		)
		expect(isWithinRaidFailsafe(maximumTimeline), `{modeName} maximum-carrier timeline reached the raid failsafe`)
		casesTested += 5
	end

	local exactConfig: RaidCutsceneTimeline.Config = {
		prepareLeadSeconds = 1,
		openingFadeOutSeconds = 1,
		openingBlackHoldSeconds = 1,
		openingFadeInSeconds = 1,
		cameraTravelSeconds = 1,
		cameraSettleSeconds = 1,
		entrySeconds = 1,
		beamDeploySeconds = 1,
		shotHoldSeconds = 1,
		finalFadeOutSeconds = 1,
		restoreBlackHoldSeconds = 1,
		finalFadeInSeconds = 1,
		minimumDurationSeconds = 20,
	}
	local exact = RaidCutsceneTimeline.Build(10, 1, exactConfig)
	expectNear(exact.sequenceStartAt, 11, "sequence start drifted")
	expectNear(exact.openingBlackAt, 12, "opening black boundary drifted")
	expectNear(exact.openingFadeInAt, 13, "opening fade-in boundary drifted")
	expectNear(exact.carriers[1].cameraAt, 14, "camera boundary drifted")
	expectNear(exact.carriers[1].entryAt, 16, "entry boundary drifted")
	expectNear(exact.finalFadeOutAt, 28, "minimum-duration hold drifted")
	expectNear(exact.restoreAt, 29, "restore boundary drifted")
	expectNear(exact.finalFadeInAt, 30, "final fade-in boundary drifted")
	expectNear(exact.gameplayAt, 31, "gameplay boundary drifted")
	casesTested += 1

	local failsafeBoundaryConfig = table.clone(normalConfig)
	failsafeBoundaryConfig.minimumDurationSeconds = GameConfig.RAIDS.FAILSAFE_SECONDS
	local failsafeBoundary = RaidCutsceneTimeline.Build(publishedAt, 1, failsafeBoundaryConfig)
	expectNear(
		failsafeBoundary.gameplayAt - failsafeBoundary.sequenceStartAt,
		GameConfig.RAIDS.FAILSAFE_SECONDS,
		"failsafe boundary duration drifted"
	)
	expect(not isWithinRaidFailsafe(failsafeBoundary), "timeline equal to the raid failsafe was accepted by the policy")

	local overFailsafeConfig = table.clone(failsafeBoundaryConfig)
	overFailsafeConfig.minimumDurationSeconds = GameConfig.RAIDS.FAILSAFE_SECONDS + 1
	local overFailsafe = RaidCutsceneTimeline.Build(publishedAt, 1, overFailsafeConfig)
	expect(not isWithinRaidFailsafe(overFailsafe), "timeline beyond the raid failsafe was accepted by the policy")
	casesTested += 3

	for _, invalidCarrierCount in { 0, -1, 1.5 } do
		local succeeded = pcall(function()
			RaidCutsceneTimeline.Build(publishedAt, invalidCarrierCount, normalConfig)
		end)
		expect(not succeeded, `invalid carrier count {invalidCarrierCount} was accepted`)
		casesTested += 1
	end

	local invalidConfig = table.clone(normalConfig)
	invalidConfig.cameraTravelSeconds = -1
	local invalidConfigSucceeded = pcall(function()
		RaidCutsceneTimeline.Build(publishedAt, 1, invalidConfig)
	end)
	expect(not invalidConfigSucceeded, "negative camera duration was accepted")
	casesTested += 1

	local report: TestReport = table.freeze({
		casesTested = casesTested,
	})
	print(`[RaidCutsceneTimelineTests] Passed {report.casesTested} timeline cases`)
	return report
end

return table.freeze(RaidCutsceneTimelineTests)
