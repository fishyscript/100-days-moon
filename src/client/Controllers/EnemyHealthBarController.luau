--!strict

-- Name and health bar over every living enemy near the camera (docs/specs/enemy-health-bars.md).
-- Display only: Health, MaxHealth, the Enemy tag and EnemyDead all replicate from the server.
-- Bars live in PlayerGui with ResetOnSpawn off and never write BillboardGui.Enabled, which
-- CinematicVisibilityLease owns during cinematics; they fade through their own opacity instead.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local EnemyHealthBarRules = require(ReplicatedStorage.Shared.Modules.EnemyHealthBarRules)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local HUDController = require(script.Parent.HUDController)

local CONFIG = GameConfig.ENEMIES.HEALTH_BAR
local STYLE = GameConfig.HUD.GENERATOR_BILLBOARD.STYLE
local ENEMY_DEFINITIONS: { [string]: any } = GameConfig.ENEMIES :: any
local REDUCED_MOTION_ATTRIBUTE = HUDConfig.MOTION.REDUCED_MOTION_ATTRIBUTE

local BAR_SIZE: Vector2 = CONFIG.BAR_SIZE_PIXELS
local LABEL_SIZE: Vector2 = CONFIG.LABEL_SIZE_PIXELS
local SHOW_LABEL = CONFIG.SHOW_LABEL == true
-- Layout in unscaled pixels: the name over the bar, both centred. Children use scale
-- positions, so only the BillboardGui size and corner radii change with the phone scale.
local WIDTH = if SHOW_LABEL then math.max(BAR_SIZE.X, LABEL_SIZE.X) else BAR_SIZE.X
local LABEL_BLOCK = if SHOW_LABEL then LABEL_SIZE.Y + CONFIG.LABEL_GAP_PIXELS else 0
local HEIGHT = LABEL_BLOCK + BAR_SIZE.Y

local FILL_TWEEN = TweenInfo.new(CONFIG.FILL_TWEEN_SECONDS, CONFIG.EASING_STYLE, CONFIG.EASING_DIRECTION)
local CHIP_TWEEN = TweenInfo.new(CONFIG.CHIP_TWEEN_SECONDS, CONFIG.EASING_STYLE, CONFIG.EASING_DIRECTION)
local FADE_TWEEN = TweenInfo.new(CONFIG.FADE_SECONDS, CONFIG.EASING_STYLE, CONFIG.EASING_DIRECTION)

type Record = {
	model: Model,
	humanoid: Humanoid?,
	root: BasePart?,
	gui: BillboardGui,
	label: TextLabel?,
	plate: Frame,
	track: Frame,
	fill: Frame,
	chip: Frame,
	corners: { UICorner },
	opacity: NumberValue,
	ratio: number,
	alive: boolean,
	shown: boolean,
	fadeTween: Tween?,
	fillTween: Tween?,
	chipTween: Tween?,
	chipJob: thread?,
	connections: { RBXScriptConnection },
	humanoidConnections: { RBXScriptConnection },
}

local localPlayer = Players.LocalPlayer
local playerGui: PlayerGui? = nil
local records: { [Model]: Record } = {}
local phoneScale = 1
local viewportConnection: RBXScriptConnection? = nil

local EnemyHealthBarController = {}

local function isReduced(): boolean
	return localPlayer:GetAttribute(REDUCED_MOTION_ATTRIBUTE) == true
end

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
end

local function cancelMotion(record: Record): ()
	if record.fillTween then
		record.fillTween:Cancel()
		record.fillTween = nil
	end
	if record.chipTween then
		record.chipTween:Cancel()
		record.chipTween = nil
	end
	if record.chipJob then
		task.cancel(record.chipJob)
		record.chipJob = nil
	end
end

local function findPart(model: Model, name: string): BasePart?
	local part = model:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

local function getDisplayName(model: Model): string
	local name = model:GetAttribute(CONFIG.DISPLAY_NAME_ATTRIBUTE)
	if type(name) == "string" and name ~= "" then
		return name
	end
	local enemyType = model:GetAttribute(CONFIG.TYPE_ATTRIBUTE)
	if type(enemyType) ~= "string" or table.find(GameConfig.ENEMIES.TYPES, enemyType) == nil then
		return ""
	end
	local displayName = ENEMY_DEFINITIONS[enemyType].displayName
	return if type(displayName) == "string" then displayName else ""
end

