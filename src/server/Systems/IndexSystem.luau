--!strict

-- Records Items & Aliens Index discoveries into the player's profile the
-- moment they happen, and saves them on a throttled per-player thread
-- (docs/specs/items-aliens-index.md). Other systems only fire signals; none
-- of them call this module.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local DevRun = require(ServerScriptService.ServerShared.DevPanel.DevRun)
local CraftingSystem = require(script.Parent.CraftingSystem)
local EnemySystem = require(script.Parent.EnemySystem)
local HungerSystem = require(script.Parent.HungerSystem)
local MiningSystem = require(script.Parent.MiningSystem)
local RangedWeaponSystem = require(script.Parent.RangedWeaponSystem)
local RunSessionSystem = require(script.Parent.RunSessionSystem)
local RunState = require(script.Parent.RunState)
local SackSystem = require(script.Parent.SackSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type SaveState = {
	thread: thread?,
	wanted: boolean,
	lastSaveAt: number,
}

local IndexSystem = {}

local STAGES = IndexConfig.STAGES
local ENEMY_TAG = GameConfig.ENEMIES.TAG_NAME

-- Highest stage this server has seen per entry, seeded from the profile, so
-- repeat pickups return before touching profile data.
-- Weak keys: a late callback after PlayerRemoving must not pin a departed player.
local knownStages: { [Player]: { [string]: number } } = setmetatable({}, { __mode = "k" }) :: any
local saveStates: { [Player]: SaveState } = setmetatable({}, { __mode = "k" }) :: any
local alienIds: { string } = {}
for _, definition in IndexRules.GetTabEntries("Aliens") do
	table.insert(alienIds, definition.id)
end

local function getKnownStages(player: Player): { [string]: number }?
	local known = knownStages[player]
	if known ~= nil then
		return known
	end
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return nil
	end
	local seeded: { [string]: number } = {}
	for entryId, entry in data.Index.Entries do
		seeded[entryId] = entry.Stage
	end
	knownStages[player] = seeded
	return seeded
end

local function getRootPosition(player: Player): Vector3?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root ~= nil and root:IsA("BasePart") then root.Position else nil
end

local function runSaveLoop(player: Player, state: SaveState)
	while state.wanted and saveStates[player] == state and PlayerDataService.IsReady(player) do
		local waitSeconds = state.lastSaveAt + IndexConfig.SAVE_THROTTLE_SECONDS - os.clock()
		if waitSeconds > 0 then
			task.wait(waitSeconds)
			if saveStates[player] ~= state or not PlayerDataService.IsReady(player) then
				break
			end
		end
		state.wanted = false
		local revision = PlayerDataService.GetIndexRevision(player)
		if revision == nil then
			break
		end
		local marker = PlayerDataService.GetIndexSaveMarker(revision)
		-- An autosave may already have carried this revision.
		if not PlayerDataService.HasSavedMarker(player, marker) then
			state.lastSaveAt = os.clock()
			if not PlayerDataService.SaveAndConfirm(player, marker) then
				-- Retry on the next throttle tick instead of waiting for the autosave.
				state.wanted = true
			end
		end
	end
	state.thread = nil
end

local function requestSave(player: Player)
	local state = saveStates[player]
	if state == nil then
		state = { thread = nil, wanted = false, lastSaveAt = -math.huge }
		saveStates[player] = state
	end
	local current = state :: SaveState
	current.wanted = true
	if current.thread == nil then
		-- Deferred so Discover never yields inside a pickup callback.
		current.thread = task.defer(runSaveLoop, player, current)
	end
end

-- Records a discovery for one player. Never yields: some callers run in the
-- middle of a pickup, before the world item is destroyed.
function IndexSystem.Discover(player: Player, entryId: string, stage: number): boolean
	if not IndexConfig.ENABLED or not RunState.IsActive() or not RunState.IsParticipant(player) then
		return false
	end
	-- A dev run saves nothing (docs/specs/dev-panel.md).
	if DevRun.IsActive() then
		return false
	end
	if not IndexRules.IsEntry(entryId) or not IndexRules.IsValidStage(entryId, stage) then
		return false
	end
	local known = getKnownStages(player)
	if known == nil or (known[entryId] or 0) >= stage then
		return false
	end
	local runId = RunSessionSystem.GetEffectiveRunId()
	local result: IndexRules.DiscoveryResult? = nil
	PlayerDataService.UpdateIndex(player, function(index: IndexRules.IndexData): boolean
		result = IndexRules.ApplyDiscovery(index, entryId, stage, runId)
		known[entryId] = IndexRules.GetStage(index, entryId)
		return result ~= nil
	end)
	if result == nil then
		return false
	end
	requestSave(player)
	Network.Packets.IndexDiscovered.sendTo({
		entryId = entryId,
		stage = stage,
		upgraded = result == "Upgraded",
	}, player)
	return true
end

-- Studio debug readout for StudioDebugHook's IndexStatus, e.g.
-- "Rev=3:Saved=true:Coal=1*,SwordAlien=2" (* marks New).
function IndexSystem.StudioDescribe(player: Player): string
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return "NoProfile"
	end
	local revision = data.Index.Revision
	local saved = PlayerDataService.HasSavedMarker(player, PlayerDataService.GetIndexSaveMarker(revision))
	local parts = {}
	for _, tabId in IndexConfig.TABS do
		for _, definition in IndexRules.GetTabEntries(tabId) do
			local entry = data.Index.Entries[definition.id]
			if entry ~= nil then
				table.insert(parts, `{definition.id}={entry.Stage}{if entry.New then "*" else ""}`)
			end
		end
	end
	return `Rev={revision}:Saved={saved}:{table.concat(parts, ",")}`
end

local function discoverItem(player: Player, itemType: string)
	local entryId = IndexRules.ResolveEntryId(itemType)
	if entryId ~= nil then
		IndexSystem.Discover(player, entryId, STAGES.Discovered)
	end
end

local function needsAlien(player: Player): boolean
	local known = getKnownStages(player)
	if known == nil then
		return false
	end
	for _, alienId in alienIds do
		if (known[alienId] or 0) < STAGES.Discovered then
			return true
		end
	end
	return false
end

local function pollEncounters()
	if not RunState.IsActive() then
		return
	end
	local enemies: { Instance }? = nil
	local radius = IndexConfig.ENCOUNTER_RADIUS_STUDS
	for _, player in Players:GetPlayers() do
		if not RunState.IsPlayerAliveInRun(player) or not needsAlien(player) then
			continue
		end
		local position = getRootPosition(player)
		if position == nil then
			continue
		end
		-- Fetched only when someone still has an alien to find.
		enemies = enemies or CollectionService:GetTagged(ENEMY_TAG)
		for _, enemy in enemies :: { Instance } do
			if not enemy:IsA("Model") or enemy:GetAttribute("EnemyDead") == true then
				continue
			end
			local enemyType = enemy:GetAttribute("EnemyType")
			if type(enemyType) ~= "string" or IndexRules.GetKind(enemyType) ~= "Alien" then
				continue
			end
			local known = knownStages[player]
			if known ~= nil and (known[enemyType] or 0) >= STAGES.Discovered then
				continue
			end
			if (enemy:GetPivot().Position - position).Magnitude <= radius then
				IndexSystem.Discover(player, enemyType, STAGES.Discovered)
			end
		end
	end
end

local function onEnemyDefeated(killer: Player, model: Model)
	local enemyType = model:GetAttribute("EnemyType")
	if type(enemyType) ~= "string" or IndexRules.GetKind(enemyType) ~= "Alien" then
		return
	end
	IndexSystem.Discover(killer, enemyType, STAGES.Defeated)
	local position = model:GetPivot().Position
	for _, player in Players:GetPlayers() do
		if player ~= killer and RunState.IsPlayerAliveInRun(player) then
			local playerPosition = getRootPosition(player)
			if
				playerPosition ~= nil
				and (playerPosition - position).Magnitude <= IndexConfig.ENCOUNTER_RADIUS_STUDS
			then
				IndexSystem.Discover(player, enemyType, STAGES.Defeated)
			end
		end
	end
end

function IndexSystem.Init()
	if not IndexConfig.ENABLED then
		return
	end
	MiningSystem.OnHitAccepted(function(player: Player, oreType: string)
		if IndexRules.GetKind(oreType) == "Ore" then
			IndexSystem.Discover(player, oreType, STAGES.Discovered)
		end
	end)
	WorldItemSystem.OnDragStarted(discoverItem)
	WorldItemSystem.OnLoadoutItemPickedUp(function(player: Player, _item: BasePart, itemType: string)
		discoverItem(player, itemType)
	end)
	SackSystem.OnStored(discoverItem)
	CraftingSystem.OnCrafted(function(player: Player, _recipeId: string, outputItemType: string)
		discoverItem(player, outputItemType)
	end)
	HungerSystem.OnEaten(discoverItem)
	RangedWeaponSystem.OnBatteryUsed(discoverItem)
	-- Every kill, a Signal Beacon attacker's included: discovery isn't a payout.
	EnemySystem.OnEnemyKilled(onEnemyDefeated)
	Players.PlayerRemoving:Connect(function(player: Player)
		knownStages[player] = nil
		-- EndSession on leave saves whatever the throttle had not.
		saveStates[player] = nil
	end)
end

function IndexSystem.Start()
	if not IndexConfig.ENABLED then
		return
	end
	task.spawn(function()
		while true do
			task.wait(IndexConfig.ENCOUNTER_POLL_SECONDS)
			-- One bad tick must not end encounter tracking for the rest of the server.
			local ok, message = xpcall(function()
				pollEncounters()
			end, debug.traceback)
			if not ok then
				warn(`[IndexSystem] Encounter poll failed:\n{message}`)
			end
		end
	end)
end

return IndexSystem
