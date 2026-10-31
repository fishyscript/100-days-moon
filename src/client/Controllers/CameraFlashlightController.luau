--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local CONFIG = GameConfig.WORLD_LIGHTING.FLASHLIGHT
local localPlayer = Players.LocalPlayer
local LIGHT_OFFSET = CFrame.new(0, 0, -CONFIG.ORIGIN_FORWARD_OFFSET_STUDS)
local RIG_SIZE = Vector3.one * CONFIG.RIG_SIZE_STUDS

local CameraFlashlightController = {
	Priority = CONFIG.CONTROLLER_PRIORITY,
}

local attachedCamera: Camera? = nil
local flashlightRig: Part? = nil
local flashlight: SpotLight? = nil

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function validateConfig()
	for name, value in
		{
			RENDER_STEP_NAME = CONFIG.RENDER_STEP_NAME,
			RIG_NAME = CONFIG.RIG_NAME,
			LIGHT_NAME = CONFIG.LIGHT_NAME,
			OWNED_ATTRIBUTE_NAME = CONFIG.OWNED_ATTRIBUTE_NAME,
		}
	do
		if type(value) ~= "string" or value == "" then
			error(`[CameraFlashlightController] {name} must be a non-empty string`, 2)
		end
	end

	for name, value in
		{
			CONTROLLER_PRIORITY = CONFIG.CONTROLLER_PRIORITY,
			RENDER_PRIORITY_OFFSET = CONFIG.RENDER_PRIORITY_OFFSET,
			ORIGIN_FORWARD_OFFSET_STUDS = CONFIG.ORIGIN_FORWARD_OFFSET_STUDS,
			RIG_SIZE_STUDS = CONFIG.RIG_SIZE_STUDS,
			BRIGHTNESS = CONFIG.BRIGHTNESS,
			RANGE_STUDS = CONFIG.RANGE_STUDS,
			ANGLE_DEGREES = CONFIG.ANGLE_DEGREES,
		}
	do
		if not isFinite(value) then
			error(`[CameraFlashlightController] {name} must be finite`, 2)
		end
	end

	if
		type(CONFIG.ENABLED) ~= "boolean"
		or type(CONFIG.SHADOWS) ~= "boolean"
		or CONFIG.CONTROLLER_PRIORITY < 0
		or CONFIG.RENDER_PRIORITY_OFFSET <= 0
		or CONFIG.ORIGIN_FORWARD_OFFSET_STUDS < 0
		or CONFIG.RIG_SIZE_STUDS <= 0
		or CONFIG.BRIGHTNESS <= 0
		or CONFIG.RANGE_STUDS <= 0
		or CONFIG.ANGLE_DEGREES <= 0
		or CONFIG.ANGLE_DEGREES > 180
		or typeof(CONFIG.COLOR) ~= "Color3"
	then
		error("[CameraFlashlightController] Flashlight configuration is invalid", 2)
	end
end

local function destroyRig()
	local rig = flashlightRig
	flashlightRig = nil
	flashlight = nil
	if rig ~= nil then
		rig:Destroy()
	end
end

local function attachToCamera(camera: Camera?)
	destroyRig()
	attachedCamera = camera
	if not CONFIG.ENABLED or camera == nil then
		return
	end

	local staleRig = camera:FindFirstChild(CONFIG.RIG_NAME)
	if staleRig ~= nil and staleRig:GetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME) == true then
		staleRig:Destroy()
	end

	local rig = Instance.new("Part")
	rig.Name = CONFIG.RIG_NAME
	rig.Archivable = false
	rig.Anchored = true
	rig.CanCollide = false
	rig.CanQuery = false
	rig.CanTouch = false
	rig.CastShadow = false
	rig.Massless = true
	rig.Size = RIG_SIZE
	rig.Transparency = 1
	rig.CFrame = camera.CFrame * LIGHT_OFFSET
	rig:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)

	local light = Instance.new("SpotLight")
	light.Name = CONFIG.LIGHT_NAME
	light.Archivable = false
	light.Angle = CONFIG.ANGLE_DEGREES
	light.Brightness = CONFIG.BRIGHTNESS
	light.Color = CONFIG.COLOR
	light.Enabled = localPlayer:GetAttribute(GameConfig.RUN_INTRO.LOCAL_ACTIVE_ATTRIBUTE_NAME) ~= true
	light.Face = Enum.NormalId.Front
	light.Range = CONFIG.RANGE_STUDS
	light.Shadows = CONFIG.SHADOWS
	light:SetAttribute(CONFIG.OWNED_ATTRIBUTE_NAME, true)
	light.Parent = rig

	rig.Parent = camera
	flashlightRig = rig
	flashlight = light
end

local function refreshAttachment()
	local camera = Workspace.CurrentCamera
	local rig = flashlightRig
	local light = flashlight
	local shouldHaveRig = CONFIG.ENABLED and camera ~= nil
	if
		camera ~= attachedCamera
		or (shouldHaveRig and (rig == nil or rig.Parent ~= camera or light == nil or light.Parent ~= rig))
		or (not shouldHaveRig and rig ~= nil)
	then
		attachToCamera(camera)
	end
end

local function updateFlashlight()
	refreshAttachment()
	local camera = attachedCamera
	local rig = flashlightRig
	if camera ~= nil and rig ~= nil then
		-- Camera ownership keeps respawns free of character work; this render step only copies one CFrame.
		rig.CFrame = camera.CFrame * LIGHT_OFFSET
	end
end

function CameraFlashlightController.Init()
	validateConfig()

	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(refreshAttachment)
	localPlayer.CharacterAdded:Connect(function()
		refreshAttachment()
	end)
	-- The intro's cameras aren't the player's, so the beam would drift across its shots.
	localPlayer:GetAttributeChangedSignal(GameConfig.RUN_INTRO.LOCAL_ACTIVE_ATTRIBUTE_NAME):Connect(function()
		local light = flashlight
		if light ~= nil then
			light.Enabled = localPlayer:GetAttribute(GameConfig.RUN_INTRO.LOCAL_ACTIVE_ATTRIBUTE_NAME) ~= true
		end
	end)

	RunService:UnbindFromRenderStep(CONFIG.RENDER_STEP_NAME)
	RunService:BindToRenderStep(
		CONFIG.RENDER_STEP_NAME,
		Enum.RenderPriority.Camera.Value + CONFIG.RENDER_PRIORITY_OFFSET,
		updateFlashlight
	)
	refreshAttachment()
end

return CameraFlashlightController