local function applyOpacity(record: Record): ()
	local opacity = record.opacity.Value
	record.plate.BackgroundTransparency = EnemyHealthBarRules.GetTransparency(STYLE.BACKING_TRANSPARENCY, opacity)
	record.track.BackgroundTransparency = EnemyHealthBarRules.GetTransparency(STYLE.TRACK_TRANSPARENCY, opacity)
	record.fill.BackgroundTransparency = EnemyHealthBarRules.GetTransparency(CONFIG.FILL_TRANSPARENCY, opacity)
	record.chip.BackgroundTransparency = EnemyHealthBarRules.GetTransparency(CONFIG.CHIP_TRANSPARENCY, opacity)
	local label = record.label
	if label then
		label.TextTransparency = EnemyHealthBarRules.GetTransparency(CONFIG.LABEL_TRANSPARENCY, opacity)
		label.TextStrokeTransparency = EnemyHealthBarRules.GetTransparency(CONFIG.LABEL_STROKE_TRANSPARENCY, opacity)
	end
end

local function setShown(record: Record, shown: boolean, instant: boolean?): ()
	record.shown = shown
	if record.fadeTween then
		record.fadeTween:Cancel()
		record.fadeTween = nil
	end
	local target = if shown then 1 else 0
	if instant or isReduced() then
		record.opacity.Value = target
		return
	end
	local tween = TweenService:Create(record.opacity, FADE_TWEEN, { Value = target })
	record.fadeTween = tween
	tween:Play()
end

local function refreshVisibility(record: Record, cameraPosition: Vector3, hudVisible: boolean): ()
	local root = record.root
	local distance = if root then (root.Position - cameraPosition).Magnitude else math.huge
	local show = EnemyHealthBarRules.ShouldShow(
		hudVisible,
		record.alive,
		root ~= nil,
		distance,
		record.shown,
		CONFIG.MAX_DISTANCE_STUDS,
		CONFIG.DISTANCE_HYSTERESIS_STUDS
	)
	if show ~= record.shown then
		setShown(record, show)
	end
end

local function refreshAll(): ()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local cameraPosition = camera.CFrame.Position
	local hudVisible = HUDController.IsVisible()
	for _, record in records do
		refreshVisibility(record, cameraPosition, hudVisible)
	end
end

local function refreshOne(record: Record): ()
	local camera = Workspace.CurrentCamera
	if camera then
		refreshVisibility(record, camera.CFrame.Position, HUDController.IsVisible())
	end
end

local function applyHealth(record: Record, snap: boolean): ()
	local humanoid = record.humanoid
	local ratio = if humanoid then EnemyHealthBarRules.GetHealthRatio(humanoid.Health, humanoid.MaxHealth) else nil
	record.alive = EnemyHealthBarRules.IsAlive(record.model:GetAttribute(CONFIG.DEAD_ATTRIBUTE), ratio)
	if not record.alive or ratio == nil then
		-- Health reaches 0 a moment before EnemyDead and the tag swap, so hide at once.
		cancelMotion(record)
		if record.shown then
			setShown(record, false, true)
		end
		return
	end
	local previous = record.ratio
	record.ratio = ratio
	cancelMotion(record)
	if snap or ratio >= previous or isReduced() then
		record.fill.Size = UDim2.fromScale(ratio, 1)
		record.chip.Size = UDim2.fromScale(ratio, 1)
		return
	end
	-- The chip keeps showing the health just lost, then catches up after a beat.
	local fillTween = TweenService:Create(record.fill, FILL_TWEEN, { Size = UDim2.fromScale(ratio, 1) })
	record.fillTween = fillTween
	fillTween:Play()
	record.chipJob = task.delay(CONFIG.CHIP_DELAY_SECONDS, function(): ()
		record.chipJob = nil
		if records[record.model] ~= record then
			return
		end
		local chipTween = TweenService:Create(record.chip, CHIP_TWEEN, { Size = UDim2.fromScale(record.ratio, 1) })
		record.chipTween = chipTween
		chipTween:Play()
	end)
end

local function measureHeight(record: Record): ()
	local root = record.root
	if root == nil then
		return
	end
	-- From the head, not the bounding box: a raised weapon would push the bar up.
	local head = findPart(record.model, CONFIG.HEAD_NAME)
	local offset = if head
		then EnemyHealthBarRules.GetHeightOffset(
			root.Position.Y,
			head.Position.Y + head.Size.Y / 2,
			CONFIG.HEIGHT_MARGIN_STUDS
		)
		else nil
	record.gui.StudsOffsetWorldSpace = Vector3.new(0, offset or CONFIG.FALLBACK_HEIGHT_STUDS, 0)
