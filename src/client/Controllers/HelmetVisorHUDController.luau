--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GeneratorLink = require(ReplicatedStorage.Shared.Modules.GeneratorLink)
local CameraModeController = require(script.Parent.CameraModeController)
local VisorController = require(script.Parent.VisorController)

type TextObject = TextLabel | TextButton | TextBox

type AnimatedWidget = {
	object: GuiObject,
	shownSize: UDim2,
	tween: Tween?,
	targetVisible: boolean,
}

type LegacyWidget = {
	object: GuiObject,
	scale: UIScale,
	tween: Tween?,
	targetVisible: boolean,
}

local HelmetVisorHUDController = {
	Priority = 71,
}

local VISOR_HUD = GameConfig.VISOR.HUD
local TARGET_INDICATOR = VISOR_HUD.TARGET_INDICATOR
local MINING_PRESENTATION = GameConfig.MINING.PRESENTATION
local MELEE_FEEDBACK = GameConfig.MELEE.FEEDBACK
local localPlayer = Players.LocalPlayer

local fxGui: ScreenGui
local visorHudGui: ScreenGui
local generatorMarker: BasePart
local shellMotion: CanvasGroup
local shellImage: ImageLabel
local runtimeTint: Frame
local hudMotion: CanvasGroup
local leftPanel: GuiObject
local rightPanel: GuiObject
local reticlePanel: GuiObject
local telemetryPanel: GuiObject
local reticleWidget: AnimatedWidget
local rangefinder: Frame
local crosshair: Frame
local hotbar: Frame

local visorSections: { AnimatedWidget } = {}
local visorWidgetsByObject: { [GuiObject]: AnimatedWidget } = {}
local legacyWidgets: { LegacyWidget } = {}

local generatorValue: TextObject
local signalValue: TextObject
local signalFill: GuiObject
local nominalDot: GuiObject
local generatorTelemetry: TextObject
local reticleRange: TextObject

local visorPresentationRevision = 0
local legacyPresentationRevision = 0
local visorPresentationVisible: boolean? = nil
local legacyPresentationVisible: boolean? = nil
local responsiveLayoutQueued = false
local viewportSizeConnection: RBXScriptConnection? = nil
local crosshairAuthoredPosition = UDim2.fromScale(0.5, 0.5)
local crosshairReturnTween: Tween? = nil
local crosshairFollowingMouse = false
local customCursorActive = false
local reticleReady = false
local hotbarTween: Tween? = nil
local hotbarTargetY: number? = nil
local reticleRangeTween: Tween? = nil
local reticleRangeShownTransparency = 0
local reticleRangeVisible: boolean? = nil
local miningTargetReady = false
local combatTargetActive = false
local combatTargetCandidate = false
local combatTargetReady = false
local miningFeedbackRevision = 0
local miningFeedbackActive = false
local miningReticleStroke: UIStroke? = nil
local miningReticleScale: UIScale? = nil
local miningReticleStrokeTween: Tween? = nil
local miningReticleScaleTween: Tween? = nil
local interactionTargetLabel: TextLabel? = nil
local interactionTargetText: string? = nil
local interactionTargetColor = TARGET_INDICATOR.FALLBACK_COLOR
local interactionTargetAnchorX = 0.5
local interactionTargetAbove = true
local crosshairOnlyActive = false
local crosshairOnlyVisibility: { [GuiObject]: boolean }? = nil

local SHELL_SOURCE_WIDTH = 1024
local SHELL_SOURCE_HEIGHT = 576
local RETICLE_ASPECT = 720 / 480
local SIDE_MARGIN = 0.0375
local CENTER_GAP = 0.018
local RETICLE_MAX_HEIGHT = 0.444444444
local CROSSHAIR_RENDER_STEP_NAME = "HelmetVisorHUDCustomCursor"
local HOTBAR_POSITION_OWNER_ATTRIBUTE = "HelmetVisorOwnsPosition"
local CENTER_ANCHOR_POINT = Vector2.new(0.5, 0.5)

local VISOR_SECTION_NAMES = {
	"Section / Right Link",
	"Section / Top Telemetry",
}

local SIDE_SECTION_POSITIONS: { [string]: UDim2 } = {
	["Section / Right Link"] = UDim2.new(0.85, 0, 0.69, 0),
}

local TELEMETRY_POSITION = UDim2.new(0.5, 0, 0.13, 0)
local TELEMETRY_SIZE = UDim2.new(0.85, 0, 0.111, 0)

local function validateConfig()
	if
		VISOR_HUD.UPDATE_INTERVAL_SECONDS <= 0
		or VISOR_HUD.VIEW_TINT_TRANSPARENCY < 0
		or VISOR_HUD.VIEW_TINT_TRANSPARENCY > 1
		or VISOR_HUD.FILL_MAX_X_SCALE <= 0
		or VISOR_HUD.FILL_MAX_X_SCALE > 1
		or VISOR_HUD.HOTBAR_INSIDE_Y_SCALE < 0
		or VISOR_HUD.HOTBAR_INSIDE_Y_SCALE > 1
		or VISOR_HUD.HOTBAR_VISOR_Y_SCALE < 0
		or VISOR_HUD.HOTBAR_VISOR_Y_SCALE > 1
		or VISOR_HUD.HOTBAR_TWEEN_SECONDS <= 0
		or VISOR_HUD.CROSSHAIR_RETURN_SECONDS <= 0
		or VISOR_HUD.RETICLE_RANGE_TWEEN_SECONDS <= 0
		or VISOR_HUD.SIGNAL_AT_FOG_BOUNDARY <= 0
		or VISOR_HUD.SIGNAL_AT_FOG_BOUNDARY >= 1
		or VISOR_HUD.SIGNAL_ZERO_RADIUS_MULTIPLIER <= 1
		or VISOR_HUD.SIGNAL_GREEN_THRESHOLD <= VISOR_HUD.SIGNAL_ORANGE_THRESHOLD
		or VISOR_HUD.SIGNAL_GREEN_THRESHOLD > 1
		or VISOR_HUD.SIGNAL_ORANGE_THRESHOLD <= 0
		or VISOR_HUD.SECTION_REVEAL_SECONDS <= 0
		or VISOR_HUD.SECTION_HIDE_SECONDS <= 0
		or VISOR_HUD.SECTION_STAGGER_SECONDS < 0
		or VISOR_HUD.LEGACY_REVEAL_SECONDS <= 0
		or VISOR_HUD.LEGACY_HIDDEN_SCALE <= 0
		or VISOR_HUD.LEGACY_HIDDEN_SCALE >= 1
		or #VISOR_HUD.FLICKER_PATTERN_SECONDS == 0
		or TARGET_INDICATOR.WIDTH_PIXELS <= 0
		or TARGET_INDICATOR.HEIGHT_PIXELS <= 0
		or TARGET_INDICATOR.OFFSET_Y_PIXELS < 0
		or TARGET_INDICATOR.VIEWPORT_EDGE_PADDING_PIXELS < 0
		or TARGET_INDICATOR.TEXT_SIZE <= 0
		or TARGET_INDICATOR.TEXT_STROKE_TRANSPARENCY < 0
		or TARGET_INDICATOR.TEXT_STROKE_TRANSPARENCY > 1
	then
		error("[HelmetVisorHUDController] Visor HUD configuration is invalid", 2)
	end
	for _, duration in VISOR_HUD.FLICKER_PATTERN_SECONDS do
		if duration <= 0 then
			error("[HelmetVisorHUDController] Visor flicker durations must be positive", 2)
		end
	end
