--!strict

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local FirstContactPresentationRules = require(ReplicatedStorage.Shared.Modules.FirstContactPresentationRules)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local CameraModeController = require(script.Parent.CameraModeController)
local HelmetPostProcessingController = require(script.Parent.HelmetPostProcessingController)

local FirstContactPresentationController = {
	Priority = 73,
}

local localPlayer = Players.LocalPlayer
local CONFIG = GameConfig.RAIDS.FIRST_CONTACT
local ATTRIBUTES = CONFIG.ATTRIBUTES
local PRESENTATION = CONFIG.PRESENTATION
local AUDIO = GameConfig.AUDIO.ONBOARDING_V2
local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL

local lastEventRevision = -1
local activeSilhouette: Model? = nil
local silhouetteTweens: { Tween } = {}
local silhouetteRevision = 0
-- Terrain or the flat ground plates (GroundQuery), synced before each ray.
local terrainRaycastParams = GroundQuery.GroundRaycastParams()
terrainRaycastParams.IgnoreWater = false

local function resolveAssetId(assetId: string): string
	if assetId == "" or string.find(assetId, "rbxassetid://", 1, true) == 1 then
		return assetId
	end
	return `rbxassetid://{assetId}`
end

local function validateAudioConfiguration()
	local missing: { string } = {}
	for name, definition in
		{
			MOTION_PING = AUDIO.MOTION_PING,
			RADIO_INTERFERENCE = AUDIO.RADIO_INTERFERENCE,
			ALIEN_SCREECH = AUDIO.ALIEN_SCREECH,
		}
	do
		if type(definition.assetId) ~= "string" or definition.assetId == "" then
			table.insert(missing, name)
		end
	end
	if #missing > 0 then
		warn(
			`[FirstContactPresentationController] Missing owned Onboarding V2 audio assets: {table.concat(missing, ", ")}`
		)
	end
end

local function preloadFirstContactAudio()
	local sounds: { Sound } = {}
	for _, definition in { AUDIO.MOTION_PING, AUDIO.RADIO_INTERFERENCE, AUDIO.ALIEN_SCREECH } do
		local assetId = resolveAssetId(definition.assetId)
		if assetId ~= "" then
			local sound = Instance.new("Sound")
			sound.SoundId = assetId
			table.insert(sounds, sound)
		end
	end
	if #sounds > 0 then
		local loaded, message = pcall(function()
			ContentProvider:PreloadAsync(sounds)
		end)
		if not loaded then
			warn(`[FirstContactPresentationController] Audio preload failed: {message}`)
		end
	end
	for _, sound in sounds do
		sound:Destroy()
	end
end

local function playSpatialSound(definition: any, position: Vector3)
	local assetId = resolveAssetId(definition.assetId)
	if assetId == "" then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "FirstContactAudioAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CastShadow = false
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Transparency = 1
	anchor.Position = position
	anchor.Parent = Workspace

	local sound = Instance.new("Sound")
	sound.Name = "FirstContactAudio"
	sound.SoundId = assetId
	sound.Volume = definition.volume
	sound.Looped = definition.looped
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = AUDIO.ROLL_OFF_MIN_DISTANCE_STUDS
	sound.RollOffMaxDistance = AUDIO.ROLL_OFF_MAX_DISTANCE_STUDS
	sound.Parent = anchor
	sound.Ended:Once(function()
		anchor:Destroy()
	end)
	sound:Play()
	task.delay(AUDIO.SOUND_CLEANUP_SECONDS, function()
		if anchor.Parent ~= nil then
			anchor:Destroy()
		end
	end)
end

local function destroySilhouette()
	silhouetteRevision += 1
	for _, tween in silhouetteTweens do
		tween:Cancel()
	end
	table.clear(silhouetteTweens)
	local model = activeSilhouette
	activeSilhouette = nil
	if model ~= nil then
		model:Destroy()
	end
end

local function addSilhouettePart(
	model: Model,
	name: string,
	size: Vector3,
	localCFrame: CFrame,
	startCFrame: CFrame,
	middleCFrame: CFrame,
	endCFrame: CFrame
)
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = true
	part.Color = PRESENTATION.SILHOUETTE_COLOR
	part.Material = Enum.Material.SmoothPlastic
	part.Size = size
	part.CFrame = startCFrame * localCFrame
	part.Parent = model
	local halfDuration = PRESENTATION.SILHOUETTE_CROSS_SECONDS * 0.5
	local firstTween = TweenService:Create(
		part,
		TweenInfo.new(halfDuration, Enum.EasingStyle.Linear),
		{ CFrame = middleCFrame * localCFrame }
	)
	local secondTween = TweenService:Create(
		part,
		TweenInfo.new(halfDuration, Enum.EasingStyle.Linear),
		{ CFrame = endCFrame * localCFrame }
	)
	table.insert(silhouetteTweens, firstTween)
	table.insert(silhouetteTweens, secondTween)
	firstTween.Completed:Once(function(playbackState: Enum.PlaybackState)
		if playbackState == Enum.PlaybackState.Completed and model == activeSilhouette then
			secondTween:Play()
		end
	end)
	firstTween:Play()
