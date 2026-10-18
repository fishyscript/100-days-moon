--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local WorldLightingConfig = require(ReplicatedStorage.Shared.Config.WorldLightingConfig)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)

type EffectState = {
	instance: Instance,
	desired: boolean,
	applied: boolean,
	performanceManaged: boolean,
	constructionHidden: boolean,
	suppressed: boolean,
}

local CONFIG = HUDConfig.PERFORMANCE
local changed = Instance.new("BindableEvent")
changed.Name = CONFIG.CHANGED_EVENT_NAME
local effects: { [Instance]: EffectState } = {}
local destroyedEffects = setmetatable({} :: { [Instance]: boolean }, { __mode = "k" })
local started = false
local isOn = PlayerSettingsClient.Get("PerformanceMode") == true
local shadowsDesired = Lighting.GlobalShadows
local shadowsApplied = shadowsDesired
local diagnosticsDisableBloom = false
local observedMap: Instance? = nil
local mapConnections: { RBXScriptConnection } = {}

local GraphicsQuality = { Changed = changed.Event }

local function readEnabled(instance: Instance): boolean?
	if
		instance:IsA("ParticleEmitter")
		or instance:IsA("Beam")
		or instance:IsA("Trail")
		or instance:IsA("Light")
		or instance:IsA("LayerCollector")
		or instance:IsA("Highlight")
		or instance:IsA("BloomEffect")
	then
		return instance.Enabled
	end
	return nil
end

local function applyEffect(state: EffectState): ()
	local suppressed = state.constructionHidden
		or (isOn and state.performanceManaged)
		or (diagnosticsDisableBloom and state.instance:IsA("BloomEffect"))
	local newlySuppressed = suppressed and not state.suppressed
	state.suppressed = suppressed
	local enabled = state.desired and not suppressed
	state.applied = enabled
	local instance = state.instance
	local changedEnabled = readEnabled(instance) ~= enabled
	if changedEnabled then
		if instance:IsA("ParticleEmitter") then
			instance.Enabled = enabled
		elseif instance:IsA("Beam") then
			instance.Enabled = enabled
		elseif instance:IsA("Trail") then
			instance.Enabled = enabled
		elseif instance:IsA("Light") then
			instance.Enabled = enabled
		elseif instance:IsA("LayerCollector") then
			instance.Enabled = enabled
		elseif instance:IsA("Highlight") then
			instance.Enabled = enabled
		elseif instance:IsA("BloomEffect") then
			instance.Enabled = enabled
		end
	end
	if not enabled and (changedEnabled or newlySuppressed) then
		if instance:IsA("ParticleEmitter") then
			instance:Clear()
		elseif instance:IsA("Trail") then
			instance:Clear()
		end
	end
end

local function observeEffect(instance: Instance): EffectState?
	if destroyedEffects[instance] then
		return nil
	end
	local existing = effects[instance]
	if existing then
		return existing
	end
	local enabled = readEnabled(instance)
	if enabled == nil then
		return nil
	end
	local state: EffectState = {
		instance = instance,
		desired = enabled,
		applied = enabled,
		performanceManaged = false,
		constructionHidden = false,
		suppressed = false,
	}
	effects[instance] = state
	instance.Changed:Connect(function(property: string): ()
		if property ~= "Enabled" then
			return
		end
		local nextEnabled = readEnabled(instance) == true
		-- Compare values, not a synchronous-write flag: Roblox can defer our own signals.
		if nextEnabled ~= state.applied then
			state.desired = nextEnabled
			applyEffect(state)
		end
	end)
	instance.Destroying:Connect(function(): ()
		-- Construction's DescendantRemoving cleanup may run after Destroying.
		destroyedEffects[instance] = true
		effects[instance] = nil
	end)
	return state
end

function GraphicsQuality.IsOn(): boolean
	return isOn
end

function GraphicsQuality.ParticleScale(): number
	return if isOn then CONFIG.PARTICLE_SCALE else 1
end

function GraphicsQuality.ScaleParticleCount(original: number): number
	if original <= 0 or original ~= original or original == math.huge then
		return 0
	end
	return math.max(1, math.floor(original * GraphicsQuality.ParticleScale() + 0.5))
end

-- Owners use desired values so suppression never becomes the next authored baseline.
function GraphicsQuality.GetEnabled(instance: Instance): boolean?
	local state = effects[instance]
	return if state then state.desired else readEnabled(instance)
