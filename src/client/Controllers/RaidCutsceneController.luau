--!strict

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local RaidCutsceneStore = require(ReplicatedStorage.Shared.UI.Foundation.RaidCutsceneStore)
local CinematicVisibilityLease = require(script.Parent.Parent.Modules.CinematicVisibilityLease)
local CameraModeController = require(script.Parent.CameraModeController)
local CraftingFlowController = require(script.Parent.CraftingFlowController)
local HelmetPostProcessingController = require(script.Parent.HelmetPostProcessingController)
local InteractionController = require(script.Parent.InteractionController)
local SpectateController = require(script.Parent.SpectateController)

type CutsceneAttributes = {
	ACTIVE: string,
	RAID_ID: string,
	SEQUENCE_START_AT: string,
	OPENING_BLACK_AT: string,
	OPENING_FADE_IN_AT: string,
	FINAL_FADE_OUT_AT: string,
	RESTORE_AT: string,
	FINAL_FADE_IN_AT: string,
	GAMEPLAY_AT: string,
	CARRIER_COUNT: string,
	REVISION: string,
}

type CutsceneStudioConfig = {
	OPENING_FADE_IN_SECONDS: number,
	CAMERA_TRAVEL_SECONDS: number,
	FINAL_FADE_IN_SECONDS: number,
}

type CutsceneConfig = {
	LOCAL_ACTIVE_ATTRIBUTE_NAME: string,
	OPENING_FADE_IN_SECONDS: number,
	CAMERA_TRAVEL_SECONDS: number,
	FINAL_FADE_IN_SECONDS: number,
	CAMERA_FIELD_OF_VIEW: number,
	CAMERA_FOCUS_DISTANCE_STUDS: number,
	CAMERA_TARGET_MIN_DISTANCE_STUDS: number,
	ESTABLISHING_CAMERA_LOCAL_OFFSET: Vector3,
	INSTANCE_WAIT_TIMEOUT_SECONDS: number,
	VIGNETTE_MAX_TRANSPARENCY: number,
	ATTRIBUTES: CutsceneAttributes,
	STUDIO_FAST_MODE: CutsceneStudioConfig,
}

type UFOAttributes = {
	RAID_ID: string,
	DIRECTION_INDEX: string,
	ENTRY_AT: string,
	CAMERA_AT: string,
	CAMERA_CFRAME: string,
	CAMERA_TARGET: string,
	REVISION: string,
}

type UFOConfig = {
	RUNTIME_FOLDER_NAME: string,
	STATE_FOLDER_NAME: string,
	OWNED_ATTRIBUTE_NAME: string,
	MAX_CARRIERS: number,
	ATTRIBUTES: UFOAttributes,
	CUTSCENE: CutsceneConfig,
}

type CarrierShot = {
	directionIndex: number,
	cameraAt: number,
	entryAt: number,
	cameraCFrame: CFrame,
	cameraTarget: Vector3,
	targetCFrame: CFrame,
}

type CutscenePlan = {
	raidId: string,
	revision: number,
	sequenceStartAt: number,
	openingBlackAt: number,
	openingFadeInAt: number,
	finalFadeOutAt: number,
	restoreAt: number,
	finalFadeInAt: number,
	gameplayAt: number,
	shots: { CarrierShot },
	establishingCFrame: CFrame,
}

type PresentationPhase =
	"Lead"
	| "OpeningFadeOut"
	| "OpeningBlack"
	| "OpeningFadeIn"
	| "Shots"
	| "FinalFadeOut"
	| "RestoreBlack"
	| "FinalFadeIn"

local RAID_CONFIG = GameConfig.RAIDS
local RAID_ATTRIBUTES = RAID_CONFIG.ATTRIBUTES
local RAID_STATES = RAID_CONFIG.STATES
local UFO_CONFIG: UFOConfig = RAID_CONFIG.PRESENTATION.UFO :: any
local UFO_ATTRIBUTES = UFO_CONFIG.ATTRIBUTES
local CUTSCENE = UFO_CONFIG.CUTSCENE
local CUTSCENE_ATTRIBUTES = CUTSCENE.ATTRIBUTES
local localPlayer = Players.LocalPlayer

