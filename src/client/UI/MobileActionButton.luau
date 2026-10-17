--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local LunarControls = require(script.Parent.LunarControls)
local CONTROLS = GameConfig.HUD.CONTROLS

export type Placement = "Above" | "Right" | "Secondary"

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
	pressed: boolean,
	activeInput: InputObject?,
	colorTween: Tween?,
	scaleTween: Tween?,
	placementRevision: number,
	destroyed: boolean,
}

local CONFIG = GameConfig.MOBILE_ACTION_BUTTONS
local STYLE_ATTRIBUTE = "RepoMobileActionButton"
local SCALE_NAME = "MissionControlScale"
local STROKE_NAME = "MissionControlStroke"
local CORNER_NAME = "MobileActionCorner"

local MobileActionButton = {}
local buttonStates: { [GuiButton]: ButtonState } = setmetatable({}, { __mode = "k" }) :: any

local function disconnectAll(connections: { RBXScriptConnection })
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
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
	scale.Scale = CONFIG.IDLE_SCALE
	scale.Parent = button
	return scale
end

local function findStroke(button: GuiButton): UIStroke
	local existing = button:FindFirstChild(STROKE_NAME)
	if existing ~= nil and not existing:IsA("UIStroke") then
		existing:Destroy()
		existing = nil
	end
	local stroke: UIStroke
	if existing and existing:IsA("UIStroke") then
		stroke = existing
	else
		stroke = Instance.new("UIStroke")
		stroke.Name = STROKE_NAME
		stroke.Parent = button
	end
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = CONFIG.STROKE_COLOR
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Thickness = CONFIG.STROKE_THICKNESS_PIXELS
	stroke.Transparency = CONFIG.ACTIVE_STROKE_TRANSPARENCY
	stroke.Enabled = false
	return stroke
end

local function findCorner(button: GuiButton): UICorner
	local existing = button:FindFirstChild(CORNER_NAME) or button:FindFirstChildWhichIsA("UICorner")
	if existing and existing:IsA("UICorner") then
		existing.Name = CORNER_NAME
		existing.CornerRadius = UDim.new(1, 0)
		return existing
	end
	local corner = Instance.new("UICorner")
	corner.Name = CORNER_NAME
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button
	return corner
end

local function applyStyle(button: GuiButton)
	button:SetAttribute(STYLE_ATTRIBUTE, true)
	button.Active = false
	button.AnchorPoint = Vector2.zero
	button.AutoButtonColor = false
	button.BorderSizePixel = 0
	button.ClipsDescendants = false
	button.Modal = false
	button.Rotation = 0
	button.Selectable = false

	findScale(button)
	findStroke(button)
	findCorner(button)

	if button:IsA("ImageButton") then
		button.BackgroundColor3 = CONFIG.IMAGE_BACKGROUND_COLOR
		button.BackgroundTransparency = CONFIG.IMAGE_BACKGROUND_TRANSPARENCY
		button.ImageColor3 = CONFIG.IDLE_COLOR
		button.ImageRectOffset = Vector2.zero
		button.ImageRectSize = Vector2.zero
		button.ImageTransparency = 0
		button.ScaleType = Enum.ScaleType.Fit
	elseif button:IsA("TextButton") then
		button.BackgroundColor3 = CONFIG.ACTION_BACKGROUND_COLOR
		button.BackgroundTransparency = CONFIG.ACTION_BACKGROUND_TRANSPARENCY
		button.Font = Enum.Font.GothamBold
		button.TextColor3 = CONFIG.IDLE_COLOR
		button.TextScaled = true
		button.TextWrapped = true
		local constraint = button:FindFirstChildWhichIsA("UITextSizeConstraint")
		if constraint == nil then
			constraint = Instance.new("UITextSizeConstraint")
			constraint.Name = "MobileActionTextConstraint"
			constraint.Parent = button
		end
		constraint.MinTextSize = CONFIG.TEXT_MIN_SIZE
		constraint.MaxTextSize = CONFIG.TEXT_MAX_SIZE
	end
	LunarControls.Action(
		button,
		if button.Name == "SprintButton" then "SPRINT" else tostring(button:GetAttribute("LunarAction") or "INTERACT")
	)
end

local function isPrimaryPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1
end

