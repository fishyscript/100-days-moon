--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local VisorController = require(script.Parent.VisorController)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)
local VISOR = GameConfig.VISOR
local VISOR_HUD = VISOR.HUD

local localPlayer = Players.LocalPlayer

local VitalsHUDController = {
	Priority = 72,
}

local STATUS_REFERENCE_VIEWPORT_HEIGHT = 540
local STATUS_MIN_SCALE = 0.6
local STATUS_NORMAL_POSITION = UDim2.fromScale(0.14, 0.823)
local STATUS_VISOR_DOWN_POSITION = UDim2.fromScale(0.17, 0.75)
local STATUS_TOUCH_NORMAL_POSITION = UDim2.fromScale(0.14, 0.52)
local STATUS_TOUCH_VISOR_DOWN_POSITION = UDim2.fromScale(0.17, 0.447)
local METER_RATIO_EPSILON = 0.0001

type RadialMeter = {
	leftMask: UIGradient,
	rightMask: UIGradient,
	displayedRatio: number,
	startRatio: number,
	targetRatio: number,
	elapsed: number,
	tweening: boolean,
}

local hungerWarning: TextLabel
local damageFlash: CanvasGroup
local status: Frame
local statusScale: UIScale
local oxygenMeter: RadialMeter
local healthMeter: RadialMeter
local hungerMeter: RadialMeter
local oxygenValue: TextLabel

local healthChangedConnection: RBXScriptConnection? = nil
local maxHealthChangedConnection: RBXScriptConnection? = nil
local lastHealth: number? = nil
local characterGeneration = 0
local viewportChangedConnection: RBXScriptConnection? = nil
local statusPositionTween: Tween? = nil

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

local function expectUIScale(parent: Instance, name: string): UIScale
	local child = parent:WaitForChild(name)
	if not child:IsA("UIScale") then
		error(`[VitalsHUDController] Expected {child:GetFullName()} to be a UIScale`, 2)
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

	return {
		leftMask = expectGradient(leftFill, "Mask"),
		rightMask = expectGradient(rightFill, "Mask"),
		displayedRatio = 1,
		startRatio = 1,
		targetRatio = 1,
		elapsed = 0,
		tweening = false,
	}
end

local function applyMeterRatio(meter: RadialMeter, ratio: number)
	local progress = math.clamp(ratio, 0, 1)
	local firstHalf = math.clamp(progress * 2, 0, 1)
	local secondHalf = math.clamp((progress - 0.5) * 2, 0, 1)

	-- Fill counterclockwise from 12 o'clock: the left half draws first, then
	-- the right half completes the sweep. The hard alpha masks live in Studio.
	meter.leftMask.Rotation = 360 - firstHalf * 180
	meter.rightMask.Rotation = 180 - secondHalf * 180
end

local function setMeterRatio(meter: RadialMeter, ratio: number, animate: boolean)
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

	meter.elapsed = math.min(meter.elapsed + deltaTime, VISOR_HUD.VITALS_METER_TWEEN_SECONDS)
	local alpha = TweenService:GetValue(
		meter.elapsed / VISOR_HUD.VITALS_METER_TWEEN_SECONDS,
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out
	)
	meter.displayedRatio = meter.startRatio + (meter.targetRatio - meter.startRatio) * alpha
	applyMeterRatio(meter, meter.displayedRatio)

	if meter.elapsed >= VISOR_HUD.VITALS_METER_TWEEN_SECONDS then
		finishMeterTween(meter)
	end
end

local function updateResponsiveScale()
	local camera = workspace.CurrentCamera
	local viewportHeight = if camera then camera.ViewportSize.Y else STATUS_REFERENCE_VIEWPORT_HEIGHT
	statusScale.Scale = math.clamp(viewportHeight / STATUS_REFERENCE_VIEWPORT_HEIGHT, STATUS_MIN_SCALE, 1)
end

local function getStatusPosition(visorDown: boolean): UDim2
	if UserInputService.TouchEnabled then
		return if visorDown then STATUS_TOUCH_VISOR_DOWN_POSITION else STATUS_TOUCH_NORMAL_POSITION
	end
	return if visorDown then STATUS_VISOR_DOWN_POSITION else STATUS_NORMAL_POSITION
end

local function cancelStatusPositionTween()
	if statusPositionTween then
		statusPositionTween:Cancel()
		statusPositionTween = nil
	end
end

local function updateStatusPosition(visorDown: boolean, animate: boolean)
	local targetPosition = getStatusPosition(visorDown)
	cancelStatusPositionTween()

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

local function handleReducedMotionChanged()
	if localPlayer:GetAttribute("ReducedHudMotion") == true then
		finishMeterTween(oxygenMeter)
		finishMeterTween(healthMeter)
		finishMeterTween(hungerMeter)
	end
	updateStatusPosition(VisorController.IsLocalVisorClosed(), false)
end

local function handleTouchCapabilityChanged()
	updateStatusPosition(VisorController.IsLocalVisorClosed(), false)
end

local function bindViewportCamera()
	if viewportChangedConnection then
		viewportChangedConnection:Disconnect()
		viewportChangedConnection = nil
	end

	local camera = workspace.CurrentCamera
	if camera then
		viewportChangedConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateResponsiveScale)
	end
	updateResponsiveScale()
