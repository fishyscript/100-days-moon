--!strict

-- Name and layer-health bar over the ore under a pickaxe's crosshair, and over any ore hit
-- in the last few seconds (release list item 10). Display only: OreSpawner replicates
-- Health, MaxHealth, OreType, NodeId and Stage on each node model. A broken layer swaps in
-- a new model with the same NodeId, so recent hits are keyed by NodeId and carry over.
-- Bars are built lazily for the few active nodes and reuse the alien bar (WorldHealthBar).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemyHealthBarRules = require(ReplicatedStorage.Shared.Modules.EnemyHealthBarRules)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ResponsiveUIRules = require(ReplicatedStorage.Shared.Modules.ResponsiveUIRules)
local HUDController = require(script.Parent.HUDController)
local MiningPresentationController = require(script.Parent.MiningPresentationController)
local WorldHealthBar = require(script.Parent.Parent.UI.WorldHealthBar)

local CONFIG = GameConfig.MINING.ORE_HEALTH_BAR

type Record = {
	model: Model,
	key: any,
	health: number?,
	stage: unknown,
	bar: WorldHealthBar.Bar?,
	-- The bar height came from drawn parts. False after a stage change, or while only the
	-- collider has streamed in, so the next refresh measures again.
	measured: boolean,
	hiddenAt: number,
	-- The previous layer's bar was up, so this one skips the fade in.
	instantShow: boolean,
	connection: RBXScriptConnection?,
}

-- A node model that left; a model with the same NodeId soon after is its next layer.
type Departure = { at: number, shown: boolean }

local localPlayer = Players.LocalPlayer
local playerGui: PlayerGui? = nil
local records: { [Model]: Record } = {}
-- Only nodes with a bar, or aimed at, or hit recently; the poll walks these, not every ore.
local active: { [Record]: boolean } = {}
local recentHits: { [any]: number } = {}
local byKey: { [any]: Record } = {}
local departures: { [any]: Departure } = {}
local target: Model? = nil
local phoneScale = 1
local viewportConnection: RBXScriptConnection? = nil

local OreHealthBarController = {}

local function getKey(model: Model): any
	local nodeId = model:GetAttribute(CONFIG.NODE_ID_ATTRIBUTE)
	return if type(nodeId) == "string" or type(nodeId) == "number" then nodeId else model
end

local function getHealth(model: Model): number?
	local health = model:GetAttribute(CONFIG.HEALTH_ATTRIBUTE)
	return if type(health) == "number" then health else nil
end

local function getRatio(model: Model): number?
	return EnemyHealthBarRules.GetHealthRatio(
		model:GetAttribute(CONFIG.HEALTH_ATTRIBUTE),
		model:GetAttribute(CONFIG.MAX_HEALTH_ATTRIBUTE)
	)
end

local function isStanding(model: Model, ratio: number?): boolean
	local stage = model:GetAttribute(CONFIG.STAGE_ATTRIBUTE)
	return ratio ~= nil and ratio > 0 and not (type(stage) == "string" and table.find(CONFIG.DEPLETED_STAGES, stage))
end

local function getLabel(model: Model): string
	local oreType = model:GetAttribute(CONFIG.ORE_TYPE_ATTRIBUTE)
	return if type(oreType) == "string" then string.upper(oreType) else ""
end

-- World height of a (possibly tilted) part's highest corner.
local function getPartTop(part: BasePart): number
	local cframe = part.CFrame
	local size = part.Size
	return part.Position.Y
		+ (
				math.abs(cframe.RightVector.Y) * size.X
				+ math.abs(cframe.UpVector.Y) * size.Y
				+ math.abs(cframe.LookVector.Y) * size.Z
			)
			/ 2
end

