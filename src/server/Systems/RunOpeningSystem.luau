--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local RunOpeningRules = require(ReplicatedStorage.Shared.Modules.RunOpeningRules)
local CampConstructionRules = require(ReplicatedStorage.Shared.Modules.CampConstructionRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
local DayCycle = require(script.Parent.DayCycle)
local EnemySystem = require(script.Parent.EnemySystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RaidDirector = require(script.Parent.RaidDirector)
local RunIntroSystem = require(script.Parent.RunIntroSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type RunOpeningPhase = RunOpeningRules.Phase
export type RunOpeningSnapshot = {
	phase: RunOpeningPhase,
	revision: number,
	phaseStartedAt: number,
	phaseEndsAt: number?,
}
type FuelIdentity = { item: BasePart?, enemyType: string, rawValue: number, consumed: boolean }

local RunOpeningSystem = { Priority = 102 }
local constructionCinematicToken: number? = nil
local CONFIG = GameConfig.RUN_OPENING
local PHASES = {
	BLACKOUT = CONFIG.PHASES.BLACKOUT :: RunOpeningPhase,
	COLLECT_PICKAXES = CONFIG.PHASES.COLLECT_PICKAXES :: RunOpeningPhase,
	FIRST_CONTACT = CONFIG.PHASES.FIRST_CONTACT :: RunOpeningPhase,
	RESTORE_GENERATOR = CONFIG.PHASES.RESTORE_GENERATOR :: RunOpeningPhase,
	NORMAL_RUN = CONFIG.PHASES.NORMAL_RUN :: RunOpeningPhase,
}
local ATTRIBUTES = CONFIG.ATTRIBUTES
local PICKAXES = CONFIG.PICKAXES
local INITIAL_SPAWN = CONFIG.INITIAL_SPAWN
local CORPSE_FUEL = CONFIG.CORPSE_FUEL
local RECOVERY = CONFIG.RECOVERY
local REFUELING = CONFIG.REFUELING
local CONSTRUCTION = CONFIG.CONSTRUCTION
local BRACELET = GameConfig.BRACELET_ONBOARDING
local phaseChanged = Instance.new("BindableEvent")
local firstContactScheduled = Instance.new("BindableEvent")
local currentSnapshot: RunOpeningSnapshot =
	{ phase = PHASES.BLACKOUT, revision = 0, phaseStartedAt = 0, phaseEndsAt = nil }
local lifecycleToken = 0
local firstContactHostilesNotBefore: number? = nil
local firstContactResolved = false
local raidAbortCount = 0
local nextSpawnIndex = 0
local nextFuelIdentity = 0
local starterPickaxes: { [BasePart]: boolean } = {}
-- This survives removal from the raid's living-enemy list and retains consumed identities.
local fuelLedger: { [string]: FuelIdentity } = {}
local recoveryUsedByUserId: { [number]: boolean } = {}
local recoveringByUserId: { [number]: boolean } = {}
local protectedRecoveryByUserId: { [number]: boolean } = {}
local oxygenSeededByUserId: { [number]: boolean } = {}
local initialSpawnPlacedByUserId: { [number]: boolean } = {}
local nextCharacterSpawnIndex = 0

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function getTiming(name: string): number
	return if isStudioFastMode() then CONFIG.STUDIO_FAST_MODE[name] else CONFIG[name]
end

local function getRaidTiming(name: string): number
	return if isStudioFastMode() then GameConfig.RAIDS.STUDIO_FAST_MODE[name] else GameConfig.RAIDS[name]
end

local function validateConfig()
	for name, value in
		{
			BLACKOUT_SECONDS = CONFIG.BLACKOUT_SECONDS,
			COLLECTION_SECONDS = PICKAXES.COLLECTION_SECONDS,
			SCHEDULE_POLL_SECONDS = CONFIG.SCHEDULE_POLL_SECONDS,
			STARTING_OXYGEN = REFUELING.STARTING_OXYGEN,
			DRAIN_PER_SECOND = REFUELING.DRAIN_PER_SECOND,
			VITALS_REVEAL_SECONDS = REFUELING.VITALS_REVEAL_SECONDS,
			LOST_ITEM_CHECK_SECONDS = PICKAXES.LOST_ITEM_CHECK_SECONDS,
		}
	do
		if type(value) ~= "number" or not isFinite(value) or value <= 0 then
			error(`[RunOpeningSystem] {name} must be positive and finite`, 2)
		end
	end
	if GameConfig.ENEMIES[CORPSE_FUEL.ENEMY_TYPE].corpseFuelValue ~= CORPSE_FUEL.EXPECTED_RAW_PER_CORPSE then
		error("[RunOpeningSystem] Opening corpse recovery must match actual enemy fuel", 2)
	end
end

local function publishSnapshot(snapshot: RunOpeningSnapshot)
	Workspace:SetAttribute(ATTRIBUTES.PHASE, snapshot.phase)
	Workspace:SetAttribute(ATTRIBUTES.PHASE_STARTED_AT, snapshot.phaseStartedAt)
	Workspace:SetAttribute(ATTRIBUTES.PHASE_ENDS_AT, snapshot.phaseEndsAt or 0)
	Workspace:SetAttribute(ATTRIBUTES.REVISION, snapshot.revision)
end

local function getGeneratorMarker(): BasePart?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local marker = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
	return if marker and marker:IsA("BasePart") then marker else nil
end

local function refreshPresentation(phase: RunOpeningPhase)
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local presentation = if gameMap then gameMap:FindFirstChild(CONFIG.PRESENTATION.ROOT_NAME) else nil
	if presentation == nil then
		return
	end
	local powered = phase == PHASES.NORMAL_RUN
	for _, name in { CONFIG.PRESENTATION.EMERGENCY_LIGHTS_NAME, CONFIG.PRESENTATION.POWERED_LIGHTS_NAME } do
		local group = presentation:FindFirstChild(name)
		local enabled = if name == CONFIG.PRESENTATION.POWERED_LIGHTS_NAME then powered else not powered
		if group then
			for _, descendant in group:GetDescendants() do
				if descendant:IsA("ParticleEmitter") then
					descendant.Enabled = enabled
					if not enabled then
						descendant:Clear()
					end
				elseif descendant:IsA("Beam") or descendant:IsA("Trail") or descendant:IsA("Light") then
					descendant.Enabled = enabled
				end
			end
		end
	end
end

local function transitionTo(nextPhase: RunOpeningPhase, phaseEndsAt: number?): boolean
	if not RunOpeningRules.IsTransitionAllowed(currentSnapshot.phase, nextPhase) then
		return false
	end
	currentSnapshot = {
		phase = nextPhase,
		revision = currentSnapshot.revision + 1,
		phaseStartedAt = Workspace:GetServerTimeNow(),
		phaseEndsAt = phaseEndsAt,
	}
	publishSnapshot(currentSnapshot)
	refreshPresentation(nextPhase)
	phaseChanged:Fire(table.clone(currentSnapshot))
	return true
end

local function waitUntil(targetAt: number, token: number, expectedPhase: RunOpeningPhase): boolean
	while Workspace:GetServerTimeNow() < targetAt do
		if token ~= lifecycleToken or not RunState.IsActive() or currentSnapshot.phase ~= expectedPhase then
			return false
		end
		task.wait(math.min(CONFIG.SCHEDULE_POLL_SECONDS, math.max(0, targetAt - Workspace:GetServerTimeNow())))
	end
	return token == lifecycleToken and RunState.IsActive() and currentSnapshot.phase == expectedPhase
end

local function getSafeSpawnPosition(initialOffset: Vector3?, character: Model?): Vector3?
	local marker = getGeneratorMarker()
	if marker == nil then
		return nil
	end
	local excluded: { Instance } = { WorldItemSystem.GetWorldItemsContainer() }
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(excluded, runtime)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	params.IgnoreWater = false
	params.RespectCanCollide = true
	for attempt = 1, PICKAXES.GROUND_ATTEMPTS do
		nextSpawnIndex += 1
		local angle = 2 * math.pi * (nextSpawnIndex % PICKAXES.GROUND_ATTEMPTS) / PICKAXES.GROUND_ATTEMPTS
		local radius = if character then INITIAL_SPAWN.RADIUS_STUDS else PICKAXES.SPAWN_RADIUS_STUDS
		local planar = marker.Position
			+ (
				if attempt == 1 and initialOffset
					then initialOffset
					else Vector3.new(math.cos(angle), 0, math.sin(angle)) * radius
			)
		local hit = Workspace:Raycast(
			planar + Vector3.yAxis * PICKAXES.GROUND_RAY_HEIGHT_STUDS,
			-Vector3.yAxis * PICKAXES.GROUND_RAY_DEPTH_STUDS,
			params
		)
		if hit and hit.Normal.Y >= PICKAXES.MIN_GROUND_NORMAL_Y and hit.Material ~= Enum.Material.Water then
			local clearance = if character
				then INITIAL_SPAWN.GROUND_CLEARANCE_STUDS
				else PICKAXES.GROUND_CLEARANCE_STUDS
			local candidate = hit.Position + Vector3.yAxis * clearance
			local occupied = false
			if character then
				for _, other in Players:GetPlayers() do
					local otherCharacter = other.Character
					local root = if otherCharacter and otherCharacter ~= character
						then otherCharacter:FindFirstChild("HumanoidRootPart")
						else nil
					if
						root
						and root:IsA("BasePart")
						and (root.Position - candidate).Magnitude < INITIAL_SPAWN.MIN_SEPARATION_STUDS
					then
						occupied = true
						break
					end
				end
			end
			local overlap = OverlapParams.new()
			overlap.FilterType = Enum.RaycastFilterType.Exclude
			-- Box checks never saw Terrain; skip the flat ground plates the same way.
			overlap.FilterDescendantsInstances = GroundQuery.AppendGroundExclusion(table.clone(excluded))
			overlap.RespectCanCollide = true
			overlap.MaxParts = 1
			local clearanceSize = if character then INITIAL_SPAWN.CLEARANCE_SIZE else PICKAXES.SPAWN_CLEARANCE_SIZE
			if not occupied and #Workspace:GetPartBoundsInBox(CFrame.new(candidate), clearanceSize, overlap) == 0 then
				return candidate
			end
		end
	end
	return nil
end

local function placeInitialParticipant(player: Player)
	if
		initialSpawnPlacedByUserId[player.UserId]
		or player:GetAttribute("RejoiningRun") == true
		or not RunState.IsOriginalParticipant(player)
		or not RunState.IsPlayerAliveInRun(player)
		or not ClassState.IsReady(player)
		or recoveringByUserId[player.UserId]
	then
		return
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not character or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return
	end
	local slot = nextCharacterSpawnIndex % #INITIAL_SPAWN.OFFSETS + 1
	local position = getSafeSpawnPosition(INITIAL_SPAWN.OFFSETS[slot], character)
	if position == nil then
		return
	end
	-- RunSession marks the class ready after its late-arrival loading and spawn work.
	-- Snapshot returns are excluded, and each original entitlement is placed only once.
	character:PivotTo(CFrame.new(position))
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	initialSpawnPlacedByUserId[player.UserId] = true
	nextCharacterSpawnIndex += 1
	player:SetAttribute(INITIAL_SPAWN.PLACED_ATTRIBUTE_NAME, true)
end

-- Decided by the loadout, not the acquired flag: a rejoin snapshot restored after an early
-- grant can take the bracelet away again, and then it is granted once more (full review,
-- 2026-11-25). ClassState waits for a rejoining player's restore, as placement does.
local function grantStarterBracelet(player: Player)
	if
		not BRACELET.GRANT_ON_ARRIVAL
		or not RunState.IsParticipant(player)
		or not RunState.IsPlayerAliveInRun(player)
		or not ClassState.IsReady(player)
	then
		return
	end
	local held = player:GetAttribute(`HotbarSlot{GameConfig.LOADOUT.STORAGE_SLOT}ItemType`)
	if
		type(held) == "string"
		and UpgradeCatalog.IsStorageItem(held)
		and player:GetAttribute(BRACELET.ACQUIRED_ATTRIBUTE_NAME) == true
	then
		return
	end
	LoadoutSystem.GrantStarterStorage(player, BRACELET.ITEM_TYPE)
end

local function isLostItem(item: BasePart): boolean
	if item.Parent == nil or WorldItemSystem.GetItemRoot(item) == nil then
		return true
	end
	if item:GetAttribute("State") == "Dragged" or WorldItemSystem.IsWorldItemLocked(item) then
		return false
	end
	local position = item.Position
	if not isFinite(position.X) or not isFinite(position.Y) or not isFinite(position.Z) then
		return true
	end
	local marker = getGeneratorMarker()
	local effectiveLevel = math.max(GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL, ShieldGenerator.GetLevel())
	-- While the opening walls players into the camp, anything past that wall is out of their
	-- reach. A thrown pickaxe flies through it (the wall only stops characters), and before
	-- this it counted as present out to the reveal radius, so nobody got a replacement and the
	-- opening could never finish (QA hotfix 3).
	local playableRadius = if RunOpeningRules.ShouldConfineToStartupCamp(currentSnapshot.phase)
		then WorldGeometry.GetPhysicalShieldRadius(GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL)
		else WorldGeometry.GetRevealRadius(effectiveLevel)
	if
		position.Y < GameConfig.MAP_GENERATION.TERRAIN.BOTTOM_Y
		or position.Y > GameConfig.MAP_GENERATION.TERRAIN.TOP_Y + PICKAXES.LOST_ITEM_TOP_MARGIN_STUDS
		or (
			marker ~= nil
			and Vector2.new(position.X - marker.Position.X, position.Z - marker.Position.Z).Magnitude
				> playableRadius
		)
	then
		return true
	end
	local excluded: { Instance } = { WorldItemSystem.GetWorldItemsContainer() }
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(excluded, runtime)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = excluded
	ray.RespectCanCollide = true
	local ground = Workspace:Raycast(
		position + Vector3.yAxis * PICKAXES.GROUND_RAY_HEIGHT_STUDS,
		-Vector3.yAxis * PICKAXES.GROUND_RAY_DEPTH_STUDS,
		ray
	)
	local itemCFrame = item.CFrame
	local verticalSize = math.abs(itemCFrame.RightVector.Y) * item.Size.X
		+ math.abs(itemCFrame.UpVector.Y) * item.Size.Y
		+ math.abs(itemCFrame.LookVector.Y) * item.Size.Z
	if ground and position.Y + verticalSize / 2 < ground.Position.Y - PICKAXES.BURIED_MARGIN_STUDS then
		return true
	end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	-- The ground ray above handles burial in the ground; the box looks for parts the item is inside.
	overlap.FilterDescendantsInstances = GroundQuery.AppendGroundExclusion(table.clone(excluded))
	overlap.RespectCanCollide = true
	overlap.MaxParts = 1
	return #Workspace:GetPartBoundsInBox(itemCFrame, item.Size * PICKAXES.LOST_ITEM_PROBE_SCALE, overlap) > 0
end

local function missingConnectedClaims(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if
			RunState.IsOriginalParticipant(player)
			and RunState.IsPlayerAliveInRun(player)
			and LoadoutSystem.CanAcquireStarterPickaxe(player)
		then
			count += 1
		end
	end
	return count
end

-- Living original participants still without a pickaxe. First Contact waits for these (or the
-- deadline). Before 2026-11-23 it counted players able to grab one right now, so a teammate
-- briefly in a cinematic or respawning counted as armed and the run started early (QA hotfix 4).
local function unclaimedConnectedParticipants(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if
			RunState.IsOriginalParticipant(player)
			and RunState.IsPlayerAliveInRun(player)
			and player:GetAttribute(PICKAXES.CLAIMED_ATTRIBUTE_NAME) ~= true
		then
			count += 1
		end
	end
	return count
end

local function hasConnectedPickaxeClaim(): boolean
	for _, player in Players:GetPlayers() do
		if
			RunState.IsOriginalParticipant(player)
			and RunState.IsPlayerAliveInRun(player)
			and player:GetAttribute(PICKAXES.CLAIMED_ATTRIBUTE_NAME) == true
		then
			return true
		end
	end
	return false
end

local function cleanupPickaxes()
	for item in starterPickaxes do
		starterPickaxes[item] = nil
		if item.Parent then
			WorldItemSystem.DestroyItem(item)
		end
	end
end

local function replenishPickaxes()
	local live = 0
	for item in starterPickaxes do
		if isLostItem(item) then
			starterPickaxes[item] = nil
			if item.Parent then
				WorldItemSystem.DestroyItem(item)
			end
		else
			live += 1
		end
	end
	for _ = live + 1, missingConnectedClaims() do
		local position = getSafeSpawnPosition()
		if position == nil then
			return
		end
		local item = WorldItemSystem.SpawnRequiredOpeningItem(PICKAXES.ITEM_TYPE, position)
		if item == nil then
			return
		end
		item:SetAttribute(PICKAXES.ITEM_ATTRIBUTE_NAME, true)
		starterPickaxes[item] = true
	end
end

local function seedRefuelingOxygen(player: Player)
	if not RunState.IsOriginalParticipant(player) or not RunState.IsPlayerAliveInRun(player) then
		return
	end
	if not oxygenSeededByUserId[player.UserId] then
		oxygenSeededByUserId[player.UserId] = true
		player:SetAttribute("Oxygen", REFUELING.STARTING_OXYGEN)
	end
	player:SetAttribute(REFUELING.SEEDED_ATTRIBUTE_NAME, true)
end

local function registerFuelIdentity(item: BasePart, enemyType: string, rawValue: number)
	local identity = item:GetAttribute(CORPSE_FUEL.ID_ATTRIBUTE_NAME)
	if type(identity) ~= "string" or identity == "" then
		return
	end
	local existing = fuelLedger[identity]
	if existing and existing.consumed then
		return
	end
	fuelLedger[identity] = { item = item, enemyType = enemyType, rawValue = rawValue, consumed = false }
end

local function replenishRequiredFuel()
	if ShieldGenerator.GetLevel() >= GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL then
		return
	end
	local available = 0
	local consumedRaw = 0
	for identity, record in fuelLedger do
		local item = record.item
		if item and item:GetAttribute(CORPSE_FUEL.CONSUMED_ATTRIBUTE_NAME) == true then
			record.consumed = true
		end
		if record.consumed then
			consumedRaw += record.rawValue
		else
			if item == nil or isLostItem(item) then
				if item and item.Parent then
					WorldItemSystem.DestroyItem(item)
				end
				record.item = nil
				local position = getSafeSpawnPosition()
				if position then
					record.item = EnemySystem.SpawnOpeningFuelCorpse(position, identity, record.enemyType)
				end
			end
			if record.item ~= nil then
				available += 1
			end
		end
	end
	if currentSnapshot.phase ~= PHASES.RESTORE_GENERATOR then
		return
	end
	local missing = RunOpeningRules.GetMissingRequiredFuelCount(
		GameConfig.GENERATOR.ONBOARDING_FUEL_REQUIREMENT,
		consumedRaw,
		CORPSE_FUEL.EXPECTED_RAW_PER_CORPSE,
		available
	)
	for _ = 1, missing do
		local position = getSafeSpawnPosition()
		if position == nil then
			return
		end
		nextFuelIdentity += 1
		local identity = `OpeningFallback/{lifecycleToken}/{nextFuelIdentity}`
		local item = EnemySystem.SpawnOpeningFuelCorpse(position, identity, CORPSE_FUEL.ENEMY_TYPE)
		if item == nil then
			return
		end
	end
end

local function releaseRequiredFuel()
	for _, record in fuelLedger do
		local item = record.item
		if item and item.Parent then
			item:SetAttribute(CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME, false)
			local root = WorldItemSystem.GetItemRoot(item)
			if root then
				root:SetAttribute(CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME, false)
			end
		end
	end
end

local function completePowerUp()
	if currentSnapshot.phase ~= PHASES.RESTORE_GENERATOR or not RunState.IsActive() then
		return
	end
	releaseRequiredFuel()
	Workspace:SetAttribute(CONSTRUCTION.MACHINES_STARTED_AT_ATTRIBUTE, Workspace:GetServerTimeNow())
	if transitionTo(PHASES.NORMAL_RUN, nil) then
		DayCycle.CompleteOpening()
		OnboardingAnalyticsSystem.RecordOpeningMilestone("PowerRestored")
		OnboardingAnalyticsSystem.RecordOpeningMilestone("DayOneStarted")
		for _, player in Players:GetPlayers() do
			if RunState.IsParticipant(player) then
				OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "RestoredPower")
			end
		end
	end
end

local function getFirstContactCompletionId(): string
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			local runId = player:GetAttribute("ActiveRunId")
			if type(runId) == "string" and runId ~= "" and #runId <= 96 then
				return runId
			end
		end
	end
	return `{if game.JobId ~= "" then game.JobId else "Studio"}:{lifecycleToken}`
end

local function releaseConstructionCinematic(token: number?)
	if constructionCinematicToken ~= nil and (token == nil or constructionCinematicToken == token) then
		constructionCinematicToken = nil
		RunState.SetCinematicActive(false)
	end
end

local function beginOpeningCompletion(grantCompletion: boolean, token: number)
	if
		token ~= lifecycleToken
		or not RunState.IsActive()
		or currentSnapshot.phase ~= PHASES.FIRST_CONTACT
		or firstContactResolved
	then
		return
	end
	firstContactResolved = true
	if grantCompletion then
		local completionId = getFirstContactCompletionId()
		for _, userId in RunState.GetParticipantUserIds() do
			local player = Players:GetPlayerByUserId(userId)
			if player then
				task.spawn(TutorialProgressSystem.CompleteFirstContactForUserId, userId, completionId)
				OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "CompletedFirstContact")
			end
		end
		OnboardingAnalyticsSystem.RecordOpeningMilestone("FirstContactCompleted")
	end
	task.spawn(function()
		if
			not waitUntil(Workspace:GetServerTimeNow() + getTiming("SUCCESS_HOLD_SECONDS"), token, PHASES.FIRST_CONTACT)
		then
			return
		end
		while RunState.IsCinematicActive() do
			if token ~= lifecycleToken or not RunState.IsActive() then
				return
			end
			task.wait(CONFIG.SCHEDULE_POLL_SECONDS)
		end
		-- Publish one server clock for the camera approach, construction and return.
		-- FirstContact protection lasts through the entire mandatory presentation.
		local timeline = CampConstructionRules.GetGeneratorCameraTimeline(Workspace:GetServerTimeNow())
		Workspace:SetAttribute(CONSTRUCTION.GENERATOR_STARTED_AT_ATTRIBUTE, timeline.buildAt)
		Workspace:SetAttribute(CONSTRUCTION.CAMERA.ENDS_AT_ATTRIBUTE, timeline.gameplayAt)
		Workspace:SetAttribute(CONSTRUCTION.CAMERA.STARTED_AT_ATTRIBUTE, timeline.cameraAt)
		WorldItemSystem.ReleaseParticipantDragsForCinematic()
		if not RunState.SetCinematicActive(true) then
			return
		end
		constructionCinematicToken = token
		local completed = waitUntil(timeline.gameplayAt, token, PHASES.FIRST_CONTACT)
		releaseConstructionCinematic(token)
		if not completed then
			return
		end
		-- Seed before publishing the phase revision so the status reveal never exposes the old tank.
		for _, player in Players:GetPlayers() do
			seedRefuelingOxygen(player)
		end
		Workspace:SetAttribute(
			ATTRIBUTES.VITALS_REVEAL_ENDS_AT,
			Workspace:GetServerTimeNow() + REFUELING.VITALS_REVEAL_SECONDS
		)
		if transitionTo(PHASES.RESTORE_GENERATOR, nil) then
			replenishRequiredFuel()
			if ShieldGenerator.GetLevel() >= GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL then
				completePowerUp()
			end
		end
	end)
end

local function startOpeningRaid(hostilesNotBefore: number): boolean
	if currentSnapshot.phase ~= PHASES.FIRST_CONTACT or firstContactResolved then
		return false
	end
	firstContactHostilesNotBefore = hostilesNotBefore
	return RaidDirector.StartOpeningFirstContact(hostilesNotBefore)
end

local function handleOpeningRaidOutcome(outcome: string)
	if currentSnapshot.phase ~= PHASES.FIRST_CONTACT or firstContactResolved then
		return
	end
	if outcome == "Aborted" then
		raidAbortCount += 1
	end
	local resolution = RunOpeningRules.ResolveRaidOutcome(outcome, raidAbortCount, CONFIG.RAID_RETRY_LIMIT)
	local token = lifecycleToken
	if resolution == "AdvanceWithReward" then
		beginOpeningCompletion(true, token)
	elseif resolution == "AdvanceWithoutReward" then
		beginOpeningCompletion(false, token)
	elseif resolution == "Retry" then
		local retryDelay = math.max(
			getTiming("RAID_RETRY_DELAY_SECONDS"),
			getRaidTiming("ABORTED_MESSAGE_SECONDS") + CONFIG.SCHEDULE_POLL_SECONDS
		)
		task.delay(retryDelay, function()
			if token ~= lifecycleToken or not RunState.IsActive() or currentSnapshot.phase ~= PHASES.FIRST_CONTACT then
				return
			end
			local hostilesAt = Workspace:GetServerTimeNow()
				+ getRaidTiming("WARNING_SECONDS")
				+ getRaidTiming("DROP_LEAD_SECONDS")
			if not startOpeningRaid(hostilesAt) then
				handleOpeningRaidOutcome("Aborted")
			end
		end)
	end
end

local function beginFirstContact()
	if currentSnapshot.phase ~= PHASES.COLLECT_PICKAXES then
		return
	end
	if not transitionTo(PHASES.FIRST_CONTACT, nil) then
		return
	end
	RaidDirector.ConsumeOpeningFirstContactSchedule()
	local warningAt = Workspace:GetServerTimeNow()
	local hostilesAt = warningAt + getRaidTiming("WARNING_SECONDS") + getRaidTiming("DROP_LEAD_SECONDS")
	firstContactScheduled:Fire(warningAt, hostilesAt)
	OnboardingAnalyticsSystem.RecordOpeningMilestone("FirstContactStarted")
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "FirstContactStarted")
		end
	end
	if not startOpeningRaid(hostilesAt) then
		handleOpeningRaidOutcome("Aborted")
	end
end

-- A skip moves the intro's end, so this follows the intro instead of a fixed timestamp.
-- Late arrivals are placed here too, or they would stand at a SpawnLocation until it ends.
local function waitForIntro(token: number): boolean
	while not RunIntroSystem.IsFinished() do
		if token ~= lifecycleToken or not RunState.IsActive() or currentSnapshot.phase ~= PHASES.BLACKOUT then
			return false
		end
		for _, player in Players:GetPlayers() do
			placeInitialParticipant(player)
		end
		task.wait(CONFIG.SCHEDULE_POLL_SECONDS)
	end
	return token == lifecycleToken and RunState.IsActive() and currentSnapshot.phase == PHASES.BLACKOUT
end

local function beginRunOpening()
	releaseConstructionCinematic(nil)
	lifecycleToken += 1
	local token = lifecycleToken
	firstContactHostilesNotBefore = nil
	firstContactResolved = false
	raidAbortCount = 0
	nextFuelIdentity = 0
	table.clear(fuelLedger)
	table.clear(recoveryUsedByUserId)
	table.clear(recoveringByUserId)
	table.clear(protectedRecoveryByUserId)
	table.clear(oxygenSeededByUserId)
	table.clear(initialSpawnPlacedByUserId)
	nextCharacterSpawnIndex = 0
	cleanupPickaxes()
	for _, player in Players:GetPlayers() do
		player:SetAttribute("OpeningRecoveryUsed", false)
		player:SetAttribute("OpeningRecovering", false)
		player:SetAttribute("OpeningProtectedRecovery", false)
		player:SetAttribute(REFUELING.SEEDED_ATTRIBUTE_NAME, false)
	end
	local now = Workspace:GetServerTimeNow()
	-- Blackout keeps one revision: an intro publishes its latest possible end up front.
	local introPlays = RunIntroSystem.Prepare()
	currentSnapshot = {
		phase = PHASES.BLACKOUT,
		revision = currentSnapshot.revision + 1,
		phaseStartedAt = now,
		phaseEndsAt = now + (if introPlays then RunIntroSystem.GetLatestSeconds() else getTiming("BLACKOUT_SECONDS")),
	}
	Workspace:SetAttribute(ATTRIBUTES.VITALS_REVEAL_ENDS_AT, 0)
	Workspace:SetAttribute(CONSTRUCTION.GENERATOR_STARTED_AT_ATTRIBUTE, 0)
	Workspace:SetAttribute(CONSTRUCTION.MACHINES_STARTED_AT_ATTRIBUTE, 0)
	Workspace:SetAttribute(CONSTRUCTION.CAMERA.STARTED_AT_ATTRIBUTE, 0)
	Workspace:SetAttribute(CONSTRUCTION.CAMERA.ENDS_AT_ATTRIBUTE, 0)
	publishSnapshot(currentSnapshot)
	refreshPresentation(currentSnapshot.phase)
	phaseChanged:Fire(table.clone(currentSnapshot))
	if introPlays then
		RunIntroSystem.Begin()
	end
	OnboardingAnalyticsSystem.RecordOpeningMilestone("RunStarted")
	for _, player in Players:GetPlayers() do
		placeInitialParticipant(player)
		if RunState.IsParticipant(player) then
			OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "JoinedExpedition")
		end
	end
	task.spawn(function()
		if introPlays then
			if not waitForIntro(token) then
				return
			end
		elseif not waitUntil(currentSnapshot.phaseEndsAt or now, token, PHASES.BLACKOUT) then
			return
		end
		local collectionSeconds = if isStudioFastMode()
			then CONFIG.STUDIO_FAST_MODE.COLLECTION_SECONDS
			else PICKAXES.COLLECTION_SECONDS
		-- No deadline until someone claims a pickaxe (RunOpeningRules.GetCollectionDeadline).
		transitionTo(PHASES.COLLECT_PICKAXES, nil)
		while token == lifecycleToken and RunState.IsActive() do
			local phase = currentSnapshot.phase
			for _, player in Players:GetPlayers() do
				placeInitialParticipant(player)
				grantStarterBracelet(player)
			end
			if phase == PHASES.COLLECT_PICKAXES then
				replenishPickaxes()
				local now = Workspace:GetServerTimeNow()
				local claimed = hasConnectedPickaxeClaim()
				local deadline =
					RunOpeningRules.GetCollectionDeadline(currentSnapshot.phaseEndsAt, claimed, now, collectionSeconds)
				-- Same phase, so the revision stays (StudioDebugHook reads a bump as a restart);
				-- no client shows this deadline.
				if deadline ~= currentSnapshot.phaseEndsAt then
					currentSnapshot.phaseEndsAt = deadline
					publishSnapshot(currentSnapshot)
				end
				if
					RunOpeningRules.ShouldBeginFirstContact(
						now,
						deadline or math.huge,
						unclaimedConnectedParticipants(),
						claimed
					)
				then
					beginFirstContact()
				end
			elseif phase == PHASES.FIRST_CONTACT or phase == PHASES.RESTORE_GENERATOR or phase == PHASES.NORMAL_RUN then
				replenishPickaxes()
				for _, player in Players:GetPlayers() do
					if firstContactResolved and phase ~= PHASES.FIRST_CONTACT then
						seedRefuelingOxygen(player)
					end
				end
				if phase ~= PHASES.NORMAL_RUN then
					replenishRequiredFuel()
				end
			end
			task.wait(PICKAXES.LOST_ITEM_CHECK_SECONDS)
		end
	end)
end

function RunOpeningSystem.GetSnapshot(): RunOpeningSnapshot
	return table.clone(currentSnapshot)
end
function RunOpeningSystem.GetPhase(): RunOpeningPhase
	return currentSnapshot.phase
end
function RunOpeningSystem.OnPhaseChanged(callback: (RunOpeningSnapshot) -> ()): RBXScriptConnection
	return phaseChanged.Event:Connect(callback)
end
function RunOpeningSystem.OnFirstContactScheduled(callback: (number, number) -> ()): RBXScriptConnection
	return firstContactScheduled.Event:Connect(callback)
end
function RunOpeningSystem.GetFirstContactHostilesNotBefore(): number?
	return firstContactHostilesNotBefore
end
function RunOpeningSystem.IsOpeningActive(): boolean
	return RunState.IsActive() and currentSnapshot.phase ~= PHASES.NORMAL_RUN
end
function RunOpeningSystem.IsVitalsProtected(): boolean
	return RunState.IsActive() and RunOpeningRules.ShouldProtectVitals(currentSnapshot.phase)
end

function RunOpeningSystem.TryBeginRecovery(player: Player): boolean
	local userId = player.UserId
	if
		not RunState.IsActive()
		or not RunState.IsParticipant(player)
		or player.Parent ~= Players
		or recoveringByUserId[userId]
	then
		return false
	end
	local protected = RunOpeningRules.ShouldProtectVitals(currentSnapshot.phase)
	if not protected and (currentSnapshot.phase ~= PHASES.RESTORE_GENERATOR or recoveryUsedByUserId[userId]) then
		return false
	end
	if not protected then
		recoveryUsedByUserId[userId] = true
		player:SetAttribute("OpeningRecoveryUsed", true)
	end
	recoveringByUserId[userId] = true
	protectedRecoveryByUserId[userId] = protected
	player:SetAttribute("OpeningProtectedRecovery", protected)
	player:SetAttribute("OpeningRecovering", true)
	return true
end

function RunOpeningSystem.ResolveRecovery(player: Player, recovered: boolean)
	local userId = player.UserId
	if not recoveringByUserId[userId] then
		return
	end
	local wasProtected = protectedRecoveryByUserId[userId] == true
	recoveringByUserId[userId] = nil
	protectedRecoveryByUserId[userId] = nil
	player:SetAttribute("OpeningRecovering", false)
	player:SetAttribute("OpeningProtectedRecovery", false)
	if recovered and player.Parent == Players then
		-- An accepted recovery remains valid even if the last corpse powers the generator during respawn.
		if not wasProtected then
			oxygenSeededByUserId[userId] = true
			player:SetAttribute(REFUELING.SEEDED_ATTRIBUTE_NAME, true)
			player:SetAttribute("Oxygen", REFUELING.STARTING_OXYGEN)
		elseif firstContactResolved and currentSnapshot.phase ~= PHASES.FIRST_CONTACT then
			oxygenSeededByUserId[userId] = true
			player:SetAttribute(REFUELING.SEEDED_ATTRIBUTE_NAME, true)
			player:SetAttribute("Oxygen", REFUELING.STARTING_OXYGEN)
		end
	end
end

function RunOpeningSystem.IsRecoveringUserId(userId: number): boolean
	return recoveringByUserId[userId] == true
end
function RunOpeningSystem.GetRecoveryCFrame(character: Model?): CFrame?
	local position = getSafeSpawnPosition(nil, character)
	return if position then CFrame.new(position) else nil
end

function RunOpeningSystem.Init()
	validateConfig()
	Workspace:SetAttribute(CONSTRUCTION.GENERATOR_STARTED_AT_ATTRIBUTE, 0)
	Workspace:SetAttribute(CONSTRUCTION.MACHINES_STARTED_AT_ATTRIBUTE, 0)
	Workspace:SetAttribute(CONSTRUCTION.CAMERA.STARTED_AT_ATTRIBUTE, 0)
	Workspace:SetAttribute(CONSTRUCTION.CAMERA.ENDS_AT_ATTRIBUTE, 0)
	publishSnapshot(currentSnapshot)
	Workspace:SetAttribute(ATTRIBUTES.VITALS_REVEAL_ENDS_AT, 0)
	EnemySystem.OnOpeningCorpseRegistered(registerFuelIdentity)
	ShieldGenerator.OnLevelChanged(function(level)
		if level >= GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL then
			completePowerUp()
		end
	end)
	ShieldGenerator.OnFuelAccepted(function(_player, _itemType, _amount, item)
		local identity = item:GetAttribute(CORPSE_FUEL.ID_ATTRIBUTE_NAME)
		local record = if type(identity) == "string" then fuelLedger[identity] else nil
		if record then
			record.consumed = true
		end
	end)
	RaidDirector.OnRaidFinished(function(_raidId, raidNumber, outcome)
		if raidNumber == 1 then
			handleOpeningRaidOutcome(outcome)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		recoveringByUserId[player.UserId] = nil
		protectedRecoveryByUserId[player.UserId] = nil
	end)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			beginRunOpening()
		elseif state == "Won" or state == "Lost" then
			releaseConstructionCinematic(nil)
			lifecycleToken += 1
			cleanupPickaxes()
			releaseRequiredFuel()
			table.clear(recoveringByUserId)
			table.clear(protectedRecoveryByUserId)
		end
	end)
end

return RunOpeningSystem