end

local function findUniqueDescendant(root: Instance, name: string): Instance
	local match: Instance? = nil
	for _, descendant in root:GetDescendants() do
		if descendant.Name == name then
			if match then
				error(
					`[HelmetVisorHUDController] {root:GetFullName()} contains more than one descendant named {name}`,
					2
				)
			end
			match = descendant
		end
	end
	if match == nil then
		error(`[HelmetVisorHUDController] Missing required descendant {root:GetFullName()}.{name}`, 2)
	end
	return match
end

local function expectScreenGui(parent: Instance, name: string): ScreenGui
	local child = parent:WaitForChild(name)
	if not child:IsA("ScreenGui") then
		error(`[HelmetVisorHUDController] Expected {child:GetFullName()} to be a ScreenGui, got {child.ClassName}`, 2)
	end
	return child
end

local function expectGuiObject(root: Instance, name: string): GuiObject
	local descendant = findUniqueDescendant(root, name)
	if not descendant:IsA("GuiObject") then
		error(
			`[HelmetVisorHUDController] Expected {descendant:GetFullName()} to be a GuiObject, got {descendant.ClassName}`,
			2
		)
	end
	return descendant
end

local function expectDirectGuiObject(parent: Instance, name: string): GuiObject
	local child = parent:WaitForChild(name)
	if not child:IsA("GuiObject") then
		error(`[HelmetVisorHUDController] Expected {child:GetFullName()} to be a GuiObject, got {child.ClassName}`, 2)
	end
	return child
end

local function expectTextObject(root: Instance, name: string): TextObject
	local descendant = findUniqueDescendant(root, name)
	if descendant:IsA("TextLabel") or descendant:IsA("TextButton") or descendant:IsA("TextBox") then
		return descendant :: any
	end
	error(
		`[HelmetVisorHUDController] Expected {descendant:GetFullName()} to be a text GuiObject, got {descendant.ClassName}`,
		2
	)
end

local function scaleUDim2(value: UDim2, scale: number): UDim2
	return UDim2.new(value.X.Scale * scale, value.X.Offset * scale, value.Y.Scale * scale, value.Y.Offset * scale)
end

local function shiftPositionBySize(position: UDim2, size: UDim2, sizeMultiplier: Vector2): UDim2
	return UDim2.new(
		position.X.Scale + size.X.Scale * sizeMultiplier.X,
		position.X.Offset + size.X.Offset * sizeMultiplier.X,
		position.Y.Scale + size.Y.Scale * sizeMultiplier.Y,
		position.Y.Offset + size.Y.Offset * sizeMultiplier.Y
	)
end

local function centerTweenAnchorPreservingPosition(object: GuiObject)
	local oldAnchor = object.AnchorPoint
	if oldAnchor == CENTER_ANCHOR_POINT then
		return
	end

	local anchorDelta = CENTER_ANCHOR_POINT - oldAnchor
	-- Shift the pivot by the same share of the authored size so the top-left corner stays fixed.
	object.Position = shiftPositionBySize(object.Position, object.Size, anchorDelta)
	object.AnchorPoint = CENTER_ANCHOR_POINT
end

local function restoreAuthoredGeometry(object: GuiObject, authoredObject: GuiObject)
	object.AnchorPoint = authoredObject.AnchorPoint
	object.Position = authoredObject.Position
	object.Size = authoredObject.Size
end

local function cancelWidgetTween(widget: AnimatedWidget)
	if widget.tween then
		widget.tween:Cancel()
		widget.tween = nil
	end
end

local function setWidgetImmediate(widget: AnimatedWidget, visible: boolean, hiddenScale: number)
	cancelWidgetTween(widget)
	widget.targetVisible = visible
	widget.object.Size = if visible then widget.shownSize else scaleUDim2(widget.shownSize, hiddenScale)
	widget.object.Visible = visible
end

local function tweenWidget(
	widget: AnimatedWidget,
	visible: boolean,
	hiddenScale: number,
	duration: number,
	revision: number
)
	cancelWidgetTween(widget)
	widget.targetVisible = visible
	local object = widget.object
	object.Visible = true
	if visible then
		object.Size = scaleUDim2(widget.shownSize, hiddenScale)
	end

	local tween = TweenService:Create(
		object,
		TweenInfo.new(duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Size = if visible then widget.shownSize else scaleUDim2(widget.shownSize, hiddenScale) }
	)
	widget.tween = tween
	tween.Completed:Once(function(playbackState)
		if widget.tween == tween then
			widget.tween = nil
		end
		if not visible and playbackState == Enum.PlaybackState.Completed and revision == visorPresentationRevision then
			object.Visible = false
		end
	end)
	tween:Play()
end

local function cancelLegacyTween(widget: LegacyWidget)
	if widget.tween then
		widget.tween:Cancel()
		widget.tween = nil
	end
end

local function setLegacyWidgetImmediate(widget: LegacyWidget, visible: boolean)
	cancelLegacyTween(widget)
	widget.targetVisible = visible
	widget.scale.Scale = if visible then 1 else VISOR_HUD.LEGACY_HIDDEN_SCALE
	widget.object.Visible = visible
end

