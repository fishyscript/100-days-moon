--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CONFIG = GameConfig.RUN_INTRO

export type Plan = {
	startAt: number,
	firstShotAt: number,
	fadeOutAt: number,
	restoreAt: number,
	returnFadeAt: number,
	gameplayAt: number,
}
export type Phase = "Lead" | "Black" | "Shots" | "FadeOut" | "ReturnBlack" | "ReturnFade" | "Done"

local Timeline = {}

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function buildReturn(plan: Plan): Plan
	plan.returnFadeAt = plan.restoreAt + CONFIG.RETURN_HOLD_SECONDS
	plan.gameplayAt = plan.returnFadeAt + CONFIG.RETURN_FADE_SECONDS
	return plan
end

function Timeline.Build(startAt: number): Plan
	assert(isFinite(startAt), "[RunIntroTimeline] Start must be finite")
	local fadeOutAt = startAt + CONFIG.FADE_OUT_STARTS_AT
	return buildReturn({
		startAt = startAt,
		firstShotAt = startAt + CONFIG.SHOTS[1].startsAt,
		fadeOutAt = fadeOutAt,
		restoreAt = fadeOutAt + CONFIG.FADE_OUT_SECONDS,
		returnFadeAt = 0,
		gameplayAt = 0,
	})
end

-- A skip only ever brings the end forward, so it can't reopen a scene already fading out,
-- and it needs a scene that has started, or the fade would come before the start.
function Timeline.BuildSkip(plan: Plan, now: number): Plan
	assert(isFinite(now), "[RunIntroTimeline] Skip time must be finite")
	if now >= plan.fadeOutAt or now < plan.startAt then
		return plan
	end
	return buildReturn({
		startAt = plan.startAt,
		firstShotAt = plan.firstShotAt,
		fadeOutAt = now,
		restoreAt = now + CONFIG.SKIP_FADE_SECONDS,
		returnFadeAt = 0,
		gameplayAt = 0,
	})
end

-- A skip always fades out before the full scene would have.
function Timeline.WasSkipped(plan: Plan): boolean
	return plan.fadeOutAt < plan.startAt + CONFIG.FADE_OUT_STARTS_AT - CONFIG.POLL_SECONDS
end

-- Rebuilds a plan from published timestamps, or nil if they are malformed.
function Timeline.FromTimestamps(startAt: any, fadeOutAt: any, restoreAt: any, gameplayAt: any): Plan?
	if not (isFinite(startAt) and isFinite(fadeOutAt) and isFinite(restoreAt) and isFinite(gameplayAt)) then
		return nil
	end
	local returnFadeAt = gameplayAt - CONFIG.RETURN_FADE_SECONDS
	if
		startAt <= 0
		or fadeOutAt < startAt
		or restoreAt < fadeOutAt
		or returnFadeAt < restoreAt
		or gameplayAt - startAt > Timeline.GetLatestSeconds()
	then
		return nil
	end
	return {
		startAt = startAt,
		firstShotAt = startAt + CONFIG.SHOTS[1].startsAt,
		fadeOutAt = fadeOutAt,
		restoreAt = restoreAt,
		returnFadeAt = returnFadeAt,
		gameplayAt = gameplayAt,
	}
end

function Timeline.GetDurationSeconds(): number
	return CONFIG.FADE_OUT_STARTS_AT + CONFIG.FADE_OUT_SECONDS + CONFIG.RETURN_HOLD_SECONDS + CONFIG.RETURN_FADE_SECONDS
end

-- The longest a Blackout can last: a full ready wait, the lead and the whole scene.
function Timeline.GetLatestSeconds(): number
	return CONFIG.READY_TIMEOUT_SECONDS + CONFIG.START_LEAD_SECONDS + Timeline.GetDurationSeconds()
end

function Timeline.GetPhase(plan: Plan, now: number): Phase
	if now < plan.startAt then
		return "Lead"
	elseif now < plan.firstShotAt and now < plan.fadeOutAt then
		return "Black"
	elseif now < plan.fadeOutAt then
		return "Shots"
	elseif now < plan.restoreAt then
		return "FadeOut"
	elseif now < plan.returnFadeAt then
		return "ReturnBlack"
	elseif now < plan.gameplayAt then
		return "ReturnFade"
	end
	return "Done"
end

-- Index of the window holding `elapsed`, or nil. Used for shots and captions.
function Timeline.FindWindow(windows: { any }, elapsed: number): number?
	for index, window in windows do
		if elapsed >= window.startsAt and elapsed < window.endsAt then
			return index
		end
	end
	return nil
end

return table.freeze(Timeline)
