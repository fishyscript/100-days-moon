--!strict

-- The daily quests panel (docs/specs/lobby-quests.md "What players see"): opens
-- from the LobbyHUD Quest button, shows the player's three quests from the
-- server, claims rewards, and counts down to the next day. The server decides
-- every claim; this controller only asks and shows the answer.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local QuestConfig = require(ReplicatedStorage.Shared.Config.QuestConfig)
local QuestNetwork = require(ReplicatedStorage.Shared.Modules.QuestNetwork)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local LobbyHUDController = require(script.Parent.LobbyHUDController)
local QuestLink = require(script.Parent.Parent.Modules.QuestLink)
local LobbyPanelScale = require(script.Parent.Parent.UI.LobbyPanelScale)
local QuestsView = require(script.Parent.Parent.UI.QuestsView)
local LobbyPanels = require(script.Parent.Parent.Modules.LobbyPanels)

local UI = QuestConfig.UI
local COPY = QuestConfig.COPY
local Packets = QuestNetwork.Packets
local CLOSE_ACTION = "HundredDaysQuestsClose"
-- The class menu and the party picker take the whole screen; quests step aside.
local BLOCKING_ATTRIBUTES = {
	GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE,
	GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME,
}

local Controller = { Priority = 88 }

local player = Players.LocalPlayer
local snapshot: QuestNetwork.Snapshot? = nil
-- Claims waiting for the server, by quest id.
local claims: { [string]: number } = {}
local view: QuestsView.View? = nil
local boundPanel: GuiObject? = nil
local timerThread: thread? = nil
local syncedForReset = 0
local sequence = 0
local warnedIncomplete = false
local initialized = false

local resultNames: { [number]: string } = {}
for name, code in QuestNetwork.ResultCode :: { [string]: number } do
	resultNames[code] = name
end

local function reducedMotion(): boolean
	return player:GetAttribute(UI.REDUCED_MOTION_ATTRIBUTE) == true
end

local function isBlocked(): boolean
	for _, attribute in BLOCKING_ATTRIBUTES do
		if player:GetAttribute(attribute) == true then
			return true
		end
	end
	return false
end

local function nextRequestId(): number
	sequence = (sequence % 4294967295) + 1
	return sequence
end

local function sync()
	Packets.QuestRequest.send({ action = QuestNetwork.Action.Sync, requestId = nextRequestId(), questId = "" })
end