local function tweenLegacyWidget(widget: LegacyWidget, visible: boolean, revision: number)
	cancelLegacyTween(widget)
	widget.targetVisible = visible
	widget.object.Visible = true
	if visible then
		widget.scale.Scale = VISOR_HUD.LEGACY_HIDDEN_SCALE
	end

	local tween = TweenService:Create(
		widget.scale,
		TweenInfo.new(VISOR_HUD.LEGACY_REVEAL_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Scale = if visible then 1 else VISOR_HUD.LEGACY_HIDDEN_SCALE }
	)
	widget.tween = tween
	tween.Completed:Once(function(playbackState)
		if widget.tween == tween then
			widget.tween = nil
		end
		if not visible and playbackState == Enum.PlaybackState.Completed and revision == legacyPresentationRevision then
			widget.object.Visible = false
		end
	end)
	tween:Play()
end

local function setLegacyPresentation(visible: boolean, animate: boolean, revision: number)
	for _, widget in legacyWidgets do
		if animate then
			tweenLegacyWidget(widget, visible, revision)
		else
			setLegacyWidgetImmediate(widget, visible)
		end
	end
end

local function cancelCrosshairReturnTween()
	if crosshairReturnTween then
		crosshairReturnTween:Cancel()
		crosshairReturnTween = nil
	end
end

local function getHudTopLeftInset(): Vector2
	local topLeftInset = GuiService:GetGuiInset()
	return topLeftInset
end

local function returnCrosshairToCenter(animate: boolean)
	crosshairFollowingMouse = false
	cancelCrosshairReturnTween()
	if not animate or crosshair.Position == crosshairAuthoredPosition then
		crosshair.Position = crosshairAuthoredPosition
		return
	end

	local tween = TweenService:Create(
		crosshair,
		TweenInfo.new(VISOR_HUD.CROSSHAIR_RETURN_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = crosshairAuthoredPosition }
	)
	crosshairReturnTween = tween
	tween.Completed:Once(function()
		if crosshairReturnTween == tween then
			crosshairReturnTween = nil
		end
	end)
	tween:Play()
end

local function updateInteractionTargetDock(screenPosition: Vector2)
	local label = interactionTargetLabel
	local camera = Workspace.CurrentCamera
	if label == nil or camera == nil then
		return
	end

	local viewportSize = camera.ViewportSize
	local edgePadding = TARGET_INDICATOR.VIEWPORT_EDGE_PADDING_PIXELS
	local halfWidth = TARGET_INDICATOR.WIDTH_PIXELS / 2
	local anchorX = 0.5
	if screenPosition.X - halfWidth < edgePadding then
		anchorX = 0
	elseif screenPosition.X + halfWidth > viewportSize.X - edgePadding then
		anchorX = 1
	end

	local crosshairHalfHeight = crosshair.AbsoluteSize.Y / 2
	local belowBottom = screenPosition.Y
		+ crosshairHalfHeight
		+ TARGET_INDICATOR.OFFSET_Y_PIXELS
		+ TARGET_INDICATOR.HEIGHT_PIXELS
	local aboveTop = screenPosition.Y
		- crosshairHalfHeight
		- TARGET_INDICATOR.OFFSET_Y_PIXELS
		- TARGET_INDICATOR.HEIGHT_PIXELS
	local showAbove = aboveTop >= edgePadding
	if not showAbove and belowBottom > viewportSize.Y - edgePadding then
		showAbove = screenPosition.Y >= viewportSize.Y / 2
	end
	if interactionTargetAnchorX == anchorX and interactionTargetAbove == showAbove then
		return
	end

	interactionTargetAnchorX = anchorX
	interactionTargetAbove = showAbove
	label.AnchorPoint = Vector2.new(anchorX, if showAbove then 1 else 0)
	label.Position = if showAbove
		then UDim2.new(0.5, 0, 0, -TARGET_INDICATOR.OFFSET_Y_PIXELS)
		else UDim2.new(0.5, 0, 1, TARGET_INDICATOR.OFFSET_Y_PIXELS)
end

local function updateCustomCursor(_deltaTime: number)
	local shouldFollow = customCursorActive and CameraModeController.IsGameplayCursorReleased()
	if not shouldFollow then
		if crosshairFollowingMouse then
			returnCrosshairToCenter(localPlayer:GetAttribute("ReducedHudMotion") ~= true)
		end
		if interactionTargetText ~= nil then
			updateInteractionTargetDock(crosshair.AbsolutePosition + crosshair.AbsoluteSize / 2)
		end
		return
	end

	if not crosshairFollowingMouse then
		cancelCrosshairReturnTween()
		crosshairFollowingMouse = true
	end

	if rangefinder.AbsoluteSize.X <= 0 or rangefinder.AbsoluteSize.Y <= 0 then
		return
	end

	local mousePosition = UserInputService:GetMouseLocation() - getHudTopLeftInset()
	local rangefinderPosition = rangefinder.AbsolutePosition
	local rangefinderSize = rangefinder.AbsoluteSize
	local crosshairSize = crosshair.AbsoluteSize
	local crosshairAnchor = crosshair.AnchorPoint
	local relativePosition = mousePosition - rangefinderPosition

	-- Mouse movement removes visible lag; the render binding keeps alignment through layout and camera changes.
	-- This conversion is constant-time and creates no tables or instances.
	crosshair.Position = UDim2.fromScale(
		(relativePosition.X + crosshairSize.X * (crosshairAnchor.X - 0.5)) / rangefinderSize.X,
		(relativePosition.Y + crosshairSize.Y * (crosshairAnchor.Y - 0.5)) / rangefinderSize.Y
	)
	if interactionTargetText ~= nil then
		updateInteractionTargetDock(mousePosition)
	end
end

local function setPermanentReticle(active: boolean, animate: boolean)
	visorHudGui.Enabled = active
	setWidgetImmediate(reticleWidget, active, 0)
	rangefinder.Visible = active
	customCursorActive = active
	CameraModeController.SetCustomCursorVisible(active)
	if not active then
		returnCrosshairToCenter(false)
	elseif not CameraModeController.IsGameplayCursorReleased() and crosshair.Position ~= crosshairAuthoredPosition then
		returnCrosshairToCenter(animate)
	end
end

local function tweenMiningReticleStroke(color: Color3, transparency: number, animate: boolean)
	local stroke = miningReticleStroke
	if stroke == nil then
		return
	end
	if miningReticleStrokeTween then
		miningReticleStrokeTween:Cancel()
		miningReticleStrokeTween = nil
	end
	if not animate then
		stroke.Color = color
		stroke.Transparency = transparency
		return
	end
	local tween = TweenService:Create(
		stroke,
		TweenInfo.new(MINING_PRESENTATION.RETICLE_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Color = color,
			Transparency = transparency,
		}
	)
	miningReticleStrokeTween = tween
	tween:Play()
