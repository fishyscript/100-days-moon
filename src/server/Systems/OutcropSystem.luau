--!strict
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.OutcropRules)
local Placement = require(ReplicatedStorage.Shared.Modules.OutcropPlacement)
local Transaction = require(script.Parent.Parent.Modules.OutcropRewardTransaction)
local Types = require(script.Parent.Parent.Modules.MapGenerationTypes)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)
local OreSpawner = require(script.Parent.OreSpawner)

type Record = {
	model: Model,
	collider: BasePart,
	visual: Model,
	anchor: CFrame,
	entry: Types.OutcropManifestEntry,
	stage: string,
	health: number,
	rewards: { string },
	busy: boolean,
}

local Config = GameConfig.OUTCROPS
local System = { Priority = 62 }
local records: { [Model]: Record } = {}
local templates: { [string]: { [string]: Model } } = {}
local published: { [number]: boolean } = {}
local runtime: Folder? = nil

local function accessible(record: Record): boolean
	return math.max(ShieldGenerator.GetLevel(), GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL) >= record.entry.revealLevel
		and MapGenerationSystem.IsLevelReady(record.entry.revealLevel)
end

local function refresh(record: Record)
	local ready = accessible(record)
	record.model:SetAttribute("WorldBandReady", ready)
	record.model:SetAttribute("Stage", record.stage)
	record.model:SetAttribute("Health", record.health)
	record.model:SetAttribute("MaxHealth", (Config.HEALTH_BY_STAGE :: { [string]: number })[record.stage])
	record.collider.CanQuery = ready and record.stage ~= "Spent"
	for _, part in record.visual:GetDescendants() do
		if part:IsA("BasePart") then
			part.Transparency = if ready and part:IsA("MeshPart") then 0 else 1
		end
	end
	if record.stage == "Spent" then
		CollectionService:RemoveTag(record.model, "OreNode")
		CollectionService:RemoveTag(record.model, "MineableOre")
	end
end

local function makeVisual(biome: string, stage: string, anchor: CFrame): Model
	local clone = templates[biome][stage]:Clone()
	clone.Name = "Visuals"
	clone:PivotTo(anchor)
	for _, part in clone:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
		end
	end
	return clone
end

local function publish(entry: Types.OutcropManifestEntry)
	local basis = Placement.GetBasis(entry.normal, entry.yawRadians)
	local anchor = CFrame.fromMatrix(Vector3.new(entry.x, entry.y, entry.z), basis.right, entry.normal, basis.back)
	local model = Instance.new("Model")
	model.Name = entry.id
	local collider = Instance.new("Part")
	collider.Name = "MiningTarget"
	collider.Size = Config.COLLIDER_SIZE
	collider.CFrame = anchor * CFrame.new(Config.COLLIDER_CENTER)
	collider.Anchored = true
	collider.CanCollide = false
	collider.CanTouch = false
	collider.CanQuery = false
	collider.Transparency = 1
	collider.CastShadow = false
	collider.Parent = model
	model.PrimaryPart = collider
	local visual = makeVisual(entry.biome, "Intact", anchor)
	visual.Parent = model
	local rewards: { string } = {}
	for _, reward in Rules.RollRewards(entry.localSeed, entry.revealLevel) do
		for _ = 1, reward.count do
			table.insert(rewards, reward.itemType)
		end
	end
	local record: Record = {
		model = model,
		collider = collider,
		visual = visual,
		anchor = anchor,
		entry = entry,
		stage = "Intact",
		health = Config.HEALTH_BY_STAGE.Intact,
		rewards = rewards,
		busy = false,
	}
	records[model] = record
	model:SetAttribute("NodeId", entry.id)
	model:SetAttribute("OreType", Config.DISPLAY_NAME)
	model:SetAttribute("ResourceCategory", "BuriedSupplies")
	model:SetAttribute("RequiredGeneratorLevel", entry.revealLevel)
	model:SetAttribute("TargetRadius", Config.TARGET_RADIUS_STUDS)
	CollectionService:AddTag(model, "OreNode")
	CollectionService:AddTag(model, "MineableOre")
	refresh(record)
	model.Destroying:Connect(function()
		records[model] = nil
	end)
	model.Parent = runtime
end

local function getRecord(target: Instance?): Record?
	if target == nil or not target:IsA("Model") then
		return nil
	end
	local record = records[target]
	if record == nil or record.busy or record.stage == "Spent" or not accessible(record) then
		return nil
	end
	return record
end

function System.IsNodeTarget(target: Instance): boolean
	return getRecord(target) ~= nil
end

function System.GetTargetRadius(target: Instance?): number?
	return if getRecord(target) then Config.TARGET_RADIUS_STUDS else nil
end

function System.GetTargetPosition(target: Instance?): Vector3?
	local record = getRecord(target)
	return if record then record.collider.Position else nil
end

