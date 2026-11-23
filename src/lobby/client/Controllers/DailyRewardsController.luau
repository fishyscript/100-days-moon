--!strict

-- The Daily Rewards screen (docs/specs/lobby-daily-rewards.md "What players see"): opens
-- from the LobbyHUD Daily button, and on its own once per session when a claim waits.
-- It shows the 7-day track from the server, claims today's reward and counts down to the
-- next day. The server decides every claim; this controller only asks and shows.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DailyRewardConfig = require(ReplicatedStorage.Shared.Config.DailyRewardConfig)
local DailyRewardNetwork = require(ReplicatedStorage.Shared.Modules.DailyRewardNetwork)
local DailyRewardRules = require(ReplicatedStorage.Shared.Modules.DailyRewardRules)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local DailyLink = require(script.Parent.Parent.Modules.DailyLink)
local DailyRewardsView = require(script.Parent.Parent.UI.DailyRewardsView)
local LobbyHUDController = require(script.Parent.LobbyHUDController)
local QuestsController = require(script.Parent.QuestsController)
local ShopController = require(script.Parent.ShopController)

local UI = DailyRewardConfig.UI
local COPY = DailyRewardConfig.COPY
local Packets = DailyRewardNetwork.Packets
local REDUCED_MOTION_ATTRIBUTE = HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE
local HUD_BUTTON_KEY = "Daily"

local Controller = { Priority = 89 }

local player = Players.LocalPlayer
local snapshot: DailyRewardNetwork.Snapshot? = nil
local pendingRequestId: number? = nil
local view: DailyRewardsView.View? = nil
local boundGui: ScreenGui? = nil
local timerThread: thread? = nil
local headerMessage: string? = nil
local headerUntil = 0
local syncedForReset = 0
local sequence = 0
local autoOpenStarted = false
local firstSnapshotSeen = false
local warnedIncomplete = false
local initialized = false

local resultNames: { [number]: string } = {}
for name, code in DailyRewardNetwork.ResultCode :: { [string]: number } do
	resultNames[code] = name
end

local function reducedMotion(): boolean
	return player:GetAttribute(REDUCED_MOTION_ATTRIBUTE) == true
end

local function nextRequestId(): number
	sequence = (sequence % 4294967295) + 1
	return sequence
end

local function sync()
	Packets.DailyRequest.send({ action = DailyRewardNetwork.Action.Sync, requestId = nextRequestId() })
end

local function claimable(): boolean
	local current = snapshot
	return current ~= nil and not current.claimedToday
end

-- Another full-screen menu or panel is up.
local function isBlocked(): boolean
	for _, attribute in UI.BLOCKING_ATTRIBUTES do
		if player:GetAttribute(attribute) == true then
			return true
		end
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if playerGui == nil then
		return true
	end
	for _, name in UI.BLOCKING_SCREEN_GUIS do
		local gui = playerGui:FindFirstChild(name)
		if gui ~= nil and gui:IsA("ScreenGui") and gui.Enabled then
			return true
		end
	end
	for _, path in UI.BLOCKING_PANEL_PATHS do
		local current: Instance? = playerGui
		for _, name in path do
			current = if current ~= nil then current:FindFirstChild(name) else nil
		end
		if current ~= nil and current:IsA("GuiObject") and current.Visible then
			return true
		end
	end
	return false
end

