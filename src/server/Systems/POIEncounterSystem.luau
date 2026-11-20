--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local SiteVisitRules = require(ReplicatedStorage.Shared.Modules.SiteVisitRules)
local DayCycle = require(script.Parent.DayCycle)
local EnemySystem = require(script.Parent.EnemySystem)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type EncounterState = "Dormant" | "Ready" | "Pending" | "Active" | "Cleared" | "Failed"

type SpawnSocketState = {
	socket: BasePart,
	enemyType: string,
	spawned: boolean,
	failed: boolean,
	model: Model?,
}

type EncounterRecord = {
	instanceId: string,
	-- The site type (POIId) and footprint radius, for SiteVisited.
	poiId: string,
	footprintRadius: number,
	model: Model,
	placementRoot: BasePart,
	requiredGeneratorLevel: number,
	activationRadiusStuds: number,
	sourceId: string,
	sockets: { SpawnSocketState },
	triggered: boolean,
	nextAttemptAt: number,
	state: EncounterState,
}

local POIEncounterSystem = {
	Priority = 90,
}

local MAP = GameConfig.MAP_GENERATION
local CONTENT = MAP.CONTENT
local POIS: any = GameConfig.POIS
local MAX_GENERATOR_LEVEL = #GameConfig.GENERATOR.LEVELS
local ENCOUNTER_STATE_ATTRIBUTE = "EncounterState"

local records: { EncounterRecord } = {}
local recordsByInstanceId: { [string]: EncounterRecord } = {}
local initialized = false
-- SiteVisited: the sites the crew has come near this run (SiteVisitRules).
local visitState = SiteVisitRules.NewState()
type LogCustom = (player: Player, eventName: string, value: number, fields: { string }?) -> ()
local logCustom: LogCustom? = nil

local function isFinite(value: number): boolean
	return value == value and math.abs(value) < math.huge
end