end

local function applyReticleTargetState(animate: boolean)
	if combatTargetActive then
		if combatTargetReady then
			tweenMiningReticleStroke(
				MELEE_FEEDBACK.RETICLE_READY_COLOR,
				MELEE_FEEDBACK.RETICLE_READY_TRANSPARENCY,
				animate
			)
		elseif combatTargetCandidate then
			tweenMiningReticleStroke(
				MELEE_FEEDBACK.RETICLE_BLOCKED_COLOR,
				MELEE_FEEDBACK.RETICLE_BLOCKED_TRANSPARENCY,
				animate
			)
		else
			tweenMiningReticleStroke(
				MELEE_FEEDBACK.RETICLE_READY_COLOR,
				MINING_PRESENTATION.RETICLE_HIDDEN_TRANSPARENCY,
				animate
			)
		end
		return
	end
	tweenMiningReticleStroke(
		MINING_PRESENTATION.TARGET_COLOR,
		if miningTargetReady
			then MINING_PRESENTATION.RETICLE_READY_TRANSPARENCY
			else MINING_PRESENTATION.RETICLE_HIDDEN_TRANSPARENCY,
		animate
	)
end

local function pulseMiningReticle(color: Color3, scaleValue: number)
	miningFeedbackRevision += 1
	miningFeedbackActive = true
	local revision = miningFeedbackRevision
	local reducedMotion = localPlayer:GetAttribute("ReducedHudMotion") == true
	tweenMiningReticleStroke(color, MINING_PRESENTATION.RETICLE_FEEDBACK_TRANSPARENCY, not reducedMotion)

	local scale = miningReticleScale
	if scale then
		if miningReticleScaleTween then
			miningReticleScaleTween:Cancel()
			miningReticleScaleTween = nil
		end
		scale.Scale = if reducedMotion then 1 else scaleValue
		if not reducedMotion then
			local tween = TweenService:Create(
				scale,
				TweenInfo.new(
					MINING_PRESENTATION.RETICLE_PULSE_SECONDS,
					Enum.EasingStyle.Quint,
					Enum.EasingDirection.Out
				),
				{ Scale = 1 }
			)
			miningReticleScaleTween = tween
			tween:Play()
		end
	end

	task.delay(MINING_PRESENTATION.RETICLE_PULSE_SECONDS, function()
		if revision == miningFeedbackRevision then
			miningFeedbackActive = false
			applyReticleTargetState(not reducedMotion)
		end
	end)
end

local function applyInteractionTargetIndicator()
	local label = interactionTargetLabel
	if label == nil then
		return
	end

	local text = interactionTargetText
	label.Text = text or ""
	label.Visible = text ~= nil and text ~= ""
	if label.Visible then
		label.TextColor3 = interactionTargetColor
		updateInteractionTargetDock(crosshair.AbsolutePosition + crosshair.AbsoluteSize / 2)
	end
end

local function setupInteractionTargetIndicator()
	local existing = crosshair:FindFirstChild("InteractionTargetIndicator")
	if existing then
		existing:Destroy()
	end

	local label = Instance.new("TextLabel")
	label.Name = "InteractionTargetIndicator"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 0, -TARGET_INDICATOR.OFFSET_Y_PIXELS)
	label.Size = UDim2.fromOffset(TARGET_INDICATOR.WIDTH_PIXELS, TARGET_INDICATOR.HEIGHT_PIXELS)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.Font = Enum.Font.GothamBold
	label.Text = ""
	label.TextColor3 = interactionTargetColor
	label.TextScaled = false
	label.TextSize = TARGET_INDICATOR.TEXT_SIZE
	label.TextStrokeColor3 = TARGET_INDICATOR.TEXT_STROKE_COLOR
	label.TextStrokeTransparency = TARGET_INDICATOR.TEXT_STROKE_TRANSPARENCY
	label.TextWrapped = false
	label.Active = false
	label.Selectable = false
	label.Visible = false
	label.ZIndex = crosshair.ZIndex + 2
	label.Parent = crosshair
	interactionTargetLabel = label
	applyInteractionTargetIndicator()
end

local function setupMiningReticle()
	crosshair.ClipsDescendants = false

	local existingScale = crosshair:FindFirstChild("MiningImpactScale")
	local scale: UIScale
	if existingScale and existingScale:IsA("UIScale") then
		scale = existingScale
	else
		if existingScale then
			existingScale:Destroy()
		end
		scale = Instance.new("UIScale")
		scale.Name = "MiningImpactScale"
		scale.Parent = crosshair
	end
	scale.Scale = 1
	miningReticleScale = scale

	local existingRing = crosshair:FindFirstChild("MiningReadyRing")
	if existingRing then
		existingRing:Destroy()
	end
	local ring = Instance.new("Frame")
	ring.Name = "MiningReadyRing"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size =
		UDim2.fromScale(MINING_PRESENTATION.RETICLE_RING_SIZE_SCALE, MINING_PRESENTATION.RETICLE_RING_SIZE_SCALE)
	ring.BackgroundTransparency = 1
	ring.Active = false
	ring.Selectable = false
	ring.ZIndex = crosshair.ZIndex + 1
	ring.Parent = crosshair
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = ring

	local stroke = Instance.new("UIStroke")
	stroke.Name = "MiningReadyStroke"
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = MINING_PRESENTATION.TARGET_COLOR
	stroke.Thickness = MINING_PRESENTATION.RETICLE_RING_THICKNESS
	stroke.Transparency = MINING_PRESENTATION.RETICLE_HIDDEN_TRANSPARENCY
	stroke.Parent = ring
	miningReticleStroke = stroke
	setupInteractionTargetIndicator()
	applyReticleTargetState(false)
end

local function setReticleRangePresentation(visible: boolean, animate: boolean)
	if reticleRangeVisible == visible then
		return
	end
	reticleRangeVisible = visible
	if reticleRangeTween then
		reticleRangeTween:Cancel()
		reticleRangeTween = nil
	end

	if not animate then
		reticleRange.Visible = visible
		reticleRange.TextTransparency = if visible then reticleRangeShownTransparency else 1
		return
	end

	reticleRange.Visible = true
	if visible then
		reticleRange.TextTransparency = 1
	end
	local tween = TweenService:Create(
		reticleRange,
		TweenInfo.new(VISOR_HUD.RETICLE_RANGE_TWEEN_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ TextTransparency = if visible then reticleRangeShownTransparency else 1 }
	)
	reticleRangeTween = tween
	tween.Completed:Once(function(playbackState)
		if reticleRangeTween == tween then
			reticleRangeTween = nil
		end
		if not visible and playbackState == Enum.PlaybackState.Completed and reticleRangeVisible == false then
			reticleRange.Visible = false
		end
	end)
	tween:Play()
