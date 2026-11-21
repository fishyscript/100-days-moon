--!strict
-- Offline checks for the lobby half of the analytics funnel
-- (docs/specs/analytics-funnel.md): the coin tracker's rules and the lobby system, both
-- driven with fakes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local CoinFlowAnalytics = require(ServerScriptService.ServerShared.Analytics.CoinFlowAnalytics)
local LobbyAnalyticsSystem = require(script.Parent.Parent.Systems.LobbyAnalyticsSystem)

local Tests = {}

type Entry = { userId: number, flow: string, amount: number, balance: number, transactionType: string, sku: string }
type Call = { kind: string, player: any, name: string, step: number?, session: string?, value: number?, fields: any }

function Tests.Run(): { casesTested: number }
	local casesTested = 0
	local function check(condition: boolean, message: string)
		assert(condition, message)
		casesTested += 1
	end

	-- Coin tracker.
	local log: { Entry } = {}
	local now = 0
	local GRACE = 5
	local tracker = CoinFlowAnalytics.New(
		function(userId: number, flow: string, amount: number, balance: number, transactionType: string, sku: string)
			table.insert(log, {
				userId = userId,
				flow = flow,
				amount = amount,
				balance = balance,
				transactionType = transactionType,
				sku = sku,
			})
		end,
		function(): number
			return now
		end,
		GRACE
	)
	tracker.Tag(1, "Gameplay", "Quest")
	tracker.Observe(1, 100)
	check(#log == 0, "the first balance is a baseline, and a tag before it is dropped")
	tracker.Observe(1, 100)
	check(#log == 0, "an unchanged balance logs nothing")

	-- Reason first, then the change.
	tracker.Tag(1, "Gameplay", "DailyReward")
	tracker.Observe(1, 200)
	check(#log == 1 and log[1].flow == "Source" and log[1].amount == 100, "a tagged gain is a source")
	check(log[1].balance == 200 and log[1].sku == "DailyReward", "the gain carries its balance and reason")
	tracker.Observe(1, 250)
	check(#log == 1, "a reason is used once; the next change waits for its own")

	-- Change first, then the reason.
	tracker.Tag(1, "Gameplay", "Quest")
	check(#log == 2 and log[2].amount == 50 and log[2].sku == "Quest", "a reason after the change claims it")
	tracker.Observe(1, 150)
	now = 2
	tracker.Tag(1, "Shop", "Medic")
	check(#log == 3 and log[3].flow == "Sink" and log[3].amount == 100, "a spend is a sink")
	check(log[3].transactionType == "Shop" and log[3].sku == "Medic" and log[3].balance == 150, "the spend's reason")

	-- Nobody explains it.
	tracker.Observe(1, 175)
	check(tracker.Flush() == true and #log == 3, "an unexplained change is held during the grace period")
	now = 2 + GRACE + 0.1
	check(tracker.Flush() == false, "nothing is held after the grace period")
	check(#log == 4 and log[4].sku == "Other" and log[4].amount == 25, "an unexplained change is logged as Other")
	tracker.Tag(1, "Gameplay", "Quest")
	now += GRACE + 1
	tracker.Observe(1, 185)
	now += GRACE + 1
	tracker.Flush()
	check(#log == 5 and log[5].sku == "Other", "a stale reason is not used")

	-- A late reason does not claim an old change.
	tracker.Observe(1, 195)
	now += GRACE + 1
	tracker.Tag(1, "Gameplay", "Quest")
	check(#log == 6 and log[6].sku == "Other", "a reason after the grace period leaves the change as Other")
	tracker.Observe(1, 205)
	check(#log == 7 and log[7].sku == "Quest", "that reason then applies to the next change")

	-- Two unexplained changes in a row are both logged.
	tracker.Observe(1, 215)
	tracker.Observe(1, 225)
	check(#log == 8 and log[8].sku == "Other" and log[8].balance == 215, "a second change releases the first")
	tracker.Forget(1)
	check(#log == 9 and log[9].balance == 225, "leaving logs what was still held")
	tracker.Observe(1, 500)
	check(#log == 9, "after leaving, the next balance is a new baseline")

	-- A profile that loads with coins waiting in a message: the balance before the
	-- message is the baseline, so the reason and the first snapshot log the gain.
	tracker.Baseline(7, 40)
	tracker.Tag(7, "Gameplay", "RunSettlement")
	tracker.Observe(7, 90)
	check(#log == 10 and log[10].userId == 7 and log[10].amount == 50, "coins applied while loading are logged")
	check(log[10].sku == "RunSettlement", "with their reason")
	tracker.Baseline(7, 0)
	tracker.Observe(7, 90)
	check(#log == 10, "a baseline never replaces a known balance")

	-- Explain claims a change already seen and never waits for a later one.
	tracker.Explain(7, "Shop", "Recruit")
	tracker.Observe(7, 60)
	check(tracker.Flush() == true and #log == 10, "explaining nothing leaves no reason behind")
	tracker.Explain(7, "Shop", "Medic")
	check(#log == 11 and log[11].flow == "Sink" and log[11].sku == "Medic", "explaining a seen change logs it")
	tracker.Explain(7, "Shop", "Medic")
	check(#log == 11, "a change is explained once")
	tracker.Forget(7)

	-- Bad balances and other players.
	tracker.Observe(1, 0 / 0)
	tracker.Observe(1, -5)
	tracker.Observe(1, math.huge)
	check(#log == 11, "unusable balances are ignored")
	tracker.Observe(2, 10)
	tracker.Tag(2, "IAP", "Coins500")
	tracker.Observe(2, 510)
	tracker.Observe(1, 400)
	check(#log == 12 and log[12].userId == 2 and log[12].transactionType == "IAP", "players are tracked apart")

	local types = AnalyticsConfig.ECONOMY.TRANSACTION_TYPES
	local typeCount = 0
	for _ in types do
		typeCount += 1
	end
	check(typeCount <= 20, "too many transaction types")
	check(AnalyticsConfig.ECONOMY.REASON_GRACE_SECONDS > 0, "the grace period must be positive")

	-- Lobby system.
	local handlers: { [string]: any } = {}
	local sent: { Call } = {}
	local runs: { [any]: number? } = {}
	local nextSession = 0
	local shopClock = 0
	local function listen(name: string): any
		return function(callback: any)
			handlers[name] = callback
		end
	end
	LobbyAnalyticsSystem.Bind({
		onProfileChanged = listen("profile"),
		onQueueEvent = listen("queue"),
		onPromptFinished = listen("prompt"),
		onPurchaseGranted = listen("granted"),
		onPlayerRemoving = listen("removing"),
		runsPlayed = function(player: any): number?
			return runs[player]
		end,
		newSessionId = function(): string
			nextSession += 1
			return `s{nextSession}`
		end,
		clock = function(): number
			return shopClock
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
				kind = "Funnel:" .. funnel,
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
	} :: any)
	local function find(kind: string, name: string): { Call }
		local found: { Call } = {}
		for _, call in sent do
			if call.kind == kind and call.name == name then
				table.insert(found, call)
			end
		end
		return found
	end
	local newbie: any = { UserId = 1 }
	local veteran: any = { UserId = 2 }
	runs[veteran] = 4

	handlers.profile(newbie, false)
	check(#sent == 0, "nothing before the profile loads")
	runs[newbie] = 0
	handlers.profile(newbie, true)
	handlers.profile(newbie, true)
	handlers.profile(veteran, true)
	local loaded = find("Onboarding", "Lobby Loaded")
	check(#loaded == 1 and loaded[1].player == newbie and loaded[1].step == 1, "Lobby Loaded once, new players only")

	handlers.queue("SizeChosen", newbie, 2)
	check(#sent == 1, "a queue step without a zone entry is ignored")
	handlers.queue("ZoneEntered", newbie, 1)
	handlers.queue("SizeChosen", newbie, 2)
	handlers.queue("CountdownStarted", newbie, 2)
	handlers.queue("TeleportStarted", newbie, 2)
	local entered = find("Funnel:Queue", "Zone Entered")
	check(#entered == 1 and entered[1].session == "s1" and entered[1].fields[1] == "1", "zone entry opens a session")
	check(find("Funnel:Queue", "Size Chosen")[1].session == "s1", "later steps share the session")
	check(find("Funnel:Queue", "Countdown Started")[1].fields[1] == "2", "queue steps carry the party size")
	check(find("Funnel:Queue", "Teleport Started")[1].step == 4, "teleport is step 4")
	check(#find("Onboarding", "Entered Launch Zone") == 1, "onboarding step 2")
	check(#find("Onboarding", "Queue Confirmed") == 1, "onboarding step 3")
	handlers.queue("ZoneEntered", newbie, 1)
	check(find("Funnel:Queue", "Zone Entered")[2].session == "s2", "a second attempt is a new session")
	handlers.queue("ZoneEntered", veteran, 3)
	handlers.queue("CountdownStarted", veteran, 3)
	check(#find("Onboarding", "Entered Launch Zone") == 2, "only new players log onboarding steps (the newbie twice)")
	check(#find("Onboarding", "Queue Confirmed") == 1, "a veteran's countdown is not an onboarding step")
	handlers.queue("Unknown", newbie, 1)
	local beforeFail = #sent
	handlers.queue("TeleportFailed", newbie, 2)
	check(#sent == beforeFail + 1 and find("Custom", "TeleportFailed")[1].value == 1, "a failed teleport is one event")

	-- Shop funnel: 1 Purchase Prompted, 2 Purchase Granted.
	local MATCH = AnalyticsConfig.FUNNELS.Shop.MATCH_SECONDS
	local function prompted(): { Call }
		return find("Funnel:Shop", "Purchase Prompted")
	end
	local function granted(): { Call }
		return find("Funnel:Shop", "Purchase Granted")
	end

	local function last(list: { Call }): Call
		return list[#list]
	end
	-- Two developer products and a pass.
	local A, B, PASS = 11, 22, 33

	handlers.prompt(newbie, "Product", false, A)
	check(
		#prompted() == 1 and prompted()[1].step == 1 and prompted()[1].fields[2] == "Product",
		"a cancelled product prompt is step 1 and nothing more"
	)
	check(#granted() == 0, "a cancelled prompt grants nothing")

	-- The usual order: the receipt is saved, then the player taps OK and the prompt closes.
	handlers.granted(newbie, A)
	check(#granted() == 1 and granted()[1].step == 2, "a receipt is step 2")
	check(granted()[1].session ~= prompted()[1].session, "a receipt with no open prompt gets its own session")
	handlers.prompt(newbie, "Product", true, A)
	check(#prompted() == 1, "the prompt closing after its receipt is not a second attempt")

	-- The prompt closes first and the receipt follows.
	handlers.prompt(newbie, "Product", true, A)
	shopClock += 30
	handlers.granted(newbie, A)
	check(#prompted() == 2 and #granted() == 2, "prompt then receipt logs both steps")
	check(last(granted()).session == last(prompted()).session, "the receipt joins its prompt's session")

	-- A receipt later than the match window belongs to the expired prompt, so nothing waits
	-- for a later close.
	handlers.prompt(newbie, "Product", true, A)
	shopClock += MATCH + 1
	handlers.granted(newbie, A)
	check(#granted() == 3 and last(granted()).session ~= last(prompted()).session, "a late receipt is its own session")
	handlers.prompt(newbie, "Product", true, A)
	check(#prompted() == 4, "a late receipt doesn't swallow the next prompt")
	handlers.granted(newbie, A)
	check(#granted() == 4 and last(granted()).session == last(prompted()).session, "and that prompt's receipt joins it")

	-- A receipt-first wait expires too.
	handlers.granted(newbie, A)
	shopClock += MATCH + 1
	handlers.prompt(newbie, "Product", true, A)
	check(#granted() == 5 and #prompted() == 5, "a prompt long after an unmatched receipt is a new attempt")
	handlers.granted(newbie, A)
	check(#granted() == 6 and last(granted()).session == last(prompted()).session, "and its receipt joins it")

	-- Overlapping products: buy A, then open B and cancel while A's receipt is still saving.
	handlers.prompt(newbie, "Product", true, A)
	local promptA = last(prompted())
	handlers.prompt(newbie, "Product", false, B)
	handlers.granted(newbie, A)
	check(#prompted() == 7 and #granted() == 7, "a cancel of another product logs its own step 1")
	check(last(granted()).session == promptA.session, "and leaves A's prompt waiting for its receipt")

	-- A receipt waits for its own product's close only.
	handlers.granted(newbie, A)
	handlers.prompt(newbie, "Product", true, B)
	local promptB = last(prompted())
	check(#prompted() == 8, "A's waiting receipt doesn't swallow B's close")
	handlers.prompt(newbie, "Product", true, A)
	check(#prompted() == 8, "A's close matches A's waiting receipt")
	handlers.granted(newbie, B)
	check(#granted() == 9 and last(granted()).session == promptB.session, "B's receipt joins B's prompt")

	-- The same product bought twice in quick succession: receipts match in order.
	handlers.prompt(newbie, "Product", true, A)
	local first = last(prompted())
	handlers.prompt(newbie, "Product", true, A)
	local second = last(prompted())
	handlers.granted(newbie, A)
	handlers.granted(newbie, A)
	local grants = granted()
	check(
		#grants == 11 and grants[10].session == first.session and grants[11].session == second.session,
		"two prompts of one product each get their own receipt"
	)

	-- A cancelled prompt is always an attempt, even while a receipt waits for its close.
	handlers.granted(newbie, A)
	handlers.prompt(newbie, "Product", false, A)
	check(#granted() == 12 and #prompted() == 11, "a cancel after a receipt still logs step 1")
	handlers.prompt(newbie, "Product", true, A)
	check(#prompted() == 11, "the purchased close then matches the waiting receipt")

	-- Passes have no receipt: Roblox grants them when the player taps OK.
	handlers.prompt(newbie, "Pass", true, PASS)
	check(#prompted() == 12 and #granted() == 13, "a bought pass logs both steps")
	check(
		last(granted()).session == last(prompted()).session and last(granted()).fields[2] == "Pass",
		"in one Pass session"
	)
	handlers.prompt(newbie, "Pass", false, PASS)
	check(#prompted() == 13 and #granted() == 13, "a cancelled pass prompt is step 1 only")

	handlers.granted(newbie, A)
	handlers.removing(newbie)
	handlers.queue("SizeChosen", newbie, 2)
	check(#find("Funnel:Queue", "Size Chosen") == 1, "a leaver's queue session is dropped")
	handlers.prompt(newbie, "Product", true, A)
	check(#prompted() == 14, "a leaver's waiting receipt is dropped")

	return { casesTested = casesTested }
end

return Tests
