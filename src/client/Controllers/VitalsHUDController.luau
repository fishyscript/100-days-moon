--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local VisualSystem = require(script.Parent.Parent.UI.VisualSystem)

local localPlayer = Players.LocalPlayer

local VitalsHUDController = {
	Priority = 72,
}

local hungerWarning: TextLabel
local damageFlash: CanvasGroup

local healthChangedConnection: RBXScriptConnection? = nil
local lastHealth: number? = nil
local characterGeneration = 0

local function disconnectHumanoid()
	if healthChangedConnection then
		healthChangedConnection:Disconnect()
		healthChangedConnection = nil
	end
	lastHealth = nil
end

local function updateHunger()
	local value = localPlayer:GetAttribute("Hunger")
	local maxValue = localPlayer:GetAttribute("MaxHunger")
	local maxHunger = if type(maxValue) == "number" and maxValue > 0 then maxValue else GameConfig.HUNGER.MAX
	local hunger = if type(value) == "number" then math.clamp(value, 0, maxHunger) else maxHunger
	local hungerRatio = hunger / maxHunger
	local critical = hungerRatio <= GameConfig.HUNGER.LOW_WARNING_RATIO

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

	healthChangedConnection = humanoid.HealthChanged:Connect(function(health)
		local previousHealth = lastHealth
		lastHealth = health
		if previousHealth ~= nil and health < previousHealth then
			VisualSystem.FlashDamage(damageFlash)
		end
	end)
end

function VitalsHUDController.Init()
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local gameHUD = playerGui:WaitForChild("GameHUD")
	if not gameHUD:IsA("ScreenGui") then
		error("[VitalsHUDController] PlayerGui.GameHUD must be a ScreenGui")
	end

	hungerWarning = gameHUD:WaitForChild("HungerWarning") :: TextLabel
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

	localPlayer:GetAttributeChangedSignal("Hunger"):Connect(updateHunger)
	localPlayer:GetAttributeChangedSignal("MaxHunger"):Connect(updateHunger)
	localPlayer:GetAttributeChangedSignal("IsAlive"):Connect(updateHunger)
	workspace:GetAttributeChangedSignal("RunState"):Connect(updateHunger)
	localPlayer.CharacterAdded:Connect(function(character)
		task.spawn(bindCharacter, character)
	end)

	local character = localPlayer.Character
	if character then
		task.spawn(bindCharacter, character)
	end
	updateHunger()
end

return VitalsHUDController