end

function GraphicsQuality.SetEnabled(instance: Instance, enabled: boolean): ()
	local state = observeEffect(instance)
	if state then
		state.desired = enabled
		applyEffect(state)
	end
end

function GraphicsQuality.SuppressInPerformanceMode(instance: Instance): ()
	local state = observeEffect(instance)
	if state then
		state.performanceManaged = true
		applyEffect(state)
	end
end

function GraphicsQuality.SetConstructionHidden(instance: Instance, hidden: boolean): ()
	local state = observeEffect(instance)
	if state then
		state.constructionHidden = hidden
		applyEffect(state)
	end
end

local function applyShadows(): ()
	shadowsApplied = shadowsDesired and not isOn
	Lighting.GlobalShadows = shadowsApplied
end

local function observeBloom(instance: Instance): ()
	if instance:IsA("BloomEffect") then
		GraphicsQuality.SuppressInPerformanceMode(instance)
	end
end

local function refreshDiagnostics(): ()
	local map = observedMap
	local authorized = RunService:IsStudio() or WorldLightingConfig.DIAGNOSTICS.ALLOW_OUTSIDE_STUDIO
	local mode = if map
			and authorized
			and map:GetAttribute(WorldLightingConfig.ATTRIBUTES.DIAGNOSTICS_ENABLED) == true
		then map:GetAttribute(WorldLightingConfig.ATTRIBUTES.DIAGNOSTIC_MODE)
		else WorldLightingConfig.MODES.NORMAL
	-- A server false write can equal our forced false and produce no property change.
	-- Its existing replicated diagnostics attributes identify that specific owner intent.
	diagnosticsDisableBloom = mode == WorldLightingConfig.MODES.NO_POST_PROCESSING
		or mode == WorldLightingConfig.MODES.NEUTRAL_TERRAIN
	for instance, state in effects do
		if instance:IsA("BloomEffect") then
			applyEffect(state)
		end
	end
end

local function observeMap(instance: Instance): ()
	if instance.Name ~= WorldLightingConfig.GAME_MAP_NAME or observedMap == instance then
		return
	end
	for _, connection in mapConnections do
		connection:Disconnect()
	end
	table.clear(mapConnections)
	observedMap = instance
	table.insert(
		mapConnections,
		instance
			:GetAttributeChangedSignal(WorldLightingConfig.ATTRIBUTES.DIAGNOSTICS_ENABLED)
			:Connect(refreshDiagnostics)
	)
	table.insert(
		mapConnections,
		instance:GetAttributeChangedSignal(WorldLightingConfig.ATTRIBUTES.DIAGNOSTIC_MODE):Connect(refreshDiagnostics)
	)
	refreshDiagnostics()
end

function GraphicsQuality.Start(): ()
	if started then
		return
	end
	started = true
	isOn = PlayerSettingsClient.Get("PerformanceMode") == true
	shadowsDesired = Lighting.GlobalShadows
	shadowsApplied = shadowsDesired
	Lighting:GetPropertyChangedSignal("GlobalShadows"):Connect(function(): ()
		local nextShadows = Lighting.GlobalShadows
		if nextShadows ~= shadowsApplied then
			shadowsDesired = nextShadows
			applyShadows()
		end
	end)
	Lighting.DescendantAdded:Connect(observeBloom)
	for _, instance in Lighting:GetDescendants() do
		observeBloom(instance)
	end
	Workspace.ChildAdded:Connect(observeMap)
	Workspace.ChildRemoved:Connect(function(instance: Instance): ()
		if instance == observedMap then
			for _, connection in mapConnections do
				connection:Disconnect()
			end
			table.clear(mapConnections)
			observedMap = nil
			refreshDiagnostics()
		end
	end)
	local map = Workspace:FindFirstChild(WorldLightingConfig.GAME_MAP_NAME)
	if map then
		observeMap(map)
	end
	applyShadows()
	for _, state in effects do
		applyEffect(state)
	end
	PlayerSettingsClient.Changed:Connect(function(name: PlayerSettingsClient.Name): ()
		if name ~= "PerformanceMode" then
			return
		end
		local nextOn = PlayerSettingsClient.Get("PerformanceMode") == true
		if nextOn == isOn then
			return
		end
		isOn = nextOn
		applyShadows()
		for _, state in effects do
			applyEffect(state)
		end
		changed:Fire(isOn)
	end)
end

return table.freeze(GraphicsQuality)
