--!strict

-- Offline tests for the shop's receipt handler (docs/specs/lobby-shop.md
-- "Tests"), with a fake profile store in place of PlayerDataService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)
local ShopReceipts = require(ServerScriptService.ServerShared.Shop.ShopReceipts)

export type TestReport = {
	casesTested: number,
}

type World = {
	player: any,
	data: any,
	saved: any,
	ready: boolean,
	present: boolean,
	restricted: boolean,
	saveWorks: boolean,
	saves: number,
	grants: { { key: string, coins: number, lucky: number } },
	publishes: number,
	reports: { string },
	duringSave: (() -> ())?,
	duringPolicy: (() -> ())?,
	-- The save reaches the store, but the confirmation times out.
	saveLandsLate: boolean,
	publishThrows: boolean,
	productIds: { [number]: string },
	giftIds: { [number]: string },
	-- Gift messages sent, and whether ProfileStore takes the next one.
	sentGifts: { { recipient: number, message: ShopRules.GiftMessage } },
	sendWorks: boolean,
	deliveredHere: number,
	giftsSent: { { key: string, recipient: number } },
	giftsReturned: { { key: string, coins: number, passKey: string? } },
	owned: { [string]: boolean },
	passesChecked: boolean,
	clock: number,
}

local ShopReceiptsTests = {}

local casesTested = 0

local function expect(condition: boolean, label: string)
	casesTested += 1
	if not condition then
		error(`[ShopReceiptsTests] {label}`, 2)
	end
end

local PRODUCT_IDS: { [number]: string } = { [1001] = "CoinsPouch", [1002] = "StarterPack" }
local GIFT_IDS: { [number]: string } = { [2001] = "CoinsPod", [2002] = "VIP" }
local NOW = 86_400 * 30 + 5

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

local function newWorld(): World
	local data = { Currencies = { StarDust = 0 }, Shop = ShopRules.CreateDefault() }
	return {
		player = { UserId = 7, Name = "Tester" },
		data = data,
		saved = deepCopy(data),
		ready = true,
		present = true,
		restricted = false,
		saveWorks = true,
		saves = 0,
		grants = {},
		publishes = 0,
		reports = {},
		duringSave = nil,
		duringPolicy = nil,
		saveLandsLate = false,
		publishThrows = false,
		productIds = table.clone(PRODUCT_IDS),
		giftIds = table.clone(GIFT_IDS),
		sentGifts = {},
		sendWorks = true,
		deliveredHere = 0,
		giftsSent = {},
		giftsReturned = {},
		owned = {},
		passesChecked = true,
		clock = NOW,
	}
end

