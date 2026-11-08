--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.OpeningCoalRules)
local BraceletOnboardingSystem = require(script.Parent.BraceletOnboardingSystem)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type Drop = {
	nodeId: string,
	itemType: string,
	origin: Vector3,
	item: BasePart?,
	connection: RBXScriptConnection?,
}

local CONFIG = GameConfig.WORLD_ITEMS.OPENING_COAL_RECOVERY
local rulesState = Rules.NewState()
local drops: { [string]: Drop } = {}
local OpeningCoalSystem = { Priority = 66 }

local terrainOnlyParams = RaycastParams.new()
terrainOnlyParams.FilterType = Enum.RaycastFilterType.Include
terrainOnlyParams.FilterDescendantsInstances = { Workspace.Terrain }

local function bindDrop(identity: string, drop: Drop, item: BasePart): boolean
	local generation = Rules.Bind(rulesState, identity)
	if generation == nil then
		return false
	end
	drop.item = item
	item:SetAttribute("SourceOreNodeId", drop.nodeId)
	item:SetAttribute("OpeningCoalDropId", identity)
	item:SetAttribute("OpeningRequiredCoal", true)
	drop.connection = item.Destroying:Connect(function()
		if Rules.Retire(rulesState, identity, generation, item:GetAttribute("OpeningCoalProcessed") == true) then
			drop.item = nil
			if drop.connection then
				drop.connection:Disconnect()
				drop.connection = nil
			end
		end
	end)
	return true
end

function OpeningCoalSystem.SpawnDrop(
	nodeId: string,
	stage: string,
	index: number,
	itemType: string,
	position: Vector3,
	player: Player
): BasePart?
	local identity = `{nodeId}/{stage}/{index}`
	if not Rules.Register(rulesState, identity) then
		return nil
	end
	local drop: Drop = { nodeId = nodeId, itemType = itemType, origin = position, item = nil, connection = nil }
	drops[identity] = drop
	local item = WorldItemSystem.SpawnRequiredOpeningItem(itemType, position)
	if item then
		bindDrop(identity, drop, item)
		WorldItemSystem.SetLastInteractor(item, player)
	end
	return item
end

local function groundRay(position: Vector3): RaycastResult?
	local excluded: { Instance } = { WorldItemSystem.GetWorldItemsContainer() }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	params.RespectCanCollide = true
	return Workspace:Raycast(
		position + Vector3.yAxis * CONFIG.GROUND_RAY_HEIGHT_STUDS,
		-Vector3.yAxis * CONFIG.GROUND_RAY_DEPTH_STUDS,
		params
	)
end

local function isLost(item: BasePart): boolean
	if item.Parent == nil or WorldItemSystem.GetItemRoot(item) == nil then
		return true
	end
	if item:GetAttribute("State") == "Dragged" or WorldItemSystem.IsWorldItemLocked(item) then
		return false
	end
	local p = item.Position
	if p.X ~= p.X or p.Y ~= p.Y or p.Z ~= p.Z or p.Magnitude == math.huge then
		return true
	end
	if p.Y < GameConfig.MAP_GENERATION.TERRAIN.BOTTOM_Y then
		return true
	end
	-- Only Terrain can bury a piece. A machine hood, chute or rock part overhead used to
	-- count as ground, so coal waiting under the grinder respawned at its old drop point.
	local ground = Workspace:Raycast(
		p + Vector3.yAxis * CONFIG.GROUND_RAY_HEIGHT_STUDS,
		-Vector3.yAxis * CONFIG.GROUND_RAY_DEPTH_STUDS,
		terrainOnlyParams
	)
	return ground ~= nil and p.Y + item.Size.Y / 2 < ground.Position.Y - CONFIG.BURIED_MARGIN_STUDS
end

function OpeningCoalSystem.RecoverRequiredDrops()
	if not RunState.IsActive() or not BraceletOnboardingSystem.HasUnfundedDemand() then
		return
	end
	for identity, drop in drops do
		local entry = rulesState[identity]
		local item = drop.item
		if entry.status == "Processed" then
			continue
		end
		if item and isLost(item) then
			-- Retire the old physical object before binding any replacement; late callbacks cannot duplicate it.
			Rules.Retire(rulesState, identity, entry.generation, item:GetAttribute("OpeningCoalProcessed") == true)
			if drop.connection then
				drop.connection:Disconnect()
				drop.connection = nil
			end
			drop.item = nil
			WorldItemSystem.DestroyItem(item)
		end
		if entry.status == "Missing" then
			local ground = groundRay(drop.origin)
			if ground and ground.Normal.Y >= CONFIG.MIN_GROUND_NORMAL_Y then
				local restored = WorldItemSystem.SpawnRequiredOpeningItem(
					drop.itemType,
					ground.Position + Vector3.yAxis * GameConfig.MINING.DROP_HEIGHT
				)
				if restored then
					bindDrop(identity, drop, restored)
				end
			end
		end
	end
end

function OpeningCoalSystem.Start()
	while true do
		task.wait(CONFIG.INTERVAL_SECONDS)
		OpeningCoalSystem.RecoverRequiredDrops()
	end
end

return OpeningCoalSystem
