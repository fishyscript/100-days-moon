--!strict

-- Meteor shower effects (docs/specs/exploration-content.md, "Meteor shower"). Cosmetic only: the
-- server (MeteorShowerSystem) owns the timing, landing points, damage and nodes. Each meteor is a
-- Folder under Workspace.Runtime.MeteorShower, added 2 s before its impact, with the ground
-- position and normal, the facing, the impact time (server time) and the damage radius.
--
-- For each one this draws a ground ring of the damage radius with a fill that grows to the
-- impact and a falling whistle, plays the meteor effect (PRESENTATION.TEMPLATE_NAME, recoloured by
-- TINT_BLEND) through VFXEmit (which scales particles for Performance Mode), and at the impact
-- plays the reused raid impact cue and a camera kick for a nearby player. Meteor nodes get a
-- small glow, off in Performance Mode.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local VFXEmit = require(ReplicatedStorage.Shared.Modules.VFXEmit)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local CameraModeController = require(script.Parent.CameraModeController)

type Meteor = {
	parts: { BasePart },
	cancelled: boolean,
}

local CONFIG = GameConfig.METEOR
local STATE = CONFIG.STATE
local PRESENTATION = CONFIG.PRESENTATION
local NODES = CONFIG.NODES
local NOTICE = CONFIG.NOTICE
local TINT_HUE, TINT_SATURATION = PRESENTATION.TINT_COLOR:ToHSV()

local MeteorShowerController = {}

local started = false
local meteors: { [Instance]: Meteor } = {}
local ringFolder: Folder? = nil
local tintedTemplate: Instance? = nil
local templateImpactTime = 0
local templateResolved = false
local warned: { [string]: boolean } = {}

local function warnOnce(key: string, message: string): ()
	if warned[key] then
		return
	end
	warned[key] = true
	warn(`[MeteorShowerController] {message}`)
end

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isFiniteVector(value: any): boolean
	return typeof(value) == "Vector3" and isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)
end

-- Keeps a colour's brightness and moves it toward the meteor hue.
local function tintColor(color: Color3): Color3
	local _, saturation, value = color:ToHSV()
	local target = Color3.fromHSV(TINT_HUE, math.max(saturation, TINT_SATURATION), value)
	return color:Lerp(target, PRESENTATION.TINT_BLEND)
end

local function tintSequence(sequence: ColorSequence): ColorSequence
	local keypoints: { ColorSequenceKeypoint } = {}
	for _, keypoint in sequence.Keypoints do
		table.insert(keypoints, ColorSequenceKeypoint.new(keypoint.Time, tintColor(keypoint.Value)))
	end
	return ColorSequence.new(keypoints)
end

-- The raid landing template, recoloured once and kept unparented; VFXEmit clones it per meteor.
local function getTemplate(): (Instance?, number)
	if templateResolved then
		return tintedTemplate, templateImpactTime
	end
	templateResolved = true
	local assets = ReplicatedStorage.Shared:FindFirstChild("Assets")
	local vfx = if assets then assets:FindFirstChild("VFX") else nil
	local source = if vfx then vfx:FindFirstChild(PRESENTATION.TEMPLATE_NAME) else nil
	if source == nil or not source:IsA("Model") or not source.Archivable then
		warnOnce(
			"Template",
			`Missing Archivable Model ReplicatedStorage.Shared.Assets.VFX.{PRESENTATION.TEMPLATE_NAME}; meteors land without the streak`
		)
		return nil, 0
	end
	local impactTime = source:GetAttribute(PRESENTATION.IMPACT_TIME_ATTRIBUTE)
	if not isFinite(impactTime) or impactTime <= 0 then
		warnOnce("ImpactTime", `{source:GetFullName()} needs a finite positive {PRESENTATION.IMPACT_TIME_ATTRIBUTE}`)
		return nil, 0
	end
	local copy = source:Clone()
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("ParticleEmitter") then
			descendant.Color = tintSequence(descendant.Color)
		elseif descendant:IsA("Trail") then
			descendant.Color = tintSequence(descendant.Color)
		elseif descendant:IsA("Beam") then
			descendant.Color = tintSequence(descendant.Color)
		elseif descendant:IsA("Light") then
			descendant.Color = tintColor(descendant.Color)
		elseif descendant:IsA("BasePart") and descendant.Material == Enum.Material.Neon then
			descendant.Color = tintColor(descendant.Color)
		end
	end
	tintedTemplate = copy
	templateImpactTime = impactTime
	return copy, impactTime
end

local function getRingFolder(): Folder
	local existing = ringFolder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = PRESENTATION.RING_FOLDER_NAME
	folder.Parent = Workspace
	ringFolder = folder
	return folder
end

