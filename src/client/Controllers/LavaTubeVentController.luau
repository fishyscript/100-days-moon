--!strict

-- The Lava Tube's vent, for this player only (docs/specs/exploration-phase-2.md, "The Lava Tube"):
-- once the server marks the local Player as having used the air pocket this run
-- (LAVA_TUBE.AIR_POCKET.USED_ATTRIBUTE, set by LavaTubeSystem), the oxygen refill cue plays and the
-- vent's glow part dims for them; other players still see it lit until they use it. A new run clears
-- the attribute and the glow comes back. Color and material only: the server's band-ready reveal
-- owns the part's transparency, and the POI LOD its LocalTransparencyModifier.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AmbienceConfig = require(ReplicatedStorage.Shared.Config.AmbienceConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)

type Vent = {
	-- The glow as the server built it, restored when the attribute clears.
	color: Color3,
	material: Enum.Material,
	tween: Tween?,
}

local CONFIG = GameConfig.LAVA_TUBE
local VENT = CONFIG.VENT
local USED_ATTRIBUTE = CONFIG.AIR_POCKET.USED_ATTRIBUTE
local MAP = GameConfig.MAP_GENERATION
local TUBE_POI_ID = GameConfig.EXPLORATION_PHASE_2.LAVA_TUBE.POI_ID

local LavaTubeVentController = {}

local localPlayer = Players.LocalPlayer
local vents: { [BasePart]: Vent } = {}
local used = false

-- A vent glow part of a Lava Tube site directly under the runtime POI folder.
local function isTubeVent(instance: Instance, folder: Instance): boolean
	if instance.Name ~= VENT.PART_NAME or not instance:IsA("BasePart") then
		return false
	end
	local site: Instance = instance
	while site.Parent ~= nil and site.Parent ~= folder do
		site = site.Parent :: Instance
	end
	return site.Parent == folder and site:GetAttribute("POIId") == TUBE_POI_ID
end

local function stopTween(vent: Vent)
	local tween = vent.tween
	if tween ~= nil then
		vent.tween = nil
		tween:Cancel()
	end
end

local function applyLook(part: BasePart, vent: Vent, animate: boolean)
	stopTween(vent)
	if not used then
		part.Color = vent.color
		part.Material = vent.material
		return
	end
	if not animate or VENT.DIM_SECONDS <= 0 then
		part.Color = VENT.USED_COLOR
		part.Material = VENT.USED_MATERIAL
		return
	end
	local tween = TweenService:Create(
		part,
		TweenInfo.new(VENT.DIM_SECONDS, VENT.DIM_EASING_STYLE, VENT.DIM_EASING_DIRECTION),
		{ Color = VENT.USED_COLOR }
	)
	vent.tween = tween
	tween.Completed:Once(function(state: Enum.PlaybackState)
		if vent.tween == tween then
			vent.tween = nil
		end
		-- Neon to matte once the colour has faded, so the glow goes out rather than snapping.
		if state == Enum.PlaybackState.Completed and used then
			part.Material = VENT.USED_MATERIAL
		end
	end)
	tween:Play()
end

local function track(part: BasePart)
	if vents[part] ~= nil then
		return
	end
	local vent: Vent = { color = part.Color, material = part.Material, tween = nil }
	vents[part] = vent
	applyLook(part, vent, false)
end

local function untrack(part: BasePart)
	local vent = vents[part]
	if vent ~= nil then
		stopTween(vent)
		vents[part] = nil
	end
end

-- True when the local character stands within the cue's range of a tracked vent (the refill happens
-- there; a rejoin's attribute arrives far away).
local function isNearVent(): boolean
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	for part in vents do
		if (part.Position - root.Position).Magnitude <= VENT.CUE_RANGE_STUDS then
			return true
		end
	end
	return false
end

local function onUsedChanged()
	local nowUsed = localPlayer:GetAttribute(USED_ATTRIBUTE) == true
	if nowUsed == used then
		return
	end
	used = nowUsed
	if used and isNearVent() then
		SoundCues.play(AmbienceConfig.OXYGEN.REFILL_CUE)
	end
	for part, vent in vents do
		applyLook(part, vent, true)
	end
end

-- Site models arrive with the world (and stream in and out), so the vent is found as it appears.
local function watchSites()
	local gameMap = Workspace:WaitForChild("GameMap", math.huge)
	local generated = gameMap and gameMap:WaitForChild(MAP.RUNTIME_FOLDER_NAME, math.huge)
	local folder = generated and generated:WaitForChild(MAP.POI_RUNTIME_FOLDER_NAME, math.huge)
	if folder == nil then
		return
	end
	folder.DescendantAdded:Connect(function(descendant: Instance)
		if isTubeVent(descendant, folder) then
			track(descendant :: BasePart)
		end
	end)
	folder.DescendantRemoving:Connect(function(descendant: Instance)
		if descendant:IsA("BasePart") then
			untrack(descendant)
		end
	end)
	for _, descendant in folder:GetDescendants() do
		if isTubeVent(descendant, folder) then
			track(descendant :: BasePart)
		end
	end
end

function LavaTubeVentController.Init()
	-- Already used (a respawn or a rejoin mid-run): dim without the cue.
	used = localPlayer:GetAttribute(USED_ATTRIBUTE) == true
	localPlayer:GetAttributeChangedSignal(USED_ATTRIBUTE):Connect(onUsedChanged)
	task.spawn(watchSites)
end

return LavaTubeVentController
