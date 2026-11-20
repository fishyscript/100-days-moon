--!strict

-- Data Tapes (docs/specs/exploration-content.md, phase 1): one tape per site type and the
-- config checks, the grant-once-per-run rule, the Index entries and their save round trip, the
-- once-per-account Coins across runs, and the real TapeSystem driven with fake sources (the
-- crew-wide grant, a late joiner, the TapeFound analytics call).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDConfig = require(ReplicatedStorage.Shared.Config.HUDConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)
local TapeRules = require(ReplicatedStorage.Shared.Modules.TapeRules)
local ProfileMutationRules = require(ServerScriptService.ServerShared.Data.ProfileMutationRules)
local TapeSystem = require(script.Parent.Parent.Systems.TapeSystem)

type Expected = { id: string, site: string, level: number }
type FakeProfile = {
	Unlocks: { [string]: boolean },
	Currencies: { StarDust: number },
	Index: IndexRules.IndexData,
}
type LogCall = { player: Player, eventName: string, value: number, fields: { string }? }

local TapeRulesTests = {}

-- Story order: by the generator level that brings each site into range.
local EXPECTED: { Expected } = {
	{ id = "TapeCargoLander", site = "CrashedCargoLander", level = 2 },
	{ id = "TapeDrillSite", site = "AbandonedDrillSite", level = 3 },
	{ id = "TapeRoverConvoy", site = "RoverConvoyWreck", level = 4 },
	{ id = "TapeResearchHabitat", site = "BuriedResearchHabitat", level = 4 },
	{ id = "TapeRidgeRelay", site = "BrokenRidgeRelay", level = 4 },
	{ id = "TapeMassDriver", site = "BrokenMassDriver", level = 5 },
	{ id = "TapeImpactAnomaly", site = "CrimsonImpactAnomaly", level = 5 },
	{ id = "TapeContainmentSite", site = "CrimsonContainmentSite", level = 5 },
}
-- The phase-2 sites' tapes exist only with their sites, after the last tape of their level.
local PHASE_2_SITES = GameConfig.EXPLORATION_PHASE_2.SITES_ENABLED
if PHASE_2_SITES then
	table.insert(EXPECTED, 6, { id = "TapeAlienNest", site = "AlienNest", level = 4 })
	table.insert(EXPECTED, 3, { id = "TapeLavaTube", site = "LavaTube", level = 3 })
end
-- The Crashed Probe's tape, first in story order, exists only with its site.
if GameConfig.CRASHED_PROBE.ENABLED then
	table.insert(EXPECTED, 1, { id = "TapeCrashedProbe", site = "CrashedProbe", level = 1 })
end
local STAGES = IndexConfig.STAGES

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for key, inner in value do
		result[key] = copy(inner)
	end
	return result
end

local function same(left: any, right: any): boolean
	if type(left) ~= "table" or type(right) ~= "table" then
		return left == right
	end
	for key, value in left do
		if not same(value, right[key]) then
			return false
		end
	end
	for key in right do
		if left[key] == nil then
			return false
		end
	end
	return true
end

local function fakePlayer(userId: number): Player
	return ({ UserId = userId, Name = `Player{userId}` } :: any) :: Player
end

local function newProfile(starDust: number): FakeProfile
	return { Unlocks = {}, Currencies = { StarDust = starDust }, Index = IndexRules.CreateEmpty() }
end