local ACTION_NAME = "BlockInputDuringRaidCutscene"
local CAMERA_RENDER_STEP_NAME = "RaidCutsceneCamera"
local CAMERA_OWNER = "RaidCutscene"

local RaidCutsceneController = {
	Priority = 95,
}

local playerGui: PlayerGui
local stateRoot: Folder? = nil
local currentPlan: CutscenePlan? = nil
local currentPhase: PresentationPhase? = nil
local presentationGeneration = 0
local lastInvalidRevision = -1
local cameraToken: number? = nil
local visibilityToken: number? = nil
local previousCursorUnlocked = false
local sceneSetup = false
local sceneRestored = false
local renderStepBound = false
local actionBound = false
local lateJoinReveal = false
local stagedTeardownPending = false

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function readNumber(instance: Instance, name: string): number?
	local value = instance:GetAttribute(name)
	return if type(value) == "number" and isFinite(value) then value else nil
end

local function readVector3(instance: Instance, name: string): Vector3?
	local value = instance:GetAttribute(name)
	if typeof(value) ~= "Vector3" then
		return nil
	end
	local vector = value :: Vector3
	if not isFinite(vector.X) or not isFinite(vector.Y) or not isFinite(vector.Z) then
		return nil
	end
	return vector
end

local function validateConfig()
	if
		CUTSCENE.CAMERA_FIELD_OF_VIEW <= 0
		or CUTSCENE.CAMERA_FIELD_OF_VIEW >= 120
		or CUTSCENE.CAMERA_FOCUS_DISTANCE_STUDS <= 0
		or CUTSCENE.CAMERA_TARGET_MIN_DISTANCE_STUDS <= 0
		or CUTSCENE.INSTANCE_WAIT_TIMEOUT_SECONDS <= 0
	then
		error("[RaidCutsceneController] Raid cutscene camera and runtime configuration is invalid", 2)
	end
end

local function readCFrame(instance: Instance, name: string): CFrame?
	local value = instance:GetAttribute(name)
	if typeof(value) ~= "CFrame" then
		return nil
	end
	local cframe = value :: CFrame
	for _, component in { cframe:GetComponents() } do
		if not isFinite(component) then
			return nil
		end
	end
	return cframe
end

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function getCameraTravelSeconds(): number
	return if isStudioFastMode()
		then CUTSCENE.STUDIO_FAST_MODE.CAMERA_TRAVEL_SECONDS
		else CUTSCENE.CAMERA_TRAVEL_SECONDS
end

local function getCancellationFadeSeconds(): number
	return if isStudioFastMode()
		then CUTSCENE.STUDIO_FAST_MODE.FINAL_FADE_IN_SECONDS
		else CUTSCENE.FINAL_FADE_IN_SECONDS
end

local function getOpeningFadeInSeconds(): number
	return if isStudioFastMode()
		then CUTSCENE.STUDIO_FAST_MODE.OPENING_FADE_IN_SECONDS
		else CUTSCENE.OPENING_FADE_IN_SECONDS
end

local function sinkCutsceneInput(
	_actionName: string,
	_inputState: Enum.UserInputState,
	_inputObject: InputObject
): Enum.ContextActionResult
	return Enum.ContextActionResult.Sink
end

