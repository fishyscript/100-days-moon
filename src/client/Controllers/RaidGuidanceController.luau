--!strict

-- Points players at a later raid: the tutorial's white chevron with the HUD's red dot, pinned to
-- the screen edge toward the raid, or hovering over it pointing down once it's in view, with a
-- RAID AREA label and the distance beside it. While no raid needs it, the same marker points
-- at a Scanner ping (docs/specs/exploration-content.md), labelled with what the Scanner found.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local FieldItemRules = require(ReplicatedStorage.Shared.Modules.FieldItemRules)
local RaidGuidanceRules = require(ReplicatedStorage.Shared.Modules.RaidGuidanceRules)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local GuidanceChevron = require(script.Parent.Parent.UI.GuidanceChevron)

local RaidGuidanceController = {
	Priority = 74,
}

local localPlayer = Players.LocalPlayer
local RAID_CONFIG = GameConfig.RAIDS
local RAID_STATES = RAID_CONFIG.STATES
local RAID_ATTRIBUTES = RAID_CONFIG.ATTRIBUTES
local PRESENTATION = RAID_CONFIG.PRESENTATION
local CONFIG = PRESENTATION.GUIDANCE
local SCANNER = GameConfig.FIELD_ITEMS.SCANNER
local ENEMY_TAG = GameConfig.ENEMIES.TAG_NAME
local CHEVRON_SIZE: number = GameConfig.FOUNDATION.TUTORIAL.HINTS.EDGE_CHEVRON_SIZE_PIXELS
local CHEVRON_RADIUS = CHEVRON_SIZE * 0.5
local REDUCED_MOTION_ATTRIBUTE = HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE
local RENDER_STEP_NAME = "RaidGuidanceMarker"
local RENDER_STEP_PRIORITY = Enum.RenderPriority.Camera.Value + 10
-- In view, the label sits beside the downward chevron: right unless that runs off screen.
local SIDE_RIGHT = Vector2.new(1, 0)
local SIDE_LEFT = Vector2.new(-1, 0)
local DOWN_ROTATION = 90
-- The HUD pieces (children of HUD.Main) the off-screen marker steps out of.
local AVOID_HUD_PIECES = {
	HUDConfig.HINTS.SHORTCUTS_NAME,
	HUDConfig.NAMES.CREWMATES_HOLDER,
	HUDConfig.DAY_CLOCK.NAME,
	HUDConfig.DAY.NAME,
	HUDConfig.NAMES.NOTIFICATIONS,
}
local ALIGNMENTS: { [string]: Enum.TextXAlignment } = {
	Left = Enum.TextXAlignment.Left,
	Right = Enum.TextXAlignment.Right,
	Center = Enum.TextXAlignment.Center,
}

local trackedEnemies: { [Model]: boolean } = {}
local screenGui: ScreenGui? = nil
local marker: Frame? = nil
local sizeScale: UIScale? = nil
local popScale: UIScale? = nil
local chevron: GuidanceChevron.Chevron? = nil
local labelFrame: Frame? = nil
local labelHalfSize = Vector2.zero
local titleText: GuidanceChevron.ShadowText? = nil
local distanceText: GuidanceChevron.ShadowText? = nil
local popTween: Tween? = nil
local markerShown = false
local currentScale = 1
local appliedLabelOffset = Vector2.new(math.huge, math.huge)
local labelOffset = Vector2.zero
-- HUD pieces the off-screen marker steps out of, as canvas-space { minX, minY, maxX, maxY },
-- refreshed on the target loop rather than per frame.
local obstacles: { { number } } = {}
local obstaclePool: { { number } } = {}
local markerBox: { number } = { 0, 0, 0, 0 }
local guidanceVisible = false
-- The raid marker's own show/hide hysteresis; guidanceVisible is whatever the marker shows now.
local raidGuidanceVisible = false
local currentTitle: string = CONFIG.LABEL_TEXT
local cachedTargetPosition: Vector3? = nil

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
			CONFIG.ONSCREEN_LIFT_PIXELS,
			CONFIG.LABEL_WIDTH_PIXELS,
			CONFIG.LABEL_GAP_PIXELS,
			CONFIG.LABEL_SIDE_ALIGN_THRESHOLD,
			CONFIG.TITLE_TEXT_SIZE,
			CONFIG.DISTANCE_TEXT_SIZE,
			CONFIG.POP_FROM_SCALE,
			CONFIG.POP_SECONDS,
		}
	do
		if not isFiniteNumber(value) or value < 0 then
			error("[RaidGuidanceController] RAIDS.PRESENTATION.GUIDANCE contains an invalid number", 2)
		end
	end
	if
		CONFIG.TARGET_REFRESH_SECONDS <= 0
		or CONFIG.SHOW_DISTANCE_STUDS <= CONFIG.HIDE_DISTANCE_STUDS
		or CONFIG.LABEL_WIDTH_PIXELS <= 0
		or CONFIG.TITLE_TEXT_SIZE <= 0
		or CONFIG.DISTANCE_TEXT_SIZE <= 0
		or CONFIG.POP_FROM_SCALE <= 0
		or CONFIG.POP_FROM_SCALE > 1
		or type(CONFIG.SCREEN_GUI_NAME) ~= "string"
		or CONFIG.SCREEN_GUI_NAME == ""
		or type(CONFIG.FONT_ASSET) ~= "string"
		or CONFIG.FONT_ASSET == ""
		or type(CONFIG.LABEL_TEXT) ~= "string"
		or CONFIG.LABEL_TEXT == ""
		or type(CONFIG.DISTANCE_SUFFIX) ~= "string"
		or typeof(CONFIG.DOT_COLOR) ~= "Color3"
		or not isFiniteNumber(CONFIG.AVOID_GAP_PIXELS)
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

