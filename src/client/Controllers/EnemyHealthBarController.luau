--!strict

-- Name and health bar over every living enemy near the camera (docs/specs/enemy-health-bars.md).
-- Display only: Health, MaxHealth, the Enemy tag and EnemyDead all replicate from the server.
-- Bars live in PlayerGui with ResetOnSpawn off and never write BillboardGui.Enabled, which
-- CinematicVisibilityLease owns during cinematics; they fade through their own opacity instead.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemyHealthBarRules = require(ReplicatedStorage.Shared.Modules.EnemyHealthBarRules)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local HUDController = require(script.Parent.HUDController)
local WorldHealthBar = require(script.Parent.Parent.UI.WorldHealthBar)

local CONFIG = GameConfig.ENEMIES.HEALTH_BAR
local ENEMY_DEFINITIONS: { [string]: any } = GameConfig.ENEMIES :: any

type Record = {
	model: Model,
	humanoid: Humanoid?,
	root: BasePart?,
	bar: WorldHealthBar.Bar,
	alive: boolean,
	connections: { RBXScriptConnection },
	humanoidConnections: { RBXScriptConnection },
}

local localPlayer = Players.LocalPlayer
local playerGui: PlayerGui? = nil
local records: { [Model]: Record } = {}
local phoneScale = 1
local viewportConnection: RBXScriptConnection? = nil

local EnemyHealthBarController = {}

local function disconnectAll(connections: { RBXScriptConnection }): ()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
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

-- A Burrower underground (or surfacing, or digging away) has no bar: it would give it away.
local BURROWER_STATES = GameConfig.BURROWER.STATES
local BURIED_STATES = { BURROWER_STATES.BURROWING, BURROWER_STATES.SURFACING, BURROWER_STATES.RETREATING }

local function refreshVisibility(record: Record, cameraPosition: Vector3, hudVisible: boolean): ()
	local root = record.root
	local distance = if root then (root.Position - cameraPosition).Magnitude else math.huge
	local buried = table.find(BURIED_STATES, record.model:GetAttribute("EnemyState")) ~= nil
	local show = EnemyHealthBarRules.ShouldShow(
		hudVisible,
		record.alive and not buried,
		root ~= nil,
		distance,
		record.bar.shown,
		CONFIG.MAX_DISTANCE_STUDS,
		CONFIG.DISTANCE_HYSTERESIS_STUDS
	)
	if show ~= record.bar.shown then
		WorldHealthBar.SetShown(record.bar, show)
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
		WorldHealthBar.CancelMotion(record.bar)
		if record.bar.shown then
			WorldHealthBar.SetShown(record.bar, false, true)
		end
		return
	end
	WorldHealthBar.SetRatio(record.bar, ratio, snap)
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
	record.bar.gui.StudsOffsetWorldSpace = Vector3.new(0, offset or CONFIG.FALLBACK_HEIGHT_STUDS, 0)
end

-- Streaming can deliver the root part late, or replace it with a new instance.
local function setRoot(record: Record, root: BasePart?): ()
	record.root = root
	record.bar.gui.Adornee = root
	if root then
		measureHeight(record)
		refreshOne(record)
	elseif record.bar.shown then
		WorldHealthBar.SetShown(record.bar, false, true)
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

local function refreshScale(): ()
	local camera = Workspace.CurrentCamera
	local nextScale = if camera then ResponsiveUIRules.GetPhoneHudScale(camera.ViewportSize) else 1
	if nextScale == phoneScale then
		return
	end
	phoneScale = nextScale
	for _, record in records do
		WorldHealthBar.SetScale(record.bar, phoneScale)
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

local function unbind(model: Model): ()
	local record = records[model]
	if record == nil then
		return
	end
	records[model] = nil
	disconnectAll(record.connections)
	disconnectAll(record.humanoidConnections)
	WorldHealthBar.Destroy(record.bar)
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

	local record: Record = {
		model = model,
		humanoid = nil,
		root = nil,
		bar = WorldHealthBar.new(
			CONFIG.GUI_NAME,
			getDisplayName(model),
			phoneScale,
			CONFIG.MAX_DISTANCE_BACKSTOP_STUDS
		),
		alive = false,
		connections = {},
		humanoidConnections = {},
	}
	records[model] = record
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

	record.bar.gui.Parent = parent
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