local function bindActionLock()
	if actionBound then
		return
	end
	actionBound = true
	ContextActionService:BindActionAtPriority(
		ACTION_NAME,
		sinkCutsceneInput,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.PlayerActions.CharacterForward,
		Enum.PlayerActions.CharacterBackward,
		Enum.PlayerActions.CharacterLeft,
		Enum.PlayerActions.CharacterRight,
		Enum.PlayerActions.CharacterJump,
		Enum.KeyCode.Q,
		Enum.KeyCode.E,
		Enum.KeyCode.F,
		Enum.KeyCode.R,
		Enum.KeyCode.T,
		Enum.KeyCode.V,
		Enum.KeyCode.One,
		Enum.KeyCode.Two,
		Enum.KeyCode.Three,
		Enum.KeyCode.Four,
		Enum.KeyCode.Five,
		Enum.KeyCode.LeftShift,
		Enum.KeyCode.ButtonA,
		Enum.KeyCode.ButtonB,
		Enum.KeyCode.ButtonX,
		Enum.KeyCode.ButtonY,
		Enum.KeyCode.ButtonL1,
		Enum.KeyCode.ButtonL2,
		Enum.KeyCode.ButtonR1,
		Enum.KeyCode.ButtonR2,
		Enum.KeyCode.ButtonL3,
		Enum.KeyCode.ButtonR3,
		Enum.KeyCode.DPadUp,
		Enum.KeyCode.DPadDown,
		Enum.KeyCode.DPadLeft,
		Enum.KeyCode.DPadRight,
		Enum.KeyCode.Thumbstick1,
		Enum.KeyCode.Thumbstick2,
		Enum.UserInputType.MouseButton1,
		Enum.UserInputType.MouseButton2,
		Enum.UserInputType.Touch
	)
end

local function unbindActionLock()
	if not actionBound then
		return
	end
	actionBound = false
	ContextActionService:UnbindAction(ACTION_NAME)
end

local function releaseVisibility()
	local token = visibilityToken
	visibilityToken = nil
	if token ~= nil then
		CinematicVisibilityLease.Release(token)
	end
end

local function restoreScene()
	if not sceneSetup or sceneRestored then
		return
	end
	sceneRestored = true

	local token = cameraToken
	cameraToken = nil
	if token ~= nil then
		CameraModeController.ReleaseCinematicCamera(token, true)
	end
	CameraModeController.SetCursorUnlocked(previousCursorUnlocked)
	SpectateController.SetCinematicSuspended(false)
	HelmetPostProcessingController.SetCinematicSuspended(false)
	releaseVisibility()
end

local function setOverlay(blackAlpha: number, vignetteAlpha: number, transitionSeconds: number, inputBlocked: boolean)
	RaidCutsceneStore.SetState({
		active = true,
		blackAlpha = blackAlpha,
		vignetteAlpha = vignetteAlpha,
		inputBlocked = inputBlocked,
		transitionSeconds = transitionSeconds,
	})
end

local function cleanupPresentation()
	localPlayer:SetAttribute(HUDConfig.BANNER.SHOT_ATTRIBUTE, nil)
	presentationGeneration += 1
	if renderStepBound then
		renderStepBound = false
		RunService:UnbindFromRenderStep(CAMERA_RENDER_STEP_NAME)
	end
	restoreScene()
	releaseVisibility()
	CraftingFlowController.SetCinematicSuspended(false)
	localPlayer:SetAttribute(CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME, false)
	unbindActionLock()
	RaidCutsceneStore.Reset()
	currentPlan = nil
	currentPhase = nil
	cameraToken = nil
	visibilityToken = nil
	sceneSetup = false
	sceneRestored = false
	lateJoinReveal = false
	stagedTeardownPending = false
end

local function cancelPresentation()
	localPlayer:SetAttribute(HUDConfig.BANNER.SHOT_ATTRIBUTE, nil)
	if currentPlan == nil or stagedTeardownPending then
		return
	end
	presentationGeneration += 1
	local generation = presentationGeneration
	if renderStepBound then
		renderStepBound = false
		RunService:UnbindFromRenderStep(CAMERA_RENDER_STEP_NAME)
	end

	if sceneSetup and not sceneRestored then
		stagedTeardownPending = true
		setOverlay(1, 0, 0, true)
		task.spawn(function()
			RunService.RenderStepped:Wait()
			if generation == presentationGeneration then
				restoreScene()
				local fadeSeconds = getCancellationFadeSeconds()
				setOverlay(0, 0, fadeSeconds, true)
				task.delay(fadeSeconds, function()
					if generation == presentationGeneration then
						cleanupPresentation()
					end
				end)
			end
		end)
	else
		cleanupPresentation()
	end