function System.GetRequiredRewardCapacity(target: Instance?, damage: number): number?
	local record = getRecord(target)
	if record == nil then
		return nil
	end
	local nextState = Rules.ApplyDamage(record.stage, record.health, damage, #record.rewards, #record.rewards)
	return if not nextState.applied then nil elseif nextState.releaseRewards then #record.rewards else 0
end

function System.TryDamage(target: Instance?, damage: number, player: Player?): OreSpawner.DamageResult
	local record = getRecord(target)
	if record == nil then
		return { applied = false, destroyed = false }
	end
	local capacity = if WorldItemSystem.HasSpawnCapacity(#record.rewards) then #record.rewards else 0
	local nextState = Rules.ApplyDamage(record.stage, record.health, damage, #record.rewards, capacity)
	if not nextState.applied then
		return { applied = false, destroyed = false }
	end
	local previousStage = record.stage
	local broken = nextState.stage ~= previousStage
	local nextVisual = if broken then makeVisual(record.entry.biome, nextState.stage, record.anchor) else nil
	-- No yielding calls in this transaction. The guard also rejects any reentrant hit.
	record.busy = true
	if nextState.releaseRewards then
		local ok, reason = Transaction.TrySpawn(#record.rewards, function(index: number): BasePart?
			local angle = (index - 1) / #record.rewards * math.pi * 2
			local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * GameConfig.MINING.DROP_SCATTER_RADIUS
			return WorldItemSystem.SpawnItem(
				record.rewards[index],
				record.collider.Position + offset + Vector3.yAxis * GameConfig.MINING.DROP_HEIGHT,
				player
			)
		end, function(item: BasePart)
			WorldItemSystem.DestroyItem(item)
		end)
		if not ok then
			if nextVisual then
				nextVisual:Destroy()
			end
			record.busy = false
			warn(`[OutcropSystem] Retained {record.entry.id} after reward failure: {reason}`)
			return { applied = false, destroyed = false }
		end
	end
	record.stage, record.health = nextState.stage, nextState.health
	if nextVisual then
		record.visual:Destroy()
		record.visual = nextVisual
		nextVisual.Parent = record.model
	end
	refresh(record)
	record.busy = false
	local spent = record.stage == "Spent"
	return {
		applied = true,
		destroyed = spent,
		nodeId = record.entry.id,
		currentSize = if spent then nil elseif record.stage == "Intact" then "Large" else "Small",
		hitSize = if previousStage == "Intact" then "Large" else "Small",
		stageBroken = broken,
		healthRatio = if spent
			then 0
			else record.health / (Config.HEALTH_BY_STAGE :: { [string]: number })[record.stage],
		material = Config.DISPLAY_NAME,
		replacementTarget = if spent then nil else record.model,
	}
end

function System.Init()
	local assets = ServerStorage:FindFirstChild("Assets")
	local library = if assets then assets:FindFirstChild(Config.ASSET_FOLDER_NAME) else nil
	assert(library, "Missing buried supplies asset library")
	for _, biome in Config.ASSET_BY_LEVEL do
		local folder = library:FindFirstChild(biome)
		assert(folder, `Missing outcrop biome {biome}`)
		templates[biome] = {}
		for _, stage in { "Intact", "Exposed", "Spent" } do
			local model = folder:FindFirstChild(stage)
			assert(model and model:IsA("Model") and model.PrimaryPart, `Missing outcrop {biome}/{stage}`)
			templates[biome][stage] = model :: Model
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = Config.RUNTIME_FOLDER_NAME
	folder.Parent = Workspace:FindFirstChild("Runtime") or Workspace
	runtime = folder
	local manifest = MapGenerationSystem.GetManifest()
	assert(manifest, "Buried supplies require a generated manifest")
	local plannedTotal = 0
	for level, targetCount in Config.COUNT_BY_LEVEL do
		local actualCount = 0
		for _, entry in manifest.outcrops do
			if entry.revealLevel == level then
				actualCount += 1
			end
		end
		plannedTotal += targetCount
		folder:SetAttribute(`PlannedCount_L{level}`, targetCount)
		folder:SetAttribute(`PlacedCount_L{level}`, actualCount)
		if actualCount < targetCount then
			warn(
				`[OutcropSystem] Region {level}: fitted {actualCount}/{targetCount} supply caches; remaining sites have no safe placement`
			)
		end
	end
	folder:SetAttribute("PlannedCount", plannedTotal)
	folder:SetAttribute("PlacedCount", #manifest.outcrops)
	local function refreshAll()
		for _, record in records do
			refresh(record)
		end
	end
	MapGenerationSystem.OnLevelReady(refreshAll)
	ShieldGenerator.OnLevelChanged(refreshAll)
	MapGenerationSystem.RegisterLevelContentPublisher("BuriedSupplies", function(level)
		if published[level] then
			return
		end
		local manifest = MapGenerationSystem.GetManifest()
		assert(manifest, "Buried supplies require a generated manifest")
		for _, entry in manifest.outcrops do
			if entry.revealLevel == level then
				publish(entry)
			end
		end
		published[level] = true
	end)
end

return System
