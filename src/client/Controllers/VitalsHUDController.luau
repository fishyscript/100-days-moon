--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local RunOpeningPresentationRules = require(ReplicatedStorage.Shared.Modules.RunOpeningPresentationRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local VisorController = require(script.Parent.VisorController)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)
local LunarHUDPresentation = require(script.Parent.Parent.UI.LunarHUDPresentation)
local OpeningHudReveal = require(script.Parent.Parent.UI.OpeningHudReveal)
local LUNAR_STYLE = GameConfig.HUD.LUNAR_STYLE
local VISOR = GameConfig.VISOR
local VISOR_HUD = VISOR.HUD
local OXYGEN_WARNING_CONFIG = GameConfig.HUD.OXYGEN_WARNING
local OXYGEN_UPGRADE_HINT_CONFIG = GameConfig.OXYGEN.UPGRADE_HINT
local OXYGEN_TIER_ATTRIBUTE_NAME = UpgradeCatalog.GetOxygenTierAttributeName()
local STORAGE_ITEM_ATTRIBUTE_NAME = `HotbarSlot{GameConfig.LOADOUT.STORAGE_SLOT}ItemType`
local GENERAL_AUDIO_CONFIG = GameConfig.AUDIO.GENERAL

local localPlayer = Players.LocalPlayer

local VitalsHUDController = {
	Priority = 72,
}

local STATUS_NORMAL_POSITION = UDim2.fromScale(0.14, 0.823)
local STATUS_VISOR_DOWN_POSITION = UDim2.fromScale(0.17, 0.75)
local STATUS_TOUCH_NORMAL_POSITION = UDim2.fromScale(0.2, 0.5)
local STATUS_TOUCH_VISOR_DOWN_POSITION = UDim2.fromScale(0.2, 0.5)
local METER_RATIO_EPSILON = 0.0001
local RADIAL_CLIP_WIDTH_SCALE = 0.51
local RADIAL_RIGHT_CLIP_POSITION_SCALE = 0.49
local RADIAL_FILL_WIDTH_SCALE = 1 / RADIAL_CLIP_WIDTH_SCALE
local RADIAL_RIGHT_FILL_POSITION_SCALE = -RADIAL_RIGHT_CLIP_POSITION_SCALE / RADIAL_CLIP_WIDTH_SCALE

type RadialMeter = {
	radialFill: Frame,
	leftFill: ImageLabel,
	rightFill: ImageLabel,
	leftMask: UIGradient,
	rightMask: UIGradient,
	displayedRatio: number,
	startRatio: number,
	targetRatio: number,
	elapsed: number,
	duration: number,
	easingStyle: Enum.EasingStyle,
	tweening: boolean,
}

local hungerWarning: TextLabel
local hungerWarningLevel = 0
local hungerWarningRevision = 0
local hungerWarningVisible = false
local hungerWarningStarving = false
local oxygenWarningSound: Sound? = nil
local oxygenWarningActive = false
local oxygenPulseElapsed = 0
local damageFlash: CanvasGroup
local gameHUD: ScreenGui
local status: Frame
local oxygenMeter: RadialMeter
local healthMeter: RadialMeter
local hungerMeter: RadialMeter
local oxygenValue: TextLabel
local oxygenRecoveryMaximum: number? = nil
local oxygenDisplayedValue: number? = nil
local oxygenDisplayedMaximum: number? = nil
local oxygenHintRunId: string? = nil
local oxygenHintPreviousValue: number? = nil
local oxygenHintPreviousMaximum: number? = nil
local healthValue: TextLabel
local hungerValue: TextLabel
local oxygenCaption: TextLabel
local oxygenIcon: ImageLabel
local oxygenTrack: ImageLabel
local generatorMarker: BasePart

local healthChangedConnection: RBXScriptConnection? = nil
local maxHealthChangedConnection: RBXScriptConnection? = nil
local lastHealth: number? = nil
local characterGeneration = 0
local statusPositionTween: Tween? = nil
local viewportSizeConnection: RBXScriptConnection? = nil
local openingFade: OpeningHudReveal.Fade
local openingRevealEndsAt = 0
local openingRevealActive = false
local openingRevealed = false

local function expectFrame(parent: Instance, name: string): Frame
	local child = parent:WaitForChild(name)
	if not child:IsA("Frame") then
		error(`[VitalsHUDController] Expected {child:GetFullName()} to be a Frame`, 2)
	end
	return child
end

local function expectImageLabel(parent: Instance, name: string): ImageLabel
	local child = parent:WaitForChild(name)
	if not child:IsA("ImageLabel") then
		error(`[VitalsHUDController] Expected {child:GetFullName()} to be an ImageLabel`, 2)
	end
	return child
end

local function expectTextLabel(parent: Instance, name: string): TextLabel
	local child = parent:WaitForChild(name)
	if not child:IsA("TextLabel") then
		error(`[VitalsHUDController] Expected {child:GetFullName()} to be a TextLabel`, 2)
	end
	return child
