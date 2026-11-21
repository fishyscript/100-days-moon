--!strict

-- Grants developer products bought in the lobby shop (docs/specs/lobby-shop.md
-- "Receipts"). Both places set MarketplaceService.ProcessReceipt to this
-- handler, so a purchase made just before queueing is still delivered in the
-- run server.
--
-- A receipt is reported granted only once a save containing its PurchaseId is
-- confirmed. Each grant has its own save marker, so a retry can tell "saved"
-- (granted), "applied here but not saved yet" (save again, never grant again)
-- and "not applied" apart.
--
-- The follow-up callbacks (the buyer's notice, the Shop funnel's step 2) fire
-- once per receipt, after a confirmed save, from what this server applied. The
-- saved receipt can't say whether a gift was sent or returned, so this server
-- keeps the result until it's announced, even when a confirm times out and
-- Roblox's retry is the call that finds the receipt saved.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local CoinFlowAnalytics = require(script.Parent.Parent.Analytics.CoinFlowAnalytics)

export type Decision = "Granted" | "NotProcessedYet"

-- A receipt this server applied whose callback hasn't fired yet.
export type Unannounced =
	{ kind: "Grant", userId: number, key: string, grant: ShopRules.Grant }
	| { kind: "GiftSent", userId: number, key: string, recipientUserId: number }
	| { kind: "GiftReturned", userId: number, key: string, outcome: ShopRules.GiftOutcome }

export type Deps = {
	getPlayer: (userId: number) -> Player?,
	-- Waits for the profile to load; false if it didn't in time.
	awaitReady: (player: Player) -> boolean,
	getData: (player: Player) -> any,
	isRestricted: (player: Player) -> boolean,
	hasSavedMarker: (player: Player, marker: string) -> boolean,
	saveAndConfirm: (player: Player, marker: string) -> boolean,
	getMarker: (purchaseId: string) -> string,
	-- The shop product key for a developer product id (ShopRules.FindProductKey).
	findProductKey: (productId: number) -> string?,
	-- The giftable item for a "Gift: <item>" product id (ShopRules.FindGiftKey).
	findGiftKey: (productId: number) -> string?,
	-- Sends a gift message to a profile; false if it wasn't taken.
	sendGift: (recipientUserId: number, message: ShopRules.GiftMessage) -> boolean,
	-- Applies the gift now when the recipient is in this server.
	deliverHere: (recipientUserId: number, message: ShopRules.GiftMessage) -> (),
	getName: (player: Player) -> string,
	ownedPasses: (player: Player) -> { [string]: boolean },
	-- Whether the player's pass check has finished (a pass they own becomes coins).
	passesChecked: (player: Player) -> boolean,
	-- The save marker for a gift receipt tied to its recipient.
	getBindMarker: (purchaseId: string) -> string,
	now: () -> number,
	-- Shows the new balance; called after the grant is applied, before its save.
	publishProfile: (player: Player) -> (),
	-- Called once the grant's save is confirmed.
	onGrant: (player: Player, productKey: string, grant: ShopRules.Grant) -> (),
	-- Called once a gift's send is saved, or once a gift with no saved
	-- recipient was given to the buyer instead.
	onGiftSent: (player: Player, key: string, recipientUserId: number) -> (),
	onGiftReturned: (player: Player, key: string, outcome: ShopRules.GiftOutcome) -> (),
	report: (message: string) -> (),
	-- This server's applied receipts whose callback hasn't fired, by PurchaseId.
	-- Only this server can announce them: a profile loaded elsewhere either has
	-- the receipt in its last save or applies (and announces) it again itself.
	unannounced: { [string]: Unannounced },
}

local ShopReceipts = {}

local started = false

-- Keeps a just-applied receipt's result for `announce`. Skipped when the buyer
-- left during an earlier yield: their leave cleanup has already run, so the
-- entry would never be cleared.
local function remember(player: Player, purchaseId: string, entry: Unannounced, deps: Deps)
	if deps.getPlayer(player.UserId) == player then
		deps.unannounced[purchaseId] = entry
	end
end