local function formatDuration(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	return string.format(COPY.DURATION, total // 3600, (total % 3600) // 60, total % 60)
end

local function render()
	local current = snapshot
	DailyLink.SetAlert(claimable())
	local currentView = view
	if currentView == nil then
		return
	end
	local cards: { DailyRewardRules.CardView } = {}
	local state: DailyRewardsView.ClaimState = "Loading"
	if current ~= nil then
		cards = DailyRewardRules.GetCards({
			nextDay = current.nextDay,
			claimedToday = current.claimedToday,
			weeks = current.weeks,
			restricted = current.restricted,
			classOwned = current.classOwned,
		})
		state = if pendingRequestId ~= nil then "Busy" elseif current.claimedToday then "Claimed" else "Ready"
	end
	currentView:Render(cards, state)
end

local function updateTimer()
	local current, currentView = snapshot, view
	if currentView == nil then
		return
	end
	if current ~= nil and current.claimedToday then
		currentView:SetClaimedWait(DailyRewardRules.FormatShortWait(current.nextResetAt - Workspace:GetServerTimeNow()))
	end
	if headerMessage ~= nil and os.clock() < headerUntil then
		currentView:SetTimer(headerMessage)
		return
	end
	headerMessage = nil
	if current == nil then
		return
	end
	if not current.claimedToday then
		currentView:SetTimer(COPY.READY)
		return
	end
	local remaining = current.nextResetAt - Workspace:GetServerTimeNow()
	currentView:SetTimer(string.format(COPY.NEXT_CLAIM_FORMAT, formatDuration(remaining)))
	if remaining <= 0 and syncedForReset ~= current.nextResetAt then
		syncedForReset = current.nextResetAt
		sync()
	end
end

local function showHeader(text: string, seconds: number)
	headerMessage = text
	headerUntil = os.clock() + seconds
	updateTimer()
end

local function stopTimer()
	local thread = timerThread
	timerThread = nil
	if thread ~= nil and coroutine.status(thread) ~= "dead" then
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
	ContextActionService:UnbindAction(UI.CLOSE_ACTION_NAME)
	stopTimer()
	SoundCues.play("ui_close")
	current:Close()
end

function Controller.Open()
	local current = view
	if current == nil or current:IsOpen() then
		return
	end
	-- One lobby panel at a time.
	QuestsController.Close()
	ShopController.Close()
	render()
	current:Open()
	SoundCues.play("ui_open")
	ContextActionService:BindActionAtPriority(
		UI.CLOSE_ACTION_NAME,
		function(_name: string, state: Enum.UserInputState): Enum.ContextActionResult
			if state == Enum.UserInputState.Begin and Controller.IsOpen() then
				Controller.Close()
				return Enum.ContextActionResult.Sink
			end
			return Enum.ContextActionResult.Pass
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		UI.CLOSE_KEY_CODE
	)
	stopTimer()
	updateTimer()
	timerThread = task.spawn(function()
		while true do
			task.wait(UI.TIMER_UPDATE_SECONDS)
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

local function claim()
	if pendingRequestId ~= nil or not claimable() then
		return
	end
	SoundCues.play("ui_click")
	local requestId = nextRequestId()
	pendingRequestId = requestId
	render()
	Packets.DailyRequest.send({ action = DailyRewardNetwork.Action.Claim, requestId = requestId })
	task.delay(UI.CLIENT_REQUEST_TIMEOUT_SECONDS, function()
		if pendingRequestId == requestId then
			pendingRequestId = nil
			render()
			sync()
		end
	end)
end

local function payoutText(result: DailyRewardNetwork.Result): string
	local parts: { string } = {}
	if result.coins > 0 then
		table.insert(parts, string.format(COPY.PAYOUT_COINS_FORMAT, tostring(result.coins)))
	end
	if result.lucky > 0 then
		table.insert(parts, string.format(COPY.PAYOUT_LUCKY_FORMAT, tostring(result.lucky)))
	end
	return table.concat(parts, "  ")
end

local function onResult(result: DailyRewardNetwork.Result)
	if pendingRequestId == nil or result.requestId ~= pendingRequestId then
		return
	end
	pendingRequestId = nil
	local currentView = view
	if resultNames[result.result] == "Claimed" then
		SoundCues.play("notify_good")
		if currentView ~= nil then
			currentView:PopClaimed(result.day)
		end
		if result.classId ~= "" then
			showHeader(COPY.CLASS_UNLOCKED, UI.CLASS_UNLOCK_SECONDS)
		else
			showHeader(payoutText(result), UI.PAYOUT_SECONDS)
		end
	elseif resultNames[result.result] ~= "AlreadyClaimed" then
		SoundCues.play("ui_error")
		showHeader(COPY.CLAIM_FAILED, UI.PAYOUT_SECONDS)
	end
	render()
	sync()
end

-- Once per session, after joining with a claim waiting: open when nothing else is up.
local function startAutoOpen()
	if autoOpenStarted then
		return
	end
	autoOpenStarted = true
	task.spawn(function()
		task.wait(UI.AUTO_OPEN_DELAY_SECONDS)
		local deadline = os.clock() + UI.AUTO_OPEN_GIVE_UP_SECONDS
		-- The first snapshot can arrive before the screen is bound (it waits for the game
		-- to load), so wait for both.
		while (view == nil or isBlocked()) and os.clock() < deadline do
			task.wait(UI.TIMER_UPDATE_SECONDS)
		end
		if claimable() and not isBlocked() and not Controller.IsOpen() then
			Controller.Open()
		end
	end)
end

local function onSnapshot(data: DailyRewardNetwork.Snapshot)
	snapshot = {
		nextDay = data.nextDay,
		claimedToday = data.claimedToday,
		nextResetAt = data.nextResetAt,
		weeks = data.weeks,
		restricted = data.restricted,
		classOwned = data.classOwned,
	}
	render()
	if Controller.IsOpen() then
		updateTimer()
	end
	-- Only a claim waiting when the player joins opens the screen; one that becomes ready
	-- at midnight mid-session only lights the Daily button's "!".
	if not firstSnapshotSeen then
		firstSnapshotSeen = true
		if claimable() then
			startAutoOpen()
		end
	end
end

local function unbind()
	local current = view
	view = nil
	boundGui = nil
	ContextActionService:UnbindAction(UI.CLOSE_ACTION_NAME)
	stopTimer()
	if current ~= nil then
		current:Destroy()
	end
end

local function tryBind()
	if view ~= nil then
		return
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local gui = if playerGui ~= nil then playerGui:FindFirstChild(UI.GUI_NAME) else nil
	if gui == nil or not gui:IsA("ScreenGui") then
		return
	end
	local bound = DailyRewardsView.new(gui, { onClaim = claim, onClose = Controller.Close }, reducedMotion)
	if bound == nil then
		if not warnedIncomplete then
			warnedIncomplete = true
			warn(
				"[DailyRewardsController] DailyRewardsSC is missing a required child; see docs/specs/lobby-daily-rewards.md"
			)
		end
		return
	end
	view = bound
	boundGui = gui
	gui.AncestryChanged:Connect(function()
		if boundGui == gui and not gui:IsDescendantOf(player) then
			unbind()
			task.defer(tryBind)
		end
	end)
	render()
end

-- The shop or the quests panel opening closes this screen.
local function watchOtherPanels(added: Instance)
	if added:IsA("ScreenGui") and table.find(UI.BLOCKING_SCREEN_GUIS, added.Name) ~= nil then
		added:GetPropertyChangedSignal("Enabled"):Connect(function()
			if (added :: ScreenGui).Enabled then
				Controller.Close()
			end
		end)
	end
	for _, path in UI.BLOCKING_PANEL_PATHS do
		if path[1] == added.Name then
			task.defer(function()
				local current: Instance? = added
				for index = 2, #path do
					current = if current ~= nil then current:FindFirstChild(path[index]) else nil
				end
				if current ~= nil and current:IsA("GuiObject") then
					local panel = current :: GuiObject
					panel:GetPropertyChangedSignal("Visible"):Connect(function()
						if panel.Visible then
							Controller.Close()
						end
					end)
				end
			end)
		end
	end
end

function Controller.Init()
	if initialized or not DailyRewardConfig.ENABLED then
		return
	end
	initialized = true
	Packets.DailySnapshot.listen(onSnapshot)
	Packets.DailyResult.listen(onResult)
	LobbyHUDController.SetHandler(HUD_BUTTON_KEY, toggle)
	for _, attribute in UI.BLOCKING_ATTRIBUTES do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if player:GetAttribute(attribute) == true then
				Controller.Close()
			end
		end)
	end
end

function Controller.Start()
	if not DailyRewardConfig.ENABLED then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(function(added: Instance)
		watchOtherPanels(added)
		if added.Name == UI.GUI_NAME then
			-- The tree arrives whole from StarterGui; children may lag a frame.
			task.defer(tryBind)
		end
	end)
	for _, item in playerGui:GetChildren() do
		watchOtherPanels(item)
	end
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	tryBind()
	sync()
	while snapshot == nil do
		task.wait(UI.TIMER_UPDATE_SECONDS * 3)
		if snapshot == nil then
			sync()
		end
	end
end

return Controller
