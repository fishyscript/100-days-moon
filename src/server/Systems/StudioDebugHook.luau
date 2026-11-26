--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local CommandRules = require(ReplicatedStorage.Shared.Modules.StudioDebugCommandRules)
local DayTransitionRules = require(ReplicatedStorage.Shared.Modules.DayTransitionRules)
local GrinderIntakeRules = require(ReplicatedStorage.Shared.Modules.GrinderIntakeRules)
local HeldToolRules = require(ReplicatedStorage.Shared.Modules.HeldToolRules)
local RunModeRules = require(ReplicatedStorage.Shared.Modules.RunModeRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local DevAccess = require(ServerScriptService.ServerShared.DevPanel.DevAccess)
local CraftingSystem = require(script.Parent.CraftingSystem)
local CraftingFlowSystem = require(script.Parent.CraftingFlowSystem)
local DayCycle = require(script.Parent.DayCycle)
local LootCacheSystem = require(script.Parent.LootCacheSystem)
local EnemySystem = require(script.Parent.EnemySystem)
local GrinderSystem = require(script.Parent.GrinderSystem)
local HeldToolSystem = require(script.Parent.HeldToolSystem)
local IndexSystem = require(script.Parent.IndexSystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local MeteorShowerSystem = require(script.Parent.MeteorShowerSystem)
local MiningSystem = require(script.Parent.MiningSystem)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RaidDirector = require(script.Parent.RaidDirector)
local RescueSystem = require(script.Parent.RescueSystem)
local RunIntroSystem = require(script.Parent.RunIntroSystem)
local RunOpeningSystem = require(script.Parent.RunOpeningSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local SignalBeaconSystem = require(script.Parent.SignalBeaconSystem)
local BurrowerSystem = require(script.Parent.BurrowerSystem)
local LavaTubeSystem = require(script.Parent.LavaTubeSystem)
local NestSystem = require(script.Parent.NestSystem)
local POIEncounterSystem = require(script.Parent.POIEncounterSystem)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

local StudioDebugHook = { Priority = 120 }
local CONFIG = GameConfig.STUDIO_TEST.DEBUG_HOOK
local SHIELD_COLLAPSE = GameConfig.GENERATOR.PRESENTATION.SHIELD_COLLAPSE
local OPENING = GameConfig.RUN_OPENING
local PHASES = OPENING.PHASES
local PHASE_ORDER: { [string]: number } = {
	[PHASES.BLACKOUT] = 1,
	[PHASES.COLLECT_PICKAXES] = 2,
	[PHASES.FIRST_CONTACT] = 3,
	[PHASES.RESTORE_GENERATOR] = 4,
	[PHASES.NORMAL_RUN] = 5,
}
local RAID = GameConfig.RAIDS
-- The coal stand point reuses the opening's character spawn grounding and clearance.
local STAND = OPENING.INITIAL_SPAWN
local GROUND = OPENING.PICKAXES
local initialized = false
local running = false
local revision = 0
local lifecycle = 0
local cancellation = "LifecycleChanged"
local firstContactOutcome: string? = nil
-- The dev panel's sender while its job runs (one job at a time): commands prefer this player
-- (docs/specs/dev-panel.md). Nil for Studio attribute commands, which use the first player.
local currentActor: Player? = nil

export type Finished = (ok: boolean, detail: string) -> ()

type Job = {
	revision: number,
	lifecycle: number,
	phase: string,
	phaseRevision: number,
	phaseStartedAt: number,
	detail: string,
	raidId: string?,
	targetDay: number?,
	startDay: number?,
	deliveredCount: number?,
	repositioned: boolean,
	coalTarget: number?,
	coalDelivered: number,
	coalStarting: number?,
	coalPiece: BasePart?,
	coalPlayer: Player?,
	coalDropId: string?,
	coalClaimed: boolean,
	coalNextAt: number?,
	coalNodeId: string?,
}

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

-- Commands run in Studio fast mode, or in a dev run the panel started.
local function canRun(): boolean
	return DevAccess.CanUseDebugHelpers()
end

-- Players in the order commands should pick them: the panel's sender first, then the rest.
local function candidates(): { Player }
	local players = Players:GetPlayers()
	local actor = currentActor
	if actor == nil or actor.Parent ~= Players then
		return players
	end
	local ordered: { Player } = { actor }
	for _, player in players do
		if player ~= actor then
			table.insert(ordered, player)
		end
	end
	return ordered
end

local function publish(status: string, detail: string, requestRevision: number): ()
	-- A newer Busy/invalid response wins over an older job's progress. A job's terminal
	-- result takes a fresh revision first (see readCommand), so it always lands.
	if requestRevision ~= revision then
		return
	end
	-- Live dev panel jobs report through their callback; only Studio publishes these attributes.
	if not RunService:IsStudio() then
		return
	end
	Workspace:SetAttribute(CONFIG.DETAIL_ATTRIBUTE, detail)
	Workspace:SetAttribute(CONFIG.STATUS_ATTRIBUTE, status)
	Workspace:SetAttribute(CONFIG.REVISION_ATTRIBUTE, requestRevision)
end

local function checkJob(job: Job): ()
	if not canRun() then
		error("Gate:StudioFastModeOff", 0)
	end
	if not RunState.IsActive() then
		error(`RunEnded:{job.phase}:{job.detail}`, 0)
	end
	if job.lifecycle ~= lifecycle then
		error(cancellation, 0)
	end
	local snapshot = RunOpeningSystem.GetSnapshot()
	if
		snapshot.revision - job.phaseRevision ~= PHASE_ORDER[snapshot.phase] - PHASE_ORDER[job.phase]
		or (snapshot.phase == PHASES.BLACKOUT and snapshot.revision ~= job.phaseRevision)
	then
		error("OpeningRestarted", 0)
	end
	if snapshot.phase ~= job.phase then
		job.phase = snapshot.phase
		job.phaseStartedAt = os.clock()
	end
	job.phaseRevision = snapshot.revision
	if os.clock() - job.phaseStartedAt >= CONFIG.PHASE_TIMEOUT_SECONDS then
		error(`Timeout:{job.phase}:{job.detail}`, 0)
	end
end

local function getParticipant(requireAction: boolean): (Player?, BasePart?)
	for _, player in candidates() do
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if
			RunState.IsPlayerAliveInRun(player)
			and root
			and root:IsA("BasePart")
			and (not requireAction or (RunState.CanPlayerAct(player) and WorldItemSystem.GetDraggedItem(player) == nil))
		then
			return player, root
		end
	end
	return nil, nil
end

local function findWorldItem(attribute: string): BasePart?
	-- Re-resolve every poll: opening recovery can replace a corpse with a new handle.
	for _, instance in WorldItemSystem.GetWorldItemsContainer():GetChildren() do
		local handle = WorldItemSystem.ResolveItemHandle(instance)
		if
			handle
			and handle:GetAttribute(attribute) == true
			and handle:GetAttribute("State") == "World"
			and handle:GetAttribute("DragOwnerUserId") == 0
		then
			return handle
		end
	end
	return nil
end

local function claimPickaxes(job: Job): string
	local detail = "WaitingForEligiblePickaxeClaim"
	for _, player in Players:GetPlayers() do
		checkJob(job)
		if RunOpeningSystem.GetPhase() ~= PHASES.COLLECT_PICKAXES then
			break
		end
		if LoadoutSystem.CanAcquireStarterPickaxe(player) then
			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			local item = findWorldItem(OPENING.PICKAXES.ITEM_ATTRIBUTE_NAME)
			if item and root and root:IsA("BasePart") then
				if not WorldItemSystem.SetItemCFrame(item, root.CFrame) then
					error("PickaxeMoveRefused", 0)
				end
				local itemRevision = item:GetAttribute("Revision")
				if type(itemRevision) ~= "number" then
					error("PickaxeMissingRevision", 0)
				end
				local acquired, reason = WorldItemSystem.TryPickupLoadoutItem(player, item, itemRevision)
				detail = if acquired then "PickaxeClaimed" else `PickaxePickupRefused:{reason}`
			else
				detail = "WaitingForGroundPickaxeOrCharacter"
			end
		end
	end
	return detail
end

local function clearFirstContact(job: Job): string
	-- An Aborted attempt does not end FirstContact: RunOpeningSystem may retry raid 1 with
	-- the same id, so keep clearing. The runCommand phase checks catch a fallback advance.
	if firstContactOutcome == "Cleared" then
		return "Cinematic"
	end
	if RunState.IsCinematicActive() then
		return "Cinematic"
	end
	local player = getParticipant(false)
	if player == nil then
		return "WaitingForLivingParticipant"
	end
	local prefix = `Raid/{RAID.SCHEDULE[1].id}/`
	for _, instance in CollectionService:GetTagged(GameConfig.ENEMIES.TAG_NAME) do
		checkJob(job)
		local source = instance:GetAttribute(RAID.PRESENTATION.ENEMY_SOURCE_ATTRIBUTE_NAME)
		if
			instance:IsA("Model")
			and type(source) == "string"
			and string.sub(source, 1, #prefix) == prefix
			and EnemySystem.IsAlive(instance)
		then
			local humanoid = instance:FindFirstChildOfClass("Humanoid")
			local before = if humanoid then humanoid.Health else 0
			local result = EnemySystem.Damage(instance, CONFIG.HOSTILE_KILL_DAMAGE, player)
			if not result.applied then
				error(`FirstContact:DamageNotApplied:{source}`, 0)
			end
			-- Damage supplies settlement credit; melee's accepted-hit observations live outside it.
			TutorialProgressSystem.RecordAcceptedAction(player, "HitEnemy", {
				weaponId = UpgradeCatalog.GetStartingPickaxeItemType(),
			})
			OnboardingAnalyticsSystem.RecordCombatAction(
				player,
				"Hit",
				if humanoid then math.max(0, before - humanoid.Health) else 0,
				source
			)
			if result.killed then
				OnboardingAnalyticsSystem.RecordCombatAction(player, "Kill", nil, source)
			end
		end
	end
	return if firstContactOutcome == "Aborted" then "WaitingForFirstContactRetry" else "WaitingForHostilesOrRaidClear"
end

local function deliverFuel(job: Job): string
	if ShieldGenerator.GetLevel() >= GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL then
		return "WaitingForNormalRun"
	end
	if RunState.IsCinematicActive() then
		return "Cinematic"
	end
	if ShieldGenerator.IsFuelIntakeBlocked() then
		return "FuelBlocked:NearbyAliens"
	end
	local map = Workspace:FindFirstChild(RAID.GAME_MAP_NAME)
	if
		not map
		or map:GetAttribute(
				`{GameConfig.MAP_GENERATION.ATTRIBUTES.LEVEL_READY_PREFIX}{GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL}`
			)
			~= true
	then
		return "FuelBlocked:WorldLevelNotReady"
	end
	local intake = ShieldGenerator.GetFuelIntakeCFrame()
	local item = findWorldItem(OPENING.CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME)
	local player, root = getParticipant(true)
	if not player or not root then
		return "FuelBlocked:NoEligibleParticipant"
	end
	if not intake or not item then
		return "WaitingForIntakeOrRequiredCorpse"
	end
	local character = player.Character
	if not character then
		return "WaitingForCharacter"
	end
	-- One safe move near camp if necessary (or after an obstructed delivery).
	-- Keep the ordinary drag's distance/obstruction checks and never teleport into the intake.
	if
		not job.repositioned
		and (
			(root.Position - intake.Position).Magnitude > GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE
			or job.detail == "FuelNotConsumed:ObstructedOrOutsideIntake"
		)
	then
		local recovery = RunOpeningSystem.GetRecoveryCFrame(character)
		if recovery == nil then
			return "FuelBlocked:NoSafeCarryPosition"
		end
		character:PivotTo(recovery)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		job.repositioned = true
	end
	checkJob(job)
	if not WorldItemSystem.SetItemCFrame(item, root.CFrame) then
		error("FuelMoveRefused", 0)
	end
	-- Guard pickup too: external observation callbacks can throw after ownership is acquired.
	local delivered, detail = pcall(function(): string
		local acquired, dragRevision, reason = WorldItemSystem.TryBeginDrag(player, item)
		if not acquired then
			return `FuelPickupRefused:{reason}`
		end
		-- No yield between pickup and release: preserve revision/interactor and avoid the watchdog.
		WorldItemSystem.EndDrag(player, dragRevision, intake.Position)
		return "FuelNotConsumed:ObstructedOrOutsideIntake"
	end)
	if not delivered then
		if WorldItemSystem.GetDraggedItem(player) == item then
			local itemRevision = item:GetAttribute("Revision")
			if type(itemRevision) == "number" then
				pcall(WorldItemSystem.EndDrag, player, itemRevision, nil)
			end
		end
		error(`FuelDragError:{detail}`, 0)
	end
	return detail
end

local function coalRejection(): string?
	if RunOpeningSystem.GetPhase() ~= PHASES.NORMAL_RUN or not DayCycle.HasCompletedOpening() then
		return "NotNormalRun"
	elseif not RunState.IsActive() then
		return "RunNotActive"
	elseif RunState.IsCinematicActive() then
		return "Cinematic"
	elseif not ShieldGenerator.IsActive() then
		return "GrinderUnpowered"
	elseif Workspace:GetAttribute(OPENING.CONSTRUCTION.MACHINES_READY_ATTRIBUTE) == false then
		return "MachinesNotReady"
	end
	return nil
end

local function findLooseCoal(dropId: string?): BasePart?
	local best: BasePart? = nil
	for _, instance in WorldItemSystem.GetWorldItemsContainer():GetChildren() do
		local item = WorldItemSystem.ResolveItemHandle(instance)
		if item == nil or not item:IsDescendantOf(Workspace) then
			continue
		end
		local itemType = item:GetAttribute("ItemType")
		if
			(itemType ~= "Coal_Fragment" and itemType ~= "Coal_Chunk")
			or item:GetAttribute("State") ~= "World"
			or item:GetAttribute("DragOwnerUserId") ~= 0
			or item:GetAttribute(GameConfig.CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME) ~= nil
			or WorldItemSystem.IsWorldItemLocked(item)
			or (dropId ~= nil and item:GetAttribute("OpeningCoalDropId") ~= dropId)
		then
			continue
		end
		local required = item:GetAttribute("OpeningRequiredCoal") == true
		local bestRequired = best ~= nil and best:GetAttribute("OpeningRequiredCoal") == true
		if
			best == nil
			or (required and not bestRequired)
			or (
				required == bestRequired
				and itemType == "Coal_Fragment"
				and best:GetAttribute("ItemType") ~= "Coal_Fragment"
			)
		then
			best = item
		end
	end
	return best
end

local function findCoalNode(position: Vector3, nodeId: string?): Model?
	local best: Model? = nil
	local bestDistance = math.huge
	local bestRequired = false
	for _, instance in CollectionService:GetTagged("OreNode") do
		local stage = instance:GetAttribute("Stage")
		if
			not instance:IsA("Model")
			or not instance:IsDescendantOf(Workspace)
			or instance:GetAttribute("OreType") ~= "Coal"
			or instance:GetAttribute("WorldBandReady") ~= true
			or (stage ~= "Large" and stage ~= "Medium" and stage ~= "Small")
		then
			continue
		end
		-- Stages replace the Model. Resolve the stable identity again before every hit.
		if nodeId ~= nil and instance:GetAttribute("NodeId") == nodeId then
			return instance
		end
		local required = instance:GetAttribute("OpeningRequiredCoal") == true
		local distance = (instance:GetPivot().Position - position).Magnitude
		if best == nil or (required and not bestRequired) or (required == bestRequired and distance < bestDistance) then
			best, bestDistance, bestRequired = instance, distance, required
		end
	end
	return best
end

-- The drag ray runs from the root to the capture center. The tray only captures through its
-- open local -Z face, so a root qualifies only if that ray enters through the face: above the
-- lip, between the side walls, and within drag reach.
local function isFrontApproach(position: Vector3, capture: CFrame, size: Vector3): boolean
	return (position - capture.Position).Magnitude <= GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE
		and GrinderIntakeRules.IntersectFrontSegment(position, capture.Position, capture, size) ~= nil
end

local function faceCapture(position: Vector3, center: Vector3): CFrame
	return CFrame.lookAt(position, Vector3.new(center.X, position.Y, center.Z))
end

-- A grounded, clear stand point in front of the open face, else the first opening recovery
-- point that also approaches through the face. nil when neither exists this poll.
local function findCoalStand(character: Model, capture: CFrame, size: Vector3): CFrame?
	local excluded: { Instance } = { WorldItemSystem.GetWorldItemsContainer() }
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(excluded, runtime)
	end
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(excluded, other.Character)
		end
	end
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = excluded
	ray.IgnoreWater = false
	ray.RespectCanCollide = true
	local front = (capture * CFrame.new(0, 0, -(size.Z / 2 + CONFIG.COAL_CARRY_STANDOFF_STUDS))).Position
	-- Cast down from above the tray top (one capture height over its center) to the floor in front.
	local hit =
		Workspace:Raycast(front + Vector3.yAxis * size.Y, Vector3.new(0, -GROUND.GROUND_RAY_DEPTH_STUDS, 0), ray)
	if hit and hit.Normal.Y >= GROUND.MIN_GROUND_NORMAL_Y and hit.Material ~= Enum.Material.Water then
		local stand = hit.Position + Vector3.yAxis * STAND.GROUND_CLEARANCE_STUDS
		local overlap = OverlapParams.new()
		overlap.FilterType = Enum.RaycastFilterType.Exclude
		-- The stand box sits on the ground; the flat ground plates are not blockers.
		overlap.FilterDescendantsInstances = GroundQuery.AppendGroundExclusion(table.clone(excluded))
		overlap.RespectCanCollide = true
		overlap.MaxParts = 1
		if
			#Workspace:GetPartBoundsInBox(CFrame.new(stand), STAND.CLEARANCE_SIZE, overlap) == 0
			and isFrontApproach(stand, capture, size)
		then
			return faceCapture(stand, capture.Position)
		end
	end
	-- Each call advances the opening's ring bearing, so later calls try other candidates.
	for _ = 1, GROUND.GROUND_ATTEMPTS do
		local recovery = RunOpeningSystem.GetRecoveryCFrame(character)
		if recovery == nil then
			break
		end
		if isFrontApproach(recovery.Position, capture, size) then
			return faceCapture(recovery.Position, capture.Position)
		end
	end
	return nil
end

-- Returns a Running detail instead of carrying when no front approach exists yet; the job
-- retries on the next poll until its timeout.
local function carryCoal(
	job: Job,
	item: BasePart,
	player: Player,
	root: BasePart,
	capture: CFrame,
	size: Vector3,
	retry: boolean
): string?
	local character = player.Character
	if character == nil then
		error("CoalBlocked:NoCharacter", 0)
	end
	-- At most one move per piece: when the root can't approach the open face, or after an
	-- unclaimed attempt.
	if not job.repositioned and (retry or not isFrontApproach(root.Position, capture, size)) then
		local stand = findCoalStand(character, capture, size)
		if stand == nil then
			return "CoalBlocked:NoFrontStandPoint"
		end
		character:PivotTo(stand)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		job.repositioned = true
	end
	if not isFrontApproach(root.Position, capture, size) then
		return "CoalBlocked:NoFrontApproach"
	end
	checkJob(job)
	if not WorldItemSystem.SetItemCFrame(item, root.CFrame) then
		error("CoalMoveRefused", 0)
	end
	local center = capture.Position
	local ok, detail = pcall(function(): string?
		local acquired, dragRevision, reason = WorldItemSystem.TryBeginDrag(player, item)
		if not acquired then
			return `PickupRefused:{reason}`
		end
		-- Two legs on the ordinary drag path (clamp, root raycast, clearance sweep): lift to just
		-- over the capture, then descend through the open top, as a player lifts coal over the
		-- lip. Pickup and release never yield.
		local lift = center + Vector3.yAxis * (size.Y / 2 + item.Size.Y / 2)
		WorldItemSystem.UpdateDrag(player, dragRevision, lift, true)
		-- The grinder's drag callback may already have claimed and released it over the capture.
		if WorldItemSystem.GetDraggedItem(player) == item then
			WorldItemSystem.EndDrag(player, dragRevision, center)
		end
		return nil
	end)
	if not ok then
		if WorldItemSystem.GetDraggedItem(player) == item then
			local itemRevision = item:GetAttribute("Revision")
			if type(itemRevision) == "number" then
				pcall(WorldItemSystem.EndDrag, player, itemRevision, nil)
			end
		end
		error(`CoalDragError:{detail}`, 0)
	elseif detail then
		error(detail, 0)
	end
	job.coalPiece, job.coalPlayer = item, player
	local dropId = item:GetAttribute("OpeningCoalDropId")
	job.coalDropId = if type(dropId) == "string" then dropId else nil
	return nil
end

local function observeCoalClaim(job: Job): boolean
	local item, player = job.coalPiece, job.coalPlayer
	if
		item
		and player
		and item:GetAttribute(GameConfig.CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME) == player.UserId
		and WorldItemSystem.IsWorldItemLocked(item)
	then
		job.coalClaimed = true
		job.coalDelivered += 1
		job.phaseStartedAt = os.clock()
		return true
	end
	return false
end

local function deliverCoal(job: Job): (boolean, string)
	local rejection = coalRejection()
	if rejection then
		error(rejection, 0)
	end
	local progress = `Delivered={job.coalDelivered}/{job.coalTarget}:StartingCoal={job.coalStarting or "Unknown"}`
	local item = job.coalPiece
	if item then
		if job.coalClaimed then
			if not item:IsDescendantOf(Workspace) and item:GetAttribute("OpeningCoalProcessed") == true then
				job.coalPiece, job.coalPlayer, job.coalDropId = nil, nil, nil
				job.coalClaimed = false
				job.coalNextAt = os.clock() + CONFIG.COAL_PIECE_GAP_SECONDS
			elseif
				not item:IsDescendantOf(Workspace)
				or not WorldItemSystem.IsWorldItemLocked(item)
				or item:GetAttribute(GameConfig.CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME)
					~= assert(job.coalPlayer).UserId
			then
				error("ClaimLost", 0)
			end
			return false, `{progress}:WaitingForProcessing`
		elseif observeCoalClaim(job) then
			return false, `Delivered={job.coalDelivered}/{job.coalTarget}:StartingCoal={job.coalStarting}`
		end
		-- Required-drop recovery may replace the handle while we wait for an unclaimed piece.
		local replacement = if job.coalDropId then findLooseCoal(job.coalDropId) else nil
		if replacement and replacement ~= item then
			item = replacement
		elseif
			job.repositioned
			or not item:IsDescendantOf(Workspace)
			or WorldItemSystem.IsWorldItemLocked(item)
			or item:GetAttribute("State") ~= "World"
			or item:GetAttribute("DragOwnerUserId") ~= 0
			or item:GetAttribute(GameConfig.CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME) ~= nil
		then
			return false, `{progress}:NotClaimed:ObstructedOrOutsideCapture`
		end
	elseif job.coalNextAt then
		if os.clock() < job.coalNextAt then
			return false, `{progress}:Gap`
		end
		if job.coalDelivered == job.coalTarget then
			return true, `Delivered={job.coalDelivered}`
		end
		job.coalNextAt = nil
		job.repositioned = false
		job.phaseStartedAt = os.clock()
	end

	local player, root = getParticipant(true)
	if player == nil or root == nil then
		return false, `{progress}:CoalBlocked:NoEligibleParticipant`
	end
	if job.coalStarting == nil then
		local starting = player:GetAttribute(`{GameConfig.CRAFTING.MATERIAL_ATTRIBUTE_PREFIX}Coal`)
		job.coalStarting = if type(starting) == "number" then starting else 0
	end
	local capture, captureSize = GrinderSystem.GetCaptureCFrame()
	if capture == nil or captureSize == nil then
		return false, `{progress}:WaitingForGrinderCapture`
	end
	local retry = item ~= nil
	item = item or findLooseCoal(nil)
	if item == nil then
		local equipped = LoadoutSystem.GetEquippedItemType(player)
		if equipped == nil or UpgradeCatalog.GetPickaxeStats(equipped) == nil then
			LoadoutSystem.EquipSlot(player, GameConfig.LOADOUT.PICKAXE_SLOT)
			equipped = LoadoutSystem.GetEquippedItemType(player)
			if equipped == nil or UpgradeCatalog.GetPickaxeStats(equipped) == nil then
				error("MiningRefused:NotEquipped", 0)
			end
		end
		local node = findCoalNode(capture.Position, job.coalNodeId)
		if node == nil then
			error("NoLooseCoal:NoEligibleCoalNode", 0)
		end
		local nodeId = node:GetAttribute("NodeId")
		job.coalNodeId = if type(nodeId) == "string" then nodeId else nil
		local accepted, reason = MiningSystem.StudioMineNode(player, node)
		if not accepted and reason ~= "Cooldown" then
			error(`MiningRefused:{reason}`, 0)
		end
		return false, `{progress}:Mining:{reason}`
	end
	local blocked = carryCoal(job, item, player, root, capture, captureSize, retry)
	if blocked then
		return false, `{progress}:{blocked}`
	end
	observeCoalClaim(job)
	return false,
		`Delivered={job.coalDelivered}/{job.coalTarget}:StartingCoal={job.coalStarting}:{if job.coalClaimed
			then "WaitingForProcessing"
			else "NotClaimed:ObstructedOrOutsideCapture"}`
end

-- Only StartRaid needs an idle director. Day boundaries cross running raids naturally:
-- a waiting raid re-reads the banner deadline and the queue keeps the higher-day raid.
-- One fuel item carried into the generator through the ordinary drag, so the intake's own
-- accept path runs (fuel credit, the GeneratorFuelBurst packet, tutorial observations). It
-- takes the nearest loose fuel item, or spawns one emergency fuel cell when there is none.
local function deliverFuelItem(job: Job): string
	if ShieldGenerator.IsFuelIntakeBlocked() then
		error("FuelBlocked:NearbyAliens", 0)
	end
	local intake = ShieldGenerator.GetFuelIntakeCFrame()
	local player, root = getParticipant(true)
	if not player or not root then
		error("FuelBlocked:NoEligibleParticipant", 0)
	end
	local character = player.Character
	if not intake or not character then
		error("WaitingForIntakeOrCharacter", 0)
	end
	-- Keep the ordinary drag's distance check: stand at the camp's recovery point if far.
	if (root.Position - intake.Position).Magnitude > GameConfig.WORLD_ITEMS.MAX_DRAG_DISTANCE then
		local recovery = RunOpeningSystem.GetRecoveryCFrame(character)
		if recovery == nil then
			error("FuelBlocked:NoSafeCarryPosition", 0)
		end
		character:PivotTo(recovery)
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	local item: BasePart? = nil
	local nearest = math.huge
	for _, instance in WorldItemSystem.GetWorldItemsContainer():GetChildren() do
		local handle = WorldItemSystem.ResolveItemHandle(instance)
		local fuelValue = if handle then handle:GetAttribute("FuelValue") else nil
		if
			handle
			and type(fuelValue) == "number"
			and fuelValue > 0
			and handle:GetAttribute("State") == "World"
			and handle:GetAttribute("DragOwnerUserId") == 0
		then
			local distance = (handle.Position - root.Position).Magnitude
			if distance < nearest then
				item, nearest = handle, distance
			end
		end
	end
	if item == nil then
		item = WorldItemSystem.SpawnItem(OPENING.EMERGENCY_FUEL.ITEM_TYPE, root.Position, player)
	end
	local fuel = item
	if fuel == nil then
		error("FuelSpawnRefused", 0)
	end
	checkJob(job)
	if not WorldItemSystem.SetItemCFrame(fuel, root.CFrame) then
		error("FuelMoveRefused", 0)
	end
	local acquired, dragRevision, reason = WorldItemSystem.TryBeginDrag(player, fuel)
	if not acquired then
		error(`FuelPickupRefused:{reason}`, 0)
	end
	-- No yield between pickup and release, as for the opening's corpses.
	WorldItemSystem.EndDrag(player, dragRevision, intake.Position)
	local deadline = os.clock() + CONFIG.FUEL_CONSUME_WAIT_SECONDS
	while fuel:IsDescendantOf(Workspace) and os.clock() < deadline do
		task.wait(CONFIG.POLL_SECONDS)
	end
	if fuel:IsDescendantOf(Workspace) then
		error("FuelNotConsumed:ObstructedOrOutsideIntake", 0)
	end
	return `Level={ShieldGenerator.GetLevel()}:Fuel={math.floor(ShieldGenerator.GetFuelPercent() + 0.5)}`
end

local function firstLivingParticipant(): Player?
	for _, player in candidates() do
		if RunState.IsPlayerAliveInRun(player) then
			return player
		end
	end
	return nil
end

-- CraftAndUse:<recipe index>: the real CraftingSystem.TryCraft, then WorldItemSystem.TryUseUpgradeItem
-- for an upgrade output or TryPickupLoadoutItem for a held tool (the Repair Hammer, Scanner), for
-- the first living participant. The fabricator menu and the Use key can't be driven in a locked
-- Studio, so this tops up the shared materials, holds the crafting session flag for the
-- non-yielding TryCraft only, and stands the player beside the output.
local function craftAndUse(job: Job, recipeIndex: number): string
	local recipes: { [string]: { index: number, outputItemType: string, costs: { [string]: number } } } =
		GameConfig.CRAFTING.RECIPES :: any
	local recipeId: string? = nil
	for id, candidate in recipes do
		if candidate.index == recipeIndex then
			recipeId = id
		end
	end
	if recipeId == nil then
		error(`UnknownRecipe:{recipeIndex}`, 0)
	end
	local recipe = recipes[recipeId :: string]
	local heldTool = HeldToolRules.IsHeldTool(recipe.outputItemType, GameConfig.HELD_TOOLS.ITEM_KINDS)
	if not heldTool and not UpgradeCatalog.IsUpgradeOutput(recipe.outputItemType) then
		error(`NotAnUpgradeOutput:{recipeId}`, 0)
	end
	local player = assert(firstLivingParticipant(), "NoLivingParticipant")
	-- Refuse before adding materials, so a refused craft leaves the shared pool untouched.
	local canReceive = if heldTool
		then LoadoutSystem.CanAddItem(player, recipe.outputItemType)
		else WorldItemSystem.CanReceiveLoadoutPickup(player, recipe.outputItemType)
	if not canReceive then
		error(`CannotReceive:{recipeId}`, 0)
	end
	for materialId, cost in recipe.costs do
		local missing = cost - (CraftingSystem.GetMaterialCount(player, materialId) or 0)
		if missing > 0 and not CraftingSystem.AddMaterial(player, materialId, missing) then
			error(`MaterialRefused:{materialId}`, 0)
		end
	end
	local sessionAttribute = GameConfig.CRAFTING.ACTIVE_ATTRIBUTE_NAME
	-- Borrow the flag only outside a real fabricator session. TryCraft never yields, so
	-- clients never see a borrowed flag.
	local borrowed = player:GetAttribute(sessionAttribute) ~= true
	if borrowed then
		player:SetAttribute(sessionAttribute, true)
	end
	local called, accepted, reason, outputId = pcall(CraftingSystem.TryCraft, player, recipeId :: string)
	if borrowed then
		player:SetAttribute(sessionAttribute, false)
	end
	if not called then
		error(`CraftError:{tostring(accepted)}`, 0)
	elseif not accepted then
		error(`CraftRefused:{reason}`, 0)
	end
	local deadline = os.clock() + GameConfig.CRAFTING.OUTPUT.REVEAL_SECONDS + CONFIG.PHASE_TIMEOUT_SECONDS
	local lastReason = "OutputMissing"
	while os.clock() < deadline do
		checkJob(job)
		local output: BasePart? = nil
		for _, descendant in WorldItemSystem.GetWorldItemsContainer():GetDescendants() do
			if descendant:IsA("BasePart") and descendant:GetAttribute("CraftedOutputId") == outputId then
				output = descendant
				break
			end
		end
		local character = player.Character
		local itemRevision = if output then output:GetAttribute("Revision") else nil
		if output and character and type(itemRevision) == "number" then
			local marker = Workspace:FindFirstChild(GameConfig.CRAFTING.PLAYER_MARKER_NAME)
			local stand = if marker and marker:IsA("BasePart") then marker.Position else output.Position
			local offset = stand - output.Position
			if offset.Magnitude > GameConfig.WORLD_ITEMS.GRAB_DISTANCE / 2 then
				stand = output.Position + offset.Unit * (GameConfig.WORLD_ITEMS.GRAB_DISTANCE / 2)
			end
			character:PivotTo(CFrame.new(stand))
			if heldTool then
				local picked, pickupReason = WorldItemSystem.TryPickupLoadoutItem(player, output, itemRevision)
				if picked then
					return `PickedUp={recipeId}`
				end
				lastReason = `PickupRefused:{pickupReason}`
			else
				local used, useReason = WorldItemSystem.TryUseUpgradeItem(player, output, itemRevision)
				if used then
					return `Used={recipeId}`
				end
				lastReason = `UseRefused:{useReason}`
			end
		end
		job.detail = `WaitingForOutput:{lastReason}`
		publish("Running", job.detail, job.revision)
		task.wait(CONFIG.POLL_SECONDS)
	end
	error(lastReason, 0)
end

local function normalRunRejection(checkRaid: boolean): string?
	if RunOpeningSystem.GetPhase() ~= PHASES.NORMAL_RUN or not DayCycle.HasCompletedOpening() then
		return "NotNormalRun"
	end
	if checkRaid and RaidDirector.IsRaidBusy() then
		return "RaidBusy"
	end
	if RunState.IsCinematicActive() then
		return "Cinematic"
	end
	local dayOneStartedAt = Workspace:GetAttribute(OPENING.ATTRIBUTES.DAY_ONE_STARTED_AT)
	local dayOneEndsAt = if type(dayOneStartedAt) == "number"
		then dayOneStartedAt + DayTransitionRules.GetDuration(1, 1)
		else math.huge
	local now = Workspace:GetServerTimeNow()
	if now < DayCycle.GetPresentationEndsAt() or now < dayOneEndsAt then
		return "BannerShowing"
	end
	return nil
end

-- GoToSite:<POIId>: stands the first living participant outside the first site of that type, on the
-- ground GO_TO_SITE_STANDOFF_STUDS beyond its first entrance (away from the site's centre), facing
-- it: outside the Alien Nest's wake radius and inside its activation radius.
local function goToSite(poiId: string): string
	local rejected = normalRunRejection(false)
	if rejected then
		error(rejected, 0)
	end
	local player = firstLivingParticipant()
	local character = if player then player.Character else nil
	if character == nil then
		error("NoLivingParticipant", 0)
	end
	local site = POIEncounterSystem.FindFirstSite(poiId)
	if site == nil then
		error(`SiteNotFound:{poiId}`, 0)
	end
	local assets = GameConfig.MAP_GENERATION.ASSETS
	local root = site:FindFirstChild(assets.PLACEMENT_ROOT_NAME)
	local sockets = site:FindFirstChild(assets.SOCKETS_FOLDER_NAME)
	local entrances = if sockets then sockets:FindFirstChild(CONFIG.GO_TO_SITE_SOCKET_FOLDER) else nil
	local entrance: BasePart? = nil
	if entrances ~= nil then
		for _, child in entrances:GetChildren() do
			if child:IsA("BasePart") and (entrance == nil or child.Name < (entrance :: BasePart).Name) then
				entrance = child
			end
		end
	end
	if root == nil or not root:IsA("BasePart") or entrance == nil then
		error(`SiteHasNoEntrance:{site.Name}`, 0)
	end
	local center = root.Position
	local door = entrance.Position
	local outward = Vector3.new(door.X - center.X, 0, door.Z - center.Z)
	if outward.Magnitude < 1e-3 then
		outward = Vector3.new(0, 0, -1)
	end
	local spot = door + outward.Unit * CONFIG.GO_TO_SITE_STANDOFF_STUDS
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
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = excluded
	ray.RespectCanCollide = true
	local hit = Workspace:Raycast(
		spot + Vector3.yAxis * (GROUND.GROUND_RAY_DEPTH_STUDS / 2),
		Vector3.new(0, -GROUND.GROUND_RAY_DEPTH_STUDS, 0),
		ray
	)
	local stand = (if hit then hit.Position else spot) + Vector3.yAxis * STAND.GROUND_CLEARANCE_STUDS
	local look = Vector3.new(center.X, stand.Y, center.Z)
	character:PivotTo(if (look - stand).Magnitude > 1e-3 then CFrame.lookAt(stand, look) else CFrame.new(stand))
	local distance = Vector3.new(stand.X - center.X, 0, stand.Z - center.Z).Magnitude
	return `AtSite:{site.Name}:{math.floor(distance + 0.5)}studs`
end

local function runCommand(command: CommandRules.Command, job: Job): string
	checkJob(job)
	if command.verb == "DeliverCoal" then
		job.coalTarget = (command.argument :: number?) or 1
	elseif command.verb == "EndDay" or command.verb == "JumpToDay" then
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		-- DayCycle re-reads rescues on its next tick, so a delivery before then can enlarge the step.
		local delivered = RescueSystem.GetDeliveredCount()
		job.deliveredCount = delivered
		if command.verb == "JumpToDay" then
			local target = command.argument :: number
			local before = target - 1 - delivered
			-- All gates were checked before mutation. These three calls must never yield.
			assert(DayCycle.StudioSetDayBeforeBoundary(before), "DayPreparationRefused")
			assert(RaidDirector.StudioSyncCadence(before), "CadenceSyncRefused")
			job.targetDay = target
		else
			-- EndDay promises one boundary, not a day number: it reports whatever that boundary reaches.
			job.startDay = DayCycle.GetCurrentDay()
		end
		assert(DayCycle.StudioEndDayNow(), "DayBoundaryRefused")
	elseif command.verb == "OpenCache" then
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local opener = firstLivingParticipant()
		assert(opener, "NoLivingParticipant")
		local opened, detail = LootCacheSystem.StudioOpenNearest(opener :: Player)
		assert(opened, `CacheRefused:{detail}`)
		return `Opened={detail}`
	elseif command.verb == "AddFuel" then
		-- Raw fuel through the real intake path: refused by the same enemy, phase and capacity gates as a corpse.
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		assert(ShieldGenerator.AddFuel(command.argument :: number), "FuelRefused")
		return `Level={ShieldGenerator.GetLevel()}:Fuel={math.floor(ShieldGenerator.GetFuelPercent() + 0.5)}`
	elseif command.verb == "UseHeldTool" then
		-- One HeldToolRequest for the first living participant (a locked Studio can't click),
		-- taking out the first held tool in the hotbar if none is equipped.
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local player = assert(firstLivingParticipant(), "NoLivingParticipant")
		local kinds: { [string]: string } = GameConfig.HELD_TOOLS.ITEM_KINDS :: any
		if not HeldToolRules.IsHeldTool(LoadoutSystem.GetEquippedItemType(player), kinds) then
			for slot = 1, GameConfig.LOADOUT.HOTBAR_SIZE do
				if HeldToolRules.IsHeldTool(player:GetAttribute(`HotbarSlot{slot}ItemType`), kinds) then
					LoadoutSystem.EquipSlot(player, slot)
					break
				end
			end
		end
		local before = ShieldGenerator.GetHealth()
		local kind = HeldToolSystem.HandleRequest(player)
		assert(kind, `UseRefused:Equipped={LoadoutSystem.GetEquippedItemType(player) or "Nothing"}`)
		return `Used={kind}:Health={math.floor(before + 0.5)}->{math.floor(ShieldGenerator.GetHealth() + 0.5)}`
	elseif command.verb == "SetFuel" then
		-- Sets the bar directly (playtest 2026-11-22: running the level-5 tank dry). 0 needs a restart.
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		assert(ShieldGenerator.StudioSetFuelPercent(command.argument :: number), "FuelRefused")
		return `Level={ShieldGenerator.GetLevel()}:Fuel={math.floor(ShieldGenerator.GetFuelPercent() + 0.5)}`
	elseif command.verb == "DeliverFuel" then
		return deliverFuelItem(job)
	elseif command.verb == "DrainShield" then
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		-- Alien damage hits generator health now: this destroys it and starts Life Support Critical.
		ShieldGenerator.DamageShield(SHIELD_COLLAPSE.DEBUG_DRAIN_DAMAGE)
		return `Level={ShieldGenerator.GetLevel()}:Health={math.floor(ShieldGenerator.GetHealth() + 0.5)}:Critical={ShieldGenerator.IsCritical()}`
	elseif command.verb == "RepairGenerator" then
		-- `argument` seconds of hand repair by the first living participant, through the real
		-- RepairGenerator (the prompt itself can't be held in a locked Studio).
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local repairer = firstLivingParticipant()
		assert(repairer, "NoLivingParticipant")
		local added = ShieldGenerator.RepairGenerator(repairer :: Player, command.argument :: number)
		return `Added={math.floor(added + 0.5)}:Health={math.floor(ShieldGenerator.GetHealth() + 0.5)}:Critical={ShieldGenerator.IsCritical()}`
	elseif command.verb == "CraftAndUse" then
		return craftAndUse(job, command.argument :: number)
	elseif command.verb == "OpenFabricator" then
		-- The real crafting session for the first living participant: the fabricator menu opens
		-- on their client (the prompt never shows on a locked Studio screen).
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local operator = firstLivingParticipant()
		assert(operator, "NoLivingParticipant")
		assert(CraftingFlowSystem.StudioBeginSession(operator :: Player), "SessionRefused")
		return "SessionOpen"
	elseif command.verb == "SkipIntro" then
		assert(RunIntroSystem.StudioSkip(), "IntroSkipRefused")
		return "IntroSkipped"
	elseif command.verb == "MeteorShower" then
		-- A shower now, skipping the schedule; its own gates (raid, cinematic, Critical, one at a
		-- time) still apply. Progress is on Workspace.Runtime.MeteorShower's attributes.
		local rejected = normalRunRejection(true)
		if rejected then
			error(rejected, 0)
		end
		local started, detail = MeteorShowerSystem.StudioStartShower()
		if not started then
			error(`ShowerRefused:{detail}`, 0)
		end
		return `ShowerStarted:{detail}`
	elseif command.verb == "StartBeacon" then
		-- The Signal Beacon nearest the first living participant, switched on without the
		-- reachability and range checks (its mast is spawned if the site isn't shown yet), with that
		-- player stood inside the ring so a locked screen can test the hold. Progress is on the mast's
		-- attributes and Workspace.Runtime.SignalBeacons.
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local player = firstLivingParticipant()
		if player == nil then
			error("NoLivingParticipant", 0)
		end
		local started, detail = SignalBeaconSystem.StudioStartBeacon(player)
		if not started then
			error(`BeaconRefused:{detail}`, 0)
		end
		return `BeaconStarted:{detail}`
	elseif command.verb == "CompleteBeacon" then
		-- The active beacon succeeds now through the real success path (Coins, site mark, pod).
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local completed, detail = SignalBeaconSystem.StudioCompleteBeacon()
		if not completed then
			error(`BeaconRefused:{detail}`, 0)
		end
		return `BeaconCompleted:{detail}`
	elseif command.verb == "OccupyNearestRock" then
		-- Marks the ore rock nearest the first living participant as hiding a Burrower, at any level
		-- and with BURROWER.ENABLED off (docs/specs/exploration-phase-2.md). Its shake is the client
		-- tell; TriggerBurrower sets it off.
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local player = firstLivingParticipant()
		if player == nil then
			error("NoLivingParticipant", 0)
		end
		local marked, detail = BurrowerSystem.StudioOccupyNearest(player)
		if not marked then
			error(`OccupyRefused:{detail}`, 0)
		end
		return `RockOccupied:{detail}`
	elseif command.verb == "TriggerBurrower" then
		-- The first pickaxe hit on the occupied rock nearest the first living participant, as if they
		-- had mined it (a locked screen can't swing). Progress is on BurrowerStatus.
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local player = firstLivingParticipant()
		if player == nil then
			error("NoLivingParticipant", 0)
		end
		local triggered, detail = BurrowerSystem.StudioTrigger(player)
		if not triggered then
			error(`TriggerRefused:{detail}`, 0)
		end
		return `BurrowerTriggered:{detail}`
	elseif command.verb == "BurrowerStatus" then
		-- Read-only: occupied rocks and each living Burrower's state, health and dives left.
		return BurrowerSystem.StudioDescribe()
	elseif command.verb == "NestStatus" then
		-- Read-only: the Alien Nest fight (docs/specs/exploration-phase-2.md): core, guards, living
		-- Nest aliens, reinforcements, raid relief, the rocks' Nest gate and the cache.
		return NestSystem.StudioDescribe()
	elseif command.verb == "LavaTubeStatus" then
		-- Read-only: the Lava Tube (docs/specs/exploration-phase-2.md): its rocks (ore, stage, which
		-- hides a Burrower, the pinned one), the cache's loot state and each player's air pocket.
		return LavaTubeSystem.StudioDescribe()
	elseif command.verb == "DestroyNestCore" then
		-- Kills the Nest's core through EnemySystem.Damage as the first living participant, so the
		-- real death path runs (its handler lands a moment later: read NestStatus after).
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local destroyed, detail = NestSystem.StudioDestroyCore(firstLivingParticipant())
		if not destroyed then
			error(`NestRefused:{detail}`, 0)
		end
		return detail
	elseif command.verb == "HitNestCore" then
		-- One 1-point hit on the Nest's core through EnemySystem.Damage as the first living
		-- participant: the real hit path (the guards' wake and the chase after the shooter).
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local hit, detail = NestSystem.StudioHitCore(firstLivingParticipant())
		if not hit then
			error(`NestRefused:{detail}`, 0)
		end
		return detail
	elseif command.verb == "WakeNest" then
		-- Wakes the Nest's buried guards as if a player had come within the wake radius.
		local rejected = normalRunRejection(false)
		if rejected then
			error(rejected, 0)
		end
		local woken, detail = NestSystem.StudioWake()
		if not woken then
			error(`NestRefused:{detail}`, 0)
		end
		return `NestWoken:{detail}`
	elseif command.verb == "GoToSite" then
		return goToSite(command.argument :: string)
	elseif command.verb == "IndexStatus" then
		-- Read-only: the first player's saved Items & Aliens Index.
		local player = Players:GetPlayers()[1]
		if player == nil then
			error("NoPlayer", 0)
		end
		return IndexSystem.StudioDescribe(player)
	elseif command.verb == "StartRaid" then
		local started, idOrReason = RaidDirector.StudioStartRaid(command.argument :: number?)
		if not started then
			error(`RaidStartRefused:{idOrReason}`, 0)
		end
		job.raidId = idOrReason
	end
	while true do
		checkJob(job)
		if command.verb == "DeliverCoal" then
			local done, detail = deliverCoal(job)
			if done then
				return detail
			end
			job.detail = detail
		elseif command.verb == "SkipOpening" then
			if
				(job.phase == PHASES.RESTORE_GENERATOR or job.phase == PHASES.NORMAL_RUN)
				and firstContactOutcome ~= "Cleared"
			then
				error("FirstContact:ClearNotObserved", 0)
			end
			if job.phase == PHASES.NORMAL_RUN and DayCycle.HasCompletedOpening() then
				return `NormalRun:Day={DayCycle.GetCurrentDay()}`
			elseif job.phase == PHASES.RESTORE_GENERATOR and command.argument == "RestoreGenerator" then
				return "RestoreGenerator:FuelUntouched"
			elseif job.phase == PHASES.BLACKOUT then
				job.detail = "Blackout"
			elseif job.phase == PHASES.COLLECT_PICKAXES then
				job.detail = claimPickaxes(job)
			elseif job.phase == PHASES.FIRST_CONTACT then
				job.detail = clearFirstContact(job)
			elseif job.phase == PHASES.RESTORE_GENERATOR then
				job.detail = deliverFuel(job)
			else
				job.detail = "WaitingForOpeningCompletion"
			end
		elseif job.targetDay then
			local day = DayCycle.GetCurrentDay()
			-- The attribute confirms the boundary, not the silent pre-boundary module value.
			if day == job.targetDay and Workspace:GetAttribute("CurrentDay") == day then
				return `Day={day}`
			elseif day > job.targetDay then
				local cause = if RescueSystem.GetDeliveredCount() ~= job.deliveredCount
					then "RescueDuringBoundary:"
					else ""
				error(`DayOvershoot:{cause}Expected={job.targetDay}:Actual={day}`, 0)
			end
			job.detail = `WaitingForDayBoundary:{job.targetDay}`
		elseif job.startDay then
			local day = DayCycle.GetCurrentDay()
			local published = Workspace:GetAttribute("CurrentDay")
			if type(published) == "number" and published > job.startDay and day == published then
				return `Day={day}`
			end
			job.detail = `WaitingForDayBoundary:After={job.startDay}`
		elseif job.raidId then
			local state = Workspace:GetAttribute(RAID.ATTRIBUTES.STATE)
			if Workspace:GetAttribute(RAID.ATTRIBUTES.ID) == job.raidId then
				if state == RAID.STATES.ABORTED then
					error(`RaidAborted:{job.raidId}`, 0)
				elseif state ~= RAID.STATES.IDLE then
					return `RaidStarted:{job.raidId}:{tostring(state)}`
				end
			end
			job.detail = `WaitingForRaidCinematic:{job.raidId}`
		end
		publish("Running", job.detail, job.revision)
		task.wait(CONFIG.POLL_SECONDS)
	end
end

-- Validates one command and starts its job. Returns false and the reason when it can't start;
-- `onFinished` gets the job's outcome. Both the Studio attribute and the dev panel come here.
local function submit(raw: any, actor: Player?, onFinished: Finished?): (boolean, string)
	revision += 1
	if not canRun() then
		publish("Rejected", "Gate:StudioFastModeOff", revision)
		return false, "Gate:StudioFastModeOff"
	end
	if running then
		publish("Rejected", "Busy", revision)
		return false, "Busy"
	end
	local command, reason = CommandRules.Parse(raw, CONFIG.MAX_COMMAND_LENGTH)
	if command then
		reason = CommandRules.Validate(command, {
			currentDay = DayCycle.GetCurrentDay(),
			-- Infinite runs accept jumps past day 100 (docs/specs/infinite-mode.md).
			totalDays = RunModeRules.GetMaxDay(RunState.GetMode()),
			scheduleLength = #RAID.SCHEDULE,
			deliveredCount = RescueSystem.GetDeliveredCount(),
			maxCoalPieces = CONFIG.MAX_COAL_PIECES,
			maxFuelUnits = CONFIG.MAX_FUEL_UNITS,
			maxFuelPercent = GameConfig.GENERATOR.MAX_FUEL_PERCENT,
			maxRepairSeconds = CONFIG.MAX_REPAIR_SECONDS,
		})
		if not reason and not RunState.IsActive() then
			reason = "RunNotActive"
		elseif not reason and command.verb == "SkipOpening" then
			reason = if RunOpeningSystem.GetPhase() == PHASES.NORMAL_RUN then "AlreadyNormalRun" else nil
		elseif not reason and command.verb == "SkipIntro" then
			reason = if RunIntroSystem.IsPlaying() then nil else "IntroNotPlaying"
		elseif not reason and command.verb == "DeliverCoal" then
			reason = coalRejection()
		elseif
			not reason
			and (
				command.verb == "IndexStatus"
				or command.verb == "BurrowerStatus"
				or command.verb == "NestStatus"
				or command.verb == "LavaTubeStatus"
			)
		then
			reason = nil
		elseif not reason then
			reason = normalRunRejection(command.verb == "StartRaid" or command.verb == "MeteorShower")
		end
	end
	if not command or reason then
		publish("Rejected", reason or "BadCommand", revision)
		return false, reason or "BadCommand"
	end
	local snapshot = RunOpeningSystem.GetSnapshot()
	local job: Job = {
		revision = revision,
		lifecycle = lifecycle,
		phase = snapshot.phase,
		phaseRevision = snapshot.revision,
		phaseStartedAt = os.clock(),
		detail = command.verb,
		repositioned = false,
		coalDelivered = 0,
		coalClaimed = false,
	}
	running = true
	currentActor = actor
	publish("Running", command.verb, job.revision)
	task.spawn(function(): ()
		local ok, result = pcall(runCommand, command :: CommandRules.Command, job)
		running = false
		currentActor = nil
		-- A later Busy/Gate reply took the job's revision; republish the outcome under a
		-- fresh one, tagged with the job's revision, so the agent can still read it.
		local superseded = job.revision ~= revision
		if superseded then
			revision += 1
		end
		local detail = if superseded then `Job{job.revision}:{tostring(result)}` else tostring(result)
		publish(if ok then "Done" else "Failed", detail, revision)
		if onFinished ~= nil then
			onFinished(ok, tostring(result))
		end
	end)
	return true, (command :: CommandRules.Command).verb
end

local function readCommand(): boolean
	local raw = Workspace:GetAttribute(CONFIG.COMMAND_ATTRIBUTE)
	if raw == "" or raw == nil then
		return false
	end
	Workspace:SetAttribute(CONFIG.COMMAND_ATTRIBUTE, "")
	local accepted = submit(raw, nil, nil)
	return accepted
end

local function trackRunLifecycle(): ()
	RunState.OnStateChanged(function(state: string): ()
		lifecycle += 1
		cancellation = `RunStateChanged:{state}`
		if state == "Active" then
			firstContactOutcome = nil
		end
	end)
	RaidDirector.OnRaidFinished(function(_id: string, number: number, outcome: string): ()
		if number == 1 then
			firstContactOutcome = outcome
		end
	end)
end

-- The dev panel's entry (docs/specs/dev-panel.md): the same validation and job as a Studio
-- attribute command, acting on `actor` first. DevPanelSystem marks the dev run before calling,
-- which is what lets the job run outside Studio fast mode.
function StudioDebugHook.SubmitCommand(raw: string, actor: Player, onFinished: Finished): (boolean, string)
	return submit(raw, actor, onFinished)
end

function StudioDebugHook.IsBusy(): boolean
	return running
end

function StudioDebugHook.Init(): boolean
	if initialized then
		return isStudioFastMode()
	end
	initialized = true
	-- Every server tracks the run's lifecycle and First Contact's outcome, so a dev panel job can
	-- be cancelled and SkipOpening can see the clear. Nothing else is wired outside Studio: no
	-- attribute is written and no command attribute is read.
	trackRunLifecycle()
	if not RunService:IsStudio() then
		return false
	end
	-- Studio-only wiring remains available when fast mode is off so commands can be rejected
	-- and fast mode can be enabled later. No worker starts without both gates.
	Workspace:SetAttribute(CONFIG.COMMAND_ATTRIBUTE, "")
	publish("Idle", "", revision)
	Workspace:GetAttributeChangedSignal(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME):Connect(function(): ()
		lifecycle += 1
		cancellation = "StudioFastModeChanged"
	end)
	Workspace:GetAttributeChangedSignal(CONFIG.COMMAND_ATTRIBUTE):Connect(readCommand)
	return isStudioFastMode()
end

return StudioDebugHook
