--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.Modules.OreRevealRules)

export type Config = {
	TAG: string,
	NEAR_DISTANCE_STUDS: number,
	FAR_DISTANCE_STUDS: number,
	DISTANCE_UPDATE_SECONDS: number,
	RESPONSE_SECONDS: number,
	COLOR_EPSILON: number,
	MINERAL_ATTRIBUTE: string,
	LAYER_ATTRIBUTE: string,
	FAR_COLOR_ATTRIBUTE: string,
	NEAR_COLOR_ATTRIBUTE: string,
	ALPHA_ATTRIBUTE: string,
	LUNACITE_GLOW: Rules.GlowConfig?,
}

type PartState = {
	part: BasePart,
	originalPartColor: Color3,
	originalTransparency: number,
	appearance: SurfaceAppearance?,
	originalAppearanceColor: Color3?,
	originalEmissiveStrength: number?,
	glowApplied: boolean,
	farColor: Color3?,
	nearColor: Color3?,
	layer: string?,
	active: boolean,
	connections: { RBXScriptConnection },
}

type ModelState = {
	model: Model,
	parts: { [BasePart]: PartState },
	connections: { RBXScriptConnection },
	alpha: number,
	target: number,
	lastPublishedAlpha: number?,
	originalAlphaAttribute: any,
	inWorkspace: boolean,
	distance: number,
	glowEligible: boolean,
}

export type Stats = {
	trackedModels: number,
	trackedParts: number,
	candidateParts: number,
	connections: number,
}

export type Presentation = {
	Start: () -> (),
	Destroy: () -> (),
	GetStats: () -> Stats,
}

local OreRevealPresentation = {}

local function disconnectAll(connections: { RBXScriptConnection })
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function colorChanged(a: Color3, b: Color3, epsilon: number): boolean
	return math.abs(a.R - b.R) > epsilon or math.abs(a.G - b.G) > epsilon or math.abs(a.B - b.B) > epsilon
end