function TapeRulesTests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		assert(condition, message)
		cases += 1
	end

	local config: any = GameConfig.TAPES
	local pois: any = GameConfig.POIS

	-- Config: one tape for each enabled site type, in story order.
	local ordered = TapeRules.GetOrdered()
	-- Every site type has its tape (the phase-2 sites' since step 6 of
	-- docs/specs/exploration-phase-2.md).
	check(#config.EXCLUDED_SITE_TYPES == 0, "no site type is left without a tape")
	local enabledSites = 0
	for _, siteType in pois.ORDER do
		if pois.DEFINITIONS[siteType].enabled and table.find(config.EXCLUDED_SITE_TYPES, siteType) == nil then
			enabledSites += 1
		end
	end
	check(#ordered == #EXPECTED and enabledSites == #EXPECTED, "one tape per enabled site type")
	check(TapeRules.GetCoinReward() == 10, "a tape pays 10 Coins")
	local seenIds: { [string]: boolean } = {}
	local seenTitles: { [string]: boolean } = {}
	local previousLevel = 0
	for index, expected in EXPECTED do
		local tape = ordered[index]
		check(tape.id == expected.id and TapeRules.Get(expected.id) == tape, `{expected.id} keeps its place`)
		check(tape.siteType == expected.site, `{expected.id} is found at {expected.site}`)
		check(TapeRules.GetForSite(expected.site) == tape, `{expected.site} holds {expected.id}`)
		check(tape.level == expected.level, `{expected.id} comes into range at level {expected.level}`)
		check(tape.level >= previousLevel, `{expected.id} follows the story order by generator level`)
		previousLevel = tape.level
		check(not seenIds[tape.id] and not seenTitles[tape.title], `{expected.id} has its own id and title`)
		seenIds[tape.id] = true
		seenTitles[tape.title] = true
		check(tape.title ~= "" and #tape.title <= config.MAX_TITLE_LENGTH, `{expected.id} title fits a card`)
		check(tape.text ~= "" and #tape.text <= config.MAX_TEXT_LENGTH, `{expected.id} text fits the entry panel`)
		check(string.find(tape.text, "^[\32-\126]+$") ~= nil, `{expected.id} text is plain printable text`)
		check(tape.siteName ~= "", `{expected.id} names its site`)
		local grantId = TapeRules.GetGrantId(tape.id)
		check(grantId == config.GRANT_ID_PREFIX .. tape.id, `{expected.id} has its own grant id`)
		check(grantId ~= nil and #grantId <= 64, `{expected.id} grant id fits the once-only grant`)
		check(#tape.id <= IndexConfig.MAX_ENTRY_ID_LENGTH, `{expected.id} fits an Index entry id`)
		-- The tape can be reached: its site's content holds a supply cache.
		local site = pois.DEFINITIONS[tape.siteType]
		local profile = pois.CONTENT_PROFILES[site.contentProfileId]
		local hasCache = false
		for _, lootProfileId in profile.lootProfileIds do
			hasCache = hasCache or pois.LOOT_PROFILES[lootProfileId].spawnKind == "Cache"
		end
		check(site.enabled == true and hasCache, `{expected.site} is enabled and holds a supply cache`)
	end
	for _, siteType in pois.ORDER do
		local wantsTape = pois.DEFINITIONS[siteType].enabled and table.find(config.EXCLUDED_SITE_TYPES, siteType) == nil
		check(
			(TapeRules.GetForSite(siteType) ~= nil) == wantsTape,
			`site type {siteType} has a tape exactly when it is enabled and not excluded`
		)
	end
	check(TapeRules.Get("TapeProbe") == nil and TapeRules.GetGrantId("TapeProbe") == nil, "an unknown tape id")
	check(
		(TapeRules.GetForSite("LavaTube") ~= nil) == PHASE_2_SITES
			and (TapeRules.GetForSite("AlienNest") ~= nil) == PHASE_2_SITES,
		"the phase-2 sites have tapes exactly when they are switched on"
	)
	check(TapeRules.GetForSite(nil) == nil and TapeRules.GetForSite(7) == nil, "a hostile site type")

	-- Config validation: the live config passes; broken ones are refused at load.
	local function validate(change: (config: any, order: { string }, sites: any) -> ()): boolean
		local badConfig, badOrder, badSites = copy(config), copy(pois.ORDER), copy(pois.DEFINITIONS)
		change(badConfig, badOrder, badSites)
		return (pcall(TapeRules.ValidateConfig, badConfig, badOrder, badSites))
	end
	local function refuses(label: string, change: (config: any, order: { string }, sites: any) -> ()): ()
		check(not validate(change), `the config check refuses {label}`)
	end
	check(validate(function() end), "the live tape config is valid")
	check(not pcall(TapeRules.ValidateConfig, nil, pois.ORDER, pois.DEFINITIONS), "a missing config is refused")
	refuses("a site type with no tape", function(bad)
		bad.DEFINITIONS.TapeDrillSite = nil
		table.remove(bad.ORDER, assert(table.find(bad.ORDER, "TapeDrillSite")))
	end)
	refuses("a new site type nobody gave a tape", function(_, badOrder, badSites)
		table.insert(badOrder, "FutureSite")
		badSites.FutureSite = { enabled = true, minimumRevealLevel = 3 }
	end)
	refuses("two tapes at one site type", function(bad)
		bad.DEFINITIONS.TapeDrillSite.siteType = "CrashedCargoLander"
	end)
	refuses("an unknown site type", function(bad)
		bad.DEFINITIONS.TapeDrillSite.siteType = "MoonBase"
	end)
	refuses("a disabled site", function(_, _, badSites)
		badSites.CrashedCargoLander.enabled = false
	end)
	refuses("a tape listed twice", function(bad)
		table.insert(bad.ORDER, "TapeCargoLander")
	end)
	refuses("a tape missing from ORDER", function(bad)
		table.remove(bad.ORDER)
	end)
	refuses("an ORDER id with no definition", function(bad)
		table.insert(bad.ORDER, "TapeProbe")
	end)
	refuses("a title that is too long", function(bad)
		bad.DEFINITIONS.TapeRoverConvoy.title = string.rep("T", bad.MAX_TITLE_LENGTH + 1)
	end)
	refuses("an empty title", function(bad)
		bad.DEFINITIONS.TapeRoverConvoy.title = ""
	end)
	refuses("two tapes with one title", function(bad)
		bad.DEFINITIONS.TapeRoverConvoy.title = bad.DEFINITIONS.TapeDrillSite.title
	end)
	refuses("text that is too long", function(bad)
		bad.DEFINITIONS.TapeRidgeRelay.text = string.rep("x", bad.MAX_TEXT_LENGTH + 1)
	end)
	refuses("empty text", function(bad)
		bad.DEFINITIONS.TapeRidgeRelay.text = ""
	end)
	refuses("text that is not a string", function(bad)
		bad.DEFINITIONS.TapeRidgeRelay.text = 12
	end)
	refuses("a missing site name", function(bad)
		bad.DEFINITIONS.TapeMassDriver.siteName = ""
	end)
	refuses("a reward of nothing", function(bad)
		bad.COIN_REWARD = 0
	end)
	refuses("a fractional reward", function(bad)
		bad.COIN_REWARD = 2.5
	end)
	refuses("an empty grant prefix", function(bad)
		bad.GRANT_ID_PREFIX = ""
	end)
	refuses("an id too long for the once-only grant", function(bad)
		local longId = string.rep("L", 60)
		bad.DEFINITIONS[longId] = bad.DEFINITIONS.TapeCargoLander
		bad.DEFINITIONS.TapeCargoLander = nil
		bad.ORDER[assert(table.find(bad.ORDER, "TapeCargoLander"))] = longId
	end)
	refuses("a site that is both excluded and has a tape", function(bad)
		table.insert(bad.EXCLUDED_SITE_TYPES, "CrashedCargoLander")
	end)
	refuses("an excluded site type that does not exist", function(bad)
		table.insert(bad.EXCLUDED_SITE_TYPES, "MoonBase")
	end)
	check(
		validate(function(bad)
			bad.DEFINITIONS.TapeDrillSite = nil
			table.remove(bad.ORDER, assert(table.find(bad.ORDER, "TapeDrillSite")))
			table.insert(bad.EXCLUDED_SITE_TYPES, "AbandonedDrillSite")
		end),
		"a site type can be left without a tape on purpose"
	)
	-- A further tape is a config-only change: the site's entry and its tape.
	local function addFutureTape(bad: any, badOrder: { string }, badSites: any, enabled: boolean)
		table.insert(badOrder, "FutureSite")
		badSites.FutureSite = { enabled = enabled, minimumRevealLevel = 3 }
		table.insert(bad.ORDER, "TapeFutureSite")
		bad.DEFINITIONS.TapeFutureSite = {
			siteType = "FutureSite",
			siteName = "the Future Site",
			title = "Next Log",
			text = "Log 9.",
		}
	end
	check(
		validate(function(bad, badOrder, badSites)
			addFutureTape(bad, badOrder, badSites, true)
		end),
		"a further tape needs only a config entry"
	)
	-- A switched-off site keeps no tape: the phase-2 tapes drop out with their flag (TapeCatalog).
	refuses("a tape at a switched-off site", function(bad, badOrder, badSites)
		addFutureTape(bad, badOrder, badSites, false)
	end)

	-- Once per run per site type; a new run starts empty.
	local runState = TapeRules.NewState()
	check(not TapeRules.Has(runState, "TapeCargoLander"), "a run starts with no tape found")
	check(TapeRules.Grant(runState, "MoonBase") == nil, "an unknown site grants nothing")
	check(
		TapeRules.Grant(runState, nil) == nil and TapeRules.Grant(runState, {}) == nil,
		"a hostile site grants nothing"
	)
	local first = TapeRules.Grant(runState, "CrashedCargoLander")
	check(first ~= nil and first.id == "TapeCargoLander", "the first lander cache grants the lander tape")
	check(TapeRules.Has(runState, "TapeCargoLander"), "the tape is marked found")
	check(TapeRules.Grant(runState, "CrashedCargoLander") == nil, "a second lander cache grants nothing more")
	check(TapeRules.Grant(runState, "CrashedCargoLander") == nil, "nor a third")
	local second = TapeRules.Grant(runState, "AbandonedDrillSite")
	check(second ~= nil and second.id == "TapeDrillSite", "another site type still grants its own tape")
	local otherRun = TapeRules.NewState()
	check(TapeRules.Grant(otherRun, "CrashedCargoLander") ~= nil, "another run has its own found set")
	TapeRules.Reset(runState)
	check(not TapeRules.Has(runState, "TapeCargoLander"), "a reset clears the found set")
	check(TapeRules.Grant(runState, "CrashedCargoLander") ~= nil, "the next run can find the tape again")

	-- Analytics fields: site type, day band, party size.
	local fields = TapeRules.GetAnalyticsFields(assert(TapeRules.Get("TapeCargoLander")), 7, 3)
	check(#fields == 3 and fields[1] == "CrashedCargoLander", "the first field is the site type")
	check(fields[2] == AnalyticsBuckets.DayBand(7) and fields[3] == AnalyticsBuckets.PartySize(3), "day band, party")
	check(AnalyticsConfig.EVENTS.TapeFound == "TapeFound", "the event name")
	check(AnalyticsConfig.ECONOMY.SKUS.Tape == "Tape", "the coin SKU")

	-- The Index: a fourth tab whose entries are the tapes, in story order.
	local tabs: { string } = IndexConfig.TABS
	check(#tabs == 4 and tabs[4] == "Tapes", "the Index has a Tapes tab after the others")
	local tapeEntries = IndexRules.GetTabEntries("Tapes")
	check(#tapeEntries == #EXPECTED, "one Index entry per tape")
	for index, expected in EXPECTED do
		local id = expected.id
		local tape = ordered[index]
		check(tapeEntries[index].id == id and tapeEntries[index].kind == "Tape", `{id} is an Index tape entry`)
		check(IndexRules.IsEntry(id) and IndexRules.GetKind(id) == "Tape", `{id} is known to the Index`)
		check(IndexRules.GetTab(id) == "Tapes", `{id} is on the Tapes tab`)
		check(IndexRules.IsValidStage(id, STAGES.Discovered), `{id} can be discovered`)
		check(not IndexRules.IsValidStage(id, STAGES.Defeated), `{id} has no second stage`)
		check(IndexRules.ResolveEntryId(id) == nil, `{id} cannot be discovered by handling an item`)
		check(IndexRules.GetNoticeName(id) == tape.title, `{id} card shows the title as written`)
		check(IndexRules.GetRangeLevel(id) == expected.level, `{id} range level`)
		local locked = IndexRules.Describe(id, 0)
		check(
			locked ~= nil
				and locked.name == IndexConfig.COPY.LOCKED_NAME
				and locked.bodyText == ""
				and locked.sourceText == "",
			`{id} shows nothing while locked`
		)
		local view = IndexRules.Describe(id, STAGES.Discovered)
		assert(view ~= nil, `{id} has a view`)
		check(view.kind == "Tape" and view.tab == "Tapes", `{id} view kind`)
		check(view.name == string.upper(tape.title), `{id} entry name`)
		check(view.typeText == IndexConfig.COPY.TYPE_TAPE, `{id} type line`)
		check(view.rangeText == string.format(IndexConfig.COPY.RANGE, expected.level), `{id} range line`)
		check(view.sourceText == string.format(IndexConfig.COPY.TAPE_SOURCE, tape.siteName), `{id} source line`)
		check(view.bodyText == tape.text, `{id} body is the story text`)
		check(view.counterText == "", `{id} has no counter tip`)
	end
	local notice = string.format(HUDConfig.NOTIFICATIONS.COPY.INDEX_ENTRY_TAPE, ordered[1].title, 10)
	check(
		notice
			== `Data Tape Found: {if GameConfig.CRASHED_PROBE.ENABLED then "Probe Report" else "First Signal"} (+10 Coins)`,
		"the in-run notice names the tape and its Coins"
	)

	-- Saved data: a profile saved before tapes existed loads unchanged, and a tape round-trips.
	local oldSave = {
		Revision = 6,
		Entries = {
			Coal = { Stage = 1, New = false, RunId = "run-old" },
			Pickaxe = { Stage = 1, New = true },
			SwordAlien = { Stage = 2, New = false, RunId = "run-old" },
			RemovedThing = { Stage = 2, New = true, RunId = "run-old" },
		},
	}
	local loaded = IndexRules.Normalize(copy(oldSave))
	check(same(loaded, oldSave), "an old save loads unchanged")
	check(IndexRules.GetStage(loaded, "TapeCargoLander") == 0, "an old save has no tapes")
	local found, total = IndexRules.GetProgress(loaded, "Tapes")
	check(found == 0 and total == #EXPECTED, "tape progress starts at none found")
	check(
		IndexRules.ApplyDiscovery(loaded, "TapeCargoLander", STAGES.Defeated, "run-new") == nil,
		"no stage 2 for a tape"
	)
	check(
		IndexRules.ApplyDiscovery(loaded, "TapeCargoLander", STAGES.Discovered, "run-new") == "New",
		"a tape is recorded"
	)
	check(IndexRules.ApplyDiscovery(loaded, "TapeCargoLander", STAGES.Discovered, "run-later") == nil, "and only once")
	local saved = copy(loaded)
	local reloaded = IndexRules.Normalize(copy(saved))
	check(same(reloaded, saved), "a save with a tape round-trips")
	local entry = reloaded.Entries.TapeCargoLander
	check(entry.Stage == 1 and entry.New == true and entry.RunId == "run-new", "the tape keeps its stage, tag and run")
	check(same(reloaded.Entries.Coal, oldSave.Entries.Coal), "the older entries are untouched")
	check(same(reloaded.Entries.SwordAlien, oldSave.Entries.SwordAlien), "the alien entry is untouched")
	check(same(reloaded.Entries.RemovedThing, oldSave.Entries.RemovedThing), "an unknown id is still kept")
	local hostile = IndexRules.Normalize({ Revision = 1, Entries = { TapeDrillSite = { Stage = 2, New = 1 } } })
	check(hostile.Entries.TapeDrillSite.Stage == 1 and hostile.Entries.TapeDrillSite.New == false, "a bad tape entry")
	-- The results recap counts a tape like any other new entry.
	check(IndexRules.CountForRun(reloaded, "run-new") == 1, "the run recap counts the tape")
	check(IndexRules.CountForRun(reloaded, "run-old") == 2, "other runs' counts are unchanged")
	check(IndexRules.CountNew(reloaded) == 2, "the NEW count includes the tape")
	found, total = IndexRules.GetProgress(reloaded, "Tapes")
	check(found == 1 and total == #EXPECTED, "tape progress counts the one tape")
	local snapshot = IndexRules.BuildSnapshot(reloaded)
	local last = snapshot[#snapshot]
	check(#snapshot == 4 and last.id == "TapeCargoLander" and last.stage == 1 and last.isNew, "the lobby snapshot")
	check(IndexRules.MarkSeen(reloaded, "TapeCargoLander"), "opening the entry clears its NEW tag")
	check(not reloaded.Entries.TapeCargoLander.New and IndexRules.CountNew(reloaded) == 1, "the tag is cleared")

	-- Coins: once per account for each tape, whatever the runs and their settlements do.
	local account: any = {
		Unlocks = {},
		Currencies = { StarDust = 5 },
		RecentSettledRunIds = {},
		RecentAcknowledgedRunRecapIds = {},
		Stats = { RunsPlayed = 0, Wins = 0, BestDay = 0, TotalAstronautsReturned = 0, TotalEnemyKills = 0 },
	}
	local landerGrant = assert(TapeRules.GetGrantId("TapeCargoLander"))
	local drillGrant = assert(TapeRules.GetGrantId("TapeDrillSite"))
	check(not ProfileMutationRules.HasGrant(account, landerGrant), "the tape is unpaid at first")
	check(ProfileMutationRules.GrantStarDustOnce(account, landerGrant, 10), "run A pays the lander tape")
	check(account.Currencies.StarDust == 15, "10 Coins are in the saved balance at once")
	-- Run B finds the same tape before run A has settled.
	check(not ProfileMutationRules.GrantStarDustOnce(account, landerGrant, 10), "run B does not pay it again")
	check(ProfileMutationRules.GrantStarDustOnce(account, drillGrant, 10), "a different tape pays on its own")
	check(account.Currencies.StarDust == 25, "one payment per tape")
	-- Both runs settle later (at run end, or from a waiting profile message), in either order.
	local function receipt(runId: string, starDust: number): any
		return {
			runId = runId,
			starDust = starDust,
			result = "Lost",
			dayReached = 4,
			astronautsRescued = 0,
			enemiesDefeated = 0,
		}
	end
	check(ProfileMutationRules.ApplySettlement(account, receipt("run-b", 30), 20), "run B settles")
	check(ProfileMutationRules.ApplySettlement(account, receipt("run-a", 15), 20), "run A settles")
	check(not ProfileMutationRules.ApplySettlement(account, receipt("run-a", 15), 20), "a repeated settlement")
	check(account.Currencies.StarDust == 25 + 30 + 15, "settlements add only the runs' own pending Coins")
	check(not ProfileMutationRules.GrantStarDustOnce(account, landerGrant, 10), "a later run still pays nothing")
	check(account.Currencies.StarDust == 70, "the balance holds")
	check(account.Unlocks[`Grant:{landerGrant}`] == true, "the ledger entry is saved with the profile")
	check(ProfileMutationRules.GrantStarDustOnce(account, "TutorialV1", 50), "other once-only grants are separate")

	-- The real TapeSystem, bound to fakes.
	local active = false
	local day = 7
	local partySize = 2
	local runId = "run-1"
	local connected: { Player } = {}
	local roster: { [Player]: boolean } = {}
	local profiles: { [Player]: FakeProfile } = {}
	local logs: { LogCall } = {}
	local discoverCalls = 0
	local coinTags = 0
	local openCache: ((Player, string?) -> ())? = nil
	local changeRunState: ((string) -> ())? = nil
	TapeSystem.Bind({
		onCacheOpened = function(callback)
			openCache = callback
		end,
		onRunStateChanged = function(callback)
			changeRunState = callback
		end,
		isRunActive = function(): boolean
			return active
		end,
		players = function(): { Player }
			return connected
		end,
		isParticipant = function(player: Player): boolean
			return roster[player] == true
		end,
		discover = function(player: Player, entryId: string): boolean
			discoverCalls += 1
			local profile = profiles[player]
			if profile == nil then
				return false
			end
			return IndexRules.ApplyDiscovery(profile.Index, entryId, STAGES.Discovered, runId) ~= nil
		end,
		grantCoinsOnce = function(player: Player, grantId: string, amount: number): boolean
			local profile = profiles[player]
			if profile == nil or ProfileMutationRules.HasGrant(profile, grantId) then
				return false
			end
			coinTags += 1
			return ProfileMutationRules.GrantStarDustOnce(profile, grantId, amount)
		end,
		currentDay = function(): number
			return day
		end,
		partySize = function(): number
			return partySize
		end,
		logCustom = function(player: Player, eventName: string, value: number, logFields: { string }?)
			table.insert(logs, { player = player, eventName = eventName, value = value, fields = logFields })
		end,
	})
	check(not pcall(TapeSystem.Bind, {} :: any), "the system binds once")
	local open = assert(openCache, "the system listens for opened caches")
	local setRunState = assert(changeRunState, "the system listens for the run state")
	local function join(userId: number, starDust: number?): Player
		local player = fakePlayer(userId)
		table.insert(connected, player)
		roster[player] = true
		if starDust ~= nil then
			profiles[player] = newProfile(starDust)
		end
		return player
	end
	local function hasTape(player: Player, tapeId: string): boolean
		return IndexRules.GetStage(profiles[player].Index, tapeId) == STAGES.Discovered
	end
	local function coins(player: Player): number
		return profiles[player].Currencies.StarDust
	end

	local ana = join(101, 0)
	local ben = join(102, 40)
	-- Connected, but not in the run's roster.
	local watcher = fakePlayer(103)
	table.insert(connected, watcher)
	profiles[watcher] = newProfile(0)

	open(ana, "CrashedCargoLander")
	check(#logs == 0 and discoverCalls == 0 and coins(ana) == 0, "nothing is granted before the run is active")
	check(not TapeSystem.HasTape("TapeCargoLander"), "and the tape stays unfound")

	active = true
	open(ana, "CrashedCargoLander")
	check(TapeSystem.HasTape("TapeCargoLander"), "the crew has the lander tape")
	check(hasTape(ana, "TapeCargoLander") and hasTape(ben, "TapeCargoLander"), "every crew member finds it")
	check(coins(ana) == 10 and coins(ben) == 50, "each is paid 10 Coins")
	check(coinTags == 2, "one coin tag per payment")
	check(not hasTape(watcher, "TapeCargoLander") and coins(watcher) == 0, "a non-participant gets nothing")
	check(profiles[ben].Index.Entries.TapeCargoLander.RunId == "run-1", "the entry carries the run for the recap")
	check(#logs == 1, "TapeFound is logged once")
	check(logs[1].player == ana and logs[1].eventName == AnalyticsConfig.EVENTS.TapeFound, "against the opener")
	check(logs[1].value == 7, "the value is the day")
	check(
		same(logs[1].fields, { "CrashedCargoLander", AnalyticsBuckets.DayBand(7), AnalyticsBuckets.PartySize(2) }),
		"the fields are the site type, day band and party size"
	)

	-- A second cache at the same site type, opened by the other player.
	local callsBefore = discoverCalls
	open(ben, "CrashedCargoLander")
	check(#logs == 1 and discoverCalls == callsBefore, "a second lander cache grants nothing more")
	check(coins(ana) == 10 and coins(ben) == 50 and coinTags == 2, "and pays nothing more")
	open(ben, nil)
	open(ben, "MoonBase")
	open(ben, (42 :: any) :: string)
	check(#logs == 1 and discoverCalls == callsBefore, "a cache away from a tape site grants nothing")

	-- A participant who joined the roster late gets the tapes found from then on.
	local cara = join(104, 3)
	day = 12
	open(ben, "AbandonedDrillSite")
	check(hasTape(cara, "TapeDrillSite") and coins(cara) == 13, "the late joiner finds the next tape")
	check(hasTape(ana, "TapeDrillSite") and hasTape(ben, "TapeDrillSite"), "with the rest of the crew")
	check(not hasTape(cara, "TapeCargoLander"), "but not a tape found before they joined")
	open(cara, "CrashedCargoLander")
	check(not hasTape(cara, "TapeCargoLander") and coins(cara) == 13, "nor from a second lander cache")
	check(#logs == 2 and logs[2].player == ben and logs[2].value == 12, "the drill tape is logged against its opener")
	check(logs[2].fields ~= nil and (logs[2].fields :: { string })[1] == "AbandonedDrillSite", "with its site type")

	-- An opener who is no longer in the crew, and a member whose profile has not loaded.
	local gone = fakePlayer(105)
	local noProfile = join(106)
	open(gone, "RoverConvoyWreck")
	check(hasTape(ana, "TapeRoverConvoy") and hasTape(cara, "TapeRoverConvoy"), "the crew still finds the tape")
	check(profiles[noProfile] == nil, "a member with no profile is skipped without an error")
	check(#logs == 3 and roster[logs[3].player] == true, "the event goes to a crew member")

	-- The next run: the found set resets; the account ledger and the Index do not.
	active = false
	setRunState("Lost")
	check(not TapeSystem.HasTape("TapeCargoLander"), "the run's found set is cleared")
	table.clear(connected)
	table.clear(roster)
	table.insert(connected, ana)
	roster[ana] = true
	local dev = join(107, 0)
	runId = "run-2"
	day = 3
	partySize = 2
	active = true
	setRunState("Active")
	local tagsBefore = coinTags
	open(dev, "CrashedCargoLander")
	check(TapeSystem.HasTape("TapeCargoLander"), "the new run can find the tape again")
	check(coins(ana) == 30, "a second find in another run pays nothing")
	check(profiles[ana].Index.Entries.TapeCargoLander.RunId == "run-1", "and leaves the first find's entry alone")
	check(hasTape(dev, "TapeCargoLander") and coins(dev) == 10, "a new account is paid its first time")
	check(coinTags == tagsBefore + 1, "only the new account's Coins are tagged")
	check(#logs == 4 and logs[4].player == dev and logs[4].value == 3, "TapeFound is logged once in the new run too")

	-- With nobody from the crew connected there is no one to log against.
	table.clear(roster)
	open(dev, "BrokenMassDriver")
	check(#logs == 4, "no event without a crew member")

	return { casesTested = cases }
end

return table.freeze(TapeRulesTests)
