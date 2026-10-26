--!strict

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShieldCollapseRules = require(ReplicatedStorage.Shared.Modules.ShieldCollapseRules)
local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)

local CONFIG = GameConfig.GENERATOR.PRESENTATION.SHIELD_COLLAPSE
local SOUND = CONFIG.SOUND
local VISUALS = GameConfig.GENERATOR.VISUALS
local GAME_MAP_NAME = GameConfig.RAIDS.GAME_MAP_NAME
local ShieldPowerFxController = { Priority = 75 }

local started = false
local gameMap: Instance? = nil
local marker: BasePart? = nil
local previousActive: unknown = nil
local markerConnection: RBXScriptConnection? = nil
local mapConnections: { RBXScriptConnection } = {}
local collapseHandle: VFXEmit.Handle? = nil
local soundTemplate: Sound? = nil
local soundAnchor: Attachment? = nil
local warnedKeys: { [string]: boolean } = {}

local function warnOnce(key: string, message: string): ()
	if warnedKeys[key] then
		return
	end
	warnedKeys[key] = true
	warn(`[ShieldPowerFxController] {message}`)
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector(value: unknown): boolean
	return typeof(value) == "Vector3" and isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)
end

local function stopCollapse(): ()
	local handle = collapseHandle
	collapseHandle = nil
	if handle then
		handle:stop()
	end
end

local function stopCollapseSound(): ()
	local anchor = soundAnchor
	soundAnchor = nil
	if anchor then
		anchor:Destroy()
	end
end

local function playCollapseSound(center: Vector3, scale: number): ()
	stopCollapseSound()
	local template = soundTemplate
	if not template then
		return
	end
	-- A Workspace anchor puts the sound in AudioMixer's SFX group, so the player's volume applies.
	local anchor = Instance.new("Attachment")
	anchor.Name = SOUND.RUNTIME_ANCHOR_NAME
	anchor.Position = center
	local sound = template:Clone()
	sound.RollOffMinDistance = SOUND.ROLL_OFF_MIN_DISTANCE_STUDS * scale
	sound.Parent = anchor
	anchor.Parent = Workspace.Terrain
	soundAnchor = anchor
	task.delay(SOUND.START_DELAY_SECONDS, function(): ()
		if soundAnchor == anchor then
			sound:Play()
		end
	end)
	task.delay(SOUND.CLEANUP_SECONDS, function(): ()
		if soundAnchor == anchor then
			stopCollapseSound()
		end
	end)
end

local function prepareSound(): ()
	if SOUND.ASSET_ID == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = SOUND.RUNTIME_SOUND_NAME
	sound.SoundId = SOUND.ASSET_ID
	sound.Volume = SOUND.VOLUME
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = SOUND.ROLL_OFF_MIN_DISTANCE_STUDS
	sound.RollOffMaxDistance = SOUND.ROLL_OFF_MAX_DISTANCE_STUDS
	soundTemplate = sound
	task.spawn(function(): ()
		local loaded, message = pcall(ContentProvider.PreloadAsync, ContentProvider, { sound })
		if not loaded then
			warnOnce("SoundPreload", `Shield collapse sound preload failed: {message}`)
		end
	end)
end

