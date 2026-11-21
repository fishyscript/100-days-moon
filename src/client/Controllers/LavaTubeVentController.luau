--!strict

-- The Lava Tube's vent, for this player only (docs/specs/exploration-phase-2.md, "The Lava Tube"):
-- once the server marks the local Player as having used the air pocket this run
-- (LAVA_TUBE.AIR_POCKET.USED_ATTRIBUTE, set by LavaTubeSystem), the oxygen refill cue plays and the
-- vent's glow part dims for them; other players still see it lit until they use it. A new run clears
-- the attribute and the glow comes back. Color and material only: the server's band-ready reveal
-- owns the part's transparency, and the POI LOD its LocalTransparencyModifier. While the vent is
-- revealed and still has air for this player, a quiet hiss loops on it (VENT.HISS_LOOP) and air
-- drifts from the crack (VENT.AIR_EFFECT); both stop when they use it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AmbienceConfig = require(ReplicatedStorage.Shared.Config.AmbienceConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SoundCueConfig = require(ReplicatedStorage.Shared.Config.SoundCueConfig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)

type Vent = {
	-- The glow as the server built it, restored when the attribute clears.
	color: Color3,
	material: Enum.Material,
	tween: Tween?,
	hiss: Sound?,
	-- The air effect's emitters, copied onto the part (empty without the template).
	air: { ParticleEmitter },
	-- The reveal (Transparency) starts and stops the hiss.
	revealConnection: RBXScriptConnection?,
	-- The POI LOD (LocalTransparencyModifier) starts and stops the air: particles ignore it.
	lodConnection: RBXScriptConnection?,
}

local CONFIG = GameConfig.LAVA_TUBE
local VENT = CONFIG.VENT
local USED_ATTRIBUTE = CONFIG.AIR_POCKET.USED_ATTRIBUTE
local MAP = GameConfig.MAP_GENERATION
local TUBE_POI_ID = GameConfig.EXPLORATION_PHASE_2.LAVA_TUBE.POI_ID
local HISS: SoundCueConfig.Loop? = SoundCueConfig.LOOPS[VENT.HISS_LOOP]

local LavaTubeVentController = {}

local localPlayer = Players.LocalPlayer
local vents: { [BasePart]: Vent } = {}
local used = false
local airWarned = false

-- The air template's emitters, cloned onto the vent part (the template's emitter part has the vent
-- glow's own size, so they emit from the crack as authored). Off until applyHiss turns them on.
local function addAir(part: BasePart): { ParticleEmitter }
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local assets = if shared then shared:FindFirstChild("Assets") else nil
	local folder = if assets then assets:FindFirstChild("VFX") else nil
	local template = if folder then folder:FindFirstChild(VENT.AIR_EFFECT) else nil
	if template == nil then
		if not airWarned then
			airWarned = true
			warn(`[LavaTubeVentController] Missing VFX template {VENT.AIR_EFFECT}; the vent has no air effect`)
		end
		return {}
	end
	local emitters: { ParticleEmitter } = {}
	for _, descendant in template:GetDescendants() do
		if descendant:IsA("ParticleEmitter") then
			local emitter = descendant:Clone()
			emitter.Enabled = false
			emitter.Parent = part
			table.insert(emitters, emitter)
		end
	end
	return emitters
end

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

local function startHiss(part: BasePart, vent: Vent)
	local loopConfig = HISS
	if vent.hiss ~= nil or loopConfig == nil or loopConfig.assetId == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = VENT.HISS_LOOP
	sound.SoundId = loopConfig.assetId
	sound.Looped = true
	sound.Volume = loopConfig.volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = VENT.HISS_ROLL_OFF_MIN_STUDS
	sound.RollOffMaxDistance = VENT.HISS_ROLL_OFF_MAX_STUDS
	-- Under a part in Workspace it is 3D, and AudioMixer routes it to the SFX group.
	sound.Parent = part
	sound:Play()
	vent.hiss = sound
end

local function stopHiss(vent: Vent, fade: boolean)
	local sound = vent.hiss
	if sound == nil then
		return
	end
	vent.hiss = nil
	if not fade or VENT.HISS_FADE_SECONDS <= 0 or sound.Parent == nil then
		sound:Destroy()
		return
	end
	local tween = TweenService:Create(sound, TweenInfo.new(VENT.HISS_FADE_SECONDS), { Volume = 0 })
	tween.Completed:Once(function()
		sound:Destroy()
	end)
	tween:Play()
end

-- Hisses and leaks air while revealed and unused; a hidden site (its level not reached) stays quiet.
local function applyHiss(part: BasePart, vent: Vent, fade: boolean)
	local active = not used and part.Transparency < 1
	if active then
		startHiss(part, vent)
	else
		stopHiss(vent, fade)
	end
	local airActive = active and part.LocalTransparencyModifier < 1
	for _, emitter in vent.air do
		emitter.Enabled = airActive
	end
end

local function applyLook(part: BasePart, vent: Vent, animate: boolean)
	stopTween(vent)
	applyHiss(part, vent, animate)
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
	local vent: Vent = {
		color = part.Color,
		material = part.Material,
		tween = nil,
		hiss = nil,
		air = addAir(part),
		revealConnection = nil,
		lodConnection = nil,
	}
	vents[part] = vent
	vent.revealConnection = part:GetPropertyChangedSignal("Transparency"):Connect(function()
		applyHiss(part, vent, false)
	end)
	if #vent.air > 0 then
		vent.lodConnection = part:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function()
			applyHiss(part, vent, false)
		end)
	end
	applyLook(part, vent, false)
end

local function untrack(part: BasePart)
	local vent = vents[part]
	if vent ~= nil then
		stopTween(vent)
		stopHiss(vent, false)
		local connection = vent.revealConnection
		if connection ~= nil then
			connection:Disconnect()
		end
		local lodConnection = vent.lodConnection
		if lodConnection ~= nil then
			lodConnection:Disconnect()
		end
		for _, emitter in vent.air do
			emitter:Destroy()
		end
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
