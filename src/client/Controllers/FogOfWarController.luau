--!strict

-- Fog of war chunks, client side (docs/specs/day-night-fog-chunks.md). Draws soft fog blocks over
-- unrevealed chunks from the server's FogSnapshot and FogReveal packets (FogOfWarSystem):
-- - pooled blocks only for unrevealed chunks within RENDER_RINGS of revealed space (capped at
--   MAX_FOG_BLOCKS, nearest the local player first), plus a few big shell blocks for the rest of
--   the grid (FogOfWarRules.SelectRenderSet);
-- - a revealed block fades out over FADE_SECONDS, with one soft sound per batch;
-- - a Landmark-tagged model whose top is below the fog top gets an always-on-top outline while
--   its chunk is unrevealed (decision B3(a));
-- - an Enemy-tagged model inside an unrevealed chunk near the local player gets an always-on-top
--   outline.
-- No per-frame work: it updates on packets and on a POLL_SECONDS task loop; fades step on a short
-- task loop only while something is fading.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local FogOfWarConfig = require(ReplicatedStorage.Shared.Config.FogOfWarConfig)
local FogOfWarRules = require(ReplicatedStorage.Shared.Modules.FogOfWarRules)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local GraphicsQuality = require(ReplicatedStorage.Shared.Modules.GraphicsQuality)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)

local CONFIG = FogOfWarConfig
local Packets = Network.Packets
local BLOCK_HEIGHT = CONFIG.FOG_HEIGHT_STUDS + CONFIG.FOG_SINK_STUDS
-- Shells stay inside Roblox's per-axis part size limit.
local SHELL_MAX_CELLS = math.floor(CONFIG.MAX_PART_STUDS / CONFIG.CHUNK_STUDS)

type Fade = { part: BasePart, startedAt: number }
type Landmark = { instance: Instance }

local FogOfWarController = {
	Priority = CONFIG.CONTROLLER_PRIORITY,
}

local localPlayer = Players.LocalPlayer
local grid: FogOfWarRules.Grid? = nil
local bits: buffer? = nil
local hasSnapshot = false
local dirty = false
local started = false

local folder: Folder? = nil
local hasCenter = false
local centerX = 0
local centerZ = 0
local referenceGroundY = CONFIG.FALLBACK_GROUND_Y
local groundByIndex: { [number]: number } = {}
local groundPending: { [number]: boolean } = {}
local resampleOrder: { number } = {}
local rayParams = RaycastParams.new()

local blockByIndex: { [number]: BasePart } = {}
local blockPool: { BasePart } = {}
local shells: { BasePart } = {}
local fading: { Fade } = {}
local fadeLoopRunning = false
local lastFocusIndex: number? = nil
local lastSetWasCapped = false

local landmarks: { [Instance]: Landmark } = {}
local landmarkHighlights: { Highlight } = {}
local landmarkCandidates: { Landmark } = {}
local landmarkDistances: { [Landmark]: number } = {}
local lastLandmarkCheckAt = 0

local enemies: { [Instance]: boolean } = {}
local alienHighlights: { Highlight } = {}
local alienCandidates: { Model } = {}
local alienDistances: { [Model]: number } = {}

local function getFolder(): Folder
	local existing = folder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = CONFIG.FOLDER_NAME
	created.Parent = Workspace
	folder = created
	return created
end

-- The single place that finds the ground under a point: Terrain or the flat ground plates
-- (GroundQuery), synced before each ray since the plates stream in after this starts.
local function sampleGroundY(x: number, z: number): number?
	local result = Workspace:Raycast(
		Vector3.new(x, CONFIG.GROUND_RAY_TOP_STUDS, z),
		Vector3.new(0, -CONFIG.GROUND_RAY_LENGTH_STUDS, 0),
		GroundQuery.SyncGroundRaycastParams(rayParams)
	)
	return if result then result.Position.Y else nil
end

local function groundFor(index: number, x: number, z: number): number
	local known = groundByIndex[index]
	if known ~= nil then
		return known
	end
	local sampled = sampleGroundY(x, z)
	if sampled ~= nil then
		groundByIndex[index] = sampled
		groundPending[index] = nil
		return sampled
	end
	-- Not streamed in yet: use the generator's ground and try again on a later poll.
	groundPending[index] = true
	return referenceGroundY
