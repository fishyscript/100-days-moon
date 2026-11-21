--!strict

-- The Alien Nest's fight (docs/specs/exploration-phase-2.md, "The Alien Nest"; numbers in NestConfig,
-- pure rules in NestRules, the site and its sockets in ExplorationPhase2Config.NEST).
--
-- One Nest per run, in the level-4 ring, only with ExplorationPhase2Config.SITES_ENABLED; with no
-- Nest in the world nothing here runs. Once the site's level is reached and a living run player
-- comes within its activation radius, the core (the inert NestCore enemy) appears at the Core socket
-- and a Rifle Alien stands guard at Guard_03. Two Burrowers wait buried at Guard_01/02 and wake
-- (BurrowerSystem.SpawnGuard) when a player comes within WAKE_RADIUS_STUDS of the core. Each Nest
-- alien killed calls in one more, landing at a drop socket with the raid landing effect
-- (NestArrival), until the core dies or the crew's total has landed; at most BUDGET are alive at
-- once. When the core dies, the site's Crimson cache is released, every occupied rock goes quiet
-- (BurrowerSystem.SetNestAlive(false)), the next recurring raid is a tier lighter
-- (RaidDirector.GrantRaidRelief) and the crew gets a notice. Everything resets with the run state.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local NestRules = require(ReplicatedStorage.Shared.Modules.NestRules)
local FieldNotice = require(script.Parent.Parent.Modules.FieldNotice)
local NestArrival = require(script.Parent.Parent.Modules.NestArrival)
local RunEventLog = require(script.Parent.Parent.Modules.RunEventLog)
local BurrowerSystem = require(script.Parent.BurrowerSystem)
local DayCycle = require(script.Parent.DayCycle)
local EnemySystem = require(script.Parent.EnemySystem)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local POILootSystem = require(script.Parent.POILootSystem)
local RaidDirector = require(script.Parent.RaidDirector)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type Site = {
	model: Model,
	instanceId: string,
	sourceId: string,
	requiredLevel: number,
	placementRoot: BasePart,
	activationRadius: number,
	core: BasePart,
	burrowerGuards: { BasePart },
	rifleGuard: BasePart,
	drops: { BasePart },
}

local CONFIG = GameConfig.NEST
local SOCKETS = CONFIG.SOCKETS
local REINFORCEMENTS = CONFIG.REINFORCEMENTS
local ARRIVAL = CONFIG.ARRIVAL
local MAP = GameConfig.MAP_GENERATION
local CONTENT = MAP.CONTENT
local POIS: any = GameConfig.POIS
local NEST_POI_ID = GameConfig.EXPLORATION_PHASE_2.NEST.POI_ID

local NestSystem = {
	Priority = 94,
}

local initialized = false
local site: Site? = nil
local random = Random.new()

-- Per run; resetRun clears all of it on every run state change. runToken stops delayed landings and
-- death handlers from an earlier run.
local runToken = 0
local activated = false
local coreModel: Model? = nil
local coreDead = false
local coreSpawnWarned = false
local riflePending = true
local guardsWoken = false
-- Burrower guard posts woken but not yet up (no room yet); cleared when the core dies.
local pendingGuardSockets: { BasePart } = {}
-- The Nest's living aliens: the guards and the reinforcements (not the core).
local aliens: { [Model]: boolean } = {}
local reinforcementTotal = 0
local landed = 0
-- Called in and not landed yet.
local pending = 0
-- Landings published and falling (counted against the budget until they spawn).
local inbound = 0
local dropSerial = 0
local nextArrivalAt = 0
local scanWarned = false
-- The player the last core hit set the Nest's aliens on, until chaseUntil (os.clock()).
local chaseTarget: Player? = nil
local chaseUntil = -math.huge

local function getSocket(gameplay: Instance, name: string): BasePart
	local socket = gameplay:FindFirstChild(name)
	if socket == nil or not socket:IsA("BasePart") then
		error(`[NestSystem] Missing socket {gameplay:GetFullName()}.{name}`, 3)
	end
	return socket