end

local function expectGradient(parent: Instance, name: string): UIGradient
	local child = parent:WaitForChild(name)
	if not child:IsA("UIGradient") then
		error(`[VitalsHUDController] Expected {child:GetFullName()} to be a UIGradient`, 2)
	end
	return child
end

local function bindMeter(frameName: string): RadialMeter
	local ringFrame = expectFrame(status, frameName)
	local radialFill = expectFrame(ringFrame, "RadialFill")
	local leftClip = expectFrame(radialFill, "LeftClip")
	local rightClip = expectFrame(radialFill, "RightClip")
	local leftFill = expectImageLabel(leftClip, "FillImage")
	local rightFill = expectImageLabel(rightClip, "FillImage")

	-- Slightly overlap the scale-only clip halves so fractional-pixel layouts
	-- cannot reveal a seam. Keep both full-ring images exactly aligned.
	leftClip.Position = UDim2.fromScale(0, 0)
	leftClip.Size = UDim2.fromScale(RADIAL_CLIP_WIDTH_SCALE, 1)
	rightClip.Position = UDim2.fromScale(RADIAL_RIGHT_CLIP_POSITION_SCALE, 0)
	rightClip.Size = UDim2.fromScale(RADIAL_CLIP_WIDTH_SCALE, 1)
	leftFill.Position = UDim2.fromScale(0, 0)
	leftFill.Size = UDim2.fromScale(RADIAL_FILL_WIDTH_SCALE, 1)
	rightFill.Position = UDim2.fromScale(RADIAL_RIGHT_FILL_POSITION_SCALE, 0)
	rightFill.Size = UDim2.fromScale(RADIAL_FILL_WIDTH_SCALE, 1)

	return {
		radialFill = radialFill,
		leftFill = leftFill,
		rightFill = rightFill,
		leftMask = expectGradient(leftFill, "Mask"),
		rightMask = expectGradient(rightFill, "Mask"),
		displayedRatio = 1,
		startRatio = 1,
		targetRatio = 1,
		elapsed = 0,
		duration = VISOR_HUD.VITALS_METER_TWEEN_SECONDS,
		easingStyle = Enum.EasingStyle.Quad,
		tweening = false,
	}
end

local function applyMeterRatio(meter: RadialMeter, ratio: number)
	local progress = math.clamp(ratio, 0, 1)
	local firstHalf = math.clamp(progress * 2, 0, 1)
	local secondHalf = math.clamp((progress - 0.5) * 2, 0, 1)
	meter.radialFill.Visible = progress > METER_RATIO_EPSILON
	meter.leftFill.Visible = firstHalf > METER_RATIO_EPSILON
	meter.rightFill.Visible = secondHalf > METER_RATIO_EPSILON

	-- Fill counterclockwise from 12 o'clock: the left half draws first, then
	-- the right half completes the sweep. The hard alpha masks live in Studio.
	meter.leftMask.Rotation = 360 - firstHalf * 180
	meter.rightMask.Rotation = 180 - secondHalf * 180
end

local function setMeterRatio(
	meter: RadialMeter,
	ratio: number,
	animate: boolean,
	duration: number?,
	easingStyle: Enum.EasingStyle?
)
	local targetRatio = math.clamp(ratio, 0, 1)
	if animate and math.abs(targetRatio - meter.targetRatio) <= METER_RATIO_EPSILON then
		return
	end

	meter.targetRatio = targetRatio
	if not animate or math.abs(targetRatio - meter.displayedRatio) <= METER_RATIO_EPSILON then
		meter.displayedRatio = targetRatio
		meter.startRatio = targetRatio
		meter.elapsed = 0
		meter.tweening = false
		applyMeterRatio(meter, targetRatio)
		return
	end

	meter.startRatio = meter.displayedRatio
	meter.elapsed = 0
	meter.duration = math.max(duration or VISOR_HUD.VITALS_METER_TWEEN_SECONDS, METER_RATIO_EPSILON)
	meter.easingStyle = easingStyle or Enum.EasingStyle.Quad
	meter.tweening = true
end

local function finishMeterTween(meter: RadialMeter)
	meter.displayedRatio = meter.targetRatio
	meter.startRatio = meter.targetRatio
	meter.elapsed = 0
	meter.tweening = false
	applyMeterRatio(meter, meter.targetRatio)
end

local function stepMeterTween(meter: RadialMeter, deltaTime: number)
	if not meter.tweening then
		return
	end

	meter.elapsed = math.min(meter.elapsed + deltaTime, meter.duration)
	local alpha = TweenService:GetValue(meter.elapsed / meter.duration, meter.easingStyle, Enum.EasingDirection.Out)
	meter.displayedRatio = meter.startRatio + (meter.targetRatio - meter.startRatio) * alpha
	applyMeterRatio(meter, meter.displayedRatio)

	if meter.elapsed >= meter.duration then
		finishMeterTween(meter)
	end
end

