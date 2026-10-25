--!strict
export type Config = {
	prepareLeadSeconds: number,
	openingFadeOutSeconds: number,
	openingBlackHoldSeconds: number,
	openingFadeInSeconds: number,
	landingRunupSeconds: number,
	impactHoldSeconds: number,
	finalFadeOutSeconds: number,
	restoreBlackHoldSeconds: number,
	finalFadeInSeconds: number,
	minimumDurationSeconds: number,
}
export type Timeline = {
	sequenceStartAt: number,
	openingBlackAt: number,
	openingFadeInAt: number,
	cameraAt: number,
	landingAt: number,
	impactAt: number,
	finalFadeOutAt: number,
	restoreAt: number,
	finalFadeInAt: number,
	gameplayAt: number,
}
local RaidCutsceneTimeline = {}
local function isFinite(value: number): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end
function RaidCutsceneTimeline.Build(publishedAt: number, config: Config, gameplayNotBefore: number?): Timeline
	assert(isFinite(publishedAt), "[RaidCutsceneTimeline] publishedAt must be finite")
	assert(
		gameplayNotBefore == nil or isFinite(gameplayNotBefore),
		"[RaidCutsceneTimeline] gameplay floor must be finite"
	)
	local durations: { [string]: number } = {
		prepareLeadSeconds = config.prepareLeadSeconds,
		openingFadeOutSeconds = config.openingFadeOutSeconds,
		openingBlackHoldSeconds = config.openingBlackHoldSeconds,
		openingFadeInSeconds = config.openingFadeInSeconds,
		landingRunupSeconds = config.landingRunupSeconds,
		impactHoldSeconds = config.impactHoldSeconds,
		finalFadeOutSeconds = config.finalFadeOutSeconds,
		restoreBlackHoldSeconds = config.restoreBlackHoldSeconds,
		finalFadeInSeconds = config.finalFadeInSeconds,
		minimumDurationSeconds = config.minimumDurationSeconds,
	}
	for name, value in durations do
		assert(isFinite(value) and value >= 0, `[RaidCutsceneTimeline] {name} must be finite and non-negative`)
	end
	local sequenceStartAt = publishedAt + config.prepareLeadSeconds
	local openingBlackAt = sequenceStartAt + config.openingFadeOutSeconds
	local openingFadeInAt = openingBlackAt + config.openingBlackHoldSeconds
	local cameraAt = openingFadeInAt + config.openingFadeInSeconds
	local endingDuration = config.finalFadeOutSeconds + config.restoreBlackHoldSeconds + config.finalFadeInSeconds
	local minimumGameplayAt =
		math.max(sequenceStartAt + config.minimumDurationSeconds, gameplayNotBefore or publishedAt)
	-- Pad the empty front, so an extended warning never separates impact from the dust hold.
	local landingAt =
		math.max(cameraAt, minimumGameplayAt - endingDuration - config.impactHoldSeconds - config.landingRunupSeconds)
	local impactAt = landingAt + config.landingRunupSeconds
	local finalFadeOutAt = impactAt + config.impactHoldSeconds
	local restoreAt = finalFadeOutAt + config.finalFadeOutSeconds
	local finalFadeInAt = restoreAt + config.restoreBlackHoldSeconds
	local plan = {
		sequenceStartAt = sequenceStartAt,
		openingBlackAt = openingBlackAt,
		openingFadeInAt = openingFadeInAt,
		cameraAt = cameraAt,
		landingAt = landingAt,
		impactAt = impactAt,
		finalFadeOutAt = finalFadeOutAt,
		restoreAt = restoreAt,
		finalFadeInAt = finalFadeInAt,
		gameplayAt = math.max(finalFadeInAt + config.finalFadeInSeconds, minimumGameplayAt),
	}
	for name, value in plan :: { [string]: number } do
		assert(isFinite(value), `[RaidCutsceneTimeline] {name} overflowed`)
	end
	return plan
end
return table.freeze(RaidCutsceneTimeline)
