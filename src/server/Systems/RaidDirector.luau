--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local WorldGeometry = require(ReplicatedStorage.Shared.Modules.WorldGeometry)
local RaidArrival = require(script.Parent.Parent.Modules.RaidArrival)
local DayCycle = require(script.Parent.DayCycle)
local EnemySystem = require(script.Parent.EnemySystem)
local RunState = require(script.Parent.RunState)
local ShieldGenerator = require(script.Parent.ShieldGenerator)

type RaidWave = { [string]: number }

type RaidDefinition = {
	number: number,
	day: number,
	id: string,
	presentationId: string,
	maxAlive: number,
	waves: { RaidWave },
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
local raidDefinitions: { RaidDefinition } = {}
local resolvedRaidIds: { [string]: boolean } = {}
local trackedEnemies: { [Model]: boolean } = {}
local pendingRaid: RaidDefinition? = nil
local raidTaskRunning = false
local raidRevision = 0
local presentationRevision = 0
local nextRaidDirectionSeed = 1
local initialized = false

local startRaid: (RaidDefinition) -> ()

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
	if scheduleLength < 1 then
		error("[RaidDirector] RAIDS.SCHEDULE must contain at least one raid", 3)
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
	if CONFIG.DROP_INTENSITY > 1 then
		error("[RaidDirector] RAIDS.DROP_INTENSITY cannot exceed 1", 2)
	end
	validateAttributeAndStateConfig()

	for partySize = 1, GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE do
		local multiplier = CONFIG.PARTY_MULTIPLIERS[partySize]
		validatePositiveNumber(`RAIDS.PARTY_MULTIPLIERS[{partySize}]`, multiplier)
	end
end

local function initializePresentation()
	presentationRevision = 0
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
	local enemyTypes: { string } = {}
	for enemyType in wave do
		table.insert(enemyTypes, enemyType)
	end
	table.sort(enemyTypes)

	local scaledEnemies: RaidWave = {}
	local scaledTotal = 0
	for _, enemyType in enemyTypes do
		local scaledCount = math.max(1, math.round(wave[enemyType] * multiplier))
		scaledEnemies[enemyType] = scaledCount
		scaledTotal += scaledCount
	end

	local effectiveCap = math.min(CONFIG.GLOBAL_LIVING_ENEMY_CAP, raid.maxAlive + partySize - 1)
	while scaledTotal > effectiveCap do
		local reducibleType: string? = nil
		for _, enemyType in enemyTypes do
			local count = scaledEnemies[enemyType]
			if count > 1 and (reducibleType == nil or count > scaledEnemies[reducibleType :: string]) then
				reducibleType = enemyType
			end
		end
		if reducibleType == nil then
			error(`[RaidDirector] Raid {raid.id} wave composition cannot fit its effective cap`, 2)
		end
		scaledEnemies[reducibleType] -= 1
		scaledTotal -= 1
	end

	return scaledEnemies, scaledTotal
end

local function deployWave(
	raid: RaidDefinition,
	waveIndex: number,
	enemies: RaidWave,
	enemyCount: number,
	directionSeed: number,
	shieldLevel: number,
	token: number,
	raidStartedAt: number
): DeploymentOutcome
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
			publishSnapshot(STATES.DROPPING, raid, waveIndex, 0, retryEndsAt)
			local retryOutcome = waitForPhase(CONFIG.DEPLOYMENT_RETRY_DELAY_SECONDS, token, raidStartedAt)
			if retryOutcome ~= "Completed" then
				return if retryOutcome == "Cancelled" then "Cancelled" else "Failsafe"
			end
		end

		local phaseEndsAt = Workspace:GetServerTimeNow() + RaidArrival.GetEstimatedDeploymentSeconds(enemyCount)
		publishSnapshot(STATES.DROPPING, raid, waveIndex, 0, phaseEndsAt)
		local result = RaidArrival.Deploy({
			enemies = enemies,
			directionSeed = directionSeed,
			shieldLevel = shieldLevel,
			sourceId = `Raid/{raid.id}/Wave/{waveIndex}`,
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
		if livingCount ~= lastPublishedCount then
			lastPublishedCount = livingCount
			publishSnapshot(STATES.ACTIVE, raid, waveIndex, livingCount, 0)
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
	local warningSeconds = getWarningSeconds()
	publishSnapshot(STATES.WARNING, raid, 1, 0, Workspace:GetServerTimeNow() + warningSeconds)
	local warningOutcome = waitForPhase(warningSeconds, token, raidStartedAt)
	if warningOutcome == "Cancelled" then
		return "Cancelled"
	elseif warningOutcome == "Failsafe" then
		return "Aborted"
	end

	for waveIndex, wave in raid.waves do
		local enemies, enemyCount = getScaledWaveEnemies(raid, wave, partySize)
		local shieldLevel = ShieldGenerator.GetLevel()
		local deploymentOutcome =
			deployWave(raid, waveIndex, enemies, enemyCount, directionSeed, shieldLevel, token, raidStartedAt)
		if deploymentOutcome == "Cancelled" then
			return "Cancelled"
		elseif deploymentOutcome ~= "Deployed" then
			return "Aborted"
		end

		local clearOutcome = waitForWaveClear(raid, waveIndex, token, raidStartedAt)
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
				0,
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
		local partySize = math.clamp(RunState.GetParticipantCount(), 1, GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE)
		local ok, result = xpcall(function()
			return executeRaid(raid, token, partySize)
		end, debug.traceback)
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
		local messageSeconds: number
		if outcome == "Cleared" then
			messageSeconds = getClearedMessageSeconds()
			publishSnapshot(STATES.CLEARED, raid, #raid.waves, 0, Workspace:GetServerTimeNow() + messageSeconds)
		else
			destroyTrackedEnemies()
			messageSeconds = getAbortedMessageSeconds()
			publishSnapshot(
				STATES.ABORTED,
				raid,
				math.max(1, Workspace:GetAttribute(ATTRIBUTES.WAVE) :: number),
				0,
				Workspace:GetServerTimeNow() + messageSeconds
			)
		end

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

local function resolveCrossedRaids(previousDay: number, currentDay: number)
	if not RunState.IsActive() or currentDay <= previousDay then
		return
	end

	local latestCrossedRaid: RaidDefinition? = nil
	for _, raid in raidDefinitions do
		if raid.day > previousDay and raid.day <= currentDay and not resolvedRaidIds[raid.id] then
			resolvedRaidIds[raid.id] = true
			latestCrossedRaid = raid
		end
	end
	if latestCrossedRaid then
		queueRaid(latestCrossedRaid)
	end
end

local function cancelRaids()
	raidRevision += 1
	pendingRaid = nil
	raidTaskRunning = false
	destroyTrackedEnemies()
	publishIdle()
end

function RaidDirector.Init()
	if initialized then
		return
	end
	validateConfig()
	raidDefinitions = copyAndValidateSchedule()
	nextRaidDirectionSeed = 1
	RaidArrival.Init()
	initializePresentation()
	initialized = true

	DayCycle.OnDayAdvanced(function(previousDay, currentDay)
		resolveCrossedRaids(previousDay, currentDay)
	end)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			resolveCrossedRaids(0, DayCycle.GetCurrentDay())
		elseif state == "Won" or state == "Lost" then
			cancelRaids()
		end
	end)
end

function RaidDirector.Start()
	if RunState.IsActive() then
		resolveCrossedRaids(0, DayCycle.GetCurrentDay())
	end
end

return RaidDirector