local function getStatusPosition(visorDown: boolean): UDim2
	local authoredPosition = if UserInputService.TouchEnabled
		then if visorDown then STATUS_TOUCH_VISOR_DOWN_POSITION else STATUS_TOUCH_NORMAL_POSITION
		else if visorDown then STATUS_VISOR_DOWN_POSITION else STATUS_NORMAL_POSITION
	local canvasSize = gameHUD.AbsoluteSize
	local camera = workspace.CurrentCamera
	if canvasSize.X <= 0 or canvasSize.Y <= 0 or camera == nil then
		return authoredPosition
	end

	local canvasOrigin = gameHUD.AbsolutePosition
	local viewportSize = camera.ViewportSize
	local halfSize = status.AbsoluteSize * 0.5
	local desiredAbsolute = canvasOrigin
		+ Vector2.new(
			authoredPosition.X.Scale * canvasSize.X + authoredPosition.X.Offset,
			authoredPosition.Y.Scale * canvasSize.Y + authoredPosition.Y.Offset
		)
	local margin = VISOR_HUD.VITALS_SAFE_MARGIN_PIXELS
	local function clampCenter(value: number, halfExtent: number, viewportExtent: number): number
		local minimum = halfExtent + margin
		local maximum = viewportExtent - halfExtent - margin
		return if minimum <= maximum then math.clamp(value, minimum, maximum) else viewportExtent * 0.5
	end
	local safeAbsolute = Vector2.new(
		if UserInputService.TouchEnabled
			then desiredAbsolute.X
			else clampCenter(desiredAbsolute.X, halfSize.X, viewportSize.X),
		clampCenter(desiredAbsolute.Y, halfSize.Y, viewportSize.Y)
	)
	local safeCanvasPosition = safeAbsolute - canvasOrigin
	return UDim2.fromScale(safeCanvasPosition.X / canvasSize.X, safeCanvasPosition.Y / canvasSize.Y)
end

local function cancelStatusPositionTween()
	if statusPositionTween then
		statusPositionTween:Cancel()
		statusPositionTween = nil
	end
end

local function updateStatusPosition(visorDown: boolean, animate: boolean)
	visorDown = VISOR_HUD.PRESENTATION_ENABLED and visorDown
	local targetPosition = getStatusPosition(visorDown)
	cancelStatusPositionTween()
	if openingRevealActive then
		return
	end

	if not animate or localPlayer:GetAttribute("ReducedHudMotion") == true then
		status.Position = targetPosition
		return
	end

	local duration = if visorDown then VISOR.CLOSE_DURATION_SECONDS else VISOR.OPEN_DURATION_SECONDS
	local direction = if visorDown then VISOR.CLOSE_EASING_DIRECTION else VISOR.OPEN_EASING_DIRECTION
	local tween = TweenService:Create(status, TweenInfo.new(duration, VISOR.EASING_STYLE, direction), {
		Position = targetPosition,
	})
	statusPositionTween = tween
	tween.Completed:Once(function()
		if statusPositionTween == tween then
			statusPositionTween = nil
		end
	end)
	tween:Play()
end

local function handleTouchCapabilityChanged()
	updateStatusPosition(VisorController.IsLocalVisorClosed(), false)
end

local function bindViewportSize()
	if viewportSizeConnection then
		viewportSizeConnection:Disconnect()
		viewportSizeConnection = nil
	end
	local camera = workspace.CurrentCamera
	if camera then
		viewportSizeConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			task.defer(updateStatusPosition, VisorController.IsLocalVisorClosed(), false)
		end)
	end
	task.defer(updateStatusPosition, VisorController.IsLocalVisorClosed(), false)
end

local function numberAttribute(name: string, fallback: number): number
	local value = localPlayer:GetAttribute(name)
	if typeof(value) == "number" and value == value then
		return value
	end
	return fallback
end

local function bindOxygenWarningSound()
	local folder = SoundService:FindFirstChild(GENERAL_AUDIO_CONFIG.FOLDER_NAME)
	local instance = if folder then folder:FindFirstChild(GENERAL_AUDIO_CONFIG.OXYGEN_WARNING_SOUND_NAME) else nil
	if instance == nil then
		warn(
			`[VitalsHUDController] SoundService.{GENERAL_AUDIO_CONFIG.FOLDER_NAME}.{GENERAL_AUDIO_CONFIG.OXYGEN_WARNING_SOUND_NAME} is missing; low-oxygen audio is disabled`
		)
		return
	end
	if not instance:IsA("Sound") then
		error(`[VitalsHUDController] Expected {instance:GetFullName()} to be a Sound, got {instance.ClassName}`, 2)
	end

	oxygenWarningSound = instance
	instance.Looped = true
	instance:Stop()
	instance.TimePosition = 0
end

