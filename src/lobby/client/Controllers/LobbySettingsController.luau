--!strict
-- The lobby Settings panel (docs/specs/lobby-settings.md): Music volume and Sound Effects
-- on/off in StarterGui.LobbySettingsUI, opened by the LobbyHUD Settings button. Both are
-- the saved settings the game uses, through PlayerSettingsClient, so nothing new is sent
-- or saved here.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyRewardConfig = require(ReplicatedStorage.Shared.Config.DailyRewardConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local LobbySettingsConfig = require(ReplicatedStorage.Shared.Config.LobbySettingsConfig)
local QuestConfig = require(ReplicatedStorage.Shared.Config.QuestConfig)
local ShopUIConfig = require(ReplicatedStorage.Shared.Config.ShopUIConfig)
local PlayerSettingsClient = require(ReplicatedStorage.Shared.Modules.PlayerSettingsClient)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local LobbySettingsView = require(script.Parent.Parent.UI.LobbySettingsView)
local DailyRewardsController = require(script.Parent.DailyRewardsController)
local LobbyHUDController = require(script.Parent.LobbyHUDController)
local QuestsController = require(script.Parent.QuestsController)
local ShopController = require(script.Parent.ShopController)

type View = LobbySettingsView.View

local SOUNDS: PlayerSettingsClient.Name = HUDConfig.SETTINGS.KEYS.SOUNDS
local BLOCKING_ATTRIBUTES = {
	GameConfig.LOBBY_CLASSES.ACTIVE_ATTRIBUTE,
	GameConfig.LOBBY_QUEUE.SELECTION_ACTIVE_ATTRIBUTE_NAME,
}

local Controller = { Priority = 87 }

local player = Players.LocalPlayer
local view: View? = nil
local initialized = false
local started = false
-- The volume Sound Effects returns to when switched back on (spec decision 2).
local restoreVolume: number = LobbySettingsConfig.SOUNDS_RESTORE_DEFAULT

local function reducedMotion(): boolean
	return player:GetAttribute(LobbySettingsConfig.REDUCED_MOTION_ATTRIBUTE) == true
end

local function isBlocked(): boolean
	for _, attribute in BLOCKING_ATTRIBUTES do
		if player:GetAttribute(attribute) == true then
			return true
		end
	end
	return false
end

local function remember()
	local volume = PlayerSettingsClient.Get(SOUNDS)
	if type(volume) == "number" and volume > 0 then
		restoreVolume = volume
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
	ContextActionService:UnbindAction(LobbySettingsConfig.CLOSE_ACTION_NAME)
	SoundCues.play("ui_close")
	current:Close()
end

function Controller.Open()
	local current = view
	if current == nil or current:IsOpen() or isBlocked() then
		return
	end
	-- One lobby panel at a time.
	QuestsController.Close()
	ShopController.Close()
	DailyRewardsController.Close()
	current:Open()
	SoundCues.play("ui_open")
	ContextActionService:BindActionAtPriority(
		LobbySettingsConfig.CLOSE_ACTION_NAME,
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
end

local function toggle()
	if Controller.IsOpen() then
		Controller.Close()
	else
		Controller.Open()
	end
end

local function setSounds(on: boolean)
	remember()
	PlayerSettingsClient.Set(SOUNDS, if on then restoreVolume else 0)
	PlayerSettingsClient.Commit(SOUNDS)
	if on then
		SoundCues.play("ui_click")
	end
end

-- The other lobby panels close this one when they open.
local function watchScreen(gui: Instance)
	if gui:IsA("ScreenGui") and (gui.Name == ShopUIConfig.UI.GUI_NAME or gui.Name == DailyRewardConfig.UI.GUI_NAME) then
		gui:GetPropertyChangedSignal("Enabled"):Connect(function()
			if gui.Enabled then
				Controller.Close()
			end
		end)
	elseif gui:IsA("ScreenGui") and gui.Name == QuestConfig.UI.HUD_GUI_NAME then
		local function watchPanel(panel: Instance)
			if panel.Name == QuestConfig.UI.PANEL_NAME and panel:IsA("GuiObject") then
				panel:GetPropertyChangedSignal("Visible"):Connect(function()
					if panel.Visible then
						Controller.Close()
					end
				end)
			end
		end
		-- QuestsF may arrive after LobbyHUD does.
		gui.ChildAdded:Connect(watchPanel)
		for _, panel in gui:GetChildren() do
			watchPanel(panel)
		end
	end
end

local function bind(gui: ScreenGui)
	local previous = view
	if previous ~= nil then
		previous:Destroy()
		view = nil
	end
	local created = LobbySettingsView.new(gui, {
		onClose = Controller.Close,
		onSounds = setSounds,
	}, reducedMotion)
	if created == nil then
		warn(
			`[LobbySettingsController] {LobbySettingsConfig.GUI_NAME} is missing the settings panel's rows; see docs/specs/lobby-settings.md`
		)
		return
	end
	view = created
	created:Render()
end

function Controller.Init()
	if initialized then
		return
	end
	initialized = true
	LobbyHUDController.SetHandler(LobbySettingsConfig.HUD_BUTTON_KEY, toggle)
	PlayerSettingsClient.Changed:Connect(function(name: PlayerSettingsClient.Name)
		if name == SOUNDS then
			remember()
		end
		local current = view
		if current ~= nil then
			current:Render()
		end
	end)
	for _, attribute in BLOCKING_ATTRIBUTES do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			if isBlocked() then
				Controller.Close()
			end
		end)
	end
end

function Controller.Start()
	if started then
		return
	end
	started = true
	remember()
	local playerGui = player:WaitForChild("PlayerGui")
	-- ScreenGuis can be re-cloned on respawn; bind each copy as it arrives.
	playerGui.ChildAdded:Connect(function(gui: Instance)
		watchScreen(gui)
		if gui.Name == LobbySettingsConfig.GUI_NAME and gui:IsA("ScreenGui") then
			task.defer(bind, gui)
		end
	end)
	for _, gui in playerGui:GetChildren() do
		watchScreen(gui)
		if gui.Name == LobbySettingsConfig.GUI_NAME and gui:IsA("ScreenGui") then
			bind(gui)
		end
	end
end

return Controller
