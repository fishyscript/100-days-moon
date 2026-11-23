--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local TouchActionPresentation = require(ReplicatedStorage.Shared.UI.TouchActionPresentation)
local CONTROLS = GameConfig.HUD.CONTROLS
local CONFIG = GameConfig.MOBILE_ACTION_BUTTONS
local TOUCH = HUDConfig.TOUCH_BUTTONS

export type Placement = "Above" | "Right" | "Secondary" | "Thumb"
export type ActionState = TouchActionPresentation.State

type ButtonState = {
	button: GuiButton,
	playerGui: PlayerGui,
	placement: Placement,
	connections: { RBXScriptConnection },
	jumpConnections: { RBXScriptConnection },
	jumpButton: GuiObject?,
	requestedVisible: boolean,
	enabled: boolean?,
	highlighted: boolean?,
	actionState: ActionState?,
	pressed: boolean,
	activeInput: InputObject?,
	colorTweens: { Tween },
	scaleTween: Tween?,
	placementRevision: number,
	destroyed: boolean,
}

type ButtonArtwork = {
	back: ImageLabel?,
	fill: Frame?,
	icon: ImageLabel?,
	label: TextLabel,
	fromTemplate: boolean,
	actionState: ActionState,
}

local STYLE_ATTRIBUTE = "RepoMobileActionButton"
local LABEL_ATTRIBUTE = "TouchActionLabel"
local SCALE_NAME = "MissionControlScale"

local MobileActionButton = {}
local buttonStates = setmetatable({} :: { [GuiButton]: ButtonState }, { __mode = "k" })
local buttonArtwork = setmetatable({} :: { [GuiButton]: ButtonArtwork }, { __mode = "k" })
local warnedMissingTemplate = false
-- Buttons drawn as plain text because PlayerGui.HUD's touch template wasn't there yet. The client
-- controllers start before StarterGui's HUD is copied in, so the first buttons could miss it and stay
-- white text for the whole run (human, 2026-11-21: "it's just white text"; Studio printed the fallback
-- warning at startup). They're restyled from the template once it arrives.
local fallbackButtons = setmetatable({} :: { [GuiButton]: boolean }, { __mode = "k" })
local watchedPlayerGuis = setmetatable({} :: { [PlayerGui]: RBXScriptConnection }, { __mode = "k" })
local watchForTemplate: (playerGui: PlayerGui) -> ()

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function color(value: TouchActionPresentation.Color): Color3
	return Color3.fromRGB(value.R, value.G, value.B)
end

local function findScale(button: GuiButton): UIScale
	local existing = button:FindFirstChild(SCALE_NAME)
	if existing ~= nil and not existing:IsA("UIScale") then
		existing:Destroy()
		existing = nil
	end
	if existing and existing:IsA("UIScale") then
		return existing
	end
	local scale = Instance.new("UIScale")
	scale.Name = SCALE_NAME
	scale.Scale = TOUCH.STATES.Ready.scale
	scale.Parent = button
	return scale
end

local function syncArtworkLayout(button: GuiButton, primary: boolean?): ()
	local artwork = buttonArtwork[button]
	if artwork == nil then
		return
	end
	local state = buttonStates[button]
	local isPrimary = if primary ~= nil
		then primary
		else if state ~= nil
			then state.placement == "Right"
			else button:GetAttribute("LunarSecondary") ~= true and button.Name ~= "SprintButton"
	local constraint = artwork.label:FindFirstChildWhichIsA("UITextSizeConstraint")
	if constraint == nil then
		constraint = Instance.new("UITextSizeConstraint")
		constraint.Parent = artwork.label
	end
	constraint.MinTextSize = TOUCH.TEXT_MIN_SIZE
	constraint.MaxTextSize = if isPrimary then TOUCH.PRIMARY_TEXT_MAX_SIZE else TOUCH.SECONDARY_TEXT_MAX_SIZE
	local offsets: { [string]: number } = TOUCH.LAYER_OFFSETS
	for _, child in button:GetChildren() do
		local offset = offsets[child.Name]
		if child:IsA("GuiObject") and offset ~= nil then
			child.ZIndex = button.ZIndex + offset
		end
	end
end

local function setLabel(button: GuiButton, rawLabel: string): ()
	button:SetAttribute(LABEL_ATTRIBUTE, rawLabel)
	local artwork = buttonArtwork[button]
	if artwork == nil then
		return
	end
	artwork.label.Text = if artwork.actionState == "Blocked"
		then TOUCH.BLOCKED_LABEL
		else TouchActionPresentation.Label(rawLabel)
	if artwork.icon ~= nil then
		artwork.icon.Image = TouchActionPresentation.Icon(rawLabel)
	end