-- Fires the callback for a receipt this server applied, once its save is
-- confirmed. The entry is taken before the callback runs, so two calls for one
-- receipt can't both fire it.
local function announce(player: Player, purchaseId: string, deps: Deps)
	local entry = deps.unannounced[purchaseId]
	if entry == nil then
		return
	end
	deps.unannounced[purchaseId] = nil
	if entry.kind == "Grant" then
		deps.onGrant(player, entry.key, entry.grant)
	elseif entry.kind == "GiftSent" then
		deps.onGiftSent(player, entry.key, entry.recipientUserId)
	elseif entry.kind == "GiftReturned" then
		deps.onGiftReturned(player, entry.key, entry.outcome)
	end
end

-- Decides one receipt. Returns "Granted" only when the grant is in a confirmed save.
function ShopReceipts.Handle(receipt: any, deps: Deps): Decision
	if
		type(receipt) ~= "table"
		or type(receipt.PlayerId) ~= "number"
		or type(receipt.ProductId) ~= "number"
		or type(receipt.PurchaseId) ~= "string"
	then
		deps.report("[ShopReceipts] Malformed receipt")
		return "NotProcessedYet"
	end
	local player = deps.getPlayer(receipt.PlayerId)
	if player == nil or not deps.awaitReady(player) then
		return "NotProcessedYet"
	end
	local data = deps.getData(player)
	if data == nil then
		return "NotProcessedYet"
	end
	local purchaseId: string = receipt.PurchaseId
	local marker = deps.getMarker(purchaseId)
	if deps.hasSavedMarker(player, marker) then
		-- A save whose confirm timed out may have landed since.
		announce(player, purchaseId, deps)
		return "Granted"
	end
	-- Applied earlier in this server but not saved yet: save it, never grant
	-- again. This comes before the product lookup, so a product removed from
	-- the config still gets its earlier grant saved.
	local function confirmEarlier(): Decision
		if not deps.saveAndConfirm(player, marker) then
			return "NotProcessedYet"
		end
		announce(player, purchaseId, deps)
		return "Granted"
	end
	if ShopRules.HasReceipt(ShopRules.Normalize(data.Shop), purchaseId) then
		return confirmEarlier()
	end
	local key = deps.findProductKey(receipt.ProductId)
	if key == nil then
		local giftKey = deps.findGiftKey(receipt.ProductId)
		if giftKey ~= nil then
			return ShopReceipts.HandleGift(player, data, purchaseId, marker, giftKey, deps, confirmEarlier)
		end
		deps.report(`[ShopReceipts] No shop product for id {receipt.ProductId}`)
		return "NotProcessedYet"
	end
	local productKey: string = key
	local restricted = deps.isRestricted(player)
	-- isRestricted can yield; check again so two calls for one receipt can't both apply it.
	if ShopRules.HasReceipt(ShopRules.Normalize(data.Shop), purchaseId) then
		return confirmEarlier()
	end
	local ok, reason, grant = ShopRules.ApplyProduct(data, productKey, {
		day = ShopRules.GetDay(deps.now()),
		restricted = restricted,
		purchaseId = purchaseId,
	})
	if not ok or grant == nil then
		deps.report(`[ShopReceipts] {productKey} not applied: {reason}`)
		return "NotProcessedYet"
	end
	remember(player, purchaseId, { kind = "Grant", userId = player.UserId, key = productKey, grant = grant }, deps)
	local bought = ShopRules.GetProductGrant(productKey, restricted)
	if bought and (grant.coins < bought.coins or grant.lucky < bought.lucky) then
		deps.report(`[ShopReceipts] {productKey} for {receipt.PlayerId} was cut by a balance ceiling`)
	end
	if grant.coins > 0 then
		CoinFlowAnalytics.Tag(player, AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.IAP, productKey)
	end
	deps.publishProfile(player)
	if not deps.saveAndConfirm(player, marker) then
		return "NotProcessedYet"
	end
	announce(player, purchaseId, deps)
	return "Granted"
end

