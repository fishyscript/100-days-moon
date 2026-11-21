--!strict

-- Sends the lobby's analytics (docs/specs/analytics-funnel.md): the first three
-- onboarding steps, the Queue funnel, failed teleports, the Shop funnel steps the server
-- can see, and (through CoinFlowAnalytics) every change in Coins. It only listens; it
-- changes no lobby state.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)

type Step = AnalyticsConfig.Step
type Fields = { string }

-- Where the events come from and go to. Init wires the real systems; tests pass their
-- own (AnalyticsFunnelTests).
export type Sources = {
	-- A profile snapshot was published: the player and whether their profile is loaded.
	onProfileChanged: (callback: (Player, boolean) -> ()) -> (),
	onQueueEvent: (callback: (string, Player, number) -> ()) -> (),
	-- A purchase prompt closed: the player, "Product" or "Pass", whether they tapped OK, and
	-- the developer product or pass id.
	onPromptFinished: (callback: (Player, string, boolean, number) -> ()) -> (),
	-- A connected player's product receipt was saved (a grant, or a gift sent or returned to
	-- the buyer): the developer product id.
	onPurchaseGranted: (callback: (Player, number) -> ()) -> (),
	onPlayerRemoving: (callback: (Player) -> ()) -> (),
	-- Runs finished so far; nil while the profile isn't loaded.
	runsPlayed: (Player) -> number?,
	newSessionId: () -> string,
	clock: () -> number,
	logOnboardingStep: (Player, Step, Fields?) -> (),
	logFunnelStep: (Player, string, string, Step, Fields?) -> (),
	logCustom: (Player, string, number, Fields?) -> (),
}

local LobbyAnalyticsSystem = {
	-- After the systems it listens to (PartyQueueSystem 10, the shop).
	Priority = 96,
}

local ONBOARDING = AnalyticsConfig.ONBOARDING_STEPS
local QUEUE = AnalyticsConfig.FUNNELS.Queue
local SHOP = AnalyticsConfig.FUNNELS.Shop
local SURFACE_LOBBY = "Lobby"
local CATEGORY_PRODUCT = "Product"
local CATEGORY_PASS = "Pass"

type OpenPrompt = { session: string, closedAt: number }

local initialized = false

function LobbyAnalyticsSystem.Bind(sources: Sources)
	local lobbyLoadedLogged: { [Player]: boolean } = {}
	local queueSessions: { [Player]: string } = {}
	-- Per player and product id, oldest first. A player can close one product's prompt with
	-- OK and open another while the first receipt is still saving, so matching is per product.
	-- Product prompts closed with OK whose receipts haven't arrived yet.
	local openPrompts: { [Player]: { [number]: { OpenPrompt } } } = {}
	-- When receipts arrived before their prompts closed; those closes are not new attempts.
	local grantsBeforeClose: { [Player]: { [number]: { number } } } = {}

	local function isNew(player: Player): boolean
		return sources.runsPlayed(player) == 0
	end

	sources.onProfileChanged(function(player: Player, ready: boolean)
		if not ready or lobbyLoadedLogged[player] then
			return
		end
		lobbyLoadedLogged[player] = true
		if isNew(player) then
			sources.logOnboardingStep(player, ONBOARDING.LobbyLoaded, nil)
		end
	end)

	sources.onQueueEvent(function(kind: string, player: Player, partySize: number)
		local party = AnalyticsBuckets.PartySize(partySize)
		if kind == "TeleportFailed" then
			sources.logCustom(player, AnalyticsConfig.EVENTS.TeleportFailed, 1, { "Failed", "ToRun" })
			return
		end
		if kind == "ZoneEntered" then
			-- Each time a player steps into a zone is one attempt.
			queueSessions[player] = sources.newSessionId()
		end
		local session = queueSessions[player]
		local definition = (QUEUE.steps :: { [string]: Step })[kind]
		if session == nil or definition == nil then
			return
		end
		sources.logFunnelStep(player, QUEUE.name, session, definition, { party })
		if not isNew(player) then
			return
		end
		if kind == "ZoneEntered" then
			sources.logOnboardingStep(player, ONBOARDING.EnteredLaunchZone, { party })
		elseif kind == "CountdownStarted" then
			sources.logOnboardingStep(player, ONBOARDING.QueueConfirmed, { party })
		end
	end)

	local function withinMatch(at: number): boolean
		return sources.clock() - at <= SHOP.MATCH_SECONDS
	end

	local function openList(player: Player, productId: number): { OpenPrompt }
		local byProduct = openPrompts[player]
		if byProduct == nil then
			byProduct = {}
			openPrompts[player] = byProduct
		end
		local list = byProduct[productId]
		if list == nil then
			list = {}
			byProduct[productId] = list
		end
		return list
	end

	local function grantList(player: Player, productId: number): { number }
		local byProduct = grantsBeforeClose[player]
		if byProduct == nil then
			byProduct = {}
			grantsBeforeClose[player] = byProduct
		end
		local list = byProduct[productId]
		if list == nil then
			list = {}
			byProduct[productId] = list
		end
		return list
	end

	-- The shop opens on the client, so the server's funnel starts at the prompt.
	sources.onPromptFinished(function(player: Player, category: string, purchased: boolean, id: number)
		if category == CATEGORY_PASS then
			-- A pass has no receipt: Roblox grants it when the player taps OK.
			local session = sources.newSessionId()
			local fields = { SURFACE_LOBBY, CATEGORY_PASS }
			sources.logFunnelStep(player, SHOP.name, session, SHOP.steps.PurchasePrompted, fields)
			if purchased then
				sources.logFunnelStep(player, SHOP.name, session, SHOP.steps.PurchaseGranted, fields)
			end
			return
		end
		local waiting = grantList(player, id)
		while waiting[1] ~= nil and not withinMatch(waiting[1]) do
			table.remove(waiting, 1)
		end
		if purchased and waiting[1] ~= nil then
			-- Its receipt already logged this purchase.
			table.remove(waiting, 1)
			return
		end
		-- A cancel leaves other waiting prompts alone; the match window expires them.
		local session = sources.newSessionId()
		sources.logFunnelStep(
			player,
			SHOP.name,
			session,
			SHOP.steps.PurchasePrompted,
			{ SURFACE_LOBBY, CATEGORY_PRODUCT }
		)
		if purchased then
			table.insert(openList(player, id), { session = session, closedAt = sources.clock() })
		end
	end)

	sources.onPurchaseGranted(function(player: Player, productId: number)
		local open = openList(player, productId)
		local promptExpired = false
		while open[1] ~= nil and not withinMatch(open[1].closedAt) do
			table.remove(open, 1)
			promptExpired = true
		end
		local fields = { SURFACE_LOBBY, CATEGORY_PRODUCT }
		local match = table.remove(open, 1)
		if match ~= nil then
			sources.logFunnelStep(player, SHOP.name, match.session, SHOP.steps.PurchaseGranted, fields)
			return
		end
		-- The receipt came first (or was retried after a rejoin). Roblox counts the skipped
		-- prompt step as done, so this session reads as one completed purchase.
		sources.logFunnelStep(player, SHOP.name, sources.newSessionId(), SHOP.steps.PurchaseGranted, fields)
		-- A prompt that closed too long ago was this receipt's; only a prompt never seen can
		-- still close after it.
		if not promptExpired then
			table.insert(grantList(player, productId), sources.clock())
		end
	end)

	sources.onPlayerRemoving(function(player: Player)
		lobbyLoadedLogged[player] = nil
		queueSessions[player] = nil
		openPrompts[player] = nil
		grantsBeforeClose[player] = nil
	end)
