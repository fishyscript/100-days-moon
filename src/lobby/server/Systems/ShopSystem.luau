--!strict

-- Lobby side of the shop (docs/specs/lobby-shop.md "Lobby server"): sends each
-- player their shop snapshot, redeems promo codes, and starts the shared
-- receipt, policy and pass-ownership services. Purchases themselves are
-- granted only by ShopReceipts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local ShopNetwork = require(ReplicatedStorage.Shared.Modules.ShopNetwork)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local AnalyticsConfig = require(ReplicatedStorage.Shared.Config.AnalyticsConfig)
local CoinFlowAnalytics = require(ServerScriptService.ServerShared.Analytics.CoinFlowAnalytics)
local PassOwnership = require(ServerScriptService.ServerShared.Shop.PassOwnership)
local ShopCodes = require(ServerScriptService.ServerShared.Shop.ShopCodes)
local ShopGifts = require(ServerScriptService.ServerShared.Shop.ShopGifts)
local ShopPolicy = require(ServerScriptService.ServerShared.Shop.ShopPolicy)
local ShopReceipts = require(ServerScriptService.ServerShared.Shop.ShopReceipts)

type Limits = {
	lastSync: number,
	lastRedeem: number,
	windowStart: number,
	tries: number,
	redeeming: boolean,
	lastGift: number,
	gifting: boolean,
	-- The client has asked for its state, so it's listening for notices.
	synced: boolean,
	-- The gift prompt the client was cleared to open, and whether Roblox reported
	-- a purchase for it. A purchased gift's intent can't be replaced until its
	-- receipt uses it.
	giftPromptKey: string?,
	giftPurchased: boolean,
}

local ShopSystem = {
	Priority = 15,
}

local Packets = ShopNetwork.Packets
local Action = ShopNetwork.Action
local ResultCode = ShopNetwork.ResultCode
local GiftResultCode = ShopNetwork.GiftResultCode
-- ShopRules.CanReceiveGift reasons to the code the client shows.
local REFUSALS: { [string]: number } = {
	Owned = GiftResultCode.Owned,
	HasStarter = GiftResultCode.HasStarter,
	Restricted = GiftResultCode.Restricted,
}

local limitsByPlayer: { [Player]: Limits } = {}
local initialized = false

local purchaseGranted = Instance.new("BindableEvent")

local function limits(player: Player): Limits
	local current = limitsByPlayer[player]
	if current == nil then
		current = {
			lastSync = -math.huge,
			lastRedeem = -math.huge,
			windowStart = -math.huge,
			tries = 0,
			redeeming = false,
			lastGift = -math.huge,
			gifting = false,
			synced = false,
			giftPromptKey = nil,
			giftPurchased = false,
		}
		limitsByPlayer[player] = current
	end
	return current
end

local function buildSnapshot(player: Player): ShopNetwork.Snapshot?
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return nil
	end
	local shop = ShopRules.Normalize(data.Shop)
	local now = os.time()
	local day = ShopRules.GetDay(now)
	local owned: { string } = {}
	for _, key in ShopConfig.PASS_ORDER do
		if PassOwnership.Owns(player.UserId, key) then
			table.insert(owned, key)
		end
	end
	return {
		revision = shop.Revision,
		starDust = data.Currencies.StarDust,
		luckyRerolls = shop.LuckyRerolls,
		starterBought = shop.StarterPackBought,
		dealKey = ShopRules.GetDealKey(day),
		dealBought = ShopRules.IsDealBought(shop, day),
		nextResetAt = ShopRules.GetNextResetAt(now),
		randomRestricted = ShopPolicy.IsRestricted(player),
		ownedPasses = owned,
	}
end

-- Sends the owner their current shop state. Other lobby systems (the class
-- shop spending a Lucky Reroll) call this after they change the Shop table.
function ShopSystem.Publish(player: Player)
	if player.Parent ~= Players then
		return
	end
	local snapshot = buildSnapshot(player)
	if snapshot ~= nil then
		Packets.ShopSnapshot.sendTo(snapshot, player)
	end
end

function ShopSystem.IsRandomRestricted(player: Player): boolean
	return ShopPolicy.IsRestricted(player)
end

function ShopSystem.GetLuckyRerolls(player: Player): number
	local data = PlayerDataService.GetProfileData(player)
	return if data then ShopRules.Normalize(data.Shop).LuckyRerolls else 0
end

