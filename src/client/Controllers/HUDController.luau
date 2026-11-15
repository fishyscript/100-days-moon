--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local HUDHotbar = require(script.Parent.Parent.UI.HUD.HUDHotbar)
local HUDVitals = require(script.Parent.Parent.UI.HUD.HUDVitals)
local HUDDay = require(script.Parent.Parent.UI.HUD.HUDDay)
local HUDClock = require(script.Parent.Parent.UI.HUD.HUDClock)
local HUDNotificationView = require(script.Parent.Parent.UI.HUD.HUDNotificationView)
local HUDHints = require(script.Parent.Parent.UI.HUD.HUDHints)
local HUDPanels = require(script.Parent.Parent.UI.HUD.HUDPanels)
local HUDResponsive = require(script.Parent.Parent.UI.HUD.HUDResponsive)
local HUDCrewmates = require(script.Parent.Parent.UI.HUD.HUDCrewmates)
local HUDResults = require(script.Parent.Parent.UI.HUD.HUDResults)
local HUDBanner = require(script.Parent.Parent.UI.HUD.HUDBanner)
local HUDMotion = require(script.Parent.Parent.UI.HUD.HUDMotion)
local HUDMotionProxy = require(script.Parent.Parent.UI.HUD.HUDMotionProxy)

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
local resultsVisible = false
-- Settings or Guide open: every Main group leaves as it does for the fabricator and comes back
-- with the same arrivals on close. The ScreenGui stays up, since the panels are Main's siblings.
local panelOpen = false
local spectating = false
local craftingOutput = false
-- A day or raid banner is on screen (HUDBanner); HUDConfig.BANNER.HIDDEN_GROUPS step aside.
local bannerShowing = false
local warnedMissing = false
local initialized = false
local pieces: { [GuiObject]: Group } = {}
type PieceState = {
	visible: boolean,
	revision: number,
	handles: { HUDMotion.Handle },
	revealed: boolean,
	proxies: { GuiObject },
}
local pieceStates: { [GuiObject]: PieceState } = {}
local pendingRemovals: { { piece: GuiObject, state: PieceState, instance: Instance } } = {}
local removalFlushQueued = false
local positions: { [GuiObject]: UDim2 } = {}
local inputStates: { [GuiObject]: { active: boolean, interactable: boolean } } = {}
local motion: HUDMotion.Motion? = nil
local proxy: HUDMotionProxy.Scope? = nil
local intro = false
local fullReveal = false
local revealStarted: number? = nil
local pieceConnections: { [GuiObject]: { RBXScriptConnection } } = {}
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

-- Whether the gameplay HUD is showing at all. World UI that follows the HUD, such as the
-- enemy health bars, reads this and listens to Changed.
function HUDController.IsVisible(): boolean
	return wholeVisible and not panelOpen
end

-- Whether a group belongs on screen now, an open panel aside. HUDPanels keeps a panel open
-- while its buttons are eligible, even though they hide behind it.
function HUDController.IsGroupEligible(group: Group): boolean
	return wholeVisible
		and HUDConfig.STAGE_GROUPS[stage][group] == true
		and not (spectating and HUDConfig.SPECTATING_HIDDEN[group] == true)
		and (not craftingOutput or HUDConfig.CRAFTING_OUTPUT_GROUPS[group] == true)
		and not (bannerShowing and HUDConfig.BANNER.HIDDEN_GROUPS[group] == true)
end

-- This is stage eligibility; a group stays hidden until its view registers a piece.
function HUDController.IsGroupVisible(group: Group): boolean
	return not panelOpen and HUDController.IsGroupEligible(group)
end

-- Used by the guide attention pulse so it follows, rather than cancels, arrival.
function HUDController.GetRevealDelay(group: Group): number
	if not intro then
		return 0
	end
	if group == "buttons" then
		local remaining = if revealStarted
			then math.max(0, HUDConfig.MOTION.REVEAL.BUTTONS - (os.clock() - revealStarted))
			else 0
		return remaining + HUDConfig.MOTION.BUTTON_IN.DURATION
	end
	return 0
end

local function forgetPiece(piece: GuiObject): ()
	local state = pieceStates[piece]
	if state then
		state.revision += 1
		for _, handle in state.handles do
			handle:Cancel()
		end
		if proxy then
			for _, row in state.proxies do
				proxy:cancel(row)
			end
		end
	end
	local connections = pieceConnections[piece]
	if connections then
		disconnectAll(connections)
		pieceConnections[piece] = nil
	end
	pieces[piece], pieceStates[piece] = nil, nil
	local descendants = piece:GetDescendants()
	table.insert(descendants, piece)
	for _, instance in descendants do
		local cursor: Instance? = instance
		local presentation = false
		while cursor and cursor ~= piece do
			if cursor.Name == HUDConfig.MOTION.PROXY_NAME then
				presentation = true
				break
			end
			cursor = cursor.Parent
		end
		if not presentation and instance:IsA("GuiObject") then
			local saved = inputStates[instance]
			if saved then
				instance.Active, instance.Interactable = saved.active, saved.interactable
			end
			positions[instance], inputStates[instance] = nil, nil
		end
	end
	if motion then
		motion:forget(piece, true)
	end
