--!strict

-- While the local player is dead in a run, follows a living teammate's camera. The controls are
-- a SPECTATING title over the teammate's name at the bottom center, between the tutorial's white
-- chevrons as previous/next buttons (also Q/E and L1/R1).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local DropHintRules = require(ReplicatedStorage.Shared.Modules.DropHintRules)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local GuidanceChevron = require(script.Parent.Parent.UI.GuidanceChevron)
local HUDController = require(script.Parent.HUDController)

local localPlayer = Players.LocalPlayer
local CONFIG = HUDConfig.SPECTATE
local REDUCED_MOTION_ATTRIBUTE = HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE

local SpectateController = {
	Priority = 60,
}

type Button = {
	button: TextButton,
	chevron: GuidanceChevron.Chevron,
	hint: GuidanceChevron.ShadowText,
	pressTween: Tween?,
}

local screenGui: ScreenGui? = nil
local holderScale: UIScale? = nil
local nameText: GuidanceChevron.ShadowText? = nil
local previous: Button? = nil
local nextButton: Button? = nil
local targets: { Player } = {}
local targetIndex = 0
local cinematicSuspended = false
local spectating = false
local hasTarget = false
local viewportConnection: RBXScriptConnection? = nil

local function isValidTarget(player: Player): boolean
	if
		player == localPlayer
		or player:GetAttribute("RunParticipant") ~= true
		or player:GetAttribute("IsAlive") ~= true
	then
		return false
	end
	local character = player.Character
	return character ~= nil and character:FindFirstChildOfClass("Humanoid") ~= nil
end

local function rebuildTargets()
	table.clear(targets)
	for _, player in Players:GetPlayers() do
		if isValidTarget(player) then
			table.insert(targets, player)
		end
	end
	table.sort(targets, function(a, b)
		return a.UserId < b.UserId
	end)
	if #targets == 0 then
		targetIndex = 0
	elseif targetIndex < 1 or targetIndex > #targets then
		targetIndex = 1
	end
end

local function isKeyboard(): boolean
	return DropHintRules.ResolveInput(UserInputService.PreferredInput.Name, UserInputService:GetLastInputType().Name)
		== "Keyboard"
end

local function refreshPresentation()
	local gui = screenGui
	if gui == nil then
		return
	end
	gui.Enabled = spectating and not cinematicSuspended and HUDController.IsVisible()
	local scale = holderScale
	local camera = Workspace.CurrentCamera
	if scale and camera then
		local nextScale = ResponsiveUIRules.GetNotificationScale(camera.ViewportSize, UserInputService.TouchEnabled)
		if nextScale > 0 and scale.Scale ~= nextScale then
			scale.Scale = nextScale
		end
	end
	local drawnScale = if scale and scale.Scale > 0 then scale.Scale else 1
	-- The scale shrinks the controls on phones; grow the hit area so it stays tappable.
	local buttonPixels = math.max(CONFIG.BUTTON_PIXELS, CONFIG.MIN_TOUCH_PIXELS / drawnScale)
	local keyboard = isKeyboard()
	local dim = if hasTarget then 0 else CONFIG.DIM_TRANSPARENCY
	for index, entry in { previous, nextButton } do
		if entry then
			local side = if index == 1 then -1 else 1
			entry.button.Size = UDim2.fromOffset(buttonPixels, buttonPixels)
			entry.button.Position = UDim2.new(0.5, side * (CONFIG.NAME_WIDTH_PIXELS + buttonPixels) * 0.5, 0.5, 0)
			entry.button.Active = hasTarget
			entry.button.Interactable = hasTarget
			entry.button.Selectable = hasTarget
			GuidanceChevron.SetTransparency(entry.chevron, dim)
			GuidanceChevron.SetTextTransparency(entry.hint, dim)
			entry.hint.label.Visible = keyboard
			entry.hint.shadow.Visible = keyboard
		end
	end
end

local function applyTarget()
	if cinematicSuspended then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	rebuildTargets()
	local target: Player? = targets[targetIndex]
	hasTarget = target ~= nil
	refreshPresentation()
	local name = nameText
	if not target then
		if name then
			GuidanceChevron.SetText(name, CONFIG.NO_TARGET_TEXT)
		end
		return
	end
	local character = target.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid
		if name then
			GuidanceChevron.SetText(name, target.DisplayName)
		end
	end
