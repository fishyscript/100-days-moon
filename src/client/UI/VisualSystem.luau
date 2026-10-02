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

export type FoundationPanelFadeTarget = {
	instance: Frame | ImageLabel,
	baseTransparency: number,
}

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
local DAMAGE_FLASH_IN_TWEEN_INFO =
	TweenInfo.new(GameConfig.HUD.DAMAGE_FLASH_IN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local DAMAGE_FLASH_OUT_TWEEN_INFO =
	TweenInfo.new(GameConfig.HUD.DAMAGE_FLASH_OUT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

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

local function findDirectTextConstraint(parent: Instance): UITextSizeConstraint?
	local child = parent:FindFirstChild(TEXT_CONSTRAINT_NAME)
	if child and child:IsA("UITextSizeConstraint") then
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

local function ensureScaledDescendantText(root: Instance, minimum: number, maximum: number)
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("TextLabel") or descendant:IsA("TextButton") then
			ensureScaledText(descendant, minimum, maximum)
		end
	end
end

local function findDirectListLayout(parent: Instance): UIListLayout?
	local child = parent:FindFirstChild(LAYOUT_NAME)
	if child and child:IsA("UIListLayout") then
		return child
	end
	return nil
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

function VisualSystem.GetFoundationPanelFadeTargets(panel: GuiObject): { FoundationPanelFadeTarget }
	local targets: { FoundationPanelFadeTarget } = {}
	for _, child in panel:GetChildren() do
		if not isFoundationPanelStyleInstance(child) then
			continue
		end
		if child:IsA("ImageLabel") then
			table.insert(targets, {
				instance = child,
				baseTransparency = child.ImageTransparency,
			})
		elseif child:IsA("Frame") then
			table.insert(targets, {
				instance = child,
				baseTransparency = child.BackgroundTransparency,
			})
		end
	end
	return targets
end

function VisualSystem.SetHungerWarning(warning: TextLabel, visible: boolean, starving: boolean): ()
	MoonRuntime.Warning(warning, visible, starving, false)
end

function VisualSystem.SetOxygenWarning(warning: TextLabel, visible: boolean, depleted: boolean): ()
	MoonRuntime.Warning(warning, visible, depleted, true)
end

function VisualSystem.SetSprintButtonState(button: GuiButton, available: boolean, sprinting: boolean): ()
	MobileActionButton.SetState(button, available, sprinting)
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

function VisualSystem.SetMobileActionState(button: GuiButton, enabled: boolean, highlighted: boolean): ()
	MobileActionButton.SetState(button, enabled, highlighted)
end

function VisualSystem.FlashDamage(damageFlash: CanvasGroup): ()
	local revisionValue = damageFlash:GetAttribute("MissionControlFlashRevision")
	local revision = if type(revisionValue) == "number" then revisionValue + 1 else 1
	damageFlash:SetAttribute("MissionControlFlashRevision", revision)
	damageFlash.Visible = true
	damageFlash.GroupTransparency = 1
	playTween(damageFlash, "DamageFlash", DAMAGE_FLASH_IN_TWEEN_INFO, {
		GroupTransparency = 0,
	})

	task.delay(DAMAGE_FLASH_IN_TWEEN_INFO.Time, function()
		if damageFlash:GetAttribute("MissionControlFlashRevision") ~= revision then
			return
		end
		playTween(damageFlash, "DamageFlash", DAMAGE_FLASH_OUT_TWEEN_INFO, {
			GroupTransparency = 1,
		})
	end)
end

function VisualSystem.SetHotbarSlotState(button: GuiButton, occupied: boolean, selected: boolean): ()
	LunarControls.StyleSlot(button, occupied, selected)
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
	local sackPromptWidth = 440
	local sackPromptHeight = 54
	local sackPromptLeft = 32
	local sackPromptTextSize = 18
	local sackPromptGap = 8
	local hungerWarningWidth = 430
	local hungerWarningHeight = 56
	local hungerWarningTextSize = 22
	local hungerWarningY = 0.62
	local resultTextSize = 40
	local dayPanelSize = Vector2.new(136, 40)
	local generatorPanelSize = Vector2.new(248, 86)
	local statusSize = Vector2.new(420, 287)
	local referenceSize = GameConfig.HUD.DESKTOP_UI_REFERENCE_SIZE

	if tier == "CompactTouch" then
		referenceSize = Vector2.new(667, 375)
		slotSize = 52
		slotSpacing = 4
		hotbarBottom = 8
		actionWidth = 96
		actionHeight = 44
		actionRight = 16
		sackPromptWidth = 360
		sackPromptHeight = 48
		sackPromptLeft = 16
		sackPromptTextSize = 14
		hungerWarningWidth = 300
		hungerWarningHeight = 40
		hungerWarningTextSize = 15
		hungerWarningY = 0.66
		resultTextSize = 26
		dayPanelSize = Vector2.new(128, 38)
		generatorPanelSize = Vector2.new(200, 68)
		statusSize = Vector2.new(325, 222)
	elseif tier == "PhoneTouch" then
		referenceSize = Vector2.new(844, 390)
		slotSize = 56
		slotSpacing = 4
		hotbarBottom = 12
		actionWidth = 96
		actionHeight = 44
		actionRight = 20
		sackPromptWidth = 390
		sackPromptHeight = 50
		sackPromptLeft = 20
		sackPromptTextSize = 15
		hungerWarningWidth = 330
		hungerWarningHeight = 44
		hungerWarningTextSize = 17
		hungerWarningY = 0.66
		resultTextSize = 30
		dayPanelSize = Vector2.new(136, 40)
		generatorPanelSize = Vector2.new(220, 76)
		statusSize = Vector2.new(350, 239)
	elseif tier == "TabletTouch" then
		referenceSize = Vector2.new(1024, 768)
		slotSize = 64
		slotSpacing = 6
		hotbarBottom = 20
		actionWidth = 136
		actionHeight = 64
		actionRight = 28
		sackPromptWidth = 420
		sackPromptHeight = 54
		sackPromptLeft = 28
		sackPromptTextSize = 17
		hungerWarningWidth = 400
		hungerWarningHeight = 50
		hungerWarningTextSize = 20
		hungerWarningY = 0.64
		resultTextSize = 38
		statusSize = Vector2.new(400, 273)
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
	local function hotbarScreenY(designPixels: number): number
		return designPixels * fitScale / safeCanvas.Y
	end
	local function hotbarScreenSize(width: number, height: number): UDim2
		return UDim2.fromScale(width * fitScale / safeCanvas.X, height * fitScale / safeCanvas.Y)
	end
	local function primaryPanelSize(size: Vector2): UDim2
		return UDim2.fromScale(size.X * primaryHudScale / safeCanvas.X, size.Y * primaryHudScale / safeCanvas.Y)
	end
	local function textSize(baseSize: number, minimum: number): number
		return math.max(minimum, math.floor(baseSize * contentScale + 0.5))
	end
	local function hotbarTextSize(baseSize: number, minimum: number): number
		return math.max(minimum, math.floor(baseSize * fitScale + 0.5))
	end
	local function contentTextMaximum(baseSize: number): number
		return if tier == "Desktop" then math.floor(baseSize * contentScale + 0.5) else baseSize
	end
	local function primaryHudTextMaximum(baseSize: number): number
		return if tier == "Desktop" then math.floor(baseSize * primaryHudScale + 0.5) else baseSize
	end

	for _, promptName in { "SackStorePrompt", "EatPrompt" } do
		local prompt = findDirectTextLabel(gameHUD, promptName)
		if prompt then
			local verticalOffset = if promptName == "EatPrompt" then screenY(sackPromptHeight + sackPromptGap) else 0
			prompt.AnchorPoint = Vector2.new(0, 0.5)
			prompt.Position = UDim2.fromScale(screenX(sackPromptLeft), 0.5 + verticalOffset)
			prompt.Size = screenSize(sackPromptWidth, sackPromptHeight)
			prompt.TextSize = textSize(sackPromptTextSize, 14)
			ensureScaledText(prompt, 12, textSize(sackPromptTextSize, 14))
		end
	end

	local hungerWarning = findDirectTextLabel(gameHUD, "HungerWarning")
	if hungerWarning then
		hungerWarning.AnchorPoint = Vector2.new(0.5, 0.5)
		hungerWarning.Position = UDim2.fromScale(0.5, hungerWarningY)
		hungerWarning.Size = screenSize(hungerWarningWidth, hungerWarningHeight)
		hungerWarning.TextSize = textSize(hungerWarningTextSize, 14)
		ensureScaledText(hungerWarning, 13, textSize(hungerWarningTextSize, 14))
	end

	local dayPanel = findDirectFrame(gameHUD, "DayPanel")
	if dayPanel then
		dayPanel.AnchorPoint = Vector2.new(0.5, 0)
		dayPanel.Position = UDim2.fromScale(0.5, dayPanel.Position.Y.Scale)
		dayPanel.Size = primaryPanelSize(
			if dayPanel:GetAttribute("LunarHUDStyle") then GameConfig.HUD.LUNAR_STYLE.DAY_SIZE_PIXELS else dayPanelSize
		)
		ensureScaledDescendantText(dayPanel, 9, primaryHudTextMaximum(24))
		local dayValue = findDirectTextLabel(dayPanel, "DayValue")
		if dayValue then
			ensureScaledText(dayValue, 12, primaryHudTextMaximum(GameConfig.HUD.DAY_PANEL_TEXT_MAX_SIZE))
		end
	end

	local generatorPanel = findDirectFrame(gameHUD, "GeneratorPanel")
	if generatorPanel then
		generatorPanel.AnchorPoint = Vector2.new(1, 0)
		generatorPanel.Position = UDim2.fromScale(1 - 16 / safeCanvas.X, generatorPanel.Position.Y.Scale)
		generatorPanel.Size = primaryPanelSize(generatorPanelSize)
	end

	local status = findDirectFrame(gameHUD, "Status")
	if status then
		if status:GetAttribute("LunarHUDStyle") then
			status.Size = primaryPanelSize(
				if touchEnabled
					then GameConfig.HUD.LUNAR_STYLE.VITALS_TOUCH_SIZE_PIXELS
					else GameConfig.HUD.LUNAR_STYLE.VITALS_SIZE_PIXELS
			)
		else
			status.Size = primaryPanelSize(statusSize)
			ensureScaledDescendantText(status, 8, primaryHudTextMaximum(30))
		end
	end

	local hotbar = findDirectFrame(gameHUD, "Hotbar")
	local hotbarWidth = slotSize * 5 + slotSpacing * 4
	if hotbar then
		hotbar.AnchorPoint = Vector2.new(0.5, 1)
		if hotbar:GetAttribute("HelmetVisorOwnsPosition") ~= true then
			hotbar.Position = UDim2.fromScale(0.5, 1 - hotbarScreenY(hotbarBottom))
		end
		hotbar.Size = hotbarScreenSize(hotbarWidth, slotSize)

		local layout = findDirectListLayout(hotbar)
		if layout then
			layout.FillDirection = Enum.FillDirection.Horizontal
			layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
			layout.VerticalAlignment = Enum.VerticalAlignment.Center
			layout.SortOrder = Enum.SortOrder.LayoutOrder
			layout.Padding = UDim.new(slotSpacing / hotbarWidth, 0)
		end

		for slot = 1, 5 do
			local button = findDirectGuiButton(hotbar, `Slot{slot}`)
			if button then
				button.Size = UDim2.fromScale(slotSize / hotbarWidth, 1)
				button.LayoutOrder = slot

				local slotNumber = findDirectTextLabel(button, "SlotNumber")
				if slotNumber then
					slotNumber.Position = UDim2.fromScale(0.08, 0.06)
					slotNumber.Size = UDim2.fromScale(0.3, 0.28)
					local numberTextSize = if tier == "CompactTouch" then 15 elseif tier == "TabletTouch" then 17 else 16
					slotNumber.TextSize = hotbarTextSize(numberTextSize, 13)
					ensureScaledText(slotNumber, 9, hotbarTextSize(numberTextSize, 13))
				end

				local itemName = findDirectTextLabel(button, "ItemName")
				if itemName then
					local itemPadding = 4 * hotbarSizeScale
					local itemTop = (if tier == "CompactTouch" then 16 elseif tier == "TabletTouch" then 20 else 18)
						* hotbarSizeScale
					itemName.Position = UDim2.fromScale(itemPadding / slotSize, itemTop / slotSize)
					itemName.Size = UDim2.fromScale(
						(slotSize - itemPadding * 2) / slotSize,
						(slotSize - itemTop - itemPadding) / slotSize
					)
					local textConstraint = findDirectTextConstraint(itemName)
					if textConstraint then
						textConstraint.MinTextSize = 8
						textConstraint.MaxTextSize = if tier == "TabletTouch" then 13 else 12
					end
					ensureScaledText(itemName, 8, if tier == "TabletTouch" then 13 else 12)
				end
			end
		end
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
	LunarControls.Layout(gameHUD, viewportSize, touchEnabled)
	local currentRevision = gameHUD:GetAttribute(revisionAttributeName)
	gameHUD:SetAttribute(revisionAttributeName, if type(currentRevision) == "number" then currentRevision + 1 else 1)
	if hungerWarning then
		MoonRuntime.WarningLayout(hungerWarning, viewportSize, false)
	end
	local oxygenWarning = gameHUD:FindFirstChild(GameConfig.HUD.OXYGEN_WARNING.NAME)
	if oxygenWarning and oxygenWarning:IsA("TextLabel") then
		MoonRuntime.WarningLayout(oxygenWarning, viewportSize, true)
	end
	if spectateControls then
		MoonRuntime.Spectate(spectateControls)
	end
end

function VisualSystem.ApplyGameHUD(gameHUD: ScreenGui): ()
	local hotbar = findDirectFrame(gameHUD, "Hotbar")
	if hotbar then
		for slot = 1, 5 do
			local button = findDirectGuiButton(hotbar, `Slot{slot}`)
			if button then
				bindPressFeedback(button)
				local occupiedAttribute = button:GetAttribute("Occupied")
				local selectedAttribute = button:GetAttribute("Selected")
				local itemName = findDirectTextLabel(button, "ItemName")
				local occupied = if type(occupiedAttribute) == "boolean"
					then occupiedAttribute
					else itemName ~= nil and itemName.Text ~= ""
				VisualSystem.SetHotbarSlotState(button, occupied, selectedAttribute == true)
			end
		end
	end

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