end

-- Streaming can deliver the root part late, or replace it with a new instance.
local function setRoot(record: Record, root: BasePart?): ()
	record.root = root
	record.gui.Adornee = root
	if root then
		measureHeight(record)
		refreshOne(record)
	elseif record.shown then
		setShown(record, false, true)
	end
end

local function bindHumanoid(record: Record, humanoid: Humanoid): ()
	disconnectAll(record.humanoidConnections)
	record.humanoid = humanoid
	table.insert(
		record.humanoidConnections,
		humanoid.HealthChanged:Connect(function(): ()
			applyHealth(record, false)
		end)
	)
	table.insert(
		record.humanoidConnections,
		humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(function(): ()
			applyHealth(record, false)
		end)
	)
	table.insert(
		record.humanoidConnections,
		humanoid.Died:Connect(function(): ()
			applyHealth(record, true)
		end)
	)
	applyHealth(record, true)
	-- A humanoid that streams in after the bar was built makes the enemy showable now.
	refreshOne(record)
end

local function applyScale(record: Record): ()
	record.gui.Size = UDim2.fromOffset(WIDTH * phoneScale, HEIGHT * phoneScale)
	for _, corner in record.corners do
		corner.CornerRadius = UDim.new(0, CONFIG.CORNER_PIXELS * phoneScale)
	end
end

local function refreshScale(): ()
	local camera = Workspace.CurrentCamera
	local nextScale = if camera then ResponsiveUIRules.GetPhoneHudScale(camera.ViewportSize) else 1
	if nextScale == phoneScale then
		return
	end
	phoneScale = nextScale
	for _, record in records do
		applyScale(record)
	end
end

local function bindCamera(): ()
	if viewportConnection then
		viewportConnection:Disconnect()
		viewportConnection = nil
	end
	local camera = Workspace.CurrentCamera
	if camera then
		viewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end
	refreshScale()
end

local function newFrame(name: string, parent: Instance, color: Color3, position: UDim2, size: UDim2): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BorderSizePixel = 0
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 1
	frame.Position = position
	frame.Size = size
	frame.Parent = parent
	return frame
end

local function addCorner(corners: { UICorner }, parent: Instance): ()
	local corner = Instance.new("UICorner")
	corner.Parent = parent
	table.insert(corners, corner)
end

