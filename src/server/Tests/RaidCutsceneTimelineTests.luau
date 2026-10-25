--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Timeline = require(ReplicatedStorage.Shared.Modules.RaidCutsceneTimeline)
local Tests = {}
function Tests.Run(): { casesTested: number }
	local cases = 0
	local function expect(condition: boolean, message: string): ()
		assert(condition, `[RaidCutsceneTimelineTests] {message}`)
		cases += 1
	end
	local function near(actual: number, expected: number, message: string): ()
		expect(math.abs(actual - expected) < 1e-5, `{message}: expected {expected}, got {actual}`)
	end
	local raids = GameConfig.RAIDS
	local cutscene = (raids.PRESENTATION :: any).CUTSCENE
	expect(cutscene ~= nil, "landing cutscene config must be independent of carriers")
	expect(
		cutscene.WORKSPACE_ACTIVE_ATTRIBUTE_NAME == GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME,
		"shared cinematic flag"
	)
	for _, fast in { false, true } do
		local timings = if fast then cutscene.STUDIO_FAST_MODE else cutscene
		local config: Timeline.Config = {
			prepareLeadSeconds = timings.PREPARE_LEAD_SECONDS,
			openingFadeOutSeconds = timings.OPENING_FADE_OUT_SECONDS,
			openingBlackHoldSeconds = timings.OPENING_BLACK_HOLD_SECONDS,
			openingFadeInSeconds = timings.OPENING_FADE_IN_SECONDS,
			landingRunupSeconds = cutscene.LANDING_SHOT.LANDING_RUNUP_SECONDS,
			impactHoldSeconds = if fast then timings.IMPACT_HOLD_SECONDS else cutscene.LANDING_SHOT.IMPACT_HOLD_SECONDS,
			finalFadeOutSeconds = timings.FINAL_FADE_OUT_SECONDS,
			restoreBlackHoldSeconds = timings.RESTORE_BLACK_HOLD_SECONDS,
			finalFadeInSeconds = timings.FINAL_FADE_IN_SECONDS,
			minimumDurationSeconds = if fast then raids.STUDIO_FAST_MODE.WARNING_SECONDS else raids.WARNING_SECONDS,
		}
		local plan = Timeline.Build(100, config)
		near(plan.gameplayAt, if fast then 101.97 else 108.6, "total duration")
		near(plan.impactAt, if fast then 101.35 else 106.05, "impact time")
		near(plan.impactAt - plan.landingAt, 1.18, "full landing run-up")
		near(plan.finalFadeOutAt - plan.impactAt, if fast then 0.5 else 1.6, "dust hold")
		near(plan.cameraAt, if fast then 100.17 else 101.45, "opening fades unchanged")
		expect(plan.cameraAt <= plan.landingAt, "padding precedes landing")
		expect(
			plan.sequenceStartAt <= plan.openingBlackAt
				and plan.openingBlackAt <= plan.openingFadeInAt
				and plan.openingFadeInAt <= plan.cameraAt,
			"opening order"
		)
		expect(
			plan.impactAt <= plan.finalFadeOutAt
				and plan.finalFadeOutAt <= plan.restoreAt
				and plan.restoreAt <= plan.finalFadeInAt
				and plan.finalFadeInAt <= plan.gameplayAt,
			"closing order"
		)
		expect(
			plan.gameplayAt >= plan.sequenceStartAt + config.minimumDurationSeconds - 1e-5,
			"warning minimum measured after prep"
		)
		expect(plan.gameplayAt - 100 < raids.FAILSAFE_SECONDS, "production and fast fit failsafe")
		local lead = if fast then raids.STUDIO_FAST_MODE.DROP_LEAD_SECONDS else raids.DROP_LEAD_SECONDS
		local floor = 100 + config.minimumDurationSeconds + lead
		local opening = Timeline.Build(100, config, floor)
		expect(opening.gameplayAt >= floor, "first spawn respects first-contact hostile floor")
		near(opening.gameplayAt, math.max(plan.gameplayAt, floor), "hostile floor pads only when necessary")
		near(opening.impactAt - opening.landingAt, 1.18, "hostile floor preserves run-up")
		local long = table.clone(config)
		long.minimumDurationSeconds = raids.FAILSAFE_SECONDS
		expect(
			Timeline.Build(100, long).gameplayAt - 100 >= raids.FAILSAFE_SECONDS,
			"oversized plan detectable by failsafe validation"
		)
		for key in config do
			for _, invalid in { -1, math.huge, -math.huge, 0 / 0 } do
				local bad = table.clone(config) :: any
				bad[key] = invalid
				expect(not pcall(Timeline.Build, 100, bad), `reject invalid {key}`)
			end
		end
		for _, invalid in { math.huge, -math.huge, 0 / 0 } do
			expect(not pcall(Timeline.Build, invalid, config), "reject nonfinite publication")
			expect(not pcall(Timeline.Build, 100, config, invalid), "reject nonfinite hostile floor")
		end
	end
	return { casesTested = cases }
end
return Tests
