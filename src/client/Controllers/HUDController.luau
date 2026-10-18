--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local HUDHotbar = require(script.Parent.Parent.UI.HUD.HUDHotbar)
local HUDVitals = require(script.Parent.Parent.UI.HUD.HUDVitals)
local HUDDay = require(script.Parent.Parent.UI.HUD.HUDDay)
local HUDNotificationView = require(script.Parent.Parent.UI.HUD.HUDNotificationView)
local HUDHints = require(script.Parent.Parent.UI.HUD.HUDHints)
local HUDPanels = require(script.Parent.Parent.UI.HUD.HUDPanels)
local HUDCrewmates = require(script.Parent.Parent.UI.HUD.HUDCrewmates)

export type Stage = HUDConfig.Stage
export type Group = HUDConfig.Group

local NAMES = HUDConfig.NAMES
local ATTRIBUTES = HUDConfig.ATTRIBUTES
local localPlayer = Players.LocalPlayer
local changed = Instance.new("BindableEvent")
local HUDController = { Priority = HUDConfig.PRIORITY, Changed = changed.Event }

local playerGui: PlayerGui? = nil
local screenGui: ScreenGui? = nil
local root: Frame? = nil
local gameMap: Instance? = nil
local generatorMarker: BasePart? = nil
local stage: Stage = HUDConfig.STAGES.OPENING
local wholeVisible = false
local spectating = false
local craftingOutput = false
local warnedMissing = false
local initialized = false
local pieces: { [GuiObject]: Group } = {}
local guiConnections: { RBXScriptConnection } = {}
local mapConnections: { RBXScriptConnection } = {}
local markerConnection: RBXScriptConnection? = nil

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function hide(instance: Instance?): ()
	if instance and instance:IsA("GuiObject") then
		instance.Visible = false
	end
end

local function resolveStage(): Stage
	local phase = Workspace:GetAttribute(ATTRIBUTES.PHASE)
	local normalized = RunOpeningPresentationRules.NormalizePhase(phase)
	if normalized then
		return HUDConfig.PHASE_STAGES[normalized]
	end
	local marker = generatorMarker
	local startupRestored = marker ~= nil and marker:GetAttribute(ATTRIBUTES.STARTUP_POWER_RESTORED) == true
	return if RunOpeningPresentationRules.ShouldShowOperationalHud(phase, startupRestored)
		then HUDConfig.STAGES.FULL
		else HUDConfig.STAGES.OPENING
end

function HUDController.GetRoot(): Frame?
	return root
end

function HUDController.GetStage(): Stage
	return stage
end

-- This is stage eligibility; a group stays hidden until its view registers a piece.
function HUDController.IsGroupVisible(group: Group): boolean
	return wholeVisible
		and HUDConfig.STAGE_GROUPS[stage][group] == true
		and not (spectating and HUDConfig.SPECTATING_HIDDEN[group] == true)
		and (not craftingOutput or HUDConfig.CRAFTING_OUTPUT_GROUPS[group] == true)
end

local function applyVisibility(): ()
	local gui = screenGui
	local main = root
	if gui == nil then
		return
	end
	-- Panels own their open state; the controller only enforces whole-HUD hiding.
	if not wholeVisible or main == nil then
		hide(gui:FindFirstChild(NAMES.SETTINGS))
		hide(gui:FindFirstChild(NAMES.GUIDE))
	end
	if main == nil then
		gui.Enabled = false
		return
	end
	local registeredGroups: { [Group]: boolean } = {}
	for piece in pieces do
		local group: Group = pieces[piece]
		if piece:IsDescendantOf(main) then
			registeredGroups[group] = true
			piece.Visible = HUDController.IsGroupVisible(group)
		else
			pieces[piece] = nil
		end
	end
	for _, child in main:GetChildren() do
		if child:IsA("GuiObject") then
			local group: Group? = HUDConfig.GROUP_NAMES[child.Name] or pieces[child]
			child.Visible = group ~= nil and registeredGroups[group] == true and HUDController.IsGroupVisible(group)
		end
	end
	local notifications = main:FindFirstChild(NAMES.NOTIFICATIONS)
	hide(if notifications then notifications:FindFirstChild(NAMES.NOTIFICATION_TEMPLATE) else nil)
	local crewmatesHolder = main:FindFirstChild(NAMES.CREWMATES_HOLDER)
	local crewmates = if crewmatesHolder then crewmatesHolder:FindFirstChild(NAMES.CREWMATES) else nil
	hide(if crewmates then crewmates:FindFirstChild(NAMES.CREWMATE_TEMPLATE) else nil)
	local settings = gui:FindFirstChild(NAMES.SETTINGS)
	if settings then
		for _, descendant in settings:GetDescendants() do
			if descendant.Name == NAMES.SETTINGS_TEMPLATE then
				hide(descendant)
			end
		end
	end
	main.Visible = wholeVisible
	gui.Enabled = wholeVisible
