--!strict
-- I19: paste this whole file into execute_luau on the SERVER during Studio Play.
-- Start after the opening phase and GeneratorMarker attributes exist, preferably
-- before startup. It returns immediately; the sampler runs in task.spawn.
-- This only reads the game. Writes are confined to this probe's _G entry/table.
-- Do not call Init/Start, change attributes, add fuel, or advance days here.
--
-- Storage: _G.I19RaidTimingProbe (same server Luau VM/context only).
-- Verify cross-call visibility with the second snippet below before continuing;
-- execute_luau environment persistence is an untested Studio integration detail.
-- At most 1,800 samples (~30 minutes); rerunning stops/replaces the previous probe.
-- One-second sampling brackets transitions; it cannot give exact spawn timestamps
-- or prove no enemy spawned and died entirely between samples.
-- DayTimeRemaining is the server's rounded-up published remainder, NOT the private
-- os.clock() cycle start (DayCycle.luau:29-31,128-152).
-- RaidEnemiesRemaining includes future-wave enemies, NOT just living enemies
-- (RaidDirector.luau:632-636). liveTaggedEnemies/liveCurrentRaidEnemies are separate.
-- IsInsideShield may be stale during a cinematic (Oxygen.luau:148-164), so each
-- player also has a fresh geometric insideActiveShieldNow reading.
--
-- FAST REHEARSAL (manual setup, NOT performed by this read-only probe):
-- No skip-opening entry point was found in RunOpeningSystem's public API and
-- lifecycle (RunOpeningSystem.luau:647-811). In the DEV place while stopped,
-- use Workspace Properties > Attributes to set boolean StudioFastMode=true,
-- then start fresh Play. Complete pickaxe collection, opening combat and corpse
-- startup normally. DayCycle uses 30-second cycles, so the first recurring raid
-- is due after two cycles (~60 seconds), followed by its presentation/deployment.
-- Sources: GameConfig.luau:421-425; DayCycle.luau:21-26,128-152;
-- RaidCadenceRules.luau:23-25; RunOpeningSystem.luau:73-82,695-714.
-- This is a lifecycle rehearsal ONLY: it cannot test the 240/250-second balance.
-- For the baseline capture, stop, make StudioFastMode false/absent in Properties,
-- start fresh Play, install this probe before startup, finish the opening, then
-- leave the level-1 generator untouched (no further fuel, damage or upgrades
-- before the raid). Observe two normal 120-second cycles and the first arrivals.
-- Do not toggle FastMode midway; DayCycle captures its day length when Start runs
-- (DayCycle.luau:128), while other systems read the flag dynamically.
--
-- Sources for runtime paths: default.project.json:11-13,413-419.
-- Sources for reads: ShieldGenerator.luau:659-668,874-904,1104-1136,1154-1158;
-- DayCycle.luau:29-42,81-88; RunOpeningSystem.luau:106-110;
-- RaidDirector.luau:435-451,535; EnemySystem.luau:2447-2455;
-- RunState.luau:58-75,362-363; Oxygen.luau:129-135,148-198.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

assert(RunService:IsStudio() and RunService:IsRunning() and RunService:IsServer(), "Use the Studio Play SERVER")

type ShieldReader = {
	GetLevel: () -> number,
	GetFuelPercent: () -> number,
	IsActive: () -> boolean,
	IsFuelIntakeBlocked: () -> boolean,
	IsPositionInsideActiveShield: (Vector3) -> boolean,
}
type PlayerSample = {
	userId: number,
	name: string,
	participant: boolean,
	alive: boolean,
	health: number?,
	maxHealth: number?,
	oxygen: number?,
	maxOxygen: number?,
	insideShieldAttribute: boolean,
	insideActiveShieldNow: boolean?,
}
type EnemySample = { name: string, sourceId: string, health: number, maxHealth: number }
type Sample = {
	index: number,
	serverTime: number,
	probeElapsed: number,
	sinceDayOne: number?,
	openingDayOneStartedAt: number?,
	openingPhaseStartedAt: number?,
	openingPhase: string,
	runState: string,
	day: number?,
	cycleRemainingCeil: number?,
	dayLengthSeconds: number?,
	dayTransitionEndsAt: number?,
	studioFastMode: boolean,
	cinematicActive: boolean,
	level: number,
	fuelPercent: number,
	fuelRawEquivalent: number,
	fuelRawCapacity: number,
	restartChargePercent: number?,
	restartChargeRaw: number?,
	restartRequired: boolean,
	shieldActive: boolean,
	fuelBlockedNow: boolean,
	fuelBlockedAttribute: boolean,
	raidState: string,
	raidId: string,
	raidNumber: number?,
	raidWave: number?,
	raidWaveCount: number?,
	raidEnemiesRemainingIncludingFuture: number?,
	raidPhaseEndsAt: number?,
	raidDropAt: number?,
	raidPresentationRevision: number?,
	liveTaggedEnemies: number,
	liveCurrentRaidEnemies: number,
	enemies: { EnemySample },
	players: { PlayerSample },
}
type Probe = {
	running: boolean,
	startedAt: number,
	stoppedAt: number?,
	intervalSeconds: number,
	maxSamples: number,
	samples: { Sample },
	transitionIndexes: { number },
	errors: { string },
	stop: () -> (),
	printTransitions: (number?, number?, number?, number?) -> number?,
}

