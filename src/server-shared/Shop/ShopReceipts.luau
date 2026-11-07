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

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)

export type Decision = "Granted" | "NotProcessedYet"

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
	now: () -> number,
	-- Shows the new balance; called after the grant is applied, before its save.
	publishProfile: (player: Player) -> (),
	-- Called once the grant's save is confirmed.
	onGrant: (player: Player, productKey: string, grant: ShopRules.Grant) -> (),
	report: (message: string) -> (),
}

local ShopReceipts = {}

local started = false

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
		return "Granted"
	end
	-- Applied earlier in this server but not saved yet: save it, never grant
	-- again. This comes before the product lookup, so a product removed from
	-- the config still gets its earlier grant saved.
	local function confirmEarlier(): Decision
		if not deps.saveAndConfirm(player, marker) then
			return "NotProcessedYet"
		end
		local earlierKey = deps.findProductKey(receipt.ProductId)
		local grant = if earlierKey then ShopRules.GetProductGrant(earlierKey, deps.isRestricted(player)) else nil
		if earlierKey and grant then
			deps.onGrant(player, earlierKey, grant)
		end
		return "Granted"
	end
	if ShopRules.HasReceipt(ShopRules.Normalize(data.Shop), purchaseId) then
		return confirmEarlier()
	end
	local key = deps.findProductKey(receipt.ProductId)
	if key == nil then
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
	local bought = ShopRules.GetProductGrant(productKey, restricted)
	if bought and (grant.coins < bought.coins or grant.lucky < bought.lucky) then
		deps.report(`[ShopReceipts] {productKey} for {receipt.PlayerId} was cut by a balance ceiling`)
	end
	deps.publishProfile(player)
	if not deps.saveAndConfirm(player, marker) then
		return "NotProcessedYet"
	end
	deps.onGrant(player, productKey, grant)
	return "Granted"
end

-- Sets ProcessReceipt for this place. `onGrant` is the place's own follow-up:
-- the lobby sends the shop snapshot and the grant notice; the game place has no
-- shop screen.
function ShopReceipts.Start(onGrant: (Player, string, ShopRules.Grant) -> ())
	if started then
		return
	end
	started = true
	local MarketplaceService = game:GetService("MarketplaceService")
	local ServerScriptService = game:GetService("ServerScriptService")
	local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
	local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
	local ShopPolicy = require(script.Parent.ShopPolicy)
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
		now = function(): number
			return os.time()
		end,
		publishProfile = PlayerDataService.PublishSnapshot,
		onGrant = onGrant,
		report = function(message: string)
			warn(message)
		end,
	}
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
