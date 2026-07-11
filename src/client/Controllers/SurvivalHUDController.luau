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

local levelLabel: TextLabel
local shieldPanel: GuiObject
local resultOverlay: Frame
local resultLabel: TextLabel
local dayTransition: Frame
local dayTransitionKicker: TextLabel
local dayTransitionValue: TextLabel
local dayTransitionPhase: TextLabel
local dayTransitionScale: UIScale
local dayTransitionStroke: UIStroke? = nil
local dayTransitionBackgroundTransparency = 0
local dayTransitionStrokeTransparency = 0
local generatorMarker: BasePart
local gameHUD: ScreenGui
local viewportConnection: RBXScriptConnection? = nil
local dayTransitionTweens: { Tween } = {}
local dayTransitionPrimaryTween: Tween? = nil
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

local function cancelDayTransitionTweens()
	dayTransitionPrimaryTween = nil
	local tweens = dayTransitionTweens
	dayTransitionTweens = {}
	for _, tween in tweens do
		tween:Cancel()
	end
end

local function transitionPanelTransparency(textTransparency: number): number
	return dayTransitionBackgroundTransparency + (1 - dayTransitionBackgroundTransparency) * textTransparency
end

local function transitionStrokeTransparency(textTransparency: number): number
	return dayTransitionStrokeTransparency + (1 - dayTransitionStrokeTransparency) * textTransparency
end

local function applyDayTransitionTransparency(textTransparency: number)
	dayTransitionValue.TextTransparency = textTransparency
	dayTransitionKicker.TextTransparency = math.clamp(textTransparency + 0.08, 0, 1)
	dayTransitionPhase.TextTransparency = math.clamp(textTransparency + 0.12, 0, 1)
	dayTransition.BackgroundTransparency = transitionPanelTransparency(textTransparency)
	if dayTransitionStroke then
		dayTransitionStroke.Transparency = transitionStrokeTransparency(textTransparency)
	end
end

local function cancelDayTransition(resetDay: number)
	dayTransitionGeneration += 1
	dayTransitionRunning = false
	dayTransitionFadingOut = false
	dayTransitionDisplayedDay = resetDay
	dayTransitionTargetDay = resetDay
	cancelDayTransitionTweens()
	dayTransition.Visible = false
	applyDayTransitionTransparency(1)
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
	local valueTween = TweenService:Create(dayTransitionValue, tweenInfo, {
		TextTransparency = textTransparency,
	})
	local kickerTween = TweenService:Create(dayTransitionKicker, tweenInfo, {
		TextTransparency = math.clamp(textTransparency + 0.08, 0, 1),
	})
	local phaseTween = TweenService:Create(dayTransitionPhase, tweenInfo, {
		TextTransparency = math.clamp(textTransparency + 0.12, 0, 1),
	})
	local panelTween = TweenService:Create(dayTransition, tweenInfo, {
		BackgroundTransparency = transitionPanelTransparency(textTransparency),
	})
	local scaleTween = TweenService:Create(dayTransitionScale, tweenInfo, {
		Scale = scale,
	})
	local tweens: { Tween } = { valueTween, kickerTween, phaseTween, panelTween, scaleTween }
	if dayTransitionStroke then
		table.insert(
			tweens,
			TweenService:Create(dayTransitionStroke, tweenInfo, {
				Transparency = transitionStrokeTransparency(textTransparency),
			})
		)
	end
	dayTransitionTweens = tweens
	dayTransitionPrimaryTween = valueTween
	for _, tween in tweens do
		tween:Play()
	end

	local playbackState = valueTween.Completed:Wait()
	if dayTransitionPrimaryTween == valueTween then
		dayTransitionPrimaryTween = nil
		dayTransitionTweens = {}
	end
	return playbackState
end

local function runDayTransition(startDay: number, generation: number)
	dayTransitionDisplayedDay = startDay
	dayTransitionValue.Text = `DAY: {startDay}`
	dayTransitionPhase.Text = "SUNRISE"
	applyDayTransitionTransparency(1)
	dayTransitionScale.Scale = 0.92
	dayTransition.Visible = true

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
			dayTransitionValue.Text = `DAY: {dayTransitionDisplayedDay}`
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
			applyDayTransitionTransparency(0)
			dayTransitionScale.Scale = 1
			continue
		elseif fadeState ~= Enum.PlaybackState.Completed then
			continue
		end

		dayTransition.Visible = false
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
	local previousDay = lastRenderedDay
	if previousDay ~= nil and currentDay ~= previousDay then
		if currentDay > previousDay and workspace:GetAttribute("RunState") == "Active" then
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

local function updateRunState()
	local state = workspace:GetAttribute("RunState")
	if state == "Won" then
		resultLabel.Text = "DAY 100 SURVIVED"
		resultLabel.TextColor3 = Color3.fromRGB(116, 236, 168)
		cancelDayTransition(lastRenderedDay or GameConfig.RUN.TOTAL_DAYS_TO_WIN)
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

	local moonHUD = playerGui:WaitForChild("MoonHUD")
	if not moonHUD:IsA("ScreenGui") then
		error("[SurvivalHUDController] PlayerGui.MoonHUD must be a ScreenGui")
	end
	local moonRoot = moonHUD:WaitForChild("Root")
	dayTransition = moonRoot:WaitForChild("DayTransition") :: Frame
	dayTransitionKicker = dayTransition:WaitForChild("Kicker") :: TextLabel
	dayTransitionValue = dayTransition:WaitForChild("Value") :: TextLabel
	dayTransitionPhase = dayTransition:WaitForChild("Phase") :: TextLabel
	dayTransitionScale = dayTransition:WaitForChild("TransitionScale") :: UIScale
	local transitionStroke = dayTransition:FindFirstChild("Stroke")
	if transitionStroke and transitionStroke:IsA("UIStroke") then
		dayTransitionStroke = transitionStroke
		dayTransitionStrokeTransparency = transitionStroke.Transparency
	end
	dayTransitionBackgroundTransparency = dayTransition.BackgroundTransparency
	dayTransition.Visible = false
	applyDayTransitionTransparency(1)
	dayTransitionScale.Scale = 1

	shieldPanel = gameHUD:WaitForChild("ShieldPanel") :: GuiObject
	levelLabel = shieldPanel:WaitForChild("LevelLabel") :: TextLabel
	local fuelBar = shieldPanel:WaitForChild("FuelBar")
	fuelBar:WaitForChild("Fill")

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
	generatorMarker:GetAttributeChangedSignal("Level"):Connect(updateGenerator)
	generatorMarker:GetAttributeChangedSignal("FuelPercent"):Connect(updateGenerator)
	generatorMarker:GetAttributeChangedSignal("IsActive"):Connect(updateGenerator)

	updateDay()
	updateGenerator()
	updateRunState()
end

return SurvivalHUDController
