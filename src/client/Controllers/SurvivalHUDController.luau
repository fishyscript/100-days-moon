--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)

local localPlayer = Players.LocalPlayer

local SurvivalHUDController = {
	Priority = 70,
}

local DAY_TRANSITION_VISIBLE_STROKE_TRANSPARENCY = 0.35

local dayLabel: TextLabel
local levelLabel: TextLabel
local shieldPanel: GuiObject
local oxygenFill: Frame
local oxygenLabel: TextLabel
local oxygenBar: GuiObject
local resultOverlay: Frame
local resultLabel: TextLabel
local dayTransitionLabel: TextLabel
local dayTransitionScale: UIScale
local generatorMarker: BasePart
local gameHUD: ScreenGui
local viewportConnection: RBXScriptConnection? = nil
local dayPulseTween: Tween? = nil
local dayTransitionTextTween: Tween? = nil
local dayTransitionScaleTween: Tween? = nil
local dayTransitionGeneration = 0
local dayTransitionRunning = false
local dayTransitionFadingOut = false
local dayTransitionDisplayedDay = 1
local dayTransitionTargetDay = 1
local lastRenderedDay: number? = nil

local function updateLayout()
	local currentCamera = workspace.CurrentCamera
	local viewportSize = if currentCamera ~= nil then currentCamera.ViewportSize else Vector2.new(1280, 720)
	VisualSystem.UpdateLayout(gameHUD, viewportSize, UserInputService.TouchEnabled)
end

local function bindCurrentCamera()
	local previousViewportConnection = viewportConnection
	if previousViewportConnection ~= nil then
		previousViewportConnection:Disconnect()
		viewportConnection = nil
	end

	local currentCamera = workspace.CurrentCamera
	if currentCamera ~= nil then
		viewportConnection = currentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(updateLayout)
	end

	updateLayout()
end

local function pulseDayLabel()
	local previousDayTween = dayPulseTween
	if previousDayTween ~= nil then
		previousDayTween:Cancel()
	end

	dayLabel.TextTransparency = 0.32
	local tween = TweenService:Create(
		dayLabel,
		TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ TextTransparency = 0 }
	)
	dayPulseTween = tween
	tween:Play()
end

local function cancelDayTransitionTweens()
	local scaleTween = dayTransitionScaleTween
	dayTransitionScaleTween = nil
	if scaleTween ~= nil then
		scaleTween:Cancel()
	end

	-- The text tween is awaited by the sequence, so cancel it only after the
	-- companion scale tween has been fully detached.
	local textTween = dayTransitionTextTween
	dayTransitionTextTween = nil
	if textTween ~= nil then
		textTween:Cancel()
	end
end

local function cancelDayTransition(resetDay: number)
	dayTransitionGeneration += 1
	dayTransitionRunning = false
	dayTransitionFadingOut = false
	dayTransitionDisplayedDay = resetDay
	dayTransitionTargetDay = resetDay
	cancelDayTransitionTweens()
	dayTransitionLabel.Visible = false
	dayTransitionLabel.TextTransparency = 1
	dayTransitionLabel.TextStrokeTransparency = 1
	dayTransitionScale.Scale = 1
end

local function playDayTransitionTween(
	duration: number,
	easingStyle: Enum.EasingStyle,
	easingDirection: Enum.EasingDirection,
	textTransparency: number,
	scale: number
): Enum.PlaybackState
	cancelDayTransitionTweens()

	local tweenInfo = TweenInfo.new(duration, easingStyle, easingDirection)
	local textTween = TweenService:Create(dayTransitionLabel, tweenInfo, {
		TextTransparency = textTransparency,
		TextStrokeTransparency = if textTransparency >= 1 then 1 else DAY_TRANSITION_VISIBLE_STROKE_TRANSPARENCY,
	})
	local scaleTween = TweenService:Create(dayTransitionScale, tweenInfo, {
		Scale = scale,
	})
	dayTransitionTextTween = textTween
	dayTransitionScaleTween = scaleTween
	textTween:Play()
	scaleTween:Play()

	local playbackState = textTween.Completed:Wait()
	if dayTransitionTextTween == textTween then
		dayTransitionTextTween = nil
	end
	if dayTransitionScaleTween == scaleTween then
		dayTransitionScaleTween = nil
	end
	return playbackState
