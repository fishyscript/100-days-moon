--!strict

-- The dev panel's Hide UI (docs/specs/dev-panel.md "Camera tab"): hides every gui in PlayerGui
-- (including ones made later), Roblox's CoreGui and top bar, ProximityPrompts, world billboards,
-- other players' name tags and the tutorial guidance. Only this player's screen changes.
--
-- It puts back only what it hid itself, so it doesn't fight the game's own cutscene hiding: a gui
-- a cutscene already hid is left to the cutscene, unless the game switches it on while hidden. If
-- the game's cutscene lease is active when the panel shows UI again, the restore waits until the
-- lease ends, so the lease's own restore can't hide things again.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local DevPanelView = require(script.Parent.DevPanelView)

local GUIDANCE_ATTRIBUTE: string = GameConfig.FOUNDATION.TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME
local RESTORE_POLL_SECONDS = 0.25

export type Options = {
	-- True while the game's own cutscene hiding holds the screen (nil in the lobby).
	externalHideActive: (() -> boolean)?,
}

type LayerRecord = {
	connection: RBXScriptConnection,
	-- True when this module turned it off, so the restore turns it back on.
	owned: boolean,
}

local DevHideUI = {}

local player = Players.LocalPlayer
local hidden = false
-- True between showing UI again and the deferred restore (a cutscene held the screen).
local restorePending = false
local restoreGeneration = 0
local options: Options = {}
local layers: { [LayerCollector]: LayerRecord } = {}
local hiddenBillboards: { [BillboardGui]: boolean } = {}
local hiddenNametags: { [Humanoid]: Enum.HumanoidDisplayDistanceType } = {}
local coreGuiHidden: { Enum.CoreGuiType } = {}
local topbarHidden = false
local promptsHidden = false
local guidanceWas: any = nil
local connections: { RBXScriptConnection } = {}

local function isPanelGui(layer: Instance): boolean
	local current: Instance? = layer
	while current ~= nil do
		if current:GetAttribute(DevPanelView.GUI_ATTRIBUTE) == true then
			return true
		end
		current = current.Parent
	end
	return false
end

local function hideLayer(layer: LayerCollector)
	if layers[layer] ~= nil or isPanelGui(layer) then
		return
	end
	local record: LayerRecord
	record = {
		owned = layer.Enabled,
		connection = layer:GetPropertyChangedSignal("Enabled"):Connect(function()
			if hidden and layer.Enabled then
				-- The game wants it shown: hide it now and show it again on restore.
				record.owned = true
				layer.Enabled = false
			end
		end),
	}
	layers[layer] = record
	if layer.Enabled then
		layer.Enabled = false
	end
end

local function hideBillboard(billboard: BillboardGui)
	if hiddenBillboards[billboard] or not billboard.Enabled then
		return
	end
	hiddenBillboards[billboard] = true
	billboard.Enabled = false
end

local function hideNametag(character: Model?)
	if character == nil or character == player.Character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil and hiddenNametags[humanoid] == nil then
		hiddenNametags[humanoid] = humanoid.DisplayDistanceType
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
end

local function hideCoreGui()
	table.clear(coreGuiHidden)
	for _, coreGuiType in Enum.CoreGuiType:GetEnumItems() do
		if coreGuiType == Enum.CoreGuiType.All then
			continue
		end
		local ok, enabled = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, coreGuiType)
		if ok and enabled == true then
			table.insert(coreGuiHidden, coreGuiType)
			pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreGuiType, false)
		end
	end
	local ok, topbar = pcall(StarterGui.GetCore, StarterGui, "TopbarEnabled")
	topbarHidden = ok and topbar == true
	if topbarHidden then
		pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", false)
	end
	promptsHidden = ProximityPromptService.Enabled
	ProximityPromptService.Enabled = false
end