end

local function refresh(forceChanged: boolean?): ()
	local gui = screenGui
	local main = if gui then gui:FindFirstChild(NAMES.MAIN) else nil
	local nextRoot = if main and main:IsA("Frame") then main else nil
	local rootChanged = root ~= nextRoot
	if rootChanged then
		root = nextRoot
		table.clear(pieces)
	end
	if nextRoot then
		for _, child in nextRoot:GetChildren() do
			if child.Name == NAMES.LINE and child:IsA("ImageLabel") then
				pieces[child] = "lines"
			end
		end
	end
	local nextStage: Stage = resolveStage()
	local nextSpectating = localPlayer:GetAttribute(ATTRIBUTES.RUN_PARTICIPANT) == true
		and localPlayer:GetAttribute(ATTRIBUTES.IS_ALIVE) ~= true
	local nextOutput = localPlayer:GetAttribute(ATTRIBUTES.CRAFTING_OUTPUT_ACTIVE) == true
	local crafting = localPlayer:GetAttribute(ATTRIBUTES.CRAFTING_ACTIVE) == true
		or localPlayer:GetAttribute(ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE) == true
	local cinematic = Workspace:GetAttribute(ATTRIBUTES.CINEMATIC_ACTIVE) == true
		or localPlayer:GetAttribute(ATTRIBUTES.RAID_CUTSCENE_ACTIVE) == true
		or localPlayer:GetAttribute(ATTRIBUTES.CONSTRUCTION_CAMERA_ACTIVE) == true
	local runState = Workspace:GetAttribute(ATTRIBUTES.RUN_STATE)
	local ended = (type(runState) == "string" and HUDConfig.RUN_ENDED_STATES[runState] == true)
		or localPlayer:GetAttribute(ATTRIBUTES.RECAP_VISIBLE) == true
	local nextVisible = nextRoot ~= nil and not cinematic and not ended and (not crafting or nextOutput)
	local stateChanged = rootChanged
		or nextStage ~= stage
		or nextSpectating ~= spectating
		or nextOutput ~= craftingOutput
		or nextVisible ~= wholeVisible
	stage = nextStage
	spectating = nextSpectating
	craftingOutput = nextOutput
	wholeVisible = nextVisible
	applyVisibility()
	if stateChanged or forceChanged then
		changed:Fire()
	end
end

-- Views re-register on Changed when GetRoot() changes. Unregistering hides their piece.
function HUDController.RegisterPiece(group: Group, piece: GuiObject): () -> ()
	local main = root
	if main == nil or not piece:IsDescendantOf(main) then
		piece.Visible = false
		return function(): () end
	end
	pieces[piece] = group
	applyVisibility()
	return function(): ()
		if pieces[piece] == group then
			pieces[piece] = nil
			piece.Visible = false
			applyVisibility()
		end
	end
end