end

local function numberAttribute(name: string, fallback: number): number
	local value = localPlayer:GetAttribute(name)
	if typeof(value) == "number" and value == value then
		return value
	end
	return fallback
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

local function updateOxygen(animate: boolean?)
	local maximum = math.max(numberAttribute("MaxOxygen", GameConfig.OXYGEN.MAX), 1)
	local value = math.clamp(numberAttribute("Oxygen", maximum), 0, maximum)
	setMeterRatio(oxygenMeter, value / maximum, animate ~= false and shouldAnimateMeters())
	oxygenValue.Text = tostring(math.floor(value + 0.5))
end

local function updateHunger(animate: boolean?)
	local maxHunger = math.max(numberAttribute("MaxHunger", GameConfig.HUNGER.MAX), 1)
	local hunger = math.clamp(numberAttribute("Hunger", maxHunger), 0, maxHunger)
	local hungerRatio = hunger / maxHunger
	local critical = hungerRatio <= GameConfig.HUNGER.LOW_WARNING_RATIO
	setMeterRatio(hungerMeter, hungerRatio, animate ~= false and shouldAnimateMeters())

	local shouldWarn = workspace:GetAttribute("RunState") == "Active"
		and localPlayer:GetAttribute("IsAlive") == true
		and critical
	VisualSystem.SetHungerWarning(hungerWarning, shouldWarn, hunger <= 0)
end

local function bindCharacter(character: Model)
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
	lastHealth = humanoid.Health
	setMeterRatio(healthMeter, if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 0, false)

	healthChangedConnection = humanoid.HealthChanged:Connect(function(health)
		local previousHealth = lastHealth
		lastHealth = health
		setMeterRatio(
			healthMeter,
			if humanoid.MaxHealth > 0 then health / humanoid.MaxHealth else 0,
			shouldAnimateMeters()
		)
		if previousHealth ~= nil and health < previousHealth then
			VisualSystem.FlashDamage(damageFlash)
		end
	end)
	maxHealthChangedConnection = humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function()
		setMeterRatio(
			healthMeter,
			if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 0,
			shouldAnimateMeters()
		)
	end)
end

function VitalsHUDController.Init()
	if VISOR_HUD.VITALS_METER_TWEEN_SECONDS <= 0 then
		error("[VitalsHUDController] Radial meter configuration is invalid")
	end

	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gameHUD = playerGui:WaitForChild("GameHUD")
	if not gameHUD:IsA("ScreenGui") then
		error("[VitalsHUDController] PlayerGui.GameHUD must be a ScreenGui")
	end

	status = expectFrame(gameHUD, "Status")
	statusScale = expectUIScale(status, "ResponsiveScale")
	oxygenMeter = bindMeter("Oxygen Dial / Status Ring")
	healthMeter = bindMeter("Health Dial / Status Ring")
	hungerMeter = bindMeter("Food Dial / Status Ring")
	oxygenValue = expectTextLabel(status, "Oxygen Dial / Value")
	bindViewportCamera()
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindViewportCamera)
	VisorController.OnLocalPresentationChanged(updateStatusPosition)
	updateStatusPosition(VisorController.IsLocalVisorClosed(), false)
	status.Visible = true
	status:SetAttribute("RadialVitalsBound", true)

	hungerWarning = expectTextLabel(gameHUD, "HungerWarning")
	hungerWarning.Visible = false
	hungerWarning.BackgroundTransparency = 1
	hungerWarning.TextTransparency = 1
	hungerWarning.TextStrokeTransparency = 1

	local damageOverlay = playerGui:WaitForChild("DamageOverlayGui")
	if not damageOverlay:IsA("ScreenGui") then
		error("[VitalsHUDController] PlayerGui.DamageOverlayGui must be a ScreenGui")
	end
	damageFlash = damageOverlay:WaitForChild("DamageFlash") :: CanvasGroup
	damageFlash.Visible = true
	damageFlash.GroupTransparency = 1

	localPlayer:GetAttributeChangedSignal("Oxygen"):Connect(updateOxygen)
	localPlayer:GetAttributeChangedSignal("MaxOxygen"):Connect(updateOxygen)
	localPlayer:GetAttributeChangedSignal("Hunger"):Connect(updateHunger)
	localPlayer:GetAttributeChangedSignal("MaxHunger"):Connect(updateHunger)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateHunger)
	localPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(handleReducedMotionChanged)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(handleTouchCapabilityChanged)
	workspace:GetAttributeChangedSignal("RunState"):Connect(updateHunger)
	localPlayer.CharacterAdded:Connect(function(character)
		task.spawn(bindCharacter, character)
	end)

	local character = localPlayer.Character
	if character then
		task.spawn(bindCharacter, character)
	else
		setMeterRatio(healthMeter, 0, false)
	end
	updateOxygen(false)
	updateHunger(false)

	-- Three meters, six gradient mutations, and no per-frame allocations.
	RunService.RenderStepped:Connect(function(deltaTime)
		stepMeterTween(oxygenMeter, deltaTime)
		stepMeterTween(healthMeter, deltaTime)
		stepMeterTween(hungerMeter, deltaTime)
	end)
end

return VitalsHUDController
