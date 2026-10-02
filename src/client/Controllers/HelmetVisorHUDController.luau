--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Moon = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GeneratorLink = require(ReplicatedStorage.Shared.Modules.GeneratorLink)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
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

type ResponsiveGeometry = {
	position: UDim2,
	size: UDim2,
}

type ResponsiveDefaults = {
	leftSystems: ResponsiveGeometry,
	rightLink: ResponsiveGeometry,
	topTelemetry: ResponsiveGeometry,
	sealStatus: ResponsiveGeometry,
	reticleRange: ResponsiveGeometry,
}

local HelmetVisorHUDController = {
	Priority = 71,
	_interactionTargetSuppressed = false,
}

local VISOR_HUD = GameConfig.VISOR.HUD
local TARGET_INDICATOR = VISOR_HUD.TARGET_INDICATOR
local RESPONSIVE_LAYOUT = VISOR_HUD.RESPONSIVE_LAYOUT
local STANDARD_LAYOUT = RESPONSIVE_LAYOUT.STANDARD
local COMPACT_LANDSCAPE_LAYOUT = RESPONSIVE_LAYOUT.COMPACT_LANDSCAPE
local MINING_PRESENTATION = GameConfig.MINING.PRESENTATION
local MELEE_FEEDBACK = GameConfig.MELEE.FEEDBACK
local localPlayer = Players.LocalPlayer

local fxGui: ScreenGui
local visorHudGui: ScreenGui
local generatorMarker: BasePart
local shellMotion: CanvasGroup
local shellImage: ImageLabel
local runtimeTint: Frame
local hudMotion: GuiObject
local leftPanel: GuiObject
local rightPanel: GuiObject
local reticlePanel: GuiObject
local telemetryPanel: GuiObject
local sealPanel: GuiObject
local reticleWidget: AnimatedWidget
local rangefinder: Frame
local crosshair: Frame
local crosshairOverlay: ScreenGui? = nil
local crosshairOverlayRoot: Frame? = nil
local crosshairProxy: Frame? = nil
local crosshairProxyStroke: UIStroke? = nil
local crosshairProxyTargetLabel: TextLabel? = nil
local hotbar: Frame

local visorSections: { AnimatedWidget } = {}
local visorWidgetsByObject: { [GuiObject]: AnimatedWidget } = {}
local legacyWidgets: { LegacyWidget } = {}

local generatorValue: TextObject
local signalValue: TextObject
local signalFill: GuiObject
local nominalDot: GuiObject
local generatorTelemetry: TextObject
local environmentTelemetry: TextObject
local reticleRange: TextObject

local visorPresentationRevision = 0
local legacyPresentationRevision = 0
local visorPresentationVisible: boolean? = nil
local legacyPresentationVisible: boolean? = nil
local responsiveLayoutQueued = false
local viewportSizeConnection: RBXScriptConnection? = nil
local responsiveDefaults: ResponsiveDefaults? = nil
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
local moonReticle: ImageLabel? = nil
local moonProxyReticle: ImageLabel? = nil
local miningReticleStroke: UIStroke? = nil
local miningReticleScale: UIScale? = nil
local miningReticleStrokeTween: Tween? = nil
local miningReticleScaleTween: Tween? = nil
local interactionTargetLabel: TextLabel? = nil
local interactionTargetText: string? = nil
local interactionTargetColor = TARGET_INDICATOR.FALLBACK_COLOR
local interactionTargetAnchorX = 0.5
local interactionTargetAbove = true
local interactionTargetDesktopScale = 1
local crosshairOnlyActive = false
local crosshairOnlyVisibility: { [GuiObject]: boolean }? = nil

local SHELL_SOURCE_WIDTH = 1024
local SHELL_SOURCE_HEIGHT = 576
local RETICLE_ASPECT = 720 / 480
local CROSSHAIR_OVERLAY = GameConfig.HUD.CROSSHAIR_OVERLAY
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
	["Section / Right Link"] = STANDARD_LAYOUT.RIGHT_LINK_POSITION,
}

local TELEMETRY_POSITION = STANDARD_LAYOUT.TOP_TELEMETRY_POSITION
local TELEMETRY_SIZE = STANDARD_LAYOUT.TOP_TELEMETRY_SIZE

local function hasPositiveSize(size: UDim2): boolean
	return (size.X.Scale > 0 or size.X.Offset > 0) and (size.Y.Scale > 0 or size.Y.Offset > 0)
end

