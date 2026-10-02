--!strict

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Moon = require(ReplicatedStorage.Shared.UI.MoonPresentation)
local MoonConfig = require(ReplicatedStorage.Shared.Config.MoonUIConfig)
local RaidGuidanceRules = require(ReplicatedStorage.Shared.Modules.RaidGuidanceRules)

local RaidGuidanceController = {
	Priority = 74,
}

local localPlayer = Players.LocalPlayer
local RAID_CONFIG = GameConfig.RAIDS
local RAID_STATES = RAID_CONFIG.STATES
local RAID_ATTRIBUTES = RAID_CONFIG.ATTRIBUTES
local PRESENTATION = RAID_CONFIG.PRESENTATION
local UFO_CONFIG = PRESENTATION.UFO
local UFO_ATTRIBUTES = UFO_CONFIG.ATTRIBUTES
local CONFIG = PRESENTATION.GUIDANCE
local FOUNDATION_COLORS = GameConfig.FOUNDATION.HUD
local ENEMY_TAG = GameConfig.ENEMIES.TAG_NAME
local RENDER_STEP_NAME = "RaidGuidanceMarker"
local RENDER_STEP_PRIORITY = Enum.RenderPriority.Camera.Value + 10

local trackedEnemies: { [Model]: boolean } = {}
local screenGui: ScreenGui? = nil
local marker: Frame? = nil
local arrowLabel: TextLabel? = nil
local areaGlyph: TextLabel? = nil
local distanceLabel: TextLabel? = nil
local titleLabel: TextLabel? = nil
local markerScale: UIScale? = nil
local guidanceVisible = false
local cachedTargetPosition: Vector3? = nil
local visibilityRaycastParams = RaycastParams.new()
visibilityRaycastParams.FilterType = Enum.RaycastFilterType.Exclude

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function validateConfig()
	for _, value in
		{
			CONFIG.DISPLAY_ORDER,
			CONFIG.TARGET_REFRESH_SECONDS,
			CONFIG.SHOW_DISTANCE_STUDS,
			CONFIG.HIDE_DISTANCE_STUDS,
			CONFIG.EDGE_GUTTER_PIXELS,
			CONFIG.BOTTOM_CONTROL_RESERVE_PIXELS,
			CONFIG.ONSCREEN_Y_OFFSET_PIXELS,
			CONFIG.MARKER_WIDTH_PIXELS,
			CONFIG.MARKER_HEIGHT_PIXELS,
			CONFIG.ICON_SIZE_PIXELS,
			CONFIG.ICON_INSET_PIXELS,
			CONFIG.TEXT_RIGHT_INSET_PIXELS,
			CONFIG.CORNER_RADIUS_PIXELS,
			CONFIG.STROKE_THICKNESS_PIXELS,
			CONFIG.BACKGROUND_TRANSPARENCY,
			CONFIG.TEXT_STROKE_TRANSPARENCY,
			CONFIG.LABEL_TEXT_SIZE,
			CONFIG.DISTANCE_TEXT_SIZE,
			CONFIG.FIRST_CONTACT_VISIBLE_SCALE,
		}
	do
		if not isFiniteNumber(value) or value < 0 then
			error("[RaidGuidanceController] RAIDS.PRESENTATION.GUIDANCE contains an invalid number", 2)
		end
	end
	if
		CONFIG.TARGET_REFRESH_SECONDS <= 0
		or CONFIG.SHOW_DISTANCE_STUDS <= CONFIG.HIDE_DISTANCE_STUDS
		or CONFIG.MARKER_WIDTH_PIXELS <= 0
		or CONFIG.MARKER_HEIGHT_PIXELS <= 0
		or CONFIG.ICON_SIZE_PIXELS <= 0
		or CONFIG.BACKGROUND_TRANSPARENCY > 1
		or CONFIG.TEXT_STROKE_TRANSPARENCY > 1
		or CONFIG.FIRST_CONTACT_VISIBLE_SCALE <= 0
		or CONFIG.FIRST_CONTACT_VISIBLE_SCALE > 1
		or type(CONFIG.SCREEN_GUI_NAME) ~= "string"
		or CONFIG.SCREEN_GUI_NAME == ""
		or type(CONFIG.LABEL_TEXT) ~= "string"
		or CONFIG.LABEL_TEXT == ""
		or type(CONFIG.FIRST_CONTACT_LABEL_TEXT) ~= "string"
		or CONFIG.FIRST_CONTACT_LABEL_TEXT == ""
		or type(CONFIG.DISTANCE_SUFFIX) ~= "string"
		or typeof(CONFIG.ACCENT_COLOR) ~= "Color3"
	then
		error("[RaidGuidanceController] RAIDS.PRESENTATION.GUIDANCE is invalid", 2)
	end
