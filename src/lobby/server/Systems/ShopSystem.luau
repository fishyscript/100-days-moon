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
local PassOwnership = require(ServerScriptService.ServerShared.Shop.PassOwnership)
local ShopCodes = require(ServerScriptService.ServerShared.Shop.ShopCodes)
local ShopPolicy = require(ServerScriptService.ServerShared.Shop.ShopPolicy)
local ShopReceipts = require(ServerScriptService.ServerShared.Shop.ShopReceipts)

type Limits = {
	lastSync: number,
	lastRedeem: number,
	windowStart: number,
	tries: number,
	redeeming: boolean,
}

local ShopSystem = {
	Priority = 15,
}

local Packets = ShopNetwork.Packets
local Action = ShopNetwork.Action
local ResultCode = ShopNetwork.ResultCode

local limitsByPlayer: { [Player]: Limits } = {}
local initialized = false

local function limits(player: Player): Limits
	local current = limitsByPlayer[player]
	if current == nil then
		current =
			{ lastSync = -math.huge, lastRedeem = -math.huge, windowStart = -math.huge, tries = 0, redeeming = false }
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
	PlayerDataService.PublishSnapshot(player)
	state.redeeming = true
	local saved = PlayerDataService.SaveAndConfirm(player, marker)
	state.redeeming = false
	-- On a failed save the code stays marked in memory, so it can't grant twice;
	-- the autosave or the next redeem attempt saves it.
	sendResult(player, requestId, if saved then ResultCode.Granted else ResultCode.SaveFailed, code, grant)
	ShopSystem.Publish(player)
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
	ShopReceipts.Start(function(player: Player, productKey: string, grant: ShopRules.Grant)
		sendResult(player, 0, ResultCode.Granted, productKey, grant)
		ShopSystem.Publish(player)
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
			ShopSystem.Publish(player)
		elseif request.action == Action.Redeem then
			redeem(player, requestId, request.code)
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
