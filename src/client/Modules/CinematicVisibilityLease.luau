--!strict

local GuiService = game:GetService("GuiService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local StarterGui = game:GetService("StarterGui")

type LayerState = {
	layer: LayerCollector,
	enabled: boolean,
	connection: RBXScriptConnection?,
}

local CUTSCENE_OVERLAY_ATTRIBUTE = "RaidCutsceneOverlay"

local CinematicVisibilityLease = {}

local nextToken = 0
local activeToken: number? = nil
local layerStates: { LayerState } = {}
local layerStateByInstance: { [LayerCollector]: LayerState } = {}
local descendantAddedConnection: RBXScriptConnection? = nil
local coreGuiStates: { [Enum.CoreGuiType]: boolean } = {}
local topbarWasEnabled: boolean? = nil
local promptServiceWasEnabled: boolean? = nil
local selectedObjectBeforeLease: GuiObject? = nil
local restoring = false

local function setLayerEnabled(layer: LayerCollector, enabled: boolean)
	layer.Enabled = enabled
end

local function isPreservedLayer(layer: LayerCollector): boolean
	local current: Instance? = layer
	while current ~= nil do
		if current:GetAttribute(CUTSCENE_OVERLAY_ATTRIBUTE) == true then
			return true
		end
		current = current.Parent
	end
	return false
end

local function suppressLayer(layer: LayerCollector)
	if restoring or activeToken == nil or isPreservedLayer(layer) then
		return
	end
	local existing = layerStateByInstance[layer]
	if existing ~= nil then
		if layer.Enabled then
			setLayerEnabled(layer, false)
		end
		return
	end

	local state: LayerState = {
		layer = layer,
		enabled = layer.Enabled,
		connection = nil,
	}
	layerStateByInstance[layer] = state
	table.insert(layerStates, state)
	setLayerEnabled(layer, false)
	state.connection = layer:GetPropertyChangedSignal("Enabled"):Connect(function()
		pcall(function()
			if not restoring and activeToken ~= nil and layer.Parent ~= nil and layer.Enabled then
				setLayerEnabled(layer, false)
			end
		end)
	end)
end

local function suppressCoreGui()
	table.clear(coreGuiStates)
	for _, coreGuiType in Enum.CoreGuiType:GetEnumItems() do
		if coreGuiType == Enum.CoreGuiType.All then
			continue
		end
		local success, enabled = pcall(function()
			return StarterGui:GetCoreGuiEnabled(coreGuiType)
		end)
		if success and type(enabled) == "boolean" then
			coreGuiStates[coreGuiType] = enabled
			pcall(function()
				StarterGui:SetCoreGuiEnabled(coreGuiType, false)
			end)
		end
	end

	local success, enabled = pcall(function()
		return StarterGui:GetCore("TopbarEnabled")
	end)
	if success and type(enabled) == "boolean" then
		topbarWasEnabled = enabled
		pcall(function()
			StarterGui:SetCore("TopbarEnabled", false)
		end)
	end
	local promptSuccess, promptEnabled = pcall(function()
		return ProximityPromptService.Enabled
	end)
	if promptSuccess and type(promptEnabled) == "boolean" then
		promptServiceWasEnabled = promptEnabled
		pcall(function()
			ProximityPromptService.Enabled = false
		end)
	end
end

local function restoreCoreGui()
	for coreGuiType, enabled in coreGuiStates do
		pcall(function()
			StarterGui:SetCoreGuiEnabled(coreGuiType, enabled)
		end)
	end
	table.clear(coreGuiStates)

	local topbarEnabled = topbarWasEnabled
	topbarWasEnabled = nil
	if topbarEnabled ~= nil then
		pcall(function()
			StarterGui:SetCore("TopbarEnabled", topbarEnabled)
		end)
	end

	local promptsEnabled = promptServiceWasEnabled
	promptServiceWasEnabled = nil
	if promptsEnabled ~= nil then
		pcall(function()
			ProximityPromptService.Enabled = promptsEnabled
		end)
	end
end

local function releaseActiveLease(token: number)
	if activeToken ~= token then
		return
	end
	activeToken = nil
	restoring = true

	local addedConnection = descendantAddedConnection
	descendantAddedConnection = nil
	if addedConnection ~= nil then
		pcall(function()
			addedConnection:Disconnect()
		end)
	end
	for _, state in layerStates do
		local connection = state.connection
		state.connection = nil
		if connection ~= nil then
			pcall(function()
				connection:Disconnect()
			end)
		end
	end
	-- Two passes preserve exact authored states when one HUD mirrors another's Enabled property.
	for _ = 1, 2 do
		for _, state in layerStates do
			pcall(function()
				if state.layer.Parent ~= nil then
					state.layer.Enabled = state.enabled
				end
			end)
		end
	end
	table.clear(layerStates)
	table.clear(layerStateByInstance)
	pcall(restoreCoreGui)

	local previousSelection = selectedObjectBeforeLease
	selectedObjectBeforeLease = nil
	pcall(function()
		if previousSelection ~= nil and previousSelection.Parent ~= nil and previousSelection.Selectable then
			GuiService.SelectedObject = previousSelection
		else
			GuiService.SelectedObject = nil
		end
	end)
	restoring = false
end

function CinematicVisibilityLease.Acquire(playerGui: PlayerGui): number
	if activeToken ~= nil then
		error("[CinematicVisibilityLease] A visibility lease is already active", 2)
	end

	nextToken += 1
	local token = nextToken
	activeToken = token
	restoring = false
	local acquired, result = xpcall(function()
		selectedObjectBeforeLease = GuiService.SelectedObject
		GuiService.SelectedObject = nil

		for _, descendant in playerGui:GetDescendants() do
			if descendant:IsA("LayerCollector") then
				suppressLayer(descendant)
			end
		end
		descendantAddedConnection = playerGui.DescendantAdded:Connect(function(descendant: Instance)
			if descendant:IsA("LayerCollector") then
				pcall(suppressLayer, descendant)
			end
		end)
		suppressCoreGui()
	end, debug.traceback)
	if not acquired then
		releaseActiveLease(token)
		error(`[CinematicVisibilityLease] Could not acquire visibility lease:\n{tostring(result)}`, 2)
	end
	return token
end

function CinematicVisibilityLease.Release(token: number)
	releaseActiveLease(token)
end

function CinematicVisibilityLease.IsActive(): boolean
	return activeToken ~= nil
end

return CinematicVisibilityLease