end

local function setFullscreenInsets(gui: ScreenGui)
	gui.IgnoreGuiInset = true
	pcall(function()
		(gui :: any).ScreenInsets = Enum.ScreenInsets.None
	end)
	pcall(function()
		(gui :: any).SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	end)
	pcall(function()
		(gui :: any).ClipToDeviceSafeArea = false
	end)
end

local function makeTextLabel(name: string, size: UDim2, position: UDim2, font: Enum.Font, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.FontFace = if font == Enum.Font.GothamBold then MoonConfig.TITLE_FONT else MoonConfig.BODY_FONT
	label.Position = position
	label.Size = size
	label.TextColor3 = FOUNDATION_COLORS.PRIMARY_TEXT_COLOR
	label.TextSize = textSize
	label.TextStrokeColor3 = FOUNDATION_COLORS.BACKGROUND_COLOR
	label.TextStrokeTransparency = CONFIG.TEXT_STROKE_TRANSPARENCY
	label.ZIndex = 3
	return label
end

local function buildGui()
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local existing = playerGui:FindFirstChild(CONFIG.SCREEN_GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = CONFIG.SCREEN_GUI_NAME
	gui.DisplayOrder = CONFIG.DISPLAY_ORDER
	gui.Enabled = false
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	setFullscreenInsets(gui)
	gui.Parent = playerGui

	local canvas = Instance.new("Frame")
	canvas.Name = "Canvas"
	canvas.BackgroundTransparency = 1
	canvas.BorderSizePixel = 0
	canvas.Size = UDim2.fromScale(1, 1)
	canvas.Parent = gui

	local root = Instance.new("Frame")
	root.Name = "RaidAreaMarker"
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.BackgroundColor3 = FOUNDATION_COLORS.BACKGROUND_COLOR
	root.BackgroundTransparency = CONFIG.BACKGROUND_TRANSPARENCY
	root.BorderSizePixel = 0
	root.Size = UDim2.fromOffset(CONFIG.MARKER_WIDTH_PIXELS, CONFIG.MARKER_HEIGHT_PIXELS)
	root.Visible = false
	root.ZIndex = 1
	root.Parent = canvas
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, CONFIG.CORNER_RADIUS_PIXELS)
	corner.Parent = root

	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = CONFIG.ACCENT_COLOR
	stroke.Thickness = CONFIG.STROKE_THICKNESS_PIXELS
	stroke.Transparency = 0
	stroke.Parent = root

	local accent = Instance.new("Frame")
	accent.Name = "Accent"
	accent.BackgroundColor3 = CONFIG.ACCENT_COLOR
	accent.BorderSizePixel = 0
	accent.Size = UDim2.fromOffset(CONFIG.STROKE_THICKNESS_PIXELS, CONFIG.MARKER_HEIGHT_PIXELS)
	accent.ZIndex = 2
	accent.Parent = root

	local arrow = makeTextLabel(
		"DirectionArrow",
		UDim2.fromOffset(CONFIG.ICON_SIZE_PIXELS, CONFIG.ICON_SIZE_PIXELS),
		UDim2.new(0, CONFIG.ICON_INSET_PIXELS, 0.5, -CONFIG.ICON_SIZE_PIXELS * 0.5),
		Enum.Font.GothamBold,
		CONFIG.ICON_SIZE_PIXELS
	)
	arrow.Text = "▲"
	arrow.TextColor3 = CONFIG.ACCENT_COLOR
	arrow.TextScaled = true
	arrow.Parent = root

	local glyph = makeTextLabel(
		"AreaGlyph",
		UDim2.fromOffset(CONFIG.ICON_SIZE_PIXELS, CONFIG.ICON_SIZE_PIXELS),
		UDim2.new(0, CONFIG.ICON_INSET_PIXELS, 0.5, -CONFIG.ICON_SIZE_PIXELS * 0.5),
		Enum.Font.GothamBold,
		CONFIG.ICON_SIZE_PIXELS
	)
	glyph.Text = "◆"
	glyph.TextColor3 = CONFIG.ACCENT_COLOR
	glyph.TextScaled = true
	glyph.Parent = root

	local labelInset = CONFIG.ICON_INSET_PIXELS * 2 + CONFIG.ICON_SIZE_PIXELS
	local title = makeTextLabel(
		"Title",
		UDim2.new(1, -labelInset - CONFIG.TEXT_RIGHT_INSET_PIXELS, 0.5, 0),
		UDim2.fromOffset(labelInset, 0),
		Enum.Font.GothamBold,
		CONFIG.LABEL_TEXT_SIZE
	)
	title.Text = CONFIG.LABEL_TEXT
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = root

	local distance = makeTextLabel(
		"Distance",
		UDim2.new(1, -labelInset - CONFIG.TEXT_RIGHT_INSET_PIXELS, 0.5, 0),
		UDim2.new(0, labelInset, 0.5, 0),
		Enum.Font.GothamMedium,
		CONFIG.DISTANCE_TEXT_SIZE
	)
	distance.TextColor3 = FOUNDATION_COLORS.MUTED_TEXT_COLOR
	distance.TextXAlignment = Enum.TextXAlignment.Left
	distance.Parent = root
	Moon.Shell(root)
	accent.Visible = false
	arrow.TextTransparency = 1
	glyph.TextTransparency = 1
	Moon.Icon(arrow, "MoonDirection", MoonConfig.ASSETS.Right, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1)).Rotation =
		-90
	Moon.Icon(glyph, "MoonTarget", MoonConfig.ASSETS.Target, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))

	screenGui = gui
	marker = root
	arrowLabel = arrow
	areaGlyph = glyph
	distanceLabel = distance
	titleLabel = title
	markerScale = scale