local function blankFrame(name: string, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Interactable = false
	frame.Parent = parent
	return frame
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

	local canvas = blankFrame("Canvas", gui)
	canvas.Size = UDim2.fromScale(1, 1)

	-- Centered on the chevron. The outer scale follows the screen size; the inner one pops.
	local root = blankFrame("RaidAreaMarker", canvas)
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Size = UDim2.fromOffset(CHEVRON_SIZE, CHEVRON_SIZE)
	root.Visible = false
	local rootScale = Instance.new("UIScale")
	rootScale.Name = "ScreenScale"
	rootScale.Parent = root
	-- Centered, so the pop grows from the chevron rather than the corner.
	local content = blankFrame("Content", root)
	content.AnchorPoint = Vector2.new(0.5, 0.5)
	content.Position = UDim2.fromScale(0.5, 0.5)
	content.Size = UDim2.fromScale(1, 1)
	local contentScale = Instance.new("UIScale")
	contentScale.Name = "PopScale"
	contentScale.Parent = content

	local arrow = GuidanceChevron.new({ name = "Chevron", dotColor = CONFIG.DOT_COLOR, zIndex = 2 })
	arrow.root.Position = UDim2.fromScale(0.5, 0.5)
	arrow.root.Parent = content

	local titleHeight = CONFIG.TITLE_TEXT_SIZE + 2
	local distanceHeight = CONFIG.DISTANCE_TEXT_SIZE + 2
	local label = blankFrame("Label", content)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size = UDim2.fromOffset(CONFIG.LABEL_WIDTH_PIXELS, titleHeight + distanceHeight)
	labelHalfSize = Vector2.new(CONFIG.LABEL_WIDTH_PIXELS, titleHeight + distanceHeight) * 0.5
	local title = GuidanceChevron.NewText(
		"Title",
		label,
		Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.Bold),
		CONFIG.TITLE_TEXT_SIZE,
		UDim2.fromOffset(0, 0),
		UDim2.new(1, 0, 0, titleHeight),
		4
	)
	GuidanceChevron.SetText(title, CONFIG.LABEL_TEXT)
	local distance = GuidanceChevron.NewText(
		"Distance",
		label,
		Font.new(CONFIG.FONT_ASSET, Enum.FontWeight.Heavy),
		CONFIG.DISTANCE_TEXT_SIZE,
		UDim2.fromOffset(0, titleHeight),
		UDim2.new(1, 0, 0, distanceHeight),
		4
	)

	screenGui = gui
	marker = root
	sizeScale = rootScale
	popScale = contentScale
	chevron = arrow
	labelFrame = label
	titleText = title
	distanceText = distance
end

local function isReducedMotion(): boolean
	return localPlayer:GetAttribute(REDUCED_MOTION_ATTRIBUTE) == true
end