local function validateConfig()
	if
		type(VISOR_HUD.PRESENTATION_ENABLED) ~= "boolean"
		or type(VISOR_HUD.GENERATOR_DISTANCE_PREFIX) ~= "string"
		or VISOR_HUD.GENERATOR_DISTANCE_PREFIX == ""
		or type(VISOR_HUD.GENERATOR_DISTANCE_OFFLINE_TEXT) ~= "string"
		or VISOR_HUD.GENERATOR_DISTANCE_OFFLINE_TEXT == ""
		or VISOR_HUD.UPDATE_INTERVAL_SECONDS <= 0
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
		or RESPONSIVE_LAYOUT.COMPACT_LANDSCAPE_MAX_WIDTH_PIXELS <= 0
		or RESPONSIVE_LAYOUT.COMPACT_LANDSCAPE_MAX_HEIGHT_PIXELS <= 0
		or RESPONSIVE_LAYOUT.COMPACT_LANDSCAPE_MIN_ASPECT_RATIO <= 1
		or not hasPositiveSize(STANDARD_LAYOUT.TOP_TELEMETRY_SIZE)
		or not hasPositiveSize(COMPACT_LANDSCAPE_LAYOUT.LEFT_SYSTEMS_SIZE)
		or not hasPositiveSize(COMPACT_LANDSCAPE_LAYOUT.RIGHT_LINK_SIZE)
		or not hasPositiveSize(COMPACT_LANDSCAPE_LAYOUT.TOP_TELEMETRY_SIZE)
		or not hasPositiveSize(COMPACT_LANDSCAPE_LAYOUT.SEAL_STATUS_SIZE)
		or not hasPositiveSize(COMPACT_LANDSCAPE_LAYOUT.RETICLE_RANGE_SIZE)
		or type(COMPACT_LANDSCAPE_LAYOUT.HIDE_DUPLICATE_TOP_LINK) ~= "boolean"
		or TARGET_INDICATOR.WIDTH_PIXELS <= 0
		or TARGET_INDICATOR.HEIGHT_PIXELS <= 0
		or TARGET_INDICATOR.OFFSET_Y_PIXELS < 0
		or TARGET_INDICATOR.VIEWPORT_EDGE_PADDING_PIXELS < 0
		or TARGET_INDICATOR.TEXT_SIZE <= 0
		or TARGET_INDICATOR.TEXT_STROKE_TRANSPARENCY < 0
		or TARGET_INDICATOR.TEXT_STROKE_TRANSPARENCY > 1
		or CROSSHAIR_OVERLAY.SCREEN_GUI_NAME == ""
		or CROSSHAIR_OVERLAY.DISPLAY_ORDER < 1
		or CROSSHAIR_OVERLAY.Z_INDEX < 1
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

local function configureCrosshairProxy(playerGui: PlayerGui)
	local existingOverlay = playerGui:FindFirstChild(CROSSHAIR_OVERLAY.SCREEN_GUI_NAME)
	if existingOverlay ~= nil then
		existingOverlay:Destroy()
	end

	local overlay = Instance.new("ScreenGui")
	overlay.Name = CROSSHAIR_OVERLAY.SCREEN_GUI_NAME
	overlay.ResetOnSpawn = false
	overlay.DisplayOrder = CROSSHAIR_OVERLAY.DISPLAY_ORDER
	overlay.IgnoreGuiInset = true
	overlay.ScreenInsets = Enum.ScreenInsets.None
	overlay.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	overlay.ClipToDeviceSafeArea = false
	overlay.ZIndexBehavior = Enum.ZIndexBehavior.Global
	overlay.Enabled = false
	overlay.Parent = playerGui
	crosshairOverlay = overlay

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.Active = false
	root.Selectable = false
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Position = UDim2.fromScale(0, 0)
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = CROSSHAIR_OVERLAY.Z_INDEX
	root.Parent = overlay
	crosshairOverlayRoot = root

	local proxyInstance = crosshair:Clone()
	for _, descendant in proxyInstance:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			descendant:Destroy()
		elseif descendant:IsA("GuiObject") then
			descendant.Active = false
			descendant.Selectable = false
			descendant.ZIndex = math.max(descendant.ZIndex, CROSSHAIR_OVERLAY.Z_INDEX)
		end
	end
	proxyInstance.Name = "CrosshairProxy"
	proxyInstance.Active = false
	proxyInstance.Selectable = false
	proxyInstance.ZIndex = CROSSHAIR_OVERLAY.Z_INDEX
	proxyInstance.Parent = root
	crosshairProxy = proxyInstance
	local glyph = proxyInstance:FindFirstChild("MoonReticle")
	if glyph and glyph:IsA("ImageLabel") then
		moonProxyReticle = glyph
	end

	local proxyScale = proxyInstance:FindFirstChild("MiningImpactScale")
	if proxyScale and proxyScale:IsA("UIScale") then
		-- Proxy geometry follows the source's absolute bounds, which already include this scale.
		proxyScale.Scale = 1
	end
	local proxyStroke = proxyInstance:FindFirstChild("MiningReadyStroke", true)
	if proxyStroke and proxyStroke:IsA("UIStroke") then
		crosshairProxyStroke = proxyStroke
	end
	local proxyTargetLabel = proxyInstance:FindFirstChild("InteractionTargetIndicator")
	if proxyTargetLabel and proxyTargetLabel:IsA("TextLabel") then
		crosshairProxyTargetLabel = proxyTargetLabel
	end
