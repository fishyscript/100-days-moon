--!strict

local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MoonRuntime = require(script.Parent.MoonRuntime)

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local MobileActionButton = require(script.Parent.MobileActionButton)
local LunarControls = require(script.Parent.LunarControls)

type LayoutTier = "CompactTouch" | "PhoneTouch" | "TabletTouch" | "Desktop"
type TweenBucket = { [string]: Tween }

local VisualSystem = {}

local AMBER = Color3.fromRGB(255, 200, 87)
local RED = Color3.fromRGB(226, 80, 80)
local GREEN = Color3.fromRGB(116, 236, 168)

local FOUNDATION_HUD = GameConfig.FOUNDATION.HUD
local FOUNDATION_PANEL_FRAME_SLICE_CENTER = Rect.new(96, 96, 928, 928)
local FOUNDATION_PANEL_FRAME_SLICE_SCALE = 0.18
local FOUNDATION_PANEL_CORNER_RADIUS = UDim.new(0, 5)
local FOUNDATION_PANEL_STYLE_PREFIX = "FoundationPanel"

local SCALE_NAME = "MissionControlScale"
local STROKE_NAME = "MissionControlStroke"
local TEXT_CONSTRAINT_NAME = "MissionControlTextConstraint"
local LAYOUT_NAME = "MissionControlLayout"
local MIN_TOUCH_TARGET_SIZE = 44
local DESKTOP_HOTBAR_SIZE_SCALE = 1.5277274
local TABLET_COMPONENT_SCALE = 1.05

local PROGRESS_TWEEN_INFO = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RESULT_TWEEN_INFO = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local PRESS_IN_TWEEN_INFO = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PRESS_OUT_TWEEN_INFO = TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local activeTweens: { [Instance]: TweenBucket } = {}

local function resolveAssetId(assetId: string): string
	if assetId == "" or string.find(assetId, "rbxassetid://", 1, true) ~= nil then
		return assetId
	end
	return if tonumber(assetId) ~= nil then `rbxassetid://{assetId}` else assetId
end

local function isFoundationPanelStyleInstance(instance: Instance): boolean
	return string.sub(instance.Name, 1, #FOUNDATION_PANEL_STYLE_PREFIX) == FOUNDATION_PANEL_STYLE_PREFIX
end

local function raiseAuthoredPanelContent(panel: GuiObject, contentZIndex: number)
	for _, descendant in panel:GetDescendants() do
		if descendant:IsA("GuiObject") and not isFoundationPanelStyleInstance(descendant) then
			descendant.ZIndex = math.max(descendant.ZIndex, contentZIndex)
		end
	end
end

local function ensureFoundationPanelCorner(panel: GuiObject)
	local corner = panel:FindFirstChildWhichIsA("UICorner")
	if corner == nil then
		corner = Instance.new("UICorner")
		corner.Name = `{FOUNDATION_PANEL_STYLE_PREFIX}Corner`
		corner.Parent = panel
	end
	corner.CornerRadius = FOUNDATION_PANEL_CORNER_RADIUS
end

local function ensureFoundationPanelStroke(panel: GuiObject)
	local strokeInstance = panel:FindFirstChild(`{FOUNDATION_PANEL_STYLE_PREFIX}Stroke`)
	if strokeInstance == nil then
		strokeInstance = panel:FindFirstChild(STROKE_NAME)
	end
	local stroke = if strokeInstance and strokeInstance:IsA("UIStroke") then strokeInstance else nil
	if stroke == nil then
		for _, child in panel:GetChildren() do
			if
				child:IsA("UIStroke")
				and child.Name ~= "HotbarSelection"
				and child.Name ~= "Selected"
				and child.Name ~= "Selection"
				and child.Name ~= "Equipped"
			then
				stroke = child
				break
			end
		end
	end
	if stroke == nil then
		stroke = Instance.new("UIStroke")
		stroke.Name = `{FOUNDATION_PANEL_STYLE_PREFIX}Stroke`
		stroke.Parent = panel
	end
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = FOUNDATION_HUD.ACCENT_COLOR
	stroke.Thickness = 1
	stroke.Transparency = FOUNDATION_HUD.BORDER_TRANSPARENCY
end

local function ensureFoundationPanelGradient(panel: GuiObject)
	local gradient = panel:FindFirstChildWhichIsA("UIGradient")
	if gradient == nil then
		gradient = Instance.new("UIGradient")
		gradient.Name = `{FOUNDATION_PANEL_STYLE_PREFIX}Gradient`
		gradient.Parent = panel
	end
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, FOUNDATION_HUD.BACKGROUND_SECONDARY_COLOR),
		ColorSequenceKeypoint.new(1, FOUNDATION_HUD.BACKGROUND_COLOR),
	})
	gradient.Rotation = 100
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.02),
		NumberSequenceKeypoint.new(1, 0.16),
	})