end

local function projectToTerrain(position: Vector3): Vector3
	local origin = position + Vector3.yAxis * CONFIG.GROUND_RAY_HEIGHT_STUDS
	local result = Workspace:Raycast(
		origin,
		-Vector3.yAxis * CONFIG.GROUND_RAY_DEPTH_STUDS,
		GroundQuery.SyncGroundRaycastParams(terrainRaycastParams)
	)
	return if result ~= nil then result.Position + Vector3.yAxis * CONFIG.SILHOUETTE_GROUND_OFFSET_STUDS else position
end

local function spawnSilhouette(targetPosition: Vector3, eventRevision: number)
	destroySilhouette()
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local generator = if gameMap ~= nil then gameMap:FindFirstChild("GeneratorMarker") else nil
	local center = if generator ~= nil and generator:IsA("BasePart")
		then generator.Position
		else targetPosition - Vector3.zAxis
	local radial = Vector3.new(targetPosition.X - center.X, 0, targetPosition.Z - center.Z)
	if radial.Magnitude < 0.01 then
		radial = Vector3.zAxis
	end
	local tangent = Vector3.yAxis:Cross(radial.Unit)
	if eventRevision % 2 == 0 then
		tangent = -tangent
	end
	local halfDistance = PRESENTATION.SILHOUETTE_CROSS_DISTANCE_STUDS * 0.5
	local startPosition = projectToTerrain(targetPosition - tangent * halfDistance)
	local middlePosition = projectToTerrain(targetPosition)
	local endPosition = projectToTerrain(targetPosition + tangent * halfDistance)
	local startCFrame = CFrame.lookAt(startPosition, startPosition + tangent)
	local middleCFrame = CFrame.lookAt(middlePosition, middlePosition + tangent)
	local endCFrame = CFrame.lookAt(endPosition, endPosition + tangent)
	local scale = PRESENTATION.SILHOUETTE_HEIGHT_STUDS / 7

	local model = Instance.new("Model")
	model.Name = "FirstContactSilhouette"
	model:SetAttribute("ClientPresentationOnly", true)
	model.Parent = Workspace
	activeSilhouette = model
	addSilhouettePart(
		model,
		"Torso",
		Vector3.new(1.55, 3.1, 0.7) * scale,
		CFrame.new(0, 4.25, 0),
		startCFrame,
		middleCFrame,
		endCFrame
	)
	addSilhouettePart(
		model,
		"Head",
		Vector3.new(1.25, 1.4, 0.9) * scale,
		CFrame.new(0, 6.45, 0),
		startCFrame,
		middleCFrame,
		endCFrame
	)
	addSilhouettePart(
		model,
		"LeftArm",
		Vector3.new(0.42, 3.2, 0.5) * scale,
		CFrame.new(-1.08, 4.1, 0) * CFrame.Angles(0, 0, math.rad(-10)),
		startCFrame,
		middleCFrame,
		endCFrame
	)
	addSilhouettePart(
		model,
		"RightArm",
		Vector3.new(0.42, 3.2, 0.5) * scale,
		CFrame.new(1.08, 4.1, 0) * CFrame.Angles(0, 0, math.rad(10)),
		startCFrame,
		middleCFrame,
		endCFrame
	)
	addSilhouettePart(
		model,
		"LeftLeg",
		Vector3.new(0.52, 3, 0.58) * scale,
		CFrame.new(-0.46, 1.55, 0),
		startCFrame,
		middleCFrame,
		endCFrame
	)
	addSilhouettePart(
		model,
		"RightLeg",
		Vector3.new(0.52, 3, 0.58) * scale,
		CFrame.new(0.46, 1.55, 0),
		startCFrame,
		middleCFrame,
		endCFrame
	)

	local token = silhouetteRevision
	task.delay(PRESENTATION.SILHOUETTE_CROSS_SECONDS, function()
		if token == silhouetteRevision then
			destroySilhouette()
		end
	end)
end

local function cameraMomentsEnabled(): boolean
	return localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) ~= false
		and localPlayer:GetAttribute(TUTORIAL.CLIENT_AUTOMATIC_ENTRY_ATTRIBUTE_NAME) == true
		and localPlayer:GetAttribute(TUTORIAL.CLIENT_STATUS_ATTRIBUTE_NAME) == FoundationNetwork.TutorialStatus.Active
		and localPlayer:GetAttribute(TUTORIAL.CLIENT_REPLAYING_ATTRIBUTE_NAME) ~= true
