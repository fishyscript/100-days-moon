--!strict

-- The Lava Tube's contents (docs/specs/exploration-phase-2.md, "The Lava Tube"; numbers in
-- LavaTubeConfig, pure rules in LavaTubeRules, the site and its sockets in
-- ExplorationPhase2Config.LAVA_TUBE).
--
-- One tube per run, in the level-3 ring, only with ExplorationPhase2Config.SITES_ENABLED; with no
-- tube in the world nothing here runs. When the site is bound (Init) its six ore rocks are
-- registered with OreSpawner as site deposits at their GameplaySockets, so they appear and open with
-- the level's other ore, and BurrowerSystem is told the pocket (one rock always holds a Burrower while
-- the Nest lives). Once the generator reaches the tube's level, a living run player whose root comes
-- within the air pocket's radius gets their oxygen refilled to full, once per player per run; the
-- Player's USED_ATTRIBUTE tells their client to dim the vent and play the refill cue. The tube's
-- Expedition cache is its content profile's loot (POILootSystem).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local LavaTubeRules = require(ReplicatedStorage.Shared.Modules.LavaTubeRules)
local RunEventLog = require(script.Parent.Parent.Modules.RunEventLog)
local BurrowerSystem = require(script.Parent.BurrowerSystem)
local DayCycle = require(script.Parent.DayCycle)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local OreSpawner = require(script.Parent.OreSpawner)
local Oxygen = require(script.Parent.Oxygen)
local POILootSystem = require(script.Parent.POILootSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type Rock = {
	nodeId: string,
	socketName: string,
	resourceType: string,
}

type Site = {
	model: Model,
	instanceId: string,
	requiredLevel: number,
	airPocket: BasePart,
	-- Filter for the air pocket's roof probe: the site's Collision folder.
	roofParams: RaycastParams,
	rocks: { Rock },
}

local CONFIG = GameConfig.LAVA_TUBE
local AIR = CONFIG.AIR_POCKET
local MAP = GameConfig.MAP_GENERATION
local TUBE = GameConfig.EXPLORATION_PHASE_2.LAVA_TUBE

local LavaTubeSystem = {
	Priority = 94,
}

local initialized = false
local site: Site? = nil
-- Per run: who has used the air pocket (by UserId, so leaving and rejoining doesn't refill again).
local usedByUserId: { [number]: boolean } = {}
local scanWarned = false

local function getSocket(gameplay: Instance, name: string): BasePart
	local socket = gameplay:FindFirstChild(name)
	if socket == nil or not socket:IsA("BasePart") then
		error(`[LavaTubeSystem] Missing socket {gameplay:GetFullName()}.{name}`, 3)
	end
	return socket
end

-- The world's tube, if the sites flag put one there (one per run; the lowest instance id otherwise).
local function findSiteModel(): (Model?, string)
	local gameMap = Workspace:FindFirstChild("GameMap")
	local generated = if gameMap then gameMap:FindFirstChild(MAP.RUNTIME_FOLDER_NAME) else nil
	local folder = if generated then generated:FindFirstChild(MAP.POI_RUNTIME_FOLDER_NAME) else nil
	if folder == nil then
		return nil, ""
	end
	local chosen: Model? = nil
	local chosenId = ""
	for _, child in folder:GetChildren() do
		local instanceId = child:GetAttribute("POIInstanceId")
		if
			child:IsA("Model")
			and child:GetAttribute("POIId") == TUBE.POI_ID
			and type(instanceId) == "string"
			and (chosen == nil or instanceId < chosenId)
		then
			chosen = child
			chosenId = instanceId
		end
	end
	return chosen, chosenId
end

-- Registers the ore pocket's rocks with OreSpawner and tells BurrowerSystem which they are.
local function registerOrePocket(instanceId: string, requiredLevel: number, gameplay: Instance): { Rock }
	local rocks: { Rock } = {}
	local deposits: { OreSpawner.SiteDeposit } = {}
	for _, entry in CONFIG.ORE_POCKET.DEPOSITS do
		local socket = getSocket(gameplay, entry.socket)
		local nodeId = LavaTubeRules.PocketNodeId(CONFIG.ORE_POCKET.NODE_ID_PREFIX, instanceId, entry.socket)
		table.insert(deposits, {
			id = nodeId,
			resourceType = entry.resourceType,
			depositClass = entry.depositClass,
			position = socket.Position,
			yawRadians = LavaTubeRules.SocketYaw(socket.CFrame.LookVector),
			requiredLevel = requiredLevel,
		})
		table.insert(rocks, { nodeId = nodeId, socketName = entry.socket, resourceType = entry.resourceType })
	end
	local nodeIds = OreSpawner.RegisterSiteDeposits(instanceId, deposits)
	BurrowerSystem.SetPocketRocks(nodeIds)
	return rocks
end

local function bindSite()
	local model, instanceId = findSiteModel()
	if model == nil then
		return
	end
	local requiredLevel = model:GetAttribute("RequiredGeneratorLevel")
	if type(requiredLevel) ~= "number" then
		error(`[LavaTubeSystem] Invalid runtime attributes on {model:GetFullName()}`, 2)
	end
	local sockets = model:FindFirstChild(MAP.ASSETS.SOCKETS_FOLDER_NAME)
	local gameplay = if sockets then sockets:FindFirstChild(CONFIG.SOCKETS.FOLDER) else nil
	if gameplay == nil then
		error(`[LavaTubeSystem] {model:GetFullName()} needs Sockets.{CONFIG.SOCKETS.FOLDER}`, 2)
	end
	local airPocket = getSocket(gameplay, CONFIG.SOCKETS.AIR_POCKET)
	local collision = model:FindFirstChild(MAP.ASSETS.COLLISION_FOLDER_NAME)
	if collision == nil then
		error(`[LavaTubeSystem] {model:GetFullName()} needs a {MAP.ASSETS.COLLISION_FOLDER_NAME} folder`, 2)
	end
	local roofParams = RaycastParams.new()
	roofParams.FilterType = Enum.RaycastFilterType.Include
	roofParams.FilterDescendantsInstances = { collision }
	site = {
		model = model,
		instanceId = instanceId,
		requiredLevel = requiredLevel,
		airPocket = airPocket,
		roofParams = roofParams,
		rocks = registerOrePocket(instanceId, requiredLevel, gameplay),
	}
end

local function resetRun()
	table.clear(usedByUserId)
	for _, player in Players:GetPlayers() do
		player:SetAttribute(AIR.USED_ATTRIBUTE, nil)
	end
end

-- The air pocket's gate, as the site's cache: an active run with the site's generator level reached
-- and its band ready. Nil when open, else why not (Studio status).
local function getClosedReason(current: Site): string?
	if not RunState.IsActive() then
		return "RunNotActive"
	elseif ShieldGenerator.GetLevel() < current.requiredLevel then
		return `Level={ShieldGenerator.GetLevel()}/{current.requiredLevel}`
	elseif not MapGenerationSystem.IsLevelReady(current.requiredLevel) then
		return "BandNotReady"
	end
	return nil
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function scanAirPocket()
	local current = site
	if current == nil or getClosedReason(current) ~= nil then
		return
	end
	local center = current.airPocket.Position
	for _, player in Players:GetPlayers() do
		if usedByUserId[player.UserId] or not RunState.IsPlayerAliveInRun(player) then
			continue
		end
		local root = getRoot(player)
		if root == nil or not LavaTubeRules.IsInAirPocket(root.Position, center, AIR.RADIUS_STUDS) then
			continue
		end
		-- Under the roof, not outside behind the end wall (the radius pokes through it).
		if Workspace:Raycast(root.Position, Vector3.yAxis * AIR.ROOF_PROBE_STUDS, current.roofParams) == nil then
			continue
		end
		local before = player:GetAttribute("Oxygen")
		local maximum = Oxygen.GetMaxOxygen(player)
		if LavaTubeRules.ShouldRefill(false, before, maximum) and Oxygen.Refill(player) then
			usedByUserId[player.UserId] = true
			player:SetAttribute(AIR.USED_ATTRIBUTE, true)
			RunEventLog.Log(AnalyticsConfig.EVENTS.AirPocketUsed, player, LavaTubeRules.PercentOf(before, maximum), {
				AnalyticsBuckets.DayBand(DayCycle.GetCurrentDay()),
				RunEventLog.PartySize(),
			})
		end
	end
end

-- API ----------------------------------------------------------------------------------------------

function LavaTubeSystem.HasTube(): boolean
	return site ~= nil
end

-- Studio (read-only): the rocks (each socket's ore and stage, * where a Burrower waits, the pinned
-- one named), the cache's loot state and each player's air-pocket state, for LavaTubeStatus.
function LavaTubeSystem.StudioDescribe(): string
	local current = site
	if current == nil then
		return "site=None"
	end
	local placed = 0
	local rockParts: { string } = {}
	local pinned = BurrowerSystem.GetPinnedRock()
	local pinnedSocket = "None"
	for _, rock in current.rocks do
		local info = OreSpawner.GetNodeInfo(rock.nodeId)
		local occupied = BurrowerSystem.IsRockOccupied(rock.nodeId)
		if rock.nodeId == pinned then
			pinnedSocket = rock.socketName
		end
		if info ~= nil then
			placed += 1
			table.insert(
				rockParts,
				`{rock.socketName}:{info.material}:{info.currentSize}{if occupied then "*" else ""}`
			)
		else
			table.insert(rockParts, `{rock.socketName}:{rock.resourceType}:None`)
		end
	end
	local airParts: { string } = {}
	local center = current.airPocket.Position
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			local root = getRoot(player)
			local distance = if root
				then `{math.floor((root.Position - center).Magnitude + 0.5)}studs`
				else "NoCharacter"
			table.insert(airParts, `{player.Name}:{if usedByUserId[player.UserId] then "Used" else "Ready"}:{distance}`)
		end
	end
	return `site={current.instanceId} open={getClosedReason(current) or "true"} rocks={placed}/{#current.rocks}`
		.. ` {table.concat(rockParts, " ")} pinned={pinnedSocket} nestAlive={BurrowerSystem.IsNestAlive()}`
		.. ` cache={tostring(POILootSystem.GetState(current.instanceId))}`
		.. ` air=[{table.concat(airParts, ",")}]`
end

function LavaTubeSystem.Init()
	if initialized then
		return
	end
	initialized = true
	local errors = LavaTubeRules.ValidateConfig(
		CONFIG,
		MAP.RESOURCES.DEFINITIONS :: any,
		MAP.RESOURCES.DEPOSIT_CLASSES :: any,
		TUBE.PLACEHOLDER.REQUIRED_SOCKETS.GameplaySockets
	)
	if #errors > 0 then
		error(`[LavaTubeSystem] Invalid GameConfig.LAVA_TUBE:\n - {table.concat(errors, "\n - ")}`, 2)
	end
	bindSite()
	if site == nil then
		return
	end
	Players.PlayerAdded:Connect(function(player: Player)
		if usedByUserId[player.UserId] then
			player:SetAttribute(AIR.USED_ATTRIBUTE, true)
		end
	end)
	RunState.OnStateChanged(function(_state)
		resetRun()
	end)
end

function LavaTubeSystem.Start()
	if site == nil then
		return
	end
	while true do
		task.wait(AIR.CHECK_INTERVAL_SECONDS)
		local ok, message = xpcall(function()
			scanAirPocket()
		end, debug.traceback)
		if not ok and not scanWarned then
			scanWarned = true
			warn(`[LavaTubeSystem] Air pocket scan failed:\n{message}`)
		end
	end
end

return LavaTubeSystem