local function deps(world: World): ShopReceipts.Deps
	return {
		getPlayer = function(userId: number): any
			return if world.present and userId == world.player.UserId then world.player else nil
		end,
		awaitReady = function(): boolean
			return world.ready
		end,
		getData = function(): any
			return if world.ready then world.data else nil
		end,
		isRestricted = function(): boolean
			local hook = world.duringPolicy
			if hook then
				world.duringPolicy = nil
				hook()
			end
			return world.restricted
		end,
		hasSavedMarker = function(_, marker: string): boolean
			if string.sub(marker, 1, #"ShopGiftBind:") == "ShopGiftBind:" then
				return ShopRules.SavedHasGiftBinding(world.saved.Shop, string.sub(marker, #"ShopGiftBind:" + 1))
			end
			local id = string.sub(marker, #"ShopReceipt:" + 1)
			return table.find(world.saved.Shop.ReceiptIds, id) ~= nil
		end,
		saveAndConfirm = function(_, marker: string): boolean
			world.saves += 1
			local hook = world.duringSave
			if hook then
				world.duringSave = nil
				hook()
			end
			if world.saveLandsLate then
				world.saved = deepCopy(world.data)
				return false
			end
			if not world.saveWorks then
				return false
			end
			world.saved = deepCopy(world.data)
			if string.sub(marker, 1, #"ShopGiftBind:") == "ShopGiftBind:" then
				return ShopRules.SavedHasGiftBinding(world.saved.Shop, string.sub(marker, #"ShopGiftBind:" + 1))
			end
			local id = string.sub(marker, #"ShopReceipt:" + 1)
			return table.find(world.saved.Shop.ReceiptIds, id) ~= nil
		end,
		getMarker = function(purchaseId: string): string
			return "ShopReceipt:" .. purchaseId
		end,
		findProductKey = function(productId: number): string?
			return world.productIds[productId]
		end,
		now = function(): number
			return world.clock
		end,
		findGiftKey = function(productId: number): string?
			return world.giftIds[productId]
		end,
		sendGift = function(recipient: number, message: ShopRules.GiftMessage): boolean
			if not world.sendWorks then
				return false
			end
			table.insert(world.sentGifts, { recipient = recipient, message = message })
			return true
		end,
		deliverHere = function()
			world.deliveredHere += 1
		end,
		getName = function(): string
			return "Tester"
		end,
		ownedPasses = function(): { [string]: boolean }
			return world.owned
		end,
		passesChecked = function(): boolean
			return world.passesChecked
		end,
		getBindMarker = function(purchaseId: string): string
			return "ShopGiftBind:" .. purchaseId
		end,
		onGiftSent = function(_, key: string, recipient: number)
			table.insert(world.giftsSent, { key = key, recipient = recipient })
		end,
		onGiftReturned = function(_, key: string, outcome: ShopRules.GiftOutcome)
			table.insert(world.giftsReturned, { key = key, coins = outcome.coins, passKey = outcome.passKey })
		end,
		publishProfile = function()
			world.publishes += 1
			if world.publishThrows then
				error("publish failed")
			end
		end,
		onGrant = function(_, key: string, grant: ShopRules.Grant)
			table.insert(world.grants, { key = key, coins = grant.coins, lucky = grant.lucky })
		end,
		report = function(message: string)
			table.insert(world.reports, message)
		end,
	}
end

local function receipt(productId: number, purchaseId: string): any
	return { PlayerId = 7, ProductId = productId, PurchaseId = purchaseId, CurrencySpent = 49 }
end

local function testRejections()
	local world = newWorld()
	expect(ShopReceipts.Handle(nil, deps(world)) == "NotProcessedYet", "nil receipt")
	expect(ShopReceipts.Handle({ PlayerId = "7" }, deps(world)) == "NotProcessedYet", "malformed receipt")
	world.present = false
	expect(ShopReceipts.Handle(receipt(1001, "a"), deps(world)) == "NotProcessedYet", "player not in this server")
	world.present = true
	world.ready = false
	expect(ShopReceipts.Handle(receipt(1001, "a"), deps(world)) == "NotProcessedYet", "profile not loaded")
	world.ready = true
	expect(ShopReceipts.Handle(receipt(9999, "a"), deps(world)) == "NotProcessedYet", "unknown product")
	expect(world.data.Currencies.StarDust == 0 and #world.data.Shop.ReceiptIds == 0, "rejections grant nothing")
	expect(#world.grants == 0 and world.saves == 0, "rejections neither save nor notify")
	expect(#world.reports >= 2, "malformed and unknown receipts are reported")
end

local function testGrant()
	local world = newWorld()
	expect(ShopReceipts.Handle(receipt(1001, "p1"), deps(world)) == "Granted", "a pouch is granted")
	expect(world.data.Currencies.StarDust == 125 and world.saved.Currencies.StarDust == 125, "coins land and save")
	expect(#world.grants == 1 and world.grants[1].key == "CoinsPouch", "one grant notice")
	expect(world.publishes == 1, "the balance is shown")
	expect(ShopReceipts.Handle(receipt(1001, "p1"), deps(world)) == "Granted", "a saved receipt reports granted")
	expect(world.data.Currencies.StarDust == 125 and #world.grants == 1, "a saved receipt grants nothing more")
	expect(ShopReceipts.Handle(receipt(1001, "p2"), deps(world)) == "Granted", "a second purchase")
	expect(world.data.Currencies.StarDust == 250, "a second purchase grants again")
end

local function testSaveFailure()
	local world = newWorld()
	world.saveWorks = false
	expect(
		ShopReceipts.Handle(receipt(1002, "s1"), deps(world)) == "NotProcessedYet",
		"an unsaved grant isn't reported"
	)
	expect(world.data.Currencies.StarDust == 750, "the grant stays in memory")
	expect(world.saved.Currencies.StarDust == 0 and #world.grants == 0, "nothing saved, no notice")
	expect(ShopReceipts.Handle(receipt(1002, "s1"), deps(world)) == "NotProcessedYet", "still failing")
	expect(world.data.Currencies.StarDust == 750, "a retry never grants again")
	world.saveWorks = true
	expect(ShopReceipts.Handle(receipt(1002, "s1"), deps(world)) == "Granted", "the retry saves and reports")
	expect(world.data.Currencies.StarDust == 750 and world.saved.Currencies.StarDust == 750, "granted exactly once")
	expect(world.data.Shop.LuckyRerolls == 3 and world.saved.Shop.StarterPackBought, "Starter contents saved")
	expect(#world.grants == 1, "one notice once it's saved")
end

local function testServerLoss()
	-- The server dies before the save: memory is lost with the grant, and the
	-- next server grants it once.
	local world = newWorld()
	world.saveWorks = false
	ShopReceipts.Handle(receipt(1001, "lost"), deps(world))
	world.data = deepCopy(world.saved)
	world.saveWorks = true
	expect(ShopReceipts.Handle(receipt(1001, "lost"), deps(world)) == "Granted", "a new server grants it")
	expect(world.saved.Currencies.StarDust == 125, "granted once in the new server")
end

local function testOverlap()
	local world = newWorld()
	local inner: string? = nil
	world.duringSave = function()
		inner = ShopReceipts.Handle(receipt(1001, "o1"), deps(world))
	end
	local outer = ShopReceipts.Handle(receipt(1001, "o1"), deps(world))
	expect(outer == "Granted" and inner == "Granted", "both overlapping calls report granted")
	expect(world.data.Currencies.StarDust == 125, "overlapping calls grant once")
	expect(#world.data.Shop.ReceiptIds == 1, "one receipt recorded")
end

local function testRestricted()
	local world = newWorld()
	world.restricted = true
	expect(ShopReceipts.Handle(receipt(1002, "r1"), deps(world)) == "Granted", "restricted Starter Pack")
	expect(world.data.Currencies.StarDust == 975 and world.data.Shop.LuckyRerolls == 0, "Lucky Rerolls became coins")
	expect(world.grants[1].coins == 975 and world.grants[1].lucky == 0, "the notice shows coins")
end

local function testPolicyWaitOverlap()
	-- A second call for the same receipt arrives while the first waits on the
	-- region check: the re-check after the wait stops a second grant.
	local world = newWorld()
	local inner: string? = nil
	world.duringPolicy = function()
		inner = ShopReceipts.Handle(receipt(1001, "w1"), deps(world))
	end
	local outer = ShopReceipts.Handle(receipt(1001, "w1"), deps(world))
	expect(outer == "Granted" and inner == "Granted", "both calls report granted")
	expect(world.data.Currencies.StarDust == 125 and #world.data.Shop.ReceiptIds == 1, "granted once")
end

local function testLateSave()
	local world = newWorld()
	world.saveLandsLate = true
	expect(
		ShopReceipts.Handle(receipt(1001, "late"), deps(world)) == "NotProcessedYet",
		"an unconfirmed save isn't reported"
	)
	world.saveLandsLate = false
	local savesBefore = world.saves
	expect(ShopReceipts.Handle(receipt(1001, "late"), deps(world)) == "Granted", "the landed save is found on retry")
	expect(world.saves == savesBefore, "a saved receipt needs no new save")
	expect(world.data.Currencies.StarDust == 125, "a late save never grants twice")
end

local function testErrorAfterGrant()
	local world = newWorld()
	world.publishThrows = true
	local ok = pcall(ShopReceipts.Handle, receipt(1002, "e1"), deps(world))
	expect(not ok, "the error reaches ProcessReceipt's pcall")
	expect(world.data.Currencies.StarDust == 750, "the grant stayed in memory")
	world.publishThrows = false
	expect(ShopReceipts.Handle(receipt(1002, "e1"), deps(world)) == "Granted", "the retry saves it")
	expect(world.saved.Currencies.StarDust == 750 and world.saved.Shop.LuckyRerolls == 3, "saved exactly once")
end

local function testRemovedProduct()
	local world = newWorld()
	world.saveWorks = false
	ShopReceipts.Handle(receipt(1001, "gone"), deps(world))
	world.saveWorks = true
	world.productIds = {}
	expect(ShopReceipts.Handle(receipt(1001, "gone"), deps(world)) == "Granted", "an applied grant still saves")
	expect(world.saved.Currencies.StarDust == 125, "saved once without its product")
	expect(#world.grants == 0, "no notice without a product")
	expect(ShopReceipts.Handle(receipt(1001, "new"), deps(world)) == "NotProcessedYet", "a new removed product waits")
end

local function testCappedGrantReported()
	local world = newWorld()
	world.data.Shop.LuckyRerolls = 9998
	expect(ShopReceipts.Handle(receipt(1002, "cap"), deps(world)) == "Granted", "capped grant still granted")
	local found = false
	for _, message in world.reports do
		if string.find(message, "ceiling", 1, true) then
			found = true
		end
	end
	expect(found, "a cut grant is reported")
	expect(world.grants[1].lucky == 1, "the notice shows what landed")
end

-- Gifts (docs/specs/lobby-shop-gifting.md "The receipt").
local function testGiftSent()
	local world = newWorld()
	expect(ShopRules.SetPendingGift(world.data, "CoinsPod", 42, NOW - 30), "intent saved")
	expect(ShopReceipts.Handle(receipt(2001, "g1"), deps(world)) == "Granted", "a gift is granted")
	expect(#world.sentGifts == 1 and world.sentGifts[1].recipient == 42, "the message goes to the recipient")
	local message = world.sentGifts[1].message
	expect(message.giftId == "g1" and message.key == "CoinsPod" and message.fromUserId == 7, "message contents")
	expect(ShopRules.IsGiftMessage(message), "a valid gift message")
	expect(world.data.Currencies.StarDust == 0, "the buyer gets no coins")
	local shop = ShopRules.Normalize(world.saved.Shop)
	expect(ShopRules.HasReceipt(shop, "g1") and shop.PendingGift == nil, "receipt saved, intent cleared")
	expect(world.deliveredHere == 1 and #world.giftsSent == 1, "delivered here and the buyer told")
	expect(ShopReceipts.Handle(receipt(2001, "g1"), deps(world)) == "Granted", "a saved gift reports granted")
	expect(#world.sentGifts == 1, "a saved gift isn't sent again")
end

local function testGiftSendFails()
	local world = newWorld()
	ShopRules.SetPendingGift(world.data, "CoinsPod", 42, NOW)
	world.sendWorks = false
	expect(ShopReceipts.Handle(receipt(2001, "g2"), deps(world)) == "NotProcessedYet", "a failed send retries")
	local shop = ShopRules.Normalize(world.data.Shop)
	expect(
		not ShopRules.HasReceipt(shop, "g2") and ShopRules.GetSendingGift(shop, "g2") ~= nil,
		"nothing recorded, binding kept"
	)
	world.sendWorks = true
	expect(ShopReceipts.Handle(receipt(2001, "g2"), deps(world)) == "Granted", "the retry sends it")
	expect(#world.sentGifts == 1, "sent once")
end

local function testGiftSaveFails()
	local world = newWorld()
	ShopRules.SetPendingGift(world.data, "CoinsPod", 42, NOW)
	world.saveWorks = false
	expect(ShopReceipts.Handle(receipt(2001, "g3"), deps(world)) == "NotProcessedYet", "an unsaved gift retries")
	world.saveWorks = true
	expect(ShopReceipts.Handle(receipt(2001, "g3"), deps(world)) == "Granted", "the retry saves it")
	expect(#world.sentGifts == 1, "the retry doesn't send it again")
end

local function testGiftWithoutIntent()
	local world = newWorld()
	ShopRules.SetPendingGift(world.data, "CoinsPod", 42, NOW - ShopConfig.GIFT.INTENT_SECONDS - 5)
	expect(ShopReceipts.Handle(receipt(2001, "g4"), deps(world)) == "Granted", "an expired intent still grants")
	expect(#world.sentGifts == 0, "nothing is sent")
	expect(world.data.Currencies.StarDust == 750 and world.saved.Currencies.StarDust == 750, "the buyer got the pod")
	expect(#world.giftsReturned == 1 and world.giftsReturned[1].coins == 750, "the buyer is told")
	local other = newWorld()
	ShopRules.SetPendingGift(other.data, "VIP", 42, NOW)
	expect(ShopReceipts.Handle(receipt(2001, "g5"), deps(other)) == "Granted", "an intent for another item")
	expect(#other.sentGifts == 0 and other.data.Currencies.StarDust == 750, "returned to the buyer")
	expect(ShopRules.Normalize(other.data.Shop).PendingGift ~= nil, "the other item's intent stays")
	local passWorld = newWorld()
	passWorld.owned = { VIP = true }
	expect(ShopReceipts.Handle(receipt(2002, "g6"), deps(passWorld)) == "Granted", "a pass gift with no intent")
	expect(
		passWorld.giftsReturned[1].passKey == nil and passWorld.giftsReturned[1].coins > 0,
		"an owned pass becomes coins"
	)
end

-- The send landed but the buyer's save didn't (the server died). The saved
-- binding sends the retry, hours later, to the same recipient; the buyer gets
-- nothing extra.
local function testGiftRetryAfterLostSave()
	local world = newWorld()
	ShopRules.SetPendingGift(world.data, "CoinsPod", 42, NOW)
	world.saved = deepCopy(world.data)
	local saves = 0
	world.duringSave = nil
	-- The binding saves; the final receipt save is lost with the server.
	local realDeps = deps(world)
	local wrapped = table.clone(realDeps)
	wrapped.saveAndConfirm = function(player: any, marker: string): boolean
		saves += 1
		if saves >= 2 then
			return false
		end
		return realDeps.saveAndConfirm(player, marker)
	end
	expect(ShopReceipts.Handle(receipt(2001, "g7"), wrapped) == "NotProcessedYet", "the lost save retries")
	expect(#world.sentGifts == 1, "the message went out")
	-- The server dies: memory goes back to the last save, two hours pass.
	world.data = deepCopy(world.saved)
	world.clock = NOW + 7200
	expect(ShopRules.GetSendingGift(ShopRules.Normalize(world.data.Shop), "g7") ~= nil, "the binding was saved")
	expect(ShopReceipts.Handle(receipt(2001, "g7"), deps(world)) == "Granted", "the late retry is granted")
	expect(#world.sentGifts == 2 and world.sentGifts[2].recipient == 42, "resent to the same recipient")
	expect(world.sentGifts[2].message.giftId == "g7", "with the same gift id, so it applies once")
	expect(world.data.Currencies.StarDust == 0 and #world.giftsReturned == 0, "the buyer gets nothing extra")
	expect(ShopRules.GetSendingGift(ShopRules.Normalize(world.saved.Shop), "g7") == nil, "the binding is cleared")
end

local function testGiftBindingSaveFails()
	local world = newWorld()
	ShopRules.SetPendingGift(world.data, "CoinsPod", 42, NOW)
	world.saveWorks = false
	expect(ShopReceipts.Handle(receipt(2001, "g8"), deps(world)) == "NotProcessedYet", "an unsaved binding retries")
	expect(#world.sentGifts == 0, "nothing is sent before the binding saves")
	world.saveWorks = true
	expect(ShopReceipts.Handle(receipt(2001, "g8"), deps(world)) == "Granted", "the retry saves and sends")
	expect(#world.sentGifts == 1 and world.sentGifts[1].recipient == 42, "sent once to the recipient")
end

local function testReturnedGiftRules()
	-- A returned pass waits for the pass check, so an owned pass becomes coins.
	local world = newWorld()
	world.passesChecked = false
	expect(ShopReceipts.Handle(receipt(2002, "g9"), deps(world)) == "NotProcessedYet", "waits for the pass check")
	world.passesChecked = true
	world.owned = { VIP = true }
	expect(ShopReceipts.Handle(receipt(2002, "g9"), deps(world)) == "Granted", "then returns it")
	expect(world.giftsReturned[1].coins == ShopConfig.GIFT.FALLBACK_COINS.VIP, "an owned pass becomes coins")
	-- Buying "Gift: Starter Pack" for yourself is never a cheap coin pack.
	local starterWorld = newWorld()
	starterWorld.giftIds[2003] = "StarterPack"
	starterWorld.data.Shop.StarterPackBought = true
	expect(ShopReceipts.Handle(receipt(2003, "g10"), deps(starterWorld)) == "Granted", "a self-bought Starter gift")
	local rate = math.floor(ShopConfig.PRODUCTS.StarterPack.basePrice * ShopConfig.GIFT.COINS_PER_ROBUX)
	expect(starterWorld.data.Currencies.StarDust == rate, "the coin-pack rate, not the recipient bonus")
end

function ShopReceiptsTests.Run(): TestReport
	casesTested = 0
	testPolicyWaitOverlap()
	testLateSave()
	testErrorAfterGrant()
	testRemovedProduct()
	testCappedGrantReported()
	testRejections()
	testGrant()
	testSaveFailure()
	testServerLoss()
	testOverlap()
	testRestricted()
	testGiftSent()
	testGiftSendFails()
	testGiftSaveFails()
	testGiftWithoutIntent()
	testGiftRetryAfterLostSave()
	testGiftBindingSaveFails()
	testReturnedGiftRules()
	print(`[ShopReceiptsTests] Passed {casesTested} cases`)
	return { casesTested = casesTested }
end

return ShopReceiptsTests