end

local function getCharacterRoot(): BasePart?
	local character = localPlayer.Character
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil
	end
	return root
end

local function appendLivingRaidEnemyPositions(candidates: { Vector3 }, enemiesByPosition: { [Vector3]: Model })
	for enemy in trackedEnemies do
		if not enemy:IsDescendantOf(Workspace) or enemy:GetAttribute("EnemyDead") == true then
			continue
		end
		local sourceId = enemy:GetAttribute(PRESENTATION.ENEMY_SOURCE_ATTRIBUTE_NAME)
		if
			type(sourceId) == "string"
			and string.sub(sourceId, 1, #PRESENTATION.RAID_SOURCE_PREFIX) == PRESENTATION.RAID_SOURCE_PREFIX
		then
			local position = enemy:GetPivot().Position
			table.insert(candidates, position)
			enemiesByPosition[position] = enemy
		end
	end
end

local function appendCarrierPositions(candidates: { Vector3 })
	local runtime = Workspace:FindFirstChild(UFO_CONFIG.RUNTIME_FOLDER_NAME)
	local stateRoot = if runtime ~= nil then runtime:FindFirstChild(UFO_CONFIG.STATE_FOLDER_NAME) else nil
	local raidId = Workspace:GetAttribute(RAID_ATTRIBUTES.ID)
	if stateRoot == nil or not stateRoot:IsA("Folder") or type(raidId) ~= "string" or raidId == "" then
		return
	end
	for _, child in stateRoot:GetChildren() do
		if
			child:IsA("Folder")
			and child:GetAttribute(UFO_CONFIG.OWNED_ATTRIBUTE_NAME) == true
			and child:GetAttribute(UFO_ATTRIBUTES.RAID_ID) == raidId
		then
			local hoverPosition = child:GetAttribute(UFO_ATTRIBUTES.HOVER_POSITION)
			if typeof(hoverPosition) == "Vector3" then
				table.insert(candidates, hoverPosition - Vector3.yAxis * UFO_CONFIG.HOVER_HEIGHT_STUDS)
			end
		end
	end
end

local function getGuidanceTarget(origin: Vector3): (Vector3?, number, Model?)
	local enemyPositions: { Vector3 } = {}
	local enemiesByPosition: { [Vector3]: Model } = {}
	appendLivingRaidEnemyPositions(enemyPositions, enemiesByPosition)
	local target, distance = RaidGuidanceRules.SelectNearest(origin, enemyPositions)
	if target ~= nil then
		return target, distance, enemiesByPosition[target]
	end

	local fallbackPositions: { Vector3 } = {}
	appendCarrierPositions(fallbackPositions)
	local dropPosition = Workspace:GetAttribute(RAID_ATTRIBUTES.DROP_POSITION)
	if typeof(dropPosition) == "Vector3" and dropPosition ~= Vector3.zero then
		table.insert(fallbackPositions, dropPosition)
	end
	local fallback, fallbackDistance = RaidGuidanceRules.SelectNearest(origin, fallbackPositions)
	return fallback, fallbackDistance, nil
end

local function isThreatVisible(target: Vector3, enemy: Model?): boolean
	local camera = Workspace.CurrentCamera
	if camera == nil or enemy == nil then
		return false
	end
	local projected, onScreen = camera:WorldToViewportPoint(target)
	if not onScreen or projected.Z <= 0 then
		return false
	end
	local filter: { Instance } = { enemy }
	local character = localPlayer.Character
	if character ~= nil then
		table.insert(filter, character)
	end
	visibilityRaycastParams.FilterDescendantsInstances = filter
	return Workspace:Raycast(camera.CFrame.Position, target - camera.CFrame.Position, visibilityRaycastParams) == nil
end

local function updateMarkerProminence(reduced: boolean, firstContact: boolean)
	local currentMarker = marker :: Frame
	local scale = markerScale :: UIScale
	local distance = distanceLabel :: TextLabel
	local compactSize = CONFIG.ICON_SIZE_PIXELS + CONFIG.ICON_INSET_PIXELS * 2
	currentMarker.Size = if reduced
		then UDim2.fromOffset(compactSize, compactSize)
		else UDim2.fromOffset(CONFIG.MARKER_WIDTH_PIXELS, CONFIG.MARKER_HEIGHT_PIXELS)
	scale.Scale = if reduced then CONFIG.FIRST_CONTACT_VISIBLE_SCALE else 1
	local title = titleLabel :: TextLabel
	title.Text = if firstContact then CONFIG.FIRST_CONTACT_LABEL_TEXT else CONFIG.LABEL_TEXT
	title.Visible = not reduced
	distance.Visible = not reduced
end

local function clampAxis(value: number, minimum: number, maximum: number, fallback: number): number
	if maximum < minimum then
		return fallback
	end
	return math.clamp(value, minimum, maximum)
end

local function updateMarkerPosition(camera: Camera, target: Vector3)
	local currentMarker = marker :: Frame
	local currentArrow = arrowLabel :: TextLabel
	local currentGlyph = areaGlyph :: TextLabel
	local canvas = currentMarker.Parent
	if canvas == nil or not canvas:IsA("GuiObject") then
		currentMarker.Visible = false
		return
	end
	local viewport = canvas.AbsoluteSize
	if viewport.X <= 0 or viewport.Y <= 0 then
		currentMarker.Visible = false
		return
	end

	local projected, projectedOnScreen = camera:WorldToScreenPoint(target)
	local raw = Vector2.new(projected.X, projected.Y) - canvas.AbsolutePosition
	local center = viewport * 0.5
	local halfMarker = currentMarker.AbsoluteSize * 0.5
	local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
	local safeMinimum = topLeftInset + halfMarker + Vector2.one * CONFIG.EDGE_GUTTER_PIXELS
	local safeMaximum = viewport
		- bottomRightInset
		- halfMarker
		- Vector2.new(CONFIG.EDGE_GUTTER_PIXELS, CONFIG.EDGE_GUTTER_PIXELS + CONFIG.BOTTOM_CONTROL_RESERVE_PIXELS)
	local onScreen = projectedOnScreen
		and projected.Z > 0
		and raw.X >= safeMinimum.X
		and raw.X <= safeMaximum.X
		and raw.Y >= safeMinimum.Y
		and raw.Y <= safeMaximum.Y
	local position = raw
	local direction = raw - center

	if onScreen then
		position = Vector2.new(raw.X, raw.Y - CONFIG.ONSCREEN_Y_OFFSET_PIXELS)
	else
		if projected.Z <= 0 then
			direction = -direction
		end
		if direction.Magnitude < 0.001 then
			direction = Vector2.new(0, -1)
		end
		local safeHalf = Vector2.new(
			math.max(1, (safeMaximum.X - safeMinimum.X) * 0.5),
			math.max(1, (safeMaximum.Y - safeMinimum.Y) * 0.5)
		)
		local xScale = if math.abs(direction.X) > 0.001 then safeHalf.X / math.abs(direction.X) else math.huge
		local yScale = if math.abs(direction.Y) > 0.001 then safeHalf.Y / math.abs(direction.Y) else math.huge
		position = center + direction * math.min(xScale, yScale)
		currentArrow.Rotation = math.deg(math.atan2(direction.Y, direction.X)) + 90
	end

	position = Vector2.new(
		clampAxis(position.X, safeMinimum.X, safeMaximum.X, center.X),
		clampAxis(position.Y, safeMinimum.Y, safeMaximum.Y, center.Y)
	)
	currentMarker.Position = UDim2.fromOffset(math.floor(position.X + 0.5), math.floor(position.Y + 0.5))
	currentArrow.Visible = not onScreen
	currentGlyph.Visible = onScreen
	currentMarker.Visible = true
end

local function hideGuidance()
	guidanceVisible = false
	cachedTargetPosition = nil
	if screenGui ~= nil then
		screenGui.Enabled = false
	end
	if marker ~= nil then
		marker.Visible = false
	end
end

local function refreshGuidanceTarget()
	local currentScreenGui = screenGui
	local currentMarker = marker
	local currentDistanceLabel = distanceLabel
	local characterRoot = getCharacterRoot()
	local firstContact = Workspace:GetAttribute(RAID_ATTRIBUTES.NUMBER) == 1
	if
		currentScreenGui == nil
		or currentMarker == nil
		or currentDistanceLabel == nil
		or characterRoot == nil
		or localPlayer:GetAttribute("RunParticipant") ~= true
		or localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) == true
		or localPlayer:GetAttribute(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME) == true
		or not RaidGuidanceRules.IsGuidanceState(
			Workspace:GetAttribute(RAID_ATTRIBUTES.STATE),
			firstContact,
			RAID_STATES
		)
	then
		hideGuidance()
		return
	end

	local target, distance, enemy = getGuidanceTarget(characterRoot.Position)
	if target == nil then
		hideGuidance()
		return
	end
	local reduced: boolean
	guidanceVisible, reduced = RaidGuidanceRules.ShouldShow(
		guidanceVisible,
		distance,
		CONFIG.SHOW_DISTANCE_STUDS,
		CONFIG.HIDE_DISTANCE_STUDS,
		firstContact,
		firstContact and isThreatVisible(target, enemy)
	)
	if not guidanceVisible then
		cachedTargetPosition = nil
		currentScreenGui.Enabled = false
		currentMarker.Visible = false
		return
	end

	cachedTargetPosition = target
	updateMarkerProminence(reduced, firstContact)
	currentDistanceLabel.Text = `{math.floor(distance + 0.5)}{CONFIG.DISTANCE_SUFFIX}`
	currentScreenGui.Enabled = true