local function build(model: Model): Record
	local gui = Instance.new("BillboardGui")
	gui.Name = CONFIG.GUI_NAME
	gui.Active = false
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = CONFIG.MAX_DISTANCE_BACKSTOP_STUDS
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- Lift by half the size, so the bar's bottom edge sits at the offset point.
	gui.SizeOffset = Vector2.new(0, 0.5)

	local corners: { UICorner } = {}
	local label: TextLabel? = nil
	if SHOW_LABEL then
		local text = Instance.new("TextLabel")
		text.Name = "NameLabel"
		text.BackgroundTransparency = 1
		text.Position = UDim2.fromScale((WIDTH - LABEL_SIZE.X) / 2 / WIDTH, 0)
		text.Size = UDim2.fromScale(LABEL_SIZE.X / WIDTH, LABEL_SIZE.Y / HEIGHT)
		text.FontFace = Font.new(STYLE.FONT, STYLE.HEAVY_WEIGHT)
		text.TextColor3 = STYLE.TEXT_COLOR
		text.TextStrokeColor3 = CONFIG.LABEL_STROKE_COLOR
		text.TextScaled = true
		text.TextTransparency = 1
		text.TextStrokeTransparency = 1
		text.Text = getDisplayName(model)
		text.Parent = gui
		label = text
	end
	local plate = newFrame(
		"Plate",
		gui,
		STYLE.BACKING_COLOR,
		UDim2.fromScale((WIDTH - BAR_SIZE.X) / 2 / WIDTH, LABEL_BLOCK / HEIGHT),
		UDim2.fromScale(BAR_SIZE.X / WIDTH, BAR_SIZE.Y / HEIGHT)
	)
	addCorner(corners, plate)
	local padX = CONFIG.PLATE_PADDING_PIXELS / BAR_SIZE.X
	local padY = CONFIG.PLATE_PADDING_PIXELS / BAR_SIZE.Y
	local track =
		newFrame("Track", plate, STYLE.White, UDim2.fromScale(padX, padY), UDim2.fromScale(1 - padX * 2, 1 - padY * 2))
	addCorner(corners, track)
	local chip = newFrame("Chip", track, CONFIG.CHIP_COLOR, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	addCorner(corners, chip)
	local fill = newFrame("Fill", track, STYLE.Red, UDim2.fromScale(0, 0), UDim2.fromScale(1, 1))
	fill.ZIndex = chip.ZIndex + 1
	addCorner(corners, fill)

	local opacity = Instance.new("NumberValue")
	opacity.Value = 0

	return {
		model = model,
		humanoid = nil,
		root = nil,
		gui = gui,
		label = label,
		plate = plate,
		track = track,
		fill = fill,
		chip = chip,
		corners = corners,
		opacity = opacity,
		ratio = 1,
		alive = false,
		shown = false,
		fadeTween = nil,
		fillTween = nil,
		chipTween = nil,
		chipJob = nil,
		connections = {},
		humanoidConnections = {},
	}
end

local function unbind(model: Model): ()
	local record = records[model]
	if record == nil then
		return
	end
	records[model] = nil
	disconnectAll(record.connections)
	disconnectAll(record.humanoidConnections)
	cancelMotion(record)
	if record.fadeTween then
		record.fadeTween:Cancel()
		record.fadeTween = nil
	end
	record.gui:Destroy()
	record.opacity:Destroy()
end

local function bind(instance: Instance): ()
	local parent = playerGui
	if parent == nil or not instance:IsA("Model") or records[instance] ~= nil then
		return
	end
	local model = instance :: Model
	-- Opening fuel corpses arrive tagged and already dead.
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if model:GetAttribute(CONFIG.DEAD_ATTRIBUTE) == true or (humanoid ~= nil and humanoid.Health <= 0) then
		return
	end

	local record = build(model)
	records[model] = record
	applyScale(record)
	applyOpacity(record)
	table.insert(
		record.connections,
		record.opacity:GetPropertyChangedSignal("Value"):Connect(function(): ()
			applyOpacity(record)
		end)
	)
	table.insert(
		record.connections,
		model:GetAttributeChangedSignal(CONFIG.DEAD_ATTRIBUTE):Connect(function(): ()
			applyHealth(record, true)
		end)
	)
	table.insert(
		record.connections,
		model.ChildAdded:Connect(function(child: Instance): ()
			if child.Name == CONFIG.ROOT_PART_NAME and child:IsA("BasePart") then
				setRoot(record, child)
			elseif child.Name == CONFIG.HEAD_NAME and child:IsA("BasePart") then
				measureHeight(record)
			elseif child:IsA("Humanoid") and record.humanoid == nil then
				bindHumanoid(record, child)
			end
		end)
	)
	table.insert(
		record.connections,
		model.ChildRemoved:Connect(function(child: Instance): ()
			if child == record.root then
				setRoot(record, findPart(model, CONFIG.ROOT_PART_NAME))
			end
		end)
	)

	record.gui.Parent = parent
	if humanoid then
		bindHumanoid(record, humanoid)
	end
	setRoot(record, findPart(model, CONFIG.ROOT_PART_NAME))
end

function EnemyHealthBarController.Init(): ()
	if CONFIG.ENABLED ~= true then
		return
	end
	playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	bindCamera()
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
	for _, instance in CollectionService:GetTagged(GameConfig.ENEMIES.TAG_NAME) do
		bind(instance)
	end
	CollectionService:GetInstanceAddedSignal(GameConfig.ENEMIES.TAG_NAME):Connect(bind)
	CollectionService:GetInstanceRemovedSignal(GameConfig.ENEMIES.TAG_NAME):Connect(function(instance: Instance): ()
		if instance:IsA("Model") then
			unbind(instance)
		end
	end)
	HUDController.Changed:Connect(refreshAll)
end

function EnemyHealthBarController.Start(): ()
	if CONFIG.ENABLED ~= true then
		return
	end
	-- Low-rate distance check over at most ENEMIES.GLOBAL_LIVING_CAP records, not a RunService
	-- callback. Health changes are event driven.
	while true do
		task.wait(CONFIG.VISIBILITY_POLL_SECONDS)
		refreshAll()
	end
end

return EnemyHealthBarController