local function setOxygenWarningSoundPlaying(playing: boolean)
	local sound = oxygenWarningSound
	if sound == nil then
		return
	end
	if playing then
		if not sound.IsPlaying then
			sound.TimePosition = 0
			sound:Play()
		end
	elseif sound.IsPlaying or sound.TimePosition ~= 0 then
		sound:Stop()
		sound.TimePosition = 0
	end
end

local function disconnectHumanoid()
	if healthChangedConnection then
		healthChangedConnection:Disconnect()
		healthChangedConnection = nil
	end
	if maxHealthChangedConnection then
		maxHealthChangedConnection:Disconnect()
		maxHealthChangedConnection = nil
	end
	lastHealth = nil
end

local function shouldAnimateMeters(): boolean
	return localPlayer:GetAttribute("ReducedHudMotion") ~= true
end

local function updateOxygenPulse(deltaTime: number)
	if not oxygenWarningActive then
		return
	end
	local alpha = 1
	if shouldAnimateMeters() then
		oxygenPulseElapsed = (oxygenPulseElapsed + deltaTime) % OXYGEN_WARNING_CONFIG.METER_PULSE_SECONDS
		local phase = oxygenPulseElapsed / OXYGEN_WARNING_CONFIG.METER_PULSE_SECONDS * math.pi * 2
		alpha = OXYGEN_WARNING_CONFIG.METER_PULSE_MIN_ALPHA
			+ (1 - OXYGEN_WARNING_CONFIG.METER_PULSE_MIN_ALPHA) * (0.5 + 0.5 * math.cos(phase))
	end
	local tint = LUNAR_STYLE.CYAN:Lerp(LUNAR_STYLE.WARNING, alpha)
	oxygenMeter.leftFill.ImageColor3 = tint
	oxygenMeter.rightFill.ImageColor3 = tint
	oxygenIcon.ImageColor3 = tint
	-- The track remains visible at zero oxygen, when the radial fill is empty.
	oxygenTrack.ImageColor3 = LUNAR_STYLE.TRACK:Lerp(LUNAR_STYLE.WARNING, alpha)
end

local function updateOxygenText(value: number, maximum: number)
	local roundedValue = math.floor(value + 0.5)
	local roundedMaximum = math.floor(maximum + 0.5)
	if roundedValue ~= oxygenDisplayedValue or roundedMaximum ~= oxygenDisplayedMaximum then
		oxygenDisplayedValue = roundedValue
		oxygenDisplayedMaximum = roundedMaximum
		oxygenValue.Text = `{roundedValue}/{roundedMaximum}`
	end
end

local function updateOxygenMeter(value: number, maximum: number, recovering: boolean, animate: boolean)
	if recovering and animate then
		if oxygenRecoveryMaximum ~= maximum then
			if oxygenRecoveryMaximum ~= nil then
				setMeterRatio(oxygenMeter, value / maximum, false)
			end
			oxygenRecoveryMaximum = maximum
			-- One linear fill follows server regeneration; quarter-second snapshots do not restart it.
			setMeterRatio(
				oxygenMeter,
				1,
				true,
				(1 - oxygenMeter.displayedRatio) * GameConfig.OXYGEN.REFILL_SECONDS,
				Enum.EasingStyle.Linear
			)
		end
		updateOxygenText(oxygenMeter.displayedRatio * maximum, maximum)
	else
		oxygenRecoveryMaximum = nil
		setMeterRatio(oxygenMeter, value / maximum, animate)
		updateOxygenText(value, maximum)
	end
end