local function sendResult(
	player: Player,
	requestId: number,
	result: number,
	productKey: string?,
	grant: ShopRules.Grant?
)
	if player.Parent ~= Players then
		return
	end
	Packets.ShopResult.sendTo({
		requestId = requestId,
		result = result,
		productKey = productKey or "",
		coins = if grant then grant.coins else 0,
		lucky = if grant then grant.lucky else 0,
	}, player)
end

local function sendGiftResult(
	player: Player,
	requestId: number,
	result: number,
	key: string,
	otherName: string,
	coins: number?,
	lucky: number?
)
	if player.Parent ~= Players then
		return
	end
	Packets.GiftResult.sendTo({
		requestId = requestId,
		result = result,
		productKey = key,
		otherName = otherName,
		coins = coins or 0,
		lucky = lucky or 0,
	}, player)
end

-- Sends the "X gifted you" notices waiting in the player's save, once each.
local function sendGiftNotices(player: Player)
	local notices: { ShopRules.GiftNotice } = {}
	PlayerDataService.UpdateShop(player, function(data): boolean
		notices = ShopRules.TakeGiftNotices(data)
		return #notices > 0
	end)
	for _, notice in notices do
		sendGiftResult(player, 0, GiftResultCode.Received, notice.key, notice.fromName, notice.coins, notice.lucky)
	end
end

-- A gift intent (docs/specs/lobby-shop-gifting.md "Before the prompt"): checks
-- the recipient can take the item, then saves who it's for in the buyer's
-- profile before the client opens the gift product's prompt, because the
-- receipt can arrive in a later server.
local function giftIntent(player: Player, requestId: number, rawKey: any, rawRecipient: any)
	local state = limits(player)
	local now = os.clock()
	if state.gifting or now - state.lastGift < ShopConfig.GIFT.COOLDOWN_SECONDS then
		sendGiftResult(player, requestId, GiftResultCode.RateLimited, "", "")
		return
	end
	state.lastGift = now
	if
		type(rawKey) ~= "string"
		or not ShopRules.IsGiftable(rawKey)
		or (ShopConfig.GIFT_PRODUCTS[rawKey] or 0) == 0
		or type(rawRecipient) ~= "number"
		or rawRecipient ~= rawRecipient
		or rawRecipient < 1
		or rawRecipient % 1 ~= 0
		or rawRecipient == player.UserId
	then
		sendGiftResult(player, requestId, GiftResultCode.Refused, "", "")
		return
	end
	local key: string = rawKey
	-- One gift on its way at a time: replacing a saved intent whose receipt is
	-- still coming would send that receipt to the new recipient.
	local buyerData = PlayerDataService.GetProfileData(player)
	local pending = if buyerData then ShopRules.Normalize(buyerData.Shop).PendingGift else nil
	if pending ~= nil and ShopRules.GetPendingRecipient({ PendingGift = pending } :: any, pending.key, os.time()) then
		local samePrompt = pending.key == key and pending.recipientUserId == rawRecipient
		local purchased = state.giftPromptKey == pending.key and state.giftPurchased
		local unseen = os.time() - pending.createdAt > ShopConfig.GIFT.PROMPT_GRACE_SECONDS
		if purchased or not (samePrompt or unseen) then
			sendGiftResult(player, requestId, GiftResultCode.Busy, key, "")
			return
		end
	end
	local definition = ShopConfig.PRODUCTS[key]
	-- Lucky Rerolls are hidden from a buyer in a restricted region; refuse them too.
	if definition ~= nil and definition.kind == "Lucky" and ShopPolicy.IsRestricted(player) then
		sendGiftResult(player, requestId, GiftResultCode.Refused, key, "")
		return
	end
	local recipient = Players:GetPlayerByUserId(rawRecipient)
	if recipient == nil then
		sendGiftResult(player, requestId, GiftResultCode.RecipientLeft, key, "")
		return
	end
	local recipientData = PlayerDataService.GetProfileData(recipient)
	if
		recipientData == nil
		or not PlayerDataService.IsReady(recipient)
		or not ShopPolicy.IsKnown(recipient)
		or not PassOwnership.IsChecked(recipient.UserId)
	then
		sendGiftResult(player, requestId, GiftResultCode.NotReady, key, recipient.DisplayName)
		return
	end
	local canReceive, reason = ShopRules.CanReceiveGift(ShopRules.Normalize(recipientData.Shop), key, {
		restricted = ShopPolicy.IsRestricted(recipient),
		ownedPasses = PassOwnership.Get(recipient.UserId),
	})
	if not canReceive then
		sendGiftResult(player, requestId, REFUSALS[reason] or GiftResultCode.Refused, key, recipient.DisplayName)
		return
	end
	local intentId: string? = nil
	PlayerDataService.UpdateShop(player, function(data): boolean
		if not ShopRules.SetPendingGift(data, key, recipient.UserId, os.time()) then
			return false
		end
		local pending = ShopRules.Normalize(data.Shop).PendingGift
		intentId = if pending then ShopRules.GetGiftIntentId(pending) else nil
		return true
	end)
	if intentId == nil then
		sendGiftResult(player, requestId, GiftResultCode.NotReady, key, recipient.DisplayName)
		return
	end
	state.gifting = true
	local saved =
		PlayerDataService.SaveAndConfirm(player, PlayerDataService.GetShopGiftIntentMarker(intentId :: string))
	state.gifting = false
	if saved then
		state.giftPromptKey = key
		state.giftPurchased = false
	end
	sendGiftResult(
		player,
		requestId,
		if saved then GiftResultCode.Ready else GiftResultCode.SaveFailed,
		key,
		recipient.DisplayName
	)