end

function LobbyAnalyticsSystem.Init()
	if initialized then
		return
	end
	initialized = true
	local HttpService = game:GetService("HttpService")
	local MarketplaceService = game:GetService("MarketplaceService")
	local CoinFlowAnalytics = require(ServerScriptService.ServerShared.Analytics.CoinFlowAnalytics)
	local GameAnalytics = require(ServerScriptService.ServerShared.Analytics.GameAnalytics)
	local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
	local PartyQueueSystem = require(script.Parent.PartyQueueSystem)
	local ShopSystem = require(script.Parent.ShopSystem)

	CoinFlowAnalytics.Start(PlayerDataService.OnSnapshotChanged)
	LobbyAnalyticsSystem.Bind({
		onProfileChanged = function(callback)
			PlayerDataService.OnSnapshotChanged(function(player: Player, snapshot)
				callback(player, snapshot.ready)
			end)
		end,
		onQueueEvent = function(callback)
			PartyQueueSystem.OnQueueEvent(callback)
		end,
		onPromptFinished = function(callback)
			MarketplaceService.PromptProductPurchaseFinished:Connect(
				function(userId: number, productId: number, purchased: boolean)
					local player = Players:GetPlayerByUserId(userId)
					if player ~= nil then
						callback(player, CATEGORY_PRODUCT, purchased, productId)
					end
				end
			)
			MarketplaceService.PromptGamePassPurchaseFinished:Connect(
				function(player: Player, passId: number, purchased: boolean)
					callback(player, CATEGORY_PASS, purchased, passId)
				end
			)
		end,
		onPurchaseGranted = function(callback)
			ShopSystem.OnPurchaseGranted(function(player: Player, productId: number)
				-- A save can confirm after the player left; keeping state for them would leak.
				if player.Parent == Players then
					callback(player, productId)
				end
			end)
		end,
		onPlayerRemoving = function(callback)
			Players.PlayerRemoving:Connect(callback)
		end,
		runsPlayed = function(player: Player): number?
			local snapshot = PlayerDataService.GetSnapshot(player)
			return if snapshot.ready then snapshot.runsPlayed else nil
		end,
		newSessionId = function(): string
			return HttpService:GenerateGUID(false)
		end,
		clock = os.clock,
		logOnboardingStep = GameAnalytics.LogOnboardingStep,
		logFunnelStep = GameAnalytics.LogFunnelStep,
		logCustom = GameAnalytics.LogCustom,
	})
end

return LobbyAnalyticsSystem
