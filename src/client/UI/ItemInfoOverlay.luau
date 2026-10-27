--!strict

-- The item info card, in the artist's HUD style: a dark card under the aim marker with the
-- item's name, a brush divider, its description and how to close it. Keyboard players open
-- it with the key shown in the item tag; gamepad players see a key pill; touch players get a
-- "Tap for Info" button. InteractionController owns targeting and the toggle input.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local UIFeedbackConfig = require(ReplicatedStorage.Shared.Config.UIFeedbackConfig)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local TitleCase = require(ReplicatedStorage.Shared.Modules.TitleCase)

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
local CONFIG = HUDConfig.ITEM_INFO
local COPY = CONFIG.COPY
local MOTION = CONFIG.MOTION
local REDUCED_MOTION_ATTRIBUTE = HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE
local HEAVY = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.Heavy)
local SEMIBOLD = Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.SemiBold)
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local ItemInfoOverlay = {}

local function keyGlyph(inputKind: InputKind): string
	if inputKind == "Gamepad" then
		return (string.gsub(INFO.GAMEPAD_KEY_CODE.Name, "^Button", ""))
	end
	return INFO.KEY_CODE.Name
end

local function label(parent: Instance, name: string, font: Font, order: number): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.Active = false
	text.Selectable = false
	text.AutomaticSize = Enum.AutomaticSize.Y
	text.BackgroundTransparency = 1
	text.BorderSizePixel = 0
	text.FontFace = font
	text.LayoutOrder = order
	text.Size = UDim2.fromScale(1, 0)
	text.Text = ""
	text.TextColor3 = WHITE
	text.TextScaled = false
	text.TextWrapped = true
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.ZIndex = 3
	text.Parent = parent
	return text
end

