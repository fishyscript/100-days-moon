--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local HUDNotifications = require(ReplicatedStorage.Shared.UI.HUDNotifications)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local Rules = require(ReplicatedStorage.Shared.Modules.RevealBoundaryRules)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local Surface = require(script.Parent.Parent.Modules.RevealBoundarySurface)

local Controller = { Priority = 35 }
local CONFIG = GameConfig.MAP_REVEAL.PRESENTATION
local THEME = GameConfig.HUD.REMAINING
local ATTRIBUTES = GameConfig.MAP_GENERATION.ATTRIBUTES
local OPENING = GameConfig.RUN_OPENING
local player = Players.LocalPlayer
local expanded = Instance.new("BindableEvent")
local committedRadius: number? = nil
local observedMarker: BasePart? = nil
local pool: Surface.Pool? = nil
local folder: Folder? = nil
local gui: ScreenGui? = nil
local panel: Frame? = nil
local title: TextLabel? = nil
local detail: TextLabel? = nil
local uiScale: UIScale? = nil
local warningVisible = false
local notificationText: string? = nil
local started = false
local lastSampleAt = -math.huge
local lastStartAngle: number? = nil
local lastRadius: number? = nil
local lastCenter: Vector3? = nil
local sampleCount = 0
local dustAnchors: { Part } = {}
local dustEmitters: { ParticleEmitter } = {}

function Controller.OnExpanded(callback: (Vector3, number, number) -> ()): RBXScriptConnection
	return expanded.Event:Connect(callback)
end

local function clearDust()
	for _, emitter in dustEmitters do
		GraphicsQuality.SetEnabled(emitter, false)
		emitter:Clear()
	end
end

local function hide(): ()
	HUDNotifications.Clear("boundary")
	notificationText = nil
	if lastRadius ~= nil then
		if pool then
			Surface.Hide(pool)
		end
		clearDust()
		if folder then
			folder:SetAttribute("Visible", false)
		end
	end
	if panel and panel.Visible then
		panel.Visible = false
	end
	warningVisible = false
	lastRadius = nil
end

local function createWarning()
	local screen = Instance.new("ScreenGui")
	screen.Name = "RevealBoundaryWarning"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = CONFIG.WARNING_DISPLAY_ORDER
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local frame = Instance.new("Frame")
	frame.Name = "Warning"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, CONFIG.WARNING_Y_SCALE)
	frame.Size = UDim2.fromOffset(CONFIG.WARNING_WIDTH, CONFIG.WARNING_HEIGHT)
	frame.BackgroundColor3 = THEME.NAVY
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = screen
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	local heading = Instance.new("TextLabel")
	heading.Name = "Title"
	heading.BackgroundTransparency = 1
	heading.Position = UDim2.fromScale(0.04, 0)
	heading.Size = UDim2.fromScale(0.92, 0.55)
	heading.FontFace = THEME.TITLE_FONT
	heading.TextSize = THEME.BODY_SIZE
	heading.TextColor3 = CONFIG.EDGE_COLOR
	heading.Parent = frame
	local body = Instance.new("TextLabel")
	body.Name = "Detail"
	body.BackgroundTransparency = 1
	body.Position = UDim2.fromScale(0.04, 0.5)
	body.Size = UDim2.fromScale(0.92, 0.45)
	body.FontFace = THEME.BODY_FONT
	body.TextSize = THEME.LABEL_SIZE
	body.TextColor3 = THEME.ICE
	body.Parent = frame
	screen.Parent = player:WaitForChild("PlayerGui")
	gui, panel, title, detail, uiScale = screen, frame, heading, body, scale
end

local function createDust(parent: Folder)
	for index = 1, CONFIG.DUST_EMITTER_COUNT do
		local anchor = Instance.new("Part")
		anchor.Name = "FrontierDust" .. index
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanTouch = false
		anchor.CanQuery = false
		anchor.CastShadow = false
		anchor.Transparency = 1
		anchor.Size = Vector3.one
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "DriftingDust"
		emitter.Texture = CONFIG.DUST_TEXTURE
		emitter.Enabled = false
		emitter.Rate = CONFIG.DUST_RATE
		emitter.Lifetime = NumberRange.new(CONFIG.DUST_LIFETIME_SECONDS)
		emitter.Speed = NumberRange.new(CONFIG.DUST_SPEED_MIN, CONFIG.DUST_SPEED_MAX)
		emitter.Acceleration = CONFIG.DUST_WIND
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.LightInfluence = 0
		emitter.LightEmission = 0
		emitter.Color = ColorSequence.new(CONFIG.EDGE_COLOR)
		emitter.Size = NumberSequence.new(CONFIG.DUST_SIZE_MIN, CONFIG.DUST_SIZE_MAX)
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, CONFIG.DUST_TRANSPARENCY),
			NumberSequenceKeypoint.new(1, 1),
		})
		GraphicsQuality.SuppressInPerformanceMode(emitter)
		emitter.Parent = anchor
		anchor.Parent = parent
		table.insert(dustAnchors, anchor)
		table.insert(dustEmitters, emitter)
	end