end

local function runDayTransition(startDay: number, generation: number)
	dayTransitionDisplayedDay = startDay
	dayTransitionLabel.Text = `DAY: {startDay}`
	dayTransitionLabel.TextTransparency = 1
	dayTransitionLabel.TextStrokeTransparency = 1
	dayTransitionScale.Scale = 0.92
	dayTransitionLabel.Visible = true

	playDayTransitionTween(
		GameConfig.HUD.DAY_TRANSITION_FADE_IN_SECONDS,
		Enum.EasingStyle.Quint,
		Enum.EasingDirection.Out,
		0,
		1
	)
	if generation ~= dayTransitionGeneration then
		return
	end

	while true do
		while dayTransitionDisplayedDay < dayTransitionTargetDay do
			dayTransitionDisplayedDay += 1
			dayTransitionLabel.Text = `DAY: {dayTransitionDisplayedDay}`
			dayTransitionScale.Scale = 0.94
			playDayTransitionTween(
				GameConfig.HUD.DAY_TRANSITION_TICK_SECONDS,
				Enum.EasingStyle.Back,
				Enum.EasingDirection.Out,
				0,
				1
			)
			if generation ~= dayTransitionGeneration then
				return
			end
		end

		task.wait(GameConfig.HUD.DAY_TRANSITION_HOLD_SECONDS)
		if generation ~= dayTransitionGeneration then
			return
		elseif dayTransitionDisplayedDay < dayTransitionTargetDay then
			continue
		end

		dayTransitionFadingOut = true
		local fadeState = playDayTransitionTween(
			GameConfig.HUD.DAY_TRANSITION_FADE_OUT_SECONDS,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In,
			1,
			0.98
		)
		dayTransitionFadingOut = false
		if generation ~= dayTransitionGeneration then
			return
		elseif dayTransitionDisplayedDay < dayTransitionTargetDay then
			dayTransitionLabel.TextTransparency = 0
			dayTransitionLabel.TextStrokeTransparency = DAY_TRANSITION_VISIBLE_STROKE_TRANSPARENCY
			dayTransitionScale.Scale = 1
			continue
		elseif fadeState ~= Enum.PlaybackState.Completed then
			continue
		end

		dayTransitionLabel.Visible = false
		dayTransitionRunning = false
		return
	end
end

local function queueDayTransition(previousDay: number, currentDay: number)
	dayTransitionTargetDay = math.max(dayTransitionTargetDay, currentDay)
	if dayTransitionRunning then
		if dayTransitionFadingOut then
			cancelDayTransitionTweens()
		end
		return
	end

	dayTransitionGeneration += 1
	dayTransitionRunning = true
	local generation = dayTransitionGeneration
	task.spawn(runDayTransition, previousDay, generation)
end

local function updateDay()
	local day = workspace:GetAttribute("CurrentDay")
	local currentDay = if type(day) == "number" and day == day
		then math.clamp(math.floor(day), 1, GameConfig.RUN.TOTAL_DAYS_TO_WIN)
		else 1
	dayLabel.Text = `DAY {currentDay} / {GameConfig.RUN.TOTAL_DAYS_TO_WIN}`

	local previousDay = lastRenderedDay
	if previousDay ~= nil and currentDay ~= previousDay then
		pulseDayLabel()
		if currentDay > previousDay then
			queueDayTransition(previousDay, currentDay)
		else
			cancelDayTransition(currentDay)
		end
	end
	lastRenderedDay = currentDay
end

local function updateGenerator()
	local level = generatorMarker:GetAttribute("Level")
	local fuel = generatorMarker:GetAttribute("FuelPercent")
	local active = generatorMarker:GetAttribute("IsActive") == true
	local currentLevel = if type(level) == "number" then level else GameConfig.GENERATOR.STARTING_LEVEL
	local fuelPercent = if type(fuel) == "number" then math.clamp(fuel, 0, GameConfig.GENERATOR.MAX_FUEL_PERCENT) else 0
	local fuelRatio = fuelPercent / GameConfig.GENERATOR.MAX_FUEL_PERCENT
	levelLabel.Text = `GENERATOR L{currentLevel}`
	VisualSystem.UpdateGeneratorState(shieldPanel, active, fuelRatio)
