--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local PartyMenuPresentation = require(script.Parent.Parent.UI.PartyMenuPresentation)
local CONFIG = GameConfig.LOBBY_QUEUE
local QUEUE_UI_CONFIG = CONFIG.UI
local UI_CONFIG = CONFIG.PLAYER_LIST_UI
local LOCAL_PLAYER = Players.LocalPlayer

do
	local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
	local playerListGui =
		playerGui:WaitForChild(UI_CONFIG.SCREEN_GUI_NAME, QUEUE_UI_CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
	if playerListGui and playerListGui:IsA("ScreenGui") then
		playerListGui.Enabled = false
	end
end

local Network = require(ReplicatedStorage.Shared.Modules.Network)

type PartyRosterMember = {
	userId: number,
	username: string,
}

type PartyRosterStateData = {
	active: boolean,
	locked: boolean,
	capacity: number,
	leaderUserId: number,
	members: { PartyRosterMember },
}

type TweenBucket = { [string]: Tween }

type RowView = {
	slot: Frame,
	playerName: TextLabel,
	playerClass: TextLabel,
	kickButton: TextButton,
	rowStroke: UIStroke,
	kickStroke: UIStroke,
	interactionScale: UIScale,
	baseInteractionScale: number,
	baseSlotBackgroundColor: Color3,
	basePlayerNameColor: Color3,
	baseRowStrokeColor: Color3,
	baseKickBackgroundColor: Color3,
	baseKickTextColor: Color3,
	baseKickStrokeColor: Color3,
	memberUserId: number?,
	hovered: boolean,
}

local Packets = Network.Packets
local PartyRosterAction = Network.PartyRosterAction

local LobbyPlayerListController = {
	Priority = 110,
}

local screenGui: ScreenGui
local rowViews: { RowView } = {}

local rosterActive = false
local rosterLocked = false
local leaderUserId = 0
local partyCapacity = 0
local members: { PartyRosterMember } = {}

local requestPending = false
local requestRevision = 0
local disbandArmed = false
local disbandRevision = 0
local activeTweens: { [Instance]: TweenBucket } = {}

local renderAll: () -> ()

local function fail(message: string): never
	error(`[LobbyPlayerListController] {message}`, 3)
end

local function expectScreenGui(parent: Instance, name: string): ScreenGui
	local child = parent:WaitForChild(name, QUEUE_UI_CONFIG.INSTANCE_WAIT_TIMEOUT_SECONDS)
	if child == nil or not child:IsA("ScreenGui") then
		return fail(`{parent:GetFullName()}.{name} must be a ScreenGui`)
	end
	return child
end

local function expectFrame(parent: Instance, name: string): Frame
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("Frame") then
		return fail(`{parent:GetFullName()}.{name} must be a Frame`)
	end
	return child
end

local function expectTextButton(parent: Instance, name: string): TextButton
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("TextButton") then
		return fail(`{parent:GetFullName()}.{name} must be a TextButton`)
	end
	return child
end

local function expectTextLabel(parent: Instance, name: string): TextLabel
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("TextLabel") then
		return fail(`{parent:GetFullName()}.{name} must be a TextLabel`)
	end
	return child
end

local function expectUIStroke(parent: Instance, name: string): UIStroke
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("UIStroke") then
		return fail(`{parent:GetFullName()}.{name} must be a UIStroke`)
	end
	return child
end

local function isPositiveInteger(value: number): boolean
	return value > 0 and value % 1 == 0 and value == value and math.abs(value) ~= math.huge
end

local function playTween(target: Instance, channel: string, tweenInfo: TweenInfo, goals: { [string]: any })
	local bucket = activeTweens[target]
	if bucket == nil then
		bucket = {}
		activeTweens[target] = bucket
	end

	local previous = bucket[channel]
	if previous then
		previous:Cancel()
	end

	local tween = TweenService:Create(target, tweenInfo, goals)
	bucket[channel] = tween
	tween.Completed:Once(function()
		if bucket[channel] == tween then
			bucket[channel] = nil
		end
	end)
	tween:Play()
end

local function tweenState(target: Instance, goals: { [string]: any })
	playTween(
		target,
		"State",
		TweenInfo.new(QUEUE_UI_CONFIG.TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		goals
	)
end

local function cancelAllTweens()
	for _, bucket in activeTweens do
		for _, tween in bucket do
			tween:Cancel()
		end
	end
	table.clear(activeTweens)
end

local function getInteractionScale(button: GuiButton): (UIScale, number)
	local existing = button:FindFirstChild(UI_CONFIG.INTERACTION_SCALE_NAME)
	if existing ~= nil then
		if not existing:IsA("UIScale") then
			return fail(`{existing:GetFullName()} must be a UIScale`)
		end
		return existing, existing.Scale
	end

	local scale = Instance.new("UIScale")
	scale.Name = UI_CONFIG.INTERACTION_SCALE_NAME
	scale.Scale = 1
	scale.Parent = button
	return scale, 1
end

local function isPrimaryPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1
		or input.UserInputType == Enum.UserInputType.Touch
		or input.KeyCode == Enum.KeyCode.ButtonA
		or input.KeyCode == Enum.KeyCode.Return
		or input.KeyCode == Enum.KeyCode.Space
end

local function tweenPressed(view: RowView, pressed: boolean)
	playTween(
		view.interactionScale,
		"Press",
		TweenInfo.new(
			if pressed then QUEUE_UI_CONFIG.PRESS_IN_SECONDS else QUEUE_UI_CONFIG.PRESS_OUT_SECONDS,
			if pressed then Enum.EasingStyle.Quad else Enum.EasingStyle.Back,
			Enum.EasingDirection.Out
		),
		{
			Scale = if pressed
				then view.baseInteractionScale * QUEUE_UI_CONFIG.PRESS_SCALE
				else view.baseInteractionScale,
		}
	)
end

local function cancelDisbandConfirmation()
	disbandRevision += 1
	disbandArmed = false
end

local function clearSelectedObject()
	local selectedObject = GuiService.SelectedObject
	if selectedObject and selectedObject:IsDescendantOf(screenGui) then
		GuiService.SelectedObject = nil
	end
end

local function restoreRowImmediately(view: RowView)
	view.memberUserId = nil
	view.hovered = false
	view.slot.Visible = false
	view.slot.BackgroundColor3 = view.baseSlotBackgroundColor
	view.rowStroke.Color = view.baseRowStrokeColor
	view.playerName.Text = ""
	view.playerName.TextColor3 = view.basePlayerNameColor
	view.playerClass.Text = UI_CONFIG.CLASS_PLACEHOLDER_TEXT
	view.kickButton.Text = UI_CONFIG.DEFAULT_ACTION_TEXT
	view.kickButton.BackgroundColor3 = view.baseKickBackgroundColor
	view.kickButton.TextColor3 = view.baseKickTextColor
	view.kickStroke.Color = view.baseKickStrokeColor
	view.kickButton.Interactable = false
	view.kickButton.Selectable = false
	view.interactionScale.Scale = view.baseInteractionScale
end

local function cleanupPresentation()
	cancelDisbandConfirmation()
	requestRevision += 1
	requestPending = false
	cancelAllTweens()
	clearSelectedObject()

	for _, view in rowViews do
		restoreRowImmediately(view)
	end
	screenGui.Enabled = false
end

local function isButtonEnabled(view: RowView): boolean
	local memberUserId = view.memberUserId
	if not rosterActive or rosterLocked or requestPending or memberUserId == nil then
		return false
	end
	return leaderUserId == LOCAL_PLAYER.UserId or memberUserId == LOCAL_PLAYER.UserId
end

local function isDisbandRow(view: RowView): boolean
	return disbandArmed and leaderUserId == LOCAL_PLAYER.UserId and view.memberUserId == LOCAL_PLAYER.UserId
end

local function renderRow(view: RowView, member: PartyRosterMember?)
	view.memberUserId = if member then member.userId else nil
	view.slot.Visible = rosterActive and member ~= nil

	if member == nil or not rosterActive then
		view.playerName.Text = ""
		view.playerClass.Text = UI_CONFIG.CLASS_PLACEHOLDER_TEXT
		view.kickButton.Text = UI_CONFIG.DEFAULT_ACTION_TEXT
		view.kickButton.Interactable = false
		view.kickButton.Selectable = false
		view.hovered = false
		tweenPressed(view, false)
		return
	end

	view.playerName.Text = member.username
	local memberPlayer = Players:GetPlayerByUserId(member.userId)
	local classId = if memberPlayer then memberPlayer:GetAttribute("EquippedClassId") else nil
	local definition = if type(classId) == "string" then GameConfig.CLASSES.DEFINITIONS[classId] else nil
	view.playerClass.Text = if definition then definition.displayName else UI_CONFIG.CLASS_PLACEHOLDER_TEXT

	local leaderRow = member.userId == leaderUserId
	PartyMenuPresentation.RenderMember(view.slot, if definition then definition.icon else nil, leaderRow)
	local disbandRow = isDisbandRow(view)
	local enabled = isButtonEnabled(view)
	view.hovered = view.hovered and enabled
	view.kickButton.Interactable = enabled
	view.kickButton.Selectable = enabled
	view.kickButton.Text = if disbandRow then UI_CONFIG.DISBAND_ARMED_TEXT else UI_CONFIG.DEFAULT_ACTION_TEXT

	local rowBackgroundColor = if disbandRow
		then UI_CONFIG.DISBAND_ARMED_BACKGROUND_COLOR
		elseif leaderRow then UI_CONFIG.LEADER_BACKGROUND_COLOR
		else view.baseSlotBackgroundColor
	local rowStrokeColor = if disbandRow
		then UI_CONFIG.DISBAND_ARMED_STROKE_COLOR
		elseif leaderRow then UI_CONFIG.LEADER_ACCENT_COLOR
		else view.baseRowStrokeColor
	local playerNameColor = if disbandRow
		then UI_CONFIG.DISBAND_ARMED_TEXT_COLOR
		elseif leaderRow then UI_CONFIG.LEADER_ACCENT_COLOR
		else view.basePlayerNameColor

	local kickBackgroundColor: Color3
	local kickTextColor: Color3
	local kickStrokeColor: Color3
	if disbandRow then
		kickBackgroundColor = UI_CONFIG.DISBAND_ARMED_BACKGROUND_COLOR
		kickTextColor = UI_CONFIG.DISBAND_ARMED_TEXT_COLOR
		kickStrokeColor = UI_CONFIG.DISBAND_ARMED_STROKE_COLOR
	elseif not enabled then
		kickBackgroundColor = UI_CONFIG.DISABLED_BUTTON_BACKGROUND_COLOR
		kickTextColor = UI_CONFIG.DISABLED_BUTTON_TEXT_COLOR
		kickStrokeColor = UI_CONFIG.DISABLED_BUTTON_STROKE_COLOR
	elseif view.hovered then
		kickBackgroundColor = UI_CONFIG.REMOVE_HOVER_BACKGROUND_COLOR
		kickTextColor = UI_CONFIG.REMOVE_HOVER_TEXT_COLOR
		kickStrokeColor = UI_CONFIG.REMOVE_HOVER_STROKE_COLOR
	else
		kickBackgroundColor = view.baseKickBackgroundColor
		kickTextColor = view.baseKickTextColor
		kickStrokeColor = view.baseKickStrokeColor
	end

	tweenState(view.slot, {
		BackgroundColor3 = rowBackgroundColor,
	})
	tweenState(view.rowStroke, {
		Color = rowStrokeColor,
	})
	tweenState(view.playerName, {
		TextColor3 = playerNameColor,
	})
	tweenState(view.kickButton, {
		BackgroundColor3 = kickBackgroundColor,
		TextColor3 = kickTextColor,
	})
	tweenState(view.kickStroke, {
		Color = kickStrokeColor,
	})

	if not enabled then
		tweenPressed(view, false)
	end
end

renderAll = function()
	if not rosterActive then
		cleanupPresentation()
		return
	end

	screenGui.Enabled = true
	PartyMenuPresentation.RenderRoster(screenGui, #members, partyCapacity)
	for index, view in rowViews do
		renderRow(view, members[index])
	end

	local selectedObject = GuiService.SelectedObject
	if
		selectedObject
		and selectedObject:IsDescendantOf(screenGui)
		and selectedObject:IsA("GuiButton")
		and not selectedObject.Selectable
	then
		GuiService.SelectedObject = nil
	end
end

local function sendRemoveRequest(targetUserId: number)
	if not rosterActive or rosterLocked or requestPending or not isPositiveInteger(targetUserId) then
		return
	end

	requestPending = true
	requestRevision += 1
	local revision = requestRevision
	for _, view in rowViews do
		view.hovered = false
		tweenPressed(view, false)
	end
	renderAll()

	Packets.PartyRosterRequest.send({
		action = PartyRosterAction.Remove,
		targetUserId = targetUserId,
	})

	task.delay(QUEUE_UI_CONFIG.REQUEST_TIMEOUT_SECONDS, function()
		if requestRevision ~= revision or not requestPending or not rosterActive then
			return
		end
		requestPending = false
		renderAll()
	end)
end

local function armDisbandConfirmation()
	cancelDisbandConfirmation()
	disbandArmed = true
	local revision = disbandRevision
	renderAll()

	task.delay(UI_CONFIG.DISBAND_CONFIRM_SECONDS, function()
		if disbandRevision ~= revision or not disbandArmed then
			return
		end
		disbandArmed = false
		renderAll()
	end)
end

local function activateRow(view: RowView)
	local targetUserId = view.memberUserId
	if targetUserId == nil or not isButtonEnabled(view) then
		return
	end

	local isLeaderSelf = leaderUserId == LOCAL_PLAYER.UserId and targetUserId == LOCAL_PLAYER.UserId
	if isLeaderSelf and not disbandArmed then
		armDisbandConfirmation()
		return
	end

	cancelDisbandConfirmation()
	sendRemoveRequest(targetUserId)
end

local function bindRowInteraction(view: RowView)
	local button = view.kickButton
	button.AutoButtonColor = false
	button.Active = true

	local function renderCurrentRow()
		local memberUserId = view.memberUserId
		if memberUserId then
			for _, member in members do
				if member.userId == memberUserId then
					renderRow(view, member)
					return
				end
			end
		end
		renderRow(view, nil)
	end

	button.MouseEnter:Connect(function()
		view.hovered = isButtonEnabled(view)
		renderCurrentRow()
	end)
	button.MouseLeave:Connect(function()
		view.hovered = false
		tweenPressed(view, false)
		renderCurrentRow()
	end)
	button.SelectionGained:Connect(function()
		view.hovered = isButtonEnabled(view)
		renderCurrentRow()
	end)
	button.SelectionLost:Connect(function()
		view.hovered = false
		tweenPressed(view, false)
		renderCurrentRow()
	end)
	button.InputBegan:Connect(function(input: InputObject)
		if not isPrimaryPress(input) or not isButtonEnabled(view) then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			view.hovered = true
			renderCurrentRow()
		end
		tweenPressed(view, true)
	end)
	button.InputEnded:Connect(function(input: InputObject)
		if not isPrimaryPress(input) then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			view.hovered = false
			renderCurrentRow()
		end
		tweenPressed(view, false)
	end)
	button.Activated:Connect(function()
		activateRow(view)
	end)
end

local function makeRowView(rows: Frame, index: number): RowView
	local slotName = string.format("%s%02d", UI_CONFIG.SLOT_NAME_PREFIX, index)
	local slot = expectFrame(rows, slotName)
	local identity = expectFrame(slot, UI_CONFIG.IDENTITY_NAME)
	local playerName = expectTextLabel(identity, UI_CONFIG.PLAYER_NAME_LABEL_NAME)
	local classBadge = expectFrame(identity, UI_CONFIG.CLASS_BADGE_NAME)
	local playerClass = expectTextLabel(classBadge, UI_CONFIG.PLAYER_CLASS_LABEL_NAME)
	local kickButton = expectTextButton(slot, UI_CONFIG.KICK_BUTTON_NAME)
	local rowStroke = expectUIStroke(slot, UI_CONFIG.ROW_STROKE_NAME)
	local kickStroke = expectUIStroke(kickButton, UI_CONFIG.KICK_STROKE_NAME)
	local interactionScale, baseInteractionScale = getInteractionScale(kickButton)

	return {
		slot = slot,
		playerName = playerName,
		playerClass = playerClass,
		kickButton = kickButton,
		rowStroke = rowStroke,
		kickStroke = kickStroke,
		interactionScale = interactionScale,
		baseInteractionScale = baseInteractionScale,
		baseSlotBackgroundColor = slot.BackgroundColor3,
		basePlayerNameColor = playerName.TextColor3,
		baseRowStrokeColor = rowStroke.Color,
		baseKickBackgroundColor = kickButton.BackgroundColor3,
		baseKickTextColor = kickButton.TextColor3,
		baseKickStrokeColor = kickStroke.Color,
		memberUserId = nil,
		hovered = false,
	}
end

local function resolveUI(playerGui: PlayerGui)
	screenGui = expectScreenGui(playerGui, UI_CONFIG.SCREEN_GUI_NAME)
	PartyMenuPresentation.PrepareRoster(screenGui)
	screenGui.ResetOnSpawn = false
	screenGui.Enabled = false

	local panel = expectFrame(screenGui, UI_CONFIG.PANEL_NAME)
	local content = expectFrame(panel, UI_CONFIG.CONTENT_NAME)
	local rowsContainer = expectFrame(content:WaitForChild("RosterViewport"), UI_CONFIG.ROWS_NAME)

	for index = 1, CONFIG.MAX_PARTY_SIZE do
		local view = makeRowView(rowsContainer, index)
		table.insert(rowViews, view)
	end
end

local function validateConfig()
	if CONFIG.MAX_PARTY_SIZE < 1 or UI_CONFIG.DISBAND_CONFIRM_SECONDS <= 0 then
		error("[LobbyPlayerListController] Lobby player-list configuration is invalid", 2)
	end
end

local function applyRosterState(data: PartyRosterStateData)
	cancelDisbandConfirmation()
	requestRevision += 1
	requestPending = false

	if not data.active then
		rosterActive = false
		rosterLocked = false
		leaderUserId = 0
		partyCapacity = 0
		table.clear(members)
		cleanupPresentation()
		return
	end

	local normalizedMembers: { PartyRosterMember } = {}
	local seenUserIds: { [number]: boolean } = {}
	local localPlayerIncluded = false
	local leaderIncluded = false
	for _, member in data.members do
		if #normalizedMembers >= CONFIG.MAX_PARTY_SIZE then
			break
		end
		if isPositiveInteger(member.userId) and member.username ~= "" and seenUserIds[member.userId] ~= true then
			seenUserIds[member.userId] = true
			table.insert(normalizedMembers, {
				userId = member.userId,
				username = member.username,
			})
			localPlayerIncluded = localPlayerIncluded or member.userId == LOCAL_PLAYER.UserId
			leaderIncluded = leaderIncluded or member.userId == data.leaderUserId
		end
	end

	local capacityValid = data.capacity >= CONFIG.MIN_PARTY_SIZE
		and data.capacity <= CONFIG.MAX_PARTY_SIZE
		and data.capacity % 1 == 0
		and #normalizedMembers <= data.capacity
	if
		not capacityValid
		or not isPositiveInteger(data.leaderUserId)
		or not localPlayerIncluded
		or (not data.locked and not leaderIncluded)
	then
		warn("[LobbyPlayerListController] Ignored an invalid active roster snapshot")
		rosterActive = false
		rosterLocked = false
		leaderUserId = 0
		table.clear(members)
		cleanupPresentation()
		return
	end

	rosterActive = true
	rosterLocked = data.locked
	leaderUserId = data.leaderUserId
	partyCapacity = data.capacity
	members = normalizedMembers
	for _, view in rowViews do
		view.hovered = false
		tweenPressed(view, false)
	end
	renderAll()
end

function LobbyPlayerListController.Init()
	validateConfig()
	local playerGui = LOCAL_PLAYER:WaitForChild("PlayerGui")
	if not playerGui:IsA("PlayerGui") then
		error("[LobbyPlayerListController] LocalPlayer.PlayerGui must be a PlayerGui", 2)
	end

	resolveUI(playerGui)
	for _, view in rowViews do
		bindRowInteraction(view)
	end

	Packets.PartyRosterState.listen(applyRosterState)
	local classConnections: { [Player]: RBXScriptConnection } = {}
	local function bindClass(player: Player)
		local existingConnection: RBXScriptConnection? = classConnections[player]
		if existingConnection then
			return
		end
		classConnections[player] = player:GetAttributeChangedSignal("EquippedClassId"):Connect(renderAll)
		renderAll()
	end
	Players.PlayerAdded:Connect(bindClass)
	Players.PlayerRemoving:Connect(function(player)
		local connection = classConnections[player]
		if connection then
			connection:Disconnect()
		end
		classConnections[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		bindClass(player)
	end
	cleanupPresentation()

	Packets.PartyRosterRequest.send({
		action = PartyRosterAction.Sync,
		targetUserId = 0,
	})
end

return LobbyPlayerListController