local function bindHud(gui: ScreenGui?): ()
	if screenGui == gui then
		return
	end
	disconnectAll(guiConnections)
	if screenGui then
		screenGui.Enabled = false
	end
	screenGui = gui
	if gui then
		gui.Enabled = false
		-- Only top-level structure matters here. Views add many runtime descendants
		-- (previews, cloned rows), which must not each trigger a full refresh.
		table.insert(
			guiConnections,
			gui.ChildAdded:Connect(function(_child: Instance): ()
				refresh()
			end)
		)
		table.insert(
			guiConnections,
			gui.ChildRemoved:Connect(function(_child: Instance): ()
				refresh()
			end)
		)
		-- Cinematic leases may restore a stale Enabled value before clearing their active flag.
		table.insert(
			guiConnections,
			gui:GetPropertyChangedSignal("Enabled"):Connect(function(): ()
				if not wholeVisible and gui.Enabled then
					gui.Enabled = false
				end
			end)
		)
	end
	refresh(true)
end

local function findHud(): ()
	local container = playerGui
	local candidate = if container then container:FindFirstChild(NAMES.SCREEN_GUI) else nil
	bindHud(if candidate and candidate:IsA("ScreenGui") then candidate else nil)
	if screenGui == nil and not warnedMissing then
		warnedMissing = true
		warn(HUDConfig.MISSING_WARNING)
	end
end

local function bindMarker(): ()
	local map = gameMap
	local candidate = if map then map:FindFirstChild(NAMES.GENERATOR_MARKER) else nil
	local marker = if candidate and candidate:IsA("BasePart") then candidate else nil
	if marker ~= generatorMarker then
		if markerConnection then
			markerConnection:Disconnect()
			markerConnection = nil
		end
		generatorMarker = marker
		if marker then
			markerConnection = marker
				:GetAttributeChangedSignal(ATTRIBUTES.STARTUP_POWER_RESTORED)
				:Connect(function(): ()
					refresh()
				end)
		end
	end
	refresh()
end

local function bindMap(): ()
	local map = Workspace:FindFirstChild(NAMES.GAME_MAP)
	if map ~= gameMap then
		disconnectAll(mapConnections)
		gameMap = map
		if map then
			table.insert(mapConnections, map.ChildAdded:Connect(bindMarker))
			table.insert(mapConnections, map.ChildRemoved:Connect(bindMarker))
		end
	end
	bindMarker()
end

function HUDController.Init(): ()
	if initialized then
		return
	end
	initialized = true
	local container = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	playerGui = container
	for _, attribute in
		{
			ATTRIBUTES.RUN_PARTICIPANT,
			ATTRIBUTES.IS_ALIVE,
			ATTRIBUTES.RAID_CUTSCENE_ACTIVE,
			ATTRIBUTES.CONSTRUCTION_CAMERA_ACTIVE,
			ATTRIBUTES.CRAFTING_ACTIVE,
			ATTRIBUTES.CRAFTING_PRESENTATION_ACTIVE,
			ATTRIBUTES.CRAFTING_OUTPUT_ACTIVE,
			ATTRIBUTES.RECAP_VISIBLE,
		}
	do
		localPlayer:GetAttributeChangedSignal(attribute):Connect(function(): ()
			refresh()
		end)
	end
	for _, attribute in { ATTRIBUTES.PHASE, ATTRIBUTES.CINEMATIC_ACTIVE, ATTRIBUTES.RUN_STATE } do
		Workspace:GetAttributeChangedSignal(attribute):Connect(function(): ()
			refresh()
		end)
	end
	container.ChildAdded:Connect(function(child: Instance): ()
		if child.Name == NAMES.SCREEN_GUI and child:IsA("ScreenGui") then
			bindHud(child)
		end
	end)
	container.ChildRemoved:Connect(function(child: Instance): ()
		if child == screenGui then
			findHud()
		end
	end)
	Workspace.ChildAdded:Connect(function(child: Instance): ()
		if child.Name == NAMES.GAME_MAP then
			bindMap()
		end
	end)
	Workspace.ChildRemoved:Connect(function(child: Instance): ()
		if child == gameMap then
			bindMap()
		end
	end)
	bindMap()
	findHud()
	HUDHotbar.Start(HUDController)
	HUDVitals.Start(HUDController)
	HUDDay.Start(HUDController)
	HUDNotificationView.Start(HUDController)
	HUDHints.Start(HUDController)
	HUDPanels.Start(HUDController)
	HUDCrewmates.Start(HUDController)
end

return HUDController
