--!strict

-- The Sapper's tell while it is latched on the generator (docs/specs/exploration-content.md,
-- "Sapper"; docs/assets/field-items.md#sapper-tell). Cosmetic only, from replicated state: an
-- Enemy-tagged model whose EnemyState is ENEMIES.LATCH.STATE_NAME gets a green pulse (a Highlight
-- whose fill breathes, plus the SapperLatchFX template's light and particles on its root part)
-- and a whine loop whose pitch climbs while it stays latched. Both stop when the state changes or
-- the model goes. The generator's fuel bar marker belongs to the UI artist and is not here.
--
-- Streaming: enemy models stream in without their parts, so the Highlight goes on the model at
-- once and the root-part effects follow the root part as it streams in and out.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local SoundCueConfig = require(ReplicatedStorage.Shared.Config.SoundCueConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)

local ENEMIES = GameConfig.ENEMIES
local LATCH = ENEMIES.LATCH
local PRESENTATION = LATCH.PRESENTATION
local STATE_ATTRIBUTE = "EnemyState"
local ROOT_PART_NAME = "HumanoidRootPart"
-- Template attributes, as in FieldItemPresentationController: a one-off burst, and off in
-- Performance Mode.
local EMIT_COUNT_ATTRIBUTE = "EmitCount"
local OPTIONAL_ATTRIBUTE = "PerformanceOptional"

type Tell = {
	highlight: Highlight,
	pulse: Tween,
	-- Effects and the loop on the current root part; rebuilt when it streams back in.
	root: BasePart?,
	rootInstances: { Instance },
	rootTweens: { Tween },
	-- The pitch ramp keeps its place across a stream-out.
	latchedAt: number,
}

type Watch = {
	connections: { RBXScriptConnection },
}

local SapperTellController = {
	Priority = 61,
}

local started = false
local tells: { [Model]: Tell } = {}
local watched: { [Model]: Watch } = {}
local warned: { [string]: boolean } = {}

local function warnOnce(key: string, message: string): ()
	if warned[key] then
		return
	end
	warned[key] = true
	warn(`[SapperTellController] {message}`)
end

local function clearRoot(tell: Tell): ()
	for _, tween in tell.rootTweens do
		tween:Cancel()
	end
	table.clear(tell.rootTweens)
	for _, item in tell.rootInstances do
		item:Destroy()
	end
	table.clear(tell.rootInstances)
	tell.root = nil
end

local function stopTell(model: Model): ()
	local tell = tells[model]
	if tell == nil then
		return
	end
	tells[model] = nil
	clearRoot(tell)
	tell.pulse:Cancel()
	tell.highlight:Destroy()
end

local function pulseTween(instance: Instance, goal: { [string]: any }): Tween
	return TweenService:Create(
		instance,
		TweenInfo.new(PRESENTATION.PULSE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		goal
	)
end

local function mountTemplate(root: BasePart, tell: Tell): ()
	local assets = ReplicatedStorage.Shared:FindFirstChild("Assets")
	local vfx = if assets then assets:FindFirstChild("VFX") else nil
	local template = if vfx then vfx:FindFirstChild(PRESENTATION.FX_NAME) else nil
	if template == nil or not template.Archivable then
		warnOnce(
			"Template",
			`Missing Archivable ReplicatedStorage.Shared.Assets.VFX.{PRESENTATION.FX_NAME}; pulse without particles`
		)
		return
	end
	local copy = template:Clone()
	local effects: { Instance } = {}
	for _, child in copy:GetChildren() do
		table.insert(tell.rootInstances, child)
		table.insert(effects, child)
		for _, item in child:GetDescendants() do
			table.insert(effects, item)
		end
	end
	-- Everything starts off before it is parented, so a template saved with an emitter enabled
	-- can't stream particles at its Rate on top of its burst.
	for _, item in effects do
		if item:IsA("ParticleEmitter") or item:IsA("Light") then
			(item :: any).Enabled = false
		end
	end
	for _, child in copy:GetChildren() do
		child.Parent = root
	end
	copy:Destroy()
	for _, item in effects do
		if item:IsA("ParticleEmitter") then
			if item:GetAttribute(OPTIONAL_ATTRIBUTE) == true then
				GraphicsQuality.SuppressInPerformanceMode(item)
			end
			local count = item:GetAttribute(EMIT_COUNT_ATTRIBUTE)
			if type(count) == "number" then
				item:Emit(GraphicsQuality.ScaleParticleCount(count))
			else
				GraphicsQuality.SetEnabled(item, true)
			end
		elseif item:IsA("Light") then
			if item:GetAttribute(OPTIONAL_ATTRIBUTE) == true then
				GraphicsQuality.SuppressInPerformanceMode(item)
			end
			GraphicsQuality.SetEnabled(item, true)
			-- The light breathes with the highlight.
			local peak = item.Brightness
			item.Brightness = peak * PRESENTATION.PULSE_LOW_FRACTION
			local tween = pulseTween(item, { Brightness = peak })
			tween:Play()
			table.insert(tell.rootTweens, tween)
		end
	end
end

local function mountLoop(root: BasePart, tell: Tell): ()
	local loop = SoundCueConfig.LOOPS[PRESENTATION.LOOP_NAME]
	if loop == nil or loop.assetId == "" then
		return
	end
	local ramp = math.clamp((os.clock() - tell.latchedAt) / PRESENTATION.PITCH_RAMP_SECONDS, 0, 1)
	local sound = Instance.new("Sound")
	sound.Name = PRESENTATION.LOOP_NAME
	sound.SoundId = loop.assetId
	sound.Looped = true
	sound.Volume = 0
	sound.PlaybackSpeed = PRESENTATION.PITCH_START + (PRESENTATION.PITCH_END - PRESENTATION.PITCH_START) * ramp
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = PRESENTATION.ROLL_OFF_MIN_STUDS
	sound.RollOffMaxDistance = PRESENTATION.ROLL_OFF_MAX_STUDS
	-- Under a part in Workspace it is 3D, and AudioMixer routes it to the SFX group.
	sound.Parent = root
	sound:Play()
	table.insert(tell.rootInstances, sound)
	local fade = TweenService:Create(sound, TweenInfo.new(PRESENTATION.FADE_IN_SECONDS), { Volume = loop.volume })
	fade:Play()
	table.insert(tell.rootTweens, fade)
	local remaining = PRESENTATION.PITCH_RAMP_SECONDS * (1 - ramp)
	if remaining > 0 then
		local pitch = TweenService:Create(
			sound,
			TweenInfo.new(remaining, Enum.EasingStyle.Linear),
			{ PlaybackSpeed = PRESENTATION.PITCH_END }
		)
		pitch:Play()
		table.insert(tell.rootTweens, pitch)
	end
end

-- Mounts the root-part effects on the model's current root part, or drops them when it has gone.
local function syncRoot(model: Model, tell: Tell): ()
	local found = model:FindFirstChild(ROOT_PART_NAME)
	local root = if found ~= nil and found:IsA("BasePart") then found else nil
	if root == tell.root and (root == nil or #tell.rootInstances > 0) then
		return
	end
	clearRoot(tell)
	if root ~= nil then
		tell.root = root
		mountTemplate(root, tell)
		mountLoop(root, tell)
	end
end

local function startTell(model: Model): ()
	local existing = tells[model]
	if existing ~= nil then
		syncRoot(model, existing)
		return
	end
	local highlight = Instance.new("Highlight")
	highlight.Name = "SapperLatchTell"
	highlight.FillColor = PRESENTATION.PULSE_COLOR
	highlight.OutlineColor = PRESENTATION.PULSE_COLOR
	highlight.FillTransparency = PRESENTATION.FILL_TRANSPARENCY_LOW
	highlight.OutlineTransparency = PRESENTATION.OUTLINE_TRANSPARENCY
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = model
	highlight.Parent = model
	local pulse = pulseTween(highlight, { FillTransparency = PRESENTATION.FILL_TRANSPARENCY_HIGH })
	pulse:Play()
	local tell: Tell = {
		highlight = highlight,
		pulse = pulse,
		root = nil,
		rootInstances = {},
		rootTweens = {},
		latchedAt = os.clock(),
	}
	tells[model] = tell
	syncRoot(model, tell)
end

local function refresh(model: Model): ()
	if model:GetAttribute(STATE_ATTRIBUTE) == LATCH.STATE_NAME then
		startTell(model)
	else
		stopTell(model)
	end
end

local function watch(instance: Instance): ()
	if not instance:IsA("Model") or watched[instance] then
		return
	end
	local model = instance
	local function onRootChanged(child: Instance): ()
		if child.Name ~= ROOT_PART_NAME then
			return
		end
		local tell = tells[model]
		if tell ~= nil then
			syncRoot(model, tell)
		end
	end
	watched[model] = {
		connections = {
			model:GetAttributeChangedSignal(STATE_ATTRIBUTE):Connect(function(): ()
				refresh(model)
			end),
			model.ChildAdded:Connect(onRootChanged),
			model.ChildRemoved:Connect(onRootChanged),
		},
	}
	refresh(model)
end

local function unwatch(instance: Instance): ()
	if not instance:IsA("Model") then
		return
	end
	local entry = watched[instance]
	if entry then
		watched[instance] = nil
		for _, connection in entry.connections do
			connection:Disconnect()
		end
	end
	stopTell(instance)
end

function SapperTellController.Start(): ()
	if started then
		return
	end
	started = true
	CollectionService:GetInstanceAddedSignal(ENEMIES.TAG_NAME):Connect(watch)
	CollectionService:GetInstanceRemovedSignal(ENEMIES.TAG_NAME):Connect(unwatch)
	for _, model in CollectionService:GetTagged(ENEMIES.TAG_NAME) do
		watch(model)
	end
end

return SapperTellController