-- A "Gift: <item>" receipt (docs/specs/lobby-shop-gifting.md "The receipt").
-- The buyer's saved intent is first tied to this purchase and saved, so every
-- retry, however late, goes to the same recipient. Then the message is sent and
-- the receipt recorded: a retry may send it again, and the recipient applies one
-- copy. With no saved intent, the buyer paid, so the item is theirs.
function ShopReceipts.HandleGift(
	player: Player,
	data: any,
	purchaseId: string,
	marker: string,
	giftKey: string,
	deps: Deps,
	confirmEarlier: () -> Decision
): Decision
	local bindMarker = deps.getBindMarker(purchaseId)
	local shop = ShopRules.Normalize(data.Shop)
	local recipientUserId: number? = nil
	local sending = ShopRules.GetSendingGift(shop, purchaseId)
	if sending ~= nil and sending.key == giftKey then
		-- Bound earlier. Use it only once that binding is saved: another call for
		-- this receipt may still be saving it.
		if not deps.hasSavedMarker(player, bindMarker) and not deps.saveAndConfirm(player, bindMarker) then
			return "NotProcessedYet"
		end
		recipientUserId = sending.recipientUserId
	else
		local pending = ShopRules.GetPendingRecipient(shop, giftKey, deps.now())
		if pending ~= nil then
			if not ShopRules.BindGift(data, purchaseId, giftKey, pending) then
				deps.report(`[ShopReceipts] Gift {giftKey} couldn't be bound to {pending}`)
				return "NotProcessedYet"
			end
			if not deps.saveAndConfirm(player, bindMarker) then
				return "NotProcessedYet"
			end
			recipientUserId = pending
		end
	end
	-- Saving yields; another call for this receipt may have recorded it meanwhile.
	if ShopRules.HasReceipt(ShopRules.Normalize(data.Shop), purchaseId) then
		return confirmEarlier()
	end
	if recipientUserId ~= nil then
		local message = ShopRules.CreateGiftMessage(purchaseId, player.UserId, deps.getName(player), giftKey)
		if not deps.sendGift(recipientUserId, message) then
			deps.report(`[ShopReceipts] Gift {giftKey} to {recipientUserId} wasn't sent; Roblox will retry`)
			return "NotProcessedYet"
		end
		-- Sending yields; another call for this receipt may have recorded it meanwhile.
		if ShopRules.HasReceipt(ShopRules.Normalize(data.Shop), purchaseId) then
			return confirmEarlier()
		end
		if not ShopRules.RecordGiftSent(data, purchaseId, giftKey, recipientUserId) then
			return "NotProcessedYet"
		end
		remember(
			player,
			purchaseId,
			{ kind = "GiftSent", userId = player.UserId, key = giftKey, recipientUserId = recipientUserId },
			deps
		)
		deps.deliverHere(recipientUserId, message)
		deps.publishProfile(player)
		if not deps.saveAndConfirm(player, marker) then
			return "NotProcessedYet"
		end
		announce(player, purchaseId, deps)
		return "Granted"
	end
	-- A pass returned to a buyer who owns it becomes coins, so wait for the check.
	if ShopConfig.PASSES[giftKey] ~= nil and not deps.passesChecked(player) then
		return "NotProcessedYet"
	end
	local restricted = deps.isRestricted(player)
	local owned = deps.ownedPasses(player)
	-- isRestricted can yield; check again so two calls for one receipt can't both apply it.
	if ShopRules.HasReceipt(ShopRules.Normalize(data.Shop), purchaseId) then
		return confirmEarlier()
	end
	local ok, reason, outcome =
		ShopRules.ReturnGift(data, purchaseId, giftKey, { restricted = restricted, ownedPasses = owned })
	if not ok or outcome == nil then
		deps.report(`[ShopReceipts] Gift {giftKey} not returned: {reason}`)
		return "NotProcessedYet"
	end
	remember(
		player,
		purchaseId,
		{ kind = "GiftReturned", userId = player.UserId, key = giftKey, outcome = outcome },
		deps
	)
	deps.report(`[ShopReceipts] Gift {giftKey} from {player.UserId} had no saved recipient; given to the buyer`)
	if outcome.coins > 0 then
		CoinFlowAnalytics.Tag(player, AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Gift, AnalyticsConfig.ECONOMY.SKUS.Gift)
	end
	deps.publishProfile(player)
	if not deps.saveAndConfirm(player, marker) then
		return "NotProcessedYet"
	end
	announce(player, purchaseId, deps)
	return "Granted"