local function updateOxygenUpgradeHint(): ()
	local activeRunId = localPlayer:GetAttribute("ActiveRunId")
	local runId = if type(activeRunId) == "string" and activeRunId ~= ""
		then activeRunId
		else if game.JobId ~= "" then game.JobId else "Studio"
	if oxygenHintRunId ~= runId then
		oxygenHintRunId = runId
		oxygenHintPreviousValue = nil
		oxygenHintPreviousMaximum = nil
	end

	local value = localPlayer:GetAttribute("Oxygen")
	local maximum = localPlayer:GetAttribute("MaxOxygen")
	if
		workspace:GetAttribute("RunState") ~= "Active"
		or localPlayer:GetAttribute("RunParticipant") ~= true
		or localPlayer:GetAttribute("IsAlive") ~= true
		or localPlayer:GetAttribute(OXYGEN_TIER_ATTRIBUTE_NAME) ~= 0
		or workspace:GetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME) == true
		or not RunOpeningPresentationRules.ShouldShowOperationalHud(
			workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE),
			false
		)
		or type(value) ~= "number"
		or value ~= value
		or value < 0
		or value == math.huge
		or type(maximum) ~= "number"
		or maximum ~= maximum
		or maximum <= 0
		or maximum == math.huge
	then
		oxygenHintPreviousValue = nil
		oxygenHintPreviousMaximum = nil
		return
	end

	local previousValue = oxygenHintPreviousValue
	local previousMaximum = oxygenHintPreviousMaximum
	oxygenHintPreviousValue = value
	oxygenHintPreviousMaximum = maximum
	-- Initial/restore snapshots and capacity changes are not oxygen threshold crossings.
	if
		previousValue == nil
		or previousMaximum ~= maximum
		or value >= previousValue
		or previousValue / maximum < GameConfig.OXYGEN.LOW_WARNING_RATIO
		or value / maximum >= GameConfig.OXYGEN.LOW_WARNING_RATIO
		or localPlayer:GetAttribute(OXYGEN_UPGRADE_HINT_CONFIG.SHOWN_RUN_ATTRIBUTE_NAME) == runId
	then
		return
	end

	local storageItem = localPlayer:GetAttribute(STORAGE_ITEM_ATTRIBUTE_NAME)
	local ownsBracelet = type(storageItem) == "string" and UpgradeCatalog.IsStorageItem(storageItem)
	HUDNotificationSources.Publish(HUDNotificationSources.OxygenHint(ownsBracelet))
	local revision = localPlayer:GetAttribute(OXYGEN_UPGRADE_HINT_CONFIG.REVISION_ATTRIBUTE_NAME)
	local currentRevision = if type(revision) == "number"
			and revision == revision
			and math.abs(revision) < math.huge
		then revision
		else 0
	localPlayer:SetAttribute(OXYGEN_UPGRADE_HINT_CONFIG.SHOWN_RUN_ATTRIBUTE_NAME, runId)
	localPlayer:SetAttribute(
		OXYGEN_UPGRADE_HINT_CONFIG.TEXT_ATTRIBUTE_NAME,
		if ownsBracelet then OXYGEN_UPGRADE_HINT_CONFIG.UPGRADE_TEXT else OXYGEN_UPGRADE_HINT_CONFIG.BRACELET_FIRST_TEXT
	)
	localPlayer:SetAttribute(OXYGEN_UPGRADE_HINT_CONFIG.REVISION_ATTRIBUTE_NAME, currentRevision + 1)
end

local function updateOxygen(animate: boolean?): ()
	updateOxygenUpgradeHint()
	local maximum = math.max(numberAttribute("MaxOxygen", GameConfig.OXYGEN.MAX), 1)
	local value = math.clamp(numberAttribute("Oxygen", maximum), 0, maximum)
	local recovering = localPlayer:GetAttribute("IsInsideShield") == true
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and workspace:GetAttribute("RunState") == "Active"
		and workspace:GetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME) ~= true
		and workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)
			== GameConfig.RUN_OPENING.PHASES.NORMAL_RUN
	updateOxygenMeter(value, maximum, recovering, animate ~= false and shouldAnimateMeters())
	local shouldWarn = workspace:GetAttribute("RunState") == "Active"
		and RunOpeningPresentationRules.ShouldShowOperationalHud(
			workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE),
			false
		)
		and localPlayer:GetAttribute("RunParticipant") == true
		and localPlayer:GetAttribute("IsAlive") == true
		and value / maximum <= GameConfig.OXYGEN.LOW_WARNING_RATIO
	oxygenWarningActive = shouldWarn and HUDConfig.LEGACY_ENABLED.VITALS
	if oxygenWarningActive then
		oxygenCaption.Text = if value <= 0 then OXYGEN_WARNING_CONFIG.DEPLETED_TEXT else OXYGEN_WARNING_CONFIG.LOW_TEXT
		oxygenCaption.TextColor3 = LUNAR_STYLE.WARNING
		updateOxygenPulse(0)
	else
		oxygenPulseElapsed = 0
		oxygenCaption.Text = "OXYGEN"
		oxygenCaption.TextColor3 = LUNAR_STYLE.ICE
		oxygenMeter.leftFill.ImageColor3 = LUNAR_STYLE.CYAN
		oxygenMeter.rightFill.ImageColor3 = LUNAR_STYLE.CYAN
		oxygenIcon.ImageColor3 = Color3.new(1, 1, 1)
		oxygenTrack.ImageColor3 = LUNAR_STYLE.TRACK
	end
	setOxygenWarningSoundPlaying(shouldWarn)
end

local function handleReducedMotionChanged()
	updateOxygen(false)
	if localPlayer:GetAttribute("ReducedHudMotion") == true then
		finishMeterTween(healthMeter)
		finishMeterTween(hungerMeter)
	end
	updateStatusPosition(VisorController.IsLocalVisorClosed(), false)
end

local function dismissHungerWarning(): ()
	hungerWarningRevision += 1
	hungerWarningVisible = false
	VisualSystem.SetHungerWarning(hungerWarning, false, hungerWarningStarving)
end