end

local function setHotbarPresentation(visorVisible: boolean, animate: boolean)
	local targetY = if visorVisible then VISOR_HUD.HOTBAR_VISOR_Y_SCALE else VISOR_HUD.HOTBAR_INSIDE_Y_SCALE
	if hotbarTargetY == targetY then
		return
	end
	hotbarTargetY = targetY
	if hotbarTween then
		hotbarTween:Cancel()
		hotbarTween = nil
	end

	local targetPosition = UDim2.new(hotbar.Position.X.Scale, hotbar.Position.X.Offset, targetY, 0)
	if not animate then
		hotbar.Position = targetPosition
		return
	end

	local tween = TweenService:Create(
		hotbar,
		TweenInfo.new(VISOR_HUD.HOTBAR_TWEEN_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = targetPosition }
	)
	hotbarTween = tween
	tween.Completed:Once(function()
		if hotbarTween == tween then
			hotbarTween = nil
		end
	end)
	tween:Play()
end

local function showVisorPresentation(animate: boolean, revision: number)
	for _, widget in visorSections do
		setWidgetImmediate(widget, false, 0)
	end
	fxGui.Enabled = true

	if not animate then
		for _, widget in visorSections do
			setWidgetImmediate(widget, true, 0)
		end
		return
	end

	task.spawn(function()
		local fxEnabled = true
		for _, duration in VISOR_HUD.FLICKER_PATTERN_SECONDS do
			task.wait(duration)
			if revision ~= visorPresentationRevision then
				return
			end
			fxEnabled = not fxEnabled
			fxGui.Enabled = fxEnabled
		end
		if revision ~= visorPresentationRevision then
			return
		end

		fxGui.Enabled = true
		for index, widget in visorSections do
			if revision ~= visorPresentationRevision then
				return
			end
			tweenWidget(widget, true, 0, VISOR_HUD.SECTION_REVEAL_SECONDS, revision)
			if index < #visorSections then
				task.wait(VISOR_HUD.SECTION_STAGGER_SECONDS)
			end
		end
	end)
end

local function hideVisorPresentation(animate: boolean, revision: number)
	fxGui.Enabled = false
	if not animate then
		for _, widget in visorSections do
			setWidgetImmediate(widget, false, 0)
		end
		return
	end

	for _, widget in visorSections do
		tweenWidget(widget, false, 0, VISOR_HUD.SECTION_HIDE_SECONDS, revision)
	end
end

local function cancelCrosshairOnlyPresentationTweens()
	visorPresentationRevision += 1
	legacyPresentationRevision += 1
	for _, widget in visorSections do
		if widget.tween then
			widget.tween:Cancel()
			widget.tween = nil
		end
	end
	if reticleWidget.tween then
		reticleWidget.tween:Cancel()
		reticleWidget.tween = nil
	end
	for _, widget in legacyWidgets do
		if widget.tween then
			widget.tween:Cancel()
			widget.tween = nil
		end
	end
	if hotbarTween then
		hotbarTween:Cancel()
		hotbarTween = nil
	end
	if reticleRangeTween then
		reticleRangeTween:Cancel()
		reticleRangeTween = nil
	end
end

local function applyCrosshairOnlyPresentation()
	visorHudGui.Enabled = true
	fxGui.Enabled = false
	local visibility = crosshairOnlyVisibility
	if visibility then
		for object in visibility do
			if object.Parent then
				object.Visible = object == crosshair
					or crosshair:IsDescendantOf(object)
					or (object:IsDescendantOf(crosshair) and visibility[object] == true)
			end
		end
	end
	applyInteractionTargetIndicator()
	crosshair.Visible = true
	customCursorActive = true
	CameraModeController.SetCustomCursorVisible(true)
	updateCustomCursor(0)
end

local function isLocalFirstPersonActive(): boolean
	local character = localPlayer.Character
	return localPlayer.CameraMode == Enum.CameraMode.LockFirstPerson
		and localPlayer:GetAttribute("IsAlive") == true
		and character ~= nil
		and character.Parent ~= nil
end

local function updatePresentation(animate: boolean)
	animate = animate and localPlayer:GetAttribute("ReducedHudMotion") ~= true
	if crosshairOnlyActive then
		applyCrosshairOnlyPresentation()
		return
	end
	local firstPersonActive = isLocalFirstPersonActive()
	local visorVisible = firstPersonActive and VisorController.IsLocalVisorClosed()
	local legacyVisible = firstPersonActive and not VisorController.IsLocalVisorClosed()
	setPermanentReticle(firstPersonActive, animate)
	setReticleRangePresentation(visorVisible, animate)
	setHotbarPresentation(visorVisible, animate)
	local visorChanged = visorPresentationVisible ~= visorVisible
	local legacyChanged = legacyPresentationVisible ~= legacyVisible
	if not visorChanged and not legacyChanged then
		return
	end

	if visorChanged then
		visorPresentationRevision += 1
		local revision = visorPresentationRevision
		visorPresentationVisible = visorVisible
		if visorVisible then
			showVisorPresentation(animate, revision)
		else
			hideVisorPresentation(animate, revision)
		end
	end
	if legacyChanged then
		legacyPresentationRevision += 1
		local revision = legacyPresentationRevision
		legacyPresentationVisible = legacyVisible
		setLegacyPresentation(legacyVisible, animate, revision)
	end
end

local function setFillRatio(fill: GuiObject, ratio: number)
	local clampedRatio = math.clamp(ratio, 0, 1)
	fill.Size = UDim2.new(VISOR_HUD.FILL_MAX_X_SCALE * clampedRatio, 0, fill.Size.Y.Scale, fill.Size.Y.Offset)
end

local function setStatusColor(object: GuiObject, color: Color3)
	object.BackgroundColor3 = color
	if object:IsA("ImageLabel") or object:IsA("ImageButton") then
		object.ImageColor3 = color
	end
end

