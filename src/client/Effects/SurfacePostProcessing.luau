--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local SurfacePostProcessing = {}

local POST_PROCESSING = GameConfig.VISOR.POST_PROCESSING
local localPlayer = Players.LocalPlayer

local ASSET_FOLDER_NAME = "PostProcessingGuiAssets"
local TEMPLATE_NAME = "WorldScreenGui"
local RUNTIME_PART_NAME = "LocalHelmetPostProcessingPlane"
local RUNTIME_SURFACE_NAME = "LocalHelmetPostProcessingSurface"
local CAMERA_RENDER_STEP_NAME = "HelmetPostProcessingCameraPlane"
local CAMERA_RENDER_PRIORITY_OFFSET = 5

local surfaceTemplate: SurfaceGui? = nil
local screenPart: Part? = nil
local surfaceGui: SurfaceGui? = nil
local perlinNoise: ImageLabel? = nil
local tapeLines: ImageLabel? = nil
local runtimeCreationFailed = false

local function validateConfig()
	if
		POST_PROCESSING.SURFACE_ASSET_WAIT_SECONDS < 0
		or POST_PROCESSING.SURFACE_OFFSET_DISTANCE_STUDS <= 0
		or POST_PROCESSING.SURFACE_NEAR_PLANE_PADDING_STUDS <= 0
		or POST_PROCESSING.SURFACE_DEPTH_STUDS <= 0
		or POST_PROCESSING.SURFACE_OVERSCAN_MULTIPLIER < 1
		or POST_PROCESSING.SURFACE_MAX_DISTANCE_STUDS <= 0
		or POST_PROCESSING.PERLIN_MAX_OPACITY < 0
		or POST_PROCESSING.PERLIN_MAX_OPACITY > 1
		or POST_PROCESSING.PERLIN_PULSE_OPACITY_BONUS < 0
		or POST_PROCESSING.PERLIN_PULSE_OPACITY_BONUS > 1
		or POST_PROCESSING.PERLIN_MAX_OFFSET_PIXELS < 0
		or POST_PROCESSING.PERLIN_GLITCH_OFFSET_PIXELS < 0
		or POST_PROCESSING.PERLIN_SIZE_SCALE < 1
		or POST_PROCESSING.PERLIN_TILE_SIZE_PIXELS <= 0
		or POST_PROCESSING.PERLIN_ROTATION_DRIFT_DEGREES < 0
		or POST_PROCESSING.SCANLINE_MAX_OPACITY < 0
		or POST_PROCESSING.SCANLINE_MAX_OPACITY > 1
		or POST_PROCESSING.SCANLINE_SCROLL_PIXELS_PER_SECOND < 0
		or POST_PROCESSING.SCANLINE_SIZE_SCALE < 1
		or POST_PROCESSING.SCANLINE_TILE_SIZE_PIXELS <= 0
	then
		error("[SurfacePostProcessing] Surface configuration is invalid", 2)
	end
end

local function findImageLabel(root: Instance, name: string): ImageLabel?
	local instance = root:FindFirstChild(name, true)
	return if instance and instance:IsA("ImageLabel") then instance else nil
end

local function setGradientEnabled(image: ImageLabel, enabled: boolean)
	local gradient = image:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Enabled = enabled
	end
end

