--!strict

-- Sends and applies lobby shop gifts (docs/specs/lobby-shop-gifting.md). A gift
-- travels as a ProfileStore message to the recipient's profile, so it lands
-- whether they're in this server, another one, or offline. A recipient in this
-- server also gets it at once, because a message only reaches an online profile
-- on its next save; the gift id keeps the two copies from both applying.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local CoinFlowAnalytics = require(script.Parent.Parent.Analytics.CoinFlowAnalytics)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local PassOwnership = require(script.Parent.PassOwnership)
local ShopPolicy = require(script.Parent.ShopPolicy)

export type Callbacks = {
	-- A gift was applied to a player in this server (the lobby shows the notice).
	onReceived: (Player, ShopRules.GiftMessage, ShopRules.GiftOutcome) -> (),
}

local ShopGifts = {}

local started = false
local callbacks: Callbacks? = nil

-- What a gift becomes depends on the recipient's region (Lucky Rerolls and the
-- Starter Pack) or their pass check (passes), so wait for the one it needs. A
-- message handler runs on its own thread; the pass check keeps retrying in the
-- background, so a pass gift waits for it while the player is here.
local function context(player: Player, key: string): ShopRules.GiftContext
	local product = ShopConfig.PRODUCTS[key]
	local restricted = false
	if product ~= nil and product.lucky > 0 then
		restricted = ShopPolicy.AwaitRestricted(player, GameConfig.FOUNDATION.PROFILE.LOAD_TIMEOUT_SECONDS)
	end
	if ShopConfig.PASSES[key] ~= nil then
		while not PassOwnership.IsChecked(player.UserId) and player.Parent == Players do
			task.wait(ShopConfig.GIFT.APPLY_POLL_SECONDS)
		end
	end
	return { restricted = restricted, ownedPasses = PassOwnership.Get(player.UserId) }
end

-- Applies a gift to a player in this server. `processed` marks the profile
-- message done; it's nil for the direct copy to a recipient in this server.
-- Returns whether this call applied it.
function ShopGifts.Apply(player: Player, message: any, processed: (() -> ())?): boolean
	if not ShopRules.IsGiftMessage(message) then
		return false
	end
	local giftContext = context(player, message.key)
	local applied, reason, outcome = false, "NoProfile", nil
	PlayerDataService.UpdateShop(player, function(data): boolean
		applied, reason, outcome = ShopRules.ApplyGift(data, message, giftContext)
		return applied
	end)
	if reason == "NoProfile" then
		-- The profile is gone; the message stays for the next session.
		return false
	end
	-- Applied now, or a copy applied earlier: either way this message is done.
	if processed then
		processed()
	end
	if applied and outcome ~= nil then
		if outcome.coins > 0 then
			CoinFlowAnalytics.Tag(
				player,
				AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gift,
				AnalyticsConfig.ECONOMY.SKUS.Gift
			)
		end
		PlayerDataService.PublishSnapshot(player)
		local current = callbacks
		if current then
			current.onReceived(player, message, outcome)
		end
		task.spawn(PlayerDataService.SaveAndConfirm, player, PlayerDataService.GetShopGiftMarker(message.giftId))
	end
	return applied
end

-- Sends a gift message; false if ProfileStore didn't take it.
function ShopGifts.SendAsync(recipientUserId: number, message: ShopRules.GiftMessage): boolean
	return PlayerDataService.MessageShopGiftAsync(recipientUserId, message)
end

-- A recipient in this server gets the gift now instead of at their next save.
function ShopGifts.DeliverHere(recipientUserId: number, message: ShopRules.GiftMessage)
	local recipient = Players:GetPlayerByUserId(recipientUserId)
	if recipient and PlayerDataService.IsReady(recipient) then
		task.spawn(ShopGifts.Apply, recipient, message, nil)
	end
end

-- Both places start this, so a gift also lands for a player who's in a run.
function ShopGifts.Start(options: Callbacks)
	callbacks = options
	if started then
		return
	end
	started = true
	PlayerDataService.OnProfileMessage(function(player: Player, message: any, processed: () -> ()): boolean
		if not ShopRules.IsGiftMessage(message) then
			return false
		end
		ShopGifts.Apply(player, message, processed)
		return true
	end)
end

return ShopGifts
