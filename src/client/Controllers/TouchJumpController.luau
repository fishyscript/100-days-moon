--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local MobileActionButton = require(script.Parent.Parent.UI.MobileActionButton)
local CONFIG = HUDConfig.TOUCH_BUTTONS.JUMP
local localPlayer = Players.LocalPlayer

local TouchJumpController = { Priority = 26 }

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

function TouchJumpController.Init(): ()
	local resolvedGui = localPlayer:WaitForChild("PlayerGui")
	assert(resolvedGui:IsA("PlayerGui"), "[TouchJumpController] PlayerGui must be a PlayerGui")
	local playerGui = resolvedGui :: PlayerGui
	local defaultButton: ImageButton? = nil
	local defaultTransparency = 0
	local defaultInteractable = true
	local defaultSuppressed = false
	local defaultAncestryDirty = false
	local defaultConnections: { RBXScriptConnection } = {}
	local viewConnections: { RBXScriptConnection } = {}
	local holdConnections: { RBXScriptConnection } = {}
	local tweens: { Tween } = {}
	local view: Frame? = nil
	local fill: Frame? = nil
	local label: TextLabel? = nil
	local scale: UIScale? = nil
	local activeInput: InputObject? = nil
	local heldHumanoid: Humanoid? = nil
	local holdBound = false
	local warned = false
	local queued = false
	local refresh: () -> ()
	local scheduleRefresh: () -> ()

	local function setPressed(pressed: boolean, immediate: boolean?): ()
		for _, tween in tweens do
			tween:Cancel()
		end
		table.clear(tweens)
		local currentFill, currentLabel, currentScale = fill, label, scale
		if currentFill == nil or currentLabel == nil or currentScale == nil then
			return
		end
		local rgb = if pressed then CONFIG.LABEL_PRESSED_COLOR else CONFIG.LABEL_READY_COLOR
		local targets = {
			{
				instance = currentFill,
				properties = {
					BackgroundTransparency = if pressed
						then CONFIG.FILL_PRESSED_TRANSPARENCY
						else CONFIG.FILL_READY_TRANSPARENCY,
				},
			},
			{
				instance = currentLabel,
				properties = {
					TextColor3 = Color3.fromRGB(rgb.R, rgb.G, rgb.B),
					TextTransparency = if pressed then 0 else CONFIG.LABEL_READY_TRANSPARENCY,
				},
			},
			{
				instance = currentScale,
				properties = { Scale = if pressed then CONFIG.PRESS_SCALE else CONFIG.IDLE_SCALE },
			},
		}
		for _, target in targets do
			local tween = TweenService:Create(
				target.instance,
				TweenInfo.new(
					if immediate then 0 else CONFIG.TWEEN_TIME,
					Enum.EasingStyle[CONFIG.TWEEN_EASING_STYLE],
					Enum.EasingDirection[CONFIG.TWEEN_EASING_DIRECTION]
				),
				target.properties
			)
			table.insert(tweens, tween)
			tween:Play()
		end
	end

	local function unbindHold(): ()
		if holdBound then
			holdBound = false
			RunService:UnbindFromRenderStep(CONFIG.HOLD_RENDER_STEP_NAME)
		end
	end

	local function stopHolding(): ()
		local wasHeld = activeInput ~= nil
		activeInput = nil
		disconnectAll(holdConnections)
		unbindHold()
		if heldHumanoid and heldHumanoid.Parent then
			heldHumanoid.Jump = false
		end
		heldHumanoid = nil
		if wasHeld then
			setPressed(false)
		end
	end

	local function canHold(): boolean
		return UserInputService.TouchEnabled
			and not GuiService.MenuIsOpen
			and view ~= nil
			and MobileActionButton.IsEffectivelyVisible(view, playerGui)
			and defaultButton ~= nil
			and MobileActionButton.IsEffectivelyVisible(defaultButton, playerGui)
	end

	local function beginHolding(input: InputObject): ()
		if input.UserInputType ~= Enum.UserInputType.Touch or activeInput ~= nil or not canHold() then
			return
		end
		local character = localPlayer.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid == nil or humanoid.Health <= 0 then
			return
		end
		activeInput = input
		heldHumanoid = humanoid
		humanoid.Jump = true
		setPressed(true)
		table.insert(
			holdConnections,
			input:GetPropertyChangedSignal("UserInputState"):Connect(function(): ()
				if
					input.UserInputState == Enum.UserInputState.End
					or input.UserInputState == Enum.UserInputState.Cancel
				then
					stopHolding()
				end
			end)
		)
		local function repeatJump(): ()
			if
				not canHold()
				or humanoid.Parent == nil
				or humanoid.Health <= 0
				or localPlayer.Character ~= character
			then
				stopHolding()
				return
			end
			humanoid.Jump = true
		end
		-- ControlModule rewrites Humanoid.Jump from its own (hidden) touch button every
		-- render step at Input priority, and the Humanoid reads Jump before PreSimulation:
		-- a Studio check on 2026-11-14 found PreSimulation and Heartbeat writes never jump,
		-- while a write bound just after ControlModule does. So the held jump is reapplied
		-- right after ControlModule each frame. It is bound only during a hold, allocates
		-- nothing per frame, and leaves server movement rules intact.
		holdBound = true
		RunService:BindToRenderStep(
			CONFIG.HOLD_RENDER_STEP_NAME,
			Enum.RenderPriority.Input.Value + CONFIG.HOLD_RENDER_PRIORITY_OFFSET,
			repeatJump
		)
	end

	local function suppressDefault(): ()
		local button = defaultButton
		if button == nil then
			return
		end
		-- Hide Roblox's button only while ours is really on screen, so a stale or failed
		-- refresh falls back to the native jump instead of leaving no jump at all.
		local suppress = UserInputService.TouchEnabled
			and view ~= nil
			and MobileActionButton.IsEffectivelyVisible(view, playerGui)
		if suppress then
			if not defaultSuppressed then
				defaultTransparency = button.ImageTransparency
				defaultInteractable = button.Interactable
				defaultSuppressed = true
			end
			button.ImageTransparency = 1
			button.Interactable = false
		elseif defaultSuppressed then
			defaultSuppressed = false
			button.ImageTransparency = defaultTransparency
			button.Interactable = defaultInteractable
		end
	end

	local function bindDefault(button: ImageButton?): ()
		if defaultButton == button and not defaultAncestryDirty then
			return
		end
		defaultAncestryDirty = false
		stopHolding()
		disconnectAll(defaultConnections)
		if defaultSuppressed and defaultButton and defaultButton.Parent then
			defaultButton.ImageTransparency = defaultTransparency
			defaultButton.Interactable = defaultInteractable
		end
		defaultSuppressed = false
		defaultButton = button
		if button == nil then
			return
		end
		defaultTransparency = button.ImageTransparency
		defaultInteractable = button.Interactable
		for _, property in { "ImageTransparency", "Interactable" } do
			table.insert(defaultConnections, button:GetPropertyChangedSignal(property):Connect(suppressDefault))
		end
		for _, property in { "AbsolutePosition", "AbsoluteSize", "Visible", "ZIndex" } do
			table.insert(defaultConnections, button:GetPropertyChangedSignal(property):Connect(scheduleRefresh))
		end
		local ancestor: Instance? = button
		while ancestor and ancestor ~= playerGui do
			table.insert(
				defaultConnections,
				ancestor.AncestryChanged:Connect(function(): ()
					defaultAncestryDirty = true
					scheduleRefresh()
				end)
			)
			if ancestor:IsA("GuiObject") then
				table.insert(defaultConnections, ancestor:GetPropertyChangedSignal("Visible"):Connect(scheduleRefresh))
			elseif ancestor:IsA("ScreenGui") then
				table.insert(defaultConnections, ancestor:GetPropertyChangedSignal("Enabled"):Connect(scheduleRefresh))
				table.insert(
					defaultConnections,
					ancestor:GetPropertyChangedSignal("DisplayOrder"):Connect(scheduleRefresh)
				)
			end
			ancestor = ancestor.Parent
		end
	end

	local function createView(): ()
		if view and view:IsDescendantOf(playerGui) then
			return
		end
		stopHolding()
		disconnectAll(viewConnections)
		view, fill, label, scale = nil, nil, nil, nil
		if not UserInputService.TouchEnabled then
			return
		end
		local gameHUD = playerGui:FindFirstChild("GameHUD")
		local hud = playerGui:FindFirstChild("HUD")
		local template = if hud then hud:FindFirstChild(CONFIG.TEMPLATE_NAME) else nil
		if gameHUD == nil or not gameHUD:IsA("ScreenGui") then
			return
		end
		local authoredFill = if template then template:FindFirstChild("Fill") else nil
		local authoredLabel = if template then template:FindFirstChild("T") else nil
		if
			not (
				template
				and template:IsA("Frame")
				and authoredFill
				and authoredFill:IsA("Frame")
				and authoredLabel
				and authoredLabel:IsA("TextLabel")
			)
		then
			if not warned then
				warn(CONFIG.FALLBACK_WARNING)
				warned = true
			end
			return
		end
		local clone = template:Clone()
		clone.Name = CONFIG.BUTTON_NAME
		clone.Visible = false
		clone.AnchorPoint = Vector2.zero
		clone.Parent = gameHUD
		view = clone
		fill = clone:FindFirstChild("Fill") :: Frame
		label = clone:FindFirstChild("T") :: TextLabel
		label.Text = CONFIG.LABEL
		local uiScale = Instance.new("UIScale")
		uiScale.Name = "TouchJumpScale"
		uiScale.Parent = clone
		scale = uiScale
		local inputButton = Instance.new("TextButton")
		inputButton.Name = "Input"
		inputButton.Text = ""
		inputButton.BackgroundTransparency = 1
		inputButton.AutoButtonColor = false
		inputButton.Active = true
		inputButton.Size = UDim2.fromScale(1, 1)
		inputButton.Parent = clone
		table.insert(viewConnections, inputButton.InputBegan:Connect(beginHolding))
		table.insert(
			viewConnections,
			inputButton.InputEnded:Connect(function(input: InputObject): ()
				if input == activeInput then
					stopHolding()
				end
			end)
		)
		table.insert(
			viewConnections,
			clone:GetPropertyChangedSignal("Visible"):Connect(function(): ()
				if not clone.Visible then
					stopHolding()
				end
				suppressDefault()
			end)
		)
		table.insert(
			viewConnections,
			clone.AncestryChanged:Connect(function(): ()
				stopHolding()
				scheduleRefresh()
			end)
		)
		for _, property in { "Enabled", "AbsoluteSize", "ScreenInsets", "IgnoreGuiInset" } do
			table.insert(viewConnections, gameHUD:GetPropertyChangedSignal(property):Connect(scheduleRefresh))
		end
		setPressed(false, true)
	end

	refresh = function(): ()
		createView()
		local candidate = MobileActionButton.FindJumpButton(playerGui)
		bindDefault(if candidate and candidate:IsA("ImageButton") then candidate else nil)
		local currentView, button = view, defaultButton
		if currentView == nil then
			suppressDefault()
			return
		end
		currentView.Visible = UserInputService.TouchEnabled
			and button ~= nil
			and MobileActionButton.IsEffectivelyVisible(button, playerGui)
		suppressDefault()
		if not currentView.Visible or not canHold() then
			stopHolding()
		end
		if button == nil or button.AbsoluteSize.X <= 0 or button.AbsoluteSize.Y <= 0 then
			return
		end
		currentView.Size = UDim2.fromOffset(button.AbsoluteSize.X, button.AbsoluteSize.Y)
		local delta = button.AbsolutePosition - currentView.AbsolutePosition
		if delta.X ~= 0 or delta.Y ~= 0 then
			currentView.Position =
				UDim2.new(0, currentView.Position.X.Offset + delta.X, 0, currentView.Position.Y.Offset + delta.Y)
		end
		currentView.ZIndex = button.ZIndex + CONFIG.Z_INDEX_OFFSET
		local maxIndex = currentView.ZIndex
		for _, descendant in currentView:GetDescendants() do
			if descendant:IsA("GuiObject") and descendant.Name ~= "Input" then
				local offset = descendant:GetAttribute("TouchJumpLayer")
				if type(offset) ~= "number" then
					offset = descendant.ZIndex
					descendant:SetAttribute("TouchJumpLayer", offset)
				end
				descendant.ZIndex = currentView.ZIndex + (offset :: number)
				maxIndex = math.max(maxIndex, descendant.ZIndex)
			end
		end
		local inputButton = currentView:FindFirstChild("Input") :: TextButton
		inputButton.ZIndex = maxIndex + CONFIG.Z_INDEX_OFFSET
		local screen = button:FindFirstAncestorWhichIsA("ScreenGui")
		local gameHUD = currentView.Parent
		if screen and gameHUD and gameHUD:IsA("ScreenGui") then
			gameHUD.DisplayOrder = math.max(gameHUD.DisplayOrder, screen.DisplayOrder + CONFIG.DISPLAY_ORDER_OFFSET)
		end
	end

	local function runScheduledRefresh(): ()
		queued = false
		refresh()
	end

	scheduleRefresh = function(): ()
		if not canHold() then
			stopHolding()
		end
		if queued then
			return
		end
		queued = true
		-- Other HUD code churns PlayerGui from deep deferred chains. At Roblox's re-entrancy
		-- cap task.defer logs an error and silently drops the callback (it does not throw),
		-- which would leave `queued` latched. task.delay resumes from the scheduler, so the
		-- refresh always runs (next frame).
		task.delay(0, runScheduledRefresh)
	end
	playerGui.DescendantAdded:Connect(scheduleRefresh)
	playerGui.DescendantRemoving:Connect(scheduleRefresh)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(scheduleRefresh)
	UserInputService.InputEnded:Connect(function(input: InputObject): ()
		if input == activeInput then
			stopHolding()
		end
	end)
	UserInputService.WindowFocusReleased:Connect(stopHolding)
	-- Guide/Settings panels don't block movement (docs/specs/new-game-hud.md, Q17), so only
	-- Roblox's own menu stops a held jump.
	GuiService.MenuOpened:Connect(stopHolding)
	localPlayer.CharacterRemoving:Connect(stopHolding)
	refresh()
end

return TouchJumpController