end

local function inputAvailable(piece: GuiObject, available: boolean): ()
	local descendants = piece:GetDescendants()
	table.insert(descendants, piece)
	for _, instance in descendants do
		local cursor: Instance? = instance
		local presentation = false
		while cursor and cursor ~= piece do
			if cursor.Name == HUDConfig.MOTION.PROXY_NAME then
				presentation = true
				break
			end
			cursor = cursor.Parent
		end
		if not presentation and instance:IsA("GuiObject") then
			local saved = inputStates[instance]
			if not saved then
				saved = { active = instance.Active, interactable = instance.Interactable }
				inputStates[instance] = saved
			end
			instance.Active = available and saved.active
			instance.Interactable = available and saved.interactable
		end
	end
end

local function flushRemovals(): ()
	for _, removal in pendingRemovals do
		local piece, state, instance = removal.piece, removal.state, removal.instance
		if pieceStates[piece] == state and not instance:IsDescendantOf(piece) then
			if motion then
				motion:forget(instance, true)
			end
			local detached = instance:GetDescendants()
			table.insert(detached, instance)
			for _, descendant in detached do
				if descendant:IsA("GuiObject") then
					positions[descendant], inputStates[descendant] = nil, nil
				end
			end
		end
	end
	table.clear(pendingRemovals)
	removalFlushQueued = false
end