end

local function hideSourceCrosshairBehindProxy()
	local sourceHost = Instance.new("CanvasGroup")
	sourceHost.Name = "CrosshairSourceHost"
	sourceHost.Active = false
	sourceHost.Selectable = false
	sourceHost.BackgroundTransparency = 1
	sourceHost.BorderSizePixel = 0
	sourceHost.GroupTransparency = 1
	sourceHost.Position = UDim2.fromScale(0, 0)
	sourceHost.Size = UDim2.fromScale(1, 1)
	sourceHost.ZIndex = crosshair.ZIndex
	sourceHost.Parent = rangefinder
	crosshair.Parent = sourceHost
end

local function getCanonicalAimFullscreenPosition(): Vector2?
	local root = crosshairOverlayRoot
	if root == nil then
		return nil
	end
	if CameraModeController.IsGameplayCursorReleased() then
		return UserInputService:GetMouseLocation()
	end
	return root.AbsoluteSize / 2
end

local function fullscreenToViewportPosition(fullscreenPosition: Vector2): Vector2
	-- ScreenInsets.None and the camera's DeviceSafeInsets can have different
	-- origins on notched devices. Both rectangles are relative to CoreUISafeInsets.
	local fullscreenArea = GuiService:GetInsetArea(Enum.ScreenInsets.None)
	local viewportArea = GuiService:GetInsetArea(Enum.ScreenInsets.DeviceSafeInsets)
	return fullscreenPosition + fullscreenArea.Min - viewportArea.Min
end

local function getCanonicalAimViewportPosition(): Vector2?
	local fullscreenPosition = getCanonicalAimFullscreenPosition()
	return if fullscreenPosition then fullscreenToViewportPosition(fullscreenPosition) else nil
end

