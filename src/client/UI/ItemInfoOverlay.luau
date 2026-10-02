--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Moon = require(ReplicatedStorage.Shared.UI.MoonPresentation)
local MoonConfig = require(ReplicatedStorage.Shared.Config.MoonUIConfig)

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local VisualSystem = require(script.Parent.VisualSystem)

export type InputKind = "Keyboard" | "Gamepad" | "Touch"

export type Handle = {
	SetInputKind: (InputKind) -> (),
	SetSuppressed: (boolean) -> (),
	SetTarget: (string?, string?) -> (),
	Toggle: () -> (),
	Close: () -> (),
	Destroy: () -> (),
}

local INFO = GameConfig.WORLD_ITEMS.INFO
local ARM = INFO.ARM
local ANIMATION = INFO.ANIMATION
local COLORS = GameConfig.FOUNDATION.HUD

local ItemInfoOverlay = {}

type ArmSegment = {
	host: Frame,
	fill: Frame,
}

local function makeTextConstraint(parent: TextLabel | TextButton, minimum: number, maximum: number)
	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MinTextSize = minimum
	constraint.MaxTextSize = maximum
	constraint.Parent = parent
end

local function inputGlyph(inputKind: InputKind): string
	if inputKind == "Gamepad" then
		return string.gsub(INFO.GAMEPAD_KEY_CODE.Name, "^Button", "")
	end
	return string.upper(INFO.KEY_CODE.Name)
end

local function createArmSegment(parent: GuiObject, name: string): ArmSegment
	local host = Instance.new("Frame")
	host.Name = name
	host.Active = false
	host.AnchorPoint = Vector2.new(0.5, 0.5)
	host.BackgroundTransparency = 1
	host.BorderSizePixel = 0
	host.ClipsDescendants = false
	host.Selectable = false
	host.Size = UDim2.fromOffset(0, ARM.THICKNESS_PIXELS)
	host.Visible = false
	host.ZIndex = 13
	host.Parent = parent

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Active = false
	fill.AnchorPoint = Vector2.new(0, 0.5)
	fill.BackgroundColor3 = ARM.COLOR
	fill.BackgroundTransparency = ARM.TRANSPARENCY
	fill.BorderSizePixel = 0
	fill.Position = UDim2.fromScale(0, 0.5)
	fill.Selectable = false
	fill.Size = UDim2.fromScale(0, 1)
	fill.ZIndex = 13
	fill.Parent = host

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, ARM.CORNER_RADIUS_PIXELS)
	corner.Parent = fill

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = ARM.HIGHLIGHT_COLOR
	stroke.Thickness = ARM.STROKE_THICKNESS_PIXELS
	stroke.Transparency = ARM.STROKE_TRANSPARENCY
	stroke.Parent = fill

	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(ARM.HIGHLIGHT_COLOR, ARM.COLOR)
	gradient.Rotation = 0
	gradient.Parent = fill

	return {
		host = host,
		fill = fill,
	}
end