local function rounded(parent: GuiObject): ()
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, CONFIG.CORNER_PIXELS)
	corner.Parent = parent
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

	-- Touch opens the card with this button; gamepad players see the key on it instead.
	local infoButton = Instance.new("TextButton")
	infoButton.Name = "InfoButton"
	infoButton.Active = false
	infoButton.AnchorPoint = Vector2.new(0.5, 0)
	infoButton.AutoButtonColor = false
	infoButton.BackgroundColor3 = BLACK
	infoButton.BackgroundTransparency = CONFIG.BACKGROUND_TRANSPARENCY
	infoButton.BorderSizePixel = 0
	infoButton.FontFace = HEAVY
	infoButton.Selectable = false
	infoButton.Text = ""
	infoButton.TextColor3 = WHITE
	infoButton.TextScaled = false
	infoButton.Visible = false
	infoButton.ZIndex = 5
	infoButton.Parent = root
	rounded(infoButton)

	local card = Instance.new("CanvasGroup")
	card.Name = "InfoCard"
	card.Active = false
	card.BackgroundColor3 = BLACK
	card.BackgroundTransparency = CONFIG.BACKGROUND_TRANSPARENCY
	card.BorderSizePixel = 0
	card.GroupTransparency = 1
	card.Selectable = false
	card.Visible = false
	card.ZIndex = 2
	card.Parent = root
	rounded(card)
	local revealScale = Instance.new("UIScale")
	revealScale.Name = "RevealScale"
	revealScale.Scale = MOTION.OPEN.FROM_SCALE
	revealScale.Parent = card

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Active = false
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.Selectable = false
	content.Size = UDim2.fromScale(1, 0)
	content.ZIndex = 3
	content.Parent = card
	local padding = Instance.new("UIPadding")
	padding.Parent = content
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = content

	local titleLabel = label(content, "TitleT", HEAVY, 1)
	local divider = Instance.new("ImageLabel")
	divider.Name = "Divider"
	divider.Active = false
	divider.BackgroundTransparency = 1
	divider.BorderSizePixel = 0
	divider.Image = CONFIG.DIVIDER_IMAGE
	divider.ImageColor3 = WHITE
	divider.ImageTransparency = CONFIG.DIVIDER_TRANSPARENCY
	divider.LayoutOrder = 2
	divider.ScaleType = Enum.ScaleType.Stretch
	divider.Selectable = false
	divider.ZIndex = 3
	divider.Parent = content
	local bodyLabel = label(content, "BodyT", SEMIBOLD, 3)
	bodyLabel.TextTransparency = CONFIG.BODY_TRANSPARENCY
	local hintLabel = label(content, "HintT", HEAVY, 4)
	hintLabel.TextTransparency = CONFIG.HINT_TRANSPARENCY

	-- Covers the open card so touch players can tap it closed.
	local tapClose = Instance.new("TextButton")
	tapClose.Name = "TapClose"
	tapClose.Active = false
	tapClose.AutoButtonColor = false
	tapClose.BackgroundTransparency = 1
	tapClose.BorderSizePixel = 0
	tapClose.Selectable = false
	tapClose.Size = UDim2.fromScale(1, 1)
	tapClose.Text = ""
	tapClose.Visible = false
	tapClose.ZIndex = 6
	tapClose.Parent = card

	local targetTitle: string? = nil
	local targetDescription: string? = nil
	local inputKind: InputKind = "Keyboard"
	local requestedOpen = false
	local expandedPresentation = false
	local suppressed = false
	local destroyed = false
	local animationRevision = 0
	local activeTweens: { Tween } = {}
	local lastAnchorPosition: Vector2? = nil
	local scale = 1
	local cardWidth = CONFIG.CARD_WIDTH_PIXELS

	local function hasTarget(): boolean
		return targetTitle ~= nil and targetDescription ~= nil
	end

	local function reducedMotion(): boolean
		local player = playerGui.Parent
		return player ~= nil and player:GetAttribute(REDUCED_MOTION_ATTRIBUTE) == true
	end

	local function cancelTweens(): ()
		for _, tween in activeTweens do
			tween:Cancel()
		end
		table.clear(activeTweens)
	end

	local function playTween(target: Instance, info: TweenInfo, goals: { [string]: any }): ()
		local tween = TweenService:Create(target, info, goals)
		table.insert(activeTweens, tween)
		tween:Play()
	end

	local function setExpandedPresentation(nextExpanded: boolean): ()
		if expandedPresentation == nextExpanded then
			return
		end
		expandedPresentation = nextExpanded
		onExpandedPresentationChanged(nextExpanded)
	end

	local function applyCopy(): ()
		hintLabel.Text = if inputKind == "Touch"
			then COPY.TOUCH_CLOSE
			else string.format(COPY.KEY_FORMAT, keyGlyph(inputKind), COPY.CLOSE)
		infoButton.Text = if inputKind == "Touch"
			then COPY.TOUCH_OPEN
			else string.format(COPY.KEY_FORMAT, keyGlyph(inputKind), COPY.INFO)
	end

	local function applyButtonVisibility(): ()
		-- Keyboard players read the info key in the item tag over the aim marker.
		local visible = hasTarget()
			and not suppressed
			and not requestedOpen
			and not expandedPresentation
			and inputKind ~= "Keyboard"
		infoButton.Visible = visible
		infoButton.Active = visible and inputKind == "Touch"
		local closeActive = inputKind == "Touch" and requestedOpen and not suppressed
		tapClose.Active = closeActive
		tapClose.Visible = closeActive
		applyCopy()
	end

	local function getLocalAnchorPosition(): Vector2
		local absolutePosition = getAnchorPosition()
		if absolutePosition ~= nil then
			return absolutePosition - root.AbsolutePosition
		end
		return root.AbsoluteSize / 2
	end

	-- The card sits under the marker, clamped inside the screen, and flips above it when
	-- there is no room below.
	local function place(anchor: Vector2): ()
		local margin = CONFIG.MARGIN_PIXELS
		local offset = CONFIG.OFFSET_PIXELS * scale
		local width = cardWidth * scale
		local height = card.AbsoluteSize.Y
		local x = math.clamp(
			anchor.X,
			margin + width / 2,
			math.max(margin + width / 2, root.AbsoluteSize.X - margin - width / 2)
		)
		local below = anchor.Y + offset + height <= root.AbsoluteSize.Y - margin
		card.AnchorPoint = Vector2.new(0.5, if below then 0 else 1)
		card.Position = UDim2.fromOffset(x, if below then anchor.Y + offset else anchor.Y - offset)
		local buttonOffset = CONFIG.BUTTON.OFFSET_PIXELS * scale
		infoButton.Position = UDim2.fromOffset(anchor.X, anchor.Y + buttonOffset)
	end

	local function applyLayout(): ()
		scale = ResponsiveUIRules.GetDesktopContentScale(root.AbsoluteSize)
		local compact = root.AbsoluteSize.X <= CONFIG.COMPACT_VIEWPORT_WIDTH_PIXELS
		cardWidth = math.min(
			if compact then CONFIG.COMPACT_CARD_WIDTH_PIXELS else CONFIG.CARD_WIDTH_PIXELS,
			(root.AbsoluteSize.X - CONFIG.MARGIN_PIXELS * 2) / scale
		)
		local inset = CONFIG.PADDING_PIXELS * scale
		padding.PaddingLeft = UDim.new(0, inset)
		padding.PaddingRight = UDim.new(0, inset)
		padding.PaddingTop = UDim.new(0, inset)
		padding.PaddingBottom = UDim.new(0, inset)
		list.Padding = UDim.new(0, CONFIG.LINE_GAP_PIXELS * scale)
		titleLabel.TextSize = math.floor(CONFIG.TITLE_TEXT_SIZE * scale + 0.5)
		bodyLabel.TextSize = math.floor(CONFIG.BODY_TEXT_SIZE * scale + 0.5)
		hintLabel.TextSize = math.floor(CONFIG.HINT_TEXT_SIZE * scale + 0.5)
		divider.Size = UDim2.new(1, 0, 0, CONFIG.DIVIDER_HEIGHT_PIXELS * scale)
		card.Size = UDim2.fromOffset(cardWidth * scale, content.AbsoluteSize.Y)
		infoButton.Size = UDim2.fromOffset(
			CONFIG.BUTTON.WIDTH_PIXELS * scale,
			math.max(CONFIG.BUTTON.HEIGHT_PIXELS, CONFIG.BUTTON.HEIGHT_PIXELS * scale)
		)
		infoButton.TextSize = math.floor(CONFIG.BUTTON.TEXT_SIZE * scale + 0.5)
		local anchor = getLocalAnchorPosition()
		lastAnchorPosition = anchor
		place(anchor)
		applyButtonVisibility()
	end

	local function syncAnchorPosition(): ()
		-- Follows the marker (it moves with the mouse while the cursor is free). Compares one
		-- Vector2 per frame and allocates nothing.
		local anchor = getLocalAnchorPosition()
		if lastAnchorPosition == anchor then
			return
		end
		lastAnchorPosition = anchor
		place(anchor)
	end

	local function snapOpen(): ()
		requestedOpen = true
		card.Visible = true
		card.GroupTransparency = 0
		revealScale.Scale = 1
		setExpandedPresentation(true)
		applyButtonVisibility()
	end

	local function snapClosed(): ()
		requestedOpen = false
		card.GroupTransparency = 1
		revealScale.Scale = MOTION.OPEN.FROM_SCALE
		card.Visible = false
		setExpandedPresentation(false)
		applyButtonVisibility()
	end

	local function openPresentation(): ()
		if destroyed or suppressed or not hasTarget() then
			return
		end
		SoundCues.play("ui_open", { volume = UIFeedbackConfig.ITEM_INFO.OPEN_VOLUME })
		animationRevision += 1
		local revision = animationRevision
		cancelTweens()
		requestedOpen = true
		card.Visible = true
		setExpandedPresentation(true)
		applyButtonVisibility()
		if reducedMotion() then
			snapOpen()
			return
		end
		revealScale.Scale = MOTION.OPEN.FROM_SCALE
		playTween(
			card,
			TweenInfo.new(MOTION.OPEN.DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ GroupTransparency = 0 }
		)
		playTween(
			revealScale,
			TweenInfo.new(
				MOTION.OPEN.DURATION,
				(Enum.EasingStyle :: any)[MOTION.OPEN.STYLE],
				(Enum.EasingDirection :: any)[MOTION.OPEN.DIRECTION]
			),
			{ Scale = 1 }
		)
		task.delay(MOTION.OPEN.DURATION, function(): ()
			if not destroyed and revision == animationRevision and requestedOpen then
				table.clear(activeTweens)
				snapOpen()
			end
		end)
	end

	local function closePresentation(animate: boolean): ()
		animationRevision += 1
		local revision = animationRevision
		cancelTweens()
		requestedOpen = false
		if not animate or reducedMotion() or not expandedPresentation then
			snapClosed()
			return
		end
		applyButtonVisibility()
		local info = TweenInfo.new(
			MOTION.CLOSE.DURATION,
			(Enum.EasingStyle :: any)[MOTION.CLOSE.STYLE],
			(Enum.EasingDirection :: any)[MOTION.CLOSE.DIRECTION]
		)
		playTween(card, info, { GroupTransparency = 1 })
		playTween(revealScale, info, { Scale = MOTION.OPEN.FROM_SCALE })
		task.delay(MOTION.CLOSE.DURATION, function(): ()
			if not destroyed and revision == animationRevision and not requestedOpen then
				table.clear(activeTweens)
				snapClosed()
			end
		end)
	end

	local function consumeTouch(input: InputObject): ()
		if
			not destroyed
			and not suppressed
			and inputKind == "Touch"
			and input.UserInputType == Enum.UserInputType.Touch
		then
			onTouchConsumed()
		end
	end

	local connections: { RBXScriptConnection } = {
		infoButton.Activated:Connect(function(): ()
			if not destroyed and not suppressed and inputKind == "Touch" and hasTarget() then
				onTouchConsumed()
				onActivated()
			end
		end),
		infoButton.InputBegan:Connect(consumeTouch),
		infoButton.InputEnded:Connect(consumeTouch),
		tapClose.Activated:Connect(function(): ()
			if not destroyed and not suppressed and inputKind == "Touch" and requestedOpen then
				onTouchConsumed()
				onActivated()
			end
		end),
		tapClose.InputBegan:Connect(consumeTouch),
		tapClose.InputEnded:Connect(consumeTouch),
		root:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout),
		-- The card height follows its wrapped text.
		content:GetPropertyChangedSignal("AbsoluteSize"):Connect(function(): ()
			card.Size = UDim2.fromOffset(cardWidth * scale, content.AbsoluteSize.Y)
			place(getLocalAnchorPosition())
		end),
		RunService.RenderStepped:Connect(syncAnchorPosition),
	}
	applyLayout()

	local handle: Handle
	handle = {
		SetInputKind = function(nextInputKind: InputKind)
			if destroyed or inputKind == nextInputKind then
				return
			end
			inputKind = nextInputKind
			-- A plain info-key press can switch PreferredInput to keyboard. Preserve the
			-- requested state so that transition cannot immediately close the card.
			applyButtonVisibility()
		end,
		SetSuppressed = function(nextSuppressed: boolean)
			if destroyed or suppressed == nextSuppressed then
				return
			end
			suppressed = nextSuppressed
			if suppressed then
				closePresentation(false)
			else
				applyButtonVisibility()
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
					applyButtonVisibility()
				end
			elseif targetTitle ~= nextTitle or targetDescription ~= nextDescription then
				targetTitle = nextTitle
				targetDescription = nextDescription
				titleLabel.Text = TitleCase.Convert(nextTitle)
				bodyLabel.Text = nextDescription
				applyButtonVisibility()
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
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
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