local function syncCrosshairProxy()
	local overlay = crosshairOverlay
	local root = crosshairOverlayRoot
	local proxy = crosshairProxy
	if overlay == nil or root == nil or proxy == nil then
		return
	end

	if crosshairOnlyActive then
		-- Crafting keeps a world-space SurfaceGui active. Reassert the source and its
		-- screen-space proxy every render so later HUD visibility updates cannot hide it.
		if not visorHudGui.Enabled then
			visorHudGui.Enabled = true
		end
		if not rangefinder.Visible then
			rangefinder.Visible = true
		end
		if not crosshair.Visible then
			crosshair.Visible = true
		end
		if overlay.DisplayOrder ~= CROSSHAIR_OVERLAY.DISPLAY_ORDER then
			overlay.DisplayOrder = CROSSHAIR_OVERLAY.DISPLAY_ORDER
		end
		if root.ZIndex ~= CROSSHAIR_OVERLAY.Z_INDEX then
			root.ZIndex = CROSSHAIR_OVERLAY.Z_INDEX
		end
		if proxy.ZIndex ~= CROSSHAIR_OVERLAY.Z_INDEX then
			proxy.ZIndex = CROSSHAIR_OVERLAY.Z_INDEX
		end
	end
	overlay.Enabled = crosshairOnlyActive or visorHudGui.Enabled
	proxy.Visible = crosshairOnlyActive or (crosshair.Visible and rangefinder.Visible)
	if not proxy.Visible then
		return
	end

	-- One fixed proxy keeps cross-ScreenGui alignment exact without allocating instances
	-- or scanning the UI tree in the render callback.
	local absoluteSize = crosshair.AbsoluteSize
	proxy.AnchorPoint = CENTER_ANCHOR_POINT
	local aimFullscreenPosition = getCanonicalAimFullscreenPosition()
	if aimFullscreenPosition == nil then
		return
	end
	proxy.Position = UDim2.fromOffset(aimFullscreenPosition.X, aimFullscreenPosition.Y)
	proxy.Size = UDim2.fromOffset(absoluteSize.X, absoluteSize.Y)
	proxy.Rotation = crosshair.Rotation

	local sourceStroke = miningReticleStroke
	local proxyStroke = crosshairProxyStroke
	if sourceStroke and proxyStroke then
		proxyStroke.Color = sourceStroke.Color
		proxyStroke.Enabled = sourceStroke.Enabled
		proxyStroke.Thickness = sourceStroke.Thickness
		proxyStroke.Transparency = sourceStroke.Transparency
	end

	local sourceLabel = interactionTargetLabel
	local proxyLabel = crosshairProxyTargetLabel
	if sourceLabel and proxyLabel then
		proxyLabel.AnchorPoint = sourceLabel.AnchorPoint
		proxyLabel.Position = sourceLabel.Position
		proxyLabel.Size = sourceLabel.Size
		proxyLabel.Text = sourceLabel.Text
		proxyLabel.TextColor3 = sourceLabel.TextColor3
		proxyLabel.TextSize = sourceLabel.TextSize
		proxyLabel.Visible = sourceLabel.Visible
	end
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
	local scale = interactionTargetDesktopScale
	local edgePadding = TARGET_INDICATOR.VIEWPORT_EDGE_PADDING_PIXELS * scale
	local halfWidth = TARGET_INDICATOR.WIDTH_PIXELS * scale / 2
	local anchorX = 0.5
	if screenPosition.X - halfWidth < edgePadding then
		anchorX = 0
	elseif screenPosition.X + halfWidth > viewportSize.X - edgePadding then
		anchorX = 1
	end

	local crosshairHalfHeight = crosshair.AbsoluteSize.Y / 2
	local belowBottom = screenPosition.Y
		+ crosshairHalfHeight
		+ TARGET_INDICATOR.OFFSET_Y_PIXELS * scale
		+ TARGET_INDICATOR.HEIGHT_PIXELS * scale
	local aboveTop = screenPosition.Y
		- crosshairHalfHeight
		- TARGET_INDICATOR.OFFSET_Y_PIXELS * scale
		- TARGET_INDICATOR.HEIGHT_PIXELS * scale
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
		then UDim2.new(0.5, 0, 0, -TARGET_INDICATOR.OFFSET_Y_PIXELS * scale)
		else UDim2.new(0.5, 0, 1, TARGET_INDICATOR.OFFSET_Y_PIXELS * scale)
end

local function applyInteractionTargetDesktopScale(scale: number)
	interactionTargetDesktopScale = scale
	local size = UDim2.fromOffset(TARGET_INDICATOR.WIDTH_PIXELS * scale, TARGET_INDICATOR.HEIGHT_PIXELS * scale)
	local textSize = math.floor(TARGET_INDICATOR.TEXT_SIZE * scale + 0.5)
	for _, label in { interactionTargetLabel, crosshairProxyTargetLabel } do
		if label ~= nil then
			label.AnchorPoint = Vector2.new(interactionTargetAnchorX, if interactionTargetAbove then 1 else 0)
			label.Position = if interactionTargetAbove
				then UDim2.new(0.5, 0, 0, -TARGET_INDICATOR.OFFSET_Y_PIXELS * scale)
				else UDim2.new(0.5, 0, 1, TARGET_INDICATOR.OFFSET_Y_PIXELS * scale)
			label.Size = size
			label.TextSize = textSize
		end
	end
	if interactionTargetText ~= nil then
		local aimFullscreenPosition = getCanonicalAimFullscreenPosition()
		if aimFullscreenPosition ~= nil then
			updateInteractionTargetDock(fullscreenToViewportPosition(aimFullscreenPosition))
		end
	end
end