end

local function finishPresentationAfterHitch()
	if currentPlan == nil or stagedTeardownPending then
		return
	end
	if not sceneSetup or sceneRestored then
		cleanupPresentation()
		return
	end

	presentationGeneration += 1
	stagedTeardownPending = true
	local generation = presentationGeneration
	if renderStepBound then
		renderStepBound = false
		RunService:UnbindFromRenderStep(CAMERA_RENDER_STEP_NAME)
	end
	setOverlay(1, 0, 0, true)
	task.spawn(function()
		-- Cover both the camera handoff and the first restored gameplay frame.
		RunService.RenderStepped:Wait()
		if generation ~= presentationGeneration then
			return
		end
		restoreScene()
		RunService.RenderStepped:Wait()
		if generation == presentationGeneration then
			cleanupPresentation()
		end
	end)
end

local function stopPresentationForAuthoritativeState()
	local plan = currentPlan
	if plan ~= nil and Workspace:GetServerTimeNow() >= plan.gameplayAt then
		finishPresentationAfterHitch()
	else
		cancelPresentation()
	end
end

local function ensureSceneSetup(plan: CutscenePlan): boolean
	if sceneSetup then
		return true
	end

	CraftingFlowController.SetCinematicSuspended(true)
	InteractionController.PrepareForCinematic()
	SpectateController.SetCinematicSuspended(true)
	HelmetPostProcessingController.SetCinematicSuspended(true)
	previousCursorUnlocked = CameraModeController.IsCursorUnlocked()
	CameraModeController.SetCursorUnlocked(false)

	local token = CameraModeController.AcquireCinematicCamera(CAMERA_OWNER)
	if token == nil then
		CameraModeController.SetCursorUnlocked(previousCursorUnlocked)
		SpectateController.SetCinematicSuspended(false)
		HelmetPostProcessingController.SetCinematicSuspended(false)
		warn("[RaidCutsceneController] Another camera owner prevented the raid cinematic; failing open")
		return false
	end
	cameraToken = token
	CameraModeController.SetCinematicCamera(token, plan.establishingCFrame, CUTSCENE.CAMERA_FIELD_OF_VIEW)

	local acquired, result = pcall(function(): number
		return CinematicVisibilityLease.Acquire(playerGui)
	end)
	if not acquired then
		CameraModeController.ReleaseCinematicCamera(token, true)
		cameraToken = nil
		CameraModeController.SetCursorUnlocked(previousCursorUnlocked)
		SpectateController.SetCinematicSuspended(false)
		HelmetPostProcessingController.SetCinematicSuspended(false)
		warn(`[RaidCutsceneController] Could not suppress gameplay UI: {tostring(result)}`)
		return false
	end
	visibilityToken = result
	sceneSetup = true
	return true
end

local function getPhase(plan: CutscenePlan, now: number): PresentationPhase?
	if now < plan.sequenceStartAt then
		return "Lead"
	elseif now < plan.openingBlackAt then
		return "OpeningFadeOut"
	elseif now < plan.openingFadeInAt then
		return "OpeningBlack"
	elseif now < plan.shots[1].cameraAt then
		return "OpeningFadeIn"
	elseif now < plan.finalFadeOutAt then
		return "Shots"
	elseif now < plan.restoreAt then
		return "FinalFadeOut"
	elseif now < plan.finalFadeInAt then
		return "RestoreBlack"
	elseif now < plan.gameplayAt then
		return "FinalFadeIn"
	end
	return nil
