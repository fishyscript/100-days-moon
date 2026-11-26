--!strict

-- Sends the run's analytics (docs/specs/analytics-funnel.md): the Run funnel by day,
-- run end with day and cause, raids, deaths, generator levels, rescues, and the later
-- onboarding steps. It only listens; it changes no game state.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

type Step = AnalyticsConfig.Step
type Fields = { string }

export type Departure = {
	userId: number,
	dayReached: number,
	alive: boolean,
}

-- Where the events come from and go to. Init wires the real systems; tests pass their
-- own (AnalyticsFunnelTests).
export type Sources = {
	onRunStateChanged: (callback: (string) -> ()) -> (),
	onDayAdvanced: (callback: (number, number) -> ()) -> (),
	onRaidStarted: (callback: (string, number) -> ()) -> (),
	onRaidFinished: (callback: (string, number, string) -> ()) -> (),
	onDied: (callback: (Player, string?) -> ()) -> (),
	onGeneratorLevelChanged: (callback: (number) -> ()) -> (),
	onRescueDelivered: (callback: () -> ()) -> (),
	onDeparted: (callback: (Departure) -> ()) -> (),
	onIntroFinished: (callback: (boolean) -> ()) -> (),
	onOxygenUpgraded: (callback: (Player) -> ()) -> (),
	players: () -> { Player },
	isParticipant: (Player) -> boolean,
	isAlive: (Player) -> boolean,
	isInfinite: () -> boolean,
	currentDay: () -> number,
	deliveredCount: () -> number,
	-- Current and maximum generator health.
	generatorHealth: () -> (number, number),
	-- True once the generator's Life Support Critical ran out and ended the run.
	generatorDestroyed: () -> boolean,
	runId: (Player) -> string,
	classId: (Player) -> string,
	-- Runs finished before this one; nil while the profile isn't loaded.
	runsPlayed: (Player) -> number?,
	clock: () -> number,
	logOnboardingStep: (Player, Step, Fields?) -> (),
	logFunnelStep: (Player, string, string, Step, Fields?) -> (),
	logCustom: (Player, string, number, Fields?) -> (),
	-- Fog-of-war chunks revealed this run and in the grid; nil where fog of war isn't wired.
	fogChunks: (() -> (number, number))?,
}

type ActiveRaid = {
	id: string,
	startedAt: number,
	healthAtStart: number,
}

local RunAnalyticsSystem = {
	-- Any order works: the events it listens to exist once their modules load.
	Priority = 96,
}

local EVENTS = AnalyticsConfig.EVENTS
local GENERATOR_HEALTH = GameConfig.GENERATOR.HEALTH
local ONBOARDING = AnalyticsConfig.ONBOARDING_STEPS
local RUN_FUNNEL = AnalyticsConfig.FUNNELS.Run
-- RaidDirector numbers the opening's First Contact as raid 1.
local FIRST_CONTACT_RAID_NUMBER = 1
local MAX_DAY = 1_000_000
local MAX_MINUTES = 100_000
local MAX_SECONDS = 100_000
local MAX_CHUNKS = 65_535

local initialized = false

