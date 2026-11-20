--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)
local LootCacheSystem = require(script.Parent.LootCacheSystem)

type SpawnKind = "Consumable" | "LoadoutPickup" | "WorldItem" | "Cache"
-- Held: a loot profile with heldUntilReleased waits for POILootSystem.Release (the Alien Nest's
-- cache, released when its core dies).
type LootState = "Empty" | "Held" | "Dormant" | "Pending" | "Spawned" | "Failed"

type LootSocketState = {
	profileId: string,
	spawnKind: SpawnKind,
	itemType: string?,
	cacheId: string?,
	socket: BasePart,
	spawned: boolean,
	failed: boolean,
	item: BasePart?,
}

type LootRecord = {
	instanceId: string,
	model: Model,
	requiredGeneratorLevel: number,
	sockets: { LootSocketState },
	-- True while any of the site's loot profiles is held: nothing at the site spawns until Release.
	held: boolean,
	nextAttemptAt: number,
	state: LootState,
}

local POILootSystem = {
	Priority = 91,
}

local MAP = GameConfig.MAP_GENERATION
local CONTENT = MAP.CONTENT
local POIS: any = GameConfig.POIS
local MAX_GENERATOR_LEVEL = #GameConfig.GENERATOR.LEVELS
local LOOT_STATE_ATTRIBUTE = "LootState"

