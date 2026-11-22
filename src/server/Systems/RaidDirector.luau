--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local DevAccess = require(ServerScriptService.ServerShared.DevPanel.DevAccess)
local NestRules = require(ReplicatedStorage.Shared.Modules.NestRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local RunModeRules = require(ReplicatedStorage.Shared.Modules.RunModeRules)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local RaidArrival = require(script.Parent.Parent.Modules.RaidArrival)
local RaidCadenceRules = require(script.Parent.Parent.Modules.RaidCadenceRules)
local RaidScheduleRules = require(ReplicatedStorage.Shared.Modules.RaidScheduleRules)
local RaidCutsceneSystem = require(script.Parent.Parent.Modules.RaidCutsceneSystem)
local RaidWaveFocusRules = require(script.Parent.Parent.Modules.RaidWaveFocusRules)
local RaidWaveScaling = require(script.Parent.Parent.Modules.RaidWaveScaling)
local CraftingFlowSystem = require(script.Parent.CraftingFlowSystem)
local DayCycle = require(script.Parent.DayCycle)
local EnemySystem = require(script.Parent.EnemySystem)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RescueSystem = require(script.Parent.RescueSystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

type RaidWave = { [string]: number }

type RaidDefinition = {
	number: number,
	day: number,
	id: string,
	presentationId: string,
	maxAlive: number,
	waves: { RaidWave },
	-- Health and damage multiplier for this raid's aliens; past day 100 in infinite runs only.
	statMultiplier: number?,
}

type WaitOutcome = "Completed" | "Cancelled" | "Failsafe"
type RaidOutcome = "Cleared" | "Aborted" | "Cancelled"
type DeploymentOutcome = "Deployed" | "ZeroSpawn" | "Cancelled" | "Failsafe"

local RaidDirector = {
	Priority = 110,
}

local CONFIG = GameConfig.RAIDS
local ATTRIBUTES = CONFIG.ATTRIBUTES
local STATES = CONFIG.STATES
local UNSCALED_ENEMY_TYPES: { [string]: boolean } = CONFIG.UNSCALED_ENEMY_TYPES
-- SCHEDULE[1] is the opening's First Contact; recurring raids pick from here on.
local FIRST_RECURRING_TIER_INDEX = 2
local raidDefinitions: { RaidDefinition } = {}
local resolvedRaidIds: { [string]: boolean } = {}
local trackedEnemies: { [Model]: boolean } = {}
local pendingRaid: RaidDefinition? = nil
local raidTaskRunning = false
local raidRevision = 0
local presentationRevision = 0
local raidNightActive = false
local nextRaidDirectionSeed = 1
local initialized = false
local openingHostilesNotBefore: number? = nil
local openingRaidAttempts = 0
local normalCyclesCompleted = 0
-- The last fixed raid day already raided (RaidScheduleRules): a change that passes two raid days
-- raids for the first, and the next change for the second.
local raidedThroughDay = 0
local recurringRaidsScheduled = 0
local studioRaidsStarted = 0
-- The Alien Nest's reward (GrantRaidRelief): the next recurring raid drops NEST.RAID_RELIEF_TIERS
-- tiers, once. Per run.
local raidReliefPending = false
local raidFinished = Instance.new("BindableEvent")
local raidStarted = Instance.new("BindableEvent")

local startRaid: (RaidDefinition) -> ()

type WaveFocusAudience = {
	playersByUserId: { [number]: Player },
	assignments: { [number]: number },
}

local function buildWaveFocusAudience(directionCount: number): WaveFocusAudience
	local playersByUserId: { [number]: Player } = {}
	local userIds: { number } = {}
	for _, player in Players:GetPlayers() do
		if RunState.IsPlayerAliveInRun(player) then
			playersByUserId[player.UserId] = player
			table.insert(userIds, player.UserId)
		end
	end
	return {
		playersByUserId = playersByUserId,
		assignments = RaidWaveFocusRules.AssignUserIds(userIds, directionCount),
	}
end

local function sendWaveFocus(
	sourceId: string,
	directionIndex: number,
	target: Vector3,
	audience: WaveFocusAudience,
	allowCamera: boolean
)
	for _, player in Players:GetPlayers() do
		local focus = allowCamera
			and audience.assignments[player.UserId] == directionIndex
			and audience.playersByUserId[player.UserId] == player
			and RunState.IsPlayerAliveInRun(player)
		if player.Parent == Players then
			local succeeded, sendError = pcall(function()
				Network.Packets.RaidWaveFocus.sendTo({
					sourceId = sourceId,
					focus = focus,
					target = target,
				}, player)
			end)
			if not succeeded then
				warn(`[RaidDirector] Failed to send wave focus to {player.UserId}: {sendError}`)
			end
		end
	end
end

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function isStudioFastMode(): boolean
	return RunService:IsStudio() and Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true
end

local function getWarningSeconds(): number
	return if isStudioFastMode() then CONFIG.STUDIO_FAST_MODE.WARNING_SECONDS else CONFIG.WARNING_SECONDS
end

local function getInterWaveDelaySeconds(): number
	return if isStudioFastMode()
		then CONFIG.STUDIO_FAST_MODE.INTER_WAVE_DELAY_SECONDS
		else CONFIG.INTER_WAVE_DELAY_SECONDS
end

local function getClearedMessageSeconds(): number
	return if isStudioFastMode()
		then CONFIG.STUDIO_FAST_MODE.CLEARED_MESSAGE_SECONDS
		else CONFIG.CLEARED_MESSAGE_SECONDS
end

local function getAbortedMessageSeconds(): number
	return if isStudioFastMode()
		then CONFIG.STUDIO_FAST_MODE.ABORTED_MESSAGE_SECONDS
		else CONFIG.ABORTED_MESSAGE_SECONDS
end

local function validateNonNegativeNumber(name: string, value: any)
	if type(value) ~= "number" or not isFinite(value) or value < 0 then
		error(`[RaidDirector] {name} must be a finite non-negative number`, 3)
	end
end

local function validatePositiveNumber(name: string, value: any)
	if type(value) ~= "number" or not isFinite(value) or value <= 0 then
		error(`[RaidDirector] {name} must be a finite positive number`, 3)
	end
end

local function validatePositiveInteger(name: string, value: any)
	validatePositiveNumber(name, value)
	if (value :: number) % 1 ~= 0 then
		error(`[RaidDirector] {name} must be an integer`, 3)
	end
end

local function validateString(name: string, value: any)
	if type(value) ~= "string" or value == "" then
		error(`[RaidDirector] {name} must be a non-empty string`, 3)
	end
end

local function validateAttributeAndStateConfig()
	for _, requiredName in
		{
			"STATE",
			"ID",
			"NUMBER",
			"WAVE",
			"WAVE_COUNT",
			"ENEMIES_REMAINING",
			"PHASE_ENDS_AT",
			"PRESENTATION_ID",
			"PRESENTATION_REVISION",
			"DROP_POSITION",
			"DROP_AT",
			"DROP_INTENSITY",
			"DROP_KIND",
			"DROP_FACING",
			"DROP_REVISION",
		}
	do
		validateString(`RAIDS.ATTRIBUTES.{requiredName}`, (ATTRIBUTES :: any)[requiredName])
	end
	local seenAttributes: { [string]: boolean } = {}
	for name, attributeName in ATTRIBUTES do
		validateString(`RAIDS.ATTRIBUTES.{name}`, attributeName)
		local validatedAttributeName = attributeName :: string
		if seenAttributes[validatedAttributeName] then
			error(`[RaidDirector] Duplicate raid attribute value {validatedAttributeName}`, 3)
		end
		seenAttributes[validatedAttributeName] = true
	end

	for _, requiredName in
		{
			"IDLE",
			"CINEMATIC",
			"WARNING",
			"DROPPING",
			"ACTIVE",
			"INTERMISSION",
			"CLEARED",
			"ABORTED",
		}
	do
		validateString(`RAIDS.STATES.{requiredName}`, (STATES :: any)[requiredName])
	end
	local seenStates: { [string]: boolean } = {}
	for name, stateName in STATES do
		validateString(`RAIDS.STATES.{name}`, stateName)
		local validatedStateName = stateName :: string
		if seenStates[validatedStateName] then
			error(`[RaidDirector] Duplicate raid state value {validatedStateName}`, 3)
		end
		seenStates[validatedStateName] = true
	end
end

local function getDenseArrayLength(value: any, label: string): number
	if type(value) ~= "table" then
		error(`[RaidDirector] {label} must be an array`, 3)
	end
	local entryCount = 0
	local maximumIndex = 0
	for index in value do
		if type(index) ~= "number" or index < 1 or index % 1 ~= 0 then
			error(`[RaidDirector] {label} must use only positive integer indices`, 3)
		end
		entryCount += 1
		maximumIndex = math.max(maximumIndex, index)
	end
	if entryCount ~= maximumIndex then
		error(`[RaidDirector] {label} must be a dense array without holes`, 3)
	end
	return entryCount
end

local function copyAndValidateSchedule(): { RaidDefinition }
	local definitions: { RaidDefinition } = {}
	local seenIds: { [string]: boolean } = {}
	local previousDay = 0
	local rawSchedule: { any } = CONFIG.SCHEDULE :: any
	local scheduleLength = getDenseArrayLength(rawSchedule, "RAIDS.SCHEDULE")
	if scheduleLength < 2 then
		error("[RaidDirector] RAIDS.SCHEDULE must contain First Contact and at least one recurring difficulty", 3)
	end

	for scheduleIndex = 1, scheduleLength do
		local rawDefinition = rawSchedule[scheduleIndex]
		if type(rawDefinition) ~= "table" then
			error(`[RaidDirector] Raid schedule entry {scheduleIndex} must be a table`, 3)
		end

		local day = rawDefinition.day
		local id = rawDefinition.id
		local presentationId = rawDefinition.presentationId
		local maxAlive = rawDefinition.maxAlive
		local rawWaves = rawDefinition.waves
		validatePositiveInteger(`RAIDS.SCHEDULE[{scheduleIndex}].day`, day)
		validateString(`RAIDS.SCHEDULE[{scheduleIndex}].id`, id)
		validateString(`RAIDS.SCHEDULE[{scheduleIndex}].presentationId`, presentationId)
		validatePositiveInteger(`RAIDS.SCHEDULE[{scheduleIndex}].maxAlive`, maxAlive)
		if day <= previousDay then
			error("[RaidDirector] Raid schedule days must be strictly increasing", 3)
		end
		if day < 2 then
			error(`[RaidDirector] Raid {id} cannot be scheduled before day 2`, 3)
		end
		if day >= GameConfig.RUN.TOTAL_DAYS_TO_WIN then
			error(`[RaidDirector] Raid {id} must be scheduled before the final run day`, 3)
		end
		if seenIds[id] then
			error(`[RaidDirector] Duplicate raid id {id}`, 3)
		end
		if maxAlive > CONFIG.GLOBAL_LIVING_ENEMY_CAP then
			error(
				`[RaidDirector] Raid {id} maxAlive exceeds GLOBAL_LIVING_ENEMY_CAP ({CONFIG.GLOBAL_LIVING_ENEMY_CAP})`,
				3
			)
		end
		local waveCount = getDenseArrayLength(rawWaves, `Raid {id} waves`)
		if waveCount < 1 then
			error(`[RaidDirector] Raid {id} must define at least one wave`, 3)
		end

		local waves: { RaidWave } = {}
		for waveIndex = 1, waveCount do
			local rawWave = rawWaves[waveIndex]
			if type(rawWave) ~= "table" then
				error(`[RaidDirector] Raid {id} wave {waveIndex} must be a table`, 3)
			end
			local wave: RaidWave = {}
			local enemyTypeCount = 0
			for enemyType, rawCount in rawWave do
				if type(enemyType) ~= "string" or enemyType == "" then
					error(`[RaidDirector] Raid {id} wave {waveIndex} contains an invalid enemy type key`, 3)
				end
				if not EnemySystem.IsKnownType(enemyType) then
					error(`[RaidDirector] Raid {id} wave {waveIndex} contains unknown enemy type {enemyType}`, 3)
				end
				validatePositiveInteger(`Raid {id} wave {waveIndex} {enemyType} count`, rawCount)
				wave[enemyType] = rawCount
				enemyTypeCount += 1
			end
			if enemyTypeCount < 1 then
				error(`[RaidDirector] Raid {id} wave {waveIndex} must contain at least one enemy type`, 3)
			end
			if enemyTypeCount > maxAlive then
				error(`[RaidDirector] Raid {id} wave {waveIndex} has more enemy types than its base maxAlive`, 3)
			end
			if RaidWaveScaling.GetMinimumTotal(wave, UNSCALED_ENEMY_TYPES) > maxAlive then
				error(`[RaidDirector] Raid {id} wave {waveIndex} has more unscaled enemies than its base maxAlive`, 3)
			end
			table.insert(waves, wave)
		end

		seenIds[id] = true
		previousDay = day
		table.insert(definitions, {
			number = scheduleIndex,
			day = day,
			id = id,
			presentationId = presentationId,
			maxAlive = maxAlive,
			waves = waves,
		})
	end
	return definitions
end

local function validateConfig()
	validateNonNegativeNumber("RAIDS.WARNING_SECONDS", CONFIG.WARNING_SECONDS)
	validateNonNegativeNumber("RAIDS.DROP_LEAD_SECONDS", CONFIG.DROP_LEAD_SECONDS)
	validatePositiveNumber("RAIDS.LANDING.DROP_LEAD_SECONDS", CONFIG.LANDING.DROP_LEAD_SECONDS)
	validateString("RAIDS.LANDING.KIND_LANDING", CONFIG.LANDING.KIND_LANDING)
	validateString("RAIDS.LANDING.KIND_GROUP", CONFIG.LANDING.KIND_GROUP)
	if CONFIG.LANDING.KIND_LANDING == CONFIG.LANDING.KIND_GROUP then
		error("[RaidDirector] Raid landing and group kinds must be distinct", 2)
	end
	local scheduleProblem = RaidScheduleRules.Validate(CONFIG.RECURRING_SCHEDULE)
	if scheduleProblem ~= nil then
		error(`[RaidDirector] RAIDS.RECURRING_SCHEDULE: {scheduleProblem}`, 2)
	end
	validateString("RAIDS.RECURRING_SCHEDULE.ID_PREFIX", CONFIG.RECURRING_SCHEDULE.ID_PREFIX)
	validatePositiveInteger("RAIDS.MIN_ATTACK_DIRECTIONS", CONFIG.MIN_ATTACK_DIRECTIONS)
	validatePositiveInteger("RAIDS.MAX_ATTACK_DIRECTIONS", CONFIG.MAX_ATTACK_DIRECTIONS)
	validatePositiveInteger("RAIDS.MAX_GROUP_SIZE", CONFIG.MAX_GROUP_SIZE)
	validateNonNegativeNumber("RAIDS.GROUP_INTERVAL_SECONDS", CONFIG.GROUP_INTERVAL_SECONDS)
	validateNonNegativeNumber("RAIDS.GROUP_MEMBER_INTERVAL_SECONDS", CONFIG.GROUP_MEMBER_INTERVAL_SECONDS)
	validateNonNegativeNumber("RAIDS.SPAWN_OFFSET_MIN_RADIUS_STUDS", CONFIG.SPAWN_OFFSET_MIN_RADIUS_STUDS)
	validatePositiveNumber("RAIDS.SPAWN_OFFSET_MAX_RADIUS_STUDS", CONFIG.SPAWN_OFFSET_MAX_RADIUS_STUDS)
	validatePositiveNumber("RAIDS.SPAWN_MIN_SEPARATION_STUDS", CONFIG.SPAWN_MIN_SEPARATION_STUDS)
	validatePositiveInteger("RAIDS.SPAWN_OFFSET_SAMPLE_ATTEMPTS", CONFIG.SPAWN_OFFSET_SAMPLE_ATTEMPTS)
	validatePositiveNumber("RAIDS.SPAWN_GROUND_RAY_HEIGHT_STUDS", CONFIG.SPAWN_GROUND_RAY_HEIGHT_STUDS)
	validatePositiveNumber("RAIDS.SPAWN_GROUND_RAY_DEPTH_STUDS", CONFIG.SPAWN_GROUND_RAY_DEPTH_STUDS)
	validateNonNegativeNumber("RAIDS.SPAWN_MIN_GROUND_NORMAL_Y", CONFIG.SPAWN_MIN_GROUND_NORMAL_Y)
	validateNonNegativeNumber(
		"RAIDS.SPAWN_MIN_CLEARANCE_FROM_SHIELD_STUDS",
		CONFIG.SPAWN_MIN_CLEARANCE_FROM_SHIELD_STUDS
	)
	validateNonNegativeNumber("RAIDS.SPAWN_CENTER_EXTRA_CLEARANCE_STUDS", CONFIG.SPAWN_CENTER_EXTRA_CLEARANCE_STUDS)
	for level = 1, #GameConfig.GENERATOR.LEVELS do
		local centerDistance = WorldGeometry.GetRaidSpawnCenterDistance(level)
		validatePositiveNumber(`derived raid spawn-center distance for shield level {level}`, centerDistance)
		local furthestSpawnDistance = WorldGeometry.GetRaidFurthestSpawnDistance(level)
		local revealRadius = WorldGeometry.GetRevealRadius(level)
		if furthestSpawnDistance >= revealRadius then
			error(
				`[RaidDirector] Level {level} raid spawn disc reaches {furthestSpawnDistance} studs, outside reveal radius {revealRadius}`,
				2
			)
		end
	end
	validateNonNegativeNumber("RAIDS.INTER_WAVE_DELAY_SECONDS", CONFIG.INTER_WAVE_DELAY_SECONDS)
	validateNonNegativeNumber("RAIDS.CLEARED_MESSAGE_SECONDS", CONFIG.CLEARED_MESSAGE_SECONDS)
	validateNonNegativeNumber("RAIDS.ABORTED_MESSAGE_SECONDS", CONFIG.ABORTED_MESSAGE_SECONDS)
	validatePositiveNumber("RAIDS.STATE_POLL_INTERVAL_SECONDS", CONFIG.STATE_POLL_INTERVAL_SECONDS)
	validatePositiveInteger("RAIDS.GLOBAL_LIVING_ENEMY_CAP", CONFIG.GLOBAL_LIVING_ENEMY_CAP)
	if CONFIG.GLOBAL_LIVING_ENEMY_CAP > GameConfig.ENEMIES.GLOBAL_LIVING_CAP then
		error("[RaidDirector] Raid living-enemy cap cannot exceed the global enemy cap", 2)
	end
	validatePositiveInteger("RAIDS.DEPLOYMENT_ATTEMPT_LIMIT", CONFIG.DEPLOYMENT_ATTEMPT_LIMIT)
	validateNonNegativeNumber("RAIDS.DEPLOYMENT_RETRY_DELAY_SECONDS", CONFIG.DEPLOYMENT_RETRY_DELAY_SECONDS)
	validatePositiveNumber("RAIDS.FAILSAFE_SECONDS", CONFIG.FAILSAFE_SECONDS)
	if CONFIG.DEPLOYMENT_ATTEMPT_LIMIT ~= 2 then
		error("[RaidDirector] DEPLOYMENT_ATTEMPT_LIMIT must be 2 for the initial deployment and one retry", 2)
	end
	if CONFIG.MIN_ATTACK_DIRECTIONS ~= 1 or CONFIG.MAX_ATTACK_DIRECTIONS ~= 2 then
		error("[RaidDirector] Raids must use between one and two attack directions", 2)
	end
	if CONFIG.MAX_ATTACK_DIRECTIONS > CONFIG.REQUIRED_SPAWN_MARKER_COUNT then
		error("[RaidDirector] MAX_ATTACK_DIRECTIONS cannot exceed the authored spawn-marker count", 2)
	end

	validateNonNegativeNumber("RAIDS.STUDIO_FAST_MODE.WARNING_SECONDS", CONFIG.STUDIO_FAST_MODE.WARNING_SECONDS)
	validateNonNegativeNumber("RAIDS.STUDIO_FAST_MODE.DROP_LEAD_SECONDS", CONFIG.STUDIO_FAST_MODE.DROP_LEAD_SECONDS)
	validatePositiveNumber(
		"RAIDS.STUDIO_FAST_MODE.LANDING_DROP_LEAD_SECONDS",
		CONFIG.STUDIO_FAST_MODE.LANDING_DROP_LEAD_SECONDS
	)
	validateNonNegativeNumber(
		"RAIDS.STUDIO_FAST_MODE.GROUP_INTERVAL_SECONDS",
		CONFIG.STUDIO_FAST_MODE.GROUP_INTERVAL_SECONDS
	)
	validateNonNegativeNumber(
		"RAIDS.STUDIO_FAST_MODE.GROUP_MEMBER_INTERVAL_SECONDS",
		CONFIG.STUDIO_FAST_MODE.GROUP_MEMBER_INTERVAL_SECONDS
	)
	validateNonNegativeNumber(
		"RAIDS.STUDIO_FAST_MODE.INTER_WAVE_DELAY_SECONDS",
		CONFIG.STUDIO_FAST_MODE.INTER_WAVE_DELAY_SECONDS
	)
	validateNonNegativeNumber(
		"RAIDS.STUDIO_FAST_MODE.CLEARED_MESSAGE_SECONDS",
		CONFIG.STUDIO_FAST_MODE.CLEARED_MESSAGE_SECONDS
	)
	validateNonNegativeNumber(
		"RAIDS.STUDIO_FAST_MODE.ABORTED_MESSAGE_SECONDS",
		CONFIG.STUDIO_FAST_MODE.ABORTED_MESSAGE_SECONDS
	)

	validateString("RAIDS.DEFAULT_PRESENTATION_ID", CONFIG.DEFAULT_PRESENTATION_ID)
	validateNonNegativeNumber("RAIDS.DROP_INTENSITY", CONFIG.DROP_INTENSITY)
	validatePositiveNumber("RAIDS.PRESENTATION.WAVE_FOCUS_SECONDS", CONFIG.PRESENTATION.WAVE_FOCUS_SECONDS)
	validatePositiveNumber("RAIDS.PRESENTATION.WAVE_FOCUS_HEIGHT_STUDS", CONFIG.PRESENTATION.WAVE_FOCUS_HEIGHT_STUDS)
	if CONFIG.DROP_INTENSITY > 1 then
		error("[RaidDirector] RAIDS.DROP_INTENSITY cannot exceed 1", 2)
	end
	validateAttributeAndStateConfig()

	for partySize = 1, GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE do
		local multiplier = CONFIG.PARTY_MULTIPLIERS[partySize]
		validatePositiveNumber(`RAIDS.PARTY_MULTIPLIERS[{partySize}]`, multiplier)
	end
	for enemyType, unscaled in UNSCALED_ENEMY_TYPES do
		if not EnemySystem.IsKnownType(enemyType) or unscaled ~= true then
			error(
				`[RaidDirector] RAIDS.UNSCALED_ENEMY_TYPES.{tostring(enemyType)} must be a known enemy type set to true`,
				2
			)
		end
	end
end

-- A raid night lasts from the day change that queues a raid until the last queued raid ends.
-- Clients draw the sky from it (docs/specs/day-night.md); no rule reads it.
local function setRaidNight(active: boolean)
	if active == raidNightActive then
		return
	end
	raidNightActive = active
	Workspace:SetAttribute(ATTRIBUTES.NIGHT_CHANGED_AT, Workspace:GetServerTimeNow())
	Workspace:SetAttribute(ATTRIBUTES.NIGHT_ACTIVE, active)
end

local function initializePresentation()
	presentationRevision = 0
	raidNightActive = false
	Workspace:SetAttribute(ATTRIBUTES.NIGHT_ACTIVE, false)
	Workspace:SetAttribute(ATTRIBUTES.NIGHT_CHANGED_AT, 0)
	Workspace:SetAttribute(ATTRIBUTES.STATE, STATES.IDLE)
	Workspace:SetAttribute(ATTRIBUTES.ID, "")
	Workspace:SetAttribute(ATTRIBUTES.NUMBER, 0)
	Workspace:SetAttribute(ATTRIBUTES.WAVE, 0)
	Workspace:SetAttribute(ATTRIBUTES.WAVE_COUNT, 0)
	Workspace:SetAttribute(ATTRIBUTES.ENEMIES_REMAINING, 0)
	Workspace:SetAttribute(ATTRIBUTES.PHASE_ENDS_AT, 0)
	Workspace:SetAttribute(ATTRIBUTES.PRESENTATION_ID, "")
	Workspace:SetAttribute(ATTRIBUTES.PRESENTATION_REVISION, presentationRevision)
end

local function publishSnapshot(
	state: string,
	raid: RaidDefinition?,
	wave: number,
	enemiesRemaining: number,
	phaseEndsAt: number
)
	Workspace:SetAttribute(ATTRIBUTES.STATE, state)
	Workspace:SetAttribute(ATTRIBUTES.ID, if raid then raid.id else "")
	Workspace:SetAttribute(ATTRIBUTES.NUMBER, if raid then raid.number else 0)
	Workspace:SetAttribute(ATTRIBUTES.WAVE, if raid then wave else 0)
	Workspace:SetAttribute(ATTRIBUTES.WAVE_COUNT, if raid then #raid.waves else 0)
	Workspace:SetAttribute(ATTRIBUTES.ENEMIES_REMAINING, if raid then enemiesRemaining else 0)
	Workspace:SetAttribute(ATTRIBUTES.PHASE_ENDS_AT, if raid then phaseEndsAt else 0)
	Workspace:SetAttribute(ATTRIBUTES.PRESENTATION_ID, if raid then raid.presentationId else "")
	presentationRevision += 1
	Workspace:SetAttribute(ATTRIBUTES.PRESENTATION_REVISION, presentationRevision)
end

local function publishIdle()
	RaidArrival.ClearDropPresentation()
	publishSnapshot(STATES.IDLE, nil, 0, 0, 0)
end

local function isRaidCancelled(token: number): boolean
	return token ~= raidRevision or not RunState.IsActive()
end

local function reachedFailsafe(raidStartedAt: number): boolean
	return os.clock() - raidStartedAt >= CONFIG.FAILSAFE_SECONDS
end

local function waitForPhase(durationSeconds: number, token: number, raidStartedAt: number?): WaitOutcome
	local deadline = os.clock() + math.max(0, durationSeconds)
	while os.clock() < deadline do
		if isRaidCancelled(token) then
			return "Cancelled"
		end
		if raidStartedAt and reachedFailsafe(raidStartedAt) then
			return "Failsafe"
		end
		task.wait(math.min(CONFIG.STATE_POLL_INTERVAL_SECONDS, math.max(0, deadline - os.clock())))
	end
	if isRaidCancelled(token) then
		return "Cancelled"
	end
	if raidStartedAt and reachedFailsafe(raidStartedAt) then
		return "Failsafe"
	end
	return "Completed"
end

local function countLivingEnemies(): number
	local livingCount = 0
	for model in trackedEnemies do
		if EnemySystem.IsAlive(model) then
			livingCount += 1
		else
			trackedEnemies[model] = nil
		end
	end
	return livingCount
end

local function destroyTrackedEnemies()
	local models: { Model } = {}
	for model in trackedEnemies do
		table.insert(models, model)
	end
	table.clear(trackedEnemies)
	for _, model in models do
		if model.Parent and EnemySystem.IsAlive(model) then
			model:Destroy()
		end
	end
end

local function trackDeploymentModels(models: { Model })
	for _, model in models do
		trackedEnemies[model] = true
	end
end

local function getScaledWaveEnemies(raid: RaidDefinition, wave: RaidWave, partySize: number): (RaidWave, number)
	local multiplier = CONFIG.PARTY_MULTIPLIERS[partySize]
	local effectiveCap = math.min(CONFIG.GLOBAL_LIVING_ENEMY_CAP, raid.maxAlive + partySize - 1)
	return RaidWaveScaling.Scale(wave, multiplier, effectiveCap, UNSCALED_ENEMY_TYPES)
end

local function deployWave(
	raid: RaidDefinition,
	waveIndex: number,
	enemies: RaidWave,
	enemyCount: number,
	presentationEnemyCount: number,
	directionSeed: number,
	shieldLevel: number,
	token: number,
	raidStartedAt: number,
	cutscene: { impactAt: number, gameplayAt: number, facing: Vector3 }?
): DeploymentOutcome
	local sourceId = `Raid/{raid.id}/Wave/{waveIndex}`
	local focusAudience: WaveFocusAudience? = nil
	local focusedDirections: { [number]: boolean } = {}
	for attempt = 1, CONFIG.DEPLOYMENT_ATTEMPT_LIMIT do
		if isRaidCancelled(token) then
			return "Cancelled"
		end
		if reachedFailsafe(raidStartedAt) then
			return "Failsafe"
		end

		if attempt > 1 then
			local retryEndsAt = Workspace:GetServerTimeNow()
				+ CONFIG.DEPLOYMENT_RETRY_DELAY_SECONDS
				+ RaidArrival.GetEstimatedDeploymentSeconds(enemyCount)
			publishSnapshot(STATES.DROPPING, raid, waveIndex, presentationEnemyCount, retryEndsAt)
			local retryOutcome = waitForPhase(CONFIG.DEPLOYMENT_RETRY_DELAY_SECONDS, token, raidStartedAt)
			if retryOutcome ~= "Completed" then
				return if retryOutcome == "Cancelled" then "Cancelled" else "Failsafe"
			end
		end

		local phaseEndsAt = Workspace:GetServerTimeNow() + RaidArrival.GetEstimatedDeploymentSeconds(enemyCount)
		local intro = if attempt == 1 then cutscene else nil
		if intro == nil then
			publishSnapshot(STATES.DROPPING, raid, waveIndex, presentationEnemyCount, phaseEndsAt)
		end
		local beforeFirstSpawn: (() -> ())? = nil
		if intro ~= nil then
			beforeFirstSpawn = function(): ()
				RaidCutsceneSystem.CompleteCutscene(raid.id)
				RunState.SetCinematicActive(false)
				publishSnapshot(
					STATES.DROPPING,
					raid,
					waveIndex,
					presentationEnemyCount,
					Workspace:GetServerTimeNow() + RaidArrival.GetEstimatedDeploymentSeconds(enemyCount)
				)
			end
		end
		local result = RaidArrival.Deploy({
			firstDropAt = if intro then intro.impactAt else nil,
			firstDropFacing = if intro then intro.facing else nil,
			firstSpawnAt = if intro then intro.gameplayAt else nil,
			beforeFirstSpawn = beforeFirstSpawn,
			enemies = enemies,
			directionSeed = directionSeed,
			shieldLevel = shieldLevel,
			sourceId = sourceId,
			singleDirection = raid.number == 1,
			openingRaid = raid.number == 1,
			statMultiplier = raid.statMultiplier,
			onDirectionFirstEnemySpawned = function(
				directionIndex: number,
				directionCount: number,
				enemyPosition: Vector3
			)
				if raid.number == 1 then
					OnboardingAnalyticsSystem.BeginActiveFirstContact()
				end
				if focusedDirections[directionIndex] then
					return
				end
				focusedDirections[directionIndex] = true
				if focusAudience == nil then
					focusAudience = buildWaveFocusAudience(directionCount)
				end
				local focusTarget = enemyPosition + Vector3.yAxis * CONFIG.PRESENTATION.WAVE_FOCUS_HEIGHT_STUDS
				-- The mandatory raid-opening cutscene owns the only raid-arrival camera
				-- moment. Keep this packet for per-wave incoming audio without seizing
				-- the player's camera again during combat.
				sendWaveFocus(sourceId, directionIndex, focusTarget, focusAudience :: WaveFocusAudience, false)
			end,
		}, function()
			return isRaidCancelled(token) or reachedFailsafe(raidStartedAt)
		end)
		trackDeploymentModels(result.models)

		if isRaidCancelled(token) then
			destroyTrackedEnemies()
			return "Cancelled"
		end
		if reachedFailsafe(raidStartedAt) then
			return "Failsafe"
		end
		if #result.models > 0 then
			if result.failedCount > 0 then
				warn(
					`[RaidDirector] Raid {raid.id} wave {waveIndex} deployed {#result.models}/{enemyCount} enemies; continuing with the partial wave`
				)
			end
			return "Deployed"
		end

		warn(
			`[RaidDirector] Raid {raid.id} wave {waveIndex} deployed zero enemies (attempt {attempt}/{CONFIG.DEPLOYMENT_ATTEMPT_LIMIT})`
		)
	end
	return "ZeroSpawn"
end

local function waitForWaveClear(
	raid: RaidDefinition,
	waveIndex: number,
	futureEnemyCount: number,
	token: number,
	raidStartedAt: number
): WaitOutcome
	local lastPublishedCount = -1
	while true do
		if isRaidCancelled(token) then
			return "Cancelled"
		end
		if reachedFailsafe(raidStartedAt) then
			return "Failsafe"
		end

		local livingCount = countLivingEnemies()
		local totalRemaining = futureEnemyCount + livingCount
		if totalRemaining ~= lastPublishedCount then
			lastPublishedCount = totalRemaining
			publishSnapshot(STATES.ACTIVE, raid, waveIndex, totalRemaining, 0)
		end
		if livingCount == 0 then
			return "Completed"
		end
		task.wait(CONFIG.STATE_POLL_INTERVAL_SECONDS)
	end
end

local function executeRaid(raid: RaidDefinition, token: number, partySize: number): RaidOutcome
	if isRaidCancelled(token) then
		return "Cancelled"
	end
	local directionSeed = nextRaidDirectionSeed
	nextRaidDirectionSeed += 1
	local raidStartedAt = os.clock()
	raidStarted:Fire(raid.id, raid.number)
	local scaledWaves: { RaidWave } = table.create(#raid.waves)
	local scaledEnemyCounts: { number } = table.create(#raid.waves)
	local totalEnemiesRemaining = 0
	for waveIndex, wave in raid.waves do
		local scaledWave, enemyCount = getScaledWaveEnemies(raid, wave, partySize)
		scaledWaves[waveIndex] = scaledWave
		scaledEnemyCounts[waveIndex] = enemyCount
		totalEnemiesRemaining += enemyCount
	end
	local openingShieldLevel = math.max(GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL, ShieldGenerator.GetLevel())
	local dropPosition, dropFacing =
		RaidArrival.GetFirstDropPlan(directionSeed, openingShieldLevel, raid.number == 1, raid.number == 1)
	local cameraCFrame, cameraTarget, shotFacing = RaidArrival.GetLandingShot(dropPosition, dropFacing)
	-- Crafting owns an anchored character lease, so release it synchronously before
	-- the cinematic movement lock snapshots the player's authored state.
	CraftingFlowSystem.CloseActiveSessionForCinematic()
	WorldItemSystem.ReleaseParticipantDragsForCinematic()
	if not RunState.SetCinematicActive(true) then
		return "Cancelled"
	end
	local warningSeconds = getWarningSeconds()
	local warningStartedAt = Workspace:GetServerTimeNow()
	local hostilesNotBefore = if raid.number == 1 then openingHostilesNotBefore else nil
	local cutscene = RaidCutsceneSystem.BeginRaid(raid.id, cameraCFrame, cameraTarget, hostilesNotBefore)
	local gameplayAt = cutscene.gameplayAt
	local intro = { impactAt = cutscene.impactAt, gameplayAt = gameplayAt, facing = shotFacing }
	if gameplayAt < warningStartedAt + warningSeconds then
		error("[RaidDirector] Raid cutscene ended before the configured warning minimum", 2)
	end
	if hostilesNotBefore ~= nil and gameplayAt < hostilesNotBefore then
		error("[RaidDirector] Raid cutscene would violate the first-contact hostile timing boundary", 2)
	end
	publishSnapshot(STATES.CINEMATIC, raid, 1, 0, gameplayAt)
	if raid.number == 1 then
		-- The first-contact cohort begins with the warning/cinematic itself so a
		-- disconnect during the mandatory sequence is still resolved correctly.
		OnboardingAnalyticsSystem.BeginFirstContactCohort(warningStartedAt, partySize)
	end

	for waveIndex, enemies in scaledWaves do
		local enemyCount = scaledEnemyCounts[waveIndex]
		local presentationEnemyCount = totalEnemiesRemaining
		totalEnemiesRemaining -= enemyCount
		local shieldLevel = math.max(GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL, ShieldGenerator.GetLevel())
		local deploymentOutcome = deployWave(
			raid,
			waveIndex,
			enemies,
			enemyCount,
			presentationEnemyCount,
			directionSeed,
			shieldLevel,
			token,
			raidStartedAt,
			if waveIndex == 1 then intro else nil
		)
		if deploymentOutcome == "Cancelled" then
			return "Cancelled"
		elseif deploymentOutcome ~= "Deployed" then
			return "Aborted"
		end

		local clearOutcome = waitForWaveClear(raid, waveIndex, totalEnemiesRemaining, token, raidStartedAt)
		if clearOutcome == "Cancelled" then
			return "Cancelled"
		elseif clearOutcome == "Failsafe" then
			return "Aborted"
		end

		if waveIndex < #raid.waves then
			local interWaveSeconds = getInterWaveDelaySeconds()
			publishSnapshot(
				STATES.INTERMISSION,
				raid,
				waveIndex + 1,
				totalEnemiesRemaining,
				Workspace:GetServerTimeNow() + interWaveSeconds
			)
			local interWaveOutcome = waitForPhase(interWaveSeconds, token, raidStartedAt)
			if interWaveOutcome == "Cancelled" then
				return "Cancelled"
			elseif interWaveOutcome == "Failsafe" then
				return "Aborted"
			end
		end
	end

	return "Cleared"
end

local function finishRaidTask(token: number)
	if token ~= raidRevision then
		return
	end
	raidTaskRunning = false
	table.clear(trackedEnemies)
	publishIdle()

	local nextRaid = pendingRaid
	pendingRaid = nil
	if nextRaid and RunState.IsActive() then
		startRaid(nextRaid)
	end
end

local function waitForDayPresentation(token: number): boolean
	while not isRaidCancelled(token) do
		if
			Workspace:GetServerTimeNow()
				>= DayCycle.GetPresentationEndsAt() + GameConfig.HUD.DAY_TRANSITION_RAID_GRACE_SECONDS
			and not RunState.IsCinematicActive()
		then
			return true
		end
		task.wait(CONFIG.STATE_POLL_INTERVAL_SECONDS)
	end
	return false
end

startRaid = function(raid: RaidDefinition)
	if raidTaskRunning or not RunState.IsActive() then
		return
	end

	raidTaskRunning = true
	table.clear(trackedEnemies)
	raidRevision += 1
	local token = raidRevision

	task.spawn(function()
		if isRaidCancelled(token) then
			return
		end
		-- Day changes publish before this task starts. Keep the raid cinematic from
		-- preempting that day's announcement; opening First Contact has no day change.
		if raid.number ~= 1 and not waitForDayPresentation(token) then
			return
		end
		local partySize = math.clamp(RunState.GetParticipantCount(), 1, GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE)
		local ok, result = xpcall(function()
			return executeRaid(raid, token, partySize)
		end, debug.traceback)
		if token == raidRevision then
			RaidCutsceneSystem.ClearImmediate()
			RunState.SetCinematicActive(false)
		end
		local outcome: RaidOutcome
		if ok then
			outcome = result :: RaidOutcome
		else
			warn(`[RaidDirector] Raid {raid.id} failed:\n{result}`)
			outcome = "Aborted"
		end

		if outcome == "Cancelled" or token ~= raidRevision then
			return
		end

		RaidArrival.ClearDropPresentation()
		-- The day resumes now (DayCycle), so the sun rises with it unless another raid is queued.
		if pendingRaid == nil then
			setRaidNight(false)
		end
		local messageSeconds: number
		if outcome == "Cleared" then
			if raid.number == 1 then
				OnboardingAnalyticsSystem.ResolveFirstContact("Cleared")
			end
			messageSeconds = if raid.number == 1
				then (if isStudioFastMode()
					then GameConfig.RUN_OPENING.STUDIO_FAST_MODE.SUCCESS_HOLD_SECONDS
					else GameConfig.RUN_OPENING.SUCCESS_HOLD_SECONDS)
				else getClearedMessageSeconds()
			publishSnapshot(STATES.CLEARED, raid, #raid.waves, 0, Workspace:GetServerTimeNow() + messageSeconds)
		else
			destroyTrackedEnemies()
			if raid.number == 1 then
				OnboardingAnalyticsSystem.ResolveFirstContact("Aborted")
			end
			messageSeconds = getAbortedMessageSeconds()
			publishSnapshot(
				STATES.ABORTED,
				raid,
				math.max(1, Workspace:GetAttribute(ATTRIBUTES.WAVE) :: number),
				0,
				Workspace:GetServerTimeNow() + messageSeconds
			)
		end
		raidFinished:Fire(raid.id, raid.number, outcome)

		if waitForPhase(messageSeconds, token, nil) == "Completed" then
			finishRaidTask(token)
		end
	end)
end

local function queueRaid(raid: RaidDefinition)
	if raidTaskRunning then
		if pendingRaid == nil or raid.day > (pendingRaid :: RaidDefinition).day then
			pendingRaid = raid
		end
		return
	end
	startRaid(raid)
end

-- The last tier whose day has been reached, and its index in the schedule.
local function getRecurringDifficulty(currentDay: number): (RaidDefinition, number)
	local selected = raidDefinitions[2]
	local selectedIndex = 2
	for index = 2, #raidDefinitions do
		local candidate = raidDefinitions[index]
		if candidate.day > currentDay then
			break
		end
		selected = candidate
		selectedIndex = index
	end
	return selected, selectedIndex
end

-- What players see of the schedule: the day changes left before the next raid, recomputed on every
-- day change and rescue (a rescue makes each change skip more days), and the next raid's day.
local function publishRaidOutlook()
	local changes: number? = nil
	local nextDay: number? = nil
	if RunState.IsActive() and DayCycle.HasCompletedOpening() then
		local currentDay = DayCycle.GetCurrentDay()
		local finalDay = RunModeRules.GetRaidFinalDay(RunState.GetMode())
		changes = RaidCadenceRules.ChangesUntilNextRaid(
			CONFIG.RECURRING_SCHEDULE,
			raidedThroughDay,
			currentDay,
			1 + RescueSystem.GetDeliveredCount(),
			finalDay
		)
		local pending = RaidScheduleRules.NextRaidDay(CONFIG.RECURRING_SCHEDULE, raidedThroughDay, finalDay)
		-- An overdue raid (a change passed two raid days) comes on the next change.
		nextDay = if pending ~= nil then math.max(pending, currentDay + 1) else nil
	end
	Workspace:SetAttribute(CONFIG.WARNING.CYCLES_ATTRIBUTE_NAME, changes)
	Workspace:SetAttribute(CONFIG.WARNING.NEXT_DAY_ATTRIBUTE_NAME, nextDay)
end

-- Every recorded day change, after the raid it starts (if any) is queued. Listeners must not
-- yield (MeteorShowerSystem schedules showers from it).
export type DayChangeRecord = {
	previousDay: number,
	currentDay: number,
	-- Normal day changes counted so far (RaidCadenceRules), this one included. Raids no longer
	-- follow it (they're on fixed days); meteor showers space themselves by it.
	changesCompleted: number,
	-- The last fixed raid day raided, this change included (RaidScheduleRules).
	raidedThroughDay: number,
	raidStarted: boolean,
}
local dayChangeRecordedCallbacks: { (DayChangeRecord) -> () } = {}

local function notifyDayChangeRecorded(record: DayChangeRecord)
	for _, callback in dayChangeRecordedCallbacks do
		local ok, message = xpcall(function()
			callback(record)
		end, debug.traceback)
		if not ok then
			warn(`[RaidDirector] Day-change listener failed:\n{message}`)
		end
	end
end

local function recordDayAdvance(previousDay: number, currentDay: number)
	if not RunState.IsActive() then
		return
	end

	local shouldRaid: boolean
	normalCyclesCompleted, shouldRaid, raidedThroughDay = RaidCadenceRules.RecordDayAdvance(
		previousDay,
		currentDay,
		normalCyclesCompleted,
		raidedThroughDay,
		GameConfig.RUN_OPENING.NORMAL_START_DAY,
		CONFIG.RECURRING_SCHEDULE,
		-- Infinite runs keep raiding past day 100 (docs/specs/infinite-mode.md).
		RunModeRules.GetRaidFinalDay(RunState.GetMode())
	)
	-- Set with CurrentDay in this frame, so the day banner reads both together.
	publishRaidOutlook()
	if shouldRaid then
		Workspace:SetAttribute(CONFIG.WARNING.RAID_DAY_ATTRIBUTE_NAME, currentDay)
		setRaidNight(true)

		recurringRaidsScheduled += 1
		local difficulty, tierIndex = getRecurringDifficulty(currentDay)
		if raidReliefPending then
			-- The Nest was destroyed: this raid is the lighter tier (its id, presentation, cap and
			-- waves all come from that tier), used once.
			raidReliefPending = false
			difficulty = raidDefinitions[NestRules.RelievedTierIndex(
				tierIndex,
				FIRST_RECURRING_TIER_INDEX,
				GameConfig.NEST.RAID_RELIEF_TIERS
			)]
		end
		queueRaid({
			number = recurringRaidsScheduled + 1,
			day = currentDay,
			id = `{CONFIG.RECURRING_SCHEDULE.ID_PREFIX}{recurringRaidsScheduled}_{difficulty.id}`,
			presentationId = difficulty.presentationId,
			maxAlive = difficulty.maxAlive,
			waves = difficulty.waves,
			statMultiplier = RunModeRules.GetRaidStatMultiplier(RunState.GetMode(), currentDay),
		})
	end
	notifyDayChangeRecorded({
		previousDay = previousDay,
		currentDay = currentDay,
		changesCompleted = normalCyclesCompleted,
		raidedThroughDay = raidedThroughDay,
		raidStarted = shouldRaid,
	})
end

-- Called on every recorded day change with the cadence count and whether it started a raid.
function RaidDirector.OnDayChangeRecorded(callback: (DayChangeRecord) -> ()): ()
	table.insert(dayChangeRecordedCallbacks, callback)
end

-- The Alien Nest's core died (NestSystem): the next recurring raid scheduled by a day change uses
-- the lighter tier, once. A raid already queued keeps its tier; First Contact and Studio StartRaid
-- never read or use it. Granting twice before a raid still gives one tier.
function RaidDirector.GrantRaidRelief(): ()
	if RunState.IsActive() then
		raidReliefPending = true
	end
end

function RaidDirector.IsRaidReliefPending(): boolean
	return raidReliefPending
end

-- The waves of the recurring tier for `day`, without relief (NestSystem draws reinforcement types
-- from them). Read-only: the schedule's own tables.
function RaidDirector.GetRecurringTierWaves(day: number): { RaidWave }
	local difficulty = getRecurringDifficulty(day)
	return difficulty.waves
end

-- Includes the day-presentation wait and result hold, which can look Idle to clients.
function RaidDirector.IsRaidBusy(): boolean
	return raidTaskRunning or pendingRaid ~= nil
end

-- Studio fast mode, or a dev run the dev panel started (docs/specs/dev-panel.md). Fast mode's
-- timing changes stay on isStudioFastMode(); this is only who may call the Studio helpers.
function RaidDirector.StudioStartRaid(scheduleIndex: number?): (boolean, string)
	if not DevAccess.CanUseDebugHelpers() then
		return false, "Gate"
	end
	if not initialized or not RunState.IsActive() or not DayCycle.HasCompletedOpening() then
		return false, "NotNormalRun"
	end
	if RaidDirector.IsRaidBusy() then
		return false, "Busy"
	end
	if
		scheduleIndex ~= nil
		and (
			type(scheduleIndex) ~= "number"
			or not isFinite(scheduleIndex)
			or scheduleIndex % 1 ~= 0
			or scheduleIndex < 2
			or scheduleIndex > #raidDefinitions
		)
	then
		return false, "RaidIndexOutOfRange"
	end
	local prefix = GameConfig.STUDIO_TEST.DEBUG_HOOK.RAID_ID_PREFIX
	if type(prefix) ~= "string" or prefix == "" then
		return false, "BadRaidPrefix"
	end
	local day = DayCycle.GetCurrentDay()
	local difficulty = if scheduleIndex then raidDefinitions[scheduleIndex] else getRecurringDifficulty(day)
	studioRaidsStarted += 1
	local id = `{prefix}{studioRaidsStarted}_{difficulty.id}`
	startRaid({
		number = recurringRaidsScheduled + 2,
		day = day,
		id = id,
		presentationId = difficulty.presentationId,
		maxAlive = difficulty.maxAlive,
		waves = difficulty.waves,
		-- Same scaling as a recurring raid on this day, so Studio shows what players face.
		statMultiplier = RunModeRules.GetRaidStatMultiplier(RunState.GetMode(), day),
	})
	return raidTaskRunning, id
end

-- Allowed while a raid runs or waits: the count only feeds later recordDayAdvance calls.
function RaidDirector.StudioSyncCadence(day: number): boolean
	if
		not DevAccess.CanUseDebugHelpers()
		or not initialized
		or not RunState.IsActive()
		or not DayCycle.HasCompletedOpening()
		or type(day) ~= "number"
		or not isFinite(day)
		or day % 1 ~= 0
		or day < GameConfig.RUN_OPENING.NORMAL_START_DAY
		or day >= RunModeRules.GetMaxDay(RunState.GetMode())
		or day ~= DayCycle.GetCurrentDay()
	then
		return false
	end
	-- The day change right after this sync publishes the outlook; publishing here would warn
	-- about the day being skipped over.
	normalCyclesCompleted = math.max(0, day - GameConfig.RUN_OPENING.NORMAL_START_DAY)
	-- Every raid day up to the day jumped to counts as held, so the jump doesn't queue catch-up raids.
	raidedThroughDay = day
	return true
end

local function getOpeningRaid(): RaidDefinition?
	for _, raid in raidDefinitions do
		if raid.number == 1 then
			return raid
		end
	end
	return nil
end

local function cancelRaids()
	raidRevision += 1
	pendingRaid = nil
	raidTaskRunning = false
	destroyTrackedEnemies()
	RunState.SetCinematicActive(false)
	RaidCutsceneSystem.ClearImmediate()
	publishIdle()
	setRaidNight(false)
end

function RaidDirector.Init()
	if initialized then
		return
	end
	validateConfig()
	raidDefinitions = copyAndValidateSchedule()
	nextRaidDirectionSeed = 1
	RaidArrival.Init()
	RaidCutsceneSystem.Init()
	initializePresentation()
	initialized = true

	DayCycle.OnDayAdvanced(recordDayAdvance)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			openingHostilesNotBefore = nil
			openingRaidAttempts = 0
			normalCyclesCompleted = 0
			raidedThroughDay = 0
			recurringRaidsScheduled = 0
			raidReliefPending = false
			Workspace:SetAttribute(CONFIG.WARNING.RAID_DAY_ATTRIBUTE_NAME, nil)
			setRaidNight(false)
		elseif state == "Won" or state == "Lost" then
			raidReliefPending = false
			cancelRaids()
		end
		publishRaidOutlook()
	end)
	RescueSystem.OnDelivered(publishRaidOutlook)
	DayCycle.OnOpeningCompleted(publishRaidOutlook)
end

function RaidDirector.GetOpeningApproachPosition(): Vector3?
	if not initialized then
		return nil
	end
	local plan = RaidArrival.GetDirectionPlan(
		nextRaidDirectionSeed,
		1,
		math.max(GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL, ShieldGenerator.GetLevel()),
		true
	)
	return plan[1]
end

function RaidDirector.StartOpeningFirstContact(hostilesNotBefore: number): boolean
	if
		not initialized
		or not RunState.IsActive()
		or raidTaskRunning
		or type(hostilesNotBefore) ~= "number"
		or not isFinite(hostilesNotBefore)
	then
		return false
	end

	local openingRaid = getOpeningRaid()
	if openingRaid == nil or openingRaidAttempts > GameConfig.RUN_OPENING.RAID_RETRY_LIMIT then
		return false
	end

	resolvedRaidIds[openingRaid.id] = true
	openingHostilesNotBefore = hostilesNotBefore
	openingRaidAttempts += 1
	startRaid(openingRaid)
	return true
end

function RaidDirector.ConsumeOpeningFirstContactSchedule(): boolean
	if not initialized then
		return false
	end
	local openingRaid = getOpeningRaid()
	if openingRaid == nil then
		return false
	end
	resolvedRaidIds[openingRaid.id] = true
	return true
end

-- Fires when a raid begins, before its landing cinematic.
function RaidDirector.OnRaidStarted(callback: (string, number) -> ()): RBXScriptConnection
	return raidStarted.Event:Connect(callback)
end

function RaidDirector.OnRaidFinished(callback: (string, number, RaidOutcome) -> ()): RBXScriptConnection
	return raidFinished.Event:Connect(callback)
end

return RaidDirector