end

local function ensureFoundationPanelImage(
	panel: GuiObject,
	name: string,
	image: string,
	imageColor: Color3,
	imageTransparency: number,
	zIndex: number
): ImageLabel
	local existing = panel:FindFirstChild(name)
	if existing ~= nil and not existing:IsA("ImageLabel") then
		existing:Destroy()
		existing = nil
	end
	local imageLabel: ImageLabel
	if existing and existing:IsA("ImageLabel") then
		imageLabel = existing
	else
		imageLabel = Instance.new("ImageLabel")
		imageLabel.Name = name
		imageLabel.Parent = panel
	end
	imageLabel.Active = false
	imageLabel.Selectable = false
	imageLabel.BackgroundTransparency = 1
	imageLabel.BorderSizePixel = 0
	imageLabel.Image = resolveAssetId(image)
	imageLabel.ImageColor3 = imageColor
	imageLabel.ImageTransparency = imageTransparency
	imageLabel.Position = UDim2.fromScale(0, 0)
	imageLabel.Size = UDim2.fromScale(1, 1)
	imageLabel.ZIndex = zIndex
	return imageLabel
end

local function ensureFoundationPanelRule(
	panel: GuiObject,
	name: string,
	anchorPoint: Vector2,
	position: UDim2,
	size: UDim2,
	transparency: number,
	zIndex: number
)
	local existing = panel:FindFirstChild(name)
	if existing ~= nil and not existing:IsA("Frame") then
		existing:Destroy()
		existing = nil
	end
	local rule: Frame
	if existing and existing:IsA("Frame") then
		rule = existing
	else
		rule = Instance.new("Frame")
		rule.Name = name
		rule.Parent = panel
	end
	rule.Active = false
	rule.Selectable = false
	rule.AnchorPoint = anchorPoint
	rule.BackgroundColor3 = FOUNDATION_HUD.ACCENT_COLOR
	rule.BackgroundTransparency = transparency
	rule.BorderSizePixel = 0
	rule.Position = position
	rule.Size = size
	rule.ZIndex = zIndex
end

local function playTween(target: Instance, channel: string, tweenInfo: TweenInfo, goals: { [string]: any })
	local bucket = activeTweens[target]
	if not bucket then
		bucket = {}
		activeTweens[target] = bucket
	end

	local previousTween = bucket[channel]
	if previousTween then
		previousTween:Cancel()
	end

	local tween = TweenService:Create(target, tweenInfo, goals)
	bucket[channel] = tween
	tween:Play()
end

local function stopTween(target: Instance, channel: string)
	local bucket = activeTweens[target]
	if not bucket then
		return
	end

	local tween = bucket[channel]
	if tween then
		tween:Cancel()
		bucket[channel] = nil
	end
end

local function findDirectFrame(parent: Instance, name: string): Frame?
	local child = parent:FindFirstChild(name)
	if child and child:IsA("Frame") then
		return child
	end
	return nil
end

local function findDirectGuiButton(parent: Instance, name: string): GuiButton?
	local child = parent:FindFirstChild(name)
	if child and child:IsA("GuiButton") then
		return child
	end
	return nil
end

local function findDirectTextLabel(parent: Instance, name: string): TextLabel?
	local child = parent:FindFirstChild(name)
	if child and child:IsA("TextLabel") then
		return child
	end
	return nil
end

local function findDirectScale(parent: Instance): UIScale?
	local child = parent:FindFirstChild(SCALE_NAME)
	if child and child:IsA("UIScale") then
		return child
	end
	return nil
end