end

local function updateOxygen()
	local value = localPlayer:GetAttribute("Oxygen")
	local oxygen = if type(value) == "number"
		then math.clamp(value, 0, GameConfig.OXYGEN.MAX)
		else GameConfig.OXYGEN.MAX
	local oxygenRatio = oxygen / GameConfig.OXYGEN.MAX
	local critical = oxygenRatio <= 0.25
	local oxygenColor = if critical then Color3.fromRGB(226, 80, 80) else Color3.fromRGB(82, 221, 227)
	oxygenLabel.Text = `O2 {math.floor(oxygen + 0.5)}`
	VisualSystem.UpdateProgress(oxygenFill, oxygenRatio, oxygenColor)
	VisualSystem.UpdateOxygenState(oxygenBar, critical)
end

local function updateRunState()
	local state = workspace:GetAttribute("RunState")
	if state == "Won" then
		resultLabel.Text = "DAY 100 SURVIVED"
		resultLabel.TextColor3 = Color3.fromRGB(116, 236, 168)
	elseif state == "Lost" then
		resultLabel.Text = "RUN LOST"
		resultLabel.TextColor3 = Color3.fromRGB(242, 112, 112)
		cancelDayTransition(lastRenderedDay or 1)
	end

	local resultState = if state == "Won" or state == "Lost" then state else nil
	VisualSystem.ShowResult(resultOverlay, resultLabel, resultState)
end

function SurvivalHUDController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gameHUDInstance = playerGui:WaitForChild("GameHUD")
	if not gameHUDInstance:IsA("ScreenGui") then
		error("[SurvivalHUDController] PlayerGui.GameHUD must be a ScreenGui")
	end
	gameHUD = gameHUDInstance
	dayLabel = gameHUD:WaitForChild("DayLabel") :: TextLabel
	dayTransitionLabel = gameHUD:WaitForChild("DayTransitionLabel") :: TextLabel
	dayTransitionScale = dayTransitionLabel:WaitForChild("MissionControlScale") :: UIScale
	dayTransitionLabel.Visible = false
	dayTransitionLabel.TextTransparency = 1
	dayTransitionLabel.TextStrokeTransparency = 1
	dayTransitionScale.Scale = 1

	shieldPanel = gameHUD:WaitForChild("ShieldPanel") :: GuiObject
	levelLabel = shieldPanel:WaitForChild("LevelLabel") :: TextLabel
	local fuelBar = shieldPanel:WaitForChild("FuelBar")
	fuelBar:WaitForChild("Fill")

	oxygenBar = gameHUD:WaitForChild("OxygenBar") :: GuiObject
	oxygenFill = oxygenBar:WaitForChild("Fill") :: Frame
	oxygenLabel = oxygenBar:WaitForChild("OxygenLabel") :: TextLabel

	resultOverlay = gameHUD:WaitForChild("ResultOverlay") :: Frame
	resultLabel = resultOverlay:WaitForChild("ResultLabel") :: TextLabel

	local gameMap = workspace:WaitForChild("GameMap")
	generatorMarker = gameMap:WaitForChild("GeneratorMarker") :: BasePart

	VisualSystem.ApplyGameHUD(gameHUD)
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCurrentCamera)
	UserInputService:GetPropertyChangedSignal("TouchEnabled"):Connect(updateLayout)
	bindCurrentCamera()

	workspace:GetAttributeChangedSignal("CurrentDay"):Connect(updateDay)
	workspace:GetAttributeChangedSignal("RunState"):Connect(updateRunState)
	localPlayer:GetAttributeChangedSignal("Oxygen"):Connect(updateOxygen)
	generatorMarker:GetAttributeChangedSignal("Level"):Connect(updateGenerator)
	generatorMarker:GetAttributeChangedSignal("FuelPercent"):Connect(updateGenerator)
	generatorMarker:GetAttributeChangedSignal("IsActive"):Connect(updateGenerator)

	updateDay()
	updateGenerator()
	updateOxygen()
	updateRunState()
end

return SurvivalHUDController