local function animatePiece(piece: GuiObject, group: Group, visible: boolean, arrivalOwnedByView: boolean?): ()
	local existing = pieceStates[piece]
	if existing and existing.visible == visible then
		return
	end
	local state: PieceState = existing
		or { visible = false, revision = 0, handles = {}, revealed = false, proxies = {} }
	if not existing then
		pieceStates[piece] = state
		pieceConnections[piece] = {
			piece.Destroying:Connect(function(): ()
				forgetPiece(piece)
			end),
			piece.DescendantRemoving:Connect(function(instance: Instance): ()
				table.insert(pendingRemovals, { piece = piece, state = state, instance = instance })
				if not removalFlushQueued then
					removalFlushQueued = true
					-- task.defer silently drops callbacks at Roblox's re-entrancy cap; delay resumes from the scheduler.
					task.delay(0, flushRemovals)
				end
			end),
			piece.AncestryChanged:Connect(function(): ()
				if root == nil or not piece:IsDescendantOf(root) then
					forgetPiece(piece)
				end
			end),
		}
	end
	state.visible = visible
	state.revision += 1
	local revision = state.revision
	for _, handle in state.handles do
		handle:Cancel()
	end
	table.clear(state.handles)
	if proxy then
		for _, row in state.proxies do
			proxy:cancel(row)
		end
	end
	table.clear(state.proxies)
	inputAvailable(piece, visible)
	local currentMotion = motion
	if not currentMotion then
		piece.Visible = visible
		return
	end
	local scope: HUDMotion.Motion = currentMotion
	local function track(handle: HUDMotion.Handle): ()
		table.insert(state.handles, handle)
	end
	local function slide(target: GuiObject, key: string, x: number, y: number, delay: number): ()
		local position = positions[target] or scope:basePosition(target)
		positions[target] = position
		scope:capture(target, { "Position" })
		target.Position = scope:offset(position, x, y)
		track(scope:play(target, { Position = position }, key, { delay = delay }))
	end
	local function arrive(target: GuiObject, key: string, x: number, y: number, delay: number): ()
		scope:setFade(target, 1)
		track(scope:fade(target, 0, key, { delay = delay }))
		slide(target, key, x, y, delay)
	end
	local function arriveRow(target: GuiObject, key: string, x: number, y: number, delay: number): ()
		local presenter = proxy
		if presenter then
			local token = presenter:prepare(target)
			if token then
				table.insert(state.proxies, target)
				presenter:reveal(token, key, x, y, delay)
			end
		end
	end
	if not visible then
		if not piece.Visible then
			return
		end
		local key = if group == "drop" or group == "hints" then "HINT_HIDE" else "GROUP_OUT"
		if group == "drop" then
			local position = positions[piece] or piece.Position
			positions[piece] = position
			track(scope:play(piece, { Position = scope:offset(position, 0, HUDConfig.MOTION.HINT_HIDE.OFFSET) }, key))
		end
		track(scope:fade(piece, 1, key))
		track(scope:after((HUDConfig.MOTION :: any)[key].DURATION, function(): ()
			if state.revision == revision and not state.visible then
				piece.Visible = false
				scope:restoreGroup(piece)
				if positions[piece] then
					piece.Position = positions[piece]
				end
			end
		end))
		return
	end
	-- Visibility and input are available before any visual delay/stagger.
	piece.Visible = true
	scope:restoreGroup(piece)
	local staged = fullReveal
		and not state.revealed
		and revealStarted ~= nil
		and os.clock() - revealStarted <= HUDConfig.MOTION.REVEAL.WINDOW
	state.revealed = true
	if not intro or arrivalOwnedByView then
		return
	end
	local config = HUDConfig.MOTION
	if group == "hotbar" then
		arrive(piece, "HOTBAR_IN", 0, config.HOTBAR_IN.OFFSET, 0)
	elseif group == "vitals" then
		for index, name in { HUDConfig.VITALS.HEALTH_NAME, HUDConfig.VITALS.HUNGER_NAME, HUDConfig.VITALS.OXYGEN_NAME } do
			local vital = piece:FindFirstChild(name)
			if vital and vital:IsA("GuiObject") then
				arriveRow(vital, "VITALS_IN", 0, config.VITALS_IN.OFFSET, (index - 1) * config.VITALS_IN.STAGGER)
			end
		end
	elseif group == "lines" then
		local main = root
		if main then
			local centerX = piece.AbsolutePosition.X + piece.AbsoluteSize.X / 2
			local centerY = piece.AbsolutePosition.Y + piece.AbsoluteSize.Y / 2
			local left = centerX < main.AbsolutePosition.X + main.AbsoluteSize.X / 2
			local bottom = centerY > main.AbsolutePosition.Y + main.AbsoluteSize.Y / 2
			local position = positions[piece] or piece.Position
			positions[piece] = position
			scope:capture(piece, { "Position" })
			local distance = if left
				then main.AbsolutePosition.X - piece.AbsolutePosition.X - piece.AbsoluteSize.X
				else main.AbsolutePosition.X + main.AbsoluteSize.X - piece.AbsolutePosition.X
			piece.Position =
				UDim2.new(position.X.Scale, position.X.Offset + distance, position.Y.Scale, position.Y.Offset)
			track(
				scope:play(
					piece,
					{ Position = position },
					"LINES_IN",
					{ delay = if bottom then config.LINES_IN.STAGGER else 0 }
				)
			)
		end
	elseif group == "day" or group == "clock" then
		arrive(piece, "DAY_IN", 0, -config.DAY_IN.OFFSET, if staged then config.REVEAL.DAY else 0)
	elseif group == "buttons" then
		for index, name in { HUDConfig.PANELS.GUIDE_BUTTON_NAME, HUDConfig.PANELS.SETTINGS_BUTTON_NAME } do
			local button = piece:FindFirstChild(name)
			local presenter = proxy
			if button and button:IsA("GuiObject") and presenter then
				local token = presenter:prepare(button)
				if token then
					table.insert(state.proxies, button)
					presenter:pop(
						token,
						"BUTTON_IN",
						config.BUTTON_IN.FROM_SCALE,
						1,
						(if staged then config.REVEAL.BUTTONS else 0) + (index - 1) * config.BUTTON_IN.STAGGER
					)
				end
			end
		end
	elseif group == "crewmates" then
		local list = piece:FindFirstChild(NAMES.CREWMATES)
		local rows: { GuiObject } = {}
		if list then
			for _, row in list:GetChildren() do
				if row:IsA("GuiObject") and row.Name ~= NAMES.CREWMATE_TEMPLATE then
					table.insert(rows, row)
				end
			end
		end
		table.sort(rows, function(a: GuiObject, b: GuiObject): boolean
			return a.LayoutOrder < b.LayoutOrder
		end)
		for index, row in rows do
			local visual = row:FindFirstChild(HUDConfig.CREWMATES.ROW_IMAGE_NAME)
			if visual and visual:IsA("GuiObject") then
				arrive(
					visual,
					"CREW_IN",
					config.CREW_IN.OFFSET,
					0,
					(if staged then config.REVEAL.CREWMATES else 0) + (index - 1) * config.CREW_IN.STAGGER
				)
			end
		end
	elseif group == "hints" and staged then
		local rows: { GuiObject } = {}
		for _, row in piece:GetChildren() do
			if row:IsA("GuiObject") then
				table.insert(rows, row)
			end
		end
		table.sort(rows, function(a: GuiObject, b: GuiObject): boolean
			return a.LayoutOrder < b.LayoutOrder
		end)
		for index, row in rows do
			arriveRow(
				row,
				"HINT_IN",
				-config.HINT_IN.OFFSET,
				0,
				config.REVEAL.HINTS + (index - 1) * config.HINT_IN.STAGGER
			)
		end
	elseif group == "drop" then
		arrive(piece, "HINT_SHOW", 0, config.HINT_SHOW.OFFSET, 0)
	elseif group == "hints" then
		scope:setFade(piece, 1)
		track(scope:fade(piece, 0, "HINT_SHOW"))
	end
