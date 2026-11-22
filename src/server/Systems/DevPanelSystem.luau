--!strict

-- The dev panel's server side in the game place (docs/specs/dev-panel.md). Every request is
-- checked here: the sender is on the allowlist, everyone in the server is too (the crew rule), the
-- request shape (DevPanelRules.ReadRequest) and a rate limit. The first accepted command makes the
-- run a dev run, which saves nothing for anyone. Run buttons go through the Studio debug hook's
-- commands, acting on the sender first; the rest are direct calls to the owning systems.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local DevPanelConfig = require(ReplicatedStorage.Shared.Config.DevPanelConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local POICatalog = require(ReplicatedStorage.Shared.Config.POICatalog)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local DevPanelNetwork = require(ReplicatedStorage.Shared.Modules.DevPanelNetwork)
local DevPanelRules = require(ReplicatedStorage.Shared.Modules.DevPanelRules)
local RunModeRules = require(ReplicatedStorage.Shared.Modules.RunModeRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local DevAccess = require(ServerScriptService.ServerShared.DevPanel.DevAccess)
local DevRun = require(ServerScriptService.ServerShared.DevPanel.DevRun)
local CraftingSystem = require(script.Parent.CraftingSystem)
local DayCycle = require(script.Parent.DayCycle)
local EnemySystem = require(script.Parent.EnemySystem)
local HungerSystem = require(script.Parent.HungerSystem)
local Oxygen = require(script.Parent.Oxygen)
local RunOpeningSystem = require(script.Parent.RunOpeningSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local StudioDebugHook = require(script.Parent.StudioDebugHook)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

local DevPanelSystem = {
	-- After StudioDebugHook (120), whose Init starts the run-lifecycle tracking its jobs need.
	Priority = 125,
}

local Action = DevPanelRules.Action
local ResultCode = DevPanelRules.ResultCode
local Packets = DevPanelNetwork.Packets
local ATTRIBUTES = DevPanelConfig.ATTRIBUTES
local REQUESTS = DevPanelConfig.REQUESTS
local ALIENS = DevPanelConfig.ALIENS
local PLAYER = DevPanelConfig.PLAYER
local HOOK = GameConfig.STUDIO_TEST.DEBUG_HOOK
local GROUND_TOOLS: { [string]: any } = GameConfig.GROUND_TOOLS :: any

local initialized = false
local requestStamps: { [Player]: { number } } = {}
local lastSpawnAt: { [Player]: number } = {}
-- Aliens the panel froze, so Unfreeze never releases one another system controls.
local frozenByPanel: { [Model]: boolean } = {}
local inertTemplateNames: { [string]: boolean } = {}
local noFreezeTemplateNames: { [string]: boolean } = {}
local warnedUnlisted: { [number]: boolean } = {}
local actionNames: { [number]: string } = {}
for name, value in Action :: { [string]: number } do
	actionNames[value] = name
end

local function buildContext(): DevPanelRules.Context
	local materials: { [string]: boolean } = {}
	for _, material in CraftingCatalog.GetOrderedMaterials() do
		materials[material.id] = true
	end
	local sites: { [string]: boolean } = {}
	for _, poiId in POICatalog.ORDER do
		sites[poiId] = true
	end
	local campCenter = ShieldGenerator.GetShieldCenter()
	return {
		totalDays = RunModeRules.GetMaxDay(RunState.GetMode()),
		jumpDayMin = DevPanelConfig.RUN.JUMP_DAY_MIN,
		jumpDayMax = DevPanelConfig.RUN.JUMP_DAY_MAX,
		scheduleLength = #GameConfig.RAIDS.SCHEDULE,
		maxFuelUnits = HOOK.MAX_FUEL_UNITS,
		maxSpawnCount = ALIENS.MAX_PER_SPAWN,
		maxMaterialAmount = PLAYER.MATERIAL_STEPS[#PLAYER.MATERIAL_STEPS],
		maxChoiceLength = REQUESTS.MAX_CHOICE_LENGTH,
		repairSeconds = math.min(DevPanelConfig.RUN.REPAIR_SECONDS, HOOK.MAX_REPAIR_SECONDS),
		-- The reveal rings are measured from the camp; the last one is the edge of the map.
		mapCenterX = campCenter.X,
		mapCenterZ = campCenter.Z,
		mapRadius = WorldGeometry.GetRevealRadius(#GameConfig.GENERATOR.LEVELS) + PLAYER.MAP_MARGIN_STUDS,
		maxAbsoluteY = PLAYER.GROUND_RAY_DOWN_STUDS,
		choices = {
			alien = DevPanelRules.ChoiceSet(ALIENS.TYPES),
			item = DevPanelRules.ChoiceSet(PLAYER.ITEMS),
			site = sites,
			material = materials,
		},
	}
end

local function sendResult(player: Player, requestId: number, code: number, detail: string)
	if player.Parent ~= Players then
		return
	end
	Packets.DevResult.sendTo({
		requestId = requestId,
		code = code,
		detail = string.sub(detail, 1, 120),
	}, player)
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function groundRaycastParams(): RaycastParams
	local excluded: { Instance } = {}
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(excluded, runtime)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(excluded, other.Character)
		end
	end
	for _, enemy in CollectionService:GetTagged(GameConfig.ENEMIES.TAG_NAME) do
		table.insert(excluded, enemy)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	params.RespectCanCollide = true
	return params
end

-- The ground under `position`: first from just above it, so a point under a roof or in the Lava
-- Tube stays there; then, over a hole, from high above. Nil when neither ray finds ground.
local function findGround(position: Vector3, params: RaycastParams): Vector3?
	local down = Vector3.new(0, -(PLAYER.GROUND_RAY_LIFT_STUDS + PLAYER.GROUND_RAY_DOWN_STUDS), 0)
	local near = Workspace:Raycast(position + Vector3.yAxis * PLAYER.GROUND_RAY_LIFT_STUDS, down, params)
	if near ~= nil then
		return near.Position
	end
	local high = Workspace:Raycast(
		position + Vector3.yAxis * PLAYER.GROUND_RAY_UP_STUDS,
		Vector3.new(0, -(PLAYER.GROUND_RAY_UP_STUDS + PLAYER.GROUND_RAY_DOWN_STUDS), 0),
		params
	)
	return if high then high.Position else nil
end

local function teleport(player: Player, cframe: CFrame): (boolean, string)
	local character = player.Character
	if character == nil or getRoot(player) == nil then
		return false, "NoCharacter"
	end
	local root = getRoot(player)
	if root ~= nil then
		root.AssemblyLinearVelocity = Vector3.zero
	end
	character:PivotTo(cframe)
	return true, `At:{math.floor(cframe.Position.X)},{math.floor(cframe.Position.Y)},{math.floor(cframe.Position.Z)}`
end

local function isPanelAlien(model: Instance): boolean
	return model:IsA("Model") and not inertTemplateNames[model.Name] and EnemySystem.IsAlive(model :: Model)
end

local function canFreeze(model: Model): boolean
	return not noFreezeTemplateNames[model.Name]
end

local function pruneFrozen()
	for model in frozenByPanel do
		if model.Parent == nil or not EnemySystem.IsAlive(model) then
			frozenByPanel[model] = nil
		end
	end
end

local function countSpawnedAlive(): number
	local count = 0
	for _, model in CollectionService:GetTagged(GameConfig.ENEMIES.TAG_NAME) do
		if model:GetAttribute(ATTRIBUTES.SPAWNED_ENEMY) == true and isPanelAlien(model) then
			count += 1
		end
	end
	return count
end

local function spawnAliens(parsed: DevPanelRules.Parsed): (boolean, string)
	local count = parsed.number :: number
	local alive = countSpawnedAlive()
	if alive + count > ALIENS.MAX_ALIVE then
		return false, `SpawnCap:{alive}/{ALIENS.MAX_ALIVE}`
	end
	local center = parsed.position :: Vector3
	local params = groundRaycastParams()
	local spawned = 0
	local frozenCount = 0
	for _, offset in DevPanelRules.SpreadOffsets(count, ALIENS.SPREAD_STUDS) do
		-- An alien over a hole is skipped rather than dropped below the map.
		local ground = findGround(center + Vector3.new(offset.x, 0, offset.z), params)
		local model = if ground
			then EnemySystem.Spawn(parsed.choice :: string, CFrame.new(ground + Vector3.yAxis * 3), {
				sourceId = "DevPanel",
			})
			else nil
		if model ~= nil then
			model:SetAttribute(ATTRIBUTES.SPAWNED_ENEMY, true)
			if parsed.flag and canFreeze(model) and EnemySystem.SetExternalControl(model, true) then
				frozenByPanel[model] = true
				frozenCount += 1
			end
			spawned += 1
		end
	end
	if spawned == 0 then
		return false, "SpawnRefused:NoGround"
	end
	return true, `Spawned={spawned}:{parsed.choice}{if frozenCount > 0 then `:Frozen={frozenCount}` else ""}`
end

local function setAliensFrozen(frozen: boolean): (boolean, string)
	pruneFrozen()
	local changed = 0
	for _, model in CollectionService:GetTagged(GameConfig.ENEMIES.TAG_NAME) do
		if not isPanelAlien(model) or not canFreeze(model :: Model) then
			continue
		end
		local alien = model :: Model
		if frozen then
			-- Leave aliens another system is already steering (cutscenes, landings) alone.
			if not EnemySystem.IsExternallyControlled(alien) and EnemySystem.SetExternalControl(alien, true) then
				frozenByPanel[alien] = true
				changed += 1
			end
		elseif frozenByPanel[alien] then
			frozenByPanel[alien] = nil
			if EnemySystem.SetExternalControl(alien, false) then
				changed += 1
			end
		end
	end
	return true, `{if frozen then "Frozen" else "Unfrozen"}={changed}`
end

local function clearAliens(): (boolean, string)
	local models: { Model } = {}
	for _, model in CollectionService:GetTagged(GameConfig.ENEMIES.TAG_NAME) do
		if isPanelAlien(model) then
			table.insert(models, model :: Model)
		end
	end
	-- RaidDirector clears its own aliens the same way; a destroyed model leaves the raid's count.
	for _, model in models do
		frozenByPanel[model] = nil
		model:Destroy()
	end
	pruneFrozen()
	return true, `Cleared={#models}`
end

local function heal(player: Player): (boolean, string)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid == nil or humanoid.Health <= 0 then
		return false, "NotAlive"
	end
	humanoid.Health = humanoid.MaxHealth
	Oxygen.Refill(player)
	HungerSystem.RestoreHunger(player, GameConfig.HUNGER.MAX)
	return true, "Healed"
end

local function giveItem(player: Player, itemType: string): (boolean, string)
	local root = getRoot(player)
	if root == nil then
		return false, "NoCharacter"
	end
	local look = root.CFrame.LookVector
	local flatLook = Vector3.new(look.X, 0, look.Z)
	local forward = if flatLook.Magnitude > 1e-3 then flatLook.Unit else Vector3.zAxis
	local position = root.Position + forward * PLAYER.ITEM_DROP_FORWARD_STUDS
	local item = if GROUND_TOOLS[itemType] ~= nil
		then WorldItemSystem.SpawnLoadoutPickup(itemType, position, player)
		else WorldItemSystem.SpawnItem(itemType, position, player)
	if item == nil then
		return false, `ItemRefused:{itemType}`
	end
	return true, `Gave={itemType}`
end

local function runDirect(player: Player, parsed: DevPanelRules.Parsed): (boolean, string)
	local action = parsed.action
	if action == Action.HoldDay then
		if StudioDebugHook.IsBusy() then
			return false, "Busy:WaitForTheLastCommand"
		end
		if not DayCycle.SetDevHold(parsed.flag) then
			return false, "DayHoldRefused"
		end
		return true, if parsed.flag then "DayHeld" else "DayReleased"
	elseif action == Action.SpawnAliens then
		return spawnAliens(parsed)
	elseif action == Action.FreezeAliens then
		return setAliensFrozen(true)
	elseif action == Action.UnfreezeAliens then
		return setAliensFrozen(false)
	elseif action == Action.ClearAliens then
		return clearAliens()
	elseif action == Action.GodMode then
		player:SetAttribute(ATTRIBUTES.GOD_MODE, if parsed.flag then true else nil)
		if parsed.flag then
			heal(player)
		end
		return true, if parsed.flag then "GodModeOn" else "GodModeOff"
	elseif action == Action.Heal then
		return heal(player)
	elseif action == Action.TeleportCamp then
		local cframe = RunOpeningSystem.GetRecoveryCFrame(player.Character)
		if cframe == nil then
			return false, "NoCampSpot"
		end
		return teleport(player, cframe)
	elseif action == Action.TeleportTo then
		local target = parsed.position :: Vector3
		local ground = findGround(target, groundRaycastParams())
		if ground == nil then
			return false, "NoGroundThere"
		end
		local root = getRoot(player)
		local look = if root then root.CFrame.LookVector else Vector3.zAxis
		local stand = ground + Vector3.yAxis * PLAYER.TELEPORT_LIFT_STUDS
		local flat = Vector3.new(look.X, 0, look.Z)
		return teleport(
			player,
			if flat.Magnitude > 1e-3 then CFrame.lookAt(stand, stand + flat.Unit) else CFrame.new(stand)
		)
	elseif action == Action.GiveItem then
		return giveItem(player, parsed.choice :: string)
	elseif action == Action.AddMaterial then
		local added = CraftingSystem.AddMaterial(player, parsed.choice :: string, parsed.number :: number)
		if not added then
			return false, "MaterialRefused"
		end
		return true, `Added={parsed.number}:{parsed.choice}`
	end
	return false, "UnknownAction"
end

-- Runs one hook command and reports its outcome. `onAccepted` runs once the hook accepted it;
-- `andThen` runs after a success (the Burrower ambush's second step).
local function runHook(player: Player, requestId: number, raw: string, andThen: (() -> ())?, onAccepted: (() -> ())?)
	-- A job that never yields finishes inside SubmitCommand; then no "Running" follows its result.
	local finished = false
	local accepted, reason = StudioDebugHook.SubmitCommand(raw, player, function(ok: boolean, detail: string)
		finished = true
		if ok and andThen ~= nil then
			andThen()
			return
		end
		sendResult(player, requestId, if ok then ResultCode.Done else ResultCode.Failed, detail)
	end)
	if not accepted then
		sendResult(player, requestId, if reason == "Busy" then ResultCode.Busy else ResultCode.Refused, reason)
		return
	end
	if onAccepted ~= nil then
		onAccepted()
	end
	if not finished then
		sendResult(player, requestId, ResultCode.Running, raw)
	end
end

local function handle(player: Player, parsed: DevPanelRules.Parsed, context: DevPanelRules.Context)
	local requestId = parsed.requestId
	local action = parsed.action
	if action == Action.BurrowerAmbush then
		runHook(player, requestId, "OccupyNearestRock", function()
			runHook(player, requestId, "TriggerBurrower")
		end)
		return
	end
	local raw = DevPanelRules.BuildHookCommand(parsed, context)
	if raw ~= nil then
		-- A day change can't finish while the day is held: once the hook accepts it, the hold ends
		-- and the boundary it set lands at once.
		local releaseHold = if (action == Action.EndDay or action == Action.JumpToDay) and DayCycle.IsDevHeld()
			then function()
				DayCycle.SetDevHold(false)
			end
			else nil
		runHook(player, requestId, raw, nil, releaseHold)
		return
	end
	local ok, result, detail = pcall(runDirect, player, parsed)
	if not ok then
		warn(`[DevPanelSystem] {actionNames[action]} failed: {result}`)
		sendResult(player, requestId, ResultCode.Failed, "Error")
		return
	end
	sendResult(player, requestId, if result then ResultCode.Done else ResultCode.Refused, detail :: string)
end

local function onCommand(request: any, player: Player?)
	if player == nil or player.Parent ~= Players or type(request) ~= "table" then
		return
	end
	-- Unlisted senders get no reply at all: nothing tells a probe the remote does anything.
	if not DevAccess.IsAllowed(player) then
		if not warnedUnlisted[player.UserId] then
			warnedUnlisted[player.UserId] = true
			warn(`[DevPanelSystem] Refused requests from unlisted UserId {player.UserId}`)
		end
		return
	end
	local stamps = requestStamps[player]
	if stamps == nil then
		stamps = {}
		requestStamps[player] = stamps
	end
	local requestId = if type(request.requestId) == "number" then request.requestId else 0
	if not DevPanelRules.TakeRequestSlot(stamps :: { number }, os.clock(), REQUESTS.PER_SECOND) then
		sendResult(player, requestId, ResultCode.RateLimited, "TooFast")
		return
	end
	local context = buildContext()
	local parsed, reason = DevPanelRules.ReadRequest(request, context)
	if parsed == nil then
		sendResult(player, requestId, ResultCode.Invalid, reason or "Invalid")
		return
	end
	if not RunState.IsActive() then
		sendResult(player, parsed.requestId, ResultCode.Refused, "RunNotActive")
		return
	end
	local roster = RunState.GetOriginalCrewUserIds()
	for _, userId in RunState.GetParticipantUserIds() do
		table.insert(roster, userId)
	end
	if not DevAccess.IsCrewAllowed(roster) then
		sendResult(player, parsed.requestId, ResultCode.CrewNotAllowed, "NotEveryoneHereIsOnTheDevList")
		return
	end
	if parsed.action == Action.SpawnAliens then
		local now = os.clock()
		if now - (lastSpawnAt[player] or -math.huge) < REQUESTS.SPAWN_COOLDOWN_SECONDS then
			sendResult(player, parsed.requestId, ResultCode.RateLimited, "SpawnCooldown")
			return
		end
		lastSpawnAt[player] = now
	end
	local name = actionNames[parsed.action] or tostring(parsed.action)
	print(`[DevPanelSystem] UserId {player.UserId}: {name}`)
	-- Marked before anything runs: this is what lets the Studio helpers run outside Studio.
	DevRun.Mark(name, player.UserId)
	handle(player, parsed, context)
end

function DevPanelSystem.Init()
	if initialized then
		return
	end
	initialized = true
	for _, definition in GameConfig.ENEMIES :: any do
		if type(definition) == "table" and definition.inert == true and type(definition.templateName) == "string" then
			inertTemplateNames[definition.templateName] = true
		end
	end
	for _, enemyType in ALIENS.NO_FREEZE do
		local definition = (GameConfig.ENEMIES :: any)[enemyType]
		if type(definition) == "table" and type(definition.templateName) == "string" then
			noFreezeTemplateNames[definition.templateName] = true
		end
	end
	DevAccess.Start()
	Packets.DevCommand.listen(onCommand)
	Players.PlayerRemoving:Connect(function(player: Player)
		requestStamps[player] = nil
		lastSpawnAt[player] = nil
	end)
end

return DevPanelSystem