local function updateHunger(animate: boolean?): ()
	local maxHunger = math.max(numberAttribute("MaxHunger", GameConfig.HUNGER.MAX), 1)
	local hunger = math.clamp(numberAttribute("Hunger", maxHunger), 0, maxHunger)
	local hungerRatio = hunger / maxHunger
	local critical = hungerRatio <= GameConfig.HUNGER.LOW_WARNING_RATIO
	setMeterRatio(hungerMeter, hungerRatio, animate ~= false and shouldAnimateMeters())
	hungerValue.Text = `{math.floor(hungerRatio * 100 + 0.5)}%`

	local shouldWarn = workspace:GetAttribute("RunState") == "Active"
		and RunOpeningPresentationRules.ShouldShowOperationalHud(
			workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE),
			false
		)
		and localPlayer:GetAttribute("IsAlive") == true
		and critical
	local level = if not critical then 0 elseif hunger <= 0 then 2 else 1
	local crossed = level > hungerWarningLevel
	-- Hidden HUD phases do not consume a new warning, but recovery still rearms it.
	if shouldWarn or level < hungerWarningLevel then
		hungerWarningLevel = level
	end
	if not shouldWarn or (hungerWarningStarving and hunger > 0) then
		if hungerWarningVisible then
			dismissHungerWarning()
		end
	end
	if not shouldWarn or not crossed then
		return
	end

	hungerWarningRevision += 1
	local revision = hungerWarningRevision
	hungerWarningVisible = HUDConfig.LEGACY_ENABLED.HUNGER_BANNER
	hungerWarningStarving = hunger <= 0
	VisualSystem.SetHungerWarning(hungerWarning, hungerWarningVisible, hungerWarningStarving)
	task.delay(GameConfig.HUNGER.WARNING_DURATION_SECONDS, function(): ()
		if revision == hungerWarningRevision then
			dismissHungerWarning()
		end
	end)
end

local function updateOpeningPresentation(): ()
	if workspace:GetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME) == true then
		updateOxygen(false)
		status.Visible = false
		return
	end
	local phase = workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.PHASE)
	local startupAttribute = GameConfig.GENERATOR.VISUALS.STARTUP_POWER_RESTORED_ATTRIBUTE_NAME
	local visible = RunOpeningPresentationRules.ShouldShowOperationalHud(
		phase,
		generatorMarker:GetAttribute(startupAttribute) == true
	)
	status.Visible = HUDConfig.LEGACY_ENABLED.VITALS and visible
	if not visible then
		openingRevealActive = false
		openingRevealed = false
		openingFade.SetAlpha(0)
		return
	end
	if HUDConfig.LEGACY_ENABLED.VITALS and not openingRevealed then
		openingRevealed = true
		local endsAt = workspace:GetAttribute(GameConfig.RUN_OPENING.ATTRIBUTES.VITALS_REVEAL_ENDS_AT)
		openingRevealEndsAt = if type(endsAt) == "number" then endsAt else 0
		openingRevealActive = openingRevealEndsAt > workspace:GetServerTimeNow()
			and localPlayer:GetAttribute("ReducedHudMotion") ~= true
		cancelStatusPositionTween()
		if not openingRevealActive then
			openingFade.SetAlpha(1)
			updateStatusPosition(VisorController.IsLocalVisorClosed(), false)
		end
	end
	updateOxygen(false)
	updateHunger(false)
end

local function bindCharacter(character: Model): ()
	characterGeneration += 1
	local generation = characterGeneration
	disconnectHumanoid()

	local humanoidInstance = character:WaitForChild("Humanoid")
	if
		generation ~= characterGeneration
		or localPlayer.Character ~= character
		or not humanoidInstance:IsA("Humanoid")
	then
		return
	end

	local humanoid = humanoidInstance
	local function updateHealthValue()
		local ratio = if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 0
		healthValue.Text = `{math.floor(math.clamp(ratio, 0, 1) * 100 + 0.5)}%`
	end
	updateHealthValue()
	lastHealth = humanoid.Health
	setMeterRatio(healthMeter, if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 0, false)

	healthChangedConnection = humanoid.HealthChanged:Connect(function(health)
		updateHealthValue()
		local previousHealth = lastHealth
		lastHealth = health
		setMeterRatio(
			healthMeter,
			if humanoid.MaxHealth > 0 then health / humanoid.MaxHealth else 0,
			shouldAnimateMeters()
		)
		if HUDConfig.LEGACY_ENABLED.DAMAGE_FLASH and previousHealth ~= nil and health < previousHealth then
			VisualSystem.FlashDamage(damageFlash)
		end
	end)
	maxHealthChangedConnection = humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
		updateHealthValue()
		setMeterRatio(
			healthMeter,
			if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 0,
			shouldAnimateMeters()
		)
	end)
end