end

local function newPart(name: string): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Locked = true
	part.Material = CONFIG.MATERIAL
	part.Color = CONFIG.COLOR
	part.Transparency = CONFIG.TRANSPARENCY
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function placeBlock(part: BasePart, index: number): ()
	local currentGrid = grid :: FogOfWarRules.Grid
	local dx, dz = FogOfWarRules.ChunkCenter(currentGrid, index)
	local x, z = centerX + dx, centerZ + dz
	local ground = groundFor(index, x, z)
	part.Size = Vector3.new(currentGrid.chunkStuds, BLOCK_HEIGHT, currentGrid.chunkStuds)
	part.CFrame = CFrame.new(x, ground - CONFIG.FOG_SINK_STUDS + BLOCK_HEIGHT / 2, z)
	part.Transparency = CONFIG.TRANSPARENCY
end

local function acquireBlock(index: number): ()
	local part = table.remove(blockPool) or newPart(CONFIG.BLOCK_NAME)
	placeBlock(part, index)
	part.Parent = getFolder()
	blockByIndex[index] = part
end

local function releaseBlock(part: BasePart): ()
	part.Parent = nil
	part.Transparency = CONFIG.TRANSPARENCY
	table.insert(blockPool, part)
end

local function stepFades(): ()
	while #fading > 0 do
		local now = os.clock()
		for i = #fading, 1, -1 do
			local fade = fading[i]
			local alpha = (now - fade.startedAt) / CONFIG.FADE_SECONDS
			if alpha >= 1 then
				releaseBlock(fade.part)
				fading[i] = fading[#fading]
				fading[#fading] = nil
			else
				fade.part.Transparency = CONFIG.TRANSPARENCY + (1 - CONFIG.TRANSPARENCY) * alpha
			end
		end
		task.wait(CONFIG.FADE_STEP_SECONDS)
	end
	fadeLoopRunning = false
end

local function startFade(part: BasePart): ()
	table.insert(fading, { part = part, startedAt = os.clock() })
	if not fadeLoopRunning then
		fadeLoopRunning = true
		task.spawn(stepFades)
	end
end

local function localRootPosition(): Vector3?
	local character = localPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root ~= nil and root:IsA("BasePart") then root.Position else nil
end

local function localChunk(): number?
	local currentGrid = grid
	local position = localRootPosition()
	if currentGrid == nil or position == nil or not hasCenter then
		return nil
	end
	return FogOfWarRules.ChunkAt(currentGrid, position.X - centerX, position.Z - centerZ)
end

local function setShell(part: BasePart, shell: FogOfWarRules.Shell): ()
	local currentGrid = grid :: FogOfWarRules.Grid
	local minX, minZ, maxX, maxZ = FogOfWarRules.ShellBounds(currentGrid, shell)
	local depth = CONFIG.FOG_SINK_STUDS + CONFIG.SHELL_EXTRA_DEPTH_STUDS
	local height = CONFIG.FOG_HEIGHT_STUDS + depth
	part.Size = Vector3.new(maxX - minX, height, maxZ - minZ)
	part.CFrame =
		CFrame.new(centerX + (minX + maxX) / 2, referenceGroundY - depth + height / 2, centerZ + (minZ + maxZ) / 2)
end

local function rebuild(): ()
	local currentGrid = grid
	local currentBits = bits
	if currentGrid == nil or currentBits == nil or not hasCenter or not hasSnapshot then
		return
	end
	dirty = false
	local focus = localChunk()
	lastFocusIndex = focus
	local set = FogOfWarRules.SelectRenderSet(
		currentGrid,
		currentBits,
		CONFIG.RENDER_RINGS,
		focus,
		CONFIG.MAX_FOG_BLOCKS,
		SHELL_MAX_CELLS
	)
	lastSetWasCapped = #set.blocks >= CONFIG.MAX_FOG_BLOCKS

	local wanted: { [number]: boolean } = {}
	for _, index in set.blocks do
		wanted[index] = true
	end
	local listener = localRootPosition()
	local playSound = false
	for index, part in blockByIndex do
		if not wanted[index] then
			blockByIndex[index] = nil
			if FogOfWarRules.IsRevealed(currentGrid, currentBits, index) then
				startFade(part)
				if listener ~= nil and (part.Position - listener).Magnitude <= CONFIG.REVEAL_SOUND_STUDS then
					playSound = true
				end
			else
				-- Dropped by the cap: a shell covers it now.
				releaseBlock(part)
			end
		end
	end
	for _, index in set.blocks do
		if not blockByIndex[index] then
			acquireBlock(index)
		end
	end

	for i, shell in set.shells do
		local part = shells[i] or newPart(CONFIG.SHELL_NAME)
		shells[i] = part
		setShell(part, shell)
		part.Parent = getFolder()
	end
	for i = #set.shells + 1, #shells do
		shells[i].Parent = nil
	end

	if playSound and CONFIG.REVEAL_SOUND_CUE ~= "" then
		SoundCues.play(CONFIG.REVEAL_SOUND_CUE, {
			volume = CONFIG.REVEAL_SOUND_VOLUME_SCALE,
			pitch = CONFIG.REVEAL_SOUND_PITCH,
		})
	end
end

-- Blocks placed on the fallback ground get one more ray each, a few per poll, nearest to the
-- local player first, so misses on far ground (terrain streamed out near a teammate) never
-- starve the blocks around this player. No allocation: a reused list and a partial selection.
local function resampleGround(): ()
	local currentGrid = grid
	if currentGrid == nil then
		return
	end
	table.clear(resampleOrder)
	for index in groundPending do
		if blockByIndex[index] then
			table.insert(resampleOrder, index)
		else
			groundPending[index] = nil
		end
	end
	local focus = localChunk()
	local focusCol, focusRow = 0, 0
	if focus ~= nil then
		focusCol, focusRow = FogOfWarRules.ColRow(currentGrid, focus)
	end
	local budget = math.min(CONFIG.GROUND_RESAMPLE_PER_POLL, #resampleOrder)
	for pick = 1, budget do
		-- Move the nearest remaining entry to position `pick`.
		local best = pick
		local bestDistance = math.huge
		for i = pick, #resampleOrder do
			local col, row = FogOfWarRules.ColRow(currentGrid, resampleOrder[i])
			local distance = math.max(math.abs(col - focusCol), math.abs(row - focusRow))
			if distance < bestDistance then
				best = i
				bestDistance = distance
			end
		end
		resampleOrder[pick], resampleOrder[best] = resampleOrder[best], resampleOrder[pick]
		local index = resampleOrder[pick]
		local part: BasePart? = blockByIndex[index]
		if part == nil then
			continue
		end
		local sampled = sampleGroundY(part.Position.X, part.Position.Z)
		if sampled ~= nil then
			groundByIndex[index] = sampled
			groundPending[index] = nil
			placeBlock(part, index)
		end
	end
end

local function isUnrevealedAt(position: Vector3): boolean
	local currentGrid = grid
	local currentBits = bits
	if currentGrid == nil or currentBits == nil or not hasCenter or not hasSnapshot then
		return false
	end
	local index = FogOfWarRules.ChunkAt(currentGrid, position.X - centerX, position.Z - centerZ)
	return index ~= nil and not FogOfWarRules.IsRevealed(currentGrid, currentBits, index)
end

local function newHighlight(fill: number, outline: number, color: Color3): Highlight
	local highlight = Instance.new("Highlight")
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.FillColor = color
	highlight.FillTransparency = fill
	highlight.OutlineColor = color
	highlight.OutlineTransparency = outline
	highlight.Enabled = false
	highlight.Parent = getFolder()
	return highlight
end

-- Points `pool` at the first `count` of `targets`, creating Highlights up to `max`.
local function assignHighlights(pool: { Highlight }, targets: { Instance }, max: number, create: () -> Highlight): ()
	local count = math.min(#targets, max)
	for i = 1, count do
		local highlight = pool[i] or create()
		pool[i] = highlight
		if highlight.Adornee ~= targets[i] then
			highlight.Adornee = targets[i]
		end
		if not highlight.Enabled then
			highlight.Enabled = true
		end
	end
	for i = count + 1, #pool do
		local highlight = pool[i]
		if highlight.Enabled then
			highlight.Enabled = false
			highlight.Adornee = nil
		end
	end
end

local function createLandmarkHighlight(): Highlight
	return newHighlight(1, CONFIG.LANDMARK_OUTLINE_TRANSPARENCY, CONFIG.LANDMARK_OUTLINE_COLOR)
end

local function createAlienHighlight(): Highlight
	return newHighlight(CONFIG.ALIEN_FILL_TRANSPARENCY, CONFIG.ALIEN_OUTLINE_TRANSPARENCY, CONFIG.ALIEN_OUTLINE_COLOR)
end

-- The landmark's centre and top, or nil while it has no parts streamed in.
local function landmarkBounds(instance: Instance): (Vector3?, number?)
	if instance:IsA("Model") then
		if instance:FindFirstChildWhichIsA("BasePart", true) == nil then
			return nil, nil
		end
		local cframe, size = instance:GetBoundingBox()
		return cframe.Position, cframe.Position.Y + size.Y / 2
	elseif instance:IsA("BasePart") then
		return instance.Position, instance.Position.Y + instance.Size.Y / 2
	end
	return nil, nil
end

local function updateLandmarks(listener: Vector3?): ()
	local currentGrid = grid
	table.clear(landmarkCandidates)
	table.clear(landmarkDistances)
	if currentGrid ~= nil and listener ~= nil then
		for instance, landmark in landmarks do
			local center, top = landmarkBounds(instance)
			if center == nil or top == nil or not isUnrevealedAt(center) then
				continue
			end
			local index = FogOfWarRules.ChunkAt(currentGrid, center.X - centerX, center.Z - centerZ)
			local ground = if index ~= nil then groundByIndex[index] or referenceGroundY else referenceGroundY
			if top < ground + CONFIG.FOG_HEIGHT_STUDS then
				table.insert(landmarkCandidates, landmark)
				landmarkDistances[landmark] = (center - listener).Magnitude
			end
		end
		table.sort(landmarkCandidates, function(a: Landmark, b: Landmark): boolean
			return landmarkDistances[a] < landmarkDistances[b]
		end)
	end
	local targets: { Instance } = {}
	for i = 1, math.min(#landmarkCandidates, CONFIG.MAX_LANDMARK_HIGHLIGHTS) do
		table.insert(targets, landmarkCandidates[i].instance)
	end
	assignHighlights(landmarkHighlights, targets, CONFIG.MAX_LANDMARK_HIGHLIGHTS, createLandmarkHighlight)
end

local function enemyRoot(model: Model): BasePart?
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
	return if root ~= nil and root:IsA("BasePart") then root else nil
end

local function isEnemyAlive(model: Model): boolean
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	return humanoid == nil or humanoid.Health > 0
end

local function updateAliens(listener: Vector3?): ()
	table.clear(alienCandidates)
	table.clear(alienDistances)
	local allowed = CONFIG.ALIEN_HIGHLIGHT_IN_PERFORMANCE_MODE or not GraphicsQuality.IsOn()
	if allowed and listener ~= nil then
		for instance in enemies do
			if not instance:IsA("Model") or not instance:IsDescendantOf(Workspace) then
				continue
			end
			local root = enemyRoot(instance)
			if root == nil or not isEnemyAlive(instance) then
				continue
			end
			local distance = (root.Position - listener).Magnitude
			if distance <= CONFIG.ALIEN_HIGHLIGHT_STUDS and isUnrevealedAt(root.Position) then
				table.insert(alienCandidates, instance)
				alienDistances[instance] = distance
			end
		end
		if #alienCandidates > CONFIG.MAX_ALIEN_HIGHLIGHTS then
			table.sort(alienCandidates, function(a: Model, b: Model): boolean
				return alienDistances[a] < alienDistances[b]
			end)
		end
	end
	assignHighlights(alienHighlights, alienCandidates :: { any }, CONFIG.MAX_ALIEN_HIGHLIGHTS, createAlienHighlight)
end

local function poll(): ()
	if not hasCenter then
		local map = Workspace:FindFirstChild(CONFIG.GAME_MAP_NAME)
		local marker = if map then map:FindFirstChild(CONFIG.GENERATOR_MARKER_NAME) else nil
		if marker == nil or not marker:IsA("BasePart") then
			return
		end
		centerX = marker.Position.X
		centerZ = marker.Position.Z
		referenceGroundY = sampleGroundY(centerX, centerZ) or marker.Position.Y
		hasCenter = true
		dirty = true
	end
	if not dirty and lastSetWasCapped and localChunk() ~= lastFocusIndex then
		dirty = true
	end
	if dirty then
		rebuild()
	end
	resampleGround()
	local listener = localRootPosition()
	updateAliens(listener)
	local now = os.clock()
	if now - lastLandmarkCheckAt >= CONFIG.LANDMARK_POLL_SECONDS then
		lastLandmarkCheckAt = now
		updateLandmarks(listener)
	end
end

local function onSnapshot(data: { bits: buffer }): ()
	local currentGrid = grid
	local currentBits = bits
	if currentGrid == nil or currentBits == nil then
		return
	end
	local decoded = FogOfWarRules.Decode(currentGrid, data.bits)
	if decoded == nil then
		return
	end
	-- One server is one run and reveals never go back, so a snapshot only adds. Only a byte
	-- that changes marks a rebuild, so the slow resync usually costs nothing.
	for offset = 0, currentGrid.byteCount - 1 do
		local old = buffer.readu8(currentBits, offset)
		local merged = bit32.bor(old, buffer.readu8(decoded, offset))
		if merged ~= old then
			buffer.writeu8(currentBits, offset, merged)
			dirty = true
		end
	end
	if not hasSnapshot then
		hasSnapshot = true
		dirty = true
	end
end

local function onReveal(data: { chunks: { number } }): ()
	local currentGrid = grid
	local currentBits = bits
	if currentGrid == nil or currentBits == nil or type(data.chunks) ~= "table" then
		return
	end
	for _, index in data.chunks do
		if FogOfWarRules.SetRevealed(currentGrid, currentBits, index) then
			dirty = true
		end
	end
end

local function watchTag(tag: string, added: (Instance) -> (), removed: (Instance) -> ()): ()
	CollectionService:GetInstanceAddedSignal(tag):Connect(added)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(removed)
	for _, instance in CollectionService:GetTagged(tag) do
		added(instance)
	end
end

function FogOfWarController.Init(): ()
	if not CONFIG.ENABLED then
		return
	end
	local built = FogOfWarRules.BuildGrid(CONFIG.CHUNK_STUDS, WorldGeometry.GetRevealRadius(CONFIG.COVER_LEVEL))
	if built == nil then
		error("[FogOfWarController] FogOfWarConfig.CHUNK_STUDS and COVER_LEVEL don't make a valid grid", 2)
	end
	grid = built
	bits = FogOfWarRules.NewBitset(built)
	GroundQuery.RefreshGroundRaycastParams(rayParams)
	-- Listen as early as possible so the first snapshot isn't missed; the server resyncs anyway.
	Packets.FogSnapshot.listen(onSnapshot)
	Packets.FogReveal.listen(onReveal)
end

function FogOfWarController.Start(): ()
	if started or grid == nil then
		return
	end
	started = true
	watchTag(CONFIG.LANDMARK_TAG, function(instance: Instance): ()
		landmarks[instance] = { instance = instance }
	end, function(instance: Instance): ()
		landmarks[instance] = nil
	end)
	watchTag(CONFIG.ENEMY_TAG, function(instance: Instance): ()
		enemies[instance] = true
	end, function(instance: Instance): ()
		enemies[instance] = nil
	end)
	while true do
		local ok: boolean, message: any = pcall(poll)
		if not ok then
			warn(`[FogOfWarController] Poll failed: {message}`)
		end
		task.wait(CONFIG.POLL_SECONDS)
	end
end

return FogOfWarController
