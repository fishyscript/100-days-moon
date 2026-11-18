--!strict

-- Sends the lobby's analytics (docs/specs/analytics-funnel.md): the first three
-- onboarding steps, the Queue funnel, failed teleports, the Shop and ClassShop funnel
-- steps the server can see, and (through CoinFlowAnalytics) every change in Coins. It
-- only listens; it changes no lobby state.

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
	-- A purchase prompt closed: the player, a category and whether they bought.
	onPromptFinished: (callback: (Player, string, boolean) -> ()) -> (),
	onPurchaseGranted: (callback: (Player, string) -> ()) -> (),
	onClassBought: (callback: (Player, string) -> ()) -> (),
	onPlayerRemoving: (callback: (Player) -> ()) -> (),
	-- Runs finished so far; nil while the profile isn't loaded.
	runsPlayed: (Player) -> number?,
	newSessionId: () -> string,
	logOnboardingStep: (Player, Step, Fields?) -> (),
	logFunnelStep: (Player, string, string, Step, Fields?) -> (),
	logCustom: (Player, string, number, Fields?) -> (),
}

local LobbyAnalyticsSystem = {
	-- After the systems it listens to (PartyQueueSystem 10, ClassShopSystem 20, the shop).
	Priority = 96,
}

local ONBOARDING = AnalyticsConfig.ONBOARDING_STEPS
local QUEUE = AnalyticsConfig.FUNNELS.Queue
local SHOP = AnalyticsConfig.FUNNELS.Shop
local CLASS_SHOP = AnalyticsConfig.FUNNELS.ClassShop
local SURFACE_LOBBY = "Lobby"

local initialized = false

function LobbyAnalyticsSystem.Bind(sources: Sources)
	local lobbyLoadedLogged: { [Player]: boolean } = {}
	local queueSessions: { [Player]: string } = {}
	local shopSessions: { [Player]: string } = {}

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

	-- The shop opens on the client, so the server's funnel starts at the prompt.
	sources.onPromptFinished(function(player: Player, category: string, _purchased: boolean)
		local session = sources.newSessionId()
		shopSessions[player] = session
		sources.logFunnelStep(player, SHOP.name, session, SHOP.steps.PurchasePrompted, { SURFACE_LOBBY, category })
	end)

	sources.onPurchaseGranted(function(player: Player, _productKey: string)
		-- A receipt retried after a rejoin has no prompt in this session.
		local session = shopSessions[player] or sources.newSessionId()
		shopSessions[player] = nil
		sources.logFunnelStep(player, SHOP.name, session, SHOP.steps.PurchaseGranted, { SURFACE_LOBBY, "Product" })
	end)

	sources.onClassBought(function(player: Player, classId: string)
		sources.logFunnelStep(player, CLASS_SHOP.name, sources.newSessionId(), CLASS_SHOP.steps.Bought, { classId })
	end)

	sources.onPlayerRemoving(function(player: Player)
		lobbyLoadedLogged[player] = nil
		queueSessions[player] = nil
		shopSessions[player] = nil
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
	local ClassShopSystem = require(script.Parent.ClassShopSystem)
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
				function(userId: number, _productId: number, purchased: boolean)
					local player = Players:GetPlayerByUserId(userId)
					if player ~= nil then
						callback(player, "Product", purchased)
					end
				end
			)
			MarketplaceService.PromptGamePassPurchaseFinished:Connect(
				function(player: Player, _passId: number, purchased: boolean)
					callback(player, "Pass", purchased)
				end
			)
		end,
		onPurchaseGranted = function(callback)
			ShopSystem.OnPurchaseGranted(callback)
		end,
		onClassBought = function(callback)
			ClassShopSystem.OnClassBought(callback)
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
		logOnboardingStep = GameAnalytics.LogOnboardingStep,
		logFunnelStep = GameAnalytics.LogFunnelStep,
		logCustom = GameAnalytics.LogCustom,
	})
end

return LobbyAnalyticsSystem