end

local function redeem(player: Player, requestId: number, rawCode: any)
	local state = limits(player)
	local now = os.clock()
	if state.redeeming or now - state.lastRedeem < ShopConfig.CODE.COOLDOWN_SECONDS then
		sendResult(player, requestId, ResultCode.RateLimited)
		return
	end
	if now - state.windowStart >= ShopConfig.CODE.WINDOW_SECONDS then
		state.windowStart = now
		state.tries = 0
	end
	if state.tries >= ShopConfig.CODE.TRIES then
		sendResult(player, requestId, ResultCode.RateLimited)
		return
	end
	-- Until the region check answers, a Lucky reward would wrongly turn into
	-- coins and use the code up, so ask the player to try again.
	if not ShopPolicy.IsKnown(player) then
		sendResult(player, requestId, ResultCode.NotReady)
		return
	end
	state.tries += 1
	state.lastRedeem = now
	local code = ShopRules.NormalizeCode(rawCode)
	if code == nil then
		sendResult(player, requestId, ResultCode.Invalid)
		return
	end
	local marker = PlayerDataService.GetShopCodeMarker(code)
	local outcome: ShopRules.CodeResult = "Invalid"
	local grant: ShopRules.Grant? = nil
	local restricted = ShopPolicy.IsRestricted(player)
	PlayerDataService.UpdateShop(player, function(data): boolean
		outcome, grant = ShopRules.RedeemCode(data, code :: string, ShopCodes[code :: string], {
			now = os.time(),
			restricted = restricted,
		})
		return outcome == "Granted"
	end)
	if outcome == "AlreadyUsed" then
		if PlayerDataService.HasSavedMarker(player, marker) then
			sendResult(player, requestId, ResultCode.AlreadyUsed)
			return
		end
		-- An earlier redeem was applied but its save failed: save it now, and
		-- answer as that redeem would have.
		state.redeeming = true
		local savedNow = PlayerDataService.SaveAndConfirm(player, marker)
		state.redeeming = false
		local definition = ShopCodes[code :: string]
		local earlier = if definition
			then ShopRules.ConvertGrant(definition.coins or 0, definition.lucky or 0, restricted)
			else nil
		sendResult(player, requestId, if savedNow then ResultCode.Granted else ResultCode.SaveFailed, code, earlier)
		return
	elseif outcome ~= "Granted" then
		sendResult(player, requestId, if outcome == "Expired" then ResultCode.Expired else ResultCode.Invalid)
		return
	end
	if grant ~= nil and grant.coins > 0 then
		CoinFlowAnalytics.Tag(player, AnalyticsConfig.ECONOMY.TRANSACTION_TYPES.Code, AnalyticsConfig.ECONOMY.SKUS.Code)
	end
	PlayerDataService.PublishSnapshot(player)
	state.redeeming = true
	local saved = PlayerDataService.SaveAndConfirm(player, marker)
	state.redeeming = false
	-- On a failed save the code stays marked in memory, so it can't grant twice;
	-- the autosave or the next redeem attempt saves it.
	sendResult(player, requestId, if saved then ResultCode.Granted else ResultCode.SaveFailed, code, grant)
	ShopSystem.Publish(player)
end