end

local function pressFeedback(entry: Button?)
	if entry == nil or localPlayer:GetAttribute(REDUCED_MOTION_ATTRIBUTE) == true then
		return
	end
	local tween = entry.pressTween
	if tween then
		tween:Cancel()
	end
	-- The nudge frame turns with the chevron, so +X is always outward.
	local nudge = entry.chevron.nudge
	nudge.Position = UDim2.fromOffset(0, 0)
	local nextTween = TweenService:Create(
		nudge,
		TweenInfo.new(CONFIG.PRESS_NUDGE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true),
		{ Position = UDim2.fromOffset(CONFIG.PRESS_NUDGE_PIXELS, 0) }
	)
	nextTween:Play()
	entry.pressTween = nextTween
end

local function moveTarget(direction: number)
	if #targets == 0 then
		applyTarget()
		return
	end
	pressFeedback(if direction < 0 then previous else nextButton)
	targetIndex = ((targetIndex - 1 + direction) % #targets) + 1
	applyTarget()
end

local function updateMode()
	if cinematicSuspended then
		refreshPresentation()
		return
	end
	spectating = localPlayer:GetAttribute("RunParticipant") == true and localPlayer:GetAttribute("IsAlive") ~= true
	refreshPresentation()
	if spectating then
		applyTarget()
		return
	end

	local camera = Workspace.CurrentCamera
	local character = localPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if camera and humanoid then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid
	end
end

function SpectateController.SetCinematicSuspended(suspended: boolean)
	if cinematicSuspended == suspended then
		return
	end
	cinematicSuspended = suspended
	refreshPresentation()
	if not suspended then
		task.defer(updateMode)
	end
end

local function blankFrame(name: string, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

local function makeButton(name: string, parent: Frame, side: number, hintKey: string, font: Font): Button
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.BorderSizePixel = 0
	button.Position = UDim2.new(0.5, side * (CONFIG.NAME_WIDTH_PIXELS + CONFIG.BUTTON_PIXELS) * 0.5, 0.5, 0)
	button.Size = UDim2.fromOffset(CONFIG.BUTTON_PIXELS, CONFIG.BUTTON_PIXELS)
	button.Text = ""
	button.Parent = parent
	local chevron = GuidanceChevron.new({ name = "Chevron", zIndex = 2 })
	chevron.root.Position = UDim2.fromScale(0.5, 0.5)
	-- The art points right; the previous button's chevron points left.
	chevron.arrow.Rotation = if side < 0 then 180 else 0
	chevron.root.Parent = button
	local hint = GuidanceChevron.NewText(
		"KeyHint",
		button,
		font,
		CONFIG.KEY_HINT_TEXT_SIZE,
		UDim2.new(0, 0, 1, 0),
		UDim2.new(1, 0, 0, CONFIG.KEY_HINT_TEXT_SIZE + 2),
		2
	)
	GuidanceChevron.SetText(hint, string.format(CONFIG.KEY_HINT_FORMAT, hintKey))
	GuidanceChevron.SetTextAlignment(hint, Enum.TextXAlignment.Center)
	return { button = button, chevron = chevron, hint = hint, pressTween = nil }
end

local function buildGui(playerGui: PlayerGui)
	local existing = playerGui:FindFirstChild(CONFIG.SCREEN_GUI_NAME)
	if existing then
		existing:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = CONFIG.SCREEN_GUI_NAME
	gui.DisplayOrder = CONFIG.DISPLAY_ORDER
	gui.Enabled = false
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local titleHeight = CONFIG.TITLE_TEXT_SIZE + 2
	local nameHeight = CONFIG.NAME_TEXT_SIZE + 4
	local holder = blankFrame("Spectate", gui)
	holder.AnchorPoint = Vector2.new(0.5, 1)
	holder.Position = UDim2.fromScale(0.5, CONFIG.BOTTOM_Y_SCALE)
	holder.Size = UDim2.fromOffset(CONFIG.NAME_WIDTH_PIXELS, math.max(titleHeight + nameHeight, CONFIG.BUTTON_PIXELS))
	local scale = Instance.new("UIScale")
	scale.Parent = holder

	local titleFont = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.Bold)
	local nameFont = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.Heavy)
	local top = (holder.Size.Y.Offset - titleHeight - nameHeight) * 0.5
	local title = GuidanceChevron.NewText(
		"Title",
		holder,
		titleFont,
		CONFIG.TITLE_TEXT_SIZE,
		UDim2.fromOffset(0, top),
		UDim2.new(1, 0, 0, titleHeight),
		2
	)
	GuidanceChevron.SetText(title, CONFIG.TITLE_TEXT)
	GuidanceChevron.SetTextAlignment(title, Enum.TextXAlignment.Center)
	local name = GuidanceChevron.NewText(
		"TargetName",
		holder,
		nameFont,
		CONFIG.NAME_TEXT_SIZE,
		UDim2.fromOffset(0, top + titleHeight),
		UDim2.new(1, 0, 0, nameHeight),
		2
	)
	GuidanceChevron.SetTextAlignment(name, Enum.TextXAlignment.Center)

	local previousEntry = makeButton("PrevButton", holder, -1, CONFIG.PREVIOUS_HINT, titleFont)
	local nextEntry = makeButton("NextButton", holder, 1, CONFIG.NEXT_HINT, titleFont)
	previousEntry.button.Activated:Connect(function()
		moveTarget(-1)
	end)
	nextEntry.button.Activated:Connect(function()
		moveTarget(1)
	end)

	gui.Parent = playerGui
	screenGui = gui
	holderScale = scale
	nameText = name
	previous = previousEntry
	nextButton = nextEntry
