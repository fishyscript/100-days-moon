--!strict

-- Data Tapes (docs/specs/exploration-content.md, phase 1). The first supply cache a crew opens
-- at a site type in a run gives that site's tape to every connected crew member: an Index entry
-- (saved through IndexSystem) and, the first time the account ever finds it, Coins.
--
-- It is an instant grant, like a blueprint, not a pickup. The player's notice is the Index's
-- own "found" notice, sent by IndexSystem to each member whose Index gained the entry. It is
-- not a FieldNotice: that path holds one message, and three site types also grant a blueprint
-- from the same cache, so one of the two would be lost.
--
-- The Coins go straight to the saved balance through the profile's once-only grant ledger, not
-- through the run's pending Coins: a pending amount is added blindly at settlement, so two
-- unsettled runs could each pay for the same tape. Rules: Shared.Modules.TapeRules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local TapeRules = require(ReplicatedStorage.Shared.Modules.TapeRules)

-- Every event source and query is a function, so the offline tests drive the system with
-- fakes (TapeRulesTests), like RunAnalyticsSystem.
export type Sources = {
	onCacheOpened: (callback: (opener: Player, siteType: string?) -> ()) -> (),
	onRunStateChanged: (callback: (state: string) -> ()) -> (),
	isRunActive: () -> boolean,
	players: () -> { Player },
	-- True for a connected run participant.
	isParticipant: (player: Player) -> boolean,
	-- Adds the Index entry; false when the player already has it or has no loaded profile.
	discover: (player: Player, entryId: string) -> boolean,
	-- Pays the once-per-account Coins; false when the account was already paid for this id.
	grantCoinsOnce: (player: Player, grantId: string, amount: number) -> boolean,
	currentDay: () -> number,
	partySize: () -> number,
	logCustom: (player: Player, eventName: string, value: number, fields: { string }?) -> (),
}

-- The largest day an event value reports.
local MAX_DAY = 1_000_000

local TapeSystem = {
	-- After LootCacheSystem (90), whose hook it registers with.
	Priority = 93,
}

local state = TapeRules.NewState()
local initialized = false
local bound = false

function TapeSystem.HasTape(tapeId: string): boolean
	return TapeRules.Has(state, tapeId)
end

function TapeSystem.Bind(sources: Sources): ()
	if bound then
		error("[TapeSystem] Already bound", 2)
	end
	bound = true

	local function onCacheOpened(opener: Player, siteType: string?): ()
		if not sources.isRunActive() then
			return
		end
		-- Nil unless this cache's site type has a tape the crew hasn't found this run.
		local tape = TapeRules.Grant(state, siteType)
		if tape == nil then
			return
		end
		local grantId = TapeRules.GetGrantId(tape.id)
		local reward = TapeRules.GetCoinReward()
		local logAgainst: Player? = nil
		-- No yield from here to the end, so the crew is the crew at the moment of opening.
		for _, member in sources.players() do
			if not sources.isParticipant(member) then
				continue
			end
			if logAgainst == nil or member == opener then
				logAgainst = member
			end
			-- The Coins have their own ledger, so they don't depend on the Index entry.
			if grantId ~= nil then
				sources.grantCoinsOnce(member, grantId, reward)
			end
			sources.discover(member, tape.id)
		end
		-- Once per tape per run (Grant returns it only once), against the opener when they are
		-- still in the crew, or else one crew member.
		if logAgainst ~= nil then
			local day = sources.currentDay()
			sources.logCustom(
				logAgainst,
				AnalyticsConfig.EVENTS.TapeFound,
				AnalyticsBuckets.Count(day, 1, MAX_DAY),
				TapeRules.GetAnalyticsFields(tape, day, sources.partySize())
			)
		end
	end

	sources.onCacheOpened(onCacheOpened)
	-- The found set is per run: leaving Active clears it, as it clears the caches. What a player
	-- keeps (the Index entry and the paid grant) lives in their profile.
	sources.onRunStateChanged(function(nextState: string): ()
		if nextState ~= "Active" then
			TapeRules.Reset(state)
		end
	end)
end

function TapeSystem.Init(): ()
	if initialized then
		return
	end
	initialized = true
	local CoinFlowAnalytics = require(ServerScriptService.ServerShared.Analytics.CoinFlowAnalytics)
	local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
	local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
	local DevRun = require(ServerScriptService.ServerShared.DevPanel.DevRun)
	local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
	local DayCycle = require(script.Parent.DayCycle)
	local IndexSystem = require(script.Parent.IndexSystem)
	local LootCacheSystem = require(script.Parent.LootCacheSystem)
	local RunState = require(script.Parent.RunState)

	TapeSystem.Bind({
		onCacheOpened = function(callback)
			LootCacheSystem.OnOpened(callback)
		end,
		onRunStateChanged = function(callback)
			RunState.OnStateChanged(function(nextState)
				callback(nextState)
			end)
		end,
		isRunActive = RunState.IsActive,
		players = function(): { Player }
			return Players:GetPlayers()
		end,
		isParticipant = function(player: Player): boolean
			return player.Parent == Players and RunState.IsParticipant(player)
		end,
		discover = function(player: Player, entryId: string): boolean
			return IndexSystem.Discover(player, entryId, IndexConfig.STAGES.Discovered)
		end,
		grantCoinsOnce = function(player: Player, grantId: string, amount: number): boolean
			-- Checked first so the coin tracker is given a reason only when Coins will move.
			-- Nothing yields between the check, the tag and the grant. A dev run pays nothing
			-- (docs/specs/dev-panel.md).
			if DevRun.IsActive() or PlayerDataService.HasStarDustGrant(player, grantId) ~= false then
				return false
			end
			CoinFlowAnalytics.Tag(
				player,
				AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gameplay,
				AnalyticsConfig.ECONOMY.SKUS.Tape
			)
			return PlayerDataService.GrantStarDustOnce(player, grantId, amount)
		end,
		currentDay = DayCycle.GetCurrentDay,
		partySize = function(): number
			return RunState.GetOriginalCrewSize() or 1
		end,
		logCustom = GameAnalytics.LogCustom,
	})
end

return TapeSystem