end

local function applyPhase(plan: CutscenePlan, phase: PresentationPhase, now: number): boolean
	if currentPhase == phase then
		return true
	end
	currentPhase = phase
	local vignetteAlpha = CUTSCENE.VIGNETTE_MAX_TRANSPARENCY

	if phase == "Lead" then
		setOverlay(0, 0, 0, true)
	elseif phase == "OpeningFadeOut" then
		setOverlay(1, 0, math.max(0, plan.openingBlackAt - now), true)
	elseif phase == "OpeningBlack" then
		setOverlay(1, vignetteAlpha, 0, true)
		if not ensureSceneSetup(plan) then
			return false
		end
	elseif phase == "OpeningFadeIn" then
		if not ensureSceneSetup(plan) then
			return false
		end
		setOverlay(0, vignetteAlpha, math.max(0, plan.shots[1].cameraAt - now), true)
	elseif phase == "Shots" then
		if not ensureSceneSetup(plan) then
			return false
		end
		local revealSeconds = if lateJoinReveal
			then math.min(getOpeningFadeInSeconds(), math.max(0, plan.finalFadeOutAt - now))
			else 0
		lateJoinReveal = false
		setOverlay(0, vignetteAlpha, revealSeconds, true)
		-- Presentation-only hook; camera and UFO timing remain owned here.
		localPlayer:SetAttribute(HUDConfig.BANNER.SHOT_ATTRIBUTE, plan.raidId)
	elseif phase == "FinalFadeOut" then
		localPlayer:SetAttribute(HUDConfig.BANNER.SHOT_ATTRIBUTE, nil)
		if not ensureSceneSetup(plan) then
			return false
		end
		setOverlay(1, vignetteAlpha, math.max(0, plan.restoreAt - now), true)
	elseif phase == "RestoreBlack" then
		localPlayer:SetAttribute(HUDConfig.BANNER.SHOT_ATTRIBUTE, nil)
		setOverlay(1, 0, 0, true)
		restoreScene()
	elseif phase == "FinalFadeIn" then
		localPlayer:SetAttribute(HUDConfig.BANNER.SHOT_ATTRIBUTE, nil)
		restoreScene()
		setOverlay(0, 0, math.max(0, plan.gameplayAt - now), true)
	end
	return true
end

local function easeQuintInOut(alpha: number): number
	local bounded = math.clamp(alpha, 0, 1)
	if bounded < 0.5 then
		return 16 * bounded ^ 5
	end
	return 1 - (-2 * bounded + 2) ^ 5 / 2
end

local function updateCamera(plan: CutscenePlan, now: number)
	if not sceneSetup or sceneRestored then
		return
	end
	local token = cameraToken
	if token == nil then
		return
	end
	if localPlayer:GetAttribute("ReducedHudMotion") == true then
		CameraModeController.SetCinematicCamera(token, plan.establishingCFrame, CUTSCENE.CAMERA_FIELD_OF_VIEW)
		return
	end

	local shotIndex = 0
	for index, shot in plan.shots do
		if now >= shot.cameraAt then
			shotIndex = index
		else
			break
		end
	end

	local cameraCFrame = plan.establishingCFrame
	if shotIndex > 0 then
		local shot = plan.shots[shotIndex]
		local startCFrame = if shotIndex == 1 then plan.establishingCFrame else plan.shots[shotIndex - 1].targetCFrame
		local travelSeconds = getCameraTravelSeconds()
		local alpha = if travelSeconds > 0 then (now - shot.cameraAt) / travelSeconds else 1
		cameraCFrame = startCFrame:Lerp(shot.targetCFrame, easeQuintInOut(alpha))
	end
	-- This allocation is limited to an active cinematic and is required for smooth full-CFrame camera travel.
	CameraModeController.SetCinematicCamera(token, cameraCFrame, CUTSCENE.CAMERA_FIELD_OF_VIEW)
