--!strict

export type Config = {
	prepareLeadSeconds: number,
	openingFadeOutSeconds: number,
	openingBlackHoldSeconds: number,
	openingFadeInSeconds: number,
	cameraTravelSeconds: number,
	cameraSettleSeconds: number,
	entrySeconds: number,
	beamDeploySeconds: number,
	shotHoldSeconds: number,
	finalFadeOutSeconds: number,
	restoreBlackHoldSeconds: number,
	finalFadeInSeconds: number,
	minimumDurationSeconds: number,
}

export type CarrierTiming = {
	directionIndex: number,
	cameraAt: number,
	entryAt: number,
}

export type Timeline = {
	sequenceStartAt: number,
	openingBlackAt: number,
	openingFadeInAt: number,
	carriers: { CarrierTiming },
	finalFadeOutAt: number,
	restoreAt: number,
	finalFadeInAt: number,
	gameplayAt: number,
}

local RaidCutsceneTimeline = {}

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function validateDuration(name: string, value: number)
	if not isFinite(value) or value < 0 then
		error(`[RaidCutsceneTimeline] {name} must be a finite non-negative number`, 3)
	end
end

local function validateConfig(config: Config)
	local durations: { [string]: number } = {
		prepareLeadSeconds = config.prepareLeadSeconds,
		openingFadeOutSeconds = config.openingFadeOutSeconds,
		openingBlackHoldSeconds = config.openingBlackHoldSeconds,
		openingFadeInSeconds = config.openingFadeInSeconds,
		cameraTravelSeconds = config.cameraTravelSeconds,
		cameraSettleSeconds = config.cameraSettleSeconds,
		entrySeconds = config.entrySeconds,
		beamDeploySeconds = config.beamDeploySeconds,
		shotHoldSeconds = config.shotHoldSeconds,
		finalFadeOutSeconds = config.finalFadeOutSeconds,
		restoreBlackHoldSeconds = config.restoreBlackHoldSeconds,
		finalFadeInSeconds = config.finalFadeInSeconds,
		minimumDurationSeconds = config.minimumDurationSeconds,
	}
	for name, value in durations do
		validateDuration(name, value)
	end
end

function RaidCutsceneTimeline.Build(publishedAt: number, carrierCount: number, config: Config): Timeline
	if not isFinite(publishedAt) then
		error("[RaidCutsceneTimeline] publishedAt must be finite", 2)
	end
	if not isFinite(carrierCount) or carrierCount < 1 or carrierCount % 1 ~= 0 then
		error("[RaidCutsceneTimeline] carrierCount must be a positive integer", 2)
	end
	validateConfig(config)

	local sequenceStartAt = publishedAt + config.prepareLeadSeconds
	local openingBlackAt = sequenceStartAt + config.openingFadeOutSeconds
	local openingFadeInAt = openingBlackAt + config.openingBlackHoldSeconds
	local nextCameraAt = openingFadeInAt + config.openingFadeInSeconds
	local carriers: { CarrierTiming } = table.create(carrierCount)

	for directionIndex = 1, carrierCount do
		local cameraAt = nextCameraAt
		local entryAt = cameraAt + config.cameraTravelSeconds + config.cameraSettleSeconds
		table.insert(carriers, {
			directionIndex = directionIndex,
			cameraAt = cameraAt,
			entryAt = entryAt,
		})
		nextCameraAt = entryAt + config.entrySeconds + config.beamDeploySeconds + config.shotHoldSeconds
	end

	local endingDuration = config.finalFadeOutSeconds + config.restoreBlackHoldSeconds + config.finalFadeInSeconds
	local minimumFinalFadeOutAt = sequenceStartAt + config.minimumDurationSeconds - endingDuration
	local finalFadeOutAt = math.max(nextCameraAt, minimumFinalFadeOutAt)
	local restoreAt = finalFadeOutAt + config.finalFadeOutSeconds
	local finalFadeInAt = restoreAt + config.restoreBlackHoldSeconds
	local gameplayAt = finalFadeInAt + config.finalFadeInSeconds

	return {
		sequenceStartAt = sequenceStartAt,
		openingBlackAt = openingBlackAt,
		openingFadeInAt = openingFadeInAt,
		carriers = carriers,
		finalFadeOutAt = finalFadeOutAt,
		restoreAt = restoreAt,
		finalFadeInAt = finalFadeInAt,
		gameplayAt = gameplayAt,
	}
end

return table.freeze(RaidCutsceneTimeline)