local function child(parent: Instance, name: string): Instance
	local result = parent:FindFirstChild(name)
	assert(result, `Missing {parent:GetFullName()}.{name}; wait for the running game to initialize`)
	return result
end

local function moduleChild(parent: Instance, name: string): ModuleScript
	local result = child(parent, name)
	assert(result:IsA("ModuleScript"), `Expected ModuleScript: {result:GetFullName()}`)
	return result
end

local function numberAttribute(instance: Instance, name: string): number?
	local value = instance:GetAttribute(name)
	return if type(value) == "number" and value == value and math.abs(value) < math.huge then value else nil
end

local function stringAttribute(instance: Instance, name: string): string
	local value = instance:GetAttribute(name)
	return if type(value) == "string" then value else "<unset>"
end

-- These attributes are published by initialized gameplay systems. Check BEFORE
-- requiring ShieldGenerator so the probe reads the already-running module cache.
local marker = child(child(Workspace, "GameMap"), "GeneratorMarker")
assert(marker:IsA("BasePart"), "GeneratorMarker must be a BasePart")
assert(numberAttribute(marker, "FuelPercent") ~= nil, "ShieldGenerator is not initialized yet")
assert(type(Workspace:GetAttribute("RunOpeningPhase")) == "string", "RunOpeningSystem is not initialized yet")

local shared = child(ReplicatedStorage, "Shared")
local GameConfig = require(moduleChild(child(shared, "Config"), "GameConfig"))
local systems = child(child(ServerScriptService, "Server"), "Systems")
-- execute_luau runs in its own module cache: requiring ShieldGenerator here returns a
-- fresh, uninitialized copy. Read the generator's replicated marker attributes instead
-- (ShieldGenerator.luau applyReplicatedState).
local function markerActive(): boolean
	return marker:GetAttribute("IsActive") == true
end
local function insideActiveShield(position: Vector3): boolean
	local center = marker:GetAttribute("ShieldCenter")
	local radius = numberAttribute(marker, "ShieldRadius")
	return markerActive()
		and typeof(center) == "Vector3"
		and radius ~= nil
		and (position - center).Magnitude <= radius
end
local generatorConfig = GameConfig.GENERATOR
local openingAttributes = GameConfig.RUN_OPENING.ATTRIBUTES
local raidAttributes = GameConfig.RAIDS.ATTRIBUTES

local globals = _G :: { I19RaidTimingProbe: Probe? }
local previous = globals.I19RaidTimingProbe
if previous then
	previous.stop()
end

local probe: Probe = {
	running = true,
	startedAt = Workspace:GetServerTimeNow(),
	intervalSeconds = 1,
	maxSamples = 1800,
	samples = {},
	transitionIndexes = {},
	errors = {},
	stop = function(): () end,
	printTransitions = function(_before: number?, _after: number?, _startIndex: number?, _maxRows: number?): number?
		return nil
	end,
}