local function configureSurface(surface: SurfaceGui): boolean
	for _, descendant in surface:GetDescendants() do
		if descendant:IsA("BaseScript") then
			descendant:Destroy()
		end
	end

	surface.Name = RUNTIME_SURFACE_NAME
	surface.Enabled = false
	surface.Active = false
	surface.AlwaysOnTop = true
	surface.Brightness = 1
	surface.ClipsDescendants = true
	surface.Face = Enum.NormalId.Back
	surface.LightInfluence = 0
	surface.MaxDistance = POST_PROCESSING.SURFACE_MAX_DISTANCE_STUDS
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.ZOffset = 0

	local videoTape = surface:FindFirstChild("VideoTape")
	local dither = surface:FindFirstChild("Dither")
	local colors = if videoTape then videoTape:FindFirstChild("Colors") else nil
	local glare = if videoTape then videoTape:FindFirstChild("Glare") else nil
	if videoTape and videoTape:IsA("GuiObject") then
		videoTape.Visible = true
	end
	if dither and dither:IsA("GuiObject") then
		dither.Visible = false
	end
	if colors and colors:IsA("GuiObject") then
		colors.Visible = false
	end
	if glare and glare:IsA("GuiObject") then
		glare.Visible = false
	end

	local resolvedPerlin = findImageLabel(surface, "PerlinNoise")
	local resolvedTapeLines = findImageLabel(surface, "TapeLines")
	if not resolvedPerlin or not resolvedTapeLines then
		warn("[SurfacePostProcessing] The authored SurfaceGui is missing PerlinNoise or TapeLines")
		return false
	end

	resolvedPerlin.Visible = true
	resolvedPerlin.AnchorPoint = Vector2.new(0.5, 0.5)
	resolvedPerlin.BackgroundTransparency = 1
	resolvedPerlin.ImageColor3 = POST_PROCESSING.PERLIN_COLOR
	resolvedPerlin.ImageTransparency = 1
	resolvedPerlin.Position = UDim2.fromScale(0.5, 0.5)
	resolvedPerlin.Rotation = POST_PROCESSING.PERLIN_ROTATION_DEGREES
	resolvedPerlin.ScaleType = Enum.ScaleType.Tile
	resolvedPerlin.Size = UDim2.fromScale(POST_PROCESSING.PERLIN_SIZE_SCALE, POST_PROCESSING.PERLIN_SIZE_SCALE)
	resolvedPerlin.TileSize =
		UDim2.fromOffset(POST_PROCESSING.PERLIN_TILE_SIZE_PIXELS, POST_PROCESSING.PERLIN_TILE_SIZE_PIXELS)
	setGradientEnabled(resolvedPerlin, false)

	resolvedTapeLines.Visible = true
	resolvedTapeLines.AnchorPoint = Vector2.new(0.5, 0.5)
	resolvedTapeLines.BackgroundTransparency = 1
	resolvedTapeLines.ImageColor3 = POST_PROCESSING.SCANLINE_COLOR
	resolvedTapeLines.ImageTransparency = 1
	resolvedTapeLines.Position = UDim2.fromScale(0.5, 0.5)
	resolvedTapeLines.Rotation = POST_PROCESSING.SCANLINE_ROTATION_DEGREES
	resolvedTapeLines.ScaleType = Enum.ScaleType.Tile
	resolvedTapeLines.Size = UDim2.fromScale(POST_PROCESSING.SCANLINE_SIZE_SCALE, POST_PROCESSING.SCANLINE_SIZE_SCALE)
	resolvedTapeLines.TileSize =
		UDim2.fromOffset(POST_PROCESSING.SCANLINE_TILE_SIZE_PIXELS, POST_PROCESSING.SCANLINE_TILE_SIZE_PIXELS)
	setGradientEnabled(resolvedTapeLines, false)

	perlinNoise = resolvedPerlin
	tapeLines = resolvedTapeLines
	return true
end

local function destroyRuntimePart()
	local part = screenPart
	screenPart = nil
	surfaceGui = nil
	perlinNoise = nil
	tapeLines = nil
	if part then
		pcall(function()
			part:Destroy()
		end)
	end
end

local function createRuntimePart(camera: Camera): Part?
	local template = surfaceTemplate
	if not template then
		return nil
	end
	destroyRuntimePart()

	local existing = camera:FindFirstChild(RUNTIME_PART_NAME)
	if existing then
		existing:Destroy()
	end

	local part = Instance.new("Part")
	part.Name = RUNTIME_PART_NAME
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Transparency = 1
	part.Parent = camera

	local surface = template:Clone()
	if not configureSurface(surface) then
		runtimeCreationFailed = true
		part:Destroy()
		return nil
	end
	surface.Adornee = part
	surface.Parent = part

	screenPart = part
	surfaceGui = surface
	return part
end

local function ensureRuntimePart(camera: Camera): Part?
	if runtimeCreationFailed then
		return nil
	end
	local part = screenPart
	local surface = surfaceGui
	if part and part.Parent and surface and surface.Parent == part then
		if part.Parent ~= camera then
			local succeeded = pcall(function()
				part.Parent = camera
			end)
			if not succeeded then
				return createRuntimePart(camera)
			end
		end
		return part
	end
	return createRuntimePart(camera)
end

local function updateCameraPlane()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local part = ensureRuntimePart(camera)
	local surface = surfaceGui
	if not part or not surface or not surface.Enabled then
		return
	end

	local viewportSize = camera.ViewportSize
	if viewportSize.X <= 0 or viewportSize.Y <= 0 or camera.FieldOfView <= 0 then
		surface.Enabled = false
		return
	end

	local nearPlaneDistance = math.abs(camera.NearPlaneZ)
	local distance = math.max(
		POST_PROCESSING.SURFACE_OFFSET_DISTANCE_STUDS,
		nearPlaneDistance + POST_PROCESSING.SURFACE_NEAR_PLANE_PADDING_STUDS
	)
	local visibleHeight = math.tan(math.rad(camera.FieldOfView / 2)) * 2 * distance
	local visibleWidth = viewportSize.X / viewportSize.Y * visibleHeight
	local overscan = POST_PROCESSING.SURFACE_OVERSCAN_MULTIPLIER
	local depth = POST_PROCESSING.SURFACE_DEPTH_STUDS
	part.Size = Vector3.new(visibleWidth * overscan, visibleHeight * overscan, depth)
	part.CFrame = camera.CFrame * CFrame.new(0, 0, -(distance + depth / 2))
	-- Pixel density is based on the visible frustum, so overscan adds coverage without lowering texture density.
	surface.PixelsPerStud = viewportSize.X / visibleWidth
end

