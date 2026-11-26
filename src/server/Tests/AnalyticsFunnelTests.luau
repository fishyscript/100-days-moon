--!strict
-- Offline checks for the analytics funnel (docs/specs/analytics-funnel.md): the bucket
-- rules, the config's step tables, the sender (with a fake AnalyticsService) and the
-- run-side system (with fake event sources).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
local RunAnalyticsSystem = require(script.Parent.Parent.Systems.RunAnalyticsSystem)

local Tests = {}

type Call = { kind: string, player: any, name: string, step: number?, value: number?, session: string?, fields: any }

local function fakePlayer(userId: number): any
	return { UserId = userId, Name = `P{userId}` }
end

function Tests.Run(): { casesTested: number }
	local casesTested = 0
	local function check(condition: boolean, message: string)
		assert(condition, message)
		casesTested += 1
	end

	-- Buckets
	check(AnalyticsBuckets.PartySize(1) == "1", "party of 1")
	check(AnalyticsBuckets.PartySize(4) == "4", "party of 4")
	check(AnalyticsBuckets.PartySize(5) == "5-6" and AnalyticsBuckets.PartySize(6) == "5-6", "party of 5 or 6")
	check(AnalyticsBuckets.PartySize(0) == "Unknown", "party of 0")
	check(AnalyticsBuckets.PartySize(0 / 0) == "Unknown", "NaN party")
	check(AnalyticsBuckets.PartySize("3") == "Unknown", "string party")
	check(AnalyticsBuckets.PercentBand(0, 2304) == "0-9%", "no fog revealed")
	check(AnalyticsBuckets.PercentBand(1000, 2304) == "40-49%", "fog share band")
	check(AnalyticsBuckets.PercentBand(2304, 2304) == "100%", "all fog revealed")
	check(AnalyticsBuckets.PercentBand(5, 0) == "Unknown", "no fog grid")
	check(AnalyticsBuckets.PercentBand(0 / 0, 10) == "Unknown", "NaN fog share")
	check(AnalyticsBuckets.DayBand(1) == "1-2" and AnalyticsBuckets.DayBand(2) == "1-2", "days 1-2")
	check(AnalyticsBuckets.DayBand(3) == "3-6" and AnalyticsBuckets.DayBand(6) == "3-6", "days 3-6")
	check(AnalyticsBuckets.DayBand(9) == "7-9" and AnalyticsBuckets.DayBand(10) == "10-19", "days 9 and 10")
	check(AnalyticsBuckets.DayBand(34) == "20-34" and AnalyticsBuckets.DayBand(35) == "35-49", "days 34 and 35")
	check(AnalyticsBuckets.DayBand(99) == "85-99" and AnalyticsBuckets.DayBand(100) == "100+", "days 99 and 100")
	check(AnalyticsBuckets.DayBand(5000) == "100+", "late infinite day")
	check(AnalyticsBuckets.DayBand(0) == "Unknown" and AnalyticsBuckets.DayBand(math.huge) == "Unknown", "bad days")
	check(AnalyticsBuckets.DeathCause("Alien") == "Alien", "alien death")
	check(AnalyticsBuckets.DeathCause("Oxygen") == "Oxygen", "oxygen death")
	check(AnalyticsBuckets.DeathCause("Hunger") == "Hunger", "hunger death")
	check(AnalyticsBuckets.DeathCause("Meteor") == "Meteor", "meteor death")
	check(AnalyticsBuckets.DeathCause("x") == "Other" and AnalyticsBuckets.DeathCause(nil) == "Other", "other death")
	check(AnalyticsBuckets.RunEndCause(true, false, false) == "Won", "won")
	check(AnalyticsBuckets.RunEndCause(false, true, false) == "GeneratorDestroyed", "generator destroyed")
	check(AnalyticsBuckets.RunEndCause(false, true, true) == "GeneratorDestroyed", "generator beats a wipe")
	check(AnalyticsBuckets.RunEndCause(false, false, true) == "Wipe", "wipe")
	check(AnalyticsBuckets.RunEndCause(false, false, false) == "AllLeft", "all left")
	check(AnalyticsBuckets.Count(0 / 0, 0, 10) == 0, "NaN count")
	check(AnalyticsBuckets.Count(99, 0, 10) == 10 and AnalyticsBuckets.Count(-4, 0, 10) == 0, "clamped count")
	check(AnalyticsBuckets.Count(2.5, 0, 10) == 3, "rounded count")

	local marks = AnalyticsConfig.FUNNELS.Run.dayMarks
	local function crossedDays(previous: any, current: any): string
		local days: { string } = {}
		for _, mark in AnalyticsBuckets.CrossedDayMarks(marks, previous, current) do
			table.insert(days, tostring(mark.day))
		end
		return table.concat(days, ",")
	end
	check(crossedDays(1, 2) == "", "day 2 crosses nothing")
	check(crossedDays(2, 3) == "3", "day 3")
	check(crossedDays(9, 17) == "10", "a rescue skip from 9 to 17 crosses day 10 once")
	check(crossedDays(10, 17) == "", "day 10 is not crossed twice")
	check(crossedDays(48, 56) == "50", "48 to 56 crosses day 50")
	check(crossedDays(1, 9) == "3,5", "one jump can cross two marks")
	check(crossedDays(92, 100) == "100", "the winning day")
	check(crossedDays(5, 5) == "" and crossedDays(7, 3) == "", "no backwards or empty change")
	check(crossedDays(0 / 0, 10) == "" and crossedDays(1, "10") == "", "bad day input")

	-- Config: one numbering across both tables, no duplicates, steps in order.
	local seen: { [number]: string } = {}
	local count = 0
	for id, definition in AnalyticsConfig.ONBOARDING_STEPS :: { [string]: AnalyticsConfig.Step } do
		check(seen[definition.step] == nil, `onboarding step {definition.step} is used twice`)
		seen[definition.step] = id
		count += 1
	end
	for index = 1, count do
		check(seen[index] ~= nil, `onboarding step {index} is missing`)
	end
	local shared = {
		JoinedExpedition = "ArrivedInRun",
		FirstContactStarted = "FirstContactStarted",
		CompletedFirstContact = "FirstContactCleared",
		RestoredPower = "GeneratorStarted",
		CraftedBracelet = "BraceletEquipped",
	}
	for legacyId, sharedId in shared do
		local legacy = (GameConfig.ONBOARDING_ANALYTICS.ONBOARDING_STEPS :: any)[legacyId]
		local current = (AnalyticsConfig.ONBOARDING_STEPS :: any)[sharedId]
		check(legacy ~= nil and current ~= nil, `{legacyId} is missing from a step table`)
		check(legacy.step == current.step, `{legacyId} and {sharedId} disagree on the step number`)
		check(legacy.name == current.name, `{legacyId} and {sharedId} disagree on the step name`)
	end
	local previousDay, previousStep = 0, AnalyticsConfig.FUNNELS.Run.started.step
	for _, mark in marks do
		check(mark.day > previousDay and mark.step == previousStep + 1, `Run mark {mark.name} is out of order`)
		previousDay, previousStep = mark.day, mark.step
	end
	local eventCount = 0
	for _ in AnalyticsConfig.EVENTS do
		eventCount += 1
	end
	-- The platform allows about 100 names (docs/specs/analytics-funnel.md, "C. Custom events"); this
	-- keeps the list deliberate.
	check(eventCount <= 40, "too many custom event names")

	-- Sender, with a fake service.
	local calls: { Call } = {}
	local warnings: { string } = {}
	local now = 0
	local studio = false
	local connected = true
	local playerCount = 1
	local failing = false
	local service: any = {}
	function service:LogOnboardingFunnelStepEvent(player: any, step: number, name: string, fields: any)
		if failing then
			error("boom")
		end
		table.insert(calls, { kind = "Onboarding", player = player, name = name, step = step, fields = fields })
	end
	function service:LogFunnelStepEvent(
		player: any,
		funnel: string,
		session: string,
		step: number,
		name: string,
		fields: any
	)
		table.insert(calls, {
			kind = "Funnel:" .. funnel,
			player = player,
			name = name,
			step = step,
			session = session,
			fields = fields,
		})
	end
	function service:LogCustomEvent(player: any, name: string, value: number, fields: any)
		table.insert(calls, { kind = "Custom", player = player, name = name, value = value, fields = fields })
	end
	function service:LogEconomyEvent(
		player: any,
		flow: any,
		currency: string,
		amount: number,
		balance: number,
		transactionType: string,
		sku: string
	)
		table.insert(calls, {
			kind = "Economy",
			player = player,
			name = sku,
			value = amount,
			fields = { flow = flow, currency = currency, balance = balance, transactionType = transactionType },
		})
	end
	local function configure()
		GameAnalytics.Configure({
			service = service,
			isStudio = function(): boolean
				return studio
			end,
			clock = function(): number
				return now
			end,
			playerCount = function(): number
				return playerCount
			end,
			isConnected = function(): boolean
				return connected
			end,
			fieldKeys = { "F1", "F2", "F3" },
			flowTypes = { Source = "SOURCE", Sink = "SINK" },
			warn = function(message: string)
				table.insert(warnings, message)
			end,
		})
		table.clear(calls)
		table.clear(warnings)
	end
	local alice = fakePlayer(1)
	local steps = AnalyticsConfig.ONBOARDING_STEPS

	configure()
	GameAnalytics.LogOnboardingStep(alice, steps.LobbyLoaded, { "1" })
	check(#calls == 1 and calls[1].kind == "Onboarding", "onboarding step is sent")
	check(calls[1].step == 1 and calls[1].name == "Lobby Loaded", "onboarding step number and name")
	check(calls[1].fields.F1 == "1" and calls[1].fields.F2 == nil, "fields map to the custom field keys")

	GameAnalytics.LogFunnelStep(alice, "Run", "run-1", AnalyticsConfig.FUNNELS.Run.started, { "2", "Medic", "Normal" })
	check(calls[2].kind == "Funnel:Run" and calls[2].session == "run-1" and calls[2].step == 1, "funnel step is sent")
	check(calls[2].fields.F2 == "Medic" and calls[2].fields.F3 == "Normal", "three fields are sent")
	GameAnalytics.LogFunnelStep(alice, "Run", "", AnalyticsConfig.FUNNELS.Run.started, nil)
	check(#calls == 2, "a funnel step without a session id is not sent")

	GameAnalytics.LogCustom(alice, "RunEnded", 12, { "Wipe", "1", "Normal", "ignored" })
	check(calls[3].kind == "Custom" and calls[3].value == 12 and calls[3].fields.F1 == "Wipe", "custom event is sent")
	local fieldCount = 0
	for _ in calls[3].fields do
		fieldCount += 1
	end
	check(fieldCount == 3, "a fourth field is dropped")
	GameAnalytics.LogCustom(alice, "RunEnded", 0 / 0, nil)
	GameAnalytics.LogCustom(alice, "RunEnded", math.huge, nil)
	check(#calls == 3, "NaN and infinite values are not sent")

	GameAnalytics.LogEconomy(alice, "Sink", 100, 40, "Shop", "Medic")
	check(calls[4].kind == "Economy" and calls[4].fields.flow == "SINK", "economy sink is sent")
	check(calls[4].fields.currency == "Coins" and calls[4].fields.balance == 40, "economy currency and balance")
	GameAnalytics.LogEconomy(alice, "Source", 0, 40, "Gameplay", "Quest")
	GameAnalytics.LogEconomy(alice, "Source", -5, 40, "Gameplay", "Quest")
	GameAnalytics.LogEconomy(alice, "Source", 5, -1, "Gameplay", "Quest")
	GameAnalytics.LogEconomy(alice, "Source", 0 / 0, 40, "Gameplay", "Quest")
	check(#calls == 4, "zero, negative and NaN economy amounts are not sent")

	configure()
	studio = true
	GameAnalytics.LogCustom(alice, "RunEnded", 1, nil)
	check(#calls == 0, "nothing is sent in Studio")
	studio = false
	connected = false
	GameAnalytics.LogCustom(alice, "RunEnded", 1, nil)
	check(#calls == 0, "nothing is sent for a player who has left")
	connected = true

	configure()
	failing = true
	GameAnalytics.LogOnboardingStep(alice, steps.LobbyLoaded, nil)
	failing = false
	check(#calls == 0 and #warnings == 1, "a throwing service warns and does not propagate")

	-- Rate limit: (120 + 20 x 1) x 0.8 = 112 a minute; the bucket holds a quarter, 28.
	configure()
	now = 1000
	for _ = 1, 200 do
		GameAnalytics.LogCustom(alice, "RunEnded", 1, nil)
	end
	check(#calls == 28, `the bucket allows a quarter-minute burst, got {#calls}`)
	check(#warnings == 1, "dropping warns once")
	now = 1007.5
	for _ = 1, 200 do
		GameAnalytics.LogCustom(alice, "RunEnded", 1, nil)
	end
	check(#calls == 28 + 14, `7.5 seconds refill 14 events, got {#calls}`)
	check(#warnings == 1, "no second warning inside the interval")
	now = 5000
	for _ = 1, 200 do
		GameAnalytics.LogCustom(alice, "RunEnded", 1, nil)
	end
	check(#calls == 28 + 14 + 28, "the bucket never holds more than its burst")
	check(#warnings == 2, "a later drop warns again")
	GameAnalytics.Configure(nil)

	-- Run-side system, with fake sources.
	local bob = fakePlayer(2)
	local handlers: { [string]: any } = {}
	local roster: { any } = { alice, bob }
	local alive: { [any]: boolean } = { [alice] = true, [bob] = true }
	local runs: { [any]: number? } = { [alice] = 0, [bob] = 1 }
	local day = 1
	local clock = 0
	local delivered = 0
	local health, maxHealth = 250, 250
	local infinite = false
	local runActive = false
	local destroyed = false
	local sent: { Call } = {}
	local function listen(name: string): any
		return function(callback: any)
			handlers[name] = callback
		end
	end
	RunAnalyticsSystem.Bind({
		onRunStateChanged = listen("state"),
		onDayAdvanced = listen("day"),
		onRaidStarted = listen("raidStarted"),
		onRaidFinished = listen("raidFinished"),
		onDied = listen("died"),
		onGeneratorLevelChanged = listen("level"),
		onRescueDelivered = listen("rescue"),
		onDeparted = listen("departed"),
		onIntroFinished = listen("intro"),
		onOxygenUpgraded = listen("oxygen"),
		players = function(): { any }
			return roster
		end,
		isParticipant = function(player: any): boolean
			return table.find(roster, player) ~= nil
		end,
		-- Like RunState.IsPlayerAliveInRun: nobody is alive in a run that isn't Active.
		isAlive = function(player: any): boolean
			return runActive and alive[player] == true
		end,
		isInfinite = function(): boolean
			return infinite
		end,
		currentDay = function(): number
			return day
		end,
		deliveredCount = function(): number
			return delivered
		end,
		generatorHealth = function(): (number, number)
			return health, maxHealth
		end,
		generatorDestroyed = function(): boolean
			return destroyed
		end,
		runId = function(): string
			return "run-9"
		end,
		classId = function(player: any): string
			return if player == alice then "Medic" else "Astronaut"
		end,
		runsPlayed = function(player: any): number?
			return runs[player]
		end,
		clock = function(): number
			return clock
		end,
		logOnboardingStep = function(player: any, definition: any, fields: any)
			table.insert(sent, {
				kind = "Onboarding",
				player = player,
				name = definition.name,
				step = definition.step,
				fields = fields,
			})
		end,
		logFunnelStep = function(player: any, funnel: string, session: string, definition: any, fields: any)
			table.insert(sent, {
				kind = "Funnel",
				player = player,
				name = definition.name,
				step = definition.step,
				session = session,
				fields = fields,
			})
		end,
		logCustom = function(player: any, name: string, value: number, fields: any)
			table.insert(sent, { kind = "Custom", player = player, name = name, value = value, fields = fields })
		end,
		fogChunks = function(): (number, number)
			return 700, 2304
		end,
	} :: any)
	local function setRunState(state: string)
		runActive = state == "Active"
		handlers.state(state)
	end
	local function find(kind: string, name: string, player: any?): { Call }
		local found: { Call } = {}
		for _, call in sent do
			if call.kind == kind and call.name == name and (player == nil or call.player == player) then
				table.insert(found, call)
			end
		end
		return found
	end

	handlers.day(1, 12)
	handlers.died(alice, "Alien")
	handlers.level(2)
	check(#sent == 0, "nothing is logged before the run is active")

	setRunState("Active")
	local party = find("Custom", "PartyAtStart")
	check(
		#party == 1 and party[1].value == 2 and party[1].player == alice,
		"party size is logged once, on the first user id"
	)
	check(party[1].fields[1] == "Normal", "party event carries the mode")
	check(#find("Funnel", "Started") == 2, "Run step 1 for each participant")
	check(find("Funnel", "Started", alice)[1].fields[2] == "Medic", "Run step carries the class")
	check(find("Funnel", "Started", alice)[1].session == "run-9", "Run step uses the run id")
	check(#find("Onboarding", "Second Run Started") == 1, "second-run step for the player with one run")
	check(find("Onboarding", "Second Run Started")[1].player == bob, "second-run step goes to that player")

	handlers.intro(true)
	local intro = find("Onboarding", "Intro Finished")
	check(
		#intro == 1 and intro[1].player == alice and intro[1].fields[2] == "Skipped",
		"intro step for the first-run player"
	)
	local introAlice = find("Custom", "IntroFinished", alice)
	local introBob = find("Custom", "IntroFinished", bob)
	check(#find("Custom", "IntroFinished") == 2, "the intro event is logged once per participant")
	check(
		#introAlice == 1 and introAlice[1].fields[1] == "Skipped" and introAlice[1].fields[2] == "FirstRun",
		"the intro event says skipped and first run"
	)
	check(
		#introBob == 1 and introBob[1].fields[2] == "Returning" and introBob[1].fields[3] == "2",
		"a veteran's intro event says returning, with the party size"
	)
	handlers.oxygen(alice)
	handlers.oxygen(bob)
	check(#find("Onboarding", "Oxygen Tank Crafted") == 1, "oxygen step only for the first-run player")

	clock = 300
	handlers.level(2)
	local level = find("Custom", "GeneratorLevel")
	check(#level == 1 and level[1].value == 5 and level[1].fields[1] == "2", "generator level with minutes since start")

	-- First Contact (raid 1) cleared: a raid result, but not the first-raid step.
	handlers.raidStarted("FirstContact", 1)
	clock = 340
	handlers.raidFinished("FirstContact", 1, "Cleared")
	check(#find("Custom", "RaidResult") == 1 and find("Custom", "RaidResult")[1].value == 40, "raid length in seconds")
	check(#find("Onboarding", "First Raid Survived") == 0, "First Contact is not the first raid")

	day = 3
	handlers.day(1, 3)
	check(#find("Funnel", "Day 3") == 2, "day 3 for each participant")
	handlers.raidStarted("Scouts", 2)
	health = 200
	clock = 400
	handlers.raidFinished("Other", 2, "Cleared")
	check(#find("Custom", "RaidResult") == 1, "a finish for another raid id is ignored")
	handlers.raidFinished("Scouts", 2, "Cleared")
	local raids = find("Custom", "RaidResult")
	check(#raids == 2 and raids[2].fields[1] == "3-6" and raids[2].fields[2] == "Cleared", "raid result fields")
	local lost = find("Custom", "RaidGeneratorLost")
	check(#lost == 2 and lost[2].value == 20, "generator health lost as a share")
	local survived = find("Onboarding", "First Raid Survived")
	check(#survived == 1 and survived[1].player == alice, "first-raid step for the living first-run player")
	handlers.raidStarted("Cancelled", 3)
	handlers.raidFinished("Cancelled", 3, "Cancelled")
	check(#find("Custom", "RaidResult") == 2, "a cancelled raid logs nothing")

	delivered = 1
	handlers.rescue()
	check(find("Custom", "AstronautRescued")[1].value == 1, "rescue count")

	day = 12
	handlers.day(3, 12)
	check(#find("Funnel", "Day 5") == 2 and #find("Funnel", "Day 10") == 2, "a skip logs every mark it crosses")
	local reached = find("Onboarding", "Reached Day 10")
	check(#reached == 1 and reached[1].player == alice, "day-10 step for the first-run player")
	day = 19
	handlers.day(12, 19)
	check(#find("Funnel", "Day 10") == 2 and #find("Onboarding", "Reached Day 10") == 1, "day 10 is logged once")

	alive[bob] = false
	handlers.died(bob, "Oxygen")
	local death = find("Custom", "PlayerDeath")
	check(#death == 1 and death[1].value == 19 and death[1].fields[1] == "Oxygen", "death with day and cause")
	check(death[1].fields[2] == "10-19", "death carries the day band")

	handlers.departed({ userId = 2, dayReached = 19, alive = false })
	local left = find("Custom", "RunLeftEarly")
	check(#left == 1 and left[1].value == 19 and left[1].fields[2] == "Dead", "early leave with day and state")

	-- Lost mid-raid with a player alive: the generator was destroyed.
	handlers.raidStarted("Probes", 4)
	clock = 1200
	destroyed = true
	setRunState("Lost")
	destroyed = false
	raids = find("Custom", "RaidResult")
	check(#raids == 3 and raids[3].fields[2] == "RunLost", "a raid in progress ends as RunLost")
	local ended = find("Custom", "RunEnded")
	check(
		#ended == 2 and ended[1].value == 19 and ended[1].fields[1] == "GeneratorDestroyed",
		"run end with day and cause"
	)
	check(find("Custom", "RunMinutes")[1].value == 20, "run length in minutes")
	local chunks = find("Custom", "ChunksRevealed")
	check(
		#chunks == 2 and chunks[1].value == 700 and chunks[1].fields[1] == "30-39%" and chunks[1].fields[2] == "10-19",
		"chunks revealed at run end with share and day band"
	)
	local firstEnded = find("Onboarding", "First Run Ended")
	check(#firstEnded == 1 and firstEnded[1].player == alice, "first-run-ended step")
	local before = #sent
	setRunState("Lost")
	handlers.day(19, 50)
	handlers.died(alice, "Alien")
	handlers.level(3)
	handlers.rescue()
	check(#sent == before, "nothing is logged after the run ends")

	-- A second run on the same binding: a wipe in infinite mode.
	table.clear(sent)
	infinite = true
	runs[alice] = 5
	runs[bob] = 5
	roster = { alice }
	alive[alice] = true
	day = 1
	clock = 2000
	setRunState("Active")
	check(find("Custom", "PartyAtStart")[1].fields[1] == "Infinite", "infinite mode is carried")
	check(#find("Onboarding", "Second Run Started") == 0, "veterans log no onboarding step")
	-- The last death fires before the run turns Lost (PlayerLifeSystem's order).
	alive[alice] = false
	day = 7
	handlers.died(alice, "Alien")
	setRunState("Lost")
	check(#find("Custom", "PlayerDeath") == 1, "the death that ends the run is logged")
	check(find("Custom", "RunEnded")[1].fields[1] == "Wipe", "a wipe")
	check(#find("Onboarding", "First Run Ended") == 0, "veterans log no first-run step")
	-- The last living player leaves: lost, nobody died, the generator is fine.
	table.clear(sent)
	alive[alice] = true
	setRunState("Active")
	setRunState("Lost")
	check(find("Custom", "RunEnded")[1].fields[1] == "AllLeft", "the last player leaving is not a wipe")
	table.clear(sent)
	roster = { alice }
	alive[alice] = true
	setRunState("Active")
	day = 100
	handlers.day(92, 100)
	setRunState("Won")
	check(#find("Funnel", "Day 100") == 1, "the winning day is logged")
	check(find("Custom", "RunEnded")[1].fields[1] == "Won" and find("Custom", "RunEnded")[1].value == 100, "a win")

	return { casesTested = casesTested }
end

return Tests
