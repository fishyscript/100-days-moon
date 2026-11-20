--!strict

-- The Burrower ore ambush (docs/specs/exploration-phase-2.md, "The Burrower"; numbers in
-- BurrowerConfig, pure rules in BurrowerRules).
--
-- While the Alien Nest lives, some ore rocks in the level-3 ring and beyond hide a Burrower: a mark
-- on the rock (an attribute and tag the client's tell reads) and nothing else. The first accepted
-- pickaxe hit shakes the rock for WINDUP_SECONDS, then it bursts out. EnemySystem spawns it and this
-- system drives it: an eruption, a dazed window at double damage, one or two dives underground
-- toward the nearest player (each surfacing in another eruption), then EnemySystem's melee AI takes
-- over to fight until it dies. If everyone runs off, it digs into another rock nearby and keeps its
-- health and bonus ore. A kill drops a full rock's worth of that rock's ore. One rock in the Lava
-- Tube's ore pocket (SetPocketRocks) is always occupied while the Nest lives, outside MAX_OCCUPIED.
--
-- The Alien Nest's buried guards (NestSystem, SpawnGuard) run the same states without a rock: they
-- bulge up at their post when woken, erupt, are dazed, then fight there with no dives, never moving
-- to a rock and dropping no bonus ore. They come from the Nest's budget, not BUDGET.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local BurrowerRules = require(ReplicatedStorage.Shared.Modules.BurrowerRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RunEventLog = require(script.Parent.Parent.Modules.RunEventLog)
local DayCycle = require(script.Parent.DayCycle)
local EnemySystem = require(script.Parent.EnemySystem)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local MiningSystem = require(script.Parent.MiningSystem)
local OreSpawner = require(script.Parent.OreSpawner)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type NodeInfo = OreSpawner.NodeInfo
type RockInfo = BurrowerRules.RockInfo

-- The rock as last seen: a hit that mines it out, or a windup it doesn't survive, still lets the
-- Burrower out where the rock was.
type RockSnapshot = {
	nodeId: string,
	position: Vector3,
	targetRadius: number,
	material: string,
	originalSize: string,
}

type Mark = {
	rock: RockSnapshot,
	-- What a Burrower that moved rocks carries (nil for a fresh one: full health, the rock's ore).
	health: number?,
	bonusMaterial: string?,
	bonusSize: string?,
	-- The lowest rock level it may move into (debug marks below the ring allow low rocks).
	minLevel: number,
	windingUp: boolean,
	windupToken: number,
	-- The ore pocket's always-occupied rock (SetPocketRocks): not counted against MAX_OCCUPIED.
	pinned: boolean,
}

type CollisionState = { canCollide: boolean, canQuery: boolean, canTouch: boolean }

type Encounter = {
	id: number,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	tracks: { [string]: AnimationTrack },
	-- Nil for a Nest guard, which has no rock and drops no bonus ore.
	homeRock: string?,
	bonusMaterial: string?,
	bonusSize: string?,
	minLevel: number,
	-- Came out of the ore pocket's pinned rock: the rock it digs into stays outside MAX_OCCUPIED.
	pinned: boolean,
	-- A Nest guard: no dives, never relocates, leashed to its post (guardHome); not counted in BUDGET.
	guard: boolean,
	guardHome: CFrame?,
	divesLeft: number,
	divesRolled: number,
	-- The player whose pickaxe hit set it off, and whether they died before it ended (analytics; the
	-- watch is on their IsAlive attribute).
	miner: Player?,
	minerDied: boolean,
	minerDeath: RBXScriptConnection?,
	-- Half its body's length: it surfaces and bursts out this much further off, so it doesn't land
	-- in the player or the rock.
	halfLength: number,
	-- Collision of each part while buried (restored when it surfaces).
	hiddenParts: { [BasePart]: CollisionState }?,
	ended: boolean,
	-- Set when it digs into another rock: no bonus drop when its model goes.
	relocated: boolean,
	-- It dug away and marked a rock to hide in (false when there was none: gone for the run).
	rehidden: boolean,
}

local CONFIG = GameConfig.BURROWER
local ROCKS = CONFIG.ROCKS
local ENCOUNTER = CONFIG.ENCOUNTER
local STATES = CONFIG.STATES
local ANIMATIONS = CONFIG.ANIMATIONS
local BURIED_STATES = { STATES.BURROWING, STATES.SURFACING, STATES.RETREATING }
local Packets = Network.Packets
-- RunState's per-player life flag (GeneratorRepairSystem reads it the same way).
local ALIVE_ATTRIBUTE = "IsAlive"

local BurrowerSystem = {
	Priority = 92,
}

local initialized = false
local marks: { [string]: Mark } = {}
-- Marks counted against MAX_OCCUPIED (every mark but the pocket's pinned Burrower's, wherever it
-- has dug in).
local markCount = 0
local pinnedCount = 0
-- The rock in the Lava Tube's ore pocket (SetPocketRocks) that always holds one while the Nest
-- lives, picked by the world seed.
local pinnedRock: string? = nil
local encounters: { [Model]: Encounter } = {}
-- Living ambush Burrowers (BUDGET); the Nest's guards are counted apart, in guardCount.
local livingCount = 0
local guardCount = 0
local encounterSerial = 0
-- Rocks that have rolled this run: each rolls once, so a deposit that respawns (infinite mode) can't
-- re-arm for more bonus ore.
local rolled: { [string]: boolean } = {}
-- Rocks are occupied only while the Alien Nest lives. Until the Nest exists (phase 2, step 4) it
-- reads as alive.
local nestAlive = true

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.IgnoreWater = true

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function isLivingParticipant(player: Player): boolean
	if not RunState.IsParticipant(player) then
		return false
	end
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	return humanoid ~= nil and humanoid.Health > 0
end

-- The nearest living participant's root and distance, or nil when there is none.
local function nearestPlayer(position: Vector3): (BasePart?, number?)
	local bestRoot: BasePart? = nil
	local bestDistance: number? = nil
	for _, player in Players:GetPlayers() do
		local root = getRoot(player)
		if root and isLivingParticipant(player) then
			local distance = (root.Position - position).Magnitude
			if bestDistance == nil or distance < bestDistance then
				bestRoot = root
				bestDistance = distance
			end
		end
	end
	return bestRoot, bestDistance
end

-- The ground (terrain or a built floor) under `position`, probed from just above `fromHeight` so a
-- cave ceiling or a ledge overhead isn't taken for the floor. Enemies, rocks, items and characters
-- are skipped.
local function probeGround(position: Vector3, fromHeight: number): Vector3?
	local exclude: { Instance } = {}
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(exclude, runtime)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(exclude, player.Character)
		end
	end
	groundParams.FilterDescendantsInstances = exclude
	local origin = Vector3.new(position.X, fromHeight + ENCOUNTER.GROUND_PROBE_HEIGHT_STUDS, position.Z)
	local result = Workspace:Raycast(
		origin,
		Vector3.new(0, -(ENCOUNTER.GROUND_PROBE_HEIGHT_STUDS + ENCOUNTER.GROUND_PROBE_DEPTH_STUDS), 0),
		groundParams
	)
	return if result then result.Position else nil
end

local function toRockInfo(info: NodeInfo): RockInfo
	return {
		nodeId = info.nodeId,
		position = info.position,
		requiredLevel = info.requiredLevel,
		placementMode = info.placementMode,
		transient = info.transient,
		openingCoal = info.openingCoal,
		unmined = info.unmined,
		originalSize = info.originalSize,
		occupied = marks[info.nodeId] ~= nil,
	}
end

local function setMark(nodeId: string, mark: Mark?)
	local existing = marks[nodeId]
	if existing ~= nil then
		if existing.pinned then
			pinnedCount -= 1
		else
			markCount -= 1
		end
	end
	if mark ~= nil then
		if mark.pinned then
			pinnedCount += 1
		else
			markCount += 1
		end
		marks[nodeId] = mark
		OreSpawner.SetNodeFlag(nodeId, ROCKS.OCCUPIED_ATTRIBUTE, true, ROCKS.TAG)
	else
		marks[nodeId] = nil
		OreSpawner.SetNodeFlag(nodeId, ROCKS.OCCUPIED_ATTRIBUTE, nil, ROCKS.TAG)
		OreSpawner.SetNodeFlag(nodeId, ROCKS.WINDUP_ATTRIBUTE, nil)
	end
end

local function snapshotOf(info: NodeInfo): RockSnapshot
	return {
		nodeId = info.nodeId,
		position = info.position,
		targetRadius = info.targetRadius,
		material = info.material,
		originalSize = info.originalSize,
	}
end

local function newMark(minLevel: number, rock: RockSnapshot): Mark
	return {
		rock = rock,
		health = nil,
		bonusMaterial = nil,
		bonusSize = nil,
		minLevel = minLevel,
		windingUp = false,
		windupToken = 0,
		pinned = false,
	}
end

local function clearAllMarks()
	local nodeIds: { string } = {}
	for nodeId in marks do
		table.insert(nodeIds, nodeId)
	end
	for _, nodeId in nodeIds do
		setMark(nodeId, nil)
	end
end

-- Each eligible rock rolls once per run, seeded by the world seed and its NodeId. The ore pocket's
-- pinned rock is always occupied instead, outside MAX_OCCUPIED, and the pocket's other rocks (any
-- site deposit) don't roll: the pocket holds exactly one, and the world's rocks are occupied just
-- as they were without it.
local function rollRock(info: NodeInfo)
	if not CONFIG.ENABLED or not nestAlive or rolled[info.nodeId] then
		return
	end
	if not BurrowerRules.IsEligibleRock(toRockInfo(info), ROCKS.MIN_LEVEL) then
		return
	end
	local seed = MapGenerationSystem.GetWorldSeed()
	if seed == nil then
		return
	end
	rolled[info.nodeId] = true
	if info.nodeId == pinnedRock then
		local mark = newMark(ROCKS.MIN_LEVEL, snapshotOf(info))
		mark.pinned = true
		setMark(info.nodeId, mark)
		return
	elseif info.siteId ~= nil then
		return
	end
	if
		markCount < ROCKS.MAX_OCCUPIED
		and BurrowerRules.RollOccupied(seed, info.nodeId, ROCKS.OCCUPIED_CHANCE, CONFIG.SEED_NAMESPACE)
	then
		setMark(info.nodeId, newMark(ROCKS.MIN_LEVEL, snapshotOf(info)))
	end
end

-- Rocks are created while the world generates, mostly before the run starts; roll every one
-- standing then, in NodeId order so the cap fills the same way each time. Later rocks roll as they
-- are created (onNodeCreated).
local function rollStandingRocks()
	local nodes = OreSpawner.GetAllNodes()
	table.sort(nodes, function(a: NodeInfo, b: NodeInfo): boolean
		return a.nodeId < b.nodeId
	end)
	for _, info in nodes do
		rollRock(info)
	end
end

local function onNodeCreated(info: NodeInfo)
	if RunState.IsActive() then
		rollRock(info)
	end
end

-- Encounter -------------------------------------------------------------------------------------

local function isRunning(encounter: Encounter): boolean
	return not encounter.ended
		and encounter.model.Parent ~= nil
		and encounter.humanoid.Health > 0
		and RunState.IsActive()
end

-- Waits in steps; false as soon as the encounter has ended.
local function waitFor(encounter: Encounter, seconds: number): boolean
	local deadline = os.clock() + seconds
	while os.clock() < deadline do
		if not isRunning(encounter) then
			return false
		end
		task.wait(math.min(CONFIG.STEP_SECONDS, math.max(0, deadline - os.clock())))
	end
	return isRunning(encounter)
end

local function setState(encounter: Encounter, state: string)
	encounter.model:SetAttribute("EnemyState", state)
	EnemySystem.SetDamageTakenScale(
		encounter.model,
		BurrowerRules.DamageScale(state, STATES.EXPOSED, ENCOUNTER.EXPOSED_DAMAGE_SCALE, BURIED_STATES)
	)
end

local function setAnchored(encounter: Encounter, anchored: boolean)
	encounter.root.Anchored = anchored
	if anchored then
		return
	end
	if encounter.root:CanSetNetworkOwnership() then
		-- Unanchoring hands ownership back to the engine, which could give it to a nearby client.
		encounter.root:SetNetworkOwner(nil)
	end
	-- Stand it up. A Nest guard is anchored straight after spawning, while its Humanoid is still
	-- falling, and comes back FallingDown: with no colliding parts it then drops through the ground
	-- (found in the step 4 Studio check). An ambush Burrower lands first and is already Running.
	local humanoidState = encounter.humanoid:GetState()
	if
		humanoidState == Enum.HumanoidStateType.FallingDown
		or humanoidState == Enum.HumanoidStateType.Freefall
		or humanoidState == Enum.HumanoidStateType.Ragdoll
	then
		encounter.humanoid:ChangeState(Enum.HumanoidStateType.Running)
	end
end

-- While it is buried its body neither collides nor takes hits (it isn't there to be shot), and the
-- code placeholder, which has no clips to sink it, is also made invisible.
local function setBodyHidden(encounter: Encounter, hidden: boolean)
	local placeholder = encounter.model:GetAttribute("CodePlaceholder") == true
	if hidden then
		if encounter.hiddenParts ~= nil then
			return
		end
		local saved: { [BasePart]: CollisionState } = {}
		for _, descendant in encounter.model:GetDescendants() do
			if descendant:IsA("BasePart") and descendant ~= encounter.root then
				saved[descendant] = {
					canCollide = descendant.CanCollide,
					canQuery = descendant.CanQuery,
					canTouch = descendant.CanTouch,
				}
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CanTouch = false
				if placeholder then
					descendant.Transparency = 1
				end
			end
		end
		encounter.hiddenParts = saved
		return
	end
	local saved = encounter.hiddenParts
	if saved == nil then
		return
	end
	encounter.hiddenParts = nil
	for part, state in saved do
		if part.Parent ~= nil then
			part.CanCollide = state.canCollide
			part.CanQuery = state.canQuery
			part.CanTouch = state.canTouch
			if placeholder then
				part.Transparency = 0
			end
		end
	end
end

local function rootLift(encounter: Encounter): number
	return encounter.root.Size.Y / 2 + encounter.humanoid.HipHeight
end

local function stopClips(encounter: Encounter)
	for _, track in encounter.tracks do
		if track.IsPlaying then
			track:Stop(0.1)
		end
	end
end

local function playClip(encounter: Encounter, key: string): AnimationTrack?
	stopClips(encounter)
	local track: AnimationTrack? = encounter.tracks[key]
	if track ~= nil then
		track:Play(0.1)
	end
	return track
end

local function loadClips(encounter: Encounter)
	local animator = encounter.humanoid:FindFirstChildOfClass("Animator")
	if animator == nil then
		return
	end
	for key, animationId in ANIMATIONS do
		if animationId ~= "" then
			local animation = Instance.new("Animation")
			animation.AnimationId = animationId
			local succeeded, track = pcall(function(): AnimationTrack
				return animator:LoadAnimation(animation)
			end)
			animation:Destroy()
			if succeeded then
				track.Priority = Enum.AnimationPriority.Action
				track.Looped = key == "BURIED_IDLE" or key == "EXPOSED_IDLE"
				encounter.tracks[key] = track
			else
				warn(`[BurrowerSystem] Could not load {key} ({animationId}): {track}`)
			end
		end
	end
end

local function damagePlayersAround(center: Vector3)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = getRoot(player)
		if
			humanoid
			and root
			and humanoid.Health > 0
			and RunState.CanPlayerTakeDamage(player)
			and BurrowerRules.IsInEruption(
				center,
				root.Position,
				ENCOUNTER.ERUPT_RADIUS_STUDS,
				ENCOUNTER.ERUPT_HEIGHT_TOLERANCE_STUDS
			)
		then
			local before = humanoid.Health
			player:SetAttribute(AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE, ENCOUNTER.DAMAGE_CAUSE)
			humanoid:TakeDamage(ENCOUNTER.ERUPT_DAMAGE)
			if humanoid.Health < before then
				Packets.CombatDamageFeedback.sendTo({
					sourcePosition = center,
					kind = Network.CombatDamageKind.Melee,
				}, player)
			end
		end
	end
end

local function erupt(encounter: Encounter): boolean
	setAnchored(encounter, false)
	setBodyHidden(encounter, false)
	setState(encounter, STATES.ERUPTING)
	local track = playClip(encounter, "ERUPT")
	local struck = false
	local function strike()
		if struck or not isRunning(encounter) then
			return
		end
		struck = true
		local ground = encounter.root.Position - Vector3.new(0, rootLift(encounter), 0)
		damagePlayersAround(
			BurrowerRules.FrontPoint(
				ground,
				encounter.root.CFrame.LookVector,
				encounter.halfLength,
				ENCOUNTER.ERUPT_FRONT_FRACTION
			)
		)
	end
	local connection: RBXScriptConnection? = nil
	if track ~= nil then
		connection = track:GetMarkerReachedSignal(CONFIG.STRIKE_MARKER):Connect(strike)
	end
	local fallback = waitFor(encounter, ENCOUNTER.ERUPT_STRIKE_FALLBACK_SECONDS)
	strike()
	if connection then
		connection:Disconnect()
	end
	if not fallback then
		return false
	end
	return waitFor(encounter, math.max(0, ENCOUNTER.ERUPT_CLIP_SECONDS - ENCOUNTER.ERUPT_STRIKE_FALLBACK_SECONDS))
end

local function exposed(encounter: Encounter): boolean
	setState(encounter, STATES.EXPOSED)
	playClip(encounter, "EXPOSED_IDLE")
	return waitFor(encounter, ENCOUNTER.EXPOSED_SECONDS)
end

-- Underground toward the nearest player; false if the encounter ended.
local function dive(encounter: Encounter): boolean
	setState(encounter, STATES.BURROWING)
	setAnchored(encounter, true)
	setBodyHidden(encounter, true)
	playClip(encounter, "DIG_AWAY")
	if not waitFor(encounter, ENCOUNTER.DIG_SECONDS) then
		return false
	end
	playClip(encounter, "BURIED_IDLE")
	local elapsed = 0
	while elapsed < ENCOUNTER.DIVE_MAX_SECONDS do
		if not isRunning(encounter) then
			return false
		end
		local targetRoot = nearestPlayer(encounter.root.Position)
		if targetRoot == nil then
			break
		end
		local current = encounter.root.Position
		local nextPosition, arrived = BurrowerRules.DiveStep(
			current,
			targetRoot.Position,
			CONFIG.STEP_SECONDS,
			ENCOUNTER.DIVE_SPEED_STUDS_PER_SECOND,
			ENCOUNTER.SURFACE_DISTANCE_STUDS + encounter.halfLength
		)
		local ground = probeGround(nextPosition, targetRoot.Position.Y)
		if ground == nil then
			break
		end
		local rootPosition = ground + Vector3.new(0, rootLift(encounter), 0)
		local facing = Vector3.new(targetRoot.Position.X, rootPosition.Y, targetRoot.Position.Z)
		if (facing - rootPosition).Magnitude > 1e-3 then
			encounter.model:PivotTo(CFrame.lookAt(rootPosition, facing))
		else
			encounter.model:PivotTo(CFrame.new(rootPosition) * encounter.root.CFrame.Rotation)
		end
		if arrived then
			break
		end
		task.wait(CONFIG.STEP_SECONDS)
		elapsed += CONFIG.STEP_SECONDS
	end
	return isRunning(encounter)
end

local function surface(encounter: Encounter): boolean
	setState(encounter, STATES.SURFACING)
	playClip(encounter, "BULGE")
	if not waitFor(encounter, ENCOUNTER.BULGE_SECONDS) then
		return false
	end
	EnemySystem.SetHome(encounter.model, encounter.root.CFrame)
	return true
end

-- Digs away and moves into the nearest free rock (or back into its own), then its model goes.
local function relocate(encounter: Encounter)
	setState(encounter, STATES.RETREATING)
	setAnchored(encounter, true)
	setBodyHidden(encounter, true)
	playClip(encounter, "DIG_AWAY")
	if not waitFor(encounter, ENCOUNTER.DIG_SECONDS) then
		return
	end
	local origin = encounter.root.Position
	local candidates: { RockInfo } = {}
	for _, info in OreSpawner.GetNodesNear(origin, ENCOUNTER.RELOCATE_RADIUS_STUDS) do
		if info.eligible then
			table.insert(candidates, toRockInfo(info))
		end
	end
	local chosen =
		BurrowerRules.ChooseRelocationRock(candidates, origin, ENCOUNTER.RELOCATE_RADIUS_STUDS, encounter.minLevel)
	local targetId: string? = if chosen then chosen.nodeId else nil
	local homeRock = encounter.homeRock
	if targetId == nil and homeRock ~= nil and marks[homeRock] == nil and OreSpawner.GetNodeInfo(homeRock) ~= nil then
		targetId = homeRock
	end
	local targetInfo = if targetId ~= nil and nestAlive then OreSpawner.GetNodeInfo(targetId) else nil
	if targetInfo ~= nil then
		local mark = newMark(encounter.minLevel, snapshotOf(targetInfo))
		mark.health = encounter.humanoid.Health
		mark.bonusMaterial = encounter.bonusMaterial
		mark.bonusSize = encounter.bonusSize
		mark.pinned = encounter.pinned
		setMark(targetInfo.nodeId, mark)
		encounter.rehidden = true
	end
	encounter.relocated = true
	encounter.model:Destroy()
end

-- Above ground until killed; digs off to another rock when nobody stays near. A Nest guard stays:
-- the melee AI leashes it to its post.
local function fight(encounter: Encounter)
	setAnchored(encounter, false)
	setBodyHidden(encounter, false)
	stopClips(encounter)
	EnemySystem.SetDamageTakenScale(encounter.model, 1)
	EnemySystem.SetHome(encounter.model, encounter.guardHome or encounter.root.CFrame)
	EnemySystem.SetExternalControl(encounter.model, false)
	if encounter.guard then
		return
	end
	local lastNearAt = os.clock()
	while isRunning(encounter) do
		task.wait(CONFIG.STEP_SECONDS)
		local _, distance = nearestPlayer(encounter.root.Position)
		if distance ~= nil and distance <= ENCOUNTER.RUN_AWAY_RADIUS_STUDS then
			lastNearAt = os.clock()
		elseif BurrowerRules.ShouldLeaveFight(lastNearAt, os.clock(), ENCOUNTER.RUN_AWAY_SECONDS) then
			if isRunning(encounter) and EnemySystem.SetExternalControl(encounter.model, true) then
				relocate(encounter)
			end
			return
		end
	end
end

local function runEncounter(encounter: Encounter)
	while isRunning(encounter) do
		if not erupt(encounter) or not exposed(encounter) then
			return
		end
		local _, distance = nearestPlayer(encounter.root.Position)
		local decision = BurrowerRules.AfterExposed(
			distance,
			encounter.divesLeft,
			ENCOUNTER.CONTACT_RADIUS_STUDS,
			ENCOUNTER.RUN_AWAY_RADIUS_STUDS
		)
		if decision == "Dive" then
			encounter.divesLeft -= 1
			if not dive(encounter) or not surface(encounter) then
				return
			end
		elseif decision == "Fight" then
			fight(encounter)
			return
		else
			relocate(encounter)
			return
		end
	end
end

-- A Nest guard, woken: it bulges up at its post (a tell, and it can't be hit), erupts, is dazed, then
-- fights there until killed. No dives, and it never moves to a rock.
local function runGuardEncounter(encounter: Encounter)
	encounter.guardHome = encounter.root.CFrame
	if not surface(encounter) or not erupt(encounter) or not exposed(encounter) then
		return
	end
	fight(encounter)
end

local function dropBonus(encounter: Encounter)
	local bonusMaterial = encounter.bonusMaterial
	local bonusSize = encounter.bonusSize
	if bonusMaterial == nil or bonusSize == nil then
		return
	end
	local fragmentType, chunkType = OreSpawner.GetPickupItemTypes(bonusMaterial)
	if fragmentType == nil then
		return
	end
	local fragments, chunks =
		BurrowerRules.FullRockItemCounts(GameConfig.MINING.REWARDS :: any, bonusSize, ROCKS.BONUS_ROCK_MULTIPLIER)
	local center = encounter.root.Position
	local total = fragments + chunks
	local index = 0
	local function spawnItems(itemType: string?, count: number)
		if itemType == nil then
			return
		end
		for _ = 1, count do
			if not WorldItemSystem.HasSpawnCapacity(1) then
				return
			end
			index += 1
			local angle = (index / math.max(1, total)) * 2 * math.pi
			WorldItemSystem.SpawnItem(itemType, center + Vector3.new(math.cos(angle) * 3, 2, math.sin(angle) * 3), nil)
		end
	end
	spawnItems(fragmentType, fragments)
	spawnItems(chunkType, chunks)
end

-- The BurrowerEncounter event for an ambush Burrower (a Nest guard's fight is the Nest's).
local function logEncounter(encounter: Encounter, died: boolean)
	local day = DayCycle.GetCurrentDay()
	RunEventLog.Log(
		AnalyticsConfig.EVENTS.BurrowerEncounter,
		encounter.miner,
		BurrowerRules.DivesUsed(encounter.divesRolled, encounter.divesLeft),
		{
			BurrowerRules.EncounterOutcome(died, encounter.minerDied, encounter.relocated, encounter.rehidden),
			if encounter.pinned then "Pocket" else "Rock",
			AnalyticsBuckets.DayBand(day),
		}
	)
end

local function endEncounter(encounter: Encounter, died: boolean)
	if encounter.ended then
		return
	end
	encounter.ended = true
	local minerDeath = encounter.minerDeath
	if minerDeath ~= nil then
		encounter.minerDeath = nil
		minerDeath:Disconnect()
	end
	if encounter.guard then
		guardCount = math.max(0, guardCount - 1)
	else
		livingCount = math.max(0, livingCount - 1)
		local succeeded, message = xpcall(function()
			logEncounter(encounter, died)
		end, debug.traceback)
		if not succeeded then
			warn(`[BurrowerSystem] Encounter analytics failed:\n{message}`)
		end
	end
	encounters[encounter.model] = nil
	-- Its own looped clips would keep playing on the corpse.
	stopClips(encounter)
	if died and not encounter.relocated then
		local succeeded, message = xpcall(function()
			dropBonus(encounter)
		end, debug.traceback)
		if not succeeded then
			warn(`[BurrowerSystem] Bonus drop failed:\n{message}`)
		end
	end
end

-- Registers a freshly spawned Burrower stood on `ground` facing `look`, and runs `runner` on it in
-- its own thread (left to the melee AI if the runner fails).
local function beginEncounter(encounter: Encounter, ground: Vector3, look: Vector3, runner: (Encounter) -> ())
	local model = encounter.model
	encounters[model] = encounter
	if encounter.guard then
		guardCount += 1
	else
		livingCount += 1
	end
	setAnchored(encounter, true)
	local lift = Vector3.new(0, rootLift(encounter), 0)
	model:PivotTo(CFrame.lookAt(ground + lift, look + lift))
	loadClips(encounter)
	encounter.humanoid.Died:Connect(function()
		endEncounter(encounter, true)
	end)
	model.Destroying:Connect(function()
		endEncounter(encounter, false)
	end)
	task.spawn(function()
		local succeeded, message = xpcall(function()
			runner(encounter)
		end, debug.traceback)
		if not succeeded then
			warn(`[BurrowerSystem] Encounter failed:\n{message}`)
			if isRunning(encounter) then
				-- Leave it to the melee AI rather than frozen in a buried state.
				setAnchored(encounter, false)
				setBodyHidden(encounter, false)
				EnemySystem.SetDamageTakenScale(model, 1)
				EnemySystem.SetExternalControl(model, false)
			end
		end
	end)
end

-- Bursts out of the rock; false (the mark stays, so a later hit tries again) when the budget is full.
local function emerge(rock: RockSnapshot, mark: Mark, miner: Player?): boolean
	if livingCount >= CONFIG.BUDGET or not EnemySystem.HasLivingCapacity(1) then
		return false
	end
	local minerRoot = if miner then getRoot(miner) else nil
	local minerPosition = if minerRoot then minerRoot.Position else nil
	setMark(rock.nodeId, nil)
	local model = EnemySystem.Spawn(CONFIG.ENEMY_TYPE, CFrame.new(rock.position + Vector3.new(0, 3, 0)), {
		sourceId = `{CONFIG.SOURCE_ID_PREFIX}:{rock.nodeId}`,
		canTargetShield = false,
	})
	if model == nil then
		if OreSpawner.GetNodeInfo(rock.nodeId) ~= nil then
			setMark(rock.nodeId, mark)
		end
		return false
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	if humanoid == nil or root == nil then
		model:Destroy()
		return false
	end
	EnemySystem.SetExternalControl(model, true)
	local carriedHealth = mark.health
	if carriedHealth ~= nil and isFinite(carriedHealth) and carriedHealth > 0 then
		humanoid.Health = math.min(carriedHealth, humanoid.MaxHealth)
	end
	-- At the rock's base, beside it and clear of it, facing the miner.
	local extents = model:GetExtentsSize()
	local halfLength = math.max(extents.X, extents.Z) / 2
	local halfWidth = math.min(extents.X, extents.Z) / 2
	local spot = BurrowerRules.SpawnPosition(
		rock.position,
		rock.targetRadius,
		minerPosition,
		ENCOUNTER.SPAWN_OFFSET_STUDS,
		halfWidth
	)
	local ground = probeGround(spot, rock.position.Y) or rock.position
	local look = if minerPosition
		then Vector3.new(minerPosition.X, ground.Y, minerPosition.Z)
		else ground + Vector3.xAxis
	if (look - ground).Magnitude < 1e-3 then
		look = ground + Vector3.xAxis
	end
	encounterSerial += 1
	local seed = MapGenerationSystem.GetWorldSeed() or 0
	local dives = BurrowerRules.RollDives(
		seed,
		`{rock.nodeId}:{encounterSerial}`,
		ENCOUNTER.DIVES_MIN,
		ENCOUNTER.DIVES_MAX,
		CONFIG.SEED_NAMESPACE
	)
	local encounter: Encounter = {
		id = encounterSerial,
		model = model,
		humanoid = humanoid,
		root = root,
		tracks = {},
		homeRock = rock.nodeId,
		bonusMaterial = mark.bonusMaterial or rock.material,
		bonusSize = mark.bonusSize or rock.originalSize,
		minLevel = mark.minLevel,
		pinned = mark.pinned,
		divesLeft = dives,
		divesRolled = dives,
		miner = miner,
		minerDied = false,
		minerDeath = nil,
		guard = false,
		guardHome = nil,
		halfLength = halfLength,
		hiddenParts = nil,
		ended = false,
		relocated = false,
		rehidden = false,
	}
	-- The run's IsAlive attribute is the one death signal (PlayerLifeSystem also counts a character or
	-- root removed before Humanoid.Died).
	if miner ~= nil and miner:GetAttribute(ALIVE_ATTRIBUTE) == true then
		local watched: Player = miner
		encounter.minerDeath = watched:GetAttributeChangedSignal(ALIVE_ATTRIBUTE):Connect(function()
			if watched:GetAttribute(ALIVE_ATTRIBUTE) ~= true then
				encounter.minerDied = true
			end
		end)
	end
	beginEncounter(encounter, ground, look, runEncounter)
	return true
end

local function beginWindup(nodeId: string, mark: Mark, miner: Player?)
	-- The hit that set it off may have mined the rock out; it still bursts out where the rock was.
	local info = OreSpawner.GetNodeInfo(nodeId)
	local rock: RockSnapshot = if info then snapshotOf(info) else mark.rock
	mark.windingUp = true
	mark.windupToken += 1
	local token = mark.windupToken
	OreSpawner.SetNodeFlag(nodeId, ROCKS.WINDUP_ATTRIBUTE, Workspace:GetServerTimeNow())
	task.delay(ENCOUNTER.WINDUP_SECONDS, function()
		if marks[nodeId] ~= mark or mark.windupToken ~= token then
			return
		end
		mark.windingUp = false
		OreSpawner.SetNodeFlag(nodeId, ROCKS.WINDUP_ATTRIBUTE, nil)
		if not RunState.IsActive() then
			return
		end
		local emerged = emerge(rock, mark, miner)
		if not emerged and OreSpawner.GetNodeInfo(nodeId) == nil then
			-- Mined out during the windup with no room for it: gone.
			setMark(nodeId, nil)
		end
	end)
end

local function onNodeHit(player: Player, nodeId: string)
	local mark = marks[nodeId]
	if mark == nil or mark.windingUp or not RunState.IsActive() then
		return
	end
	beginWindup(nodeId, mark, player)
end

local function onNodeDepleted(_player: Player, nodeId: string, _oreType: string)
	local mark = marks[nodeId]
	if mark ~= nil and not mark.windingUp then
		setMark(nodeId, nil)
	end
end

-- API ----------------------------------------------------------------------------------------------

-- The Alien Nest's life gates every mark: destroying it empties every rock.
function BurrowerSystem.SetNestAlive(alive: boolean)
	nestAlive = alive
	if not alive then
		clearAllMarks()
	end
end

function BurrowerSystem.IsNestAlive(): boolean
	return nestAlive
end

-- Occupied rocks counted against MAX_OCCUPIED (the pocket's pinned rock is not).
function BurrowerSystem.GetOccupiedCount(): number
	return markCount
end

-- The Lava Tube's ore pocket (LavaTubeSystem, at Init): one of these rocks, picked by the world seed,
-- always holds a Burrower while the Nest lives, outside MAX_OCCUPIED; the others never roll. It is
-- marked when it rolls (the run starting, or the rock appearing), only with BURROWER.ENABLED, and
-- goes quiet with every other rock when the Nest dies. Returns the pinned rock's NodeId.
function BurrowerSystem.SetPocketRocks(nodeIds: { string }): string?
	local seed = MapGenerationSystem.GetWorldSeed()
	pinnedRock = if seed ~= nil then BurrowerRules.PickPinnedRock(seed, nodeIds, CONFIG.SEED_NAMESPACE) else nil
	return pinnedRock
end

function BurrowerSystem.GetPinnedRock(): string?
	return pinnedRock
end

function BurrowerSystem.IsRockOccupied(nodeId: string): boolean
	return marks[nodeId] ~= nil
end

-- Living ambush Burrowers (against BUDGET); the Nest's guards are not counted here.
function BurrowerSystem.GetLivingCount(): number
	return livingCount
end

-- One of the Alien Nest's buried guards, woken (NestSystem): it bulges up out of the ground at
-- `position`, erupts, is dazed, then fights there as an ambush Burrower does, but with no dives,
-- never moving to a rock and leashed to that spot. It drops no bonus ore, and its budget is the
-- Nest's: only the global cap is checked here. Nil when it couldn't spawn (try again later).
function BurrowerSystem.SpawnGuard(position: Vector3, sourceId: string): Model?
	if not RunState.IsActive() or not EnemySystem.HasLivingCapacity(1) then
		return nil
	end
	local model = EnemySystem.Spawn(CONFIG.ENEMY_TYPE, CFrame.new(position + Vector3.new(0, 3, 0)), {
		sourceId = sourceId,
		canTargetShield = false,
	})
	if model == nil then
		return nil
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	if humanoid == nil or root == nil then
		model:Destroy()
		return nil
	end
	EnemySystem.SetExternalControl(model, true)
	local extents = model:GetExtentsSize()
	local ground = probeGround(position, position.Y) or position
	-- Facing the nearest player, so its eruption (centred on its head) lands toward them.
	local targetRoot = nearestPlayer(ground)
	local look = if targetRoot
		then Vector3.new(targetRoot.Position.X, ground.Y, targetRoot.Position.Z)
		else ground + Vector3.xAxis
	if (look - ground).Magnitude < 1e-3 then
		look = ground + Vector3.xAxis
	end
	encounterSerial += 1
	local encounter: Encounter = {
		id = encounterSerial,
		model = model,
		humanoid = humanoid,
		root = root,
		tracks = {},
		homeRock = nil,
		bonusMaterial = nil,
		bonusSize = nil,
		minLevel = ROCKS.MIN_LEVEL,
		pinned = false,
		divesLeft = 0,
		divesRolled = 0,
		miner = nil,
		minerDied = false,
		minerDeath = nil,
		guard = true,
		guardHome = nil,
		halfLength = math.max(extents.X, extents.Z) / 2,
		hiddenParts = nil,
		ended = false,
		relocated = false,
		rehidden = false,
	}
	-- Buried until it bulges up (runGuardEncounter unhides it as it erupts).
	setBodyHidden(encounter, true)
	beginEncounter(encounter, ground, look, runGuardEncounter)
	return model
end

-- Studio: marks the nearest unmined rock to `player` (any level, the flag and chance ignored).
function BurrowerSystem.StudioOccupyNearest(player: Player): (boolean, string)
	local root = getRoot(player)
	if root == nil then
		return false, "NoCharacter"
	end
	local best: NodeInfo? = nil
	local bestScore = math.huge
	for _, info in OreSpawner.GetNodesNear(root.Position, ROCKS.STUDIO_SEARCH_RADIUS_STUDS) do
		if info.eligible and not info.transient and not info.openingCoal and marks[info.nodeId] == nil then
			local distance = (info.position - root.Position).Magnitude
			local score = distance + (if info.unmined then 0 else 1000)
			if score < bestScore then
				best = info
				bestScore = score
			end
		end
	end
	if best == nil then
		return false, "NoRock"
	end
	setMark(best.nodeId, newMark(math.min(ROCKS.MIN_LEVEL, best.requiredLevel), snapshotOf(best)))
	return true,
		`{best.nodeId}:{best.material}:{best.originalSize}:L{best.requiredLevel}:{math.floor(
			(best.position - root.Position).Magnitude
		)}studs`
end

-- Studio: the first hit on the nearest occupied rock, as if `player` had mined it.
function BurrowerSystem.StudioTrigger(player: Player): (boolean, string)
	local root = getRoot(player)
	if root == nil then
		return false, "NoCharacter"
	end
	local bestId: string? = nil
	local bestDistance = math.huge
	for nodeId, mark in marks do
		local info = OreSpawner.GetNodeInfo(nodeId)
		if info and not mark.windingUp then
			local distance = (info.position - root.Position).Magnitude
			if distance < bestDistance then
				bestId = nodeId
				bestDistance = distance
			end
		end
	end
	if bestId == nil then
		return false, "NoOccupiedRock"
	end
	beginWindup(bestId, marks[bestId] :: Mark, player)
	return true, `{bestId}:{math.floor(bestDistance)}studs`
end

function BurrowerSystem.StudioDescribe(): string
	local parts = {
		`occupied={markCount} pinned={pinnedCount} living={livingCount} guards={guardCount} nest={nestAlive}`,
	}
	for model, encounter in encounters do
		table.insert(
			parts,
			`{model.Name}:{tostring(model:GetAttribute("EnemyState"))}:hp={math.floor(encounter.humanoid.Health)}:dives={encounter.divesLeft}{if encounter.guard
				then ":guard"
				else ""}`
		)
	end
	return table.concat(parts, " ")
end

function BurrowerSystem.Init()
	if initialized then
		return
	end
	initialized = true
	local errors = BurrowerRules.ValidateConfig(CONFIG :: any)
	if #errors > 0 then
		error(`[BurrowerSystem] Invalid GameConfig.BURROWER:\n - {table.concat(errors, "\n - ")}`, 2)
	end
	if not EnemySystem.IsKnownType(CONFIG.ENEMY_TYPE) then
		error(`[BurrowerSystem] Unknown enemy type {CONFIG.ENEMY_TYPE}`, 2)
	end
	OreSpawner.OnNodeCreated(onNodeCreated)
	MiningSystem.OnNodeHit(onNodeHit)
	MiningSystem.OnNodeDepleted(onNodeDepleted)
	RunState.OnStateChanged(function(state)
		if state == "Active" or state == "Won" or state == "Lost" then
			clearAllMarks()
			table.clear(rolled)
			nestAlive = true
		end
		if state == "Active" then
			task.defer(rollStandingRocks)
		end
	end)
end

return BurrowerSystem