end

type TemplateParts = { back: ImageLabel, fill: Frame, icon: ImageLabel, label: TextLabel }

-- The artist's touch template parts in the button's PlayerGui.HUD, or nil while any is missing.
local function findTemplate(button: GuiButton): TemplateParts?
	local playerGui = button:FindFirstAncestorWhichIsA("PlayerGui")
	local hud = if playerGui ~= nil then playerGui:FindFirstChild("HUD") else nil
	local template = if hud ~= nil then hud:FindFirstChild(TOUCH.TEMPLATE_NAME) else nil
	local back = if template ~= nil then template:FindFirstChild("Back") else nil
	local fill = if template ~= nil then template:FindFirstChild("Fill") else nil
	local icon = if template ~= nil then template:FindFirstChild("Icon") else nil
	local label = if template ~= nil then template:FindFirstChild("T") else nil
	if
		back ~= nil
		and back:IsA("ImageLabel")
		and fill ~= nil
		and fill:IsA("Frame")
		and icon ~= nil
		and icon:IsA("ImageLabel")
		and label ~= nil
		and label:IsA("TextLabel")
	then
		return { back = back, fill = fill, icon = icon, label = label }
	end
	return nil
end

local function createArtwork(button: GuiButton): ButtonArtwork
	local playerGui = button:FindFirstAncestorWhichIsA("PlayerGui")
	local parts = findTemplate(button)
	if parts ~= nil then
		local back, fill, icon, label = parts.back, parts.fill, parts.icon, parts.label
		local backCopy = back:Clone()
		local fillCopy = fill:Clone()
		local iconCopy = icon:Clone()
		local labelCopy = label:Clone()
		local copies: { GuiObject } = { backCopy, fillCopy, iconCopy, labelCopy }
		for _, child in copies do
			child.Active = false
			child.Visible = true
			child.Parent = button
		end
		return {
			back = backCopy,
			fill = fillCopy,
			icon = iconCopy,
			label = labelCopy,
			fromTemplate = true,
			actionState = "NotReady",
		}
	end
	if not warnedMissingTemplate then
		warnedMissingTemplate = true
		warn(TOUCH.FALLBACK_WARNING)
	end
	fallbackButtons[button] = true
	if playerGui ~= nil and playerGui:IsA("PlayerGui") then
		watchForTemplate(playerGui)
	end
	local fallback = Instance.new("TextLabel")
	fallback.Name = "T"
	fallback.BackgroundTransparency = 1
	fallback.Size = UDim2.fromScale(1, 1)
	fallback.FontFace = Font.new(TOUCH.FALLBACK_FONT, Enum.FontWeight.Heavy)
	fallback.TextScaled = true
	fallback.TextWrapped = true
	fallback.TextStrokeTransparency = 1
	fallback.Active = false
	fallback.Parent = button
	return { back = nil, fill = nil, icon = nil, label = fallback, fromTemplate = false, actionState = "NotReady" }
end

local function applyStyle(button: GuiButton): ()
	local currentLabel = button:GetAttribute(LABEL_ATTRIBUTE) or button:GetAttribute("LunarAction")
	local rawLabel = if type(currentLabel) == "string"
		then currentLabel
		else if button.Name == "SprintButton"
			then TOUCH.LABELS.SPRINT
			else if button:IsA("TextButton") and button.Text ~= "" then button.Text else TOUCH.DEFAULT_LABEL
	button:SetAttribute(STYLE_ATTRIBUTE, true)
	button.Active = false
	button.AnchorPoint = Vector2.zero
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.BorderSizePixel = 0
	button.ClipsDescendants = false
	button.Modal = false
	button.Rotation = 0
	button.Selectable = false
	findScale(button)

	for _, child in button:GetChildren() do
		if
			child:IsA("UIStroke")
			or child:IsA("UICorner")
			or child:IsA("UIGradient")
			or child.Name == "LunarActionIcon"
			or child.Name == "LunarActionCopy"
		then
			child:Destroy()
		end
	end
	if button:IsA("ImageButton") then
		button.ImageTransparency = 1
	elseif button:IsA("TextButton") then
		button.TextTransparency = 1
		button.TextStrokeTransparency = 1
	end
	local existing = buttonArtwork[button]
	if existing == nil or not existing.fromTemplate then
		for _, name in { "Back", "Fill", "Icon", "T" } do
			local child = button:FindFirstChild(name)
			if child ~= nil then
				child:Destroy()
			end
		end
		buttonArtwork[button] = createArtwork(button)
	end
	syncArtworkLayout(button)
	setLabel(button, rawLabel)