local function updateCustomCursor(_deltaTime: number)
	local shouldFollow = customCursorActive and CameraModeController.IsGameplayCursorReleased()
	if not shouldFollow then
		if crosshairFollowingMouse then
			returnCrosshairToCenter(localPlayer:GetAttribute("ReducedHudMotion") ~= true)
		end
		if interactionTargetText ~= nil then
			local aimFullscreenPosition = getCanonicalAimFullscreenPosition()
			if aimFullscreenPosition then
				updateInteractionTargetDock(fullscreenToViewportPosition(aimFullscreenPosition))
			end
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

	local root = crosshairOverlayRoot
	local aimFullscreenPosition = getCanonicalAimFullscreenPosition()
	if root == nil or aimFullscreenPosition == nil then
		return
	end
	local desiredSourceAbsolutePosition = root.AbsolutePosition + aimFullscreenPosition
	local rangefinderPosition = rangefinder.AbsolutePosition
	local rangefinderSize = rangefinder.AbsoluteSize
	local crosshairSize = crosshair.AbsoluteSize
	local crosshairAnchor = crosshair.AnchorPoint
	local relativePosition = desiredSourceAbsolutePosition - rangefinderPosition

	-- Mouse movement removes visible lag; the render binding keeps alignment through layout and camera changes.
	-- This conversion is constant-time and creates no tables or instances.
	crosshair.Position = UDim2.fromScale(
		(relativePosition.X + crosshairSize.X * (crosshairAnchor.X - 0.5)) / rangefinderSize.X,
		(relativePosition.Y + crosshairSize.Y * (crosshairAnchor.Y - 0.5)) / rangefinderSize.Y
	)
	if interactionTargetText ~= nil then
		updateInteractionTargetDock(fullscreenToViewportPosition(aimFullscreenPosition))
	end
end

local function updateCrosshairPresentation(deltaTime: number)
	updateCustomCursor(deltaTime)
	syncCrosshairProxy()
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
	-- Apply the ScreenGui state in the same transition that owns reticle
	-- visibility. RenderStepped keeps geometry aligned afterward, but should not
	-- be the only path that turns the visual proxy on after initialization.
	syncCrosshairProxy()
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

local function setMoonReticle(asset: string)
	if moonReticle then
		moonReticle.Image = asset
	end
	if moonProxyReticle then
		moonProxyReticle.Image = asset
	end
end

local function applyReticleTargetState(animate: boolean)
	setMoonReticle(
		if combatTargetActive and combatTargetReady
			then Moon.ASSETS.ReticleTarget
			elseif combatTargetActive and combatTargetCandidate then Moon.ASSETS.ReticleBlocked
			elseif miningTargetReady then Moon.ASSETS.ReticleMiningReady
			elseif interactionTargetText ~= nil then Moon.ASSETS.ReticleTarget
			else Moon.ASSETS.ReticleIdle
	)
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

local function pulseMiningReticle(color: Color3, scaleValue: number, asset: string?)
	setMoonReticle(asset or Moon.ASSETS.ReticleMiningImpact)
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
	if not miningFeedbackActive then
		applyReticleTargetState(false)
	end
	label.Text = text or ""
	label.Visible = not HelmetVisorHUDController._interactionTargetSuppressed and text ~= nil and text ~= ""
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
	label.Position = UDim2.new(0.5, 0, 0, -TARGET_INDICATOR.OFFSET_Y_PIXELS * interactionTargetDesktopScale)
	label.Size = UDim2.fromOffset(
		TARGET_INDICATOR.WIDTH_PIXELS * interactionTargetDesktopScale,
		TARGET_INDICATOR.HEIGHT_PIXELS * interactionTargetDesktopScale
	)
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.FontFace = Moon.BODY_FONT
	label.Text = ""
	label.TextColor3 = interactionTargetColor
	label.TextScaled = false
	label.TextSize = math.floor(TARGET_INDICATOR.TEXT_SIZE * interactionTargetDesktopScale + 0.5)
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
	crosshair.BackgroundTransparency = 1
	if crosshair:IsA("ImageLabel") or crosshair:IsA("ImageButton") then
		crosshair.ImageTransparency = 1
	end
	for _, child in crosshair:GetChildren() do
		if child:IsA("GuiObject") then
			child.Visible = false
		elseif child:IsA("UIStroke") then
			child.Enabled = false
		end
	end
	local glyph = Instance.new("ImageLabel")
	glyph.Name = "MoonReticle"
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	glyph.Size = UDim2.fromOffset(Moon.RETICLE_SIZE, Moon.RETICLE_SIZE)
	glyph.BackgroundTransparency = 1
	glyph.Image = Moon.ASSETS.ReticleIdle
	glyph.ZIndex = crosshair.ZIndex + 1
	glyph.Parent = crosshair
	moonReticle = glyph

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
	stroke.Enabled = false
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
	rangefinder.Visible = true
	crosshair.Visible = true
	customCursorActive = true
	CameraModeController.SetCustomCursorVisible(true)
	updateCustomCursor(0)
	syncCrosshairProxy()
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
	local visorClosed = VisorController.IsLocalVisorClosed()
	local visorVisible = firstPersonActive and VISOR_HUD.PRESENTATION_ENABLED and visorClosed
	local legacyVisible = firstPersonActive and (not VISOR_HUD.PRESENTATION_ENABLED or not visorClosed)
	setPermanentReticle(firstPersonActive, animate)
	setReticleRangePresentation(visorVisible, animate)
	if VISOR_HUD.PRESENTATION_ENABLED then
		setHotbarPresentation(visorVisible, animate)
	end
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
		reticleRange.Text = VISOR_HUD.GENERATOR_DISTANCE_OFFLINE_TEXT
		return
	end

	local distanceText = string.format("%.2f KM", distanceStuds / 1000)
	generatorValue.Text = distanceText
	signalValue.Text = `{math.max(1, math.floor(signalRatio * 100 + 0.5))}%`
	generatorTelemetry.Text = `GENERATOR LINK  •  {distanceText}`
	reticleRange.Text = `{VISOR_HUD.GENERATOR_DISTANCE_PREFIX}{distanceText}`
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