function RunAnalyticsSystem.Bind(sources: Sources)
	local runStartedAt: number? = nil
	local runEnded = false
	local activeRaid: ActiveRaid? = nil
	local runsAtStart: { [number]: number } = {}
	-- Participants who died for good this run.
	local diedUserIds: { [number]: boolean } = {}

	local function participants(): { Player }
		local list: { Player } = {}
		for _, player in sources.players() do
			if sources.isParticipant(player) then
				table.insert(list, player)
			end
		end
		table.sort(list, function(a: Player, b: Player): boolean
			return a.UserId < b.UserId
		end)
		return list
	end

	-- Runs finished before this one, read once so the run's own settlement can't change it.
	local function getRunsAtStart(player: Player): number?
		local cached = runsAtStart[player.UserId]
		if cached ~= nil then
			return cached
		end
		local runs = sources.runsPlayed(player)
		if runs ~= nil then
			runsAtStart[player.UserId] = runs
		end
		return runs
	end

	local function isFirstRun(player: Player): boolean
		return getRunsAtStart(player) == 0
	end

	local function partyBucket(): string
		return AnalyticsBuckets.PartySize(#participants())
	end

	local function mode(): string
		return AnalyticsBuckets.Mode(sources.isInfinite())
	end

	local function minutesSinceStart(): number
		local startedAt = runStartedAt
		if startedAt == nil then
			return 0
		end
		return AnalyticsBuckets.Count((sources.clock() - startedAt) / 60, 0, MAX_MINUTES)
	end

	local function runFields(player: Player): Fields
		return { partyBucket(), sources.classId(player), mode() }
	end

	-- Server-wide events are logged against one participant so each happens once.
	local function logOnce(eventName: string, value: number, fields: Fields)
		local first: Player? = participants()[1]
		if first then
			sources.logCustom(first, eventName, value, fields)
		end
	end

	local function finishRaid(outcome: AnalyticsBuckets.RaidOutcome)
		local raid = activeRaid
		if raid == nil then
			return
		end
		activeRaid = nil
		local dayBand = AnalyticsBuckets.DayBand(sources.currentDay())
		local seconds = AnalyticsBuckets.Count(sources.clock() - raid.startedAt, 0, MAX_SECONDS)
		logOnce(EVENTS.RaidResult, seconds, { dayBand, outcome, partyBucket() })
		local health, maxHealth = sources.generatorHealth()
		if maxHealth > 0 then
			local lostShare = (raid.healthAtStart - health) / maxHealth * 100
			logOnce(EVENTS.RaidGeneratorLost, AnalyticsBuckets.Count(lostShare, 0, 100), { dayBand, partyBucket() })
		end
	end

	local function startRun()
		runStartedAt = sources.clock()
		runEnded = false
		activeRaid = nil
		table.clear(runsAtStart)
		table.clear(diedUserIds)
		local party = participants()
		logOnce(EVENTS.PartyAtStart, #party, { mode() })
		for _, player in party do
			sources.logFunnelStep(player, RUN_FUNNEL.name, sources.runId(player), RUN_FUNNEL.started, runFields(player))
			if getRunsAtStart(player) == 1 then
				sources.logOnboardingStep(player, ONBOARDING.SecondRunStarted, { partyBucket() })
			end
		end
	end

	local function endRun(won: boolean)
		if runEnded or runStartedAt == nil then
			return
		end
		runEnded = true
		local party = participants()
		-- RunState no longer reports anyone alive once the run has ended, so a wipe is
		-- told from this run's own deaths: a participant who never died was leaving.
		local everyoneDied = true
		for _, player in party do
			if not diedUserIds[player.UserId] then
				everyoneDied = false
			end
		end
		if not won then
			finishRaid("RunLost")
		end
		local cause = AnalyticsBuckets.RunEndCause(won, sources.generatorDestroyed(), everyoneDied)
		local day = AnalyticsBuckets.Count(sources.currentDay(), 1, MAX_DAY)
		local minutes = minutesSinceStart()
		local fogChunks = sources.fogChunks
		local revealed, totalChunks = 0, 0
		if fogChunks ~= nil then
			revealed, totalChunks = fogChunks()
		end
		local fogFields: Fields =
			{ AnalyticsBuckets.PercentBand(revealed, totalChunks), AnalyticsBuckets.DayBand(sources.currentDay()) }
		for _, player in party do
			local fields: Fields = { cause, partyBucket(), mode() }
			sources.logCustom(player, EVENTS.RunEnded, day, fields)
			sources.logCustom(player, EVENTS.RunMinutes, minutes, fields)
			if totalChunks > 0 then
				sources.logCustom(
					player,
					EVENTS.ChunksRevealed,
					AnalyticsBuckets.Count(revealed, 0, MAX_CHUNKS),
					fogFields
				)
			end
			if isFirstRun(player) then
				sources.logOnboardingStep(player, ONBOARDING.FirstRunEnded, { partyBucket() })
			end
		end
	end

	sources.onRunStateChanged(function(state: string)
		if state == "Active" then
			startRun()
		elseif state == "Won" then
			endRun(true)
		elseif state == "Lost" then
			endRun(false)
		end
	end)

	sources.onDayAdvanced(function(previousDay: number, currentDay: number)
		if runStartedAt == nil or runEnded then
			return
		end
		local crossed = AnalyticsBuckets.CrossedDayMarks(RUN_FUNNEL.dayMarks, previousDay, currentDay)
		local reachedOnboardingDay = previousDay < AnalyticsConfig.ONBOARDING_DAY_MARK
			and currentDay >= AnalyticsConfig.ONBOARDING_DAY_MARK
		if #crossed == 0 and not reachedOnboardingDay then
			return
		end
		for _, player in participants() do
			for _, mark in crossed do
				sources.logFunnelStep(
					player,
					RUN_FUNNEL.name,
					sources.runId(player),
					{ step = mark.step, name = mark.name },
					runFields(player)
				)
			end
			if reachedOnboardingDay and isFirstRun(player) then
				sources.logOnboardingStep(player, ONBOARDING.ReachedDay10, { partyBucket() })
			end
		end
	end)

	sources.onRaidStarted(function(raidId: string, _number: number)
		if runStartedAt == nil or runEnded then
			return
		end
		local health = sources.generatorHealth()
		activeRaid = { id = raidId, startedAt = sources.clock(), healthAtStart = health }
	end)

	sources.onRaidFinished(function(raidId: string, number: number, outcome: string)
		local raid = activeRaid
		if raid == nil or raid.id ~= raidId or runEnded then
			return
		end
		if outcome ~= "Cleared" and outcome ~= "Aborted" then
			activeRaid = nil
			return
		end
		finishRaid(outcome)
		if outcome == "Cleared" and number > FIRST_CONTACT_RAID_NUMBER then
			for _, player in participants() do
				if sources.isAlive(player) and isFirstRun(player) then
					sources.logOnboardingStep(player, ONBOARDING.FirstRaidSurvived, { partyBucket() })
				end
			end
		end
	end)

	sources.onDied(function(player: Player, cause: string?)
		if runStartedAt == nil or runEnded or not sources.isParticipant(player) then
			return
		end
		diedUserIds[player.UserId] = true
		local day = sources.currentDay()
		local fields: Fields = { AnalyticsBuckets.DeathCause(cause), AnalyticsBuckets.DayBand(day), partyBucket() }
		sources.logCustom(player, EVENTS.PlayerDeath, AnalyticsBuckets.Count(day, 1, MAX_DAY), fields)
	end)

	sources.onGeneratorLevelChanged(function(level: number)
		if runStartedAt == nil or runEnded then
			return
		end
		logOnce(
			EVENTS.GeneratorLevel,
			minutesSinceStart(),
			{ tostring(AnalyticsBuckets.Count(level, 0, 9)), partyBucket() }
		)
	end)

	sources.onRescueDelivered(function()
		if runStartedAt == nil or runEnded then
			return
		end
		logOnce(
			EVENTS.AstronautRescued,
			AnalyticsBuckets.Count(sources.deliveredCount(), 0, 100),
			{ AnalyticsBuckets.DayBand(sources.currentDay()), partyBucket() }
		)
	end)

	-- The leaver is already gone, so the event is logged against a remaining participant;
	-- nothing is logged when the last player leaves (RunEnded then says AllLeft).
	sources.onDeparted(function(departure: Departure)
		if runStartedAt == nil or runEnded then
			return
		end
		logOnce(
			EVENTS.RunLeftEarly,
			AnalyticsBuckets.Count(departure.dayReached, 1, MAX_DAY),
			{ partyBucket(), if departure.alive then "Alive" else "Dead", mode() }
		)
	end)

	sources.onIntroFinished(function(skipped: boolean)
		local party = partyBucket()
		for _, player in participants() do
			local runs = getRunsAtStart(player)
			sources.logCustom(player, EVENTS.IntroFinished, 1, {
				if skipped then "Skipped" else "Watched",
				if runs == nil then "Unknown" elseif runs == 0 then "FirstRun" else "Returning",
				party,
			})
			if isFirstRun(player) then
				sources.logOnboardingStep(
					player,
					ONBOARDING.IntroFinished,
					{ partyBucket(), if skipped then "Skipped" else "Watched" }
				)
			end
		end
	end)

	sources.onOxygenUpgraded(function(player: Player)
		if sources.isParticipant(player) and isFirstRun(player) then
			sources.logOnboardingStep(player, ONBOARDING.OxygenTankCrafted, { partyBucket() })
		end
	end)
end

function RunAnalyticsSystem.Init()
	if initialized then
		return
	end
	initialized = true
	local CoinFlowAnalytics = require(ServerScriptService.ServerShared.Analytics.CoinFlowAnalytics)
	local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
	local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
	local ClassState = require(script.Parent.Parent.Modules.ExpeditionClassState)
	local DayCycle = require(script.Parent.DayCycle)
	local FogOfWarSystem = require(script.Parent.FogOfWarSystem)
	local Oxygen = require(script.Parent.Oxygen)
	local PlayerLifeSystem = require(script.Parent.PlayerLifeSystem)
	local RaidDirector = require(script.Parent.RaidDirector)
	local RescueSystem = require(script.Parent.RescueSystem)
	local RunIntroSystem = require(script.Parent.RunIntroSystem)
	local RunSessionSystem = require(script.Parent.RunSessionSystem)
	local RunState = require(script.Parent.RunState)
	local ShieldGenerator = require(script.Parent.ShieldGenerator)
	local fallbackRunId = if game.JobId ~= "" then game.JobId else "StudioRun"
	-- Coins also change here: the opening reward and the run's settlement.
	CoinFlowAnalytics.Start(PlayerDataService.OnSnapshotChanged)

	RunAnalyticsSystem.Bind({
		onRunStateChanged = function(callback)
			RunState.OnStateChanged(function(state)
				callback(state)
			end)
		end,
		onDayAdvanced = function(callback)
			DayCycle.OnDayAdvanced(callback)
		end,
		onRaidStarted = function(callback)
			RaidDirector.OnRaidStarted(callback)
		end,
		onRaidFinished = function(callback)
			RaidDirector.OnRaidFinished(function(raidId: string, number: number, outcome: any)
				callback(raidId, number, outcome)
			end)
		end,
		onDied = function(callback)
			PlayerLifeSystem.OnDied(callback)
		end,
		onGeneratorLevelChanged = function(callback)
			ShieldGenerator.OnLevelChanged(callback)
		end,
		onRescueDelivered = function(callback)
			RescueSystem.OnDelivered(callback)
		end,
		onDeparted = function(callback)
			RunSessionSystem.OnParticipantDeparted(function(departure)
				callback({
					userId = departure.userId,
					dayReached = departure.dayReached,
					alive = departure.alive,
				})
			end)
		end,
		onIntroFinished = function(callback)
			RunIntroSystem.OnFinished(callback)
		end,
		onOxygenUpgraded = function(callback)
			Oxygen.OnCapacityUpgraded(callback)
		end,
		players = function(): { Player }
			return Players:GetPlayers()
		end,
		isParticipant = function(player: Player): boolean
			return player.Parent == Players and RunState.IsParticipant(player)
		end,
		isAlive = RunState.IsPlayerAliveInRun,
		isInfinite = RunState.IsInfinite,
		currentDay = DayCycle.GetCurrentDay,
		deliveredCount = RescueSystem.GetDeliveredCount,
		generatorHealth = function(): (number, number)
			return ShieldGenerator.GetHealth(), ShieldGenerator.GetMaxHealth()
		end,
		generatorDestroyed = function(): boolean
			return Workspace:GetAttribute(GENERATOR_HEALTH.ATTRIBUTES.RUN_END_REASON)
				== GENERATOR_HEALTH.RUN_END_REASON_DESTROYED
		end,
		runId = function(player: Player): string
			local value = player:GetAttribute("ActiveRunId")
			return if type(value) == "string" and value ~= "" then value else fallbackRunId
		end,
		classId = ClassState.GetClassId,
		runsPlayed = function(player: Player): number?
			local snapshot = PlayerDataService.GetSnapshot(player)
			return if snapshot.ready then snapshot.runsPlayed else nil
		end,
		clock = os.clock,
		logOnboardingStep = GameAnalytics.LogOnboardingStep,
		logFunnelStep = GameAnalytics.LogFunnelStep,
		logCustom = GameAnalytics.LogCustom,
		fogChunks = function(): (number, number)
			return FogOfWarSystem.GetRevealedCount(), FogOfWarSystem.GetTotalCount()
		end,
	})
end

return RunAnalyticsSystem