end

local function isPrimaryPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

local function applyLook(button: GuiButton, visualState: TouchActionPresentation.VisualState, state: ButtonState?): ()
	local artwork = buttonArtwork[button]
	if artwork == nil then
		return
	end
	local look = TouchActionPresentation.Look(visualState)
	local fill, icon, label = artwork.fill, artwork.icon, artwork.label
	local scaleObject = findScale(button)
	if state == nil then
		if fill ~= nil then
			fill.BackgroundColor3 = color(look.fillColor)
			fill.BackgroundTransparency = look.fillTransparency
		end
		if icon ~= nil then
			icon.ImageColor3 = color(look.iconColor)
			icon.ImageTransparency = look.iconTransparency
		end
		label.TextColor3 = color(look.labelColor)
		label.TextTransparency = look.labelTransparency
		scaleObject.Scale = look.scale
		return
	end
	for _, tween in state.colorTweens do
		tween:Cancel()
	end
	table.clear(state.colorTweens)
	if state.scaleTween ~= nil then
		state.scaleTween:Cancel()
	end
	local colorMotion = HUDConfig.MOTION.TOUCH_BUTTON_COLOR
	local colorInfo = TweenInfo.new(
		colorMotion.DURATION,
		Enum.EasingStyle[colorMotion.STYLE],
		Enum.EasingDirection[colorMotion.DIRECTION]
	)
	if fill ~= nil then
		table.insert(
			state.colorTweens,
			TweenService:Create(
				fill,
				colorInfo,
				{ BackgroundColor3 = color(look.fillColor), BackgroundTransparency = look.fillTransparency }
			)
		)
	end
	if icon ~= nil then
		table.insert(
			state.colorTweens,
			TweenService:Create(
				icon,
				colorInfo,
				{ ImageColor3 = color(look.iconColor), ImageTransparency = look.iconTransparency }
			)
		)
	end
	table.insert(
		state.colorTweens,
		TweenService:Create(
			label,
			colorInfo,
			{ TextColor3 = color(look.labelColor), TextTransparency = look.labelTransparency }
		)
	)
	local scaleMotion = HUDConfig.MOTION.TOUCH_BUTTON_SCALE
	local scaleTween = TweenService:Create(
		scaleObject,
		TweenInfo.new(
			scaleMotion.DURATION,
			Enum.EasingStyle[scaleMotion.STYLE],
			Enum.EasingDirection[scaleMotion.DIRECTION]
		),
		{ Scale = look.scale }
	)
	state.scaleTween = scaleTween
	for _, tween in state.colorTweens do
		tween:Play()
	end
	scaleTween:Play()
end

local function applyVisualState(state: ButtonState, animate: boolean): ()
	if state.destroyed or state.button.Parent == nil then
		return
	end
	local actionState = state.actionState
		or (if state.enabled == true and state.highlighted == true then "Ready" else "NotReady")
	local visualState: TouchActionPresentation.VisualState = if state.pressed then "Pressed" else actionState
	local rawLabel = state.button:GetAttribute(LABEL_ATTRIBUTE)
	setLabel(state.button, if type(rawLabel) == "string" then rawLabel else TOUCH.DEFAULT_LABEL)
	applyLook(state.button, visualState, if animate then state else nil)
end

local function isEffectivelyVisible(candidate: GuiObject, playerGui: PlayerGui, allowHiddenTouchGui: boolean?): boolean
	local current: Instance? = candidate
	while current ~= nil and current ~= playerGui do
		if current:IsA("GuiObject") and not current.Visible then
			return false
		elseif
			current:IsA("ScreenGui")
			and not current.Enabled
			and not (allowHiddenTouchGui == true and current.Name == "TouchGui" and current.Parent == playerGui)
		then
			return false
		end
		current = current.Parent
	end
	return current == playerGui
end

local function findJumpButton(playerGui: PlayerGui): GuiObject?
	local touchGui = playerGui:FindFirstChild("TouchGui")
	if touchGui == nil then
		return nil
	end
	local candidate = touchGui:FindFirstChild("JumpButton", true)
	return if candidate and candidate:IsA("GuiObject") then candidate else nil
end