local function bindStatusHud(screenGui: ScreenGui)
	gameHUD = screenGui
	openingRevealActive = false
	openingRevealed = false
	status = expectFrame(gameHUD, "Status")
	LunarHUDPresentation.ApplyVitals(status)
	local currentCamera = workspace.CurrentCamera
	VisualSystem.UpdateLayout(
		gameHUD,
		if currentCamera then currentCamera.ViewportSize else Vector2.new(1280, 720),
		UserInputService.TouchEnabled
	)
	status.AnchorPoint = Vector2.new(0.5, 0.5)
	oxygenMeter = bindMeter("Oxygen Dial / Status Ring")
	oxygenRecoveryMaximum = nil
	oxygenDisplayedValue = nil
	oxygenDisplayedMaximum = nil
	healthMeter = bindMeter("Health Dial / Status Ring")
	hungerMeter = bindMeter("Food Dial / Status Ring")
	oxygenValue = expectTextLabel(status, "Oxygen Dial / Value")
	healthValue = expectTextLabel(status, "Health Dial / Value")
	hungerValue = expectTextLabel(status, "Food Dial / Value")
	local oxygenRing = expectFrame(status, "Oxygen Dial / Status Ring")
	oxygenCaption = expectTextLabel(oxygenRing, "Caption")
	oxygenIcon = expectImageLabel(oxygenRing, "LunarIcon")
	oxygenTrack = expectImageLabel(oxygenRing, "LunarTrack")
	updateStatusPosition(VisorController.IsLocalVisorClosed(), false)
	status.Visible = false
	openingFade = OpeningHudReveal.Bind(status)
	openingFade.SetAlpha(0)
	status:SetAttribute("RadialVitalsBound", true)
end