end

local function update(): ()
	local map = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local marker = if map then map:FindFirstChild("GeneratorMarker") else nil
	if marker == nil or not marker:IsA("BasePart") or pool == nil or folder == nil then
		hide()
		return
	end
	if marker ~= observedMarker then
		observedMarker = marker
		committedRadius = nil
		hide()
	end
	local center = marker:GetAttribute("ExplorationCenter")
	local candidateValue = marker:GetAttribute("ExplorationRadius")
	local candidate = if type(candidateValue) == "number" then candidateValue else nil
	if typeof(center) ~= "Vector3" then
		hide()
		return
	end
	local ready = false
	if type(candidate) == "number" then
		for level = GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL, #GameConfig.GENERATOR.LEVELS do
			if candidate == WorldGeometry.GetRevealRadius(level) then
				ready = (map :: Instance):GetAttribute(ATTRIBUTES.LEVEL_READY_PREFIX .. level) == true
				break
			end
		end
	end
	local accepted, fromRadius = Rules.AcceptRadius(committedRadius, candidate, ready)
	committedRadius = accepted
	if fromRadius ~= nil and accepted ~= nil then
		clearDust()
		expanded:Fire(center, fromRadius, accepted)
	end
	if accepted == nil then
		hide()
		return
	end
	local phase = Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE)
	local startup = Workspace:GetAttribute("RunState") == "Active"
		and RunOpeningRules.IsPhase(phase)
		and RunOpeningRules.ShouldConfineToStartupCamp(phase :: RunOpeningRules.Phase)
	local radius = if startup
		then WorldGeometry.GetPhysicalShieldRadius(GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL)
		else accepted
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local camera = Workspace.CurrentCamera
	if root == nil or not root:IsA("BasePart") or camera == nil or player:GetAttribute("IsAlive") == false then
		hide()
		return
	end
	local cameraOffset = camera.CFrame.Position - center
	local playerOffset = root.Position - center
	local playerDistance = radius - Vector2.new(playerOffset.X, playerOffset.Z).Magnitude
	local cameraDistance = math.abs(radius - Vector2.new(cameraOffset.X, cameraOffset.Z).Magnitude)
	warningVisible = Rules.IsWarningVisible(
		warningVisible,
		playerDistance,
		CONFIG.WARNING_DISTANCE_STUDS,
		CONFIG.WARNING_HYSTERESIS_STUDS
	)
	local showWarning = warningVisible
		and player:GetAttribute("RunParticipant") == true
		and player:GetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) ~= false
	if showWarning and not startup then
		local notification = HUDNotificationSources.Boundary(playerDistance <= CONFIG.CONTACT_DISTANCE_STUDS)
		if notification.text ~= notificationText then
			if notificationText == nil then
				HUDNotificationSources.Publish(notification)
			else
				HUDNotifications.Update("boundary", notification.text)
			end
			notificationText = notification.text
		end
	elseif notificationText ~= nil then
		notificationText = nil
		HUDNotifications.Clear("boundary")
	end
	if panel and title and detail and uiScale then
		panel.Visible = HUDConfig.LEGACY_ENABLED.NOTICES and showWarning
		title.Text = if startup
			then CONFIG.STARTUP_TEXT
			elseif playerDistance <= CONFIG.CONTACT_DISTANCE_STUDS then CONFIG.CONTACT_TEXT
			else CONFIG.WARNING_TEXT
		detail.Text = if startup
			then CONFIG.STARTUP_DETAIL
			elseif accepted == WorldGeometry.GetRevealRadius(#GameConfig.GENERATOR.LEVELS) then CONFIG.MAX_LEVEL_DETAIL
			else CONFIG.WARNING_DETAIL
		uiScale.Scale =
			math.min(1, math.max(0, camera.ViewportSize.X - CONFIG.WARNING_VIEWPORT_MARGIN * 2) / CONFIG.WARNING_WIDTH)
	end
	folder:SetAttribute("Radius", radius)
	folder:SetAttribute("Startup", startup)
	folder:SetAttribute("WarningVisible", warningVisible)
	-- Underground viewers keep the warning; a top-down surface line would appear on the cave roof.
	if cameraDistance > CONFIG.VIEW_DISTANCE_STUDS or Surface.HasTerrainAbove(camera.CFrame.Position) then
		if lastRadius ~= nil then
			Surface.Hide(pool)
			clearDust()
			folder:SetAttribute("Visible", false)
			lastRadius = nil
		end
		return
	end
	local angle = math.atan2(cameraOffset.Z, cameraOffset.X)
	local displayRadius = radius - CONFIG.EDGE_INSET_STUDS
	local arcStart = Rules.GetArc(displayRadius, angle, pool.count, CONFIG.SAMPLE_SPACING_STUDS)
	local now = os.clock()
	if
		radius ~= lastRadius
		or center ~= lastCenter
		or (arcStart ~= lastStartAngle and now - lastSampleAt >= CONFIG.SURFACE_QUERY_INTERVAL_SECONDS)
		or now - lastSampleAt >= CONFIG.SURFACE_REFRESH_SECONDS
	then
		local valid = Surface.Sample(pool, center, displayRadius, angle, CONFIG.SAMPLE_SPACING_STUDS)
		sampleCount += pool.count + 1
		folder:SetAttribute("ValidSegments", valid)
		folder:SetAttribute("SurfaceSamples", sampleCount)
		lastRadius, lastCenter, lastStartAngle, lastSampleAt = radius, center, arcStart, now
		for index, anchor in dustAnchors do
			local sampleIndex = math.floor((index - 0.5) / #dustAnchors * pool.count) + 1
			local point = pool.positions[sampleIndex]
			if point then
				anchor.Position = point + Vector3.yAxis * CONFIG.DUST_HEIGHT_STUDS
			end
			GraphicsQuality.SetEnabled(
				dustEmitters[index],
				point ~= nil and CONFIG.DUST_ENABLED and cameraDistance <= CONFIG.DUST_VIEW_DISTANCE_STUDS
			)
		end
	end
	local reaction = math.clamp(1 - math.abs(playerDistance) / CONFIG.REACTIVE_DISTANCE_STUDS, 0, 1)
	local transparency = CONFIG.EDGE_FAR_TRANSPARENCY
		+ (CONFIG.EDGE_NEAR_TRANSPARENCY - CONFIG.EDGE_FAR_TRANSPARENCY) * reaction
	transparency += math.sin(now * math.pi * 2 / CONFIG.SHIMMER_PERIOD_SECONDS) * CONFIG.SHIMMER_TRANSPARENCY * reaction
	local distanceFade = math.clamp(cameraDistance / CONFIG.VIEW_DISTANCE_STUDS, 0, 1)
	Surface.Render(
		pool,
		math.clamp(transparency + (1 - transparency) * distanceFade * distanceFade, 0, 1),
		CONFIG.EDGE_WIDTH_STUDS + CONFIG.REACTIVE_WIDTH_STUDS * reaction,
		true
	)
	folder:SetAttribute("Visible", true)
end

function Controller.Init()
	local previous = Workspace:FindFirstChild(CONFIG.RUNTIME_FOLDER_NAME)
	if previous and previous:GetAttribute("ClientRevealOwned") == true then
		previous:Destroy()
	end
	local runtime = Instance.new("Folder")
	runtime.Name = CONFIG.RUNTIME_FOLDER_NAME
	runtime:SetAttribute("ClientRevealOwned", true)
	runtime:SetAttribute("Visible", false)
	runtime.Parent = Workspace
	folder = runtime
	pool = Surface.Create(
		runtime,
		CONFIG.SAMPLE_COUNT,
		CONFIG.EDGE_COLOR,
		CONFIG.EDGE_WIDTH_STUDS,
		CONFIG.EDGE_HEIGHT_STUDS
	)
	createDust(runtime)
	createWarning()
	player.CharacterRemoving:Connect(hide)
	player
		:GetAttributeChangedSignal(GameConfig.FOUNDATION.TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME)
		:Connect(function()
			if player:GetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) == false then
				HUDNotifications.Clear("boundary")
				notificationText = nil
				local currentPanel = panel
				if currentPanel then
					currentPanel.Visible = false
				end
			end
		end)
end

function Controller.Start()
	if started then
		return
	end
	started = true
	-- Surface queries and pooled geometry updates are capped here, never in RenderStepped.
	while true do
		update()
		task.wait(CONFIG.UPDATE_SECONDS)
	end
end

return Controller