function SurfacePostProcessing.SetPresentation(
	activation: number,
	severity: number,
	hardSeverity: number,
	lowNoiseX: number,
	lowNoiseY: number,
	glitchPulse: number,
	animatedNoise: boolean,
	elapsedTime: number
)
	local camera = Workspace.CurrentCamera
	if not camera or not ensureRuntimePart(camera) then
		return
	end
	local surface = surfaceGui
	local perlin = perlinNoise
	local lines = tapeLines
	if not surface or not perlin or not lines then
		return
	end

	local intensity = math.clamp(activation * severity, 0, 1)
	local pulse = if animatedNoise then math.clamp(glitchPulse * hardSeverity * activation, 0, 1) else 0
	local perlinOpacity = math.clamp(
		POST_PROCESSING.PERLIN_MAX_OPACITY * intensity + POST_PROCESSING.PERLIN_PULSE_OPACITY_BONUS * pulse,
		0,
		1
	)
	local scanlineOpacity = math.clamp(POST_PROCESSING.SCANLINE_MAX_OPACITY * intensity, 0, 1)
	surface.Enabled = perlinOpacity > POST_PROCESSING.DISABLE_EPSILON
		or scanlineOpacity > POST_PROCESSING.DISABLE_EPSILON
	perlin.ImageTransparency = 1 - perlinOpacity
	lines.ImageTransparency = 1 - scanlineOpacity

	local driftX = 0
	local driftY = 0
	local scanlineOffset = 0
	local rotationOffset = 0
	if animatedNoise then
		local twitchNoise = math.clamp(math.noise(elapsedTime * POST_PROCESSING.GLITCH_NOISE_FREQUENCY, 7, 0), -1, 1)
		driftX = lowNoiseX * POST_PROCESSING.PERLIN_MAX_OFFSET_PIXELS * intensity
			+ twitchNoise * POST_PROCESSING.PERLIN_GLITCH_OFFSET_PIXELS * pulse
		driftY = lowNoiseY * POST_PROCESSING.PERLIN_MAX_OFFSET_PIXELS * intensity
		scanlineOffset = (elapsedTime * POST_PROCESSING.SCANLINE_SCROLL_PIXELS_PER_SECOND)
			% POST_PROCESSING.SCANLINE_TILE_SIZE_PIXELS
		rotationOffset = lowNoiseX * POST_PROCESSING.PERLIN_ROTATION_DRIFT_DEGREES * intensity
	end
	perlin.Position = UDim2.new(0.5, driftX, 0.5, driftY)
	perlin.Rotation = POST_PROCESSING.PERLIN_ROTATION_DEGREES + rotationOffset
	lines.Position = UDim2.new(0.5, 0, 0.5, scanlineOffset)
end

function SurfacePostProcessing.Reset()
	local surface = surfaceGui
	if surface and surface.Parent then
		surface.Enabled = false
	end
	local perlin = perlinNoise
	if perlin and perlin.Parent then
		perlin.ImageTransparency = 1
		perlin.Position = UDim2.fromScale(0.5, 0.5)
		perlin.Rotation = POST_PROCESSING.PERLIN_ROTATION_DEGREES
	end
	local lines = tapeLines
	if lines and lines.Parent then
		lines.ImageTransparency = 1
		lines.Position = UDim2.fromScale(0.5, 0.5)
	end
end

function SurfacePostProcessing.Destroy()
	RunService:UnbindFromRenderStep(CAMERA_RENDER_STEP_NAME)
	destroyRuntimePart()
	surfaceTemplate = nil
	runtimeCreationFailed = false
	local camera = Workspace.CurrentCamera
	local existing = if camera ~= nil then camera:FindFirstChild(RUNTIME_PART_NAME) else nil
	if existing ~= nil then
		existing:Destroy()
	end
end

function SurfacePostProcessing.Init()
	if not POST_PROCESSING.ENABLED then
		SurfacePostProcessing.Destroy()
		return
	end
	validateConfig()
	runtimeCreationFailed = false
	local playerScripts = localPlayer:WaitForChild("PlayerScripts")
	local assetFolder = playerScripts:WaitForChild(ASSET_FOLDER_NAME, POST_PROCESSING.SURFACE_ASSET_WAIT_SECONDS)
	local template = if assetFolder then assetFolder:FindFirstChild(TEMPLATE_NAME) else nil
	if not template or not template:IsA("SurfaceGui") then
		warn("[SurfacePostProcessing] PostProcessingGuiAssets.WorldScreenGui is unavailable")
		return
	end
	surfaceTemplate = template

	RunService:UnbindFromRenderStep(CAMERA_RENDER_STEP_NAME)
	RunService:BindToRenderStep(
		CAMERA_RENDER_STEP_NAME,
		Enum.RenderPriority.Camera.Value + CAMERA_RENDER_PRIORITY_OFFSET,
		updateCameraPlane
	)
	local camera = Workspace.CurrentCamera
	if camera then
		createRuntimePart(camera)
	end
end

return SurfacePostProcessing