end

-- The world's Nest, if the sites flag put one there (one per run; the lowest instance id otherwise).
local function bindSite()
	local gameMap = Workspace:FindFirstChild("GameMap")
	local generated = if gameMap then gameMap:FindFirstChild(MAP.RUNTIME_FOLDER_NAME) else nil
	local folder = if generated then generated:FindFirstChild(MAP.POI_RUNTIME_FOLDER_NAME) else nil
	if folder == nil then
		return
	end
	local chosen: Model? = nil
	local chosenId = ""
	for _, child in folder:GetChildren() do
		local instanceId = child:GetAttribute("POIInstanceId")
		if
			child:IsA("Model")
			and child:GetAttribute("POIId") == NEST_POI_ID
			and type(instanceId) == "string"
			and (chosen == nil or instanceId < chosenId)
		then
			chosen = child
			chosenId = instanceId
		end
	end
	local model = chosen
	if model == nil then
		return
	end
	local requiredLevel = model:GetAttribute("RequiredGeneratorLevel")
	local profileId = model:GetAttribute("ContentProfileId")
	local profile = if type(profileId) == "string" then POIS.CONTENT_PROFILES[profileId] else nil
	if type(requiredLevel) ~= "number" or type(profile) ~= "table" then
		error(`[NestSystem] Invalid runtime attributes on {model:GetFullName()}`, 2)
	end
	local activationRadius = profile.encounterActivationRadiusStuds or CONTENT.DEFAULT_ENCOUNTER_ACTIVATION_RADIUS_STUDS
	local placementRoot = model:FindFirstChild(MAP.ASSETS.PLACEMENT_ROOT_NAME)
	local sockets = model:FindFirstChild(MAP.ASSETS.SOCKETS_FOLDER_NAME)
	local gameplay = if sockets then sockets:FindFirstChild(SOCKETS.FOLDER) else nil
	if placementRoot == nil or not placementRoot:IsA("BasePart") or gameplay == nil then
		error(`[NestSystem] {model:GetFullName()} needs its PlacementRoot and Sockets.{SOCKETS.FOLDER}`, 2)
	end
	local burrowerGuards: { BasePart } = {}
	for _, name in SOCKETS.BURROWER_GUARDS do
		table.insert(burrowerGuards, getSocket(gameplay, name))
	end
	local drops: { BasePart } = {}
	for _, name in SOCKETS.DROPS do
		table.insert(drops, getSocket(gameplay, name))
	end
	site = {
		model = model,
		instanceId = chosenId,
		sourceId = `{CONFIG.SOURCE_ID_PREFIX}/{chosenId}`,
		requiredLevel = requiredLevel,
		placementRoot = placementRoot,
		activationRadius = activationRadius,
		core = getSocket(gameplay, SOCKETS.CORE),
		burrowerGuards = burrowerGuards,
		rifleGuard = getSocket(gameplay, SOCKETS.RIFLE_GUARD),
		drops = drops,
	}
end

local function resetRun()
	runToken += 1
	activated = false
	coreModel = nil
	coreDead = false
	coreSpawnWarned = false
	riflePending = true
	guardsWoken = false
	table.clear(pendingGuardSockets)
	table.clear(aliens)
	reinforcementTotal = 0
	landed = 0
	pending = 0
	inbound = 0
	dropSerial = 0
	nextArrivalAt = 0
	scanWarned = false
	chaseTarget = nil
	chaseUntil = -math.huge
end

-- The site's encounter gate, as POIEncounterSystem's: an active run past the minimum day, with the
-- site's generator level reached and its band ready. Nil when open, else why not (Studio status).
local function getClosedReason(current: Site): string?
	if not RunState.IsActive() then
		return "RunNotActive"
	elseif DayCycle.GetCurrentDay() < CONTENT.ENCOUNTER_MINIMUM_DAY then
		return `Day={DayCycle.GetCurrentDay()}/{CONTENT.ENCOUNTER_MINIMUM_DAY}`
	elseif ShieldGenerator.GetLevel() < current.requiredLevel then
		return `Level={ShieldGenerator.GetLevel()}/{current.requiredLevel}`
	elseif not MapGenerationSystem.IsLevelReady(current.requiredLevel) then
		return "BandNotReady"
	end
	return nil
