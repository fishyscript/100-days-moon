--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CommandRules = require(ReplicatedStorage.Shared.Modules.StudioDebugCommandRules)
local DayTransitionRules = require(ReplicatedStorage.Shared.Modules.DayTransitionRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local DayCycle = require(script.Parent.DayCycle)
local EnemySystem = require(script.Parent.EnemySystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RaidDirector = require(script.Parent.RaidDirector)
local RescueSystem = require(script.Parent.RescueSystem)
local RunOpeningSystem = require(script.Parent.RunOpeningSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local TutorialProgressSystem = require(script.Parent.TutorialProgressSystem)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

local StudioDebugHook = { Priority = 120 }
local CONFIG = GameConfig.STUDIO_TEST.DEBUG_HOOK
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
local initialized = false
local running = false
local revision = 0
local lifecycle = 0
local cancellation = "LifecycleChanged"
local firstContactOutcome: string? = nil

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
}

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function publish(status: string, detail: string, requestRevision: number): ()
	-- A newer Busy/invalid response wins over an older job's progress. A job's terminal
	-- result takes a fresh revision first (see readCommand), so it always lands.
	if requestRevision ~= revision then
		return
	end
	Workspace:SetAttribute(CONFIG.DETAIL_ATTRIBUTE, detail)
	Workspace:SetAttribute(CONFIG.STATUS_ATTRIBUTE, status)
	Workspace:SetAttribute(CONFIG.REVISION_ATTRIBUTE, requestRevision)
end

local function checkJob(job: Job): ()
	if not isStudioFastMode() then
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
	for _, player in Players:GetPlayers() do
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

-- Only StartRaid needs an idle director. Day boundaries cross running raids naturally:
-- a waiting raid re-reads the banner deadline and the queue keeps the higher-day raid.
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

local function runCommand(command: CommandRules.Command, job: Job): string
	checkJob(job)
	if command.verb == "EndDay" or command.verb == "JumpToDay" then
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
	elseif command.verb == "StartRaid" then
		local started, idOrReason = RaidDirector.StudioStartRaid(command.argument :: number?)
		if not started then
			error(`RaidStartRefused:{idOrReason}`, 0)
		end
		job.raidId = idOrReason
	end
	while true do
		checkJob(job)
		if command.verb == "SkipOpening" then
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

local function readCommand(): boolean
	local raw = Workspace:GetAttribute(CONFIG.COMMAND_ATTRIBUTE)
	if raw == "" or raw == nil then
		return false
	end
	Workspace:SetAttribute(CONFIG.COMMAND_ATTRIBUTE, "")
	revision += 1
	if not isStudioFastMode() then
		publish("Rejected", "Gate:StudioFastModeOff", revision)
		return false
	end
	if running then
		publish("Rejected", "Busy", revision)
		return false
	end
	local command, reason = CommandRules.Parse(raw, CONFIG.MAX_COMMAND_LENGTH)
	if command then
		reason = CommandRules.Validate(command, {
			currentDay = DayCycle.GetCurrentDay(),
			totalDays = GameConfig.RUN.TOTAL_DAYS_TO_WIN,
			scheduleLength = #RAID.SCHEDULE,
			deliveredCount = RescueSystem.GetDeliveredCount(),
		})
		if not reason and not RunState.IsActive() then
			reason = "RunNotActive"
		elseif not reason and command.verb == "SkipOpening" then
			reason = if RunOpeningSystem.GetPhase() == PHASES.NORMAL_RUN then "AlreadyNormalRun" else nil
		elseif not reason then
			reason = normalRunRejection(command.verb == "StartRaid")
		end
	end
	if not command or reason then
		publish("Rejected", reason or "BadCommand", revision)
		return false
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
	}
	running = true
	publish("Running", command.verb, job.revision)
	task.spawn(function(): ()
		local ok, result = pcall(runCommand, command :: CommandRules.Command, job)
		running = false
		-- A later Busy/Gate reply took the job's revision; republish the outcome under a
		-- fresh one, tagged with the job's revision, so the agent can still read it.
		local superseded = job.revision ~= revision
		if superseded then
			revision += 1
		end
		local detail = if superseded then `Job{job.revision}:{tostring(result)}` else tostring(result)
		publish(if ok then "Done" else "Failed", detail, revision)
	end)
	return true
end

function StudioDebugHook.Init(): boolean
	if not RunService:IsStudio() then
		return false
	end
	if initialized then
		return isStudioFastMode()
	end
	initialized = true
	-- Studio-only wiring remains available when fast mode is off so commands can be rejected
	-- and fast mode can be enabled later. No worker starts without both gates.
	Workspace:SetAttribute(CONFIG.COMMAND_ATTRIBUTE, "")
	publish("Idle", "", revision)
	Workspace:GetAttributeChangedSignal(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME):Connect(function(): ()
		lifecycle += 1
		cancellation = "StudioFastModeChanged"
	end)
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
	Workspace:GetAttributeChangedSignal(CONFIG.COMMAND_ATTRIBUTE):Connect(readCommand)
	return isStudioFastMode()
end

return StudioDebugHook