end

local function applyVisibility(arrivalOwnedByView: GuiObject?): ()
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
			animatePiece(piece, group, HUDController.IsGroupVisible(group), piece == arrivalOwnedByView)
		else
			pieces[piece] = nil
		end
	end
	for _, child in main:GetChildren() do
		if child:IsA("GuiObject") then
			local group: Group? = HUDConfig.GROUP_NAMES[child.Name] or pieces[child]
			if pieces[child] == nil and pieceStates[child] == nil then
				child.Visible = group ~= nil and registeredGroups[group] == true and HUDController.IsGroupVisible(group)
			end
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
	gui.Enabled = wholeVisible or resultsVisible
end

local function refresh(forceChanged: boolean?): ()
	local gui = screenGui
	local main = if gui then gui:FindFirstChild(NAMES.MAIN) else nil
	local nextRoot = if main and main:IsA("Frame") then main else nil
	local rootChanged = root ~= nextRoot
	if rootChanged then
		if proxy then
			proxy:destroy()
			proxy = nil
		end
		for _, connections in pieceConnections do
			disconnectAll(connections)
		end
		table.clear(pieceConnections)
		if motion then
			motion:destroy()
		end
		for instance, saved in inputStates do
			instance.Active, instance.Interactable = saved.active, saved.interactable
		end
		table.clear(inputStates)
		table.clear(positions)
		table.clear(pieceStates)
		root = nextRoot
		motion = if nextRoot then HUDMotion.new(nextRoot, localPlayer) else nil
		proxy = if motion then HUDMotionProxy.new(motion) else nil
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
	fullReveal = not rootChanged and nextStage == HUDConfig.STAGES.FULL and stage ~= nextStage
	if fullReveal then
		revealStarted = os.clock()
	elseif rootChanged or nextStage ~= HUDConfig.STAGES.FULL then
		revealStarted = nil
	end
	intro = not rootChanged or nextStage == HUDConfig.STAGES.OPENING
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
	local nextVisible = nextRoot ~= nil
		and not cinematic
		and not ended
		and not resultsVisible
		and (not crafting or nextOutput)
	local nextPanelOpen = localPlayer:GetAttribute(ATTRIBUTES.PANEL_OPEN) == true
	local stateChanged = rootChanged
		or nextStage ~= stage
		or nextSpectating ~= spectating
		or nextOutput ~= craftingOutput
		or nextVisible ~= wholeVisible
		or nextPanelOpen ~= panelOpen
	stage = nextStage
	spectating = nextSpectating
	craftingOutput = nextOutput
	wholeVisible = nextVisible
	panelOpen = nextPanelOpen
	applyVisibility()
	if stateChanged or forceChanged then
		changed:Fire()
	end
end

local function setBannerShowing(showing: boolean): ()
	if bannerShowing ~= showing then
		bannerShowing = showing
		refresh(true)
	end
end

-- Results are siblings of Main. Keep the ScreenGui alive without exposing gameplay HUD pieces.
function HUDController.SetResultsVisible(visible: boolean): ()
	if resultsVisible == visible then
		return
	end
	resultsVisible = visible
	refresh()
end

-- Views re-register on Changed when GetRoot() changes. Unregistering hides their piece.
function HUDController.RegisterPiece(group: Group, piece: GuiObject, arrivalOwnedByView: boolean?): () -> ()
	local main = root
	if main == nil or not piece:IsDescendantOf(main) then
		piece.Visible = false
		return function(): () end
	end
	pieces[piece] = group
	applyVisibility(if arrivalOwnedByView then piece else nil)
	return function(): ()
		if pieces[piece] == group then
			pieces[piece] = nil
			animatePiece(piece, group, false)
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
				if not wholeVisible and not resultsVisible and gui.Enabled then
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
			ATTRIBUTES.PANEL_OPEN,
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
	-- First, so Main is already fitted when the views measure it.
	HUDResponsive.Start(HUDController)
	HUDHotbar.Start(HUDController)
	HUDVitals.Start(HUDController)
	HUDDay.Start(HUDController)
	HUDClock.Start(HUDController)
	HUDNotificationView.Start(HUDController)
	HUDHints.Start(HUDController)
	HUDPanels.Start(HUDController)
	HUDCrewmates.Start(HUDController)
	HUDResults.Start(HUDController)
	HUDBanner.Start(container, HUDController.GetRoot, HUDController.Changed, setBannerShowing)
end

return HUDController