end

local function handlePreludeEvent()
	local revisionValue = Workspace:GetAttribute(ATTRIBUTES.EVENT_REVISION)
	if type(revisionValue) ~= "number" then
		return
	end
	local revision = math.floor(revisionValue)
	if revision == lastEventRevision then
		return
	end

	local eventId = Workspace:GetAttribute(ATTRIBUTES.EVENT_ID)
	local eventAt = Workspace:GetAttribute(ATTRIBUTES.EVENT_AT)
	local targetPosition = Workspace:GetAttribute(ATTRIBUTES.TARGET_POSITION)
	if
		type(eventId) ~= "string"
		or eventId == ""
		or type(eventAt) ~= "number"
		or typeof(targetPosition) ~= "Vector3"
		or eventAt <= 0
	then
		return
	end

	local state = Workspace:GetAttribute(ATTRIBUTES.PRELUDE_STATE)
	if type(state) ~= "string" or (state ~= CONFIG.STATES.ACTIVE and state ~= CONFIG.STATES.COMPLETE) then
		-- State and payload attributes can arrive in separate replication batches.
		-- Leave the revision pending so the state-change listener can retry it.
		return
	end
	-- Once the presentation state is valid, consume even a stale revision so
	-- unrelated attribute changes cannot replay it after a rejoin.
	lastEventRevision = revision
	local ageSeconds = Workspace:GetServerTimeNow() - eventAt
	if
		not FirstContactPresentationRules.ShouldAcceptEvent(
			state,
			CONFIG.STATES.ACTIVE,
			CONFIG.STATES.COMPLETE,
			ageSeconds,
			CONFIG.STALE_EVENT_SECONDS
		)
	then
		return
	end

	if eventId == "AlienScreech" then
		playSpatialSound(AUDIO.ALIEN_SCREECH, targetPosition)
	elseif eventId == "RadioInterference" then
		playSpatialSound(AUDIO.MOTION_PING, targetPosition)
		playSpatialSound(AUDIO.RADIO_INTERFERENCE, targetPosition)
		HelmetPostProcessingController.PulseInterference(
			PRESENTATION.INTERFERENCE_STRENGTH,
			PRESENTATION.INTERFERENCE_SECONDS
		)
	elseif eventId == "Silhouette" then
		spawnSilhouette(targetPosition, revision)
	end
end

local function findShieldFocus(gameMap: Instance, generator: BasePart): Vector3
	local onboardingSet = gameMap:FindFirstChild(CONFIG.ONBOARDING_SET_NAME)
	local focus = if onboardingSet ~= nil
		then onboardingSet:FindFirstChild(GameConfig.ONBOARDING_CAMP.SHIELD_FOCUS_NAME, true)
		else nil
	return if focus ~= nil and focus:IsA("BasePart") then focus.Position else generator.Position
end

function FirstContactPresentationController.Init()
	validateAudioConfiguration()
	task.spawn(preloadFirstContactAudio)
	localPlayer:GetAttributeChangedSignal(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME):Connect(function()
		if localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) == false then
			CameraModeController.CancelFocusMoment("ShieldRestoration")
		end
	end)
	Workspace:GetAttributeChangedSignal(ATTRIBUTES.EVENT_REVISION):Connect(function()
		-- Attribute replication can dispatch change signals before the rest of the
		-- batch is readable. Defer one scheduler turn before reading the payload.
		task.defer(handlePreludeEvent)
	end)
	Workspace:GetAttributeChangedSignal(ATTRIBUTES.PRELUDE_STATE):Connect(function()
		local state = Workspace:GetAttribute(ATTRIBUTES.PRELUDE_STATE)
		if state == CONFIG.STATES.CANCELLED then
			destroySilhouette()
			CameraModeController.CancelFocusMoment("FirstContactSilhouette")
		elseif state == CONFIG.STATES.ACTIVE or state == CONFIG.STATES.COMPLETE then
			task.defer(handlePreludeEvent)
		end
	end)
	task.defer(handlePreludeEvent)
end

function FirstContactPresentationController.Start()
	local gameMap = Workspace:WaitForChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local generator = gameMap:WaitForChild("GeneratorMarker") :: BasePart
	local startupAttribute = GameConfig.GENERATOR.VISUALS.STARTUP_POWER_RESTORED_ATTRIBUTE_NAME
	generator:GetAttributeChangedSignal(startupAttribute):Connect(function()
		if generator:GetAttribute(startupAttribute) == true and cameraMomentsEnabled() then
			CameraModeController.TryFocusMoment(
				"ShieldRestoration",
				findShieldFocus(gameMap, generator),
				PRESENTATION.SHIELD_FOCUS_SECONDS
			)
		end
	end)
end

return FirstContactPresentationController