end

local function updatePresentation()
	local plan = currentPlan
	if plan == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now >= plan.gameplayAt then
		finishPresentationAfterHitch()
		return
	end
	local phase = getPhase(plan, now)
	if phase == nil or not applyPhase(plan, phase, now) then
		cleanupPresentation()
		return
	end
	updateCamera(plan, now)
end

local function bindRenderStep()
	if renderStepBound then
		return
	end
	renderStepBound = true
	RunService:BindToRenderStep(CAMERA_RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 5, updatePresentation)
end

local function buildPlan(root: Folder): CutscenePlan?
	local raidId = root:GetAttribute(CUTSCENE_ATTRIBUTES.RAID_ID)
	local revision = readNumber(root, CUTSCENE_ATTRIBUTES.REVISION)
	local sequenceStartAt = readNumber(root, CUTSCENE_ATTRIBUTES.SEQUENCE_START_AT)
	local openingBlackAt = readNumber(root, CUTSCENE_ATTRIBUTES.OPENING_BLACK_AT)
	local openingFadeInAt = readNumber(root, CUTSCENE_ATTRIBUTES.OPENING_FADE_IN_AT)
	local finalFadeOutAt = readNumber(root, CUTSCENE_ATTRIBUTES.FINAL_FADE_OUT_AT)
	local restoreAt = readNumber(root, CUTSCENE_ATTRIBUTES.RESTORE_AT)
	local finalFadeInAt = readNumber(root, CUTSCENE_ATTRIBUTES.FINAL_FADE_IN_AT)
	local gameplayAt = readNumber(root, CUTSCENE_ATTRIBUTES.GAMEPLAY_AT)
	local carrierCount = readNumber(root, CUTSCENE_ATTRIBUTES.CARRIER_COUNT)
	if
		type(raidId) ~= "string"
		or raidId == ""
		or revision == nil
		or revision < 1
		or revision % 1 ~= 0
		or sequenceStartAt == nil
		or openingBlackAt == nil
		or openingFadeInAt == nil
		or finalFadeOutAt == nil
		or restoreAt == nil
		or finalFadeInAt == nil
		or gameplayAt == nil
		or carrierCount == nil
		or carrierCount < 1
		or carrierCount > UFO_CONFIG.MAX_CARRIERS
		or carrierCount % 1 ~= 0
		or not (sequenceStartAt <= openingBlackAt and openingBlackAt <= openingFadeInAt and openingFadeInAt < finalFadeOutAt and finalFadeOutAt <= restoreAt and restoreAt <= finalFadeInAt and finalFadeInAt < gameplayAt)
		or gameplayAt - sequenceStartAt > RAID_CONFIG.FAILSAFE_SECONDS
	then
		return nil
	end

	local shots: { CarrierShot } = {}
	local seenDirections: { [number]: boolean } = {}
	for _, child in root:GetChildren() do
		if not child:IsA("Folder") or child:GetAttribute(UFO_CONFIG.OWNED_ATTRIBUTE_NAME) ~= true then
			continue
		end
		if child:GetAttribute(UFO_ATTRIBUTES.RAID_ID) ~= raidId then
			continue
		end
		local directionIndex = readNumber(child, UFO_ATTRIBUTES.DIRECTION_INDEX)
		local cameraAt = readNumber(child, UFO_ATTRIBUTES.CAMERA_AT)
		local entryAt = readNumber(child, UFO_ATTRIBUTES.ENTRY_AT)
		local cameraCFrame = readCFrame(child, UFO_ATTRIBUTES.CAMERA_CFRAME)
		local cameraTarget = readVector3(child, UFO_ATTRIBUTES.CAMERA_TARGET)
		local carrierRevision = readNumber(child, UFO_ATTRIBUTES.REVISION)
		if
			directionIndex == nil
			or directionIndex < 1
			or directionIndex > carrierCount
			or directionIndex % 1 ~= 0
			or seenDirections[directionIndex]
			or cameraAt == nil
			or entryAt == nil
			or cameraCFrame == nil
			or cameraTarget == nil
			or carrierRevision == nil
			or carrierRevision < 1
			or cameraAt < openingFadeInAt
			or entryAt < cameraAt
			or entryAt > finalFadeOutAt
			or (cameraTarget - cameraCFrame.Position).Magnitude < CUTSCENE.CAMERA_TARGET_MIN_DISTANCE_STUDS
		then
			return nil
		end
		seenDirections[directionIndex] = true
		table.insert(shots, {
			directionIndex = directionIndex,
			cameraAt = cameraAt,
			entryAt = entryAt,
			cameraCFrame = cameraCFrame,
			cameraTarget = cameraTarget,
			targetCFrame = CFrame.lookAt(cameraCFrame.Position, cameraTarget),
		})
	end
	if #shots ~= carrierCount then
		return nil
	end
	table.sort(shots, function(a: CarrierShot, b: CarrierShot): boolean
		return a.directionIndex < b.directionIndex
	end)
	for index, shot in shots do
		if shot.directionIndex ~= index or (index > 1 and shot.cameraAt <= shots[index - 1].cameraAt) then
			return nil
		end
	end

	local firstShot = shots[1]
	local targetCenter = Vector3.zero
	for _, shot in shots do
		targetCenter += shot.cameraTarget
	end
	targetCenter /= #shots
	local targetRadius = 0
	for _, shot in shots do
		targetRadius = math.max(targetRadius, (shot.cameraTarget - targetCenter).Magnitude)
	end
	local configuredWorldOffset = firstShot.targetCFrame:VectorToWorldSpace(CUTSCENE.ESTABLISHING_CAMERA_LOCAL_OFFSET)
	local establishingPosition = targetCenter + configuredWorldOffset + firstShot.targetCFrame.ZVector * targetRadius
	return {
		raidId = raidId,
		revision = revision,
		sequenceStartAt = sequenceStartAt,
		openingBlackAt = openingBlackAt,
		openingFadeInAt = openingFadeInAt,
		finalFadeOutAt = finalFadeOutAt,
		restoreAt = restoreAt,
		finalFadeInAt = finalFadeInAt,
		gameplayAt = gameplayAt,
		shots = shots,
		establishingCFrame = CFrame.lookAt(establishingPosition, targetCenter),
	}