local function syncVisibility(state: ButtonState): ()
	local jumpButton = state.jumpButton
	local player = state.playerGui.Parent
	-- Crafting suppresses TouchGui while blocking movement and jump. Its authored
	-- JumpButton geometry still anchors only the marked output actions.
	local allowHiddenTouchGui = state.button:GetAttribute("CraftingOutputAction") == true
		and player ~= nil
		and player:IsA("Player")
		and player:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true
		and player:GetAttribute(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME) == true
	-- An open Settings or Guide panel hides the action buttons with the rest of the UI. Roblox's
	-- own thumbstick and jump stay, so the player can still move.
	local panelOpen = player ~= nil
		and player:IsA("Player")
		and player:GetAttribute(HUDConfig.ATTRIBUTES.PANEL_OPEN) == true
	state.button.Visible = state.requestedVisible
		and not panelOpen
		and UserInputService.TouchEnabled
		and jumpButton ~= nil
		and isEffectivelyVisible(jumpButton, state.playerGui, allowHiddenTouchGui)
end

local function placeButton(state: ButtonState): ()
	local button = state.button
	local jumpButton = state.jumpButton
	if
		state.destroyed
		or button.Parent == nil
		or jumpButton == nil
		or jumpButton.Parent == nil
		or jumpButton.AbsoluteSize.X <= 0
		or jumpButton.AbsoluteSize.Y <= 0
	then
		syncVisibility(state)
		return
	end

	local primary = state.placement == "Right"
	local diameter = if primary
		then CONTROLS.PRIMARY_DIAMETER
		elseif state.placement == "Thumb" then math.max(
			CONTROLS.SECONDARY_DIAMETER,
			math.floor(jumpButton.AbsoluteSize.X * CONTROLS.THUMB_JUMP_SIZE_RATIO + 0.5)
		)
		else CONTROLS.SECONDARY_DIAMETER
	local size = Vector2.new(diameter, diameter)
	button.AnchorPoint = Vector2.zero
	button.Size = UDim2.fromOffset(diameter, diameter)
	button.ZIndex = math.max(jumpButton.ZIndex + CONFIG.Z_INDEX_ABOVE_JUMP, CONFIG.MIN_Z_INDEX)
	syncArtworkLayout(button, primary)
	local jumpPosition = jumpButton.AbsolutePosition
	local gap = CONTROLS.ACTION_GAP
	local primaryX = jumpPosition.X + jumpButton.AbsoluteSize.X - CONTROLS.PRIMARY_DIAMETER
	local primaryY = jumpPosition.Y - CONTROLS.PRIMARY_DIAMETER - gap
	local desiredPosition = if primary
		then Vector2.new(primaryX, primaryY)
		elseif state.placement == "Secondary" then Vector2.new(
			primaryX - diameter - gap,
			primaryY + (CONTROLS.PRIMARY_DIAMETER - diameter) / 2
		)
		else Vector2.new(
			jumpPosition.X - diameter - gap,
			jumpPosition.Y + (jumpButton.AbsoluteSize.Y - diameter) / 2
		)
	local camera = Workspace.CurrentCamera
	if camera then
		local margin = CONFIG.SCREEN_MARGIN_PIXELS
		desiredPosition = Vector2.new(
			math.clamp(desiredPosition.X, margin, math.max(margin, camera.ViewportSize.X - size.X - margin)),
			math.clamp(desiredPosition.Y, margin, math.max(margin, camera.ViewportSize.Y - size.Y - margin))
		)
	end

	-- GameHUD and Roblox's TouchGui can use different inset policies. Correcting
	-- by the absolute pixel delta keeps both controls aligned without a frame loop.
	local delta = desiredPosition - button.AbsolutePosition
	if math.abs(delta.X) > 0.5 or math.abs(delta.Y) > 0.5 then
		button.Position = UDim2.new(
			button.Position.X.Scale,
			button.Position.X.Offset + delta.X,
			button.Position.Y.Scale,
			button.Position.Y.Offset + delta.Y
		)
	end
	syncVisibility(state)
end

local schedulePlacement: (ButtonState) -> ()

