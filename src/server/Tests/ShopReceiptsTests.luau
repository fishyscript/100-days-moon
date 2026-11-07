--!strict

-- Offline tests for the shop's receipt handler (docs/specs/lobby-shop.md
-- "Tests"), with a fake profile store in place of PlayerDataService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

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
			return 86_400 * 30 + 5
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
	print(`[ShopReceiptsTests] Passed {casesTested} cases`)
	return { casesTested = casesTested }
end

return ShopReceiptsTests
