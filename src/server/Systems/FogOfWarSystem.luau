--!strict

-- Fog of war chunks, server side (docs/specs/day-night-fog-chunks.md). Owns the run's revealed
-- bitset: one server is one run, so it starts fresh every run. Every REVEAL_TICK_SECONDS it reads
-- each living participant's character position (the server's own view, never client input) and
-- reveals the chunk they stand in plus its 8 neighbours, for the whole team. Clients get a full
-- FogSnapshot when their character spawns and on a slow resync, and FogReveal deltas batched per
-- tick. There is no client-to-server packet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FogOfWarConfig = require(ReplicatedStorage.Shared.Config.FogOfWarConfig)
local FogOfWarRules = require(ReplicatedStorage.Shared.Modules.FogOfWarRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local PlayerLifeSystem = require(script.Parent.PlayerLifeSystem)
local RunState = require(script.Parent.RunState)

local CONFIG = FogOfWarConfig
local Packets = Network.Packets

local FogOfWarSystem = {
	Priority = CONFIG.SYSTEM_PRIORITY,
}

local grid: FogOfWarRules.Grid? = nil
local bits: buffer? = nil
local revealedCount = 0
local centerX = 0
local centerZ = 0
local hasCenter = false
local lastChunkByUserId: { [number]: number } = {}
local pending: { number } = {}
local initialized = false

local function revealChunk(index: number): ()
	local currentGrid = grid
	local currentBits = bits
	if currentGrid == nil or currentBits == nil then
		return
	end
	if FogOfWarRules.SetRevealed(currentGrid, currentBits, index) then
		revealedCount += 1
		table.insert(pending, index)
	end
end

local function sendSnapshot(player: Player): ()
	local currentGrid = grid
	local currentBits = bits
	if currentGrid == nil or currentBits == nil or player.Parent ~= Players then
		return
	end
	Packets.FogSnapshot.sendTo({ bits = FogOfWarRules.Encode(currentGrid, currentBits) }, player)
end

local function flush(): ()
	if #pending == 0 then
		return
	end
	local batch = table.clone(pending)
	table.clear(pending)
	Packets.FogReveal.sendToAll({ chunks = batch })
	Workspace:SetAttribute(CONFIG.REVEALED_COUNT_ATTRIBUTE, revealedCount)
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") or not root:IsDescendantOf(Workspace) then
		return nil
	end
	return root.Position
end

local function tick(): ()
	local currentGrid = grid
	if currentGrid == nil or not hasCenter or not RunState.IsActive() then
		return
	end
	for _, player in PlayerLifeSystem.GetAlivePlayers() do
		local position = rootPosition(player)
		if position == nil then
			continue
		end
		local index = FogOfWarRules.ChunkAt(currentGrid, position.X - centerX, position.Z - centerZ)
		if index == nil or lastChunkByUserId[player.UserId] == index then
			continue
		end
		lastChunkByUserId[player.UserId] = index
		for _, neighbour in FogOfWarRules.Neighbourhood(currentGrid, index) do
			revealChunk(neighbour)
		end
	end
	flush()
end

local function findMarker(): BasePart?
	local map = Workspace:WaitForChild(CONFIG.GAME_MAP_NAME, CONFIG.MARKER_WAIT_SECONDS)
	local marker = if map then map:WaitForChild(CONFIG.GENERATOR_MARKER_NAME, CONFIG.MARKER_WAIT_SECONDS) else nil
	if marker == nil or not marker:IsA("BasePart") then
		warn("[FogOfWarSystem] Workspace.GameMap.GeneratorMarker is missing; fog of war is off")
		return nil
	end
	return marker
end

-- Chunks revealed this run (the starter zone included).
function FogOfWarSystem.GetRevealedCount(): number
	return revealedCount
end

-- Chunks in the grid; 0 while fog of war is off.
function FogOfWarSystem.GetTotalCount(): number
	local currentGrid = grid
	return if currentGrid then currentGrid.count else 0
end

function FogOfWarSystem.Init(): ()
	if initialized then
		return
	end
	initialized = true
	if not CONFIG.ENABLED then
		return
	end
	local built = FogOfWarRules.BuildGrid(CONFIG.CHUNK_STUDS, WorldGeometry.GetRevealRadius(CONFIG.COVER_LEVEL))
	if built == nil then
		error("[FogOfWarSystem] FogOfWarConfig.CHUNK_STUDS and COVER_LEVEL don't make a valid grid", 2)
	end
	grid = built
	bits = FogOfWarRules.NewBitset(built)
	for _, index in
		FogOfWarRules.StarterChunks(built, WorldGeometry.GetPhysicalShieldRadius(CONFIG.STARTER_SHIELD_LEVEL))
	do
		revealChunk(index)
	end
	-- The starter zone goes out in every snapshot; nobody is connected yet.
	table.clear(pending)
	Workspace:SetAttribute(CONFIG.REVEALED_COUNT_ATTRIBUTE, revealedCount)
end

-- Late joiners and respawns: once after a short delay for the client's listener, and again a
-- little later in case the first still arrived before it.
local function sendSpawnSnapshots(player: Player): ()
	task.delay(CONFIG.SNAPSHOT_SPAWN_DELAY_SECONDS, sendSnapshot, player)
	task.delay(CONFIG.SNAPSHOT_SPAWN_RETRY_SECONDS, sendSnapshot, player)
end

function FogOfWarSystem.Start(): ()
	if grid == nil then
		return
	end
	local function watch(player: Player): ()
		player.CharacterAdded:Connect(function(): ()
			sendSpawnSnapshots(player)
		end)
		if player.Character ~= nil then
			sendSpawnSnapshots(player)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player): ()
		lastChunkByUserId[player.UserId] = nil
	end)

	local marker = findMarker()
	if marker == nil then
		return
	end
	centerX = marker.Position.X
	centerZ = marker.Position.Z
	hasCenter = true

	task.spawn(function(): ()
		while true do
			task.wait(CONFIG.SNAPSHOT_RESYNC_SECONDS)
			for _, player in Players:GetPlayers() do
				sendSnapshot(player)
			end
		end
	end)
	while true do
		local ok: boolean, message: any = pcall(tick)
		if not ok then
			warn(`[FogOfWarSystem] Reveal tick failed: {message}`)
		end
		task.wait(CONFIG.REVEAL_TICK_SECONDS)
	end
end

return FogOfWarSystem