local function captureResponsiveGeometry(object: GuiObject): ResponsiveGeometry
	return {
		position = object.Position,
		size = getShownSize(object),
	}
end

local function applyResponsiveGeometry(object: GuiObject, position: UDim2, size: UDim2)
	object.Position = position
	applyResponsiveShownSize(object, size)
end

local function isCompactLandscape(safeSize: Vector2): boolean
	return safeSize.X <= RESPONSIVE_LAYOUT.COMPACT_LANDSCAPE_MAX_WIDTH_PIXELS
		and safeSize.Y <= RESPONSIVE_LAYOUT.COMPACT_LANDSCAPE_MAX_HEIGHT_PIXELS
		and safeSize.X / safeSize.Y >= RESPONSIVE_LAYOUT.COMPACT_LANDSCAPE_MIN_ASPECT_RATIO
end

local function centerReticlePanelInViewport()
	reticlePanel.AnchorPoint = CENTER_ANCHOR_POINT
	local parent = reticlePanel.Parent
	if not parent or not parent:IsA("GuiObject") or parent.AbsoluteSize.X <= 0 or parent.AbsoluteSize.Y <= 0 then
		reticlePanel.Position = UDim2.fromScale(0.5, 0.5)
		return
	end

	local viewportCenter = visorHudGui.AbsolutePosition + visorHudGui.AbsoluteSize * 0.5
	local relativeCenter = viewportCenter - parent.AbsolutePosition
	reticlePanel.Position =
		UDim2.fromScale(relativeCenter.X / parent.AbsoluteSize.X, relativeCenter.Y / parent.AbsoluteSize.Y)
end