local function formatDuration(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	return string.format(COPY.DURATION, total // 3600, (total % 3600) // 60, total % 60)
end

local function render()
	local current = snapshot
	local rows: { QuestsView.Row } = {}
	local claimable = false
	if current then
		for _, quest in current.quests do
			local definition = QuestConfig.POOL[quest.id]
			table.insert(rows, {
				id = quest.id,
				text = if definition then definition.text else quest.id,
				progress = quest.progress,
				target = quest.target,
				reward = quest.reward,
				claimed = quest.claimed,
				busy = claims[quest.id] ~= nil,
			})
			claimable = claimable or (not quest.claimed and quest.progress >= quest.target)
		end
	end
	QuestLink.SetAlert(claimable)
	local currentView = view
	if currentView then
		currentView:Render(rows)
	end
end

local function updateTimer()
	local current, currentView = snapshot, view
	if current == nil or currentView == nil then
		return
	end
	local remaining = current.nextResetAt - Workspace:GetServerTimeNow()
	currentView:SetTimer(string.format(COPY.TIMER, formatDuration(remaining)))
	if remaining <= 0 and syncedForReset ~= current.nextResetAt then
		syncedForReset = current.nextResetAt
		sync()
	end
end

local function stopTimer()
	local thread = timerThread
	timerThread = nil
	if thread and coroutine.status(thread) ~= "dead" then
		task.cancel(thread)
	end
end

function Controller.IsOpen(): boolean
	local current = view
	return current ~= nil and current:IsOpen()
end

function Controller.Close()
	local current = view
	if current == nil or not current:IsOpen() then
		return
	end
	ContextActionService:UnbindAction(CLOSE_ACTION)
	stopTimer()
	SoundCues.play("ui_close")
	current:Close()
end

LobbyPanels.Register("Quests", function(): ()
	Controller.Close()
end)

function Controller.Open()
	local current = view
	if current == nil or current:IsOpen() or isBlocked() then
		return
	end
	LobbyPanels.Opening("Quests")
	render()
	current:Open()
	SoundCues.play("ui_open")
	ContextActionService:BindActionAtPriority(
		CLOSE_ACTION,
		function(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
			if state == Enum.UserInputState.Begin and Controller.IsOpen() then
				Controller.Close()
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.ButtonB
	)
	stopTimer()
	updateTimer()
	timerThread = task.spawn(function()
		while true do
			task.wait(UI.TIMER_TICK_SECONDS)
			updateTimer()
		end
	end)
	sync()
end

local function toggle()
	if Controller.IsOpen() then
		Controller.Close()
	else
		Controller.Open()
	end
end

local function claim(id: string)
	if claims[id] ~= nil then
		return
	end
	SoundCues.play("ui_click")
	local requestId = nextRequestId()
	claims[id] = requestId
	render()
	Packets.QuestRequest.send({ action = QuestNetwork.Action.Claim, requestId = requestId, questId = id })
	task.delay(QuestConfig.CLAIM_TIMEOUT_SECONDS, function()
		if claims[id] == requestId then
			claims[id] = nil
			render()
			sync()
		end
	end)
end

local function onResult(result: QuestNetwork.Result)
	local claimedId: string? = nil
	for id, requestId in claims do
		if requestId == result.requestId then
			claimedId = id
		end
	end
	if claimedId == nil then
		return
	end
	claims[claimedId] = nil
	local currentView = view
	if resultNames[result.result] == "Claimed" then
		SoundCues.play("ui_confirm")
		if currentView then
			currentView:PopReward(claimedId)
		end
	else
		SoundCues.play("ui_error")
		if currentView then
			currentView:Shake(claimedId)
		end
	end
	render()
end

local function onSnapshot(data: QuestNetwork.Snapshot)
	snapshot = {
		day = data.day,
		nextResetAt = data.nextResetAt,
		quests = table.clone(data.quests),
	}
	render()
	if Controller.IsOpen() then
		updateTimer()
	end
end

local function unbind()
	local current = view
	view = nil
	boundPanel = nil
	ContextActionService:UnbindAction(CLOSE_ACTION)
	stopTimer()
	if current then
		current:Destroy()
	end
end

local function tryBind()
	if view ~= nil then
		return
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local hud = if playerGui then playerGui:FindFirstChild(UI.HUD_GUI_NAME) else nil
	local panel = if hud then hud:FindFirstChild(UI.PANEL_NAME) else nil
	if panel == nil or not panel:IsA("GuiObject") then
		return
	end
	LobbyPanelScale.Apply(panel, UI.PANEL_SIZE_SCALE)
	local bound = QuestsView.new(panel, { onClaim = claim, onClose = Controller.Close }, reducedMotion)
	if bound == nil then
		if not warnedIncomplete then
			warnedIncomplete = true
			warn("[QuestsController] QuestsF is missing a required child; see docs/specs/lobby-quests.md")
		end
		return
	end
	view = bound
	boundPanel = panel
	panel.AncestryChanged:Connect(function()
		if boundPanel == panel and not panel:IsDescendantOf(player) then
			unbind()
			task.defer(tryBind)
		end
	end)
	render()
end

-- Opening the shop closes the quests panel.
local function watchShop(gui: Instance)
	if gui.Name == "ShopUI" and gui:IsA("ScreenGui") then
		gui:GetPropertyChangedSignal("Enabled"):Connect(function()
			if gui.Enabled then
				Controller.Close()
			end
		end)
	end
end

function Controller.Init()
	if initialized then
		return
	end
	initialized = true
	Packets.QuestSnapshot.listen(onSnapshot)
	Packets.QuestResult.listen(onResult)
	LobbyHUDController.SetHandler(UI.HUD_BUTTON_KEY, toggle)
	for _, attribute in BLOCKING_ATTRIBUTES do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if isBlocked() then
				Controller.Close()
			end
		end)
	end
end

function Controller.Start()
	local playerGui = player:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(function(added: Instance)
		watchShop(added)
		if added.Name == UI.HUD_GUI_NAME then
			-- The tree arrives whole from StarterGui; children may lag a frame.
			task.defer(tryBind)
		end
	end)
	for _, child in playerGui:GetChildren() do
		watchShop(child)
	end
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	tryBind()
	sync()
	while snapshot == nil do
		task.wait(QuestConfig.SYNC_RETRY_SECONDS)
		if snapshot == nil then
			sync()
		end
	end
end

return Controller
