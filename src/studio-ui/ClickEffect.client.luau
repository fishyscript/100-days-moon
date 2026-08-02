--!strict

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")
local playerScripts = localPlayer:WaitForChild("PlayerScripts")
local clientFolder = playerScripts:WaitForChild("Client")
local controllersFolder = clientFolder:WaitForChild("Controllers")
local cameraControllerModule = controllersFolder:WaitForChild("CameraModeController")
if not cameraControllerModule:IsA("ModuleScript") then
	error("[ClickEffect] Client.Controllers.CameraModeController must be a ModuleScript", 2)
end
local CameraModeController = require(cameraControllerModule)
local helmetControllerModule = controllersFolder:WaitForChild("HelmetVisorHUDController")
if not helmetControllerModule:IsA("ModuleScript") then
	error("[ClickEffect] Client.Controllers.HelmetVisorHUDController must be a ModuleScript", 2)
end
local HelmetVisorHUDController = require(helmetControllerModule)

local CONFIG = GameConfig.HUD.CLICK_EFFECT
local OVERLAY_NAME = "HitEffectOverlay"
local LAYER_NAME = "ClickEffectLayer"

local templateInstance = script.Parent
if not templateInstance:IsA("ImageLabel") then
	error("[ClickEffect] GameHUD.Click must be an ImageLabel", 2)
end
local template = templateInstance
template.Visible = false

local existingOverlay = playerGui:FindFirstChild(OVERLAY_NAME)
if existingOverlay ~= nil and not existingOverlay:IsA("ScreenGui") then
	existingOverlay:Destroy()
	existingOverlay = nil
end

local overlay: ScreenGui
if existingOverlay and existingOverlay:IsA("ScreenGui") then
	overlay = existingOverlay
else
	overlay = Instance.new("ScreenGui")
	overlay.Name = OVERLAY_NAME
	overlay.Parent = playerGui
end
overlay.IgnoreGuiInset = true
overlay.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
overlay.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
overlay.ClipToDeviceSafeArea = true
overlay.ResetOnSpawn = false
overlay.DisplayOrder = CONFIG.DISPLAY_ORDER
overlay.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local existingLayer = overlay:FindFirstChild(LAYER_NAME)
if existingLayer ~= nil and not existingLayer:IsA("Frame") then
	existingLayer:Destroy()
	existingLayer = nil
end
local layer: Frame
if existingLayer and existingLayer:IsA("Frame") then
	layer = existingLayer
else
	layer = Instance.new("Frame")
	layer.Name = LAYER_NAME
	layer.Parent = overlay
end
layer.AnchorPoint = Vector2.zero
layer.Position = UDim2.fromScale(0, 0)
layer.Size = UDim2.fromScale(1, 1)
layer.BackgroundTransparency = 1
layer.BorderSizePixel = 0
layer.Active = false
layer.ZIndex = CONFIG.Z_INDEX

local growTweenInfo = TweenInfo.new(CONFIG.GROW_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local fadeTweenInfo = TweenInfo.new(CONFIG.FADE_SECONDS, Enum.EasingStyle.Linear, Enum.EasingDirection.Out)

local function removeScriptsFromClone(clone: Instance)
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("LuaSourceContainer") then
			descendant:Destroy()
		end
	end
end

local function setTopZIndex(root: GuiObject)
	root.ZIndex = CONFIG.Z_INDEX
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("GuiObject") then
			descendant.ZIndex = CONFIG.Z_INDEX
		end
	end
end

local function createClickEffect(position: Vector2)
	local baseSize = template.AbsoluteSize
	if baseSize.X <= 0 or baseSize.Y <= 0 then
		baseSize = Vector2.new(CONFIG.FALLBACK_SIZE_PIXELS, CONFIG.FALLBACK_SIZE_PIXELS)
	end

	local clone = template:Clone()
	removeScriptsFromClone(clone)
	clone.AnchorPoint = Vector2.new(0.5, 0.5)
	clone.Position = UDim2.fromOffset(position.X, position.Y)
	clone.Size = UDim2.fromOffset(baseSize.X * CONFIG.INITIAL_SCALE, baseSize.Y * CONFIG.INITIAL_SCALE)
	clone.ImageTransparency = CONFIG.INITIAL_TRANSPARENCY
	clone.BackgroundTransparency = 1
	clone.Visible = true
	setTopZIndex(clone)
	clone.Parent = layer

	TweenService:Create(clone, growTweenInfo, {
		Size = UDim2.fromOffset(baseSize.X * CONFIG.END_SCALE, baseSize.Y * CONFIG.END_SCALE),
	}):Play()
	TweenService:Create(clone, fadeTweenInfo, {
		ImageTransparency = CONFIG.END_TRANSPARENCY,
		BackgroundTransparency = 1,
	}):Play()

	Debris:AddItem(clone, math.max(CONFIG.GROW_SECONDS, CONFIG.FADE_SECONDS) + CONFIG.CLEANUP_PADDING_SECONDS)
end

local function getEffectPosition(): Vector2?
	if not CameraModeController.IsGameplayCursorReleased() then
		return nil
	end

	local crosshairCenter = HelmetVisorHUDController.GetCrosshairAbsoluteCenter()
	if crosshairCenter then
		return crosshairCenter - layer.AbsolutePosition
	end
	return nil
end

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		local effectPosition = getEffectPosition()
		if effectPosition then
			createClickEffect(effectPosition)
		end
	end
end)