local function applyVisualState(state: ButtonState, animate: boolean)
	local button = state.button
	if state.destroyed or button.Parent == nil then
		return
	end

	local enabled = state.enabled == true
	local highlighted = enabled and state.highlighted == true
	local color = if not enabled
		then CONFIG.DISABLED_COLOR
		else if state.pressed and highlighted
			then CONFIG.PRESSED_ACTIVE_COLOR
			else if highlighted then CONFIG.ACTIVE_COLOR else CONFIG.IDLE_COLOR
	local scale = if state.pressed
		then CONFIG.PRESSED_SCALE
		else if highlighted then CONFIG.ACTIVE_SCALE else CONFIG.IDLE_SCALE

	local stroke = findStroke(button)
	if button:IsA("ImageButton") then
		stroke.Enabled = true
		stroke.Color = if highlighted then CONFIG.STROKE_COLOR else CONFIG.IMAGE_BORDER_COLOR
		stroke.Transparency = if highlighted
			then CONFIG.ACTIVE_STROKE_TRANSPARENCY
			else CONFIG.IMAGE_BORDER_TRANSPARENCY
	else
		stroke.Enabled = highlighted
		stroke.Color = CONFIG.STROKE_COLOR
		stroke.Transparency = if highlighted then CONFIG.ACTIVE_STROKE_TRANSPARENCY else 1
	end

	LunarControls.ActionState(button, color, enabled)
	stroke.Enabled = true
	stroke.Color = if highlighted then GameConfig.HUD.LUNAR_STYLE.CYAN else GameConfig.HUD.LUNAR_STYLE.TRACK
	stroke.Transparency = if enabled then 0 else 0.5
	if state.colorTween then
		state.colorTween:Cancel()
		state.colorTween = nil
	end
	if state.scaleTween then
		state.scaleTween:Cancel()
		state.scaleTween = nil
	end

	local colorGoal = if button:IsA("ImageButton") then { ImageColor3 = color } else { TextColor3 = color }
	local scaleObject = findScale(button)
	if not animate then
		if button:IsA("ImageButton") then
			button.ImageColor3 = color
		elseif button:IsA("TextButton") then
			button.TextColor3 = color
		end
		scaleObject.Scale = scale
		return
	end

	local colorTween = TweenService:Create(
		button,
		TweenInfo.new(CONFIG.COLOR_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		colorGoal
	)
	local scaleTween = TweenService:Create(
		scaleObject,
		TweenInfo.new(CONFIG.SCALE_TWEEN_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = scale }
	)
	state.colorTween = colorTween
	state.scaleTween = scaleTween
	colorTween:Play()
	scaleTween:Play()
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

local function syncVisibility(state: ButtonState)
	local jumpButton = state.jumpButton
	local player = state.playerGui.Parent
	-- Crafting suppresses TouchGui while blocking movement and jump. Its authored
	-- JumpButton geometry still anchors only the marked output actions.
	local allowHiddenTouchGui = state.button:GetAttribute("CraftingOutputAction") == true
		and player ~= nil
		and player:IsA("Player")
		and player:GetAttribute(GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME) == true
		and player:GetAttribute(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME) == true
	state.button.Visible = state.requestedVisible
		and UserInputService.TouchEnabled
		and jumpButton ~= nil
		and isEffectivelyVisible(jumpButton, state.playerGui, allowHiddenTouchGui)
end

local function placeButton(state: ButtonState)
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
	local diameter = if primary then CONTROLS.PRIMARY_DIAMETER else CONTROLS.SECONDARY_DIAMETER
	local size = Vector2.new(diameter, diameter)
	button.AnchorPoint = Vector2.zero
	button.Size = UDim2.fromOffset(diameter, diameter)
	button.ZIndex = math.max(jumpButton.ZIndex + CONFIG.Z_INDEX_ABOVE_JUMP, CONFIG.MIN_Z_INDEX)
	for _, child in button:GetChildren() do
		if child:IsA("GuiObject") and string.sub(child.Name, 1, 5) == "Lunar" then
			child.ZIndex = button.ZIndex + 2
		end
	end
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

local function bindJumpButton(state: ButtonState, jumpButton: GuiObject?)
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

schedulePlacement = function(state: ButtonState)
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

local function unbind(button: GuiButton)
	local state = buttonStates[button]
	if state == nil or state.destroyed then
		return
	end
	state.destroyed = true
	if state.colorTween then
		state.colorTween:Cancel()
	end
	if state.scaleTween then
		state.scaleTween:Cancel()
	end
	disconnectAll(state.jumpConnections)
	disconnectAll(state.connections)
	buttonStates[button] = nil
end

function MobileActionButton.CreateImage(parent: Instance, name: string, image: string): ImageButton
	local button = Instance.new("ImageButton")
	button.Name = name
	button.Image = image
	button.Parent = parent
	applyStyle(button)
	return button
end

function MobileActionButton.Style(button: GuiButton)
	applyStyle(button)
end

function MobileActionButton.BindToJump(button: GuiButton, placement: Placement)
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
		colorTween = nil,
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

function MobileActionButton.SetVisible(button: GuiButton, visible: boolean)
	local state = buttonStates[button]
	if state == nil then
		button.Visible = visible
		return
	end
	state.requestedVisible = visible
	schedulePlacement(state)
end

function MobileActionButton.SetState(button: GuiButton, enabled: boolean, highlighted: boolean)
	local state = buttonStates[button]
	if state == nil then
		button.Active = enabled
		return
	end
	button.Active = enabled
	button.Selectable = false
	if state.enabled == enabled and state.highlighted == highlighted then
		return
	end
	state.enabled = enabled
	state.highlighted = highlighted
	if not enabled then
		state.activeInput = nil
		state.pressed = false
	end
	applyVisualState(state, true)
end

function MobileActionButton.Destroy(button: GuiButton)
	unbind(button)
	button:Destroy()
end

return table.freeze(MobileActionButton)