-- For analytics only (LobbyAnalyticsSystem): a product's receipt was saved, as a grant
-- or as a gift sent or returned to the buyer. Passes the developer product id, the same id
-- PromptProductPurchaseFinished reports.
function ShopSystem.OnPurchaseGranted(callback: (Player, number) -> ()): RBXScriptConnection
	return purchaseGranted.Event:Connect(callback)
end

function ShopSystem.Init()
	if initialized then
		return
	end
	initialized = true

	-- Receipts always run, even with the shop switched off: a paid purchase must
	-- still be delivered.
	ShopPolicy.Start()
	PassOwnership.Start({ keepAfterLeave = false })
	ShopReceipts.Start({
		onGrant = function(player: Player, productKey: string, grant: ShopRules.Grant)
			local definition = ShopConfig.PRODUCTS[productKey]
			purchaseGranted:Fire(player, if definition then definition.productId else 0)
			sendResult(player, 0, ResultCode.Granted, productKey, grant)
			ShopSystem.Publish(player)
		end,
		onGiftSent = function(player: Player, key: string, recipientUserId: number)
			purchaseGranted:Fire(player, ShopConfig.GIFT_PRODUCTS[key] or 0)
			local recipient = Players:GetPlayerByUserId(recipientUserId)
			sendGiftResult(player, 0, GiftResultCode.Sent, key, if recipient then recipient.DisplayName else "")
			ShopSystem.Publish(player)
		end,
		onGiftReturned = function(player: Player, key: string, outcome: ShopRules.GiftOutcome)
			purchaseGranted:Fire(player, ShopConfig.GIFT_PRODUCTS[key] or 0)
			sendGiftResult(player, 0, GiftResultCode.ReturnedToBuyer, key, "", outcome.coins, outcome.lucky)
			ShopSystem.Publish(player)
		end,
	})
	-- Gifts land in both places; here the recipient also gets the notice now,
	-- once their client is listening (otherwise it waits for their first Sync).
	ShopGifts.Start({
		onReceived = function(player: Player)
			if limits(player).synced then
				sendGiftNotices(player)
			end
		end,
	})
	-- The server's view of a gift prompt closing. A cancelled one frees the
	-- buyer's intent; a purchased one holds it until the receipt uses it.
	game:GetService("MarketplaceService").PromptProductPurchaseFinished
		:Connect(function(userId: number, productId: number, isPurchased: boolean)
			local key = ShopRules.FindGiftKey(productId)
			local player = Players:GetPlayerByUserId(userId)
			if key == nil or player == nil then
				return
			end
			local state = limits(player)
			if state.giftPromptKey ~= key then
				return
			end
			if isPurchased then
				state.giftPurchased = true
				return
			end
			state.giftPromptKey = nil
			PlayerDataService.UpdateShop(player, function(data): boolean
				return ShopRules.ClearPendingGift(data, key)
			end)
		end)
	if not ShopConfig.ENABLED then
		return
	end

	Packets.ShopRequest.listen(function(request: any, player: Player?)
		if player == nil or player.Parent ~= Players or type(request) ~= "table" then
			return
		end
		local requestId = request.requestId
		if type(requestId) ~= "number" or requestId < 1 or requestId % 1 ~= 0 then
			return
		end
		if not PlayerDataService.IsReady(player) then
			sendResult(player, requestId, ResultCode.NotReady)
			return
		end
		if request.action == Action.Sync then
			local state = limits(player)
			local now = os.clock()
			if now - state.lastSync < ShopConfig.SYNC_COOLDOWN_SECONDS then
				return
			end
			state.lastSync = now
			state.synced = true
			ShopSystem.Publish(player)
			-- Gifts that landed while the player was away or in a run.
			sendGiftNotices(player)
		elseif request.action == Action.Redeem then
			redeem(player, requestId, request.code)
		elseif request.action == Action.Intent then
			giftIntent(player, requestId, request.code, request.recipientUserId)
		end
	end)

	-- Every profile publish (coins spent in the class shop, a settlement, the
	-- first load) refreshes the shop's balance too.
	PlayerDataService.OnSnapshotChanged(function(player: Player)
		if PlayerDataService.IsReady(player) then
			ShopSystem.Publish(player)
		end
	end)
	ShopPolicy.OnChanged(ShopSystem.Publish)
	PassOwnership.OnChanged(function(userId: number)
		local player = Players:GetPlayerByUserId(userId)
		if player then
			ShopSystem.Publish(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		limitsByPlayer[player] = nil
	end)
end

return ShopSystem