end

-- Drops a leaving player's unannounced receipts. A retry comes in their next
-- session, which finds the receipt saved (nothing to announce) or, if the save
-- was lost, applies and announces it again.
function ShopReceipts.ForgetPlayer(userId: number, deps: Deps)
	for purchaseId, entry in deps.unannounced do
		if entry.userId == userId then
			deps.unannounced[purchaseId] = nil
		end
	end
end

-- Sets ProcessReceipt for this place. `onGrant` is the place's own follow-up:
-- the lobby sends the shop snapshot and the grant notice; the game place has no
-- shop screen.
export type StartCallbacks = {
	onGrant: (Player, string, ShopRules.Grant) -> (),
	onGiftSent: (Player, string, number) -> (),
	onGiftReturned: (Player, string, ShopRules.GiftOutcome) -> (),
}

function ShopReceipts.Start(callbacks: StartCallbacks)
	if started then
		return
	end
	started = true
	local MarketplaceService = game:GetService("MarketplaceService")
	local ServerScriptService = game:GetService("ServerScriptService")
	local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
	local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
	local ShopPolicy = require(script.Parent.ShopPolicy)
	local PassOwnership = require(script.Parent.PassOwnership)
	local ShopGifts = require(script.Parent.ShopGifts)
	local loadTimeout = GameConfig.FOUNDATION.PROFILE.LOAD_TIMEOUT_SECONDS
	local deps: Deps = {
		getPlayer = function(userId: number): Player?
			return Players:GetPlayerByUserId(userId)
		end,
		awaitReady = function(player: Player): boolean
			return PlayerDataService.AwaitReady(player, loadTimeout)
		end,
		getData = function(player: Player): any
			return PlayerDataService.GetProfileData(player)
		end,
		isRestricted = function(player: Player): boolean
			return ShopPolicy.AwaitRestricted(player, loadTimeout)
		end,
		hasSavedMarker = PlayerDataService.HasSavedMarker,
		saveAndConfirm = function(player: Player, marker: string): boolean
			return PlayerDataService.SaveAndConfirm(player, marker)
		end,
		getMarker = PlayerDataService.GetShopReceiptMarker,
		findProductKey = function(productId: number): string?
			return ShopRules.FindProductKey(productId)
		end,
		findGiftKey = function(productId: number): string?
			return ShopRules.FindGiftKey(productId)
		end,
		sendGift = ShopGifts.SendAsync,
		deliverHere = ShopGifts.DeliverHere,
		getName = function(player: Player): string
			return player.DisplayName
		end,
		ownedPasses = function(player: Player): { [string]: boolean }
			return PassOwnership.Get(player.UserId)
		end,
		passesChecked = function(player: Player): boolean
			return PassOwnership.IsChecked(player.UserId)
		end,
		getBindMarker = PlayerDataService.GetShopGiftBindMarker,
		now = function(): number
			return os.time()
		end,
		publishProfile = PlayerDataService.PublishSnapshot,
		onGrant = callbacks.onGrant,
		onGiftSent = callbacks.onGiftSent,
		onGiftReturned = callbacks.onGiftReturned,
		report = function(message: string)
			warn(message)
		end,
		unannounced = {},
	}
	Players.PlayerRemoving:Connect(function(player: Player)
		ShopReceipts.ForgetPlayer(player.UserId, deps)
	end)
	MarketplaceService.ProcessReceipt = function(receipt: any): Enum.ProductPurchaseDecision
		local ok, decision = pcall(ShopReceipts.Handle, receipt, deps)
		if not ok then
			warn(`[ShopReceipts] Receipt failed: {decision}`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return if decision == "Granted"
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end
end

return ShopReceipts