local function ensureScaledText(textObject: TextLabel | TextButton, minimum: number, maximum: number)
	textObject.TextScaled = true
	local constraint = textObject:FindFirstChildWhichIsA("UITextSizeConstraint")
	if constraint == nil then
		constraint = Instance.new("UITextSizeConstraint")
		constraint.Name = TEXT_CONSTRAINT_NAME
		constraint.Parent = textObject
	end
	constraint.MinTextSize = minimum
	constraint.MaxTextSize = maximum
end

local function isPrimaryPress(input: InputObject): boolean
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function bindPressFeedback(button: GuiButton)
	if button:GetAttribute("RepoMobileActionButton") == true then
		return
	end
	button.Active = true
	local scale = findDirectScale(button)
	if scale == nil then
		warn(`[VisualSystem] {button:GetFullName()} is missing authored {SCALE_NAME}`)
		return
	end
	if button:GetAttribute("MissionControlPressBound") == true then
		return
	end
	button:SetAttribute("MissionControlPressBound", true)

	button.InputBegan:Connect(function(input)
		if button:GetAttribute("RepoMobileActionButton") == true then
			return
		end
		if isPrimaryPress(input) then
			playTween(scale, "PressFeedback", PRESS_IN_TWEEN_INFO, {
				Scale = 0.96,
			})
		end
	end)
	button.InputEnded:Connect(function(input)
		if button:GetAttribute("RepoMobileActionButton") == true then
			return
		end
		if isPrimaryPress(input) then
			playTween(scale, "PressFeedback", PRESS_OUT_TWEEN_INFO, {
				Scale = 1,
			})
		end
	end)
	button.MouseLeave:Connect(function()
		if button:GetAttribute("RepoMobileActionButton") == true then
			return
		end
		playTween(scale, "PressFeedback", PRESS_OUT_TWEEN_INFO, {
			Scale = 1,
		})
	end)
end

local function getLayoutTier(viewportSize: Vector2, touchEnabled: boolean): LayoutTier
	if not touchEnabled then
		return "Desktop"
	elseif viewportSize.Y <= 380 then
		return "CompactTouch"
	elseif viewportSize.Y <= 500 then
		return "PhoneTouch"
	else
		return "TabletTouch"
	end
end

function VisualSystem.UpdateProgress(fill: Frame, ratio: number, color: Color3): ()
	local safeRatio = if ratio == ratio then math.clamp(ratio, 0, 1) else 0
	fill.BackgroundColor3 = color
	playTween(fill, "Progress", PROGRESS_TWEEN_INFO, {
		Size = UDim2.fromScale(safeRatio, 1),
	})
end

function VisualSystem.ApplyFoundationPanelStyle(panel: GuiObject): ()
	panel.BackgroundColor3 = FOUNDATION_HUD.BACKGROUND_COLOR
	panel.BackgroundTransparency = FOUNDATION_HUD.PANEL_TRANSPARENCY
	panel.BorderSizePixel = 0
	if panel:IsA("TextLabel") then
		panel.Font = Enum.Font.GothamBold
		panel.TextColor3 = FOUNDATION_HUD.PRIMARY_TEXT_COLOR
	elseif panel:IsA("TextButton") then
		panel.Font = Enum.Font.GothamBold
		panel.TextColor3 = FOUNDATION_HUD.PRIMARY_TEXT_COLOR
	end

	ensureFoundationPanelCorner(panel)
	ensureFoundationPanelStroke(panel)
	-- A UIGradient on a button or label also tints its text/image content.
	-- Controls keep the Foundation frame/noise treatment without darkening it.
	if panel:IsA("Frame") then
		ensureFoundationPanelGradient(panel)
	end

	local decorationZIndex = panel.ZIndex
	raiseAuthoredPanelContent(panel, decorationZIndex + 1)

	local panelFrame = ensureFoundationPanelImage(
		panel,
		`{FOUNDATION_PANEL_STYLE_PREFIX}Frame`,
		FOUNDATION_HUD.ASSETS.PANEL_FRAME,
		FOUNDATION_HUD.ACCENT_COLOR,
		0.12,
		decorationZIndex
	)
	panelFrame.ScaleType = Enum.ScaleType.Slice
	panelFrame.SliceCenter = FOUNDATION_PANEL_FRAME_SLICE_CENTER
	panelFrame.SliceScale = FOUNDATION_PANEL_FRAME_SLICE_SCALE

	local noise = ensureFoundationPanelImage(
		panel,
		`{FOUNDATION_PANEL_STYLE_PREFIX}Noise`,
		FOUNDATION_HUD.ASSETS.TELEMETRY_NOISE,
		FOUNDATION_HUD.PRIMARY_TEXT_COLOR,
		0.96,
		decorationZIndex
	)
	noise.ScaleType = Enum.ScaleType.Tile
	noise.TileSize = UDim2.fromOffset(128, 128)

	ensureFoundationPanelRule(
		panel,
		`{FOUNDATION_PANEL_STYLE_PREFIX}TopRule`,
		Vector2.zero,
		UDim2.fromOffset(10, 0),
		UDim2.fromOffset(38, 1),
		0.12,
		decorationZIndex
	)
	ensureFoundationPanelRule(
		panel,
		`{FOUNDATION_PANEL_STYLE_PREFIX}BottomRule`,
		Vector2.new(1, 1),
		UDim2.new(1, -10, 1, 0),
		UDim2.fromOffset(24, 1),
		0.58,
		decorationZIndex
	)
