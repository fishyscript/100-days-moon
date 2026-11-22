--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local DevAccess = require(ServerScriptService.ServerShared.DevPanel.DevAccess)
local CacheLootRules = require(ReplicatedStorage.Shared.Modules.CacheLootRules)
local RunState = require(script.Parent.RunState)
local RunCurrencySystem = require(script.Parent.RunCurrencySystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type CacheState = "Sealed" | "Open"
-- poiId is the site's POICatalog id; BlueprintSystem reads it from OnOpened.
type Context = { poiInstanceId: string, socketName: string, poiId: string? }
type CacheRecord = {
	model: Model,
	root: BasePart,
	promptAnchor: Attachment,
	prompt: ProximityPrompt?,
	cacheId: string,
	context: Context,
	state: CacheState,
	pending: { [thread]: boolean },
	connections: { RBXScriptConnection },
}

local CONFIG = GameConfig.CACHES
local ATTR = CONFIG.ATTRIBUTES
local definitions: { [string]: CacheLootRules.Definition } = CONFIG.DEFINITIONS
local LootCacheSystem = { Priority = 90 }
local templates: { [string]: Model? } = {}
local records: { [BasePart]: CacheRecord } = {}
local recordsByPOI: { [string]: CacheRecord } = {}
local lastTriggerAt: { [Player]: number } = {}
local runtimeFolder: Folder? = nil
local initialized = false
-- Fires with the player who opened a cache (daily quests) and the site's POICatalog id.
local opened = Instance.new("BindableEvent")
local enabled = false
local openedCount = 0

local function validateTemplates(): boolean
	local assets = ServerStorage:FindFirstChild("Assets")
	local folder = if assets then assets:FindFirstChild(CONFIG.TEMPLATE_FOLDER_NAME) else nil
	local function disable(reason: string): boolean
		warn(`[LootCacheSystem] Caches disabled: {reason}`)
		table.clear(templates)
		return false
	end
	if folder == nil or not folder:IsA("Folder") then
		return disable(`missing ServerStorage.Assets.{CONFIG.TEMPLATE_FOLDER_NAME} folder`)
	end
	for _, definition in definitions do
		if templates[definition.templateName] ~= nil then
			continue
		end
		local template = folder:FindFirstChild(definition.templateName)
		if template == nil or not template:IsA("Model") or not template.Archivable then
			return disable(`{definition.templateName} must be an Archivable Model`)
		end
		local root = template.PrimaryPart
		if root == nil or root.Name ~= "Root" or not root.Archivable or not root:IsDescendantOf(template) then
			return disable(`{definition.templateName} requires an Archivable Root PrimaryPart`)
		end
		local anchor: Attachment? = nil
		for _, descendant in template:GetDescendants() do
			if descendant:IsA("LuaSourceContainer") or descendant:IsA("ProximityPrompt") then
				return disable(`{definition.templateName} may not contain scripts or ProximityPrompts`)
			elseif descendant:IsA("Attachment") and descendant.Name == "PromptAnchor" and descendant.Archivable then
				anchor = descendant
			end
		end
		if anchor == nil then
			return disable(`{definition.templateName} requires a PromptAnchor Attachment`)
		end
		templates[definition.templateName] = template
	end
	return true
end

local function ensureRuntimeFolder(): (Folder, Instance)
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime == nil then
		runtime = Instance.new("Folder")
		runtime.Name = "Runtime"
		runtime.Parent = Workspace
	end
	local current = runtimeFolder
	if current and current.Parent == runtime then
		return current, runtime
	end
	local child = runtime:FindFirstChild(CONFIG.RUNTIME_FOLDER_NAME)
	local folder: Folder
	if child then
		assert(child:IsA("Folder"), "[LootCacheSystem] Runtime cache container must be a Folder")
		folder = child
	else
		folder = Instance.new("Folder")
		folder.Name = CONFIG.RUNTIME_FOLDER_NAME
		folder.Parent = runtime
	end
	runtimeFolder = folder
	return folder, runtime
end

local function release(record: CacheRecord): ()
	records[record.root] = nil
	for pending in record.pending do
		task.cancel(pending)
	end
	table.clear(record.pending)
	for _, connection in record.connections do
		connection:Disconnect()
	end
	table.clear(record.connections)
end

local function clearCaches(): ()
	for _, record in recordsByPOI do
		release(record)
		record.model:Destroy()
	end
	table.clear(recordsByPOI)
	table.clear(lastTriggerAt)
	openedCount = 0
	if runtimeFolder then
		runtimeFolder:Destroy()
		runtimeFolder = nil
	end
end

local function isPresent(record: CacheRecord): boolean
	return records[record.root] == record and record.root:IsDescendantOf(Workspace) and RunState.IsActive()
end

local function schedule(record: CacheRecord, seconds: number, callback: () -> ()): ()
	local pending: thread
	pending = task.delay(seconds, function(): ()
		record.pending[pending] = nil
		if isPresent(record) then
			callback()
		end
	end)
	record.pending[pending] = true
end

local function spawnItem(record: CacheRecord, item: CacheLootRules.Item, position: Vector3): ()
	if not isPresent(record) then
		return
	end
	if not WorldItemSystem.HasSpawnCapacity(1) then
		schedule(record, CONFIG.SPAWN.RETRY_SECONDS, function(): ()
			spawnItem(record, item, position)
		end)
		return
	end
	local spawned = if item.spawnKind == "Consumable"
		then WorldItemSystem.SpawnConsumable(item.itemType, position)
		else WorldItemSystem.SpawnItem(item.itemType, position, nil)
	if spawned == nil then
		-- Keep an owed item pending if its spawn could not complete; never reroll it.
		schedule(record, CONFIG.SPAWN.RETRY_SECONDS, function(): ()
			spawnItem(record, item, position)
		end)
		return
	end
	spawned:SetAttribute("POIInstanceId", record.context.poiInstanceId)
	spawned:SetAttribute(ATTR.CACHE_ID, record.cacheId)
	spawned:SetAttribute("SocketName", record.context.socketName)
end

local function seedFor(poiInstanceId: string): number
	local gameMap = Workspace:FindFirstChild("GameMap")
	local seed = if gameMap then gameMap:GetAttribute("WorldSeed") else nil
	local worldSeed = if type(seed) == "number"
			and seed == seed
			and math.abs(seed) < math.huge
		then math.floor(seed)
		else 0
	-- Fixed integer hash constants, not gameplay tunables. Multiplication stays below 2^53.
	local hash = 0
	for index = 1, #poiInstanceId do
		hash = (hash * 31 + string.byte(poiInstanceId, index)) % 2147483647
	end
	return (worldSeed % 2147483647 + hash) % 2147483647
end

-- ShieldGenerator is loaded on first use: it pulls in a wide tree of systems.
local getShieldLevel: (() -> number)? = nil
local function shieldLevel(): number
	local get = getShieldLevel
	if get == nil then
		local ShieldGenerator = require(script.Parent.ShieldGenerator)
		get = ShieldGenerator.GetLevel :: () -> number
		getShieldLevel = get
	end
	return (get :: () -> number)()
end

local function open(record: CacheRecord, player: Player): ()
	local prompt = record.prompt
	if
		player.Parent ~= Players
		or not isPresent(record)
		or not RunState.CanPlayerAct(player)
		or RunState.IsCinematicActive()
		or record.state ~= "Sealed"
		or prompt == nil
		or prompt.Parent == nil
		or not prompt.Enabled
	then
		return
	end
	local now = os.clock()
	local previous = lastTriggerAt[player]
	if previous and now - previous < CONFIG.PROMPT.TRIGGER_COOLDOWN_SECONDS then
		return
	end
	lastTriggerAt[player] = now
	local character = player.Character
	local characterRoot = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if characterRoot == nil or not characterRoot:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		return
	end
	local distance = (characterRoot.Position - record.promptAnchor.WorldPosition).Magnitude
	if not (distance <= CONFIG.PROMPT.MAX_DISTANCE_STUDS + CONFIG.PROMPT.DISTANCE_PADDING_STUDS) then
		return
	end
	-- Read before the claim, so a failure here leaves the cache sealed.
	local level = shieldLevel()
	-- No yielding between the authoritative claim and reward scheduling.
	record.state = "Open"
	record.root:SetAttribute(ATTR.OPENED_AT, Workspace:GetServerTimeNow())
	record.root:SetAttribute(ATTR.OPENED_BY, player.UserId)
	record.root:SetAttribute(ATTR.STATE, "Open")
	record.prompt = nil
	prompt:Destroy()
	openedCount += 1
	local definition = definitions[record.cacheId]
	local items = CacheLootRules.Roll(definition, Random.new(seedFor(record.context.poiInstanceId)), level)
	local rootFrame = record.root.CFrame
	local positions = CacheLootRules.ArcPositions(
		#items,
		rootFrame.Position,
		rootFrame.LookVector,
		rootFrame.RightVector,
		CONFIG.SPAWN.ARC_RADIUS_STUDS,
		CONFIG.SPAWN.ARC_DEGREES,
		CONFIG.SPAWN.HEIGHT_STUDS
	)
	for index, item in items do
		schedule(record, (index - 1) * CONFIG.SPAWN.STAGGER_SECONDS, function(): ()
			spawnItem(record, item, positions[index])
		end)
	end
	RunCurrencySystem.AwardParty(definition.starDust)
	opened:Fire(player, record.context.poiId)
end

function LootCacheSystem.Spawn(cacheId: string, socket: BasePart, context: Context): BasePart?
	if not initialized then
		LootCacheSystem.Init()
	end
	if not enabled or not RunState.IsActive() then
		return nil
	end
	local existing = recordsByPOI[context.poiInstanceId]
	if existing then
		return if isPresent(existing) then existing.root else nil
	end
	local definition = definitions[cacheId]
	assert(definition ~= nil, `[LootCacheSystem] Unknown cacheId {cacheId}`)
	local template = templates[definition.templateName]
	assert(template ~= nil, "[LootCacheSystem] Cache template was not validated")
	local clone = template:Clone()
	local root = clone.PrimaryPart :: BasePart
	local anchor = clone:FindFirstChild("PromptAnchor", true) :: Attachment
	local folder, runtime = ensureRuntimeFolder()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { clone, runtime }
	params.RespectCanCollide = true
	local hit = Workspace:Raycast(
		socket.Position + Vector3.new(0, CONFIG.PLACEMENT.GROUND_RAY_UP_STUDS, 0),
		Vector3.new(0, -CONFIG.PLACEMENT.GROUND_RAY_DOWN_STUDS, 0),
		params
	)
	local _, yaw, _ = socket.CFrame:ToOrientation()
	local target = CFrame.new(if hit then hit.Position else socket.Position) * CFrame.Angles(0, yaw, 0)
	clone:PivotTo(target * root.CFrame:ToObjectSpace(clone:GetPivot()))
	clone.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
		end
	end
	root:SetAttribute(ATTR.STATE, "Sealed")
	root:SetAttribute(ATTR.CACHE_ID, cacheId)
	root:SetAttribute("POIInstanceId", context.poiInstanceId)
	root:SetAttribute("SocketName", context.socketName)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = CONFIG.PROMPT.ACTION_TEXT
	prompt.ObjectText = CONFIG.PROMPT.OBJECT_TEXT
	prompt.HoldDuration = CONFIG.PROMPT.HOLD_SECONDS
	prompt.MaxActivationDistance = CONFIG.PROMPT.MAX_DISTANCE_STUDS
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = CONFIG.PROMPT.KEYBOARD_KEY
	prompt.GamepadKeyCode = CONFIG.PROMPT.GAMEPAD_KEY
	prompt.Parent = anchor
	local record: CacheRecord = {
		model = clone,
		root = root,
		promptAnchor = anchor,
		prompt = prompt,
		cacheId = cacheId,
		context = table.clone(context),
		state = "Sealed",
		pending = {},
		connections = {},
	}
	records[root] = record
	recordsByPOI[context.poiInstanceId] = record
	table.insert(
		record.connections,
		prompt.Triggered:Connect(function(player: Player): ()
			open(record, player)
		end)
	)
	table.insert(
		record.connections,
		clone.Destroying:Connect(function(): ()
			release(record)
		end)
	)
	clone.Parent = folder
	CollectionService:AddTag(root, CONFIG.TAG_NAME)
	return root
end

function LootCacheSystem.OnOpened(callback: (Player, string?) -> ()): RBXScriptConnection
	return opened.Event:Connect(callback)
end

-- Where every cache nobody has opened yet stands (the Scanner). Caches exist only once their
-- site's generator level is reached, so this never points past the revealed map.
function LootCacheSystem.GetSealedPositions(): { Vector3 }
	local positions: { Vector3 } = {}
	for _, record in recordsByPOI do
		if record.state == "Sealed" and isPresent(record) then
			table.insert(positions, record.promptAnchor.WorldPosition)
		end
	end
	return positions
end

function LootCacheSystem.GetState(cacheRoot: BasePart): CacheState?
	local record = records[cacheRoot]
	return if record then record.state else nil
end

function LootCacheSystem.GetOpenedCount(): number
	return openedCount
end

-- Studio debug hook only: open the nearest sealed cache through the same validation as the prompt.
-- Studio fast mode, or a dev run the dev panel started (docs/specs/dev-panel.md). Fast mode's
-- timing changes stay on isStudioFastMode(); this is only who may call the Studio helpers.
function LootCacheSystem.StudioOpenNearest(player: Player): (boolean, string)
	if not DevAccess.CanUseDebugHelpers() then
		return false, "StudioOnly"
	end
	local character = player.Character
	local characterRoot = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if characterRoot == nil or not characterRoot:IsA("BasePart") then
		return false, "NoCharacter"
	end
	local nearest: CacheRecord? = nil
	local nearestDistance = math.huge
	for _, record in recordsByPOI do
		if record.state ~= "Sealed" or not isPresent(record) then
			continue
		end
		local distance = (record.promptAnchor.WorldPosition - characterRoot.Position).Magnitude
		if distance < nearestDistance then
			nearest, nearestDistance = record, distance
		end
	end
	if nearest == nil then
		return false, "NoSealedCache"
	end
	open(nearest, player)
	return nearest.state == "Open", if nearest.state == "Open" then nearest.context.poiInstanceId else "Refused"
end

function LootCacheSystem.Init(): ()
	if initialized then
		return
	end
	initialized = true
	enabled = validateTemplates()
	RunState.OnStateChanged(function(state: string): ()
		if state ~= "Active" then
			clearCaches()
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player): ()
		lastTriggerAt[player] = nil
	end)
end

return LootCacheSystem
