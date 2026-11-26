--!strict

-- Meteor showers (docs/specs/exploration-content.md, phase 1 "Meteor shower (event)").
--
-- From day 5 a shower is announced one day ahead and starts START_DELAY_SECONDS into its day. Its
-- 3-5 meteors land outside the air over 60 s. Each one is published 2 s ahead so clients draw its
-- ground ring; on impact it hurts players (and aliens) in a 10-stud circle and leaves a glowing
-- ore node for 150 s through OreSpawner's transient-node path, mined like any other node.
--
-- Day changes come from RaidDirector.OnDayChangeRecorded, so showers count changes the way raid
-- cadence does. No remote: each meteor is a Folder under Workspace.Runtime.MeteorShower that
-- MeteorShowerController reads. Rules: Shared.Modules.MeteorShowerRules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GroundQuery = require(ReplicatedStorage.Shared.Modules.GroundQuery)
local DevAccess = require(ServerScriptService.ServerShared.DevPanel.DevAccess)
local MeteorShowerRules = require(ReplicatedStorage.Shared.Modules.MeteorShowerRules)
local RunModeRules = require(ReplicatedStorage.Shared.Modules.RunModeRules)
local SeedUtil = require(ReplicatedStorage.Shared.Modules.SeedUtil)
local DayCycle = require(script.Parent.DayCycle)
local EnemySystem = require(script.Parent.EnemySystem)
local MapGenerationSystem = require(script.Parent.MapGenerationSystem)
local MiningSystem = require(script.Parent.MiningSystem)
local OreSpawner = require(script.Parent.OreSpawner)
local RaidDirector = require(script.Parent.RaidDirector)
local RescueSystem = require(script.Parent.RescueSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type Timing = {
	startDelay: number,
	duration: number,
	firstImpact: number,
	minGap: number,
}

local CONFIG = GameConfig.METEOR
local SCHEDULE: MeteorShowerRules.ScheduleConfig = CONFIG.SCHEDULE
local SHOWER = CONFIG.SHOWER
local HAZARD = CONFIG.HAZARD
local NODES = CONFIG.NODES
local STATE = CONFIG.STATE
local TEXT = CONFIG.TEXT
local LANDING: MeteorShowerRules.LandingConfig = CONFIG.LANDING :: any
local TERRAIN = GameConfig.MAP_GENERATION.TERRAIN
local NOTICE = CONFIG.NOTICE
local RAID_WARNING = GameConfig.RAIDS.WARNING

local MeteorShowerSystem = {
	-- After DayCycle (100) and InfiniteModeSystem (101); Init only binds signals.
	Priority = 102,
}

local initialized = false
local stateFolder: Folder? = nil
local schedule = MeteorShowerRules.NewScheduleState()
local ledger = MeteorShowerRules.NewNodeLedger()
-- Bumped whenever the run state changes, so delayed work from an old run does nothing.
local runEpoch = 0
-- The latest recorded day change count; a scheduled shower or announcement gives up once it moves.
local currentChange = 0
local showerActive = false
local showersStarted = 0
local meteorSerial = 0
local logCustom: ((Player, string, number, { string }?) -> ())? = nil

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function getTiming(): Timing
	if isStudioFastMode() then
		local fast = CONFIG.STUDIO_FAST
		return {
			startDelay = fast.START_DELAY_SECONDS,
			duration = fast.DURATION_SECONDS,
			firstImpact = fast.FIRST_IMPACT_SECONDS,
			minGap = fast.MIN_IMPACT_GAP_SECONDS,
		}
	end
	return {
		startDelay = CONFIG.START_DELAY_SECONDS,
		duration = SHOWER.DURATION_SECONDS,
		firstImpact = SHOWER.FIRST_IMPACT_SECONDS,
		minGap = SHOWER.MIN_IMPACT_GAP_SECONDS,
	}
end

-- The run's map seed, so a run's showers are reproducible.
local function getSeed(): number
	local seed = MapGenerationSystem.GetWorldSeed()
	return if isFinite(seed) and (seed :: number) % 1 == 0 then seed :: number else 1
end

-- The server time by which a shower must be over: the day's end less the raid callout (only
-- the callout's minimum in Studio fast mode, whose whole day is inside it). Nil while the day
-- isn't counting down.
local function getCutoff(): number?
	return MeteorShowerRules.GetCutoff(
		Workspace:GetAttribute(GameConfig.RUN.DAY_ENDS_AT_ATTRIBUTE),
		MeteorShowerRules.GetRaidClearance(
			isStudioFastMode(),
			RAID_WARNING.CALLOUT_SECONDS,
			RAID_WARNING.CALLOUT_MIN_SECONDS
		)
	)
end

local function setState(attribute: string, value: any): ()
	local folder = stateFolder
	if folder then
		folder:SetAttribute(attribute, value)
	end
end

-- The replicated on/off the HUD clock's meteor icon reads (STATE.ACTIVE_WORKSPACE_ATTRIBUTE).
local function setShowerActive(active: boolean): ()
	showerActive = active
	Workspace:SetAttribute(STATE.ACTIVE_WORKSPACE_ATTRIBUTE, active)
end

local function publishNodeCount(): ()
	setState(STATE.NODES_ALIVE_ATTRIBUTE, ledger.count)
end

local function getBlocker(): string?
	return MeteorShowerRules.GetStartBlocker({
		runActive = RunState.IsActive(),
		openingComplete = DayCycle.HasCompletedOpening(),
		raidBusy = RaidDirector.IsRaidBusy(),
		cinematic = RunState.IsCinematicActive(),
		critical = ShieldGenerator.IsCritical(),
	})
end

-- To each crew member as player attributes, text then a bumped revision; the client shows it
-- under its own notice key (HUDNotificationSources.MeteorShower).
local function sendNotice(text: string): ()
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			local revision = player:GetAttribute(NOTICE.REVISION_ATTRIBUTE_NAME)
			player:SetAttribute(NOTICE.TEXT_ATTRIBUTE_NAME, text)
			player:SetAttribute(NOTICE.REVISION_ATTRIBUTE_NAME, if type(revision) == "number" then revision + 1 else 1)
		end
	end
end

local function getCharacters(): { Instance }
	local characters: { Instance } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			table.insert(characters, character)
		end
	end
	return characters
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function getLivingPositions(): { Vector3 }
	local positions: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local root = getRoot(player)
		if root and RunState.IsPlayerAliveInRun(player) then
			table.insert(positions, root.Position)
		end
	end
	return positions
end

-- The reveal boundary MapRevealSystem publishes on the generator marker.
local function getBoundary(): (Vector3?, number?)
	local gameMap = Workspace:FindFirstChild("GameMap")
	local marker = if gameMap then gameMap:FindFirstChild("GeneratorMarker") else nil
	if marker == nil then
		return nil, nil
	end
	local center = marker:GetAttribute("ExplorationCenter")
	local radius = marker:GetAttribute("ExplorationRadius")
	if typeof(center) ~= "Vector3" or not isFinite(radius) then
		return nil, nil
	end
	return center, radius
end

local function collectSites(): { MeteorShowerRules.Site }
	local sites: { MeteorShowerRules.Site } = {}
	local manifest = MapGenerationSystem.GetManifest()
	if manifest == nil then
		return sites
	end
	for _, poi in manifest.pois do
		if isFinite(poi.x) and isFinite(poi.z) and isFinite(poi.footprintRadius) then
			table.insert(sites, { position = Vector3.new(poi.x, 0, poi.z), radius = poi.footprintRadius })
		end
	end
	return sites
end

local function getNodeOre(): string?
	return MeteorShowerRules.GetNodeOre(NODES.ORE_BY_LEVEL, ShieldGenerator.GetLevel())
end

local function chooseLanding(
	random: Random,
	chosen: { Vector3 },
	sites: { MeteorShowerRules.Site },
	yaw: number
): (Vector3?, Vector3?, string)
	local boundaryCenter, boundaryRadius = getBoundary()
	if boundaryCenter == nil or boundaryRadius == nil then
		return nil, nil, "NoBoundary"
	end
	local others = table.clone(chosen)
	for _, position in MeteorShowerRules.GetNodePositions(ledger) do
		table.insert(others, position)
	end
	local context: MeteorShowerRules.LandingContext = {
		center = ShieldGenerator.GetShieldCenter(),
		bubbleRadius = ShieldGenerator.GetShieldRadius(),
		boundaryCenter = boundaryCenter,
		boundaryRadius = boundaryRadius,
		sites = sites,
		others = others,
		anchors = getLivingPositions(),
	}
	local characters = getCharacters()
	local exclusions = table.clone(characters)
	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime then
		table.insert(exclusions, runtime)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclusions
	params.IgnoreWater = true
	local function ground(x: number, z: number): MeteorShowerRules.GroundHit?
		local result = Workspace:Raycast(
			Vector3.new(x, TERRAIN.TOP_Y, z),
			Vector3.new(0, TERRAIN.BOTTOM_Y - TERRAIN.TOP_Y, 0),
			params
		)
		if result == nil then
			return nil
		end
		return { position = result.Position, normal = result.Normal, terrain = GroundQuery.IsGround(result.Instance) }
	end
	-- Prefer points where the node will fit, clear of deposit keep-outs; with the node cap reached
	-- any valid point does. Crew members don't stop a landing (the meteor may land on them); they
	-- only stop the node at impact.
	local ore = getNodeOre()
	local accept: ((Vector3) -> boolean)? = nil
	if ore ~= nil and MeteorShowerRules.CanAddNode(ledger, NODES.MAX_ALIVE) then
		local nodeOre: string = ore
		local keepouts: { MeteorShowerRules.Site } = OreSpawner.GetDepositKeepouts(nodeOre, NODES.SIZE)
		accept = function(position: Vector3): boolean
			return MeteorShowerRules.CheckNodeSpot(position, keepouts, {}, 0) == nil
				and OreSpawner.CanPlaceTransientNode(nodeOre, NODES.SIZE, position, yaw, characters, characters)
		end
	end
	local position, normal, _, reason = MeteorShowerRules.ChooseLanding(random, context, LANDING, ground, accept)
	return position, normal, reason
end

local function removeAllNodes(): ()
	for nodeId in ledger.nodes do
		OreSpawner.RemoveTransientNode(nodeId)
	end
	ledger = MeteorShowerRules.NewNodeLedger()
	publishNodeCount()
end

local function spawnNode(position: Vector3, yaw: number): string
	if not MeteorShowerRules.CanAddNode(ledger, NODES.MAX_ALIVE) then
		return "NodeCap"
	end
	local ore = getNodeOre()
	if ore == nil then
		return "NoOre"
	end
	-- No node on a living crew member or in a deposit's keep-out; the impact still happened.
	local footprint = OreSpawner.GetTransientFootprintRadius(ore, NODES.SIZE)
	if footprint == nil then
		return "NodeSkipped:NoTemplate"
	end
	local spotProblem = MeteorShowerRules.CheckNodeSpot(
		position,
		OreSpawner.GetDepositKeepouts(ore, NODES.SIZE),
		getLivingPositions(),
		footprint + NODES.PLAYER_CLEARANCE_STUDS
	)
	if spotProblem ~= nil then
		return `NodeSkipped:{spotProblem}`
	end
	local model, nodeIdOrReason =
		OreSpawner.SpawnTransientNode(ore, NODES.SIZE, position, yaw, NODES.TAG, getCharacters())
	if model == nil then
		return `NodeRefused:{nodeIdOrReason}`
	end
	local nodeId = nodeIdOrReason
	local now = Workspace:GetServerTimeNow()
	MeteorShowerRules.AddNode(ledger, nodeId, position, now, NODES.LIFETIME_SECONDS, NODES.MAX_ALIVE)
	model:SetAttribute(NODES.EXPIRES_AT_ATTRIBUTE, now + NODES.LIFETIME_SECONDS)
	publishNodeCount()
	local epoch = runEpoch
	-- Gone after its lifetime, mined or not. A swing in flight then finds no target and is refused.
	task.delay(NODES.LIFETIME_SECONDS, function(): ()
		if epoch == runEpoch and MeteorShowerRules.RemoveNode(ledger, nodeId) then
			OreSpawner.RemoveTransientNode(nodeId)
			publishNodeCount()
		end
	end)
	return `Node:{ore}`
end

local function applyImpact(position: Vector3): number
	local hurt = 0
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = getRoot(player)
		if humanoid and root then
			local inBlast =
				MeteorShowerRules.IsInBlast(position, root.Position, HAZARD.RADIUS_STUDS, HAZARD.HEIGHT_TOLERANCE_STUDS)
			if MeteorShowerRules.ShouldHurtPlayer(RunState.CanPlayerTakeDamage(player), inBlast, humanoid.Health) then
				MeteorShowerRules.HurtPlayer(
					player,
					humanoid,
					HAZARD.PLAYER_DAMAGE,
					AnalyticsConfig.LAST_DAMAGE_CAUSE_ATTRIBUTE,
					HAZARD.DAMAGE_CAUSE
				)
				hurt += 1
			end
		end
	end
	if HAZARD.DAMAGE_ALIENS and HAZARD.ALIEN_DAMAGE > 0 then
		local reach = HAZARD.RADIUS_STUDS + HAZARD.HEIGHT_TOLERANCE_STUDS
		for _, enemy in EnemySystem.GetLivingNear(position, reach) do
			if
				MeteorShowerRules.IsInBlast(
					position,
					enemy.position,
					HAZARD.RADIUS_STUDS,
					HAZARD.HEIGHT_TOLERANCE_STUDS
				)
			then
				EnemySystem.Damage(enemy.model, HAZARD.ALIEN_DAMAGE, nil, { applyKnockback = false })
			end
		end
	end
	return hurt
end

local function publishMeteor(position: Vector3, normal: Vector3, facing: Vector3, impactAt: number): Folder?
	local parent = stateFolder
	if parent == nil then
		return nil
	end
	meteorSerial += 1
	local folder = Instance.new("Folder")
	folder.Name = `{STATE.METEOR_PREFIX}{meteorSerial}`
	folder:SetAttribute(STATE.POSITION_ATTRIBUTE, position)
	folder:SetAttribute(STATE.NORMAL_ATTRIBUTE, normal)
	folder:SetAttribute(STATE.FACING_ATTRIBUTE, facing)
	folder:SetAttribute(STATE.IMPACT_AT_ATTRIBUTE, impactAt)
	folder:SetAttribute(STATE.RADIUS_ATTRIBUTE, HAZARD.RADIUS_STUDS)
	folder.Parent = parent
	return folder
end

local function findReporter(): Player?
	local fallback: Player? = nil
	for _, player in Players:GetPlayers() do
		if RunState.IsPlayerAliveInRun(player) then
			return player
		elseif fallback == nil and RunState.IsParticipant(player) then
			fallback = player
		end
	end
	return fallback
end

local function finishShower(epoch: number, landed: number, outcome: string): ()
	if epoch ~= runEpoch then
		return
	end
	setShowerActive(false)
	setState(STATE.STATUS_ATTRIBUTE, outcome)
	local log = logCustom
	local reporter = findReporter()
	if log ~= nil and reporter ~= nil then
		local day = DayCycle.GetCurrentDay()
		log(reporter, AnalyticsConfig.EVENTS.MeteorShower, landed, {
			AnalyticsBuckets.DayBand(day),
			AnalyticsBuckets.PartySize(RunState.GetOriginalCrewSize() or RunState.GetParticipantCount()),
		})
	end
end

type Progress = {
	landed: number,
	outcome: string,
}

-- One shower: each meteor is placed and published WARNING_SECONDS before its impact. The gap
-- between impacts is longer than the warning, so meteors are handled one after another.
local function runShowerSteps(epoch: number, random: Random, plan: { number }, facing: Vector3, progress: Progress): ()
	local startedAt = os.clock()
	local sites = collectSites()
	local chosen: { Vector3 } = {}
	for _, impactSeconds in plan do
		local untilWarning = impactSeconds - SHOWER.WARNING_SECONDS - (os.clock() - startedAt)
		if untilWarning > 0 then
			task.wait(untilWarning)
		end
		if epoch ~= runEpoch then
			return
		end
		local blocker = getBlocker()
		if blocker ~= nil then
			progress.outcome = `Stopped:{blocker}`
			break
		end
		-- Nothing lands into the raid callout or past the day change.
		local impactAt = Workspace:GetServerTimeNow() + SHOWER.WARNING_SECONDS
		if not MeteorShowerRules.ImpactFits(impactAt, getCutoff()) then
			progress.outcome = "Stopped:DayEnding"
			break
		end
		local yaw = random:NextNumber(-math.pi, math.pi)
		local position, normal, reason = chooseLanding(random, chosen, sites, yaw)
		if position == nil or normal == nil then
			setState(STATE.LAST_REASON_ATTRIBUTE, `Skipped:{reason}`)
			continue
		end
		table.insert(chosen, position)
		local folder = publishMeteor(position, normal, facing, impactAt)
		task.wait(SHOWER.WARNING_SECONDS)
		if epoch ~= runEpoch then
			if folder then
				folder:Destroy()
			end
			return
		end
		local hurt = applyImpact(position)
		local nodeResult = spawnNode(position, yaw)
		progress.landed += 1
		setState(STATE.LANDED_ATTRIBUTE, progress.landed)
		setState(STATE.LAST_REASON_ATTRIBUTE, `Landed:Hurt={hurt}:{nodeResult}`)
		if folder then
			local landedFolder: Folder = folder
			task.delay(STATE.CLEANUP_SECONDS, function(): ()
				landedFolder:Destroy()
			end)
		end
	end
end

-- An error inside a shower is reported and the shower still finishes, so later showers aren't
-- refused as "AlreadyRunning" for the rest of the run.
local function runShower(epoch: number, random: Random, plan: { number }, facing: Vector3): ()
	local progress: Progress = { landed = 0, outcome = "Done" }
	MeteorShowerRules.RunGuarded(function(): ()
		runShowerSteps(epoch, random, plan, facing, progress)
	end, function(failure: string): ()
		warn(`[MeteorShowerSystem] Shower failed:\n{failure}`)
		progress.outcome = "Error"
	end)
	finishShower(epoch, progress.landed, progress.outcome)
end

local function startShower(seedKey: string, needsWindow: boolean): (boolean, string)
	if showerActive then
		return false, "AlreadyRunning"
	end
	local blocker = getBlocker()
	if blocker ~= nil then
		return false, blocker
	end
	local timing = getTiming()
	if needsWindow then
		local window = MeteorShowerRules.GetStartWindow(Workspace:GetServerTimeNow(), getCutoff(), timing.duration)
		if window ~= "Open" then
			return false, `Window{window}`
		end
	end
	local random = SeedUtil.NewRandom(getSeed(), `{SCHEDULE.SEED_NAMESPACE}:Shower:{seedKey}`)
	local count = MeteorShowerRules.ChooseMeteorCount(random, SHOWER.MIN_METEORS, SHOWER.MAX_METEORS)
	local plan = MeteorShowerRules.PlanImpactTimes(random, count, timing.duration, timing.firstImpact, timing.minGap)
	local facing = MeteorShowerRules.ChooseFacing(random)
	setShowerActive(true)
	showersStarted += 1
	setState(STATE.SHOWERS_ATTRIBUTE, showersStarted)
	setState(STATE.PLANNED_ATTRIBUTE, count)
	setState(STATE.LANDED_ATTRIBUTE, 0)
	setState(STATE.STATUS_ATTRIBUTE, "Active")
	sendNotice(TEXT.STARTED)
	task.spawn(runShower, runEpoch, random, plan, facing)
	return true, `Meteors={count}`
end

-- A shower day: wait into the day, then start once nothing blocks it. It gives up ("Missed")
-- once a whole shower would no longer end before the raid callout.
local function runScheduledShower(epoch: number, change: number): ()
	task.wait(getTiming().startDelay)
	while epoch == runEpoch and currentChange == change do
		local window = MeteorShowerRules.GetStartWindow(Workspace:GetServerTimeNow(), getCutoff(), getTiming().duration)
		if window == "Closed" then
			break
		end
		local started, reason = startShower(`Change{change}`, true)
		if started then
			return
		end
		setState(STATE.STATUS_ATTRIBUTE, `Waiting:{reason}`)
		task.wait(CONFIG.START_RETRY_SECONDS)
	end
	if epoch == runEpoch then
		setState(STATE.STATUS_ATTRIBUTE, "Missed")
	end
end

-- The announcement goes out after the day banner and after any raid this day change started
-- (the day clock pauses during a raid, so the rest of the day is still ahead).
local function announce(epoch: number, change: number): ()
	while epoch == runEpoch and currentChange == change and RunState.IsActive() do
		if
			Workspace:GetServerTimeNow() >= DayCycle.GetPresentationEndsAt()
			and not RaidDirector.IsRaidBusy()
			and not RunState.IsCinematicActive()
		then
			sendNotice(TEXT.ANNOUNCE)
			setState(STATE.STATUS_ATTRIBUTE, `Announced:Change{change + 1}`)
			return
		end
		task.wait(CONFIG.ANNOUNCE_RETRY_SECONDS)
	end
end

local function onDayChangeRecorded(record: RaidDirector.DayChangeRecord): ()
	if not initialized or not RunState.IsActive() then
		return
	end
	currentChange = record.changesCompleted
	local mode = RunState.GetMode()
	local decision: MeteorShowerRules.ScheduleDecision
	schedule, decision = MeteorShowerRules.OnDayChange(schedule, {
		change = record.changesCompleted,
		day = record.currentDay,
		dayAdvance = 1 + RescueSystem.GetDeliveredCount(),
		raidStarted = record.raidStarted,
		raidSchedule = GameConfig.RAIDS.RECURRING_SCHEDULE,
		raidedThroughDay = record.raidedThroughDay,
		raidFinalDay = RunModeRules.GetRaidFinalDay(mode),
		maxDay = RunModeRules.GetMaxDay(mode),
		seed = getSeed(),
	}, SCHEDULE)
	setState(STATE.ANNOUNCED_CHANGE_ATTRIBUTE, schedule.announcedChange)
	if decision.showerToday then
		task.spawn(runScheduledShower, runEpoch, record.changesCompleted)
	end
	if decision.announceTomorrow then
		task.spawn(announce, runEpoch, record.changesCompleted)
	elseif not decision.showerToday and not showerActive then
		setState(STATE.STATUS_ATTRIBUTE, `Idle:{decision.reason}`)
	end
end

local function onNodeDepleted(player: Player, nodeId: string, oreType: string): ()
	if not MeteorShowerRules.RemoveNode(ledger, nodeId) then
		return
	end
	publishNodeCount()
	local log = logCustom
	if log ~= nil and player.Parent == Players then
		log(player, AnalyticsConfig.EVENTS.MeteorNodeMined, 1, {
			oreType,
			AnalyticsBuckets.DayBand(DayCycle.GetCurrentDay()),
		})
	end
end

local function resetRun(): ()
	runEpoch += 1
	schedule = MeteorShowerRules.NewScheduleState()
	currentChange = 0
	setShowerActive(false)
	removeAllNodes()
	local folder = stateFolder
	if folder then
		folder:ClearAllChildren()
	end
	setState(STATE.STATUS_ATTRIBUTE, "Idle")
	setState(STATE.PLANNED_ATTRIBUTE, 0)
	setState(STATE.LANDED_ATTRIBUTE, 0)
	setState(STATE.ANNOUNCED_CHANGE_ATTRIBUTE, nil)
end

-- StudioDebugHook `MeteorShower`: a shower now, skipping the schedule but not its gates.
-- Studio fast mode, or a dev run the dev panel started (docs/specs/dev-panel.md). Fast mode's
-- timing changes stay on isStudioFastMode(); this is only who may call the Studio helpers.
function MeteorShowerSystem.StudioStartShower(): (boolean, string)
	if not DevAccess.CanUseDebugHelpers() then
		return false, "Gate"
	elseif not initialized then
		return false, "NotInitialized"
	end
	-- No start window, so it can be tested at any time of day; meteors still stop at the cut-off.
	return startShower(`Studio{showersStarted + 1}`, false)
end

function MeteorShowerSystem.IsShowerActive(): boolean
	return showerActive
end

function MeteorShowerSystem.Init(): ()
	if initialized then
		return
	end
	local errors = MeteorShowerRules.ValidateConfig(
		CONFIG,
		GameConfig.MINING.RESOURCES :: any,
		GameConfig.RUN.DAY_LENGTH_SECONDS,
		GameConfig.STUDIO_TEST.DAY_LENGTH_SECONDS,
		RAID_WARNING.CALLOUT_SECONDS,
		RAID_WARNING.CALLOUT_MIN_SECONDS
	)
	if #errors > 0 then
		error(`[MeteorShowerSystem] Invalid GameConfig.METEOR:\n - {table.concat(errors, "\n - ")}`, 2)
	end
	initialized = true
	local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
	logCustom = GameAnalytics.LogCustom

	local runtime = Workspace:FindFirstChild("Runtime")
	if runtime == nil then
		local created = Instance.new("Folder")
		created.Name = "Runtime"
		created.Parent = Workspace
		runtime = created
	end
	local existing = (runtime :: Instance):FindFirstChild(STATE.FOLDER_NAME)
	if existing then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = STATE.FOLDER_NAME
	folder:SetAttribute(STATE.OWNED_ATTRIBUTE, true)
	folder:SetAttribute(STATE.STATUS_ATTRIBUTE, "Idle")
	folder:SetAttribute(STATE.NODES_ALIVE_ATTRIBUTE, 0)
	folder:SetAttribute(STATE.SHOWERS_ATTRIBUTE, 0)
	folder.Parent = runtime
	stateFolder = folder
	setShowerActive(false)

	RaidDirector.OnDayChangeRecorded(onDayChangeRecorded)
	MiningSystem.OnNodeDepleted(onNodeDepleted)
	RunState.OnStateChanged(function(_state: string): ()
		resetRun()
	end)
end

return MeteorShowerSystem
