--!strict

-- Adds client-only background stars and camera-aware shooting stars, and hides the Sky's moon.
-- WorldLightingSystem remains the sole owner of the global lighting profile.

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local CONFIG = GameConfig.WORLD_LIGHTING.STARS
local SHOOTING_CONFIG = CONFIG.SHOOTING_STARS

local player = Players.LocalPlayer
local randomGenerator = Random.new()

local sky = Lighting:FindFirstChildOfClass("Sky") :: Sky?
if sky then
	sky.StarCount = CONFIG.STAR_COUNT
	sky.MoonAngularSize = CONFIG.MOON_ANGULAR_SIZE
else
	warn("[NightSkyGFX] No authored Sky found; background stars were skipped")
end

local shootingStarFolder = Instance.new("Folder")
shootingStarFolder.Name = SHOOTING_CONFIG.FOLDER_NAME
shootingStarFolder.Parent = Workspace

local function hasClearViewOfSky(cameraPosition: Vector3, direction: Vector3, distance: number): boolean
	local raycastParams = RaycastParams.new()
	raycastParams.FilterType = Enum.RaycastFilterType.Exclude
	raycastParams.IgnoreWater = true

	local ignoredObjects: { Instance } = {
		shootingStarFolder,
	}
	local character = player.Character
	if character then
		table.insert(ignoredObjects, character)
	end
	raycastParams.FilterDescendantsInstances = ignoredObjects

	return Workspace:Raycast(cameraPosition, direction * distance, raycastParams) == nil
end