end

function VisualSystem.CreateMobileImageActionButton(parent: Instance, name: string, image: string): ImageButton
	return MobileActionButton.CreateImage(parent, name, image)
end

function VisualSystem.StyleMobileActionButton(button: GuiButton): ()
	MobileActionButton.Style(button)
end

function VisualSystem.BindMobileActionToJump(button: GuiButton, placement: MobileActionButton.Placement): ()
	MobileActionButton.BindToJump(button, placement)
end

function VisualSystem.SetMobileActionVisible(button: GuiButton, visible: boolean): ()
	MobileActionButton.SetVisible(button, visible)
end

function VisualSystem.SetMobileActionState(
	button: GuiButton,
	enabled: boolean,
	highlighted: boolean,
	state: MobileActionButton.ActionState?
): ()
	MobileActionButton.SetState(button, enabled, highlighted, state)
end

function VisualSystem.SetActionButtonState(
	button: GuiButton,
	enabled: boolean,
	highlighted: boolean,
	state: MobileActionButton.ActionState?
): ()
	MobileActionButton.SetState(button, enabled, highlighted, state)
end

function VisualSystem.SetActionButtonLabel(button: GuiButton, rawLabel: string): ()
	MobileActionButton.SetLabel(button, rawLabel)
end

function VisualSystem.ShowResult(resultOverlay: Frame, resultLabel: TextLabel, state: string?): ()
	if state == nil or state == "" then
		local resultScale = findDirectScale(resultLabel)
		stopTween(resultOverlay, "ResultReveal")
		stopTween(resultLabel, "ResultReveal")
		if resultScale then
			stopTween(resultScale, "ResultReveal")
			resultScale.Scale = 1
		end
		resultOverlay.Visible = false
		resultOverlay.Active = false
		resultOverlay.BackgroundTransparency = 1
		resultLabel.TextTransparency = 0
		return
	end

	local normalizedState = string.lower(state)
	if normalizedState == "won" or normalizedState == "victory" then
		resultLabel.Text = "DAY 100 SURVIVED"
		resultLabel.TextColor3 = GREEN
	elseif normalizedState == "lost" or normalizedState == "defeat" then
		resultLabel.Text = "RUN LOST"
		resultLabel.TextColor3 = RED
	else
		resultLabel.Text = string.upper(state)
		resultLabel.TextColor3 = AMBER
	end

	MoonRuntime.Result(resultOverlay, resultLabel)
	resultOverlay.Visible = true
	resultOverlay.Active = true
	resultOverlay.BackgroundTransparency = 1
	resultLabel.TextTransparency = 1
	local resultScale = findDirectScale(resultLabel)
	if resultScale then
		resultScale.Scale = 0.92
	end

	playTween(resultOverlay, "ResultReveal", RESULT_TWEEN_INFO, {
		BackgroundTransparency = 0.08,
	})
	playTween(resultLabel, "ResultReveal", RESULT_TWEEN_INFO, {
		TextTransparency = 0,
	})
	if resultScale then
		playTween(resultScale, "ResultReveal", RESULT_TWEEN_INFO, {
			Scale = 1,
		})
	end
end