local function restoreAll()
	restorePending = false
	for layer, record in layers do
		record.connection:Disconnect()
		if record.owned and layer.Parent ~= nil then
			layer.Enabled = true
		end
	end
	table.clear(layers)
	for billboard in hiddenBillboards do
		if billboard.Parent ~= nil then
			billboard.Enabled = true
		end
	end
	table.clear(hiddenBillboards)
	for humanoid, displayType in hiddenNametags do
		if humanoid.Parent ~= nil then
			humanoid.DisplayDistanceType = displayType
		end
	end
	table.clear(hiddenNametags)
	for _, coreGuiType in coreGuiHidden do
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, coreGuiType, true)
	end
	table.clear(coreGuiHidden)
	if topbarHidden then
		pcall(StarterGui.SetCore, StarterGui, "TopbarEnabled", true)
		topbarHidden = false
	end
	if promptsHidden then
		ProximityPromptService.Enabled = true
		promptsHidden = false
	end
	if player:GetAttribute(GUIDANCE_ATTRIBUTE) == false and guidanceWas ~= false then
		player:SetAttribute(GUIDANCE_ATTRIBUTE, guidanceWas)
	end
	guidanceWas = nil
end

local function watchWhileHidden()
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui ~= nil then
		for _, descendant in playerGui:GetDescendants() do
			if descendant:IsA("LayerCollector") then
				hideLayer(descendant)
			end
		end
		table.insert(
			connections,
			playerGui.DescendantAdded:Connect(function(descendant: Instance)
				if hidden and descendant:IsA("LayerCollector") then
					hideLayer(descendant)
				end
			end)
		)
	end
	-- A one-off scan when hiding; new billboards are caught as they appear.
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("BillboardGui") then
			hideBillboard(descendant)
		end
	end
	table.insert(
		connections,
		Workspace.DescendantAdded:Connect(function(descendant: Instance)
			if hidden and descendant:IsA("BillboardGui") then
				hideBillboard(descendant)
			end
		end)
	)
	for _, other in Players:GetPlayers() do
		hideNametag(other.Character)
		table.insert(
			connections,
			other.CharacterAdded:Connect(function(character: Model)
				if hidden then
					hideNametag(character)
				end
			end)
		)
	end
	table.insert(
		connections,
		Players.PlayerAdded:Connect(function(other: Player)
			table.insert(
				connections,
				other.CharacterAdded:Connect(function(character: Model)
					if hidden then
						hideNametag(character)
					end
				end)
			)
		end)
	)
	table.insert(
		connections,
		player:GetAttributeChangedSignal(GUIDANCE_ATTRIBUTE):Connect(function()
			local value = player:GetAttribute(GUIDANCE_ATTRIBUTE)
			if hidden and value ~= false then
				-- The tutorial wrote a new value: remember it for the restore, keep it off now.
				guidanceWas = value
				player:SetAttribute(GUIDANCE_ATTRIBUTE, false)
			end
		end)
	)
end

function DevHideUI.Configure(nextOptions: Options)
	options = nextOptions
end

function DevHideUI.IsHidden(): boolean
	return hidden
end

function DevHideUI.SetHidden(nextHidden: boolean)
	if hidden == nextHidden then
		return
	end
	hidden = nextHidden
	restoreGeneration += 1
	if nextHidden then
		-- Hiding again before a deferred restore ran: the saved states are still the right ones.
		if not restorePending then
			hideCoreGui()
			guidanceWas = player:GetAttribute(GUIDANCE_ATTRIBUTE)
		end
		restorePending = false
		player:SetAttribute(GUIDANCE_ATTRIBUTE, false)
		watchWhileHidden()
		return
	end
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	local externalHideActive = options.externalHideActive
	if externalHideActive == nil or not externalHideActive() then
		restoreAll()
		return
	end
	-- A cutscene holds the screen: put things back once it lets go.
	restorePending = true
	local generation = restoreGeneration
	task.spawn(function()
		while generation == restoreGeneration and externalHideActive() do
			task.wait(RESTORE_POLL_SECONDS)
		end
		if generation == restoreGeneration and not hidden then
			restoreAll()
		end
	end)
end

return DevHideUI
