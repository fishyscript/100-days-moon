--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CONFIG = GameConfig.RUN_OPENING.CONSTRUCTION

export type Stage = "Hidden" | "Building" | "Visible"
export type CameraPhase = "Lead" | "Approach" | "Build" | "Return" | "Complete"
export type CameraTimeline = { cameraAt: number, buildAt: number, returnAt: number, gameplayAt: number }

local Rules = {}

local function isStarted(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

function Rules.IsReady(startedAt: any, now: number): boolean
	return isStarted(startedAt) and now >= startedAt + CONFIG.DURATION_SECONDS
end

function Rules.GetStage(startedAt: any, now: number, reducedMotion: boolean): Stage
	if not isStarted(startedAt) or now < startedAt then
		return "Hidden"
	end
	if reducedMotion or Rules.IsReady(startedAt, now) then
		return "Visible"
	end
	return "Building"
end

function Rules.GetPartDelay(bottomY: number, minimumY: number, maximumY: number): number
	local height = maximumY - minimumY
	local fraction = if height > 0 then math.clamp((bottomY - minimumY) / height, 0, 1) else 0
	return fraction * math.max(0, CONFIG.DURATION_SECONDS - CONFIG.PART_TWEEN_SECONDS)
end

function Rules.GetPartProgress(startedAt: number, now: number, delaySeconds: number): number
	return math.clamp((now - startedAt - delaySeconds) / CONFIG.PART_TWEEN_SECONDS, 0, 1)
end

function Rules.GetGeneratorCameraTimeline(preparedAt: number): CameraTimeline
	local cameraAt = preparedAt + CONFIG.CAMERA.PREPARE_LEAD_SECONDS
	local buildAt = cameraAt + CONFIG.CAMERA.APPROACH_SECONDS
	local returnAt = buildAt + CONFIG.DURATION_SECONDS
	return {
		cameraAt = cameraAt,
		buildAt = buildAt,
		returnAt = returnAt,
		gameplayAt = returnAt + CONFIG.CAMERA.RETURN_SECONDS,
	}
end

function Rules.GetCameraPhase(timeline: CameraTimeline, now: number): CameraPhase
	if now < timeline.cameraAt then
		return "Lead"
	elseif now < timeline.buildAt then
		return "Approach"
	elseif now < timeline.returnAt then
		return "Build"
	elseif now < timeline.gameplayAt then
		return "Return"
	end
	return "Complete"
end

return table.freeze(Rules)