local function bindJumpButton(state: ButtonState, jumpButton: GuiObject?): ()
	if state.jumpButton == jumpButton then
		return
	end
	disconnectAll(state.jumpConnections)
	state.jumpButton = jumpButton
	if jumpButton == nil then
		return
	end

	for _, propertyName in { "AbsolutePosition", "AbsoluteSize", "Visible", "ZIndex" } do
		table.insert(
			state.jumpConnections,
			jumpButton:GetPropertyChangedSignal(propertyName):Connect(function()
				schedulePlacement(state)
			end)
		)
	end
	table.insert(
		state.jumpConnections,
		jumpButton.AncestryChanged:Connect(function()
			if not jumpButton:IsDescendantOf(state.playerGui) then
				bindJumpButton(state, nil)
				schedulePlacement(state)
			end
		end)
	)

	local ancestor = jumpButton.Parent
	while ancestor ~= nil and ancestor ~= state.playerGui do
		if ancestor:IsA("GuiObject") then
			table.insert(
				state.jumpConnections,
				ancestor:GetPropertyChangedSignal("Visible"):Connect(function()
					schedulePlacement(state)
				end)
			)
		elseif ancestor:IsA("ScreenGui") then
			table.insert(
				state.jumpConnections,
				ancestor:GetPropertyChangedSignal("Enabled"):Connect(function()
					schedulePlacement(state)
				end)
			)
		end
		ancestor = ancestor.Parent
	end
end

schedulePlacement = function(state: ButtonState): ()
	if state.destroyed then
		return
	end
	state.placementRevision += 1
	local revision = state.placementRevision
	task.defer(function()
		if state.destroyed or revision ~= state.placementRevision then
			return
		end
		local jumpButton = state.jumpButton
		if jumpButton == nil or not jumpButton:IsDescendantOf(state.playerGui) then
			bindJumpButton(state, findJumpButton(state.playerGui))
		end
		placeButton(state)
	end)
end

local function unbind(button: GuiButton): ()
	local state = buttonStates[button]
	if state == nil or state.destroyed then
		return
	end
	state.destroyed = true
	for _, tween in state.colorTweens do
		tween:Cancel()
	end
	if state.scaleTween then
		state.scaleTween:Cancel()
	end
	disconnectAll(state.jumpConnections)
	disconnectAll(state.connections)
	buttonStates[button] = nil
end

-- Restyles every text-fallback button whose template has arrived, keeping its label and action
-- state. A button out of PlayerGui, or still without a full template, is left as it is.
local function restyleFallbacks(): ()
	for button in fallbackButtons do
		if findTemplate(button) == nil then
			continue
		end
		local previous = buttonArtwork[button]
		applyStyle(button)
		local artwork = buttonArtwork[button]
		if artwork == nil or not artwork.fromTemplate then
			continue
		end
		fallbackButtons[button] = nil
		if previous ~= nil then
			artwork.actionState = previous.actionState
		end
		local state = buttonStates[button]
		if state ~= nil then
			applyVisualState(state, false)
		else
			applyLook(button, artwork.actionState, nil)
		end
	end
end

function watchForTemplate(playerGui: PlayerGui): ()
	if watchedPlayerGuis[playerGui] ~= nil then
		return
	end
	watchedPlayerGuis[playerGui] = playerGui.DescendantAdded:Connect(function(descendant: Instance)
		if descendant.Name ~= TOUCH.TEMPLATE_NAME and descendant.Name ~= "HUD" then
			return
		end
		-- Deferred so the template's own children have arrived with it.
		task.defer(function()
			restyleFallbacks()
			local connection = watchedPlayerGuis[playerGui]
			if next(fallbackButtons) == nil and connection ~= nil then
				connection:Disconnect()
				watchedPlayerGuis[playerGui] = nil
			end
		end)
	end)
end

function MobileActionButton.CreateImage(parent: Instance, name: string, image: string): ImageButton
	local button = Instance.new("ImageButton")
	button.Name = name
	button.Image = image
	button.Parent = parent
	applyStyle(button)
	return button
end

function MobileActionButton.Style(button: GuiButton): ()
	applyStyle(button)
end