local function getLinkState(): (number, number?)
	if generatorMarker:GetAttribute("IsActive") ~= true then
		return 0, nil
	end

	local explorationRadius = generatorMarker:GetAttribute("ExplorationRadius")
	if type(explorationRadius) ~= "number" or explorationRadius <= 0 or explorationRadius ~= explorationRadius then
		return 0, nil
	end
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return 0, nil
	end

	local configuredCenter = generatorMarker:GetAttribute("ExplorationCenter")
	local explorationCenter = if typeof(configuredCenter) == "Vector3"
		then configuredCenter
		else generatorMarker.Position
	return GeneratorLink.Calculate(
		root.Position,
		generatorMarker.Position,
		explorationCenter,
		explorationRadius,
		VISOR_HUD.SIGNAL_AT_FOG_BOUNDARY,
		VISOR_HUD.SIGNAL_ZERO_RADIUS_MULTIPLIER
	)
end

local function getSignalColor(signalRatio: number): Color3
	if signalRatio >= VISOR_HUD.SIGNAL_GREEN_THRESHOLD then
		return VISOR_HUD.SIGNAL_GREEN_COLOR
	elseif signalRatio >= VISOR_HUD.SIGNAL_ORANGE_THRESHOLD then
		return VISOR_HUD.SIGNAL_ORANGE_COLOR
	end
	return VISOR_HUD.SIGNAL_RED_COLOR
end

local function updateGeneratorLink()
	local signalRatio, distanceStuds = getLinkState()
	local signalColor = getSignalColor(signalRatio)
	setFillRatio(signalFill, signalRatio)
	setStatusColor(nominalDot, signalColor)
	generatorTelemetry.TextColor3 = signalColor

	if signalRatio <= 0 or distanceStuds == nil then
		generatorValue.Text = "N/A"
		signalValue.Text = "N/A"
		generatorTelemetry.Text = "GENERATOR LINK  •  N/A"
		reticleRange.Text = "RANGE // — — —"
		return
	end

	local distanceText = string.format("%.2f KM", distanceStuds / 1000)
	generatorValue.Text = distanceText
	signalValue.Text = `{math.max(1, math.floor(signalRatio * 100 + 0.5))}%`
	generatorTelemetry.Text = `GENERATOR LINK  •  {distanceText}`
	reticleRange.Text = `RANGE // {distanceText}`
end

local function updateReadouts()
	updateGeneratorLink()
end

local function createWidget(object: GuiObject): AnimatedWidget
	return {
		object = object,
		shownSize = object.Size,
		tween = nil,
		targetVisible = false,
	}
end

local function createLegacyWidget(object: GuiObject): LegacyWidget
	local existingScale = object:FindFirstChild("HelmetVisorTransitionScale")
	local scale: UIScale
	if existingScale then
		if not existingScale:IsA("UIScale") then
			error(
				`[HelmetVisorHUDController] Expected {existingScale:GetFullName()} to be a UIScale, got {existingScale.ClassName}`,
				2
			)
		end
		scale = existingScale
	else
		scale = Instance.new("UIScale")
		scale.Name = "HelmetVisorTransitionScale"
		scale.Parent = object
	end
	scale.Scale = 1
	return {
		object = object,
		scale = scale,
		tween = nil,
		targetVisible = true,
	}
end

local function applyResponsiveShownSize(object: GuiObject, shownSize: UDim2)
	local widget = visorWidgetsByObject[object]
	if not widget then
		object.Size = shownSize
		return
	end

	cancelWidgetTween(widget)
	widget.shownSize = shownSize
	object.Size = if widget.targetVisible then shownSize else scaleUDim2(shownSize, 0)
	object.Visible = widget.targetVisible
end

local function getShownSize(object: GuiObject): UDim2
	local widget = visorWidgetsByObject[object]
	return if widget then widget.shownSize else object.Size
end

local function updateResponsiveLayout()
	responsiveLayoutQueued = false

	local safeSize = hudMotion.AbsoluteSize
	local shellSize = shellMotion.AbsoluteSize
	local camera = Workspace.CurrentCamera
	if camera then
		local viewportSize = camera.ViewportSize
		if safeSize.X <= 0 or safeSize.Y <= 0 then
			safeSize = viewportSize
		end
		if shellSize.X <= 0 or shellSize.Y <= 0 then
			shellSize = viewportSize
		end
	end
	if safeSize.X <= 0 or safeSize.Y <= 0 or shellSize.X <= 0 or shellSize.Y <= 0 then
		return
	end

	local safeAspect = safeSize.X / safeSize.Y
	local leftShownSize = getShownSize(leftPanel)
	local rightShownSize = getShownSize(rightPanel)
	local sideWidth = math.max(
		leftShownSize.X.Scale + leftShownSize.X.Offset / safeSize.X,
		rightShownSize.X.Scale + rightShownSize.X.Offset / safeSize.X
	)
	local availableCenterWidth = math.max(0.05, 1 - 2 * (SIDE_MARGIN + sideWidth + CENTER_GAP))
	local reticleHeight = math.clamp(availableCenterWidth * safeAspect / RETICLE_ASPECT, 0.20, RETICLE_MAX_HEIGHT)
	local reticleWidth = reticleHeight * RETICLE_ASPECT / safeAspect

	applyResponsiveShownSize(reticlePanel, UDim2.fromScale(reticleWidth, reticleHeight))

	applyResponsiveShownSize(telemetryPanel, TELEMETRY_SIZE)

	shellMotion.GroupTransparency = 0
	shellMotion.Visible = true
	hudMotion.GroupTransparency = 0
	hudMotion.Visible = true
	runtimeTint.BackgroundTransparency = VISOR_HUD.VIEW_TINT_TRANSPARENCY
	shellImage.SliceScale = math.max(0.2, math.min(shellSize.X / SHELL_SOURCE_WIDTH, shellSize.Y / SHELL_SOURCE_HEIGHT))

	fxGui:SetAttribute("SafeAspect", safeAspect)
	fxGui:SetAttribute("ResponsiveLayoutReady", true)
end

local function queueResponsiveLayout()
	if responsiveLayoutQueued then
		return
	end
	responsiveLayoutQueued = true
	task.defer(updateResponsiveLayout)
end

local function bindViewportSize()
	if viewportSizeConnection then
		viewportSizeConnection:Disconnect()
		viewportSizeConnection = nil
	end
	local camera = Workspace.CurrentCamera
	if camera then
		viewportSizeConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(queueResponsiveLayout)
	end
	queueResponsiveLayout()
end