function OreRevealPresentation.new(config: Config): Presentation
	local player = Players.LocalPlayer
	local models: { [Model]: ModelState } = {}
	local globalConnections: { RBXScriptConnection } = {}
	local characterConnections: { RBXScriptConnection } = {}
	local root: BasePart? = nil
	local started = false
	local destroyed = false
	local sampleElapsed = 0
	local glowConfig = config.LUNACITE_GLOW
	local glowElapsed = 0
	local pulseElapsed = 0
	if glowConfig ~= nil then
		assert(glowConfig.UPDATE_SECONDS > 0 and glowConfig.UPDATE_SECONDS < math.huge, "Invalid glow update interval")
	end

	local function restorePart(state: PartState)
		if state.part.Parent ~= nil then
			state.part.Color = state.originalPartColor
			state.part.Transparency = state.originalTransparency
		end
		local appearance = state.appearance
		if appearance ~= nil and state.originalAppearanceColor ~= nil then
			appearance.Color = state.originalAppearanceColor
			if state.glowApplied and state.originalEmissiveStrength ~= nil then
				appearance.EmissiveStrength = state.originalEmissiveStrength
			end
		end
		state.glowApplied = false
	end

	local function paintPart(state: PartState, alpha: number)
		if not state.active or state.part.Parent == nil then
			return
		end
		if state.layer ~= nil then
			local transparency = if state.layer == "Near" then 1 - alpha else alpha
			if math.abs(state.part.Transparency - transparency) > config.COLOR_EPSILON then
				state.part.Transparency = transparency
			end
			return
		end
		if state.farColor == nil or state.nearColor == nil then
			return
		end
		-- Color3:Lerp allocates only for mineral parts while their model is transitioning.
		local color = state.farColor:Lerp(state.nearColor, alpha)
		local appearance = state.appearance
		if appearance ~= nil and appearance.Parent == state.part then
			if colorChanged(appearance.Color, color, config.COLOR_EPSILON) then
				appearance.Color = color
			end
		elseif colorChanged(state.part.Color, color, config.COLOR_EPSILON) then
			state.part.Color = color
		end
	end

	local function paintGlow(state: ModelState)
		local glow = glowConfig
		if glow == nil then
			return
		end
		local allowed = glow.ENABLED
			and state.glowEligible
			and state.inWorkspace
			and state.model:GetAttribute("WorldBandReady") ~= false
		local strength = if allowed then Rules.GetGlowStrength(state.distance, state.alpha, pulseElapsed, glow) else 0
		for _, partState in state.parts do
			local appearance = partState.appearance
			if appearance == nil or appearance.Parent == nil then
				continue
			end
			if
				allowed
				and partState.active
				and partState.layer == "Near"
				and appearance:GetAttribute(glow.APPEARANCE_ATTRIBUTE) == true
			then
				if math.abs(appearance.EmissiveStrength - strength) > glow.STRENGTH_EPSILON then
					appearance.EmissiveStrength = strength
				end
				partState.glowApplied = true
			elseif partState.glowApplied then
				appearance.EmissiveStrength = partState.originalEmissiveStrength or 0
				partState.glowApplied = false
			end
		end
	end

	local function paintModel(state: ModelState)
		for _, partState in state.parts do
			paintPart(partState, state.alpha)
		end
		paintGlow(state)
		if
			state.model.Parent ~= nil
			and (
				state.lastPublishedAlpha == nil
				or math.abs(state.alpha - state.lastPublishedAlpha) > config.COLOR_EPSILON
			)
		then
			state.model:SetAttribute(config.ALPHA_ATTRIBUTE, state.alpha)
			state.lastPublishedAlpha = state.alpha
		end
	end

	local function refreshAppearance(state: PartState)
		local found = state.part:FindFirstChildOfClass("SurfaceAppearance")
		local nextAppearance = if found ~= nil and found:IsA("SurfaceAppearance") then found else nil
		if nextAppearance == state.appearance then
			return
		end
		restorePart(state)
		state.appearance = nextAppearance
		state.originalAppearanceColor = if nextAppearance ~= nil then nextAppearance.Color else nil
		state.originalEmissiveStrength = if nextAppearance ~= nil then nextAppearance.EmissiveStrength else nil
		state.part.Color = state.originalPartColor
	end

	local function refreshPart(modelState: ModelState, state: PartState)
		local marker = state.part:GetAttribute(config.MINERAL_ATTRIBUTE)
		local layer = state.part:GetAttribute(config.LAYER_ATTRIBUTE)
		local far = state.part:GetAttribute(config.FAR_COLOR_ATTRIBUTE)
		local near = state.part:GetAttribute(config.NEAR_COLOR_ATTRIBUTE)
		local wasActive = state.active
		local wasLayer = state.layer ~= nil
		local hasLayer = layer == "Near" or layer == "Far"
		local hasColors = typeof(far) == "Color3" and typeof(near) == "Color3"
		state.active = marker == true and (hasLayer or hasColors)
		state.layer = if state.active and hasLayer then layer :: string else nil
		state.farColor = if state.active and not hasLayer then far :: Color3 else nil
		state.nearColor = if state.active and not hasLayer then near :: Color3 else nil
		if wasLayer and not hasLayer and state.part.Parent ~= nil then
			state.part.Transparency = state.originalTransparency
		end
		if state.active then
			refreshAppearance(state)
			paintPart(state, modelState.alpha)
		elseif wasActive then
			restorePart(state)
		end
		paintGlow(modelState)
	end

	local function removePart(modelState: ModelState, part: BasePart)
		local state = modelState.parts[part]
		if state == nil then
			return
		end
		modelState.parts[part] = nil
		if state.active then
			restorePart(state)
		end
		disconnectAll(state.connections)
	end

	local function addPart(modelState: ModelState, part: BasePart)
		if modelState.parts[part] ~= nil then
			return
		end
		local state: PartState = {
			part = part,
			originalPartColor = part.Color,
			originalTransparency = part.Transparency,
			appearance = nil,
			originalAppearanceColor = nil,
			originalEmissiveStrength = nil,
			glowApplied = false,
			farColor = nil,
			nearColor = nil,
			layer = nil,
			active = false,
			connections = {},
		}
		modelState.parts[part] = state
		for _, attribute in
			{
				config.MINERAL_ATTRIBUTE,
				config.LAYER_ATTRIBUTE,
				config.FAR_COLOR_ATTRIBUTE,
				config.NEAR_COLOR_ATTRIBUTE,
			}
		do
			table.insert(
				state.connections,
				part:GetAttributeChangedSignal(attribute):Connect(function()
					refreshPart(modelState, state)
				end)
			)
		end
		refreshPart(modelState, state)
	end

	local function sampleModel(state: ModelState, snap: boolean)
		local rootPart = root
		if not state.model:IsDescendantOf(Workspace) or rootPart == nil or rootPart.Parent == nil then
			state.inWorkspace = state.model:IsDescendantOf(Workspace)
			state.target = 0
			state.alpha = 0
			state.distance = math.huge
			paintModel(state)
			return
		end
		state.inWorkspace = true
		local distance = (rootPart.Position - state.model:GetPivot().Position).Magnitude
		state.distance = distance
		state.target = Rules.GetAlpha(distance, config.NEAR_DISTANCE_STUDS, config.FAR_DISTANCE_STUDS)
		if snap then
			state.alpha = state.target
			paintModel(state)
		end
		paintGlow(state)
	end

	local function sampleAll(snap: boolean)
		for _, state in models do
			sampleModel(state, snap)
		end
	end

	local function removeModel(model: Model)
		local state = models[model]
		if state == nil then
			return
		end
		models[model] = nil
		for part in state.parts do
			removePart(state, part)
		end
		disconnectAll(state.connections)
		if model.Parent ~= nil then
			model:SetAttribute(config.ALPHA_ATTRIBUTE, state.originalAlphaAttribute)
		end
	end

	local function addModel(instance: Instance)
		if not instance:IsA("Model") or models[instance] ~= nil then
			return
		end
		local model = instance
		local state: ModelState = {
			model = model,
			parts = {},
			connections = {},
			alpha = 0,
			target = 0,
			lastPublishedAlpha = nil,
			originalAlphaAttribute = model:GetAttribute(config.ALPHA_ATTRIBUTE),
			inWorkspace = model:IsDescendantOf(Workspace),
			distance = math.huge,
			glowEligible = glowConfig ~= nil
				and model:GetAttribute(glowConfig.RESOURCE_ATTRIBUTE) == glowConfig.RESOURCE_ID,
		}
		models[model] = state
		if glowConfig ~= nil then
			local glow = glowConfig
			table.insert(
				state.connections,
				model:GetAttributeChangedSignal(glow.RESOURCE_ATTRIBUTE):Connect(function()
					state.glowEligible = model:GetAttribute(glow.RESOURCE_ATTRIBUTE) == glow.RESOURCE_ID
					paintGlow(state)
				end)
			)
		end
		table.insert(
			state.connections,
			model.DescendantAdded:Connect(function(descendant)
				if descendant:IsA("BasePart") then
					addPart(state, descendant)
				elseif
					descendant:IsA("SurfaceAppearance")
					and descendant.Parent ~= nil
					and descendant.Parent:IsA("BasePart")
				then
					local partState = state.parts[descendant.Parent]
					if partState ~= nil then
						refreshPart(state, partState)
					end
				end
			end)
		)
		table.insert(
			state.connections,
			model.DescendantRemoving:Connect(function(descendant)
				if descendant:IsA("BasePart") then
					removePart(state, descendant)
				elseif descendant:IsA("SurfaceAppearance") then
					-- Deferred removal can run after Parent is nil. Match the cached
					-- appearance, and ignore a stale removal after replacement won.
					for _, partState in state.parts do
						if partState.appearance == descendant then
							restorePart(partState)
							partState.appearance = nil
							partState.originalAppearanceColor = nil
							partState.originalEmissiveStrength = nil
							if partState.part.Parent ~= nil then
								for _, child in partState.part:GetChildren() do
									if child:IsA("SurfaceAppearance") and child ~= descendant then
										partState.appearance = child
										partState.originalAppearanceColor = child.Color
										partState.originalEmissiveStrength = child.EmissiveStrength
										break
									end
								end
							end
							paintPart(partState, state.alpha)
							paintGlow(state)
							break
						end
					end
				end
			end)
		)
		table.insert(
			state.connections,
			model.AncestryChanged:Connect(function()
				local nowInWorkspace = model:IsDescendantOf(Workspace)
				if nowInWorkspace ~= state.inWorkspace then
					sampleModel(state, nowInWorkspace)
				end
			end)
		)
		table.insert(
			state.connections,
			model.Destroying:Connect(function()
				removeModel(model)
			end)
		)
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") then
				addPart(state, descendant)
			end
		end
		sampleModel(state, true)
	end

	local function setCharacter(character: Model?)
		disconnectAll(characterConnections)
		root = nil
		if character ~= nil then
			local found = character:FindFirstChild("HumanoidRootPart")
			if found ~= nil and found:IsA("BasePart") then
				root = found
			end
			table.insert(
				characterConnections,
				character.ChildAdded:Connect(function(child)
					if child.Name == "HumanoidRootPart" and child:IsA("BasePart") then
						root = child
						sampleAll(true)
					end
				end)
			)
			table.insert(
				characterConnections,
				character.ChildRemoved:Connect(function(child)
					if child == root then
						root = nil
						sampleAll(true)
					end
				end)
			)
		end
		sampleAll(true)
	end

	local function start()
		if started or destroyed then
			return
		end
		started = true
		setCharacter(player.Character)
		table.insert(globalConnections, player.CharacterAdded:Connect(setCharacter))
		table.insert(
			globalConnections,
			player.CharacterRemoving:Connect(function()
				setCharacter(nil)
			end)
		)
		table.insert(globalConnections, CollectionService:GetInstanceAddedSignal(config.TAG):Connect(addModel))
		table.insert(
			globalConnections,
			CollectionService:GetInstanceRemovedSignal(config.TAG):Connect(function(instance)
				if instance:IsA("Model") then
					removeModel(instance)
				end
			end)
		)
		for _, instance in CollectionService:GetTagged(config.TAG) do
			addModel(instance)
		end
		table.insert(
			globalConnections,
			RunService.Heartbeat:Connect(function(dt)
				local glow = glowConfig
				local updateGlow = false
				if glow ~= nil and glow.ENABLED then
					pulseElapsed = (pulseElapsed + dt) % glow.PERIOD_SECONDS
					glowElapsed += dt
					updateGlow = glowElapsed >= glow.UPDATE_SECONDS
					if updateGlow then
						glowElapsed %= glow.UPDATE_SECONDS
					end
				end
				sampleElapsed += dt
				if sampleElapsed >= config.DISTANCE_UPDATE_SECONDS then
					sampleElapsed %= config.DISTANCE_UPDATE_SECONDS
					sampleAll(false)
				end
				-- Sampling is capped at 10 Hz. Only transitioning, cached mineral parts
				-- interpolate on Heartbeat; there is no per-frame hierarchy search.
				for _, state in models do
					if math.abs(state.target - state.alpha) > config.COLOR_EPSILON then
						state.alpha = Rules.SmoothAlpha(state.alpha, state.target, dt, config.RESPONSE_SECONDS)
						if math.abs(state.target - state.alpha) <= config.COLOR_EPSILON then
							state.alpha = state.target
						end
						paintModel(state)
					elseif updateGlow then
						-- Cached appearances update at 20 Hz; no lights, geometry, or per-frame allocations.
						paintGlow(state)
					end
				end
			end)
		)
	end

	local function destroy()
		if destroyed then
			return
		end
		destroyed = true
		started = false
		disconnectAll(globalConnections)
		disconnectAll(characterConnections)
		for model in models do
			removeModel(model)
		end
		root = nil
	end

	local function getStats(): Stats
		local modelCount = 0
		local partCount = 0
		local candidateCount = 0
		local connectionCount = #globalConnections + #characterConnections
		for _, state in models do
			modelCount += 1
			connectionCount += #state.connections
			for _, partState in state.parts do
				candidateCount += 1
				connectionCount += #partState.connections
				if partState.active then
					partCount += 1
				end
			end
		end
		return {
			trackedModels = modelCount,
			trackedParts = partCount,
			candidateParts = candidateCount,
			connections = connectionCount,
		}
	end

	return table.freeze({
		Start = start,
		Destroy = destroy,
		GetStats = getStats,
	})
end

return table.freeze(OreRevealPresentation)