local function setMarkerShown(shown: boolean)
	local currentMarker, arrow, pop = marker, chevron, popScale
	if currentMarker == nil or arrow == nil or pop == nil or shown == markerShown then
		return
	end
	markerShown = shown
	currentMarker.Visible = shown
	local tween = popTween
	if tween then
		tween:Cancel()
		popTween = nil
	end
	pop.Scale = 1
	local reduced = isReducedMotion()
	GuidanceChevron.SetNudging(arrow, shown and not reduced)
	if shown and not reduced then
		pop.Scale = CONFIG.POP_FROM_SCALE
		local nextTween = TweenService:Create(
			pop,
			TweenInfo.new(CONFIG.POP_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		nextTween:Play()
		popTween = nextTween
	end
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

local function appendLivingRaidEnemyPositions(candidates: { Vector3 }): ()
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
		end
	end
end

local function getGuidanceTarget(origin: Vector3): (Vector3?, number)
	local enemyPositions: { Vector3 } = {}
	appendLivingRaidEnemyPositions(enemyPositions)
	local target, distance = RaidGuidanceRules.SelectNearest(origin, enemyPositions)
	if target ~= nil then
		return target, distance
	end

	local fallbackPositions: { Vector3 } = {}
	local dropPosition = Workspace:GetAttribute(RAID_ATTRIBUTES.DROP_POSITION)
	if typeof(dropPosition) == "Vector3" and dropPosition ~= Vector3.zero then
		table.insert(fallbackPositions, dropPosition)
	end
	local fallback, fallbackDistance = RaidGuidanceRules.SelectNearest(origin, fallbackPositions)
	return fallback, fallbackDistance
end

-- A Scanner ping (FieldItemSystem sets it on the player) borrows this marker while no raid
-- needs it: the position, its distance and the label for what was found.
local function getScannerPing(origin: Vector3): (Vector3?, number, string?)
	local position = localPlayer:GetAttribute(SCANNER.POSITION_ATTRIBUTE_NAME)
	if typeof(position) ~= "Vector3" then
		return nil, math.huge, nil
	end
	local distance = (position - origin).Magnitude
	if
		not FieldItemRules.IsPingLive(
			Workspace:GetServerTimeNow(),
			localPlayer:GetAttribute(SCANNER.EXPIRES_AT_ATTRIBUTE_NAME),
			distance
		)
	then
		return nil, math.huge, nil
	end
	local kind = localPlayer:GetAttribute(SCANNER.KIND_ATTRIBUTE_NAME)
	return position, distance, FieldItemRules.GetScanLabel(if kind == "Astronaut" then "Astronaut" else "Cache")
end

local function clampAxis(value: number, minimum: number, maximum: number, fallback: number): number
	if maximum < minimum then
		return fallback
	end
	return math.clamp(value, minimum, maximum)
end

-- Moves the label to `side` of the chevron, in the marker's unscaled space.
local function placeLabel(side: Vector2)
	local label, title, distance = labelFrame, titleText, distanceText
	if label == nil or title == nil or distance == nil then
		return
	end
	local offset = RaidGuidanceRules.GetLabelOffset(side, CHEVRON_RADIUS, CONFIG.LABEL_GAP_PIXELS, labelHalfSize)
	labelOffset = offset
	local rounded = Vector2.new(math.floor(offset.X + 0.5), math.floor(offset.Y + 0.5))
	if rounded == appliedLabelOffset then
		return
	end
	appliedLabelOffset = rounded
	label.Position = UDim2.new(0.5, rounded.X, 0.5, rounded.Y)
	local alignment = ALIGNMENTS[RaidGuidanceRules.GetLabelAlignment(side, CONFIG.LABEL_SIDE_ALIGN_THRESHOLD)]
	GuidanceChevron.SetTextAlignment(title, alignment)
	GuidanceChevron.SetTextAlignment(distance, alignment)
end

local function updateMarkerPosition(camera: Camera, target: Vector3)
	local currentMarker = marker :: Frame
	local arrow = chevron :: GuidanceChevron.Chevron
	local canvas = currentMarker.Parent
	if canvas == nil or not canvas:IsA("GuiObject") then
		setMarkerShown(false)
		return
	end
	local viewport = canvas.AbsoluteSize
	if viewport.X <= 0 or viewport.Y <= 0 then
		setMarkerShown(false)
		return
	end

	local projected, projectedOnScreen = camera:WorldToScreenPoint(target)
	local raw = Vector2.new(projected.X, projected.Y) - canvas.AbsolutePosition
	local center = viewport * 0.5
	local halfChevron = Vector2.one * (CHEVRON_RADIUS * currentScale)
	local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
	local safeMinimum = topLeftInset + halfChevron + Vector2.one * CONFIG.EDGE_GUTTER_PIXELS
	local safeMaximum = viewport
		- bottomRightInset
		- halfChevron
		- Vector2.new(CONFIG.EDGE_GUTTER_PIXELS, CONFIG.EDGE_GUTTER_PIXELS + CONFIG.BOTTOM_CONTROL_RESERVE_PIXELS)
	local onScreen = projectedOnScreen
		and projected.Z > 0
		and raw.X >= safeMinimum.X
		and raw.X <= safeMaximum.X
		and raw.Y >= safeMinimum.Y
		and raw.Y <= safeMaximum.Y
	local position = raw
	local side = SIDE_RIGHT

	if onScreen then
		position = Vector2.new(raw.X, raw.Y - CONFIG.ONSCREEN_LIFT_PIXELS * currentScale)
		arrow.arrow.Rotation = DOWN_ROTATION
		local labelReach = (CHEVRON_RADIUS + CONFIG.LABEL_GAP_PIXELS + labelHalfSize.X * 2) * currentScale
		side = if position.X + labelReach <= viewport.X - CONFIG.EDGE_GUTTER_PIXELS then SIDE_RIGHT else SIDE_LEFT
	else
		local direction = raw - center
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
		arrow.arrow.Rotation = RaidGuidanceRules.GetPointingRotation(direction)
		-- The label sits on the screen-center side, so it stays in view.
		side = -direction
	end

	position = Vector2.new(
		clampAxis(position.X, safeMinimum.X, safeMaximum.X, center.X),
		clampAxis(position.Y, safeMinimum.Y, safeMaximum.Y, center.Y)
	)
	placeLabel(side)
	local x, y = position.X, position.Y
	if not onScreen then
		-- The chevron and its label, in screen pixels around the chevron's center.
		local labelCenter = labelOffset * currentScale
		local labelHalf = labelHalfSize * currentScale
		local radius = CHEVRON_RADIUS * currentScale
		markerBox[1] = math.min(-radius, labelCenter.X - labelHalf.X)
		markerBox[2] = math.min(-radius, labelCenter.Y - labelHalf.Y)
		markerBox[3] = math.max(radius, labelCenter.X + labelHalf.X)
		markerBox[4] = math.max(radius, labelCenter.Y + labelHalf.Y)
		-- Keep the whole box on screen (near a corner the label can reach past the edge), then
		-- step it out of the HUD; both moves head toward the center.
		local gutter = CONFIG.EDGE_GUTTER_PIXELS
		x = clampAxis(
			x,
			topLeftInset.X + gutter - markerBox[1],
			viewport.X - bottomRightInset.X - gutter - markerBox[3],
			center.X
		)
		y = clampAxis(
			y,
			topLeftInset.Y + gutter - markerBox[2],
			viewport.Y - bottomRightInset.Y - gutter - CONFIG.BOTTOM_CONTROL_RESERVE_PIXELS - markerBox[4],
			center.Y
		)
		if #obstacles > 0 then
			x, y = RaidGuidanceRules.AvoidObstacles(
				x,
				y,
				markerBox,
				obstacles,
				center.X,
				center.Y,
				CONFIG.AVOID_GAP_PIXELS
			)
		end
	end
	-- This marker tracks a world point, so the projection math and this UDim2 are the intended
	-- per-frame allocations.
	currentMarker.Position = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
	setMarkerShown(true)
end

local function hideGuidance()
	guidanceVisible = false
	cachedTargetPosition = nil
	if screenGui ~= nil then
		screenGui.Enabled = false
	end
	setMarkerShown(false)
end

local function refreshObstacles()
	table.clear(obstacles)
	local canvas = if marker then marker.Parent else nil
	local hud = localPlayer.PlayerGui:FindFirstChild(HUDConfig.NAMES.SCREEN_GUI)
	local main = if hud and hud:IsA("ScreenGui") and hud.Enabled then hud:FindFirstChild(HUDConfig.NAMES.MAIN) else nil
	if canvas == nil or not canvas:IsA("GuiObject") or main == nil or not main:IsA("GuiObject") or not main.Visible then
		return
	end
	local origin = canvas.AbsolutePosition
	for _, name in AVOID_HUD_PIECES do
		local piece = main:FindFirstChild(name)
		if piece == nil or not piece:IsA("GuiObject") or not piece.Visible then
			continue
		end
		-- The visible children's bounds, so an empty container (no notifications) isn't avoided.
		local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
		local hasChildren = false
		for _, child in piece:GetChildren() do
			if child:IsA("GuiObject") then
				hasChildren = true
				local size = child.AbsoluteSize
				if child.Visible and size.X > 0 and size.Y > 0 then
					local at = child.AbsolutePosition - origin
					minX, minY = math.min(minX, at.X), math.min(minY, at.Y)
					maxX, maxY = math.max(maxX, at.X + size.X), math.max(maxY, at.Y + size.Y)
				end
			end
		end
		if not hasChildren then
			local at, size = piece.AbsolutePosition - origin, piece.AbsoluteSize
			minX, minY, maxX, maxY = at.X, at.Y, at.X + size.X, at.Y + size.Y
		end
		if maxX > minX and maxY > minY then
			local index = #obstacles + 1
			local entry = obstaclePool[index] or {}
			obstaclePool[index] = entry
			entry[1], entry[2], entry[3], entry[4] = minX, minY, maxX, maxY
			obstacles[index] = entry
		end
	end
end

local function refreshScale(camera: Camera?)
	local scale = sizeScale
	if scale == nil or camera == nil then
		return
	end
	local nextScale = ResponsiveUIRules.GetNotificationScale(camera.ViewportSize, UserInputService.TouchEnabled)
	if isFiniteNumber(nextScale) and nextScale > 0 and nextScale ~= currentScale then
		currentScale = nextScale
		scale.Scale = nextScale
	end
end

local function refreshGuidanceTarget(): ()
	local currentScreenGui = screenGui
	local currentMarker = marker
	local currentDistance = distanceText
	local characterRoot = getCharacterRoot()
	local firstContact = Workspace:GetAttribute(RAID_ATTRIBUTES.NUMBER) == 1
	if
		currentScreenGui == nil
		or currentMarker == nil
		or currentDistance == nil
		or characterRoot == nil
		or localPlayer:GetAttribute("RunParticipant") ~= true
		or localPlayer:GetAttribute(GameConfig.CRAFTING.PRESENTATION_ATTRIBUTE_NAME) == true
		or localPlayer:GetAttribute(GameConfig.CRAFTING.OUTPUT_INTERACTION_ATTRIBUTE_NAME) == true
		or localPlayer:GetAttribute(HUDConfig.ATTRIBUTES.PANEL_OPEN) == true
	then
		raidGuidanceVisible = false
		hideGuidance()
		return
	end

	local origin = characterRoot.Position
	local target: Vector3? = nil
	local distance = math.huge
	local title: string = CONFIG.LABEL_TEXT
	local raidTarget: Vector3? = nil
	local raidDistance = math.huge
	if RaidGuidanceRules.IsGuidanceState(Workspace:GetAttribute(RAID_ATTRIBUTES.STATE), firstContact, RAID_STATES) then
		raidTarget, raidDistance = getGuidanceTarget(origin)
	end
	if raidTarget ~= nil then
		raidGuidanceVisible = RaidGuidanceRules.ShouldShow(
			raidGuidanceVisible,
			raidDistance,
			CONFIG.SHOW_DISTANCE_STUDS,
			CONFIG.HIDE_DISTANCE_STUDS
		)
		if raidGuidanceVisible then
			target, distance = raidTarget, raidDistance
		end
	else
		raidGuidanceVisible = false
	end
	-- The raid comes first; a Scanner ping shows whenever the raid marker is not up.
	if target == nil then
		local pingPosition, pingDistance, pingTitle = getScannerPing(origin)
		if pingPosition ~= nil and pingTitle ~= nil then
			target, distance, title = pingPosition, pingDistance, pingTitle
		end
	end
	if target == nil then
		hideGuidance()
		return
	end
	guidanceVisible = true
	if title ~= currentTitle then
		local currentTitleText = titleText
		if currentTitleText ~= nil then
			GuidanceChevron.SetText(currentTitleText, title)
			currentTitle = title
		end
	end

	cachedTargetPosition = target
	refreshScale(Workspace.CurrentCamera)
	refreshObstacles()
	GuidanceChevron.SetText(currentDistance, `{math.floor(distance + 0.5)}{CONFIG.DISTANCE_SUFFIX}`)
	currentScreenGui.Enabled = true
end

local function renderGuidanceMarker(_deltaTime: number)
	local currentMarker = marker
	local target = cachedTargetPosition
	if not guidanceVisible or currentMarker == nil or target == nil then
		setMarkerShown(false)
		return
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		setMarkerShown(false)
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
	-- Reduced motion turned on mid-raid stops the nudge at once, like the tutorial chevron.
	localPlayer:GetAttributeChangedSignal(REDUCED_MOTION_ATTRIBUTE):Connect(function()
		local arrow = chevron
		if arrow and markerShown then
			GuidanceChevron.SetNudging(arrow, not isReducedMotion())
		end
	end)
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