local function expectFolder(parent: Instance, name: string): Folder
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("Folder") then
		error(`[POIEncounterSystem] Expected Folder {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function expectPart(parent: Instance, name: string): BasePart
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA("BasePart") then
		error(`[POIEncounterSystem] Expected BasePart {parent:GetFullName()}.{name}`, 3)
	end
	return child
end

local function setEncounterState(record: EncounterRecord, state: EncounterState)
	if record.state == state then
		return
	end
	record.state = state
	record.model:SetAttribute(ENCOUNTER_STATE_ATTRIBUTE, state)
end

local function getPlayerRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function isEligible(record: EncounterRecord): boolean
	return RunState.IsActive()
		and DayCycle.GetCurrentDay() >= CONTENT.ENCOUNTER_MINIMUM_DAY
		and ShieldGenerator.GetLevel() >= record.requiredGeneratorLevel
		and MapGenerationSystem.IsLevelReady(record.requiredGeneratorLevel)
end

local function hasNearbyPlayer(record: EncounterRecord): boolean
	for _, player in Players:GetPlayers() do
		if not RunState.IsPlayerAliveInRun(player) then
			continue
		end
		local root = getPlayerRoot(player)
		if root and (root.Position - record.placementRoot.Position).Magnitude <= record.activationRadiusStuds then
			return true
		end
	end
	return false
end

local function getLivingPOIEnemyCount(): number
	local count = 0
	for _, record in records do
		for _, socketState in record.sockets do
			local model = socketState.model
			if model and EnemySystem.IsAlive(model) then
				count += 1
			end
		end
	end
	return count
end

local function refreshTriggeredState(record: EncounterRecord)
	local allResolved = true
	local hasFailure = false
	local livingCount = 0
	for _, socketState in record.sockets do
		if not socketState.spawned and not socketState.failed then
			allResolved = false
		end
		if socketState.failed then
			hasFailure = true
		end
		local model = socketState.model
		if model and EnemySystem.IsAlive(model) then
			livingCount += 1
		end
	end

	if not allResolved then
		setEncounterState(record, "Pending")
	elseif hasFailure then
		setEncounterState(record, "Failed")
	elseif livingCount > 0 then
		setEncounterState(record, "Active")
	else
		setEncounterState(record, "Cleared")
	end
end

local function spawnMissingEnemies(record: EncounterRecord)
	for _, socketState in record.sockets do
		if socketState.spawned or socketState.failed then
			continue
		end
		if not RunState.IsActive() then
			return
		end
		if getLivingPOIEnemyCount() >= CONTENT.MAX_LIVING_POI_ENEMIES or not EnemySystem.HasLivingCapacity(1) then
			record.nextAttemptAt = os.clock() + CONTENT.ENCOUNTER_RETRY_SECONDS
			setEncounterState(record, "Pending")
			return
		end

		local spawnedModel: Model? = nil
		local ok, failure = xpcall(function()
			spawnedModel = EnemySystem.Spawn(socketState.enemyType, socketState.socket.CFrame, {
				canTargetShield = false,
				sourceId = record.sourceId,
			})
		end, debug.traceback)
		if not ok or spawnedModel == nil then
			socketState.failed = true
			local failureMessage = if ok then "EnemySystem.Spawn returned nil" else tostring(failure)
			warn(
				`[POIEncounterSystem] Failed to spawn {socketState.enemyType} at {socketState.socket:GetFullName()}:\n{failureMessage}`
			)
		else
			socketState.spawned = true
			socketState.model = spawnedModel
		end
	end
	refreshTriggeredState(record)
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
		error(`[POIEncounterSystem] Invalid runtime attributes on {model:GetFullName()}`, 2)
	end
	local profile = POIS.CONTENT_PROFILES[profileId]
	if type(profile) ~= "table" then
		error(`[POIEncounterSystem] Unknown content profile {profileId} on {model:GetFullName()}`, 2)
	end
	local activationRadius = profile.encounterActivationRadiusStuds or CONTENT.DEFAULT_ENCOUNTER_ACTIVATION_RADIUS_STUDS
	if type(activationRadius) ~= "number" or not isFinite(activationRadius) or activationRadius <= 0 then
		error(`[POIEncounterSystem] Invalid encounter activation radius in profile {profileId}`, 2)
	end

	local socketsFolder = expectFolder(model, MAP.ASSETS.SOCKETS_FOLDER_NAME)
	local enemySockets = expectFolder(socketsFolder, "EnemySpawns")
	local socketStates: { SpawnSocketState } = {}
	local claimedSockets: { [string]: boolean } = {}
	for index, rawEntry in profile.enemies do
		if type(rawEntry) ~= "table" then
			error(`[POIEncounterSystem] Invalid enemy entry {index} in profile {profileId}`, 2)
		end
		local socketName = rawEntry.socketName
		local enemyType = rawEntry.enemyType
		if
			type(socketName) ~= "string"
			or socketName == ""
			or claimedSockets[socketName]
			or type(enemyType) ~= "string"
			or enemyType == ""
			or not EnemySystem.IsKnownType(enemyType)
		then
			error(`[POIEncounterSystem] Invalid enemy entry {index} in profile {profileId}`, 2)
		end
		claimedSockets[socketName] = true
		table.insert(socketStates, {
			socket = expectPart(enemySockets, socketName),
			enemyType = enemyType,
			spawned = false,
			failed = false,
			model = nil,
		})
	end

	local poiId = model:GetAttribute("POIId")
	local footprint = model:FindFirstChild(MAP.ASSETS.FOOTPRINT_NAME)
	local record: EncounterRecord = {
		instanceId = instanceId,
		poiId = if type(poiId) == "string" then poiId else "",
		footprintRadius = if footprint ~= nil and footprint:IsA("BasePart")
			then Vector2.new(footprint.Size.X, footprint.Size.Z).Magnitude * 0.5
			else 0,
		model = model,
		placementRoot = expectPart(model, MAP.ASSETS.PLACEMENT_ROOT_NAME),
		requiredGeneratorLevel = requiredGeneratorLevel,
		activationRadiusStuds = activationRadius,
		sourceId = `POI/{instanceId}`,
		sockets = socketStates,
		triggered = #socketStates == 0,
		nextAttemptAt = 0,
		state = "Dormant",
	}
	recordsByInstanceId[instanceId] = record
	table.insert(records, record)
	model:SetAttribute(ENCOUNTER_STATE_ATTRIBUTE, if #socketStates == 0 then "Cleared" else "Dormant")
	if #socketStates == 0 then
		record.state = "Cleared"
	end
end

local function bindRuntimePOIs()
	local gameMap = Workspace:FindFirstChild("GameMap")
	if gameMap == nil then
		error("[POIEncounterSystem] Missing Workspace.GameMap", 2)
	end
	local generated = expectFolder(gameMap, MAP.RUNTIME_FOLDER_NAME)
	local poisFolder = expectFolder(generated, MAP.POI_RUNTIME_FOLDER_NAME)
	for _, child in poisFolder:GetChildren() do
		if not child:IsA("Model") then
			error(`[POIEncounterSystem] Runtime POI folder may contain only Models; found {child.ClassName}`, 2)
		end
		bindPOI(child)
	end
	table.sort(records, function(a, b)
		return a.instanceId < b.instanceId
	end)
end

local function validateConfig()
	if
		type(CONTENT.ENCOUNTER_MINIMUM_DAY) ~= "number"
		or CONTENT.ENCOUNTER_MINIMUM_DAY < 1
		or CONTENT.ENCOUNTER_MINIMUM_DAY % 1 ~= 0
		or type(CONTENT.ENCOUNTER_SCAN_INTERVAL_SECONDS) ~= "number"
		or not isFinite(CONTENT.ENCOUNTER_SCAN_INTERVAL_SECONDS)
		or CONTENT.ENCOUNTER_SCAN_INTERVAL_SECONDS <= 0
		or type(CONTENT.ENCOUNTER_RETRY_SECONDS) ~= "number"
		or not isFinite(CONTENT.ENCOUNTER_RETRY_SECONDS)
		or CONTENT.ENCOUNTER_RETRY_SECONDS <= 0
		or type(CONTENT.MAX_LIVING_POI_ENEMIES) ~= "number"
		or CONTENT.MAX_LIVING_POI_ENEMIES < 1
		or CONTENT.MAX_LIVING_POI_ENEMIES % 1 ~= 0
	then
		error("[POIEncounterSystem] POI encounter configuration is invalid", 2)
	end
	-- The Signal Beacon, the Burrower and the Alien Nest have their own budgets on top
	-- (SignalBeaconConfig.ATTACKERS, BurrowerConfig.BUDGET, NestConfig.BUDGET), so none can leave a
	-- raid or a POI guard short.
	if
		GameConfig.RAIDS.GLOBAL_LIVING_ENEMY_CAP
			+ CONTENT.MAX_LIVING_POI_ENEMIES
			+ GameConfig.BEACON.ATTACKERS.ENEMY_BUDGET
			+ GameConfig.BURROWER.BUDGET
			+ GameConfig.NEST.BUDGET
		> GameConfig.ENEMIES.GLOBAL_LIVING_CAP
	then
		error(
			"[POIEncounterSystem] Raid, POI, beacon, Burrower and Nest enemy caps exceed the global living-enemy cap",
			2
		)
	end
end

-- SiteVisited, from the same scan as the encounters (no loop of its own): each site once per run,
-- against the first living crew member found within its visit radius.
local function logSiteVisits()
	local sites: { SiteVisitRules.Site } = {}
	for _, record in records do
		if record.poiId == "" or SiteVisitRules.HasVisited(visitState, record.instanceId) then
			continue
		end
		local position = record.placementRoot.Position
		table.insert(sites, {
			instanceId = record.instanceId,
			poiId = record.poiId,
			x = position.X,
			z = position.Z,
			footprintRadius = record.footprintRadius,
			reachable = ShieldGenerator.GetLevel() >= record.requiredGeneratorLevel
				and MapGenerationSystem.IsLevelReady(record.requiredGeneratorLevel),
		})
	end
	if #sites == 0 then
		return
	end
	local visitors: { SiteVisitRules.Visitor<Player> } = {}
	for _, player in Players:GetPlayers() do
		local root = getPlayerRoot(player)
		if root ~= nil and RunState.IsPlayerAliveInRun(player) then
			table.insert(visitors, { player = player, x = root.Position.X, z = root.Position.Z })
		end
	end
	local log = logCustom
	local day = DayCycle.GetCurrentDay()
	for _, visit in SiteVisitRules.Scan(visitState, sites, visitors) do
		if log ~= nil and visit.player.Parent == Players then
			log(
				visit.player,
				AnalyticsConfig.EVENTS.SiteVisited,
				1,
				SiteVisitRules.GetAnalyticsFields(visit.site.poiId, day)
			)
		end
	end
end

function POIEncounterSystem.GetState(instanceId: string): EncounterState?
	local record = recordsByInstanceId[instanceId]
	return if record then record.state else nil
end

function POIEncounterSystem.GetLivingCount(): number
	return getLivingPOIEnemyCount()
end

-- True once a living crew member has come within the site's visit radius this run (the same scan
-- as SiteVisited). The Signal Beacon marks only unvisited sites and clears a beam once visited.
function POIEncounterSystem.HasVisited(instanceId: string): boolean
	return SiteVisitRules.HasVisited(visitState, instanceId)
end

-- The site Model of type `poiId` with the lowest instance id, or nil (the Studio GoToSite command).
function POIEncounterSystem.FindFirstSite(poiId: string): Model?
	for _, record in records do
		if record.poiId == poiId then
			return record.model
		end
	end
	return nil
end

function POIEncounterSystem.Init()
	if initialized then
		return
	end
	initialized = true
	validateConfig()
	bindRuntimePOIs()
	local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
	logCustom = GameAnalytics.LogCustom
	-- Visits are per run, like blueprints and tapes.
	RunState.OnStateChanged(function(nextState: string): ()
		if nextState ~= "Active" then
			SiteVisitRules.Reset(visitState)
		end
	end)
end

function POIEncounterSystem.Start()
	while true do
		task.wait(CONTENT.ENCOUNTER_SCAN_INTERVAL_SECONDS)
		if not RunState.IsActive() then
			continue
		end
		logSiteVisits()
		for _, record in records do
			if record.triggered then
				if record.state == "Pending" and os.clock() >= record.nextAttemptAt then
					spawnMissingEnemies(record)
				elseif record.state == "Active" then
					refreshTriggeredState(record)
				end
				continue
			end
			if not isEligible(record) then
				setEncounterState(record, "Dormant")
			elseif not hasNearbyPlayer(record) then
				setEncounterState(record, "Ready")
			else
				record.triggered = true
				setEncounterState(record, "Pending")
				spawnMissingEnemies(record)
			end
		end
	end
end

return POIEncounterSystem