-- A flat disc lying on the ground plane given by `normal` (a Cylinder's axis is its X axis).
local function makeDisc(name: string, color: Color3, transparency: number, diameter: number, cframe: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Size = Vector3.new(PRESENTATION.RING_THICKNESS_STUDS, diameter, diameter)
	part.CFrame = cframe
	part.Parent = getRingFolder()
	return part
end

-- A textured square lying on the ground plane: a hidden part whose top face carries the texture,
-- so tweening its Size scales the image.
local function makeDecalDisc(
	name: string,
	texture: string,
	color: Color3,
	transparency: number,
	diameter: number,
	cframe: CFrame
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(diameter, PRESENTATION.RING_THICKNESS_STUDS, diameter)
	part.CFrame = cframe
	local decal = Instance.new("Decal")
	decal.Face = Enum.NormalId.Top
	decal.Texture = texture
	decal.Color3 = color
	decal.Transparency = transparency
	decal.Parent = part
	part.Parent = getRingFolder()
	return part
end

local function clearRing(meteor: Meteor): ()
	for _, part in meteor.parts do
		part:Destroy()
	end
	table.clear(meteor.parts)
end

local function stopMeteor(folder: Instance): ()
	local meteor = meteors[folder]
	if meteor == nil then
		return
	end
	meteors[folder] = nil
	meteor.cancelled = true
	clearRing(meteor)
end

local function land(meteor: Meteor, position: Vector3): ()
	clearRing(meteor)
	if meteor.cancelled then
		return
	end
	SoundCues.playAt(PRESENTATION.IMPACT_SOUND_CUE, position, { pitch = PRESENTATION.IMPACT_SOUND_PITCH })
	local character = Players.LocalPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		local distance = (root.Position - position).Magnitude
		local range = PRESENTATION.CAMERA_IMPACT_RANGE_STUDS
		if distance < range then
			CameraModeController.AddCombatImpact(PRESENTATION.CAMERA_IMPACT_STRENGTH * (1 - distance / range))
		end
	end
end

local function addMeteor(folder: Instance): ()
	if meteors[folder] ~= nil or not folder:IsA("Folder") then
		return
	end
	local position = folder:GetAttribute(STATE.POSITION_ATTRIBUTE)
	local normalValue = folder:GetAttribute(STATE.NORMAL_ATTRIBUTE)
	local facingValue = folder:GetAttribute(STATE.FACING_ATTRIBUTE)
	local impactAt = folder:GetAttribute(STATE.IMPACT_AT_ATTRIBUTE)
	local radius = folder:GetAttribute(STATE.RADIUS_ATTRIBUTE)
	if
		not isFiniteVector(position)
		or not isFiniteVector(normalValue)
		or not isFinite(impactAt)
		or not isFinite(radius)
		or radius <= 0
	then
		return
	end
	local remaining = impactAt - Workspace:GetServerTimeNow()
	if remaining < -PRESENTATION.LATE_TOLERANCE_SECONDS then
		return
	end
	local ground = position :: Vector3
	local normal = if (normalValue :: Vector3).Magnitude > 0 then (normalValue :: Vector3).Unit else Vector3.yAxis
	local reference = if math.abs(normal.Y) < 0.99 then Vector3.yAxis else Vector3.xAxis
	local side = normal:Cross(reference).Unit
	local lift = PRESENTATION.RING_LIFT_STUDS + PRESENTATION.RING_THICKNESS_STUDS / 2
	local ringFrame = CFrame.fromMatrix(ground + normal * lift, normal, side)
	local fillFrame = CFrame.fromMatrix(ground + normal * (lift + PRESENTATION.RING_THICKNESS_STUDS / 2), normal, side)
	local diameter = (radius :: number) * 2
	local meteor: Meteor = { parts = {}, cancelled = false }
	meteors[folder] = meteor

	local secondsLeft = math.max(0, remaining)
	if secondsLeft > 0 then
		local startDiameter = diameter * PRESENTATION.FILL_START_SCALE
		local ring: Part
		local fill: Part
		local fillSize: Vector3
		if PRESENTATION.RING_TEXTURE ~= "" and PRESENTATION.FILL_TEXTURE ~= "" then
			-- Textured: the part's Y axis is the ground normal.
			local flatRing = CFrame.fromMatrix(ringFrame.Position, side, normal)
			local flatFill = CFrame.fromMatrix(fillFrame.Position, side, normal)
			ring = makeDecalDisc(
				"MeteorRing",
				PRESENTATION.RING_TEXTURE,
				PRESENTATION.RING_COLOR,
				PRESENTATION.RING_DECAL_TRANSPARENCY,
				diameter,
				flatRing
			)
			fill = makeDecalDisc(
				"MeteorRingFill",
				PRESENTATION.FILL_TEXTURE,
				PRESENTATION.FILL_COLOR,
				PRESENTATION.FILL_DECAL_TRANSPARENCY,
				startDiameter,
				flatFill
			)
			fillSize = Vector3.new(diameter, PRESENTATION.RING_THICKNESS_STUDS, diameter)
		else
			ring = makeDisc("MeteorRing", PRESENTATION.RING_COLOR, PRESENTATION.RING_TRANSPARENCY, diameter, ringFrame)
			fill = makeDisc(
				"MeteorRingFill",
				PRESENTATION.FILL_COLOR,
				PRESENTATION.FILL_TRANSPARENCY,
				startDiameter,
				fillFrame
			)
			fillSize = Vector3.new(PRESENTATION.RING_THICKNESS_STUDS, diameter, diameter)
		end
		table.insert(meteor.parts, ring)
		table.insert(meteor.parts, fill)
		TweenService:Create(fill, TweenInfo.new(secondsLeft, PRESENTATION.FILL_EASING_STYLE), { Size = fillSize })
			:Play()
		SoundCues.playAt(PRESENTATION.WARNING_SOUND_CUE, ground)
	end

	-- The streak starts ImpactTime before the impact; too late for that, the meteor lands without it.
	local template, impactTime = getTemplate()
	if template ~= nil and secondsLeft >= impactTime then
		local facing = if isFiniteVector(facingValue) and (facingValue :: Vector3).Magnitude > 0
			then facingValue :: Vector3
			else Vector3.zAxis
		task.delay(secondsLeft - impactTime, function(): ()
			if meteor.cancelled then
				return
			end
			local ok, failure = pcall(VFXEmit.play, template, CFrame.lookAt(ground, ground + facing))
			if not ok then
				warnOnce("Play", `The meteor effect could not play: {failure}`)
			end
		end)
	end
	task.delay(secondsLeft, function(): ()
		land(meteor, ground)
		if meteors[folder] == meteor then
			meteors[folder] = nil
		end
	end)
end

local function addNodeGlow(model: Instance): ()
	if not model:IsA("Model") then
		return
	end
	local function attach(part: BasePart): ()
		if part:FindFirstChild(PRESENTATION.NODE_LIGHT_NAME) then
			return
		end
		local light = Instance.new("PointLight")
		light.Name = PRESENTATION.NODE_LIGHT_NAME
		light.Color = PRESENTATION.NODE_LIGHT_COLOR
		light.Brightness = PRESENTATION.NODE_LIGHT_BRIGHTNESS
		light.Range = PRESENTATION.NODE_LIGHT_RANGE_STUDS
		light.Shadows = false
		GraphicsQuality.SuppressInPerformanceMode(light)
		light.Parent = part
	end
	local part = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	if part then
		attach(part)
		return
	end
	-- Streaming: the node's parts can arrive after the tagged model.
	local connection: RBXScriptConnection? = nil
	connection = model.ChildAdded:Connect(function(child: Instance): ()
		if child:IsA("BasePart") then
			attach(child)
			if connection then
				connection:Disconnect()
			end
		end
	end)
end

-- Calls back with the named child once it exists, without WaitForChild's infinite-yield warning:
-- the server creates the state folder only after map generation, which can take most of a minute.
local function whenChild(parent: Instance, name: string, callback: (Instance) -> ()): ()
	local existing = parent:FindFirstChild(name)
	if existing then
		callback(existing)
		return
	end
	local connection: RBXScriptConnection? = nil
	connection = parent.ChildAdded:Connect(function(child: Instance): ()
		if child.Name == name and connection ~= nil then
			connection:Disconnect()
			connection = nil
			callback(child)
		end
	end)
end

local function bindState(folder: Instance): ()
	folder.ChildAdded:Connect(addMeteor)
	-- The server removes a meteor a few seconds after it lands, or at once when the run resets.
	folder.ChildRemoved:Connect(stopMeteor)
	for _, child in folder:GetChildren() do
		addMeteor(child)
	end
end

function MeteorShowerController.Start(): ()
	if started then
		return
	end
	started = true
	-- Shower notices: the server bumps the revision after setting the text.
	local localPlayer = Players.LocalPlayer
	localPlayer:GetAttributeChangedSignal(NOTICE.REVISION_ATTRIBUTE_NAME):Connect(function(): ()
		local text = localPlayer:GetAttribute(NOTICE.TEXT_ATTRIBUTE_NAME)
		if type(text) == "string" then
			HUDNotificationSources.Publish(HUDNotificationSources.MeteorShower(text))
		end
	end)
	CollectionService:GetInstanceAddedSignal(NODES.TAG):Connect(addNodeGlow)
	for _, model in CollectionService:GetTagged(NODES.TAG) do
		addNodeGlow(model)
	end
	whenChild(Workspace, "Runtime", function(runtime: Instance): ()
		whenChild(runtime, STATE.FOLDER_NAME, bindState)
	end)
end

return MeteorShowerController