function MobileActionButton.BindToJump(button: GuiButton, placement: Placement): ()
	unbind(button)
	applyStyle(button)
	local playerGuiCandidate = button:FindFirstAncestorWhichIsA("PlayerGui")
	if playerGuiCandidate == nil or not playerGuiCandidate:IsA("PlayerGui") then
		error(`[MobileActionButton] {button:GetFullName()} must be under a PlayerGui`, 2)
	end
	local state: ButtonState = {
		button = button,
		playerGui = playerGuiCandidate,
		placement = placement,
		connections = {},
		jumpConnections = {},
		jumpButton = nil,
		requestedVisible = button.Visible,
		enabled = nil,
		highlighted = nil,
		pressed = false,
		activeInput = nil,
		colorTweens = {},
		actionState = nil,
		scaleTween = nil,
		placementRevision = 0,
		destroyed = false,
	}
	buttonStates[button] = state

	table.insert(
		state.connections,
		button.InputBegan:Connect(function(input: InputObject)
			if state.enabled == true and state.activeInput == nil and isPrimaryPress(input) then
				state.activeInput = input
				state.pressed = true
				applyVisualState(state, true)
			end
		end)
	)
	table.insert(
		state.connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if input == state.activeInput then
				state.activeInput = nil
				state.pressed = false
				applyVisualState(state, true)
			end
		end)
	)
	table.insert(
		state.connections,
		UserInputService.WindowFocusReleased:Connect(function()
			if state.activeInput ~= nil or state.pressed then
				state.activeInput = nil
				state.pressed = false
				applyVisualState(state, true)
			end
		end)
	)
	table.insert(
		state.connections,
		UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(function()
			schedulePlacement(state)
		end)
	)
	table.insert(
		state.connections,
		state.playerGui.DescendantAdded:Connect(function(descendant: Instance)
			if
				descendant.Name == "TouchGui"
				or descendant.Name == "TouchControlFrame"
				or descendant.Name == "JumpButton"
			then
				schedulePlacement(state)
			end
		end)
	)
	table.insert(
		state.connections,
		state.playerGui.DescendantRemoving:Connect(function(descendant: Instance)
			if
				descendant == state.jumpButton
				or descendant.Name == "TouchGui"
				or descendant.Name == "TouchControlFrame"
			then
				bindJumpButton(state, nil)
				schedulePlacement(state)
			end
		end)
	)
	table.insert(
		state.connections,
		button.AncestryChanged:Connect(function()
			if not button:IsDescendantOf(state.playerGui) then
				unbind(button)
			end
		end)
	)
	local owner = state.playerGui.Parent
	if owner ~= nil and owner:IsA("Player") then
		table.insert(
			state.connections,
			owner:GetAttributeChangedSignal(HUDConfig.ATTRIBUTES.PANEL_OPEN):Connect(function()
				syncVisibility(state)
			end)
		)
	end
	local gameHUD = button:FindFirstAncestorWhichIsA("ScreenGui")
	if gameHUD then
		table.insert(
			state.connections,
			gameHUD:GetAttributeChangedSignal(GameConfig.HUD.LAYOUT_REVISION_ATTRIBUTE_NAME):Connect(function()
				schedulePlacement(state)
			end)
		)
	end

	bindJumpButton(state, findJumpButton(state.playerGui))
	schedulePlacement(state)
end

function MobileActionButton.SetVisible(button: GuiButton, visible: boolean): ()
	local state = buttonStates[button]
	if state == nil then
		button.Visible = visible
		return
	end
	state.requestedVisible = visible
	schedulePlacement(state)
end

function MobileActionButton.SetLabel(button: GuiButton, rawLabel: string): ()
	if buttonArtwork[button] == nil then
		applyStyle(button)
	end
	setLabel(button, rawLabel)
end

function MobileActionButton.SetState(
	button: GuiButton,
	enabled: boolean,
	highlighted: boolean,
	explicitState: ActionState?
): ()
	local state = buttonStates[button]
	button.Active = enabled
	button.Selectable = false
	local actionState: ActionState = explicitState or (if enabled and highlighted then "Ready" else "NotReady")
	local artwork = buttonArtwork[button]
	if artwork ~= nil then
		artwork.actionState = actionState
	end
	if state == nil then
		applyLook(button, actionState, nil)
		local rawLabel = button:GetAttribute(LABEL_ATTRIBUTE)
		setLabel(button, if type(rawLabel) == "string" then rawLabel else TOUCH.DEFAULT_LABEL)
		return
	end
	if state.enabled == enabled and state.highlighted == highlighted and state.actionState == actionState then
		return
	end
	state.enabled = enabled
	state.highlighted = highlighted
	state.actionState = actionState
	if not enabled then
		state.activeInput = nil
		state.pressed = false
	end
	applyVisualState(state, true)
end

function MobileActionButton.FindJumpButton(playerGui: PlayerGui): GuiObject?
	return findJumpButton(playerGui)
end

function MobileActionButton.IsEffectivelyVisible(
	candidate: GuiObject,
	playerGui: PlayerGui,
	allowHiddenTouchGui: boolean?
): boolean
	return isEffectivelyVisible(candidate, playerGui, allowHiddenTouchGui)
end

function MobileActionButton.Destroy(button: GuiButton): ()
	unbind(button)
	button:Destroy()
end

return table.freeze(MobileActionButton)
