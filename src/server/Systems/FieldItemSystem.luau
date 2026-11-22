--!strict

-- Flare, Med Gel and Scanner (docs/specs/exploration-content.md, phase 1). The Flare and Med Gel
-- are ordinary storable world items, carried and kept in the bracelet like the battery; the client
-- asks to Use one through the existing world-item Use request, which WorldItemSystem hands here.
-- The Scanner is a held hotbar tool (docs/specs/playtest-2026-11-22-features.md, part 3):
-- HeldToolSystem calls TryScan after its own checks.
--
-- Everything from the client is hostile: the item, its revision and the Flare's aim point.
-- WorldItemSystem.CanUseNearbyWorldItem proves the sender may act, owns or may take the item,
-- and holds it or stands beside it; FieldItemRules decides the rest. An item is spent only
-- after every check passes, and before its effect starts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FieldItemRules = require(ReplicatedStorage.Shared.Modules.FieldItemRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local FieldNotice = require(script.Parent.Parent.Modules.FieldNotice)
local EnemySystem = require(script.Parent.EnemySystem)
local LootCacheSystem = require(script.Parent.LootCacheSystem)
local RescueSystem = require(script.Parent.RescueSystem)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type Heal = { remaining: number }

local CONFIG = GameConfig.FIELD_ITEMS
local FLARE = CONFIG.FLARE
local MED_GEL = CONFIG.MED_GEL
local SCANNER = CONFIG.SCANNER
local DragReason = Network.DragReason
local RUNTIME_FOLDER_NAME = "Runtime"

local FieldItemSystem = {
	-- After WorldItemSystem (30), whose Use request it takes.
	Priority = 47,
}

local lastThrowAt: { [Player]: number } = {}
local flaresAlive: { [Player]: number } = {}
local healsByPlayer: { [Player]: Heal } = {}
local lastScanAt: { [Player]: number } = {}
local flareFolder: Folder? = nil
local initialized = false

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function getLivingHumanoid(player: Player): Humanoid?
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	return if humanoid ~= nil and humanoid.Health > 0 then humanoid else nil
end

-- Flare ----------------------------------------------------------------------------------

local function ensureFlareFolder(): Folder
	local existing = flareFolder
	if existing ~= nil and existing.Parent ~= nil then
		return existing
	end
	local runtime = Workspace:FindFirstChild(RUNTIME_FOLDER_NAME)
	local parent: Instance = if runtime then runtime else Workspace
	local found = parent:FindFirstChild(FLARE.RUNTIME_FOLDER_NAME)
	local folder: Folder
	if found and found:IsA("Folder") then
		folder = found
	else
		folder = Instance.new("Folder")
		folder.Name = FLARE.RUNTIME_FOLDER_NAME
		folder.Parent = parent
	end
	flareFolder = folder
	return folder
end

local function releaseFlare(owner: Player, part: BasePart): ()
	-- The attribute makes the release happen once, however the flare went away.
	if part:GetAttribute(FLARE.OWNER_ATTRIBUTE_NAME) == nil then
		return
	end
	part:SetAttribute(FLARE.OWNER_ATTRIBUTE_NAME, nil)
	local alive = flaresAlive[owner]
	if alive ~= nil and alive > 1 then
		flaresAlive[owner] = alive - 1
	else
		flaresAlive[owner] = nil
	end
end

-- The flight is resolved on the server: a ray along the validated direction (a wall stops it
-- short), then a ray down to the ground. The light is a plain anchored part moved by one tween;
-- nothing here runs per frame.
local function launchFlare(owner: Player, origin: Vector3, direction: Vector3, distance: number): ()
	local folder = ensureFlareFolder()
	local filter: { Instance } = { folder, WorldItemSystem.GetWorldItemsContainer() }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(filter, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = filter
	params.RespectCanCollide = true

	local target = origin + direction * distance
	local wall = Workspace:Raycast(origin, direction * distance, params)
	if wall then
		target = wall.Position - direction * math.min(FLARE.WALL_BACKOFF_STUDS, wall.Distance)
	end
	local ground = Workspace:Raycast(
		target + Vector3.yAxis * FLARE.GROUND_RAY_UP_STUDS,
		-Vector3.yAxis * (FLARE.GROUND_RAY_UP_STUDS + FLARE.GROUND_RAY_DOWN_STUDS),
		params
	)
	local landing = if ground then ground.Position + Vector3.yAxis * FLARE.REST_HEIGHT_STUDS else target

	local part = Instance.new("Part")
	part.Name = FLARE.PART_NAME
	part.Size = FLARE.PART_SIZE
	part.Color = FLARE.PART_COLOR
	part.Material = Enum.Material.Neon
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CFrame = CFrame.new(origin)
	part:SetAttribute(FLARE.OWNER_ATTRIBUTE_NAME, owner.UserId)
	part:SetAttribute(FLARE.LANDED_ATTRIBUTE_NAME, false)
	local light = Instance.new("PointLight")
	light.Color = FLARE.LIGHT_COLOR
	light.Brightness = FLARE.LIGHT_BRIGHTNESS
	light.Range = FLARE.LIGHT_RANGE_STUDS
	light.Shadows = false
	light.Parent = part
	part.Parent = folder
	flaresAlive[owner] = (flaresAlive[owner] or 0) + 1
	part.Destroying:Connect(function(): ()
		releaseFlare(owner, part)
	end)

	local flightSeconds = FieldItemRules.GetFlareFlightSeconds((landing - origin).Magnitude)
	TweenService:Create(part, TweenInfo.new(flightSeconds, Enum.EasingStyle.Linear), { CFrame = CFrame.new(landing) })
		:Play()
	task.delay(flightSeconds, function(): ()
		if part.Parent == nil or not RunState.IsActive() then
			return
		end
		part.CFrame = CFrame.new(landing)
		part:SetAttribute(FLARE.LANDED_ATTRIBUTE_NAME, true)
		EnemySystem.StunInRadius(landing, FLARE.STUN_RADIUS_STUDS, FLARE.STUN_SECONDS)
	end)
	task.delay(flightSeconds + FLARE.LIFETIME_SECONDS, function(): ()
		if part.Parent ~= nil then
			part:Destroy()
		end
	end)
end

local function useFlare(player: Player, item: BasePart, revision: number, aim: Vector3?): number
	local root = getRoot(player)
	if root == nil then
		return DragReason.NotAlive
	end
	local origin = root.Position + Vector3.yAxis * FLARE.ORIGIN_HEIGHT_STUDS
	local now = os.clock()
	local throw = FieldItemRules.ResolveFlareThrow({
		-- Only a flare this player is carrying can be thrown.
		held = WorldItemSystem.CanUseNearbyWorldItem(player, item, FLARE.ITEM_TYPE, revision, true),
		now = now,
		lastThrowAt = lastThrowAt[player],
		aliveCount = flaresAlive[player] or 0,
		origin = origin,
		aim = if typeof(aim) == "Vector3" then aim else nil,
	})
	local direction = throw.direction
	if not throw.ok or direction == nil then
		local message = FieldItemRules.GetFlareMessage(throw.reason)
		if message == nil then
			return DragReason.Invalid
		end
		FieldNotice.Send(player, message)
		return DragReason.None
	end
	if WorldItemSystem.ConsumeNearbyWorldItem(player, item, FLARE.ITEM_TYPE, revision) == nil then
		return DragReason.Invalid
	end
	lastThrowAt[player] = now
	launchFlare(player, origin, direction, throw.distance)
	return DragReason.None
end

-- Med Gel --------------------------------------------------------------------------------

local function endHeal(player: Player): ()
	if healsByPlayer[player] ~= nil then
		healsByPlayer[player] = nil
		player:SetAttribute(MED_GEL.HEALING_ATTRIBUTE_NAME, false)
	end
end

local function useMedGel(player: Player, item: BasePart, revision: number): number
	if not WorldItemSystem.CanUseNearbyWorldItem(player, item, MED_GEL.ITEM_TYPE, revision, false) then
		return DragReason.Invalid
	end
	local humanoid = getLivingHumanoid(player)
	if humanoid == nil then
		return DragReason.NotAlive
	end
	local allowed: boolean, reason: FieldItemRules.MedGelReason =
		FieldItemRules.CanUseMedGel(humanoid.Health, humanoid.MaxHealth, healsByPlayer[player] ~= nil)
	if not allowed then
		local message = FieldItemRules.GetMedGelMessage(reason)
		if message == nil then
			return DragReason.NotAlive
		end
		FieldNotice.Send(player, message)
		return DragReason.None
	end
	if WorldItemSystem.ConsumeNearbyWorldItem(player, item, MED_GEL.ITEM_TYPE, revision) == nil then
		return DragReason.Invalid
	end
	healsByPlayer[player] = { remaining = MED_GEL.HEAL_AMOUNT }
	player:SetAttribute(MED_GEL.HEALING_ATTRIBUTE_NAME, true)
	local applied = FieldItemRules.GetMedGelMessage("None")
	if applied ~= nil then
		FieldNotice.Send(player, applied)
	end
	return DragReason.None
end

-- One heal tick for everyone with a gel running. A dead or missing character loses the rest.
local function tickHeals(): ()
	for player, heal in healsByPlayer do
		local humanoid = getLivingHumanoid(player)
		if humanoid == nil or not RunState.IsPlayerAliveInRun(player) then
			endHeal(player)
			continue
		end
		local health, remaining, finished =
			FieldItemRules.StepMedGel(humanoid.Health, humanoid.MaxHealth, heal.remaining)
		humanoid.Health = health
		heal.remaining = remaining
		if finished then
			endHeal(player)
		end
	end
end

-- Scanner --------------------------------------------------------------------------------

local function clearPing(player: Player): ()
	player:SetAttribute(SCANNER.EXPIRES_AT_ATTRIBUTE_NAME, 0)
end

-- One scan with the held Scanner. HeldToolSystem has already checked the sender may act, is
-- holding a Scanner and isn't carrying anything. Reusable, with a per-player recharge; a scan
-- that finds nothing costs no recharge. Returns whether a target was found.
function FieldItemSystem.TryScan(player: Player): boolean
	local root = getRoot(player)
	if root == nil or not RunState.IsActive() or not RunState.IsPlayerAliveInRun(player) then
		return false
	end
	local now = os.clock()
	local ready, secondsLeft = FieldItemRules.CanScan(now, lastScanAt[player])
	if not ready then
		FieldNotice.Send(player, FieldItemRules.GetScanCooldownNotice(secondsLeft))
		return false
	end
	local target = FieldItemRules.ChooseScanTarget(
		root.Position,
		LootCacheSystem.GetSealedPositions(),
		RescueSystem.GetStrandedPositions()
	)
	FieldNotice.Send(player, FieldItemRules.GetScanNotice(target))
	if target == nil then
		-- Nothing to point at costs no recharge.
		return false
	end
	lastScanAt[player] = now
	local serverNow = Workspace:GetServerTimeNow()
	player:SetAttribute(SCANNER.KIND_ATTRIBUTE_NAME, target.kind)
	player:SetAttribute(SCANNER.POSITION_ATTRIBUTE_NAME, target.position)
	player:SetAttribute(SCANNER.EXPIRES_AT_ATTRIBUTE_NAME, serverNow + SCANNER.PING_SECONDS)
	player:SetAttribute(SCANNER.READY_AT_ATTRIBUTE_NAME, serverNow + SCANNER.COOLDOWN_SECONDS)
	return true
end

-- Request ---------------------------------------------------------------------------------

-- WorldItemSystem's field-item handler. Returns whether the item is a field item at all, and
-- the DragReason to report (None after a use, or after a refusal that sent its own notice).
local function handleUse(player: Player, item: BasePart, revision: number, aim: Vector3?): (boolean, number)
	local kind = FieldItemRules.GetKind(WorldItemSystem.GetItemType(item))
	if kind == nil then
		return false, DragReason.None
	end
	if player.Parent ~= Players or not RunState.IsActive() or not RunState.IsPlayerAliveInRun(player) then
		return true, DragReason.NotAlive
	end
	if kind == "Flare" then
		return true, useFlare(player, item, revision, aim)
	end
	return true, useMedGel(player, item, revision)
end

local function clearPlayer(player: Player): ()
	lastThrowAt[player] = nil
	flaresAlive[player] = nil
	healsByPlayer[player] = nil
	lastScanAt[player] = nil
	if player.Parent == Players then
		player:SetAttribute(SCANNER.READY_AT_ATTRIBUTE_NAME, 0)
	end
end

local function bindPlayer(player: Player): ()
	player:SetAttribute(MED_GEL.HEALING_ATTRIBUTE_NAME, false)
	player:SetAttribute(SCANNER.READY_AT_ATTRIBUTE_NAME, 0)
	clearPing(player)
	-- PlayerLifeSystem's alive flag turns false on every death path: the heal and the ping go.
	player:GetAttributeChangedSignal("IsAlive"):Connect(function(): ()
		if player:GetAttribute("IsAlive") ~= true then
			endHeal(player)
			clearPing(player)
		end
	end)
end

function FieldItemSystem.IsHealing(player: Player): boolean
	return healsByPlayer[player] ~= nil
end

function FieldItemSystem.Init(): ()
	if initialized then
		return
	end
	initialized = true
	if not WorldItemSystem.RegisterFieldItemHandler(handleUse) then
		error("[FieldItemSystem] World-item field-item handler was already registered", 2)
	end
	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(clearPlayer)
	for _, player in Players:GetPlayers() do
		bindPlayer(player)
	end
	RunState.OnStateChanged(function(nextState: string): ()
		if nextState == "Active" then
			return
		end
		-- The run is over: burning flares, heals, pings and cooldowns all end with it.
		local folder = flareFolder
		if folder ~= nil then
			folder:ClearAllChildren()
		end
		for _, player in Players:GetPlayers() do
			endHeal(player)
			clearPing(player)
			clearPlayer(player)
		end
	end)
end

function FieldItemSystem.Start(): ()
	-- A low-rate loop, not a RunService callback: it only does work while a gel is healing.
	while true do
		task.wait(MED_GEL.TICK_SECONDS)
		if next(healsByPlayer) ~= nil then
			tickHeals()
		end
	end
end

return FieldItemSystem
