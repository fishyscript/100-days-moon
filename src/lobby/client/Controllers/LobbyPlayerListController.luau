--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local UIFeedbackConfig = require(ReplicatedStorage.Shared.Config.UIFeedbackConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local Rules = require(script.Parent.Parent.Modules.LobbyRosterRules)
local RosterView = require(script.Parent.Parent.UI.LobbyPlayerListView)
local CONFIG = GameConfig.LOBBY_QUEUE
local UI = CONFIG.PLAYER_LIST_UI
local FEEDBACK = UIFeedbackConfig.LOBBY
local PLAYER = Players.LocalPlayer

local Controller = { Priority = 110 }
local view: RosterView.View? = nil
local state: RosterView.Roster = { active = false, locked = false, capacity = 0, leaderUserId = 0, members = {} }
local pending = false
local requestRevision = 0
local rosterHydrated = false
local countdownLabel: TextLabel? = nil
local countdownConnections: { RBXScriptConnection } = {}
local tickedSeconds = -1

local function render()
	if view then
		view:Render(state, pending, PLAYER:GetAttribute(GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE) == true)
	end
end

local function activate(targetUserId: number)
	if not state.active or pending or PLAYER:GetAttribute(GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE) == true then
		return
	end
	local memberPresent = false
	for _, member in state.members do
		if member.userId == targetUserId then
			memberPresent = true
			break
		end
	end
	local action = Rules.GetAction(PLAYER.UserId, state.leaderUserId, targetUserId, state.locked)
	if not memberPresent or not action then
		return
	end
	pending = true
	requestRevision += 1
	local revision = requestRevision
	render()
	Network.Packets.PartyRosterRequest.send({ action = Network.PartyRosterAction.Remove, targetUserId = targetUserId })
	task.delay(CONFIG.UI.REQUEST_TIMEOUT_SECONDS, function()
		if requestRevision == revision and pending then
			pending = false
			render()
		end
	end)
end

local function positiveInteger(value: number): boolean
	return value > 0 and value % 1 == 0 and value < math.huge
end

local function normalizeName(name: string): string
	return string.lower((string.gsub(name, "[%s_%-]", "")))
end

-- The queue countdown is only on the zone's replicated billboard (PartyQueueSystem).
local function findCountdownLabel(zoneIndex: number): TextLabel?
	local map = Workspace:FindFirstChild(CONFIG.MAP_NAME)
	local zones = if map then map:FindFirstChild(CONFIG.ZONES_FOLDER_NAME) else nil
	local zone = if zones then zones:FindFirstChild(`{CONFIG.ZONE_NAME_PREFIX}{zoneIndex}`) else nil
	local billboard = if zone then zone:FindFirstChild(CONFIG.COUNTDOWN_BILLBOARD_NAME) else nil
	if billboard == nil then
		return nil
	end
	local expected = normalizeName(CONFIG.PARTY_TEXT_NAME)
	for _, descendant in billboard:GetDescendants() do
		if descendant:IsA("TextLabel") and normalizeName(descendant.Name) == expected then
			return descendant
		end
	end
	return nil
end

local function tickCountdown(): ()
	local label = countdownLabel
	local minutes, seconds = string.match(if label then label.Text else "", "^(%d+):(%d+)$")
	if minutes == nil or seconds == nil then
		return
	end
	local remaining = (tonumber(minutes) :: number) * 60 + (tonumber(seconds) :: number)
	if remaining <= 0 or remaining > FEEDBACK.COUNTDOWN_TICK_FROM_SECONDS or remaining == tickedSeconds then
		return
	end
	tickedSeconds = remaining
	SoundCues.play(
		"countdown_tick",
		if remaining <= FEEDBACK.COUNTDOWN_FINAL_SECONDS then { pitch = FEEDBACK.COUNTDOWN_FINAL_PITCH } else nil
	)
end

local function stopCountdownTicks(): ()
	for _, connection in countdownConnections do
		connection:Disconnect()
	end
	table.clear(countdownConnections)
	countdownLabel = nil
end

-- Ticks follow the label's text, which the server speeds up when the party is full.
local function syncCountdownTicks(): ()
	local zoneIndex = PLAYER:GetAttribute(CONFIG.ZONE_INDEX_ATTRIBUTE_NAME)
	local label = if state.active
			and not state.locked
			and type(zoneIndex) == "number"
			and zoneIndex > 0
		then findCountdownLabel(zoneIndex)
		else nil
	if label == countdownLabel then
		return
	end
	stopCountdownTicks()
	tickedSeconds = -1
	if label then
		countdownLabel = label
		table.insert(countdownConnections, label:GetPropertyChangedSignal("Text"):Connect(tickCountdown))
		table.insert(countdownConnections, label.Destroying:Connect(stopCountdownTicks))
	end
end

local function applyRoster(data: RosterView.Roster)
	requestRevision += 1
	pending = false
	local normalized: RosterView.Roster =
		{ active = false, locked = false, capacity = 0, leaderUserId = 0, members = {} }
	if data.active then
		local seen: { [number]: boolean } = {}
		local localIncluded, leaderIncluded = false, false
		for _, member in data.members do
			if #normalized.members >= CONFIG.MAX_PARTY_SIZE then
				break
			end
			if positiveInteger(member.userId) and member.username ~= "" and not seen[member.userId] then
				seen[member.userId] = true
				table.insert(normalized.members, { userId = member.userId, username = member.username })
				localIncluded = localIncluded or member.userId == PLAYER.UserId
				leaderIncluded = leaderIncluded or member.userId == data.leaderUserId
			end
		end
		local valid = data.capacity >= CONFIG.MIN_PARTY_SIZE
			and data.capacity <= CONFIG.MAX_PARTY_SIZE
			and data.capacity % 1 == 0
			and #normalized.members <= data.capacity
			and positiveInteger(data.leaderUserId)
			and localIncluded
			and (data.locked or leaderIncluded)
		if valid then
			normalized.active, normalized.locked = true, data.locked
			normalized.capacity, normalized.leaderUserId = data.capacity, data.leaderUserId
		else
			table.clear(normalized.members)
			warn("[LobbyPlayerListController] Ignored an invalid active roster snapshot")
		end
	end
	-- The first snapshot is hydration; only a lock seen happening is a launch.
	if rosterHydrated and normalized.active and normalized.locked and not (state.active and state.locked) then
		SoundCues.play("teleport_launch")
	end
	rosterHydrated = true
	state = normalized
	syncCountdownTicks()
	render()
end

function Controller.Init()
	-- Register before waiting for the first avatar/StarterGui copy, so initial snapshots are retained.
	Network.Packets.PartyRosterState.listen(applyRoster)
	if PLAYER.Character == nil then
		PLAYER.CharacterAdded:Wait()
	end
	local playerGui = PLAYER:WaitForChild("PlayerGui")
	local legacy = playerGui:FindFirstChild(UI.LEGACY_SCREEN_GUI_NAME)
	if legacy and legacy:IsA("ScreenGui") then
		legacy.Enabled = false
	end
	local gui = playerGui:WaitForChild(UI.SCREEN_GUI_NAME, CONFIG.UI.INSTANCE_WAIT_TIMEOUT_SECONDS)
	assert(gui and gui:IsA("ScreenGui"), "StarterGui.LobbyPlayerList did not reach PlayerGui")
	view = RosterView.new(gui, activate)
	PLAYER:GetAttributeChangedSignal(GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE):Connect(render)
	PLAYER:GetAttributeChangedSignal(CONFIG.ZONE_INDEX_ATTRIBUTE_NAME):Connect(syncCountdownTicks)
	local nameConnections: { [Player]: RBXScriptConnection } = {}
	local function bindPlayer(player: Player)
		nameConnections[player] = player:GetPropertyChangedSignal("DisplayName"):Connect(render)
		render()
	end
	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(function(player)
		local connection = nameConnections[player]
		if connection then
			connection:Disconnect()
			nameConnections[player] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		bindPlayer(player)
	end
	render()
	Network.Packets.PartyRosterRequest.send({ action = Network.PartyRosterAction.Sync, targetUserId = 0 })
end

return Controller