local function spawnShootingStar(): ()
	if GraphicsQuality.IsOn() then
		return
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end

	local cameraCFrame = camera.CFrame
	local cameraPosition = cameraCFrame.Position
	local horizontalOffset =
		randomGenerator:NextNumber(SHOOTING_CONFIG.SPAWN_HORIZONTAL_MIN, SHOOTING_CONFIG.SPAWN_HORIZONTAL_MAX)
	local verticalOffset =
		randomGenerator:NextNumber(SHOOTING_CONFIG.SPAWN_VERTICAL_MIN, SHOOTING_CONFIG.SPAWN_VERTICAL_MAX)
	local spawnDirection = (
		cameraCFrame.LookVector
		+ cameraCFrame.RightVector * horizontalOffset
		+ cameraCFrame.UpVector * verticalOffset
	).Unit
	local spawnDistance =
		randomGenerator:NextNumber(SHOOTING_CONFIG.SPAWN_DISTANCE_MIN, SHOOTING_CONFIG.SPAWN_DISTANCE_MAX)

	if not hasClearViewOfSky(cameraPosition, spawnDirection, spawnDistance) then
		return
	end

	local startPosition = cameraPosition + spawnDirection * spawnDistance
	local horizontalTravelDirection = if horizontalOffset >= 0 then -1 else 1
	if randomGenerator:NextNumber() < SHOOTING_CONFIG.REVERSE_DIRECTION_CHANCE then
		horizontalTravelDirection *= -1
	end

	local downwardAmount = randomGenerator:NextNumber(SHOOTING_CONFIG.TRAVEL_DOWN_MIN, SHOOTING_CONFIG.TRAVEL_DOWN_MAX)
	local travelDirection = (
		cameraCFrame.RightVector * horizontalTravelDirection + cameraCFrame.UpVector * downwardAmount
	).Unit
	local travelDistance =
		randomGenerator:NextNumber(SHOOTING_CONFIG.TRAVEL_DISTANCE_MIN, SHOOTING_CONFIG.TRAVEL_DISTANCE_MAX)
	local endPosition = startPosition + travelDirection * travelDistance
	local duration = randomGenerator:NextNumber(SHOOTING_CONFIG.DURATION_MIN, SHOOTING_CONFIG.DURATION_MAX)
	local coreSize = randomGenerator:NextNumber(SHOOTING_CONFIG.CORE_SIZE_MIN, SHOOTING_CONFIG.CORE_SIZE_MAX)

	local star = Instance.new("Part")
	star.Name = SHOOTING_CONFIG.PART_NAME
	star.Shape = Enum.PartType.Ball
	star.Size = Vector3.new(coreSize, coreSize, coreSize)
	star.Position = startPosition
	star.Anchored = true
	star.CanCollide = false
	star.CanTouch = false
	star.CanQuery = false
	star.CastShadow = false
	star.Material = Enum.Material.Neon
	star.Color = SHOOTING_CONFIG.CORE_COLOR
	star.Transparency = SHOOTING_CONFIG.CORE_TRANSPARENCY
	star.Parent = shootingStarFolder

	local attachmentOffset = coreSize * SHOOTING_CONFIG.ATTACHMENT_OFFSET_SCALE
	local attachment0 = Instance.new("Attachment")
	attachment0.Position = Vector3.new(0, attachmentOffset, 0)
	attachment0.Parent = star

	local attachment1 = Instance.new("Attachment")
	attachment1.Position = Vector3.new(0, -attachmentOffset, 0)
	attachment1.Parent = star

	local trailLifetime =
		randomGenerator:NextNumber(SHOOTING_CONFIG.TRAIL_LIFETIME_MIN, SHOOTING_CONFIG.TRAIL_LIFETIME_MAX)
	local trail = Instance.new("Trail")
	trail.Name = SHOOTING_CONFIG.TRAIL_NAME
	trail.Attachment0 = attachment0
	trail.Attachment1 = attachment1
	trail.FaceCamera = true
	trail.Lifetime = trailLifetime
	trail.MinLength = 0
	trail.MaxLength = SHOOTING_CONFIG.TRAVEL_DISTANCE_MAX
	trail.LightEmission = SHOOTING_CONFIG.TRAIL_LIGHT_EMISSION
	trail.LightInfluence = SHOOTING_CONFIG.TRAIL_LIGHT_INFLUENCE
	trail.Brightness = SHOOTING_CONFIG.TRAIL_BRIGHTNESS
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, SHOOTING_CONFIG.TRAIL_COLOR_START),
		ColorSequenceKeypoint.new(1, SHOOTING_CONFIG.TRAIL_COLOR_END),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, SHOOTING_CONFIG.TRAIL_TRANSPARENCY_START),
		NumberSequenceKeypoint.new(SHOOTING_CONFIG.TRAIL_TRANSPARENCY_MID_TIME, SHOOTING_CONFIG.TRAIL_TRANSPARENCY_MID),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(SHOOTING_CONFIG.TRAIL_WIDTH_MID_TIME, SHOOTING_CONFIG.TRAIL_WIDTH_MID),
		NumberSequenceKeypoint.new(1, 0),
	})
	trail.Parent = star

	local movementTween =
		TweenService:Create(star, TweenInfo.new(duration, Enum.EasingStyle.Linear, Enum.EasingDirection.Out), {
			Position = endPosition,
		})
	movementTween:Play()

	task.delay(duration * SHOOTING_CONFIG.CORE_FADE_START_FRACTION, function()
		if star.Parent == nil then
			return
		end
		local fadeTween = TweenService:Create(
			star,
			TweenInfo.new(duration * SHOOTING_CONFIG.CORE_FADE_DURATION_FRACTION, Enum.EasingStyle.Linear),
			{
				Transparency = 1,
			}
		)
		fadeTween:Play()
	end)

	movementTween.Completed:Connect(function()
		if trail.Parent then
			trail.Enabled = false
		end
	end)

	Debris:AddItem(star, duration + trailLifetime + SHOOTING_CONFIG.CLEANUP_PADDING_SECONDS)
end

local function spawnShootingStarEvent()
	spawnShootingStar()
	if randomGenerator:NextNumber() > SHOOTING_CONFIG.BURST_CHANCE then
		return
	end

	local burstCount = randomGenerator:NextInteger(SHOOTING_CONFIG.BURST_MIN, SHOOTING_CONFIG.BURST_MAX)
	for _ = 2, burstCount do
		task.wait(randomGenerator:NextNumber(SHOOTING_CONFIG.BURST_GAP_MIN, SHOOTING_CONFIG.BURST_GAP_MAX))
		spawnShootingStar()
	end
end

local qualityConnection = GraphicsQuality.Changed:Connect(function(enabled: boolean): ()
	if enabled then
		shootingStarFolder:ClearAllChildren()
	end
end)

script.Destroying:Connect(function()
	qualityConnection:Disconnect()
	if shootingStarFolder.Parent then
		shootingStarFolder:Destroy()
	end
end)

task.spawn(function()
	while script.Parent and shootingStarFolder.Parent do
		if not SHOOTING_CONFIG.ENABLED or GraphicsQuality.IsOn() then
			task.wait(SHOOTING_CONFIG.RETRY_SECONDS)
			continue
		end

		spawnShootingStarEvent()
		task.wait(randomGenerator:NextNumber(SHOOTING_CONFIG.INTERVAL_MIN, SHOOTING_CONFIG.INTERVAL_MAX))
	end
end)
