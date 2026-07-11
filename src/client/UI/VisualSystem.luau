--!strict

local TweenService = game:GetService("TweenService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

type LayoutTier = "CompactTouch" | "PhoneTouch" | "TabletTouch" | "Desktop"
type TweenBucket = { [string]: Tween }

local VisualSystem = {}

local DARK = Color3.fromRGB(7, 11, 18)
local SURFACE = Color3.fromRGB(19, 28, 39)
local MUTED = Color3.fromRGB(170, 179, 190)
local WHITE = Color3.fromRGB(244, 247, 250)
local CYAN = Color3.fromRGB(82, 221, 227)
local BLUE = Color3.fromRGB(75, 178, 255)
local AMBER = Color3.fromRGB(255, 200, 87)
local RED = Color3.fromRGB(226, 80, 80)
local GREEN = Color3.fromRGB(116, 236, 168)

local SCALE_NAME = "MissionControlScale"
local STROKE_NAME = "MissionControlStroke"
local TEXT_CONSTRAINT_NAME = "MissionControlTextConstraint"
local LAYOUT_NAME = "MissionControlLayout"
local MIN_TOUCH_TARGET_SIZE = 44
local DESKTOP_TELEMETRY_SIZE_SCALE = 1.5693245
local DESKTOP_TELEMETRY_TOP_SCALE = 1.391645
local DESKTOP_DAY_TEXT_SCALE = 26 / 15
local DESKTOP_OXYGEN_SIZE_SCALE = 1.6501087
local DESKTOP_OXYGEN_TEXT_SCALE = 30 / 13
local DESKTOP_HOTBAR_SIZE_SCALE = 1.5277274
local TABLET_COMPONENT_SCALE = 1.05

local PROGRESS_TWEEN_INFO = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local STATE_TWEEN_INFO = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RESULT_TWEEN_INFO = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local PRESS_IN_TWEEN_INFO = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PRESS_OUT_TWEEN_INFO = TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CRITICAL_PULSE_TWEEN_INFO = TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local DAMAGE_FLASH_IN_TWEEN_INFO =
	TweenInfo.new(GameConfig.HUD.DAMAGE_FLASH_IN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local DAMAGE_FLASH_OUT_TWEEN_INFO =
	TweenInfo.new(GameConfig.HUD.DAMAGE_FLASH_OUT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local activeTweens: { [Instance]: TweenBucket } = {}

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

local function findDirectStroke(parent: Instance): UIStroke?
	local child = parent:FindFirstChild(STROKE_NAME)
	if child and child:IsA("UIStroke") then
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
		if isPrimaryPress(input) then
			playTween(scale, "PressFeedback", PRESS_IN_TWEEN_INFO, {
				Scale = 0.96,
			})
		end
	end)
	button.InputEnded:Connect(function(input)
		if isPrimaryPress(input) then
			playTween(scale, "PressFeedback", PRESS_OUT_TWEEN_INFO, {
				Scale = 1,
			})
		end
	end)
	button.MouseLeave:Connect(function()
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

function VisualSystem.UpdateOxygenState(oxygenBar: GuiObject, critical: boolean): ()
	local wasCritical = oxygenBar:GetAttribute("MissionControlCritical") == true
	oxygenBar:SetAttribute("MissionControlCritical", critical)
	local targetColor = if critical then RED else CYAN

	local stroke = findDirectStroke(oxygenBar)
	if stroke then
		stroke.Thickness = if critical then 2 else 1
		if critical then
			local bucket = activeTweens[stroke]
			if not wasCritical or not (bucket and bucket.OxygenPulse) then
				stopTween(stroke, "OxygenState")
				stroke.Color = targetColor
				stroke.Transparency = 0.12
				playTween(stroke, "OxygenPulse", CRITICAL_PULSE_TWEEN_INFO, {
					Transparency = 0.5,
				})
			end
		else
			stopTween(stroke, "OxygenPulse")
			playTween(stroke, "OxygenState", STATE_TWEEN_INFO, {
				Color = targetColor,
				Transparency = 0.48,
			})
		end
	end

	local fill = findDirectFrame(oxygenBar, "Fill")
	if fill then
		playTween(fill, "OxygenState", STATE_TWEEN_INFO, {
			BackgroundColor3 = targetColor,
		})
	end

	local label = findDirectTextLabel(oxygenBar, "OxygenLabel")
	if label then
		label.TextStrokeColor3 = targetColor
		playTween(label, "OxygenState", STATE_TWEEN_INFO, {
			TextColor3 = WHITE,
			TextStrokeTransparency = if critical then 0.44 else 0.74,
		})
	end
end

function VisualSystem.UpdateVitalState(
	vitalBar: GuiObject,
	labelName: string,
	ratio: number,
	normalColor: Color3,
	critical: boolean
): ()
	local targetColor = if critical then RED else normalColor
	local wasCritical = vitalBar:GetAttribute("MissionControlCritical") == true
	vitalBar:SetAttribute("MissionControlCritical", critical)

	local fill = findDirectFrame(vitalBar, "Fill")
	if fill then
		VisualSystem.UpdateProgress(fill, ratio, targetColor)
	end

	local stroke = findDirectStroke(vitalBar)
	if stroke then
		stroke.Thickness = if critical then 2 else 1
		if critical then
			local bucket = activeTweens[stroke]
			if not wasCritical or not (bucket and bucket.VitalPulse) then
				stopTween(stroke, "VitalState")
				stroke.Color = targetColor
				stroke.Transparency = 0.12
				playTween(stroke, "VitalPulse", CRITICAL_PULSE_TWEEN_INFO, {
					Transparency = 0.5,
				})
			end
		else
			stopTween(stroke, "VitalPulse")
			playTween(stroke, "VitalState", STATE_TWEEN_INFO, {
				Color = targetColor,
				Transparency = 0.48,
			})
		end
	end

	local label = findDirectTextLabel(vitalBar, labelName)
	if label then
		label.TextStrokeColor3 = targetColor
		playTween(label, "VitalState", STATE_TWEEN_INFO, {
			TextColor3 = WHITE,
			TextStrokeTransparency = if critical then 0.44 else 0.74,
		})
	end
end

function VisualSystem.SetHungerWarning(warning: TextLabel, visible: boolean, starving: boolean): ()
	local wasVisible = warning:GetAttribute("MissionControlWarningVisible") == true
	local wasStarving = warning:GetAttribute("MissionControlStarving") == true
	warning:SetAttribute("MissionControlWarningVisible", visible)
	warning:SetAttribute("MissionControlStarving", starving)
	warning.Text = if starving then "YOU ARE STARVING" else "YOU ARE HUNGRY"

	if visible == wasVisible and starving == wasStarving then
		return
	end

	local scale = findDirectScale(warning)
	if visible then
		warning.Visible = true
		if not wasVisible then
			warning.BackgroundTransparency = 1
			warning.TextTransparency = 1
			warning.TextStrokeTransparency = 1
			if scale then
				scale.Scale = 0.96
			end
		end
		playTween(warning, "HungerWarning", STATE_TWEEN_INFO, {
			BackgroundTransparency = 0.08,
			TextTransparency = 0,
			TextStrokeTransparency = 0.5,
		})
		if scale then
			playTween(scale, "HungerWarning", STATE_TWEEN_INFO, {
				Scale = 1,
			})
		end
		return
	end

	playTween(warning, "HungerWarning", STATE_TWEEN_INFO, {
		BackgroundTransparency = 1,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	if scale then
		playTween(scale, "HungerWarning", STATE_TWEEN_INFO, {
			Scale = 0.98,
		})
	end
	task.delay(STATE_TWEEN_INFO.Time, function()
		if warning:GetAttribute("MissionControlWarningVisible") ~= true then
			warning.Visible = false
		end
	end)
end

function VisualSystem.SetSprintButtonState(button: GuiButton, available: boolean, sprinting: boolean): ()
	button.Active = available
	button.Selectable = available
	button.AutoButtonColor = false
	button:SetAttribute("Selected", sprinting)

	playTween(button, "SprintState", STATE_TWEEN_INFO, {
		BackgroundColor3 = if sprinting then BLUE elseif available then SURFACE else DARK,
		BackgroundTransparency = if sprinting then 0.12 elseif available then 0.04 else 0.28,
	})

	local stroke = findDirectStroke(button)
	if stroke then
		stroke.Color = if sprinting then CYAN elseif available then MUTED else RED
		stroke.Transparency = if sprinting then 0.08 elseif available then 0.58 else 0.7
		stroke.Thickness = if sprinting then 2 else 1
	end

	if button:IsA("TextButton") then
		button.Text = if not available then "HUNGRY" elseif sprinting then "SPRINT ON" else "SPRINT"
		button.TextColor3 = if available then WHITE else MUTED
	end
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

function VisualSystem.UpdateGeneratorState(shieldPanel: GuiObject, active: boolean, fuelRatio: number): ()
	shieldPanel:SetAttribute("MissionControlGeneratorActive", active)
	local safeFuelRatio = if fuelRatio == fuelRatio then math.clamp(fuelRatio, 0, 1) else 0
	local targetColor = if not active then RED elseif safeFuelRatio <= 0.25 then AMBER else BLUE

	local panelStroke = findDirectStroke(shieldPanel)
	if panelStroke then
		playTween(panelStroke, "GeneratorState", STATE_TWEEN_INFO, {
			Color = targetColor,
			Transparency = if active then 0.42 else 0.18,
		})
	end

	local levelLabel = findDirectTextLabel(shieldPanel, "LevelLabel")
	if levelLabel then
		playTween(levelLabel, "GeneratorState", STATE_TWEEN_INFO, {
			TextColor3 = if active then WHITE else AMBER,
		})
	end

	local fuelBar = findDirectFrame(shieldPanel, "FuelBar")
	if not fuelBar then
		return
	end

	local barStroke = findDirectStroke(fuelBar)
	if barStroke then
		playTween(barStroke, "GeneratorState", STATE_TWEEN_INFO, {
			Color = targetColor,
			Transparency = if active then 0.5 else 0.22,
		})
	end

	local fill = findDirectFrame(fuelBar, "Fill")
	if fill then
		VisualSystem.UpdateProgress(fill, safeFuelRatio, targetColor)
	end
end

function VisualSystem.SetHotbarSlotState(button: GuiButton, occupied: boolean, selected: boolean): ()
	local isSelected = occupied and selected
	button:SetAttribute("Occupied", occupied)
	button:SetAttribute("Selected", isSelected)
	button.AutoButtonColor = occupied
	button.Selectable = occupied

	local backgroundColor = if isSelected then BLUE elseif occupied then SURFACE else DARK
	local backgroundTransparency = if isSelected then 0.12 elseif occupied then 0.04 else 0.3
	playTween(button, "HotbarState", STATE_TWEEN_INFO, {
		BackgroundColor3 = backgroundColor,
		BackgroundTransparency = backgroundTransparency,
	})

	local stroke = findDirectStroke(button)
	if stroke then
		stroke.Color = if isSelected then CYAN else MUTED
		stroke.Transparency = if isSelected then 0.08 elseif occupied then 0.58 else 0.78
		stroke.Thickness = if isSelected then 2 else 1
		stroke.Enabled = true
	end

	for _, indicatorName in { "HotbarSelection", "Selected", "Selection", "Equipped" } do
		local indicator = button:FindFirstChild(indicatorName)
		if indicator and indicator:IsA("UIStroke") then
			indicator.Color = CYAN
			indicator.Transparency = 0.05
			indicator.Thickness = 2
			indicator.Enabled = isSelected
		elseif indicator and indicator:IsA("GuiObject") then
			indicator.Visible = isSelected
		end
	end

	if button:IsA("TextButton") then
		button.TextColor3 = if isSelected then WHITE else MUTED
		button.TextTransparency = if occupied then 0 else 0.44
	end

	local slotNumber = findDirectTextLabel(button, "SlotNumber")
	if slotNumber then
		slotNumber.TextColor3 = if isSelected then WHITE else MUTED
		slotNumber.TextTransparency = if occupied then 0 else 0.44
	end

	local itemName = findDirectTextLabel(button, "ItemName")
	if itemName then
		itemName.TextColor3 = if isSelected then WHITE elseif occupied then MUTED else MUTED
		itemName.TextTransparency = if occupied then 0 else 0.52
	end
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

	local gameHUD = resultOverlay.Parent
	local oxygenBar = if gameHUD then gameHUD:FindFirstChild("OxygenBar") else nil
	if oxygenBar and oxygenBar:IsA("GuiObject") then
		local oxygenStroke = oxygenBar:FindFirstChild(STROKE_NAME)
		if oxygenStroke and oxygenStroke:IsA("UIStroke") then
			stopTween(oxygenStroke, "OxygenPulse")
		end
	end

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

	local dayWidth = 176
	local dayHeight = 38
	local telemetryTop = 12
	local telemetryGap = 4
	local shieldWidth = 240
	local shieldHeight = 60
	local slotSize = 58
	local slotSpacing = 6
	local hotbarBottom = 24
	local oxygenWidth = 200
	local oxygenHeight = 32
	local oxygenLeft = 24
	local oxygenBottom = 24
	local statusBarGap = 6
	local actionWidth = 116
	local actionHeight = 52
	local actionGap = 4
	local actionRight = 24
	local actionBottom = 24
	local sackPromptWidth = 440
	local sackPromptHeight = 54
	local sackPromptLeft = 32
	local sackPromptTextSize = 18
	local hungerWarningWidth = 430
	local hungerWarningHeight = 56
	local hungerWarningTextSize = 22
	local hungerWarningY = 0.62
	local dayTransitionWidth = 0.62
	local dayTransitionHeight = 145
	local dayTransitionTextSize = 72
	local resultTextSize = 40
	local referenceSize = Vector2.new(1440, 900)

	if tier == "CompactTouch" then
		referenceSize = Vector2.new(667, 375)
		dayWidth = 144
		dayHeight = 32
		telemetryTop = 6
		shieldWidth = 200
		shieldHeight = 50
		slotSize = 52
		slotSpacing = 4
		hotbarBottom = 8
		oxygenWidth = 168
		oxygenHeight = 28
		oxygenLeft = 16
		oxygenBottom = 126
		statusBarGap = 4
		actionWidth = 112
		actionHeight = 52
		actionRight = 16
		actionBottom = 148
		sackPromptWidth = 360
		sackPromptHeight = 48
		sackPromptLeft = 16
		sackPromptTextSize = 14
		hungerWarningWidth = 300
		hungerWarningHeight = 40
		hungerWarningTextSize = 15
		hungerWarningY = 0.66
		dayTransitionWidth = 0.88
		dayTransitionHeight = 80
		dayTransitionTextSize = 42
		resultTextSize = 26
	elseif tier == "PhoneTouch" then
		referenceSize = Vector2.new(844, 390)
		dayWidth = 164
		dayHeight = 36
		telemetryTop = 8
		shieldWidth = 220
		shieldHeight = 56
		slotSize = 56
		slotSpacing = 4
		hotbarBottom = 12
		oxygenWidth = 188
		oxygenHeight = 32
		oxygenLeft = 20
		oxygenBottom = 140
		statusBarGap = 4
		actionWidth = 120
		actionHeight = 56
		actionRight = 20
		actionBottom = 160
		sackPromptWidth = 390
		sackPromptHeight = 50
		sackPromptLeft = 20
		sackPromptTextSize = 15
		hungerWarningWidth = 330
		hungerWarningHeight = 44
		hungerWarningTextSize = 17
		hungerWarningY = 0.66
		dayTransitionWidth = 0.84
		dayTransitionHeight = 86
		dayTransitionTextSize = 46
		resultTextSize = 30
	elseif tier == "TabletTouch" then
		referenceSize = Vector2.new(1024, 768)
		dayWidth = 180
		dayHeight = 40
		telemetryTop = 12
		shieldWidth = 248
		shieldHeight = 64
		slotSize = 64
		slotSpacing = 6
		hotbarBottom = 20
		oxygenWidth = 220
		oxygenHeight = 36
		oxygenLeft = 28
		oxygenBottom = 176
		statusBarGap = 6
		actionWidth = 136
		actionHeight = 64
		actionRight = 28
		actionBottom = 224
		sackPromptWidth = 420
		sackPromptHeight = 54
		sackPromptLeft = 28
		sackPromptTextSize = 17
		hungerWarningWidth = 400
		hungerWarningHeight = 50
		hungerWarningTextSize = 20
		hungerWarningY = 0.64
		dayTransitionWidth = 0.72
		dayTransitionHeight = 110
		dayTransitionTextSize = 56
		resultTextSize = 38
	end

	local spectateButtonSize = if touchEnabled then slotSize else 48
	local spectateWidth = slotSize * 5 + slotSpacing * 4

	local touchComponentScale = if tier == "TabletTouch" then TABLET_COMPONENT_SCALE else 1
	local telemetrySizeScale = if tier == "Desktop" then DESKTOP_TELEMETRY_SIZE_SCALE else touchComponentScale
	local telemetryTopScale = if tier == "Desktop" then DESKTOP_TELEMETRY_TOP_SCALE else touchComponentScale
	local dayTextScale = if tier == "Desktop" then DESKTOP_DAY_TEXT_SCALE else touchComponentScale
	local oxygenSizeScale = if tier == "Desktop" then DESKTOP_OXYGEN_SIZE_SCALE else touchComponentScale
	local oxygenTextScale = if tier == "Desktop" then DESKTOP_OXYGEN_TEXT_SCALE else touchComponentScale
	local hotbarSizeScale = if tier == "Desktop" then DESKTOP_HOTBAR_SIZE_SCALE else touchComponentScale

	dayWidth *= telemetrySizeScale
	dayHeight *= telemetrySizeScale
	shieldWidth *= telemetrySizeScale
	shieldHeight *= telemetrySizeScale
	telemetryTop *= telemetryTopScale
	telemetryGap *= telemetrySizeScale

	oxygenWidth *= oxygenSizeScale
	oxygenHeight *= oxygenSizeScale
	statusBarGap *= oxygenSizeScale

	slotSize *= hotbarSizeScale
	slotSpacing *= hotbarSizeScale

	local safeViewport = Vector2.new(math.max(viewportSize.X, 1), math.max(viewportSize.Y, 1))
	local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
	local canvasSize = safeViewport - topLeftInset - bottomRightInset
	local safeCanvas = Vector2.new(math.max(canvasSize.X, 1), math.max(canvasSize.Y, 1))
	local fitScale = math.min(safeViewport.X / referenceSize.X, safeViewport.Y / referenceSize.Y)
	if touchEnabled then
		fitScale = math.max(fitScale, MIN_TOUCH_TARGET_SIZE / math.min(slotSize, actionHeight))
	end
	gameHUD:SetAttribute("MissionControlScaleFactor", fitScale)

	local function screenX(designPixels: number): number
		return designPixels * fitScale / safeCanvas.X
	end
	local function screenY(designPixels: number): number
		return designPixels * fitScale / safeCanvas.Y
	end
	local function screenSize(width: number, height: number): UDim2
		return UDim2.fromScale(screenX(width), screenY(height))
	end
	local function textSize(baseSize: number, minimum: number): number
		return math.max(minimum, math.floor(baseSize * fitScale + 0.5))
	end

	local dayLabel = findDirectTextLabel(gameHUD, "DayLabel")
	if dayLabel then
		dayLabel.AnchorPoint = Vector2.new(0.5, 0)
		dayLabel.Position = UDim2.fromScale(0.5, screenY(telemetryTop))
		dayLabel.Size = screenSize(dayWidth, dayHeight)
		local dayTextSize = (if tier == "CompactTouch" then 13 else 15) * dayTextScale
		dayLabel.TextSize = textSize(dayTextSize, 12)
	end

	local dayTransitionLabel = findDirectTextLabel(gameHUD, "DayTransitionLabel")
	if dayTransitionLabel then
		dayTransitionLabel.AnchorPoint = Vector2.new(0.5, 0.5)
		dayTransitionLabel.Position = UDim2.fromScale(0.5, 0.5)
		dayTransitionLabel.Size = UDim2.fromScale(dayTransitionWidth, screenY(dayTransitionHeight))
		dayTransitionLabel.TextSize = textSize(dayTransitionTextSize, if touchEnabled then 30 else 36)
	end

	for _, promptName in { "SackStorePrompt", "EatPrompt" } do
		local prompt = findDirectTextLabel(gameHUD, promptName)
		if prompt then
			prompt.AnchorPoint = Vector2.new(0, 0.5)
			prompt.Position = UDim2.fromScale(screenX(sackPromptLeft), 0.5)
			prompt.Size = screenSize(sackPromptWidth, sackPromptHeight)
			prompt.TextSize = textSize(sackPromptTextSize, 14)
		end
	end

	local hungerWarning = findDirectTextLabel(gameHUD, "HungerWarning")
	if hungerWarning then
		hungerWarning.AnchorPoint = Vector2.new(0.5, 0.5)
		hungerWarning.Position = UDim2.fromScale(0.5, hungerWarningY)
		hungerWarning.Size = screenSize(hungerWarningWidth, hungerWarningHeight)
		hungerWarning.TextSize = textSize(hungerWarningTextSize, 14)
	end

	local hudParent = gameHUD.Parent
	local moonHUD = if hudParent then hudParent:FindFirstChild("MoonHUD") else nil
	local moonHUDOwnsShieldLayout = moonHUD ~= nil and moonHUD:IsA("ScreenGui") and moonHUD.Enabled
	local shieldPanel = findDirectFrame(gameHUD, "ShieldPanel")
	if shieldPanel and not moonHUDOwnsShieldLayout then
		shieldPanel.AnchorPoint = Vector2.new(0.5, 0)
		shieldPanel.Position = UDim2.fromScale(0.5, screenY(telemetryTop + dayHeight + telemetryGap))
		shieldPanel.Size = screenSize(shieldWidth, shieldHeight)

		local levelLabel = findDirectTextLabel(shieldPanel, "LevelLabel")
		if levelLabel then
			local horizontalPadding = 12 * telemetrySizeScale
			local topPadding = 4 * telemetrySizeScale
			local labelHeight = (if tier == "CompactTouch" then 17 else 20) * telemetrySizeScale
			levelLabel.Position = UDim2.fromScale(horizontalPadding / shieldWidth, topPadding / shieldHeight)
			levelLabel.Size =
				UDim2.fromScale((shieldWidth - horizontalPadding * 2) / shieldWidth, labelHeight / shieldHeight)
			levelLabel.TextSize = textSize(if tier == "CompactTouch" then 11 else 13, 11)
		end

		local fuelBar = findDirectFrame(shieldPanel, "FuelBar")
		if fuelBar then
			local horizontalPadding = 12 * telemetrySizeScale
			local bottomPadding = 9 * telemetrySizeScale
			local barHeight = (if tier == "CompactTouch" then 12 else 14) * telemetrySizeScale
			fuelBar.Position = UDim2.fromScale(
				horizontalPadding / shieldWidth,
				(shieldHeight - barHeight - bottomPadding) / shieldHeight
			)
			fuelBar.Size =
				UDim2.fromScale((shieldWidth - horizontalPadding * 2) / shieldWidth, barHeight / shieldHeight)
		end
	end

	local function layoutStatusBar(barName: string, labelName: string, bottom: number)
		local statusBar = findDirectFrame(gameHUD, barName)
		if statusBar then
			statusBar.AnchorPoint = Vector2.new(0, 1)
			statusBar.Position = UDim2.fromScale(screenX(oxygenLeft), 1 - screenY(bottom))
			statusBar.Size = screenSize(oxygenWidth, oxygenHeight)

			local fill = findDirectFrame(statusBar, "Fill")
			if fill then
				fill.AnchorPoint = Vector2.new(0, 0.5)
				fill.Position = UDim2.fromScale(0, 0.5)
			end

			local label = findDirectTextLabel(statusBar, labelName)
			if label then
				local horizontalPadding = 10 * oxygenSizeScale
				label.AnchorPoint = Vector2.zero
				label.Position = UDim2.fromScale(horizontalPadding / oxygenWidth, 0)
				label.Size = UDim2.fromScale((oxygenWidth - horizontalPadding * 2) / oxygenWidth, 1)
				local oxygenTextSize = (if tier == "CompactTouch" then 12 else 13) * oxygenTextScale
				label.TextSize = textSize(oxygenTextSize, 11)
			end
		end
	end

	layoutStatusBar("OxygenBar", "OxygenLabel", oxygenBottom)
	layoutStatusBar("HungerBar", "HungerLabel", oxygenBottom + oxygenHeight + statusBarGap)
	layoutStatusBar("HealthBar", "HealthLabel", oxygenBottom + (oxygenHeight + statusBarGap) * 2)

	local hotbar = findDirectFrame(gameHUD, "Hotbar")
	local hotbarWidth = slotSize * 5 + slotSpacing * 4
	if hotbar then
		hotbar.AnchorPoint = Vector2.new(0.5, 1)
		hotbar.Position = UDim2.fromScale(0.5, 1 - screenY(hotbarBottom))
		hotbar.Size = screenSize(hotbarWidth, slotSize)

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
					slotNumber.Position = UDim2.fromScale(0.1, 0.1)
					slotNumber.Size = UDim2.fromScale(0.24, 0.2)
					local numberTextSize = if tier == "CompactTouch" then 15 elseif tier == "TabletTouch" then 17 else 16
					slotNumber.TextSize = textSize(numberTextSize, 13)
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
				end
			end
		end
	end

	local dragControls = findDirectFrame(gameHUD, "DragControls")
	if dragControls then
		local controlsHeight = actionHeight * 2 + actionGap
		dragControls.AnchorPoint = Vector2.new(1, 1)
		dragControls.Position = UDim2.fromScale(1 - screenX(actionRight), 1 - screenY(actionBottom))
		dragControls.Size = screenSize(actionWidth, controlsHeight)

		local storeButton = findDirectGuiButton(dragControls, "StoreButton")
		if storeButton then
			storeButton.Position = UDim2.fromScale(0, 0)
			storeButton.Size = UDim2.fromScale(1, actionHeight / controlsHeight)
			if storeButton:IsA("TextButton") then
				storeButton.TextSize = textSize(13, 11)
			end
		end

		local eatButton = findDirectGuiButton(dragControls, "EatButton")
		if eatButton then
			eatButton.Position = UDim2.fromScale(0, 0)
			eatButton.Size = UDim2.fromScale(1, actionHeight / controlsHeight)
			if eatButton:IsA("TextButton") then
				eatButton.TextSize = textSize(13, 11)
			end
		end

		local dropButton = findDirectGuiButton(dragControls, "DropButton")
		if dropButton then
			dropButton.Position = UDim2.fromScale(0, (actionHeight + actionGap) / controlsHeight)
			dropButton.Size = UDim2.fromScale(1, actionHeight / controlsHeight)
			if dropButton:IsA("TextButton") then
				dropButton.TextSize = textSize(13, 11)
			end
		end

		local dropLastButton = findDirectGuiButton(dragControls, "DropLastButton")
		if dropLastButton then
			dropLastButton.Position = UDim2.fromScale(0, (actionHeight + actionGap) / controlsHeight)
			dropLastButton.Size = UDim2.fromScale(1, actionHeight / controlsHeight)
			if dropLastButton:IsA("TextButton") then
				dropLastButton.TextSize = textSize(13, 11)
			end
		end
	end

	local sprintButton = findDirectGuiButton(gameHUD, "SprintButton")
	if sprintButton then
		local sprintTop = 1 - screenY(actionBottom) + screenY(actionGap * 2)
		sprintButton.AnchorPoint = Vector2.new(1, 0)
		sprintButton.Position = UDim2.fromScale(1 - screenX(actionRight), sprintTop)
		sprintButton.Size = screenSize(actionWidth, actionHeight)
		if sprintButton:IsA("TextButton") then
			sprintButton.TextSize = textSize(13, 11)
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
			end
		end

		local nextButton = findDirectGuiButton(spectateControls, "NextButton")
		if nextButton then
			nextButton.Position = UDim2.fromScale(1 - spectateButtonSize / spectateWidth, 0)
			nextButton.Size = UDim2.fromScale(spectateButtonSize / spectateWidth, 1)
			if nextButton:IsA("TextButton") then
				nextButton.TextSize = textSize(13, 11)
			end
		end

		local targetLabel = findDirectTextLabel(spectateControls, "TargetLabel")
		if targetLabel then
			targetLabel.Position = UDim2.fromScale((spectateButtonSize + spectateGap) / spectateWidth, 0)
			targetLabel.Size =
				UDim2.fromScale((spectateWidth - spectateButtonSize * 2 - spectateGap * 2) / spectateWidth, 1)
			targetLabel.TextSize = textSize(if tier == "CompactTouch" then 12 else 14, 11)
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
		end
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
	end

	local sprintButton = findDirectGuiButton(gameHUD, "SprintButton")
	if sprintButton then
		bindPressFeedback(sprintButton)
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

return VisualSystem