end

-- The place's old GameHUD still holds the retired SpectateControls frame; keep it hidden.
local function hideLegacyControls(gameHud: Instance)
	if gameHud.Name ~= CONFIG.LEGACY_HUD_NAME then
		return
	end
	local legacy = gameHud:FindFirstChild(CONFIG.LEGACY_CONTROLS_NAME)
	if legacy and legacy:IsA("GuiObject") then
		legacy.Visible = false
	end
end

local function watchPlayer(player: Player)
	-- Only a spectating run participant follows teammates; a non-participant keeps its camera.
	player:GetAttributeChangedSignal("IsAlive"):Connect(function()
		if spectating then
			applyTarget()
		end
	end)
	player.CharacterAdded:Connect(function()
		if spectating then
			task.defer(applyTarget)
		end
	end)
end

local function isKey(keys: { Enum.KeyCode }, keyCode: Enum.KeyCode): boolean
	return table.find(keys, keyCode) ~= nil
end

function SpectateController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	buildGui(playerGui)
	for _, child in playerGui:GetChildren() do
		hideLegacyControls(child)
	end
	playerGui.ChildAdded:Connect(hideLegacyControls)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		-- Hidden controls (results, cinematics, no HUD) don't switch the camera either.
		local gui = screenGui
		if gameProcessed or not spectating or cinematicSuspended or gui == nil or not gui.Enabled then
			return
		end
		if isKey(CONFIG.PREVIOUS_KEYS, input.KeyCode) then
			moveTarget(-1)
		elseif isKey(CONFIG.NEXT_KEYS, input.KeyCode) then
			moveTarget(1)
		end
	end)
	UserInputService.LastInputTypeChanged:Connect(refreshPresentation)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refreshPresentation)
	HUDController.Changed:Connect(refreshPresentation)

	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateMode)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(updateMode)
	-- The controls' scale follows the viewport, so a rotated phone rescales them.
	local function watchViewport()
		if viewportConnection then
			viewportConnection:Disconnect()
			viewportConnection = nil
		end
		local camera = Workspace.CurrentCamera
		if camera then
			viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshPresentation)
		end
	end
	watchViewport()
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		watchViewport()
		task.defer(updateMode)
	end)
	Players.PlayerAdded:Connect(watchPlayer)
	Players.PlayerRemoving:Connect(function()
		if spectating then
			task.defer(applyTarget)
		end
	end)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	updateMode()
end

return SpectateController