end

local function renderGuidanceMarker(_deltaTime: number)
	local currentMarker = marker
	local target = cachedTargetPosition
	if not guidanceVisible or currentMarker == nil or target == nil then
		if currentMarker ~= nil and currentMarker.Visible then
			currentMarker.Visible = false
		end
		return
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		if currentMarker.Visible then
			currentMarker.Visible = false
		end
		return
	end

	updateMarkerPosition(camera, target)
end

local function trackEnemy(instance: Instance)
	if instance:IsA("Model") then
		trackedEnemies[instance] = true
	end
end

local function untrackEnemy(instance: Instance)
	if instance:IsA("Model") then
		trackedEnemies[instance] = nil
	end
end

function RaidGuidanceController.Init()
	validateConfig()
	buildGui()
	for _, instance in CollectionService:GetTagged(ENEMY_TAG) do
		trackEnemy(instance)
	end
	CollectionService:GetInstanceAddedSignal(ENEMY_TAG):Connect(trackEnemy)
	CollectionService:GetInstanceRemovedSignal(ENEMY_TAG):Connect(untrackEnemy)
end

function RaidGuidanceController.Start()
	RunService:UnbindFromRenderStep(RENDER_STEP_NAME)
	-- Nearest-target scans and their temporary tables stay on the throttled loop.
	-- The render step projects only one cached point after camera controllers update.
	RunService:BindToRenderStep(RENDER_STEP_NAME, RENDER_STEP_PRIORITY, renderGuidanceMarker)
	while true do
		refreshGuidanceTarget()
		task.wait(CONFIG.TARGET_REFRESH_SECONDS)
	end
end

return RaidGuidanceController