function VitalsHUDController.Init(): ()
	if VISOR_HUD.VITALS_METER_TWEEN_SECONDS <= 0 then
		error("[VitalsHUDController] Radial meter configuration is invalid")
	end
	if VISOR_HUD.VITALS_SAFE_MARGIN_PIXELS < 0 then
		error("[VitalsHUDController] Vitals safe margin configuration is invalid")
	end
	if
		OXYGEN_WARNING_CONFIG.NAME == ""
		or OXYGEN_WARNING_CONFIG.METER_PULSE_SECONDS <= 0
		or OXYGEN_WARNING_CONFIG.METER_PULSE_MIN_ALPHA <= 0
		or OXYGEN_WARNING_CONFIG.METER_PULSE_MIN_ALPHA > 1
		or GENERAL_AUDIO_CONFIG.FOLDER_NAME == ""
		or GENERAL_AUDIO_CONFIG.OXYGEN_WARNING_SOUND_NAME == ""
	then
		error("[VitalsHUDController] Low-oxygen warning configuration is invalid")
	end

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gameHUDInstance = playerGui:WaitForChild("GameHUD")
	if not gameHUDInstance:IsA("ScreenGui") then
		error("[VitalsHUDController] PlayerGui.GameHUD must be a ScreenGui")
	end
	gameHUD = gameHUDInstance
	local duplicateOxygenWarning = gameHUD:FindFirstChild(OXYGEN_WARNING_CONFIG.NAME)
	if duplicateOxygenWarning ~= nil then
		duplicateOxygenWarning:Destroy()
	end
	bindOxygenWarningSound()

	bindStatusHud(gameHUD)
	VisorController.OnLocalPresentationChanged(updateStatusPosition)
	local gameMap = workspace:WaitForChild("GameMap")
	generatorMarker = gameMap:WaitForChild("GeneratorMarker") :: BasePart

	hungerWarning = expectTextLabel(gameHUD, "HungerWarning")
	hungerWarning.Visible = false
	hungerWarning.BackgroundTransparency = 1
	hungerWarning.TextTransparency = 1
	hungerWarning.TextStrokeTransparency = 1
	local function bindHungerWarningDismiss(): ()
		local warning = hungerWarning
		local dismiss = Instance.new("TextButton")
		dismiss.Name = "DismissHungerWarning"
		dismiss.Text = ""
		dismiss.BackgroundTransparency = 1
		dismiss.BorderSizePixel = 0
		dismiss.AutoButtonColor = false
		dismiss.Selectable = false
		dismiss.Size = UDim2.fromScale(1, 1)
		dismiss.ZIndex = warning.ZIndex + 10
		dismiss.Parent = warning
		dismiss.Activated:Connect(function(): ()
			if hungerWarning == warning and hungerWarningVisible then
				dismissHungerWarning()
			end
		end)
	end
	bindHungerWarningDismiss()
	local function updateWarningLayout()
		local camera = workspace.CurrentCamera
		local viewport = if camera then camera.ViewportSize else gameHUD.AbsoluteSize
		local runtime = require(script.Parent.Parent.UI.MoonRuntime)
		runtime.WarningLayout(hungerWarning, viewport, false)
	end
	hungerWarning:GetPropertyChangedSignal("Visible"):Connect(updateWarningLayout)
	updateWarningLayout()

	local damageOverlay = playerGui:WaitForChild("DamageOverlayGui")
	if not damageOverlay:IsA("ScreenGui") then
		error("[VitalsHUDController] PlayerGui.DamageOverlayGui must be a ScreenGui")
	end
	if not HUDConfig.LEGACY_ENABLED.DAMAGE_FLASH then
		damageOverlay.Enabled = false
	end
	damageFlash = damageOverlay:WaitForChild("DamageFlash") :: CanvasGroup
	damageFlash.Visible = true
	damageFlash.GroupTransparency = 1

	localPlayer:GetAttributeChangedSignal("Oxygen"):Connect(updateOxygen)
	localPlayer:GetAttributeChangedSignal("IsInsideShield"):Connect(updateOxygen)
	localPlayer:GetAttributeChangedSignal("MaxOxygen"):Connect(updateOxygen)
	localPlayer:GetAttributeChangedSignal("RunParticipant"):Connect(updateOxygen)
	localPlayer:GetAttributeChangedSignal("ActiveRunId"):Connect(updateOxygen)
	localPlayer:GetAttributeChangedSignal(OXYGEN_TIER_ATTRIBUTE_NAME):Connect(updateOxygen)
	localPlayer:GetAttributeChangedSignal("Hunger"):Connect(updateHunger)
	localPlayer:GetAttributeChangedSignal("MaxHunger"):Connect(updateHunger)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(function()
		updateOxygen()
		updateHunger()
	end)
	localPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(handleReducedMotionChanged)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(handleTouchCapabilityChanged)
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindViewportSize)
	workspace:GetAttributeChangedSignal("RunState"):Connect(function()
		updateOxygen()
		updateHunger()
	end)
	local openingAttributes = GameConfig.RUN_OPENING.ATTRIBUTES
	workspace:GetAttributeChangedSignal(openingAttributes.REVISION):Connect(updateOpeningPresentation)
	workspace:GetAttributeChangedSignal(openingAttributes.VITALS_REVEAL_ENDS_AT):Connect(updateOpeningPresentation)
	workspace
		:GetAttributeChangedSignal(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME)
		:Connect(updateOpeningPresentation)
	workspace:GetAttributeChangedSignal(openingAttributes.PHASE):Connect(function()
		task.defer(function()
			if workspace:GetAttribute(openingAttributes.REVISION) == nil then
				updateOpeningPresentation()
			end
		end)
	end)
	generatorMarker
		:GetAttributeChangedSignal(GameConfig.GENERATOR.VISUALS.STARTUP_POWER_RESTORED_ATTRIBUTE_NAME)
		:Connect(updateOpeningPresentation)
	bindViewportSize()
	localPlayer.CharacterAdded:Connect(function(character)
		task.spawn(bindCharacter, character)
	end)

	local character = localPlayer.Character
	if character then
		task.spawn(bindCharacter, character)
	else
		setMeterRatio(healthMeter, 0, false)
		healthValue.Text = "0%"
	end
	updateOxygen(false)
	updateHunger(false)
	updateOpeningPresentation()
	playerGui.ChildAdded:Connect(function(child: Instance)
		if not child:IsA("ScreenGui") or child.Name ~= "GameHUD" then
			return
		end
		task.spawn(function()
			bindStatusHud(child)
			dismissHungerWarning()
			hungerWarning = expectTextLabel(child, "HungerWarning")
			VisualSystem.SetHungerWarning(hungerWarning, false, hungerWarningStarving)
			bindHungerWarningDismiss()
			hungerWarning:GetPropertyChangedSignal("Visible"):Connect(updateWarningLayout)
			updateWarningLayout()
			if child.Parent ~= playerGui then
				return
			end
			if localPlayer.Character ~= nil then
				task.spawn(bindCharacter, localPlayer.Character)
			end
			updateOxygen(false)
			updateHunger(false)
			updateOpeningPresentation()
		end)
	end)

	-- Three meter tweens and one warning pulse; oxygen text only allocates when its rounded value changes.
	RunService.RenderStepped:Connect(function(deltaTime)
		-- Only during the bounded reveal: reuse captured transparency entries and current safe-area target.
		if openingRevealActive then
			local remaining = math.max(0, openingRevealEndsAt - workspace:GetServerTimeNow())
			local alpha = if localPlayer:GetAttribute("ReducedHudMotion") == true
				then 1
				else 1 - math.clamp(remaining / GameConfig.RUN_OPENING.REFUELING.VITALS_REVEAL_SECONDS, 0, 1)
			alpha = TweenService:GetValue(alpha, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			openingFade.SetAlpha(alpha)
			local target = getStatusPosition(VISOR_HUD.PRESENTATION_ENABLED and VisorController.IsLocalVisorClosed())
			status.Position = target
				+ UDim2.fromOffset(0, (1 - alpha) * GameConfig.ONBOARDING_PRESENTATION.VITALS_SLIDE_PIXELS)
			if alpha >= 1 then
				openingRevealActive = false
			end
		end
		stepMeterTween(oxygenMeter, deltaTime)
		if oxygenRecoveryMaximum ~= nil then
			updateOxygenText(oxygenMeter.displayedRatio * oxygenRecoveryMaximum, oxygenRecoveryMaximum)
		end
		stepMeterTween(healthMeter, deltaTime)
		stepMeterTween(hungerMeter, deltaTime)
		updateOxygenPulse(deltaTime)
	end)
end

return VitalsHUDController