end

local function nearestPlayerDistance(position: Vector3): number?
	local best: number? = nil
	for _, player in Players:GetPlayers() do
		if RunState.IsPlayerAliveInRun(player) then
			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if root and root:IsA("BasePart") then
				local distance = (root.Position - position).Magnitude
				if best == nil or distance < (best :: number) then
					best = distance
				end
			end
		end
	end
	return best
end

local function countLiving(): number
	local count = 0
	for model in aliens do
		if EnemySystem.IsAlive(model) then
			count += 1
		end
	end
	return count
end

local function hasRoom(): boolean
	return NestRules.HasRoom(countLiving() + inbound, CONFIG.BUDGET, EnemySystem.HasLivingCapacity(1))
end

-- Facing out from the core, toward where the crew comes from.
local function facingOut(socket: BasePart, center: Vector3): CFrame
	local position = socket.Position
	local away = Vector3.new(position.X - center.X, 0, position.Z - center.Z)
	return if away.Magnitude > 1e-3 then CFrame.lookAt(position, position + away.Unit) else socket.CFrame
end

-- An alien at a socket, as POI guards spawn (never sent at the generator). Nil when there was no
-- room or the spawn failed.
local function spawnAlien(current: Site, enemyType: string, cframe: CFrame): Model?
	local spawned: Model? = nil
	local ok, failure = xpcall(function()
		spawned = EnemySystem.Spawn(enemyType, cframe, {
			canTargetShield = false,
			sourceId = current.sourceId,
		})
	end, debug.traceback)
	if not ok then
		warn(`[NestSystem] Failed to spawn {enemyType}:\n{tostring(failure)}`)
	end
	return spawned
end

local onAlienDied: (token: number) -> ()

-- A Nest alien that comes up during a core hit's chase joins it for the time left.
local function joinChase(model: Model)
	local target = chaseTarget
	local left = NestRules.ChaseSecondsLeft(chaseUntil, os.clock())
	if target ~= nil and left > 0 then
		EnemySystem.Provoke(model, target, left)
	end
end

local function track(model: Model)
	aliens[model] = true
	joinChase(model)
	local token = runToken
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(function()
			aliens[model] = nil
			onAlienDied(token)
		end)
	end
	model.Destroying:Once(function()
		aliens[model] = nil
	end)
end

local function chooseReinforcementType(): string
	local waves = RaidDirector.GetRecurringTierWaves(DayCycle.GetCurrentDay())
	local composition = NestRules.ReinforcementComposition(waves, REINFORCEMENTS.EXCLUDED_TYPES)
	return NestRules.PickReinforcementType(composition, random:NextNumber(), REINFORCEMENTS.FALLBACK_TYPE)
end