function HelmetVisorHUDController.Init()
	validateConfig()
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local generatedLegacyEffects = playerGui:FindFirstChild("HelmetVisorEffects")
	if generatedLegacyEffects then
		generatedLegacyEffects:Destroy()
	end

	fxGui = expectScreenGui(playerGui, "HelmetVisorFX")
	visorHudGui = expectScreenGui(playerGui, "HelmetVisorHUD")
	local importedController = fxGui:FindFirstChild("VisorController")
	if importedController and importedController:IsA("LocalScript") then
		-- Existing Studio copies may predate the repo-owned bridge. Stop that copy
		-- before normalizing any presentation state it may already have written.
		importedController.Enabled = false
		local transitionProgress = importedController:FindFirstChild("TransitionProgress")
		if transitionProgress then
			transitionProgress:Destroy()
		end
	end
	fxGui.ResetOnSpawn = false
	visorHudGui.ResetOnSpawn = false
	fxGui.Enabled = false
	visorHudGui.Enabled = false

	local shellMotionObject = expectDirectGuiObject(fxGui, "ShellMotion")
	if not shellMotionObject:IsA("CanvasGroup") then
		error(`[HelmetVisorHUDController] Expected {shellMotionObject:GetFullName()} to be a CanvasGroup`, 2)
	end
	shellMotion = shellMotionObject
	local shellCanvas = expectDirectGuiObject(shellMotion, "ShellCanvas")
	local shellImageObject = expectDirectGuiObject(shellCanvas, "Section / Mechanical Shell")
	if not shellImageObject:IsA("ImageLabel") then
		error(`[HelmetVisorHUDController] Expected {shellImageObject:GetFullName()} to be an ImageLabel`, 2)
	end
	shellImage = shellImageObject
	local tintObject = expectDirectGuiObject(fxGui, "RuntimeTint")
	if not tintObject:IsA("Frame") then
		error(`[HelmetVisorHUDController] Expected {tintObject:GetFullName()} to be a Frame`, 2)
	end
	runtimeTint = tintObject

	local hudMotionObject = expectDirectGuiObject(visorHudGui, "HudMotion")
	if not hudMotionObject:IsA("CanvasGroup") then
		error(`[HelmetVisorHUDController] Expected {hudMotionObject:GetFullName()} to be a CanvasGroup`, 2)
	end
	hudMotion = hudMotionObject
	local hudCanvas = expectDirectGuiObject(hudMotion, "HudCanvas")
	local authoredHudGui = expectScreenGui(StarterGui, "HelmetVisorHUD")
	local authoredHudMotion = expectDirectGuiObject(authoredHudGui, "HudMotion")
	local authoredHudCanvas = expectDirectGuiObject(authoredHudMotion, "HudCanvas")
	local sectionsByName: { [string]: GuiObject } = {}
	for _, name in VISOR_SECTION_NAMES do
		local object = expectDirectGuiObject(hudCanvas, name)
		local sidePosition = SIDE_SECTION_POSITIONS[name]
		if sidePosition then
			-- A legacy imported LocalScript could resize these before the repo controller
			-- initialized. Restore authored sizing before applying the requested centers.
			restoreAuthoredGeometry(object, expectDirectGuiObject(authoredHudCanvas, name))
			object.Position = sidePosition
		end
		centerTweenAnchorPreservingPosition(object)
		if name == "Section / Top Telemetry" then
			object.Position = TELEMETRY_POSITION
			object.Size = TELEMETRY_SIZE
		end
		local widget = createWidget(object)
		sectionsByName[name] = object
		visorWidgetsByObject[object] = widget
		table.insert(visorSections, widget)
	end
	leftPanel = expectDirectGuiObject(hudCanvas, "Section / Left Systems")
	leftPanel.Visible = false
	local sealStatus = expectDirectGuiObject(hudCanvas, "Section / Seal Status")
	sealStatus.Visible = false
	rightPanel = sectionsByName["Section / Right Link"]
	telemetryPanel = sectionsByName["Section / Top Telemetry"]
	reticlePanel = expectDirectGuiObject(hudCanvas, "Section / Center Reticle")
	reticleWidget = createWidget(reticlePanel)
	visorWidgetsByObject[reticlePanel] = reticleWidget

	local rangefinderObject = expectDirectGuiObject(reticlePanel, "Reticle / Rangefinder")
	if not rangefinderObject:IsA("Frame") then
		error(`[HelmetVisorHUDController] Expected {rangefinderObject:GetFullName()} to be a Frame`, 2)
	end
	rangefinder = rangefinderObject
	rangefinder.ClipsDescendants = false
	local crosshairObject = expectDirectGuiObject(rangefinder, "Crosshair")
	if not crosshairObject:IsA("Frame") then
		error(`[HelmetVisorHUDController] Expected {crosshairObject:GetFullName()} to be a Frame`, 2)
	end
	crosshair = crosshairObject
	crosshair.Active = false
	crosshair.Selectable = false
	crosshairAuthoredPosition = crosshair.Position
	reticleReady = true
	setupMiningReticle()

	generatorValue = expectTextObject(visorHudGui, "Link / Generator Value")
	signalValue = expectTextObject(visorHudGui, "Link / Signal Value")
	signalFill = expectGuiObject(visorHudGui, "Link / Signal Fill")
	nominalDot = expectGuiObject(visorHudGui, "Link / Nominal Dot")
	generatorTelemetry = expectTextObject(visorHudGui, "Telemetry / Generator")
	reticleRange = expectTextObject(visorHudGui, "Reticle / Range")
	reticleRangeShownTransparency = reticleRange.TextTransparency

	local gameHUD = expectScreenGui(playerGui, "GameHUD")
	local hotbarObject = expectDirectGuiObject(gameHUD, "Hotbar")
	if not hotbarObject:IsA("Frame") then
		error(`[HelmetVisorHUDController] Expected {hotbarObject:GetFullName()} to be a Frame`, 2)
	end
	hotbar = hotbarObject
	hotbar:SetAttribute(HOTBAR_POSITION_OWNER_ATTRIBUTE, true)
	local moonHUD = expectScreenGui(playerGui, "MoonHUD")
	local moonRoot = moonHUD:WaitForChild("Root")
	expectDirectGuiObject(moonRoot, "VitalStack").Visible = false
	table.insert(legacyWidgets, createLegacyWidget(expectDirectGuiObject(gameHUD, "DayPanel")))
	table.insert(legacyWidgets, createLegacyWidget(expectDirectGuiObject(gameHUD, "GeneratorPanel")))

	local gameMap = Workspace:WaitForChild("GameMap")
	local marker = gameMap:WaitForChild("GeneratorMarker")
	if not marker:IsA("BasePart") then
		error("[HelmetVisorHUDController] Workspace.GameMap.GeneratorMarker must be a BasePart", 2)
	end
	generatorMarker = marker

	VisorController.OnLocalPresentationChanged(function(_closed: boolean, animate: boolean)
		updatePresentation(animate)
	end)
	localPlayer:GetPropertyChangedSignal("CameraMode"):Connect(function()
		updatePresentation(true)
	end)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(function()
		updatePresentation(true)
	end)
	localPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(function()
		visorPresentationVisible = nil
		legacyPresentationVisible = nil
		hotbarTargetY = nil
		reticleRangeVisible = nil
		miningFeedbackRevision += 1
		miningFeedbackActive = false
		if miningReticleScale then
			miningReticleScale.Scale = 1
		end
		applyReticleTargetState(false)
		updatePresentation(false)
	end)
	localPlayer.CharacterAdded:Connect(function()
		task.defer(updatePresentation, false)
	end)
	localPlayer.CharacterRemoving:Connect(function()
		task.defer(updatePresentation, false)
	end)

	shellMotion:GetPropertyChangedSignal("AbsoluteSize"):Connect(queueResponsiveLayout)
	hudMotion:GetPropertyChangedSignal("AbsoluteSize"):Connect(queueResponsiveLayout)
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindViewportSize)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			and CameraModeController.IsGameplayCursorReleased()
		then
			updateCustomCursor(0)
		end
	end)
	RunService:UnbindFromRenderStep(CROSSHAIR_RENDER_STEP_NAME)
	RunService:BindToRenderStep(CROSSHAIR_RENDER_STEP_NAME, Enum.RenderPriority.Camera.Value + 3, updateCustomCursor)
	bindViewportSize()
	updateResponsiveLayout()
	updateReadouts()
	updatePresentation(false)