-- Bar base height above the adornee, and whether a drawn part set it. The highest drawn
-- part counts; the gameplay collider is invisible and larger than the rock (a Studio coal
-- node's sits 2.3 studs higher), so it stands in only while nothing else is drawn. Runs on
-- a bar build, a re-show or a stage change, and on the poll only until drawn parts arrive.
local function measureOffset(model: Model, adornee: BasePart): (number, boolean)
	local top: number? = nil
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 then
			local partTop = getPartTop(descendant)
			if top == nil or partTop > top then
				top = partTop
			end
		end
	end
	local offset =
		EnemyHealthBarRules.GetHeightOffset(adornee.Position.Y, top or getPartTop(adornee), CONFIG.HEIGHT_MARGIN_STUDS)
	return offset or CONFIG.HEIGHT_MARGIN_STUDS, top ~= nil
end

local function placeBar(record: Record, bar: WorldHealthBar.Bar, primary: BasePart): ()
	local offset, measured = measureOffset(record.model, primary)
	bar.gui.Adornee = primary
	bar.gui.StudsOffsetWorldSpace = Vector3.new(0, offset, 0)
	record.measured = measured
end

local function hide(record: Record, instant: boolean, clock: number): ()
	local bar = record.bar
	if bar and bar.shown then
		WorldHealthBar.SetShown(bar, false, instant)
		record.hiddenAt = clock
	end
end

local function releaseBar(record: Record): ()
	local bar = record.bar
	if bar then
		record.bar = nil
		WorldHealthBar.Destroy(bar)
	end
end

local function isWanted(record: Record, clock: number): boolean
	if record.model == target then
		return true
	end
	local hitAt = recentHits[record.key]
	return hitAt ~= nil and clock - hitAt <= CONFIG.RECENT_HIT_SECONDS
end

local function refreshVisibility(record: Record, cameraPosition: Vector3, hudVisible: boolean, clock: number): ()
	local model = record.model
	local primary = model.PrimaryPart
	local ratio = getRatio(model)
	local wanted = isWanted(record, clock)
	local bar = record.bar
	local distance = if primary then (primary.Position - cameraPosition).Magnitude else math.huge
	local show = EnemyHealthBarRules.ShouldShow(
		hudVisible,
		wanted and isStanding(model, ratio),
		primary ~= nil,
		distance,
		bar ~= nil and bar.shown,
		CONFIG.MAX_DISTANCE_STUDS,
		CONFIG.DISTANCE_HYSTERESIS_STUDS
	)
	local parent = playerGui
	if show and primary and ratio and parent then
		if bar == nil then
			local built =
				WorldHealthBar.new(CONFIG.GUI_NAME, getLabel(model), phoneScale, CONFIG.MAX_DISTANCE_BACKSTOP_STUDS)
			placeBar(record, built, primary)
			WorldHealthBar.SetRatio(built, ratio, true)
			built.gui.Parent = parent
			record.bar = built
		elseif bar and (not bar.shown or not record.measured or bar.gui.Adornee ~= primary) then
			placeBar(record, bar, primary)
		end
		bar = record.bar
		if bar and not bar.shown then
			WorldHealthBar.SetShown(bar, true, record.instantShow)
		end
		record.instantShow = false
		return
	end
	if bar and bar.shown then
		hide(record, false, clock)
	elseif bar and clock - record.hiddenAt >= CONFIG.RELEASE_SECONDS then
		releaseBar(record)
	end
	if record.bar == nil and not wanted then
		active[record] = nil
	end
end

local function refreshOne(record: Record): ()
	local camera = Workspace.CurrentCamera
	if camera then
		active[record] = true
		refreshVisibility(record, camera.CFrame.Position, HUDController.IsVisible(), os.clock())
	end
end

local function refreshActive(): ()
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local clock = os.clock()
	for key, hitAt in recentHits do
		if clock - hitAt > CONFIG.RECENT_HIT_SECONDS then
			recentHits[key] = nil
		end
	end
	for key, departure in departures do
		if clock - departure.at > CONFIG.HANDOFF_SECONDS then
			departures[key] = nil
		end
	end
	local cameraPosition = camera.CFrame.Position
	local hudVisible = HUDController.IsVisible()
	for record in active do
		refreshVisibility(record, cameraPosition, hudVisible, clock)
	end
end

-- Health, MaxHealth or Stage changed. Ores only lower Health; an outcrop breaks in place,
-- swapping its rock and resetting Health and MaxHealth for the next Stage, and that break
-- counts as a hit even though Health goes up.
local function onNodeChanged(record: Record): ()
	local model = record.model
	local previous = record.health
	local health = getHealth(model)
	local stage = model:GetAttribute(CONFIG.STAGE_ATTRIBUTE)
	record.health = health
	local clock = os.clock()
	if stage ~= record.stage then
		record.stage = stage
		record.measured = false
		recentHits[record.key] = clock
	elseif health and previous and health < previous then
		recentHits[record.key] = clock
	end
	local bar = record.bar
	if bar then
		local ratio = getRatio(model)
		if not isStanding(model, ratio) or ratio == nil then
			-- The last hit on a node sets Health 0 just before the tag removal; hide at once.
			WorldHealthBar.CancelMotion(bar)
			hide(record, true, clock)
			return
		end
		WorldHealthBar.SetRatio(bar, ratio, false)
	end
	refreshOne(record)
end

local function onTargetChanged(): ()
	local nextTarget = MiningPresentationController.GetTarget()
	local model: Model? = if nextTarget and nextTarget:IsA("Model") then nextTarget else nil
	if model == target then
		return
	end
	local previous = if target then records[target] else nil
	target = model
	if previous then
		refreshOne(previous)
	end
	local current = if model then records[model] else nil
	if current then
		refreshOne(current)
	end
end

local function refreshScale(): ()
	local camera = Workspace.CurrentCamera
	local nextScale = if camera then ResponsiveUIRules.GetPhoneHudScale(camera.ViewportSize) else 1
	if nextScale == phoneScale then
		return
	end
	phoneScale = nextScale
	for record in active do
		local bar = record.bar
		if bar then
			WorldHealthBar.SetScale(bar, phoneScale)
		end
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
	active[record] = nil
	local connection = record.connection
	if connection then
		connection:Disconnect()
		record.connection = nil
	end
	-- The next layer may already be bound under this key; only the newest record owns it.
	if byKey[record.key] == record then
		byKey[record.key] = nil
		local bar = record.bar
		departures[record.key] = { at = os.clock(), shown = bar ~= nil and bar.shown }
	end
	releaseBar(record)
end

local function bind(instance: Instance): ()
	if not instance:IsA("Model") or records[instance] ~= nil then
		return
	end
	local model = instance :: Model
	local key = getKey(model)
	local record: Record = {
		model = model,
		key = key,
		health = getHealth(model),
		stage = model:GetAttribute(CONFIG.STAGE_ATTRIBUTE),
		bar = nil,
		measured = false,
		hiddenAt = 0,
		instantShow = false,
		connection = nil,
	}
	records[model] = record
	-- One connection per node covers all three attributes.
	record.connection = model.AttributeChanged:Connect(function(attribute: string): ()
		if
			attribute == CONFIG.HEALTH_ATTRIBUTE
			or attribute == CONFIG.MAX_HEALTH_ATTRIBUTE
			or attribute == CONFIG.STAGE_ATTRIBUTE
		then
			onNodeChanged(record)
		end
	end)

	-- A broken layer's replacement arrives under the same NodeId, before or just after the
	-- old model leaves. The breaking hit never lowers the old model's Health, so it counts
	-- as a hit here, and a bar that was up moves to the new layer without a fade.
	local clock = os.clock()
	local previous = byKey[key]
	local departure = departures[key]
	departures[key] = nil
	if previous then
		local previousBar = previous.bar
		recentHits[key] = clock
		record.instantShow = previousBar ~= nil and previousBar.shown
		hide(previous, true, clock)
	elseif departure and clock - departure.at <= CONFIG.HANDOFF_SECONDS then
		recentHits[key] = clock
		record.instantShow = departure.shown
	end
	byKey[key] = record
	if model == target or recentHits[key] ~= nil then
		refreshOne(record)
	end
end

function OreHealthBarController.Init(): ()
	if CONFIG.ENABLED ~= true then
		return
	end
	playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	bindCamera()
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
	for _, instance in CollectionService:GetTagged(CONFIG.NODE_TAG) do
		bind(instance)
	end
	CollectionService:GetInstanceAddedSignal(CONFIG.NODE_TAG):Connect(bind)
	CollectionService:GetInstanceRemovedSignal(CONFIG.NODE_TAG):Connect(function(instance: Instance): ()
		if instance:IsA("Model") then
			unbind(instance)
		end
	end)
	MiningPresentationController.OnTargetChanged(onTargetChanged)
	onTargetChanged()
	HUDController.Changed:Connect(refreshActive)
end

function OreHealthBarController.Start(): ()
	if CONFIG.ENABLED ~= true then
		return
	end
	-- Low-rate distance and recent-hit check over the few active nodes, not a RunService
	-- callback. Health changes are event driven.
	while true do
		task.wait(CONFIG.VISIBILITY_POLL_SECONDS)
		refreshActive()
	end
end

return OreHealthBarController