function ItemInfoOverlay.Mount(
	playerGui: PlayerGui,
	onActivated: () -> (),
	onTouchConsumed: () -> (),
	getAnchorPosition: () -> Vector2?,
	onExpandedPresentationChanged: (boolean) -> ()
): Handle
	local existing = playerGui:FindFirstChild(INFO.SCREEN_GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = INFO.SCREEN_GUI_NAME
	screenGui.DisplayOrder = INFO.DISPLAY_ORDER
	screenGui.IgnoreGuiInset = true
	screenGui.ResetOnSpawn = false
	screenGui.ScreenInsets = Enum.ScreenInsets.None
	screenGui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	screenGui.ClipToDeviceSafeArea = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.Active = false
	root.Selectable = false
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Size = UDim2.fromScale(1, 1)
	root.Parent = screenGui

	local promptPanel = Instance.new("Frame")
	promptPanel.Name = "InfoPrompt"
	promptPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	promptPanel.Visible = false
	promptPanel.ZIndex = 20
	promptPanel.Parent = root
	local promptDesktopScale = Instance.new("UIScale")
	promptDesktopScale.Name = "DesktopContentScale"
	promptDesktopScale.Parent = promptPanel

	local promptButton = Instance.new("TextButton")
	promptButton.Name = "Action"
	promptButton.AutoButtonColor = false
	promptButton.BackgroundTransparency = 1
	promptButton.BorderSizePixel = 0
	promptButton.Font = Enum.Font.GothamBold
	promptButton.Size = UDim2.fromScale(1, 1)
	promptButton.Text = ""
	promptButton.TextColor3 = COLORS.PRIMARY_TEXT_COLOR
	promptButton.TextScaled = true
	promptButton.TextSize = INFO.PROMPT_TEXT_SIZE
	promptButton.ZIndex = 22
	promptButton.Parent = promptPanel
	makeTextConstraint(promptButton, GameConfig.FOUNDATION.HUD.TEXT_LIMITS.ACTION_MIN_SIZE, INFO.PROMPT_TEXT_SIZE)

	local promptAccent = Instance.new("Frame")
	promptAccent.Name = "Accent"
	promptAccent.BackgroundColor3 = COLORS.ACCENT_COLOR
	promptAccent.BorderSizePixel = 0
	promptAccent.Position = UDim2.fromOffset(7, 7)
	promptAccent.Size = UDim2.new(0, 3, 1, -14)
	promptAccent.ZIndex = 22
	promptAccent.Parent = promptPanel

	local armInner = createArmSegment(root, "ReticleArmInner")
	local armOuter = createArmSegment(root, "ReticleArmOuter")

	local cardGroup = Instance.new("CanvasGroup")
	cardGroup.Name = "DescriptionCardHost"
	cardGroup.Active = false
	cardGroup.AnchorPoint = Vector2.new(0, 0.5)
	cardGroup.BackgroundTransparency = 1
	cardGroup.BorderSizePixel = 0
	cardGroup.GroupTransparency = 1
	cardGroup.Selectable = false
	cardGroup.Size = UDim2.fromOffset(INFO.CARD_WIDTH_PIXELS, INFO.CARD_HEIGHT_PIXELS)
	cardGroup.Visible = false
	cardGroup.ZIndex = 14
	cardGroup.Parent = root
	local cardDesktopScale = Instance.new("UIScale")
	cardDesktopScale.Name = "DesktopContentScale"
	cardDesktopScale.Parent = cardGroup

	local card = Instance.new("Frame")
	card.Name = "DescriptionCard"
	card.Active = false
	card.AnchorPoint = Vector2.new(0, 0.5)
	card.Position = UDim2.fromScale(0, 0.5)
	card.Selectable = false
	card.Size = UDim2.fromScale(1, 1)
	card.ZIndex = 14
	card.Parent = cardGroup
	local cardRevealScale = Instance.new("UIScale")
	cardRevealScale.Name = "RevealScale"
	cardRevealScale.Scale = ANIMATION.CARD_COLLAPSED_SCALE
	cardRevealScale.Parent = card

	local kicker = Instance.new("TextLabel")
	kicker.Name = "Kicker"
	kicker.Active = false
	kicker.BackgroundTransparency = 1
	kicker.Font = Enum.Font.GothamBold
	kicker.Position = UDim2.fromOffset(13, 8)
	kicker.Selectable = false
	kicker.Size = UDim2.new(1, -26, 0, 14)
	kicker.Text = "FIELD DATA // ITEM"
	kicker.TextColor3 = COLORS.ACCENT_COLOR
	kicker.TextScaled = true
	kicker.TextSize = 9
	kicker.TextXAlignment = Enum.TextXAlignment.Left
	kicker.ZIndex = 16
	kicker.Parent = card
	makeTextConstraint(kicker, GameConfig.FOUNDATION.HUD.TEXT_LIMITS.METADATA_MIN_SIZE, 9)

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.Active = false
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.Position = UDim2.fromOffset(13, 23)
	titleLabel.Selectable = false
	titleLabel.Size = UDim2.new(1, -26, 0, 23)
	titleLabel.Text = ""
	titleLabel.TextColor3 = COLORS.PRIMARY_TEXT_COLOR
	titleLabel.TextScaled = true
	titleLabel.TextSize = INFO.TITLE_TEXT_SIZE
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.ZIndex = 16
	titleLabel.Parent = card
	makeTextConstraint(titleLabel, GameConfig.FOUNDATION.HUD.TEXT_LIMITS.BODY_MIN_SIZE, INFO.TITLE_TEXT_SIZE)

	local bodyLabel = Instance.new("TextLabel")
	bodyLabel.Name = "Description"
	bodyLabel.Active = false
	bodyLabel.BackgroundTransparency = 1
	bodyLabel.Font = Enum.Font.GothamMedium
	bodyLabel.Position = UDim2.fromOffset(13, 49)
	bodyLabel.Selectable = false
	bodyLabel.Size = UDim2.new(1, -26, 1, -59)
	bodyLabel.Text = ""
	bodyLabel.TextColor3 = COLORS.MUTED_TEXT_COLOR
	bodyLabel.TextScaled = true
	bodyLabel.TextSize = INFO.BODY_TEXT_SIZE
	bodyLabel.TextWrapped = true
	bodyLabel.TextXAlignment = Enum.TextXAlignment.Left
	bodyLabel.TextYAlignment = Enum.TextYAlignment.Top
	bodyLabel.ZIndex = 16
	bodyLabel.Parent = card
	makeTextConstraint(bodyLabel, GameConfig.FOUNDATION.HUD.TEXT_LIMITS.BODY_MIN_SIZE, INFO.BODY_TEXT_SIZE)

	local touchCloseButton = Instance.new("TextButton")
	touchCloseButton.Name = "TouchClose"
	touchCloseButton.Active = false
	touchCloseButton.AutoButtonColor = false
	touchCloseButton.BackgroundTransparency = 1
	touchCloseButton.BorderSizePixel = 0
	touchCloseButton.Selectable = false
	touchCloseButton.Size = UDim2.fromScale(1, 1)
	touchCloseButton.Text = ""
	touchCloseButton.Visible = false
	touchCloseButton.ZIndex = 30
	touchCloseButton.Parent = card

	VisualSystem.ApplyFoundationPanelStyle(promptPanel)
	VisualSystem.ApplyFoundationPanelStyle(card)
	Moon.Shell(promptPanel)
	Moon.Shell(card)
	Moon.Text(promptButton, 12)
	Moon.Text(kicker, 10)
	Moon.Text(titleLabel, 24, true)
	Moon.Text(bodyLabel, 14)
	kicker.TextColor3 = MoonConfig.CYAN
	bodyLabel.TextColor3 = MoonConfig.MUTED
	titleLabel.Position = UDim2.fromOffset(60, 32)
	titleLabel.Size = UDim2.new(1, -74, 0, 30)
	bodyLabel.Position = UDim2.fromOffset(16, 72)
	bodyLabel.Size = UDim2.new(1, -32, 1, -84)
	Moon.Icon(card, "ItemGlyph", MoonConfig.ASSETS.Stack, UDim2.fromOffset(16, 32), UDim2.fromOffset(32, 32))
	touchCloseButton.Position = UDim2.new(1, -50, 0, 0)
	touchCloseButton.Size = UDim2.fromOffset(44, 44)
	Moon.Icon(
		touchCloseButton,
		"CloseGlyph",
		MoonConfig.ASSETS.Close,
		UDim2.fromOffset(12, 12),
		UDim2.fromOffset(20, 20)
	)

	local targetTitle: string? = nil
	local targetDescription: string? = nil
	local inputKind: InputKind = "Keyboard"
	local requestedOpen = false
	local animationRunning = false
	local expandedPresentation = false
	local suppressed = false
	local destroyed = false
	local animationRevision = 0
	local activeTweens: { Tween } = {}
	local anchorConnection: RBXScriptConnection? = nil
	local lastAnchorPosition: Vector2? = nil
	local desktopScale = 1
	local compact = false
	local horizontalDirection = 1
	local verticalDirection = 1
	local armStartOffset = Vector2.zero
	local armElbowOffset = Vector2.zero
	local armOuterStartOffset = Vector2.zero
	local armEndOffset = Vector2.zero
	local armInnerCenterOffset = Vector2.zero
	local armOuterCenterOffset = Vector2.zero
	local cardWidth = INFO.CARD_WIDTH_PIXELS

	local function hasTarget(): boolean
		return targetTitle ~= nil and targetDescription ~= nil
	end

	local function reducedMotion(): boolean
		local player = playerGui.Parent
		return player ~= nil and player:GetAttribute("ReducedHudMotion") == true
	end

	local function cancelTweens()
		for _, tween in activeTweens do
			tween:Cancel()
		end
		table.clear(activeTweens)
	end

	local function playTween(target: Instance, tweenInfo: TweenInfo, goals: { [string]: any })
		local tween = TweenService:Create(target, tweenInfo, goals)
		table.insert(activeTweens, tween)
		tween:Play()
	end

	local function setExpandedPresentation(nextExpanded: boolean)
		if expandedPresentation == nextExpanded then
			return
		end
		expandedPresentation = nextExpanded
		onExpandedPresentationChanged(nextExpanded)
	end

	local function updatePromptText()
		if inputKind == "Touch" then
			promptButton.Text = "TAP FOR INFO"
			kicker.Text = "FIELD DATA // ITEM"
		else
			promptButton.Text = `PRESS {inputGlyph(inputKind)} FOR INFO`
			kicker.Text = "FIELD DATA // ITEM"
		end
	end

	local function updateTouchCloseState()
		local active = inputKind == "Touch" and requestedOpen and not suppressed
		touchCloseButton.Active = active
		touchCloseButton.Visible = active
	end

	local function applyPromptVisibility()
		local visible = hasTarget() and not suppressed and not requestedOpen and not animationRunning
		promptPanel.Visible = visible
		promptButton.Active = visible and inputKind == "Touch"
		promptButton.Selectable = false
		updatePromptText()
		updateTouchCloseState()
	end

	local function getLocalAnchorPosition(): Vector2
		local absolutePosition = getAnchorPosition()
		if absolutePosition ~= nil then
			return absolutePosition - root.AbsolutePosition
		end
		return root.AbsoluteSize / 2
	end

	local function applyAnchoredPositions(anchorPosition: Vector2)
		local promptOffset = if inputKind == "Touch" then INFO.TOUCH_PROMPT_OFFSET_PIXELS else INFO.PROMPT_OFFSET_PIXELS
		promptPanel.Position = UDim2.fromOffset(
			anchorPosition.X + promptOffset.X * desktopScale,
			anchorPosition.Y + promptOffset.Y * desktopScale
		)
		armInner.host.Position =
			UDim2.fromOffset(anchorPosition.X + armInnerCenterOffset.X, anchorPosition.Y + armInnerCenterOffset.Y)
		armOuter.host.Position =
			UDim2.fromOffset(anchorPosition.X + armOuterCenterOffset.X, anchorPosition.Y + armOuterCenterOffset.Y)
		cardGroup.Position = UDim2.fromOffset(anchorPosition.X + armEndOffset.X, anchorPosition.Y + armEndOffset.Y)
	end

	local function resolveDirections(anchorPosition: Vector2, baseEndOffset: Vector2): (number, number)
		local margin = ARM.VIEWPORT_MARGIN_PIXELS * desktopScale
		local horizontalExtent = (baseEndOffset.X + cardWidth) * desktopScale
		local nextHorizontalDirection = if anchorPosition.X + horizontalExtent <= root.AbsoluteSize.X - margin
			then 1
			else if anchorPosition.X - horizontalExtent >= margin then -1 else horizontalDirection
		local verticalExtent = (math.abs(baseEndOffset.Y) + INFO.CARD_HEIGHT_PIXELS * 0.5) * desktopScale
		local nextVerticalDirection = if anchorPosition.Y - verticalExtent >= margin
			then 1
			else if anchorPosition.Y + verticalExtent <= root.AbsoluteSize.Y - margin
				then -1
				else verticalDirection
		return nextHorizontalDirection, nextVerticalDirection
	end

	local function updateArmGeometry(anchorPosition: Vector2)
		local baseStartOffset = if compact then ARM.COMPACT_START_OFFSET_PIXELS else ARM.START_OFFSET_PIXELS
		local baseElbowOffset = if compact then ARM.COMPACT_ELBOW_OFFSET_PIXELS else ARM.ELBOW_OFFSET_PIXELS
		local baseEndOffset = if compact then ARM.COMPACT_END_OFFSET_PIXELS else ARM.END_OFFSET_PIXELS
		horizontalDirection, verticalDirection = resolveDirections(anchorPosition, baseEndOffset)
		armStartOffset = Vector2.new(baseStartOffset.X * horizontalDirection, baseStartOffset.Y * verticalDirection)
			* desktopScale
		armElbowOffset = Vector2.new(baseElbowOffset.X * horizontalDirection, baseElbowOffset.Y * verticalDirection)
			* desktopScale
		armEndOffset = Vector2.new(baseEndOffset.X * horizontalDirection, baseEndOffset.Y * verticalDirection)
			* desktopScale

		local margin = ARM.VIEWPORT_MARGIN_PIXELS
		local cardExtent = cardWidth * desktopScale
		local minimumX = if horizontalDirection > 0 then margin else cardExtent + margin
		local maximumX = if horizontalDirection > 0
			then root.AbsoluteSize.X - cardExtent - margin
			else root.AbsoluteSize.X - margin
		local edgeX = math.clamp(anchorPosition.X + armEndOffset.X, minimumX, math.max(minimumX, maximumX))
		local halfHeight = INFO.CARD_HEIGHT_PIXELS * desktopScale * 0.5
		local edgeY = math.clamp(
			anchorPosition.Y + armEndOffset.Y,
			halfHeight + margin,
			math.max(halfHeight + margin, root.AbsoluteSize.Y - halfHeight - margin)
		)
		armEndOffset = Vector2.new(edgeX, edgeY) - anchorPosition
		local innerDelta = armElbowOffset - armStartOffset
		local baseOuterDelta = armEndOffset - armElbowOffset
		if baseOuterDelta.Magnitude < 1 then
			baseOuterDelta = Vector2.new(horizontalDirection, 0)
		end
		local jointOverlap = ARM.JOINT_OVERLAP_PIXELS * desktopScale
		armOuterStartOffset = armElbowOffset - baseOuterDelta.Unit * jointOverlap
		local outerDelta = armEndOffset - armOuterStartOffset
		armInnerCenterOffset = (armStartOffset + armElbowOffset) / 2
		armOuterCenterOffset = (armOuterStartOffset + armEndOffset) / 2
		armInner.host.Rotation = math.deg(math.atan2(innerDelta.Y, innerDelta.X))
		armOuter.host.Rotation = math.deg(math.atan2(outerDelta.Y, outerDelta.X))
		local thickness = ARM.THICKNESS_PIXELS * desktopScale
		armInner.host.Size = UDim2.fromOffset(innerDelta.Magnitude, thickness)
		armOuter.host.Size = UDim2.fromOffset(outerDelta.Magnitude, thickness)
		cardGroup.AnchorPoint = Vector2.new(if horizontalDirection > 0 then 0 else 1, 0.5)
		applyAnchoredPositions(anchorPosition)
	end

	local function updateResponsiveLayout()
		compact = root.AbsoluteSize.X <= INFO.COMPACT_VIEWPORT_WIDTH_PIXELS
		desktopScale = ResponsiveUIRules.GetDesktopContentScale(root.AbsoluteSize)
		promptDesktopScale.Scale = desktopScale
		cardDesktopScale.Scale = desktopScale
		local promptSize = if inputKind == "Touch"
			then Vector2.new(INFO.TOUCH_PROMPT_WIDTH_PIXELS, INFO.TOUCH_PROMPT_HEIGHT_PIXELS)
			else Vector2.new(INFO.PROMPT_WIDTH_PIXELS, INFO.PROMPT_HEIGHT_PIXELS)
		promptPanel.Size = UDim2.fromOffset(promptSize.X, promptSize.Y)
		cardWidth = math.min(
			if compact then INFO.COMPACT_CARD_WIDTH_PIXELS else INFO.CARD_WIDTH_PIXELS,
			(root.AbsoluteSize.X - ARM.VIEWPORT_MARGIN_PIXELS * 2) / desktopScale
		)
		cardGroup.Size = UDim2.fromOffset(cardWidth, INFO.CARD_HEIGHT_PIXELS)
		local anchorPosition = getLocalAnchorPosition()
		lastAnchorPosition = anchorPosition
		updateArmGeometry(anchorPosition)
		if not animationRunning then
			local fillScale = if requestedOpen then 1 else 0
			armInner.fill.Size = UDim2.fromScale(fillScale, 1)
			armOuter.fill.Size = UDim2.fromScale(fillScale, 1)
		end
		applyPromptVisibility()
	end

	local function syncAnchorPosition()
		-- The card and arm share the crosshair's ScreenInsets.None coordinate space.
		-- This render sync only compares one Vector2 and allocates no instances or tables.
		local anchorPosition = getLocalAnchorPosition()
		if lastAnchorPosition == anchorPosition then
			return
		end
		lastAnchorPosition = anchorPosition
		updateArmGeometry(anchorPosition)
	end

	local function snapOpen()
		animationRunning = false
		requestedOpen = true
		armInner.host.Visible = true
		armOuter.host.Visible = true
		cardGroup.Visible = true
		armInner.fill.Size = UDim2.fromScale(1, 1)
		armOuter.fill.Size = UDim2.fromScale(1, 1)
		cardGroup.GroupTransparency = 0
		cardRevealScale.Scale = 1
		setExpandedPresentation(true)
		applyPromptVisibility()
	end

	local function snapClosed()
		animationRunning = false
		requestedOpen = false
		armInner.fill.Size = UDim2.fromScale(0, 1)
		armOuter.fill.Size = UDim2.fromScale(0, 1)
		armInner.host.Visible = false
		armOuter.host.Visible = false
		cardGroup.GroupTransparency = 1
		cardRevealScale.Scale = ANIMATION.CARD_COLLAPSED_SCALE
		cardGroup.Visible = false
		setExpandedPresentation(false)
		applyPromptVisibility()
	end

	local function openPresentation()
		if destroyed or suppressed or not hasTarget() then
			return
		end
		requestedOpen = true
		animationRevision += 1
		local revision = animationRevision
		cancelTweens()
		setExpandedPresentation(true)
		armInner.host.Visible = true
		armOuter.host.Visible = true
		cardGroup.Visible = true
		animationRunning = true
		applyPromptVisibility()
		if reducedMotion() then
			snapOpen()
			return
		end

		playTween(
			armInner.fill,
			TweenInfo.new(ANIMATION.OPEN_SEGMENT_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(1, 1) }
		)
		playTween(
			armOuter.fill,
			TweenInfo.new(
				ANIMATION.OPEN_SEGMENT_SECONDS,
				Enum.EasingStyle.Quint,
				Enum.EasingDirection.Out,
				0,
				false,
				ANIMATION.OPEN_SECOND_SEGMENT_DELAY_SECONDS
			),
			{ Size = UDim2.fromScale(1, 1) }
		)
		local cardTweenInfo = TweenInfo.new(
			ANIMATION.OPEN_CARD_SECONDS,
			Enum.EasingStyle.Quint,
			Enum.EasingDirection.Out,
			0,
			false,
			ANIMATION.OPEN_CARD_DELAY_SECONDS
		)
		playTween(cardGroup, cardTweenInfo, { GroupTransparency = 0 })
		playTween(cardRevealScale, cardTweenInfo, { Scale = 1 })

		local totalSeconds = math.max(
			ANIMATION.OPEN_SEGMENT_SECONDS,
			ANIMATION.OPEN_SECOND_SEGMENT_DELAY_SECONDS + ANIMATION.OPEN_SEGMENT_SECONDS,
			ANIMATION.OPEN_CARD_DELAY_SECONDS + ANIMATION.OPEN_CARD_SECONDS
		)
		task.delay(totalSeconds, function()
			if not destroyed and revision == animationRevision and requestedOpen then
				table.clear(activeTweens)
				snapOpen()
			end
		end)
	end

	local function closePresentation(animate: boolean)
		requestedOpen = false
		animationRevision += 1
		local revision = animationRevision
		cancelTweens()
		applyPromptVisibility()
		if not animate or reducedMotion() or not expandedPresentation then
			snapClosed()
			return
		end

		animationRunning = true
		armInner.host.Visible = true
		armOuter.host.Visible = true
		cardGroup.Visible = true
		applyPromptVisibility()
		local cardTweenInfo =
			TweenInfo.new(ANIMATION.CLOSE_CARD_SECONDS, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
		playTween(cardGroup, cardTweenInfo, { GroupTransparency = 1 })
		playTween(cardRevealScale, cardTweenInfo, { Scale = ANIMATION.CARD_COLLAPSED_SCALE })
		playTween(
			armOuter.fill,
			TweenInfo.new(
				ANIMATION.CLOSE_SEGMENT_SECONDS,
				Enum.EasingStyle.Quint,
				Enum.EasingDirection.In,
				0,
				false,
				ANIMATION.CLOSE_SECOND_SEGMENT_DELAY_SECONDS
			),
			{ Size = UDim2.fromScale(0, 1) }
		)
		playTween(
			armInner.fill,
			TweenInfo.new(
				ANIMATION.CLOSE_SEGMENT_SECONDS,
				Enum.EasingStyle.Quint,
				Enum.EasingDirection.In,
				0,
				false,
				ANIMATION.CLOSE_FIRST_SEGMENT_DELAY_SECONDS
			),
			{ Size = UDim2.fromScale(0, 1) }
		)
		local totalSeconds = math.max(
			ANIMATION.CLOSE_CARD_SECONDS,
			ANIMATION.CLOSE_SECOND_SEGMENT_DELAY_SECONDS + ANIMATION.CLOSE_SEGMENT_SECONDS,
			ANIMATION.CLOSE_FIRST_SEGMENT_DELAY_SECONDS + ANIMATION.CLOSE_SEGMENT_SECONDS
		)
		task.delay(totalSeconds, function()
			if not destroyed and revision == animationRevision and not requestedOpen then
				table.clear(activeTweens)
				snapClosed()
			end
		end)
	end

	promptButton.Activated:Connect(function()
		if not destroyed and not suppressed and inputKind == "Touch" and hasTarget() then
			onTouchConsumed()
			onActivated()
		end
	end)
	promptButton.InputBegan:Connect(function(input: InputObject)
		if
			not destroyed
			and not suppressed
			and inputKind == "Touch"
			and input.UserInputType == Enum.UserInputType.Touch
		then
			onTouchConsumed()
		end
	end)
	promptButton.InputEnded:Connect(function(input: InputObject)
		if
			not destroyed
			and not suppressed
			and inputKind == "Touch"
			and input.UserInputType == Enum.UserInputType.Touch
		then
			onTouchConsumed()
		end
	end)
	touchCloseButton.Activated:Connect(function()
		if not destroyed and not suppressed and inputKind == "Touch" and requestedOpen then
			onTouchConsumed()
			onActivated()
		end
	end)
	touchCloseButton.InputBegan:Connect(function(input: InputObject)
		if
			not destroyed
			and not suppressed
			and inputKind == "Touch"
			and input.UserInputType == Enum.UserInputType.Touch
		then
			onTouchConsumed()
		end
	end)
	touchCloseButton.InputEnded:Connect(function(input: InputObject)
		if
			not destroyed
			and not suppressed
			and inputKind == "Touch"
			and input.UserInputType == Enum.UserInputType.Touch
		then
			onTouchConsumed()
		end
	end)
	root:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateResponsiveLayout)
	updateResponsiveLayout()
	applyPromptVisibility()
	anchorConnection = RunService.RenderStepped:Connect(syncAnchorPosition)

	local handle: Handle
	handle = {
		SetInputKind = function(nextInputKind: InputKind)
			if destroyed or inputKind == nextInputKind then
				return
			end
			inputKind = nextInputKind
			-- A plain info-key press can switch PreferredInput to keyboard. Preserve the
			-- requested state so that transition cannot immediately close the card.
			updateResponsiveLayout()
			applyPromptVisibility()
		end,
		SetSuppressed = function(nextSuppressed: boolean)
			if destroyed or suppressed == nextSuppressed then
				return
			end
			suppressed = nextSuppressed
			if suppressed then
				closePresentation(false)
			else
				applyPromptVisibility()
			end
		end,
		SetTarget = function(title: string?, description: string?)
			if destroyed then
				return
			end
			local nextTitle = if title ~= nil and title ~= "" then title else nil
			local nextDescription = if description ~= nil and description ~= "" then description else nil
			if nextTitle == nil or nextDescription == nil then
				targetTitle = nil
				targetDescription = nil
				if requestedOpen then
					closePresentation(true)
				else
					applyPromptVisibility()
				end
			elseif targetTitle ~= nextTitle or targetDescription ~= nextDescription then
				targetTitle = nextTitle
				targetDescription = nextDescription
				titleLabel.Text = nextTitle
				bodyLabel.Text = nextDescription
				applyPromptVisibility()
			end
		end,
		Toggle = function()
			if destroyed or suppressed or not hasTarget() then
				return
			end
			if requestedOpen then
				closePresentation(true)
			else
				openPresentation()
			end
		end,
		Close = function()
			if destroyed or (not requestedOpen and not expandedPresentation) then
				return
			end
			closePresentation(true)
		end,
		Destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			animationRevision += 1
			cancelTweens()
			if anchorConnection ~= nil then
				anchorConnection:Disconnect()
				anchorConnection = nil
			end
			if expandedPresentation then
				expandedPresentation = false
				onExpandedPresentationChanged(false)
			end
			screenGui:Destroy()
		end,
	}

	return handle
end

return table.freeze(ItemInfoOverlay)