function VisualSystem.UpdateLayout(gameHUD: ScreenGui, viewportSize: Vector2, touchEnabled: boolean): ()
	local tier = getLayoutTier(viewportSize, touchEnabled)
	gameHUD:SetAttribute("MissionControlLayout", tier)

	local slotSize = 58
	local slotSpacing = 6
	local hotbarBottom = 24
	local actionWidth = 116
	local actionHeight = 52
	local actionGap = 4
	local actionRight = 24
	local resultTextSize = 40
	local generatorPanelSize = Vector2.new(248, 86)
	local referenceSize = GameConfig.HUD.DESKTOP_UI_REFERENCE_SIZE

	if tier == "CompactTouch" then
		referenceSize = Vector2.new(667, 375)
		slotSize = 52
		slotSpacing = 4
		hotbarBottom = 8
		actionWidth = 96
		actionHeight = 44
		actionRight = 16
		resultTextSize = 26
		generatorPanelSize = Vector2.new(200, 68)
	elseif tier == "PhoneTouch" then
		referenceSize = Vector2.new(844, 390)
		slotSize = 56
		slotSpacing = 4
		hotbarBottom = 12
		actionWidth = 96
		actionHeight = 44
		actionRight = 20
		resultTextSize = 30
		generatorPanelSize = Vector2.new(220, 76)
	elseif tier == "TabletTouch" then
		referenceSize = Vector2.new(1024, 768)
		slotSize = 64
		slotSpacing = 6
		hotbarBottom = 20
		actionWidth = 136
		actionHeight = 64
		actionRight = 28
		resultTextSize = 38
	end

	local spectateButtonSize = if touchEnabled then slotSize else 48
	local spectateWidth = slotSize * 5 + slotSpacing * 4

	local touchComponentScale = if tier == "TabletTouch" then TABLET_COMPONENT_SCALE else 1
	local hotbarSizeScale = if tier == "Desktop" then DESKTOP_HOTBAR_SIZE_SCALE else touchComponentScale

	slotSize *= hotbarSizeScale
	slotSpacing *= hotbarSizeScale

	local safeViewport = Vector2.new(math.max(viewportSize.X, 1), math.max(viewportSize.Y, 1))
	local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
	local fallbackCanvasSize = safeViewport - topLeftInset - bottomRightInset
	local absoluteCanvasSize = gameHUD.AbsoluteSize
	local canvasSize = if absoluteCanvasSize.X > 0 and absoluteCanvasSize.Y > 0
		then absoluteCanvasSize
		else fallbackCanvasSize
	local safeCanvas = Vector2.new(math.max(canvasSize.X, 1), math.max(canvasSize.Y, 1))
	local fitScale = math.min(safeViewport.X / referenceSize.X, safeViewport.Y / referenceSize.Y)
	if touchEnabled then
		fitScale = math.max(fitScale, MIN_TOUCH_TARGET_SIZE / math.min(slotSize, actionHeight))
	end
	local contentScale = if tier == "Desktop" then ResponsiveUIRules.GetDesktopContentScale(safeViewport) else fitScale
	local primaryHudScale = if tier == "Desktop"
		then ResponsiveUIRules.GetDesktopPrimaryHudScale(safeViewport)
		else contentScale
	gameHUD:SetAttribute("MissionControlScaleFactor", contentScale)
	gameHUD:SetAttribute("MissionControlPrimaryHudScaleFactor", primaryHudScale)

	local function screenX(designPixels: number): number
		return designPixels * contentScale / safeCanvas.X
	end
	local function screenY(designPixels: number): number
		return designPixels * contentScale / safeCanvas.Y
	end
	local function screenSize(width: number, height: number): UDim2
		return UDim2.fromScale(screenX(width), screenY(height))
	end
	local function primaryPanelSize(size: Vector2): UDim2
		return UDim2.fromScale(size.X * primaryHudScale / safeCanvas.X, size.Y * primaryHudScale / safeCanvas.Y)
	end
	local function textSize(baseSize: number, minimum: number): number
		return math.max(minimum, math.floor(baseSize * contentScale + 0.5))
	end

	local generatorPanel = findDirectFrame(gameHUD, "GeneratorPanel")
	if generatorPanel then
		generatorPanel.AnchorPoint = Vector2.new(1, 0)
		generatorPanel.Position = UDim2.fromScale(1 - 16 / safeCanvas.X, generatorPanel.Position.Y.Scale)
		generatorPanel.Size = primaryPanelSize(generatorPanelSize)
	end

	local usePhoneActionShelf = tier == "CompactTouch" or tier == "PhoneTouch"
	local controlsWidth = actionWidth * 2 + actionGap
	local controlsHeight = actionHeight
	local controlsRight = actionRight + 32
	local controlsBottom = if usePhoneActionShelf then hotbarBottom + slotSize + 8 else actionHeight + actionGap
	local dragControls = findDirectFrame(gameHUD, "DragControls")
	if dragControls and dragControls:GetAttribute("LunarControls") ~= true then
		-- Phones keep the contextual shelf above the hotbar, leaving the right-middle
		-- viewport clear for camera swipes and Roblox's jump control.
		local secondaryButtonWidth = actionWidth / controlsWidth
		local primaryButtonX = (actionWidth + actionGap) / controlsWidth
		dragControls.AnchorPoint = if usePhoneActionShelf then Vector2.new(0.5, 1) else Vector2.new(1, 1)
		dragControls.Position = if usePhoneActionShelf
			then UDim2.fromScale(0.5, 1 - screenY(controlsBottom))
			else UDim2.fromScale(1 - screenX(controlsRight), 1 - screenY(controlsBottom))
		dragControls.Size = screenSize(controlsWidth, controlsHeight)

		local storeButton = findDirectGuiButton(dragControls, "StoreButton")
		if storeButton then
			storeButton.Position = UDim2.fromScale(0, 0)
			storeButton.Size = UDim2.fromScale(secondaryButtonWidth, 1)
			if storeButton:IsA("TextButton") then
				storeButton.TextSize = textSize(13, 11)
				ensureScaledText(storeButton, 10, textSize(13, 11))
			end
		end

		local eatButton = findDirectGuiButton(dragControls, "EatButton")
		if eatButton then
			eatButton.Position = UDim2.fromScale(0, 0)
			eatButton.Size = UDim2.fromScale(secondaryButtonWidth, 1)
			if eatButton:IsA("TextButton") then
				eatButton.TextSize = textSize(13, 11)
				ensureScaledText(eatButton, 10, textSize(13, 11))
			end
		end

		local dropButton = findDirectGuiButton(dragControls, "DropButton")
		if dropButton then
			dropButton.Position = UDim2.fromScale(0, 0)
			dropButton.Size = UDim2.fromScale(secondaryButtonWidth, 1)
			if dropButton:IsA("TextButton") then
				dropButton.TextSize = textSize(13, 11)
				ensureScaledText(dropButton, 10, textSize(13, 11))
			end
		end

		local dropLastButton = findDirectGuiButton(dragControls, "DropLastButton")
		if dropLastButton then
			dropLastButton.Position = UDim2.fromScale(0, 0)
			dropLastButton.Size = UDim2.fromScale(secondaryButtonWidth, 1)
			if dropLastButton:IsA("TextButton") then
				dropLastButton.TextSize = textSize(13, 11)
				ensureScaledText(dropLastButton, 10, textSize(13, 11))
			end
		end

		for _, actionButtonName in { "MineButton", "SwingButton", GameConfig.RANGED_WEAPONS.MOBILE_BUTTON_NAME } do
			local actionButton = findDirectGuiButton(dragControls, actionButtonName)
			if actionButton then
				actionButton.Position = UDim2.fromScale(primaryButtonX, 0)
				actionButton.Size = UDim2.fromScale(secondaryButtonWidth, 1)
				if actionButton:IsA("TextButton") then
					actionButton.TextSize = textSize(13, 11)
					ensureScaledText(actionButton, 10, textSize(13, 11))
				end
			end
		end
	end

	local spectateControls = findDirectFrame(gameHUD, "SpectateControls")
	if spectateControls then
		local spectateHeight = spectateButtonSize
		local spectateGap = 4
		local spectateBottom = hotbarBottom + slotSize + 8
		spectateControls.AnchorPoint = Vector2.new(0.5, 1)
		spectateControls.Position = UDim2.fromScale(0.5, 1 - screenY(spectateBottom))
		spectateControls.Size = screenSize(spectateWidth, spectateHeight)

		local previousButton = findDirectGuiButton(spectateControls, "PrevButton")
		if previousButton then
			previousButton.Position = UDim2.fromScale(0, 0)
			previousButton.Size = UDim2.fromScale(spectateButtonSize / spectateWidth, 1)
			if previousButton:IsA("TextButton") then
				previousButton.TextSize = textSize(13, 11)
				ensureScaledText(previousButton, 10, textSize(13, 11))
			end
		end

		local nextButton = findDirectGuiButton(spectateControls, "NextButton")
		if nextButton then
			nextButton.Position = UDim2.fromScale(1 - spectateButtonSize / spectateWidth, 0)
			nextButton.Size = UDim2.fromScale(spectateButtonSize / spectateWidth, 1)
			if nextButton:IsA("TextButton") then
				nextButton.TextSize = textSize(13, 11)
				ensureScaledText(nextButton, 10, textSize(13, 11))
			end
		end

		local targetLabel = findDirectTextLabel(spectateControls, "TargetLabel")
		if targetLabel then
			targetLabel.Position = UDim2.fromScale((spectateButtonSize + spectateGap) / spectateWidth, 0)
			targetLabel.Size =
				UDim2.fromScale((spectateWidth - spectateButtonSize * 2 - spectateGap * 2) / spectateWidth, 1)
			targetLabel.TextSize = textSize(if tier == "CompactTouch" then 12 else 14, 11)
			ensureScaledText(targetLabel, 10, textSize(if tier == "CompactTouch" then 12 else 14, 11))
		end
	end

	local resultOverlay = findDirectFrame(gameHUD, "ResultOverlay")
	if resultOverlay then
		resultOverlay.AnchorPoint = Vector2.zero
		resultOverlay.Position = UDim2.fromScale(0, 0)
		resultOverlay.Size = UDim2.fromScale(1, 1)

		local resultLabel = findDirectTextLabel(resultOverlay, "ResultLabel")
		if resultLabel then
			resultLabel.AnchorPoint = Vector2.new(0.5, 0.5)
			resultLabel.Position = UDim2.fromScale(0.5, 0.5)
			resultLabel.Size =
				UDim2.fromScale(if touchEnabled then 0.84 else 0.68, screenY(if touchEnabled then 96 else 120))
			resultLabel.TextSize = textSize(resultTextSize, if touchEnabled then 24 else 28)
			ensureScaledText(resultLabel, if touchEnabled then 20 else 24, textSize(resultTextSize, 28))
			MoonRuntime.Result(resultOverlay, resultLabel)
		end
	end

	local revisionAttributeName = GameConfig.HUD.LAYOUT_REVISION_ATTRIBUTE_NAME
	LunarControls.Layout(gameHUD)
	local currentRevision = gameHUD:GetAttribute(revisionAttributeName)
	gameHUD:SetAttribute(revisionAttributeName, if type(currentRevision) == "number" then currentRevision + 1 else 1)
	if spectateControls then
		MoonRuntime.Spectate(spectateControls)
	end