end

local function beginPlan(plan: CutscenePlan)
	if currentPlan ~= nil then
		cleanupPresentation()
	end
	local now = Workspace:GetServerTimeNow()
	if now >= plan.gameplayAt then
		return
	end
	presentationGeneration += 1
	currentPlan = plan
	currentPhase = nil
	sceneSetup = false
	sceneRestored = false
	lateJoinReveal = now >= plan.shots[1].cameraAt and now < plan.finalFadeOutAt
	localPlayer:SetAttribute(CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME, true)
	bindActionLock()
	if now >= plan.openingBlackAt then
		local vignetteAlpha = if now < plan.restoreAt then CUTSCENE.VIGNETTE_MAX_TRANSPARENCY else 0
		setOverlay(1, vignetteAlpha, 0, true)
		local generation = presentationGeneration
		task.spawn(function()
			RunService.RenderStepped:Wait()
			if generation ~= presentationGeneration or currentPlan ~= plan then
				return
			end
			local setupAt = Workspace:GetServerTimeNow()
			if setupAt >= plan.gameplayAt then
				cleanupPresentation()
				return
			end
			if setupAt < plan.restoreAt and not ensureSceneSetup(plan) then
				cleanupPresentation()
				return
			end
			updateCamera(plan, setupAt)
			RunService.RenderStepped:Wait()
			if generation == presentationGeneration and currentPlan == plan then
				bindRenderStep()
				updatePresentation()
			end
		end)
	else
		setOverlay(0, 0, 0, true)
		bindRenderStep()
		updatePresentation()
	end
