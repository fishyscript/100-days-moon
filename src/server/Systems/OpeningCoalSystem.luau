--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local Rules = require(ReplicatedStorage.Shared.Modules.OpeningCoalRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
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
-- WorldItemSystem marks a piece taken into a bracelet with this State before destroying it.
local STORED_STATE = "Stored"
local rulesState = Rules.NewState()
local drops: { [string]: Drop } = {}
local OpeningCoalSystem = { Priority = 66 }

-- The ground only: Terrain or the flat ground plates (GroundQuery), synced before each ray.
local terrainOnlyParams = GroundQuery.GroundRaycastParams()

local function bindDrop(identity: string, drop: Drop, item: BasePart, generation: number)
	drop.item = item
	item:SetAttribute("SourceOreNodeId", drop.nodeId)
	item:SetAttribute("OpeningCoalDropId", identity)
	item:SetAttribute("OpeningRequiredCoal", true)
	drop.connection = item.Destroying:Connect(function()
		-- A piece stored in a bracelet is held, not lost, so recovery leaves it alone
		-- (docs/specs/bracelet-crew-coal.md); SackSystem brings it back through RestoreHeldDrop.
		local changed = if item:GetAttribute("State") == STORED_STATE
			then Rules.Hold(rulesState, identity, generation)
			else Rules.Retire(rulesState, identity, generation, item:GetAttribute("OpeningCoalProcessed") == true)
		if changed then
			drop.item = nil
			if drop.connection then
				drop.connection:Disconnect()
				drop.connection = nil
			end
		end
	end)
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
	local generation = if item then Rules.Bind(rulesState, identity) else nil
	if item and generation then
		bindDrop(identity, drop, item, generation)
		WorldItemSystem.SetLastInteractor(item, player)
	end
	return item
end

-- WorldItemSystem destroys a piece it stores; with deferred signals the Destroying handler may not
-- have run yet when the same frame brings it back out. Hold it now so the ledger is never behind.
local function settleStored(identity: string, drop: Drop)
	local item = drop.item
	local entry = rulesState[identity]
	if
		item ~= nil
		and entry ~= nil
		and item:GetAttribute("State") == STORED_STATE
		and Rules.Hold(rulesState, identity, entry.generation)
	then
		drop.item = nil
		if drop.connection then
			drop.connection:Disconnect()
			drop.connection = nil
		end
	end
end

function OpeningCoalSystem.IsHeldDrop(identity: string): boolean
	local drop = drops[identity]
	if drop == nil then
		return false
	end
	settleStored(identity, drop)
	return Rules.IsHeld(rulesState, identity)
end

-- Brings a piece held in a bracelet back as the same crew coal. `spawn` creates the physical
-- piece and must not yield; nil (spawn failed, or the identity isn't held) leaves it held.
function OpeningCoalSystem.RestoreHeldDrop(identity: string, spawn: () -> BasePart?): BasePart?
	local drop: Drop? = drops[identity]
	if drop == nil or not OpeningCoalSystem.IsHeldDrop(identity) then
		return nil
	end
	local item = spawn()
	if item == nil then
		return nil
	end
	local generation = assert(
		Rules.Release(rulesState, identity),
		"[OpeningCoalSystem] Held coal changed during a non-yielding restore"
	)
	bindDrop(identity, drop, item, generation)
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
	-- Past the playable area (thrown over the exploration boundary) nobody can reach it, so it
	-- respawns like a buried piece (QA hotfix 3: required opening items must stay reachable).
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local marker = if gameMap ~= nil then gameMap:FindFirstChild("GeneratorMarker") else nil
	if marker ~= nil and marker:IsA("BasePart") then
		local markerLevel = marker:GetAttribute("Level")
		local level = math.clamp(
			if type(markerLevel) == "number" and markerLevel == markerLevel then math.floor(markerLevel) else 0,
			GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL,
			#GameConfig.GENERATOR.LEVELS
		)
		local offset = Vector2.new(p.X - marker.Position.X, p.Z - marker.Position.Z)
		if offset.Magnitude > WorldGeometry.GetRevealRadius(level) then
			return true
		end
	end
	-- Only the ground can bury a piece. A machine hood, chute or rock part overhead used to
	-- count as ground, so coal waiting under the grinder respawned at its old drop point.
	local ground = Workspace:Raycast(
		p + Vector3.yAxis * CONFIG.GROUND_RAY_HEIGHT_STUDS,
		-Vector3.yAxis * CONFIG.GROUND_RAY_DEPTH_STUDS,
		GroundQuery.SyncGroundRaycastParams(terrainOnlyParams)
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
		-- A piece just stored in a bracelet isn't lost.
		settleStored(identity, drop)
		if entry.status == "Processed" or entry.status == "Held" then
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
				local generation = if restored then Rules.Bind(rulesState, identity) else nil
				if restored and generation then
					bindDrop(identity, drop, restored, generation)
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