end

function HelmetVisorHUDController.Start()
	while true do
		task.wait(VISOR_HUD.UPDATE_INTERVAL_SECONDS)
		updateReadouts()
	end
end

function HelmetVisorHUDController.SetInteractionTarget(text: string?, color: Color3?)
	local nextText = if text ~= nil and text ~= "" then text else nil
	local nextColor = color or TARGET_INDICATOR.FALLBACK_COLOR
	if interactionTargetText == nextText and interactionTargetColor == nextColor then
		return
	end
	interactionTargetText = nextText
	interactionTargetColor = nextColor
	applyInteractionTargetIndicator()
end

function HelmetVisorHUDController.SetMiningTargetReady(ready: boolean)
	if miningTargetReady == ready then
		return
	end
	miningTargetReady = ready
	if not miningFeedbackActive then
		miningFeedbackRevision += 1
		applyReticleTargetState(localPlayer:GetAttribute("ReducedHudMotion") ~= true)
	end
end

function HelmetVisorHUDController.SetCombatTargetState(active: boolean, candidate: boolean, ready: boolean)
	if combatTargetActive == active and combatTargetCandidate == candidate and combatTargetReady == ready then
		return
	end
	combatTargetActive = active
	combatTargetCandidate = active and candidate
	combatTargetReady = active and ready
	if not miningFeedbackActive then
		miningFeedbackRevision += 1
		applyReticleTargetState(localPlayer:GetAttribute("ReducedHudMotion") ~= true)
	end
end

function HelmetVisorHUDController.SetCrosshairOnly(active: boolean)
	if crosshairOnlyActive == active then
		return
	end

	cancelCrosshairOnlyPresentationTweens()
	crosshairOnlyActive = active
	if active then
		local visibility: { [GuiObject]: boolean } = {}
		for _, descendant in visorHudGui:GetDescendants() do
			if descendant:IsA("GuiObject") then
				visibility[descendant] = descendant.Visible
			end
		end
		crosshairOnlyVisibility = visibility
		applyCrosshairOnlyPresentation()
		return
	end

	local visibility = crosshairOnlyVisibility
	crosshairOnlyVisibility = nil
	if visibility then
		for object, visible in visibility do
			if object.Parent then
				object.Visible = visible
			end
		end
	end
	applyInteractionTargetIndicator()
	visorPresentationVisible = nil
	legacyPresentationVisible = nil
	reticleRangeVisible = nil
	hotbarTargetY = nil
	updatePresentation(false)
end

function HelmetVisorHUDController.PulseMiningPredicted()
	pulseMiningReticle(MINING_PRESENTATION.TARGET_COLOR, MINING_PRESENTATION.RETICLE_IMPACT_SCALE)
end

function HelmetVisorHUDController.PulseMiningConfirmed(strong: boolean)
	pulseMiningReticle(
		MINING_PRESENTATION.RETICLE_CONFIRM_COLOR,
		if strong then MINING_PRESENTATION.RETICLE_BREAK_SCALE else MINING_PRESENTATION.RETICLE_IMPACT_SCALE
	)
end

function HelmetVisorHUDController.PulseMiningRejected()
	pulseMiningReticle(MINING_PRESENTATION.RETICLE_REJECT_COLOR, MINING_PRESENTATION.RETICLE_IMPACT_SCALE)
end

function HelmetVisorHUDController.PulseCombatConfirmed(killed: boolean)
	pulseMiningReticle(
		if killed then MELEE_FEEDBACK.RETICLE_KILL_COLOR else MELEE_FEEDBACK.RETICLE_HIT_COLOR,
		if killed then MELEE_FEEDBACK.RETICLE_KILL_SCALE else MELEE_FEEDBACK.RETICLE_HIT_SCALE
	)
end

function HelmetVisorHUDController.PulseCombatRejected()
	pulseMiningReticle(MELEE_FEEDBACK.RETICLE_BLOCKED_COLOR, MELEE_FEEDBACK.RETICLE_HIT_SCALE)
end

function HelmetVisorHUDController.GetCrosshairAbsoluteCenter(): Vector2?
	if not reticleReady or not visorHudGui.Enabled or not rangefinder.Visible or not crosshair.Visible then
		return nil
	end
	return crosshair.AbsolutePosition + crosshair.AbsoluteSize / 2
end

function HelmetVisorHUDController.GetAimScreenPosition(): Vector2?
	if not reticleReady or not customCursorActive or not visorHudGui.Enabled or not rangefinder.Visible then
		return nil
	end
	-- ScreenPointToRay expects coordinates inside the inset-adjusted gameplay viewport.
	if CameraModeController.IsGameplayCursorReleased() then
		return UserInputService:GetMouseLocation() - getHudTopLeftInset()
	end
	local screenPosition = crosshair.AbsolutePosition + crosshair.AbsoluteSize / 2
	return screenPosition
end

return HelmetVisorHUDController