local function capture(): Sample
	local now = Workspace:GetServerTimeNow()
	local dayOneAt = numberAttribute(Workspace, openingAttributes.DAY_ONE_STARTED_AT)
	local level = numberAttribute(marker, "Level") or 0
	local fuelPercent = numberAttribute(marker, "FuelPercent") or 0
	local chargePercent = numberAttribute(marker, "RechargePercent")
	local rawCapacity: number
	if level < generatorConfig.FIRST_ACTIVE_LEVEL then
		rawCapacity = generatorConfig.ONBOARDING_FUEL_REQUIREMENT
	elseif level == #generatorConfig.LEVELS then
		rawCapacity = generatorConfig.MAX_LEVEL_SHIELD_RAW_CAPACITY
	else
		rawCapacity = generatorConfig.LEVELS[level].fuelRequirement
	end
	-- Percent-to-raw conversions mirror ShieldGenerator.luau:152-156,1038-1047,
	-- 1075-1098. Level 0's equivalent is stored startup progress, not active fuel.
	local raidId = stringAttribute(Workspace, raidAttributes.ID)
	local raidPrefix = `Raid/{raidId}/Wave/`
	local liveRaidCount = 0
	local enemies: { EnemySample } = {}
	for _, instance in CollectionService:GetTagged(GameConfig.ENEMIES.TAG_NAME) do
		if
			not instance:IsA("Model")
			or not instance:IsDescendantOf(Workspace)
			or instance:GetAttribute("EnemyDead") == true
		then
			continue
		end
		local humanoid = instance:FindFirstChildOfClass("Humanoid")
		if humanoid == nil or humanoid.Health <= 0 then
			continue
		end
		local sourceId = stringAttribute(instance, "EnemySourceId")
		if raidId ~= "" and raidId ~= "<unset>" and string.sub(sourceId, 1, #raidPrefix) == raidPrefix then
			liveRaidCount += 1
		end
		table.insert(
			enemies,
			{ name = instance.Name, sourceId = sourceId, health = humanoid.Health, maxHealth = humanoid.MaxHealth }
		)
	end
	local players: { PlayerSample } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		table.insert(players, {
			userId = player.UserId,
			name = player.Name,
			participant = player:GetAttribute("RunParticipant") == true,
			alive = player:GetAttribute("IsAlive") == true,
			health = if humanoid then humanoid.Health else nil,
			maxHealth = if humanoid then humanoid.MaxHealth else nil,
			oxygen = numberAttribute(player, "Oxygen"),
			maxOxygen = numberAttribute(player, "MaxOxygen"),
			insideShieldAttribute = player:GetAttribute("IsInsideShield") == true,
			insideActiveShieldNow = if root and root:IsA("BasePart")
				then insideActiveShield(root.Position)
				else nil,
		})
	end
	table.sort(players, function(a: PlayerSample, b: PlayerSample): boolean
		return a.userId < b.userId
	end)
	return {
		index = #probe.samples + 1,
		serverTime = now,
		probeElapsed = now - probe.startedAt,
		sinceDayOne = if dayOneAt and dayOneAt > 0 then now - dayOneAt else nil,
		openingDayOneStartedAt = dayOneAt,
		openingPhaseStartedAt = numberAttribute(Workspace, openingAttributes.PHASE_STARTED_AT),
		openingPhase = stringAttribute(Workspace, openingAttributes.PHASE),
		runState = stringAttribute(Workspace, "RunState"),
		day = numberAttribute(Workspace, "CurrentDay"),
		cycleRemainingCeil = numberAttribute(Workspace, "DayTimeRemaining"),
		dayLengthSeconds = numberAttribute(Workspace, "DayLengthSeconds"),
		dayTransitionEndsAt = numberAttribute(Workspace, GameConfig.HUD.DAY_TRANSITION_ENDS_AT_ATTRIBUTE),
		studioFastMode = Workspace:GetAttribute(GameConfig.STUDIO_TEST.ATTRIBUTE_NAME) == true,
		cinematicActive = Workspace:GetAttribute(GameConfig.RUN.CINEMATIC_ACTIVE_ATTRIBUTE_NAME) == true,
		level = level,
		fuelPercent = fuelPercent,
		fuelRawEquivalent = fuelPercent / generatorConfig.MAX_FUEL_PERCENT * rawCapacity,
		fuelRawCapacity = rawCapacity,
		restartChargePercent = chargePercent,
		restartChargeRaw = if chargePercent
			then chargePercent / generatorConfig.MAX_FUEL_PERCENT * generatorConfig.RESTART_FUEL_REQUIREMENT
			else nil,
		restartRequired = marker:GetAttribute("RestartRequired") == true,
		shieldActive = markerActive(),
		fuelBlockedNow = Workspace:GetAttribute("GeneratorFuelBlocked") == true,
		fuelBlockedAttribute = Workspace:GetAttribute(
			GameConfig.RUN_OPENING.OXYGEN_RESERVE.FUEL_BLOCKED_ATTRIBUTE_NAME
		) == true,
		raidState = stringAttribute(Workspace, raidAttributes.STATE),
		raidId = raidId,
		raidNumber = numberAttribute(Workspace, raidAttributes.NUMBER),
		raidWave = numberAttribute(Workspace, raidAttributes.WAVE),
		raidWaveCount = numberAttribute(Workspace, raidAttributes.WAVE_COUNT),
		raidEnemiesRemainingIncludingFuture = numberAttribute(Workspace, raidAttributes.ENEMIES_REMAINING),
		raidPhaseEndsAt = numberAttribute(Workspace, raidAttributes.PHASE_ENDS_AT),
		raidDropAt = numberAttribute(Workspace, raidAttributes.DROP_AT),
		raidPresentationRevision = numberAttribute(Workspace, raidAttributes.PRESENTATION_REVISION),
		liveTaggedEnemies = #enemies,
		liveCurrentRaidEnemies = liveRaidCount,
		enemies = enemies,
		players = players,
	}
end

local function transitionKey(sample: Sample): string
	local fields = {
		sample.runState,
		sample.openingPhase,
		tostring(sample.day),
		tostring(sample.level),
		tostring(sample.shieldActive),
		tostring(sample.restartRequired),
		tostring(sample.restartChargePercent),
		tostring(sample.cinematicActive),
		tostring(sample.fuelBlockedNow),
		sample.raidId,
		sample.raidState,
		tostring(sample.raidWave),
		tostring(sample.liveTaggedEnemies),
		tostring(sample.liveCurrentRaidEnemies),
		tostring(sample.raidEnemiesRemainingIncludingFuture),
	}
	for _, player in sample.players do
		table.insert(
			fields,
			`{player.userId}:{player.alive}:{player.health ~= nil and player.health <= 0}:{player.oxygen ~= nil and player.oxygen <= 0}:{player.insideActiveShieldNow}`
		)
	end
	return table.concat(fields, "|")
end

probe.stop = function(): ()
	probe.running = false
	probe.stoppedAt = Workspace:GetServerTimeNow()
end

probe.printTransitions = function(before: number?, after: number?, startIndex: number?, maxRows: number?): number?
	local beforeCount = math.clamp(math.floor(before or 3), 0, 30)
	local afterCount = math.clamp(math.floor(after or 3), 0, 30)
	local firstIndex = math.max(1, math.floor(startIndex or 1))
	local rowLimit = math.clamp(math.floor(maxRows or 40), 1, 100)
	local selected: { [number]: boolean } = {}
	for _, index in probe.transitionIndexes do
		for nearby = math.max(1, index - beforeCount), math.min(#probe.samples, index + afterCount) do
			selected[nearby] = true
		end
	end
	print(
		`[I19] samples={#probe.samples} transitions={#probe.transitionIndexes} running={probe.running} startIndex={firstIndex}`
	)
	for _, message in probe.errors do
		warn(`[I19] {message}`)
	end
	local printed = 0
	for index, sample in probe.samples do
		if index >= firstIndex and selected[index] then
			if printed >= rowLimit then
				return index
			end
			print(HttpService:JSONEncode(sample))
			printed += 1
		end
	end
	return nil
end

globals.I19RaidTimingProbe = probe
task.spawn(function(): ()
	local lastKey: string? = nil
	while probe.running and #probe.samples < probe.maxSamples do
		local success, result = pcall(capture)
		if not success then
			table.insert(probe.errors, `{Workspace:GetServerTimeNow()}: {tostring(result)}`)
			warn(`[I19] sampler stopped: {tostring(result)}`)
			break
		end
		local sample = result :: Sample
		table.insert(probe.samples, sample)
		local key = transitionKey(sample)
		if key ~= lastKey then
			table.insert(probe.transitionIndexes, sample.index)
			lastKey = key
		end
		task.wait(probe.intervalSeconds)
	end
	probe.stop()
end)

--[[ SECOND EXECUTE_LUAU SNIPPET (paste separately on the same Play SERVER)
--!strict
type ProbeReader = {
    running: boolean,
    samples: { unknown },
    stop: () -> (),
    printTransitions: (number?, number?, number?, number?) -> number?,
}
local probe = (_G :: { I19RaidTimingProbe: ProbeReader? }).I19RaidTimingProbe
assert(probe, "Probe missing: use the SAME Play server/context; rerun the first snippet if needed")
print("I19 cross-call storage verified; samples:", #probe.samples, "running:", probe.running)
local nextIndex = probe.printTransitions(3, 3, 1, 40)
print("I19 next page start index (nil means finished):", nextIndex)
-- For another page, paste this snippet again with the printed index replacing 1.
-- The default is 40 JSON rows; maxRows is capped at 100.
-- To stop later, call probe.stop() in this snippet. This changes only probe state.
-- Full data remains in probe.samples until replaced or Play stops.
]]

return "I19 sampler started in _G.I19RaidTimingProbe; run the second snippet to verify cross-call storage."