end

local function reconcilePlan()
	local root = stateRoot
	if root == nil then
		return
	end
	if
		root:GetAttribute(CUTSCENE_ATTRIBUTES.ACTIVE) ~= true
		or Workspace:GetAttribute(RAID_ATTRIBUTES.STATE) ~= RAID_STATES.CINEMATIC
		or localPlayer:GetAttribute("RunParticipant") ~= true
	then
		stopPresentationForAuthoritativeState()
		return
	end

	local revision = readNumber(root, CUTSCENE_ATTRIBUTES.REVISION)
	if revision == nil or revision < 1 or revision % 1 ~= 0 then
		stopPresentationForAuthoritativeState()
		return
	end
	local activePlan = currentPlan
	if activePlan ~= nil and activePlan.revision == revision then
		return
	end
	local plan = buildPlan(root)
	if plan == nil then
		if lastInvalidRevision ~= revision then
			lastInvalidRevision = revision
			warn(`[RaidCutsceneController] Ignoring malformed raid cutscene revision {revision}; failing open`)
		end
		stopPresentationForAuthoritativeState()
		return
	end
	beginPlan(plan)
end

function RaidCutsceneController.Init()
	validateConfig()
	playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	localPlayer:SetAttribute(CUTSCENE.LOCAL_ACTIVE_ATTRIBUTE_NAME, false)
	RaidCutsceneStore.Reset()

	local runtime = Workspace:WaitForChild(UFO_CONFIG.RUNTIME_FOLDER_NAME, CUTSCENE.INSTANCE_WAIT_TIMEOUT_SECONDS)
	local root = if runtime
		then runtime:WaitForChild(UFO_CONFIG.STATE_FOLDER_NAME, CUTSCENE.INSTANCE_WAIT_TIMEOUT_SECONDS)
		else nil
	if root == nil or not root:IsA("Folder") then
		warn("[RaidCutsceneController] Missing raid UFO state root; cinematic presentation is disabled")
		return
	end
	stateRoot = root
	root:GetAttributeChangedSignal(CUTSCENE_ATTRIBUTES.ACTIVE):Connect(function()
		if root:GetAttribute(CUTSCENE_ATTRIBUTES.ACTIVE) ~= true then
			stopPresentationForAuthoritativeState()
		end
	end)
	root:GetAttributeChangedSignal(CUTSCENE_ATTRIBUTES.REVISION):Connect(reconcilePlan)
	Workspace:GetAttributeChangedSignal(RAID_ATTRIBUTES.PRESENTATION_REVISION):Connect(function()
		if Workspace:GetAttribute(RAID_ATTRIBUTES.STATE) == RAID_STATES.CINEMATIC then
			reconcilePlan()
		else
			stopPresentationForAuthoritativeState()
		end
	end)
	Workspace:GetAttributeChangedSignal(RAID_ATTRIBUTES.STATE):Connect(function()
		if Workspace:GetAttribute(RAID_ATTRIBUTES.STATE) ~= RAID_STATES.CINEMATIC then
			stopPresentationForAuthoritativeState()
		end
	end)
	local function watchCarrier(child: Instance)
		if not child:IsA("Folder") then
			return
		end
		child:GetAttributeChangedSignal(UFO_ATTRIBUTES.REVISION):Connect(reconcilePlan)
		task.defer(reconcilePlan)
	end
	for _, child in root:GetChildren() do
		watchCarrier(child)
	end
	root.ChildAdded:Connect(watchCarrier)
	root.ChildRemoved:Connect(function()
		task.defer(reconcilePlan)
	end)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(function()
		if localPlayer:GetAttribute("RunParticipant") == true then
			reconcilePlan()
		else
			stopPresentationForAuthoritativeState()
		end
	end)
	task.defer(reconcilePlan)
end

return RaidCutsceneController