local function updateResponsiveLayout()
	responsiveLayoutQueued = false

	local safeSize = hudMotion.AbsoluteSize
	local shellSize = shellMotion.AbsoluteSize
	local contentViewportSize = safeSize
	local camera = Workspace.CurrentCamera
	if camera then
		local viewportSize = camera.ViewportSize
		contentViewportSize = viewportSize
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
	applyInteractionTargetDesktopScale(ResponsiveUIRules.GetDesktopContentScale(contentViewportSize))

	local compactLandscape = isCompactLandscape(safeSize)
	local showDuplicateTopLink = not compactLandscape or not COMPACT_LANDSCAPE_LAYOUT.HIDE_DUPLICATE_TOP_LINK
	generatorTelemetry.Visible = showDuplicateTopLink
	environmentTelemetry.Visible = showDuplicateTopLink
	local defaults = responsiveDefaults
	if defaults ~= nil then
		if compactLandscape then
			applyResponsiveGeometry(
				leftPanel,
				COMPACT_LANDSCAPE_LAYOUT.LEFT_SYSTEMS_POSITION,
				COMPACT_LANDSCAPE_LAYOUT.LEFT_SYSTEMS_SIZE
			)
			applyResponsiveGeometry(
				rightPanel,
				COMPACT_LANDSCAPE_LAYOUT.RIGHT_LINK_POSITION,
				COMPACT_LANDSCAPE_LAYOUT.RIGHT_LINK_SIZE
			)
			applyResponsiveGeometry(
				telemetryPanel,
				COMPACT_LANDSCAPE_LAYOUT.TOP_TELEMETRY_POSITION,
				COMPACT_LANDSCAPE_LAYOUT.TOP_TELEMETRY_SIZE
			)
			applyResponsiveGeometry(
				sealPanel,
				COMPACT_LANDSCAPE_LAYOUT.SEAL_STATUS_POSITION,
				COMPACT_LANDSCAPE_LAYOUT.SEAL_STATUS_SIZE
			)
			applyResponsiveGeometry(
				reticleRange,
				COMPACT_LANDSCAPE_LAYOUT.RETICLE_RANGE_POSITION,
				COMPACT_LANDSCAPE_LAYOUT.RETICLE_RANGE_SIZE
			)
		else
			applyResponsiveGeometry(leftPanel, defaults.leftSystems.position, defaults.leftSystems.size)
			applyResponsiveGeometry(rightPanel, defaults.rightLink.position, defaults.rightLink.size)
			applyResponsiveGeometry(telemetryPanel, defaults.topTelemetry.position, defaults.topTelemetry.size)
			applyResponsiveGeometry(sealPanel, defaults.sealStatus.position, defaults.sealStatus.size)
			applyResponsiveGeometry(reticleRange, defaults.reticleRange.position, defaults.reticleRange.size)
		end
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

	centerReticlePanelInViewport()
	applyResponsiveShownSize(reticlePanel, UDim2.fromScale(reticleWidth, reticleHeight))

	shellMotion.GroupTransparency = 0
	shellMotion.Visible = true
	if hudMotion:IsA("CanvasGroup") then
		hudMotion.GroupTransparency = 0
	end
	hudMotion.Visible = true
	runtimeTint.BackgroundTransparency = VISOR_HUD.VIEW_TINT_TRANSPARENCY
	shellImage.SliceScale = math.max(0.2, math.min(shellSize.X / SHELL_SOURCE_WIDTH, shellSize.Y / SHELL_SOURCE_HEIGHT))

	fxGui:SetAttribute("SafeAspect", safeAspect)
	fxGui:SetAttribute("CompactLandscape", compactLandscape)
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
	visorHudGui.ScreenInsets = Enum.ScreenInsets.None
	visorHudGui.IgnoreGuiInset = true
	visorHudGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	visorHudGui.ClipToDeviceSafeArea = false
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
	if not hudMotionObject:IsA("Frame") and not hudMotionObject:IsA("CanvasGroup") then
		error(`[HelmetVisorHUDController] Expected {hudMotionObject:GetFullName()} to be a Frame`, 2)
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
	restoreAuthoredGeometry(leftPanel, expectDirectGuiObject(authoredHudCanvas, "Section / Left Systems"))
	leftPanel.Visible = false
	sealPanel = expectDirectGuiObject(hudCanvas, "Section / Seal Status")
	restoreAuthoredGeometry(sealPanel, expectDirectGuiObject(authoredHudCanvas, "Section / Seal Status"))
	sealPanel.Visible = false
	rightPanel = sectionsByName["Section / Right Link"]
	telemetryPanel = sectionsByName["Section / Top Telemetry"]
	reticlePanel = expectDirectGuiObject(hudCanvas, "Section / Center Reticle")
	restoreAuthoredGeometry(reticlePanel, expectDirectGuiObject(authoredHudCanvas, "Section / Center Reticle"))
	reticlePanel.AnchorPoint = CENTER_ANCHOR_POINT
	reticlePanel.Position = UDim2.fromScale(0.5, 0.5)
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
	configureCrosshairProxy(playerGui)
	hideSourceCrosshairBehindProxy()
	syncCrosshairProxy()

	generatorValue = expectTextObject(visorHudGui, "Link / Generator Value")
	signalValue = expectTextObject(visorHudGui, "Link / Signal Value")
	signalFill = expectGuiObject(visorHudGui, "Link / Signal Fill")
	nominalDot = expectGuiObject(visorHudGui, "Link / Nominal Dot")
	generatorTelemetry = expectTextObject(visorHudGui, "Telemetry / Generator")
	environmentTelemetry = expectTextObject(visorHudGui, "Telemetry / Environment")
	reticleRange = expectTextObject(visorHudGui, "Reticle / Range")
	restoreAuthoredGeometry(reticleRange, expectTextObject(authoredHudGui, "Reticle / Range"))
	reticleRangeShownTransparency = reticleRange.TextTransparency
	responsiveDefaults = {
		leftSystems = captureResponsiveGeometry(leftPanel),
		rightLink = captureResponsiveGeometry(rightPanel),
		topTelemetry = captureResponsiveGeometry(telemetryPanel),
		sealStatus = captureResponsiveGeometry(sealPanel),
		reticleRange = captureResponsiveGeometry(reticleRange),
	}

	local gameHUD = expectScreenGui(playerGui, "GameHUD")
	local hotbarObject = expectDirectGuiObject(gameHUD, "Hotbar")
	if not hotbarObject:IsA("Frame") then
		error(`[HelmetVisorHUDController] Expected {hotbarObject:GetFullName()} to be a Frame`, 2)
	end
	hotbar = hotbarObject
	if VISOR_HUD.PRESENTATION_ENABLED then
		hotbar:SetAttribute(HOTBAR_POSITION_OWNER_ATTRIBUTE, true)
	else
		hotbar:SetAttribute(HOTBAR_POSITION_OWNER_ATTRIBUTE, nil)
	end
	local moonHUD = expectScreenGui(playerGui, "MoonHUD")
	local moonRoot = moonHUD:WaitForChild("Root")
	expectDirectGuiObject(moonRoot, "VitalStack").Visible = false
	for _, panelName in { "DayPanel", "GeneratorPanel" } do
		local panel = expectDirectGuiObject(gameHUD, panelName)
		if panel:GetAttribute(GameConfig.HUD.VISIBILITY_OWNER_ATTRIBUTE_NAME) ~= true then
			table.insert(legacyWidgets, createLegacyWidget(panel))
		end
	end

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
	RunService:BindToRenderStep(
		CROSSHAIR_RENDER_STEP_NAME,
		Enum.RenderPriority.Camera.Value + 3,
		updateCrosshairPresentation
	)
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