local records: { LootRecord } = {}
local recordsByInstanceId: { [string]: LootRecord } = {}
local initialized = false

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("Folder") then
		error(`[POILootSystem] Expected Folder {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function expectPart(parent: Instance, name: string): BasePart
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("BasePart") then
		error(`[POILootSystem] Expected BasePart {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function setLootState(record: LootRecord, state: LootState)
	if record.state == state then
		return
	end
	record.state = state
	record.model:SetAttribute(LOOT_STATE_ATTRIBUTE, state)
end

local function refreshState(record: LootRecord)
	local allResolved = true
	local hasFailure = false
	for _, socketState in record.sockets do
		if not socketState.spawned and not socketState.failed then
			allResolved = false
		end
		if socketState.failed then
			hasFailure = true
		end
	end
	if not allResolved then
		setLootState(record, "Pending")
	elseif hasFailure then
		setLootState(record, "Failed")
	else
		setLootState(record, "Spawned")
	end
end

local function spawnLoot(socketState: LootSocketState, record: LootRecord): BasePart?
	if socketState.spawnKind == "Cache" then
		-- POIId is the site type (POIRuntimePublisher); a cache's blueprint depends on it.
		local poiId = record.model:GetAttribute("POIId")
		return LootCacheSystem.Spawn(socketState.cacheId :: string, socketState.socket, {
			poiInstanceId = record.instanceId,
			socketName = socketState.socket.Name,
			poiId = if type(poiId) == "string" and poiId ~= "" then poiId else nil,
		})
	elseif socketState.spawnKind == "Consumable" then
		return WorldItemSystem.SpawnConsumable(socketState.itemType :: string, socketState.socket.Position)
	elseif socketState.spawnKind == "LoadoutPickup" then
		return WorldItemSystem.SpawnLoadoutPickup(socketState.itemType :: string, socketState.socket.Position)
	else
		return WorldItemSystem.SpawnItem(socketState.itemType :: string, socketState.socket.Position, nil)
	end
end

local function spawnMissingLoot(record: LootRecord)
	for _, socketState in record.sockets do
		if socketState.spawned or socketState.failed then
			continue
		end
		if not RunState.IsActive() then
			return
		end
		if socketState.spawnKind ~= "Cache" and not WorldItemSystem.HasSpawnCapacity(1) then
			record.nextAttemptAt = os.clock() + CONTENT.ENCOUNTER_RETRY_SECONDS
			setLootState(record, "Pending")
			return
		end

		local item: BasePart? = nil
		local ok, failure = xpcall(function()
			item = spawnLoot(socketState, record)
		end, debug.traceback)
		if not ok or item == nil then
			socketState.failed = true
			-- Missing cache templates already produce one warning in LootCacheSystem.
			if not ok or socketState.spawnKind ~= "Cache" then
				local failureMessage = if ok then "WorldItemSystem spawn returned nil" else tostring(failure)
				warn(
					`[POILootSystem] Failed to spawn {socketState.cacheId or socketState.itemType} at {socketState.socket:GetFullName()}:\n{failureMessage}`
				)
			end
		else
			socketState.spawned = true
			socketState.item = item
			item:SetAttribute("POIInstanceId", record.instanceId)
			item:SetAttribute("LootProfileId", socketState.profileId)
			item:SetAttribute("SocketName", socketState.socket.Name)
		end
	end
	refreshState(record)
end

local function bindPOI(model: Model)
	local instanceId = model:GetAttribute("POIInstanceId")
	local profileId = model:GetAttribute("ContentProfileId")
	local requiredGeneratorLevel = model:GetAttribute("RequiredGeneratorLevel")
	if
		type(instanceId) ~= "string"
		or instanceId == ""
		or recordsByInstanceId[instanceId] ~= nil
		or type(profileId) ~= "string"
		or profileId == ""
		or type(requiredGeneratorLevel) ~= "number"
		or requiredGeneratorLevel % 1 ~= 0
		or requiredGeneratorLevel < 1
		or requiredGeneratorLevel > MAX_GENERATOR_LEVEL
	then
		error(`[POILootSystem] Invalid runtime attributes on {model:GetFullName()}`, 2)
	end
	local contentProfile = POIS.CONTENT_PROFILES[profileId]
	if type(contentProfile) ~= "table" or type(contentProfile.lootProfileIds) ~= "table" then
		error(`[POILootSystem] Invalid content profile {profileId} on {model:GetFullName()}`, 2)
	end
	local socketsFolder = expectFolder(model, MAP.ASSETS.SOCKETS_FOLDER_NAME)
	local lootSockets = expectFolder(socketsFolder, "LootSpawns")
	local socketStates: { LootSocketState } = {}
	local claimedSockets: { [string]: boolean } = {}
	local held = false
	for _, rawLootProfileId in contentProfile.lootProfileIds do
		if type(rawLootProfileId) ~= "string" or rawLootProfileId == "" then
			error(`[POILootSystem] Invalid loot profile ID in content profile {profileId}`, 2)
		end
		local lootProfile = POIS.LOOT_PROFILES[rawLootProfileId]
		if type(lootProfile) ~= "table" then
			error(`[POILootSystem] Unknown loot profile {rawLootProfileId}`, 2)
		end
		local spawnKind = lootProfile.spawnKind
		local itemType = lootProfile.itemType
		local cacheId = lootProfile.cacheId
		local validItem = type(itemType) == "string" and itemType ~= ""
		local validCache = type(cacheId) == "string" and GameConfig.CACHES.DEFINITIONS[cacheId] ~= nil
		if
			(
				spawnKind ~= "Consumable"
				and spawnKind ~= "LoadoutPickup"
				and spawnKind ~= "WorldItem"
				and spawnKind ~= "Cache"
			)
			or (if spawnKind == "Cache" then not validCache else not validItem)
			or type(lootProfile.socketNames) ~= "table"
			or (lootProfile.heldUntilReleased ~= nil and type(lootProfile.heldUntilReleased) ~= "boolean")
		then
			error(`[POILootSystem] Invalid loot profile {rawLootProfileId}`, 2)
		end
		held = held or lootProfile.heldUntilReleased == true
		for _, rawSocketName in lootProfile.socketNames do
			if type(rawSocketName) ~= "string" or rawSocketName == "" or claimedSockets[rawSocketName] then
				error(`[POILootSystem] Invalid or duplicate loot socket in profile {rawLootProfileId}`, 2)
			end
			claimedSockets[rawSocketName] = true
			table.insert(socketStates, {
				profileId = rawLootProfileId,
				spawnKind = spawnKind,
				itemType = if spawnKind == "Cache" then nil else itemType,
				cacheId = if spawnKind == "Cache" then cacheId else nil,
				socket = expectPart(lootSockets, rawSocketName),
				spawned = false,
				failed = false,
				item = nil,
			})
		end
	end

	local state: LootState = if #socketStates == 0 then "Empty" elseif held then "Held" else "Dormant"
	local record: LootRecord = {
		instanceId = instanceId,
		model = model,
		requiredGeneratorLevel = requiredGeneratorLevel,
		sockets = socketStates,
		held = held,
		nextAttemptAt = 0,
		state = state,
	}
	recordsByInstanceId[instanceId] = record
	table.insert(records, record)
	model:SetAttribute(LOOT_STATE_ATTRIBUTE, state)
end

local function bindRuntimePOIs()
	local gameMap = Workspace:FindFirstChild("GameMap")
	if gameMap == nil then
		error("[POILootSystem] Missing Workspace.GameMap", 2)
	end
	local generated = expectFolder(gameMap, MAP.RUNTIME_FOLDER_NAME)
	local poisFolder = expectFolder(generated, MAP.POI_RUNTIME_FOLDER_NAME)
	for _, child in poisFolder:GetChildren() do
		if not child:IsA("Model") then
			error(`[POILootSystem] Runtime POI folder may contain only Models; found {child.ClassName}`, 2)
		end
		bindPOI(child)
	end
	table.sort(records, function(a, b)
		return a.instanceId < b.instanceId
	end)
end

function POILootSystem.GetState(instanceId: string): LootState?
	local record = recordsByInstanceId[instanceId]
	return if record then record.state else nil
end

-- Lets a held site's loot spawn: on the next scan, once its level is ready, as any site's does
-- (NestSystem, when the Alien Nest's core dies). False for an unknown site or one not held.
function POILootSystem.Release(instanceId: string): boolean
	local record = recordsByInstanceId[instanceId]
	if record == nil or not record.held then
		return false
	end
	record.held = false
	setLootState(record, "Dormant")
	return true
end

function POILootSystem.Init()
	if initialized then
		return
	end
	initialized = true
	bindRuntimePOIs()
end

function POILootSystem.Start()
	while true do
		task.wait(CONTENT.ENCOUNTER_SCAN_INTERVAL_SECONDS)
		if not RunState.IsActive() then
			continue
		end
		for _, record in records do
			if record.held or record.state == "Empty" or record.state == "Spawned" or record.state == "Failed" then
				continue
			end
			if
				ShieldGenerator.GetLevel() < record.requiredGeneratorLevel
				or not MapGenerationSystem.IsLevelReady(record.requiredGeneratorLevel)
			then
				setLootState(record, "Dormant")
			elseif record.state ~= "Pending" or os.clock() >= record.nextAttemptAt then
				setLootState(record, "Pending")
				spawnMissingLoot(record)
			end
		end
	end
end

return POILootSystem