-- One called-in reinforcement: waits for room in the Nest's budget (and a gap after the last
-- landing), publishes its landing, and spawns it at the drop socket when it lands. It gives up when
-- the core dies or the run changes.
local function landReinforcement(token: number)
	while true do
		local current = site
		if token ~= runToken or current == nil then
			-- resetRun already cleared the counts.
			return
		end
		if coreDead or not RunState.IsActive() then
			pending = math.max(0, pending - 1)
			return
		end
		local now = os.clock()
		if now < nextArrivalAt then
			task.wait(nextArrivalAt - now)
		elseif not hasRoom() then
			task.wait(REINFORCEMENTS.RETRY_SECONDS)
		else
			dropSerial += 1
			local socket = current.drops[NestRules.DropSocketIndex(dropSerial, #current.drops)]
			nextArrivalAt = now + ARRIVAL.MIN_GAP_SECONDS
			inbound += 1
			NestArrival.Publish(
				socket.Position,
				Workspace:GetServerTimeNow() + ARRIVAL.LEAD_SECONDS,
				current.core.Position
			)
			task.wait(ARRIVAL.LEAD_SECONDS)
			if token ~= runToken then
				return
			end
			inbound = math.max(0, inbound - 1)
			if coreDead or not RunState.IsActive() then
				pending = math.max(0, pending - 1)
				return
			end
			local model = spawnAlien(current, chooseReinforcementType(), facingOut(socket, current.core.Position))
			if model ~= nil then
				pending = math.max(0, pending - 1)
				landed += 1
				track(model)
				return
			end
			-- The cap filled during the fall: land again a moment later.
			task.wait(REINFORCEMENTS.RETRY_SECONDS)
		end
	end
end

onAlienDied = function(token: number)
	if token ~= runToken or not RunState.IsActive() then
		return
	end
	if not NestRules.ShouldCallReinforcement(coreDead, landed, pending, reinforcementTotal) then
		return
	end
	pending += 1
	task.delay(math.max(0, REINFORCEMENTS.DELAY_SECONDS - ARRIVAL.LEAD_SECONDS), landReinforcement, token)
end

local function onCoreDied(token: number)
	local current = site
	if token ~= runToken or coreDead or current == nil then
		return
	end
	coreDead = true
	-- The guards still buried go quiet with the rocks; Nest aliens already up keep fighting (a chase
	-- runs out on its own), and called-in landings give up (landReinforcement).
	table.clear(pendingGuardSockets)
	chaseTarget = nil
	chaseUntil = -math.huge
	-- The glowing body goes at once, leaving the site's own dull Core part (step 6 adds the destroy
	-- effect); EnemySystem removes the body shortly.
	local model = coreModel
	if model ~= nil then
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.Transparency = 1
			end
		end
	end
	POILootSystem.Release(current.instanceId)
	BurrowerSystem.SetNestAlive(false)
	RaidDirector.GrantRaidRelief()
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			FieldNotice.Send(player, CONFIG.NOTICE_TEXT)
		end
	end
	-- The core's killer isn't known here (an inert enemy credits no kill), so any crew member.
	local day = DayCycle.GetCurrentDay()
	RunEventLog.Log(AnalyticsConfig.EVENTS.NestDestroyed, nil, day, {
		RunEventLog.PartySize(),
		tostring(landed),
		AnalyticsBuckets.DayBand(day),
	})
end

local function trySpawnRifle(current: Site)
	if not riflePending or not hasRoom() then
		return
	end
	local model = spawnAlien(current, CONFIG.RIFLE_GUARD_TYPE, facingOut(current.rifleGuard, current.core.Position))
	if model ~= nil then
		riflePending = false
		track(model)
	end
end

local function wake(current: Site)
	guardsWoken = true
	table.clear(pendingGuardSockets)
	for _, socket in current.burrowerGuards do
		table.insert(pendingGuardSockets, socket)
	end
end

local function spawnPendingGuards(current: Site)
	while #pendingGuardSockets > 0 and hasRoom() do
		local model = BurrowerSystem.SpawnGuard(pendingGuardSockets[1].Position, current.sourceId)
		if model == nil then
			return
		end
		table.remove(pendingGuardSockets, 1)
		track(model)
	end
end

-- Every hit a player lands on the core sets the Nest's living aliens on them, past their posts, for
-- CORE_HIT_CHASE_SECONDS; each hit starts it again (2A in the spec). The core's HealthChanged
-- handler wakes buried guards; they join the chase when they come up (track).
local function onHitByPlayer(model: Model, player: Player)
	if model ~= coreModel or coreDead or site == nil then
		return
	end
	chaseTarget = player
	chaseUntil = os.clock() + CONFIG.CORE_HIT_CHASE_SECONDS
	for alien in aliens do
		EnemySystem.Provoke(alien, player, CONFIG.CORE_HIT_CHASE_SECONDS)
	end
end

local function spawnCore(current: Site)
	local model = spawnAlien(current, CONFIG.CORE_ENEMY_TYPE, CFrame.new(current.core.Position))
	if model == nil then
		if not coreSpawnWarned then
			coreSpawnWarned = true
			warn(`[NestSystem] The Nest's core could not spawn at {current.core:GetFullName()}; retrying`)
		end
		return
	end
	coreModel = model
	local token = runToken
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(function()
			onCoreDied(token)
		end)
		-- Guards guard: a shot at the core wakes them (onHitByPlayer then sets them on the shooter).
		local healthChanged: RBXScriptConnection? = nil
		healthChanged = humanoid.HealthChanged:Connect(function(health: number)
			if token ~= runToken or coreDead or guardsWoken then
				if healthChanged then
					healthChanged:Disconnect()
				end
				return
			end
			-- Not on the killing hit: HealthChanged fires before Died, and buried guards stay quiet
			-- once the core is dead.
			if health > 0 and health < humanoid.MaxHealth then
				wake(current)
				spawnPendingGuards(current)
			end
		end)
	end
end

local function activate(current: Site)
	activated = true
	reinforcementTotal = NestRules.ReinforcementTotal(
		REINFORCEMENTS.BASE_TOTAL,
		REINFORCEMENTS.PER_EXTRA_PLAYER,
		RunState.GetParticipantCount()
	)
	spawnCore(current)
	trySpawnRifle(current)
end

local function scan()
	local current = site
	if current == nil or not RunState.IsActive() then
		return
	end
	if not activated then
		if getClosedReason(current) == nil then
			local distance = nearestPlayerDistance(current.placementRoot.Position)
			if distance ~= nil and distance <= current.activationRadius then
				activate(current)
			end
		end
		return
	end
	if coreDead then
		return
	end
	if coreModel == nil then
		spawnCore(current)
	end
	trySpawnRifle(current)
	if
		not guardsWoken
		and NestRules.ShouldWake(
			coreDead,
			guardsWoken,
			nearestPlayerDistance(current.core.Position),
			CONFIG.WAKE_RADIUS_STUDS
		)
	then
		wake(current)
	end
	spawnPendingGuards(current)
end

-- API ----------------------------------------------------------------------------------------------

function NestSystem.HasNest(): boolean
	return site ~= nil
end

-- The chase for NestStatus: "<UserId>:<seconds left>" or "None".
local function chaseText(): string
	local target = chaseTarget
	local left = NestRules.ChaseSecondsLeft(chaseUntil, os.clock())
	if target == nil or left <= 0 then
		return "None"
	end
	return `{target.UserId}:{string.format("%.1f", left)}s`
end

-- Studio (read-only): the fight's state, for the NestStatus debug command.
function NestSystem.StudioDescribe(): string
	local current = site
	if current == nil then
		return "site=None"
	end
	local coreText = "NotSpawned"
	if coreDead then
		coreText = "Dead"
	elseif coreModel ~= nil then
		local humanoid = coreModel:FindFirstChildOfClass("Humanoid")
		coreText = if humanoid
			then `{math.floor(humanoid.Health + 0.5)}/{math.floor(humanoid.MaxHealth + 0.5)}`
			else "NoHumanoid"
	end
	local guardsText = if guardsWoken then "Woken" elseif coreDead then "Quiet" else "Buried"
	local activeText = if activated then "true" else `false({getClosedReason(current) or "NoPlayerInRange"})`
	return `site={current.instanceId} active={activeText} core={coreText} guards={guardsText}`
		.. ` pendingGuards={#pendingGuardSockets} rifle={if riflePending then "Pending" else "Spawned"}`
		.. ` living={countLiving()}/{CONFIG.BUDGET} landed={landed}/{reinforcementTotal} calling={pending}`
		.. ` relief={RaidDirector.IsRaidReliefPending()} nestAlive={BurrowerSystem.IsNestAlive()}`
		.. ` cache={tostring(POILootSystem.GetState(current.instanceId))}`
		.. ` chase={chaseText()}`
end

-- Studio: kills the core through EnemySystem.Damage, credited to `player`, so the real death path
-- runs (its Died handler fires a moment later: read NestStatus after).
function NestSystem.StudioDestroyCore(player: Player?): (boolean, string)
	if site == nil then
		return false, "NoNest"
	elseif not activated then
		return false, "NotActive"
	elseif coreDead then
		return false, "CoreAlreadyDead"
	end
	local model = coreModel
	if model == nil or not EnemySystem.IsAlive(model) then
		return false, "CoreNotSpawned"
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local result = EnemySystem.Damage(model, if humanoid then humanoid.MaxHealth else CONFIG.CORE_HEALTH, player, {
		applyKnockback = false,
	})
	if not result.killed then
		return false, "DamageRefused"
	end
	return true, "CoreKilled"
end

-- Studio: one 1-point hit on the core through EnemySystem.Damage, credited to `player`, so the real
-- hit path runs (the wake and the chase; their handlers land a moment later: read NestStatus after).
-- Refused when the hit would kill the core.
function NestSystem.StudioHitCore(player: Player?): (boolean, string)
	if site == nil then
		return false, "NoNest"
	elseif not activated then
		return false, "NotActive"
	elseif coreDead then
		return false, "CoreDead"
	elseif player == nil then
		return false, "NoPlayer"
	end
	local model = coreModel
	local humanoid = if model then model:FindFirstChildOfClass("Humanoid") else nil
	if model == nil or humanoid == nil or not EnemySystem.IsAlive(model) then
		return false, "CoreNotSpawned"
	elseif humanoid.Health <= 1 then
		return false, "CoreTooLow"
	end
	local result = EnemySystem.Damage(model, 1, player, { applyKnockback = false })
	if not result.applied or result.killed then
		return false, "DamageRefused"
	end
	return true, `CoreHit:{math.floor(humanoid.Health + 0.5)}/{math.floor(humanoid.MaxHealth + 0.5)}`
end

-- Studio: wakes the buried guards as if a player had come close.
function NestSystem.StudioWake(): (boolean, string)
	local current = site
	if current == nil then
		return false, "NoNest"
	elseif not activated then
		return false, "NotActive"
	elseif coreDead then
		return false, "CoreDead"
	elseif guardsWoken then
		return false, "AlreadyAwake"
	end
	wake(current)
	spawnPendingGuards(current)
	return true, `Spawned={#current.burrowerGuards - #pendingGuardSockets}:Pending={#pendingGuardSockets}`
end

function NestSystem.Init()
	if initialized then
		return
	end
	initialized = true
	local errors = NestRules.ValidateConfig(CONFIG :: any)
	if #errors > 0 then
		error(`[NestSystem] Invalid GameConfig.NEST:\n - {table.concat(errors, "\n - ")}`, 2)
	end
	for _, enemyType in { CONFIG.CORE_ENEMY_TYPE, CONFIG.RIFLE_GUARD_TYPE, REINFORCEMENTS.FALLBACK_TYPE } do
		if not EnemySystem.IsKnownType(enemyType) then
			error(`[NestSystem] Unknown enemy type {enemyType}`, 2)
		end
	end
	bindSite()
	if site ~= nil then
		EnemySystem.OnHitByPlayer(onHitByPlayer)
		Players.PlayerRemoving:Connect(function(player: Player)
			if chaseTarget == player then
				chaseTarget = nil
				chaseUntil = -math.huge
			end
		end)
	end
	RunState.OnStateChanged(function(state)
		resetRun()
		if site == nil then
			return
		end
		NestArrival.Clear()
		if state == "Active" then
			-- The Nest lives (its core appears when the crew first comes near): rocks may be occupied.
			BurrowerSystem.SetNestAlive(true)
		end
	end)
end

function NestSystem.Start()
	if site == nil then
		return
	end
	while true do
		task.wait(CONFIG.SCAN_SECONDS)
		local ok, message = xpcall(function()
			scan()
		end, debug.traceback)
		if not ok and not scanWarned then
			scanWarned = true
			warn(`[NestSystem] Scan failed:\n{message}`)
		end
	end
end

return NestSystem