function HelmetVisorHUDController.SetInteractionTargetSuppressed(suppressed: boolean)
	if HelmetVisorHUDController._interactionTargetSuppressed == suppressed then
		return
	end
	HelmetVisorHUDController._interactionTargetSuppressed = suppressed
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
		if active then
			applyCrosshairOnlyPresentation()
		end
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
	pulseMiningReticle(
		MINING_PRESENTATION.RETICLE_REJECT_COLOR,
		MINING_PRESENTATION.RETICLE_IMPACT_SCALE,
		Moon.ASSETS.ReticleMiningRejected
	)
end

function HelmetVisorHUDController.PulseCombatConfirmed(killed: boolean)
	pulseMiningReticle(
		if killed then MELEE_FEEDBACK.RETICLE_KILL_COLOR else MELEE_FEEDBACK.RETICLE_HIT_COLOR,
		if killed then MELEE_FEEDBACK.RETICLE_KILL_SCALE else MELEE_FEEDBACK.RETICLE_HIT_SCALE,
		Moon.ASSETS.ReticleHit
	)
end

function HelmetVisorHUDController.PulseCombatRejected()
	pulseMiningReticle(
		MELEE_FEEDBACK.RETICLE_BLOCKED_COLOR,
		MELEE_FEEDBACK.RETICLE_HIT_SCALE,
		Moon.ASSETS.ReticleBlocked
	)
end

function HelmetVisorHUDController.GetCrosshairAbsoluteCenter(): Vector2?
	if not reticleReady or not visorHudGui.Enabled or not rangefinder.Visible or not crosshair.Visible then
		return nil
	end
	if not CameraModeController.IsGameplayCursorReleased() then
		local root = crosshairOverlayRoot
		return if root ~= nil then root.AbsolutePosition + root.AbsoluteSize / 2 else nil
	end
	local proxy = crosshairProxy
	return if proxy ~= nil and proxy.Visible
		then proxy.AbsolutePosition + proxy.AbsoluteSize / 2
		else crosshair.AbsolutePosition + crosshair.AbsoluteSize / 2
end

function HelmetVisorHUDController.GetAimViewportPosition(): Vector2?
	if not reticleReady or not customCursorActive or not visorHudGui.Enabled or not rangefinder.Visible then
		return nil
	end
	return getCanonicalAimViewportPosition()
end

function HelmetVisorHUDController.GetAimScreenPosition(): Vector2?
	-- Compatibility alias for any controller outside this repository. New code should
	-- use GetAimViewportPosition so the camera-coordinate contract is explicit.
	return HelmetVisorHUDController.GetAimViewportPosition()
end

return HelmetVisorHUDController
