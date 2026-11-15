--!strict
-- The run results card in the lobby (docs/systems/LobbyResults.md). A player back from a
-- run sees the game's white results panel with their saved recap; Continue acknowledges
-- it. The recap comes from RejoinSystem through FoundationUIClient's PendingRecapStore.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local LobbyResultsConfig = require(ReplicatedStorage.Shared.Config.LobbyResultsConfig)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local PendingRecapStore = require(ReplicatedStorage.Shared.UI.Foundation.PendingRecapStore)
local LobbyResultsView = require(script.Parent.Parent.UI.LobbyResultsView)

local Controller = { Priority = 88 }

local player = Players.LocalPlayer
local view: LobbyResultsView.View? = nil
local boundGui: ScreenGui? = nil
local started = false
-- Set when the place has no complete card to copy into PlayerGui.
local missing = false

local function reducedMotion(): boolean
	return player:GetAttribute(HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE) == true
end

local function render(): ()
	local current = view
	if current == nil then
		-- Nobody can press Continue, and an unacknowledged recap blocks the queue
		-- (PartyQueueSystem), so acknowledge it without the card.
		if missing then
			PendingRecapStore.RequestAcknowledge()
		end
		return
	end
	current:Render(LobbyResultsView.Model(PendingRecapStore.GetSnapshot(), PendingRecapStore.IsAcknowledging()))
end

local function acknowledge(): ()
	if PendingRecapStore.RequestAcknowledge() then
		SoundCues.play("ui_confirm")
	end
end

local function bind(gui: ScreenGui): ()
	if gui == boundGui then
		return
	end
	local created = LobbyResultsView.new(gui, acknowledge, reducedMotion)
	if created == nil then
		return
	end
	local previous = view
	if previous ~= nil then
		previous:Destroy()
	end
	view, boundGui = created, gui
	render()
end

local function consider(gui: Instance, playerGui: Instance): ()
	if gui.Parent == playerGui and gui.Name == LobbyResultsConfig.GUI_NAME and gui:IsA("ScreenGui") then
		bind(gui)
	end
end

-- The PlayerGui copy can arrive late (it comes with the first character), so the place's
-- own StarterGui copy decides whether a card is coming at all.
local function checkPlace(): ()
	local template = StarterGui:FindFirstChild(LobbyResultsConfig.GUI_NAME)
	if view ~= nil or (template ~= nil and LobbyResultsView.IsComplete(template)) then
		return
	end
	missing = true
	warn(LobbyResultsConfig.MISSING_WARNING)
	render()
end

function Controller.Start()
	if started then
		return
	end
	started = true
	PendingRecapStore.Subscribe(render)
	local playerGui = player:WaitForChild("PlayerGui")
	playerGui.ChildAdded:Connect(function(gui: Instance)
		-- Let the copy's descendants arrive before binding.
		task.defer(function(): ()
			consider(gui, playerGui)
		end)
	end)
	for _, gui in playerGui:GetChildren() do
		consider(gui, playerGui)
	end
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	checkPlace()
end

return Controller