local function playCollapse(boundMarker: BasePart): ()
	stopCollapse()
	local assets = ReplicatedStorage.Shared:FindFirstChild("Assets")
	local vfx = if assets then assets:FindFirstChild("VFX") else nil
	local template = if vfx then vfx:FindFirstChild(CONFIG.TEMPLATE_NAME) else nil
	if not template or not template:IsA("Model") or not template.PrimaryPart then
		warnOnce(
			"Template",
			`Missing ShieldCollapse Model with PrimaryPart at Shared.Assets.VFX.{CONFIG.TEMPLATE_NAME}`
		)
		return
	end
	local scale = ShieldCollapseRules.ResolveScale(
		boundMarker:GetAttribute("ShieldRadius"),
		template:GetAttribute(CONFIG.REFERENCE_RADIUS_ATTRIBUTE),
		CONFIG.MIN_SCALE,
		CONFIG.MAX_SCALE
	)
	if scale == nil then
		return
	end
	local centerValue = boundMarker:GetAttribute("ShieldCenter")
	local center = if isFiniteVector(centerValue) then centerValue :: Vector3 else boundMarker.Position
	if not isFiniteVector(center) then
		return
	end

	local prepared = template:Clone()
	local playedHandle: VFXEmit.Handle? = nil
	local succeeded, playError = pcall(function(): VFXEmit.Handle
		prepared:ScaleTo(prepared:GetScale() * scale)
		prepared:PivotTo(CFrame.new(center))
		local root = prepared.PrimaryPart
		local parent = boundMarker.Parent
		local generator = if parent then parent:FindFirstChild(VISUALS.RUNTIME_MODEL_NAME) else nil
		if root and generator and generator:IsA("Model") then
			local core = generator:FindFirstChild(CONFIG.CORE_PART_NAME, true)
			local coreAttachment = root:FindFirstChild(CONFIG.CORE_ATTACHMENT_NAME)
			if core and core:IsA("BasePart") and coreAttachment and coreAttachment:IsA("Attachment") then
				local pivot = generator:GetPivot()
				local outward = ShieldCollapseRules.ResolveOutward(
					core.Position,
					pivot.Position,
					pivot.LookVector,
					CONFIG.MIN_CORE_OFFSET_STUDS
				)
				coreAttachment.WorldCFrame = CFrame.fromMatrix(core.Position, outward, Vector3.yAxis)
			end
			local vent = root:FindFirstChild(CONFIG.VENT_ATTACHMENT_NAME)
			if vent and vent:IsA("Attachment") then
				local bounds, size = generator:GetBoundingBox()
				vent.WorldPosition = bounds:PointToWorldSpace(Vector3.new(0, size.Y / 2, 0))
			end
		end
		local handle = VFXEmit.play(prepared, prepared:GetPivot(), {
			onDone = function(): ()
				if collapseHandle == playedHandle then
					collapseHandle = nil
				end
			end,
		})
		playedHandle = handle
		return handle
	end)
	prepared:Destroy()
	local handle = playedHandle
	if succeeded and handle then
		if not handle.finished then
			collapseHandle = handle
		end
		playCollapseSound(center, scale)
	else
		warnOnce("Play", `Shield collapse could not play: {playError}`)
	end
end

local function bindMarker(nextMarker: BasePart?): ()
	if marker == nextMarker then
		return
	end
	if markerConnection then
		markerConnection:Disconnect()
		markerConnection = nil
	end
	-- A playing collapse is left alone: it does not need the marker and removes itself.
	marker = nextMarker
	-- First load and every streaming return establish a baseline, never an edge.
	previousActive = if nextMarker then nextMarker:GetAttribute("IsActive") else nil
	if not nextMarker then
		return
	end
	markerConnection = nextMarker:GetAttributeChangedSignal("IsActive"):Connect(function(): ()
		if marker ~= nextMarker or nextMarker.Parent ~= gameMap or not gameMap or gameMap.Parent ~= Workspace then
			return
		end
		local current = nextMarker:GetAttribute("IsActive")
		local shouldPlay = ShieldCollapseRules.ShouldPlay(
			previousActive,
			current,
			nextMarker:GetAttribute(VISUALS.STARTUP_POWER_RESTORED_ATTRIBUTE_NAME)
		)
		previousActive = current
		if shouldPlay then
			playCollapse(nextMarker)
		end
	end)
end

local function refreshMarker(): ()
	local candidate = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
	bindMarker(if candidate and candidate:IsA("BasePart") then candidate else nil)
end

local function bindGameMap(nextMap: Instance?): ()
	if gameMap == nextMap then
		return
	end
	for _, connection in mapConnections do
		connection:Disconnect()
	end
	table.clear(mapConnections)
	bindMarker(nil)
	gameMap = nextMap
	if not nextMap then
		return
	end
	table.insert(
		mapConnections,
		nextMap.ChildAdded:Connect(function(child: Instance): ()
			if gameMap == nextMap and child.Name == "GeneratorMarker" then
				refreshMarker()
			end
		end)
	)
	table.insert(
		mapConnections,
		nextMap.ChildRemoved:Connect(function(child: Instance): ()
			if gameMap == nextMap and child == marker then
				refreshMarker()
			end
		end)
	)
	refreshMarker()
end

local function refreshGameMap(): ()
	bindGameMap(Workspace:FindFirstChild(GAME_MAP_NAME))
end

function ShieldPowerFxController.Start(): ()
	if started then
		return
	end
	started = true
	prepareSound()
	Workspace.ChildAdded:Connect(function(child: Instance): ()
		if child.Name == GAME_MAP_NAME then
			refreshGameMap()
		end
	end)
	Workspace.ChildRemoved:Connect(function(child: Instance): ()
		if child == gameMap then
			refreshGameMap()
		end
	end)
	refreshGameMap()
end

return ShieldPowerFxController