end

function VisualSystem.ApplyGameHUD(gameHUD: ScreenGui): ()
	local dragControls = findDirectFrame(gameHUD, "DragControls")
	if dragControls then
		local storeButton = findDirectGuiButton(dragControls, "StoreButton")
		if storeButton then
			bindPressFeedback(storeButton)
		end
		local eatButton = findDirectGuiButton(dragControls, "EatButton")
		if eatButton then
			bindPressFeedback(eatButton)
		end
		local dropButton = findDirectGuiButton(dragControls, "DropButton")
		if dropButton then
			bindPressFeedback(dropButton)
		end
		local dropLastButton = findDirectGuiButton(dragControls, "DropLastButton")
		if dropLastButton then
			bindPressFeedback(dropLastButton)
		end
		for _, actionButtonName in { "MineButton", "SwingButton", GameConfig.RANGED_WEAPONS.MOBILE_BUTTON_NAME } do
			local actionButton = findDirectGuiButton(dragControls, actionButtonName)
			if actionButton then
				bindPressFeedback(actionButton)
			end
		end
	end

	local spectateControls = findDirectFrame(gameHUD, "SpectateControls")
	if spectateControls then
		local previousButton = findDirectGuiButton(spectateControls, "PrevButton")
		if previousButton then
			bindPressFeedback(previousButton)
		end
		local nextButton = findDirectGuiButton(spectateControls, "NextButton")
		if nextButton then
			bindPressFeedback(nextButton)
		end
	end
end

function VisualSystem.BindPressFeedback(button: GuiButton): ()
	bindPressFeedback(button)
end

return VisualSystem
