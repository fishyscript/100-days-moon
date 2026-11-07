--!strict

-- Which shop game passes each player owns (docs/specs/lobby-shop.md "Pass
-- ownership"), bought or received as a gift. Runs in both places. Ownership is
-- kept per userId for the life of the server, so coins credited to a player who
-- disconnected or is rejoining still get their pass bonus, and it's mirrored
-- onto a server-owned player attribute per pass (ShopConfig.PASSES[key].attribute).

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopConfig = require(ReplicatedStorage.Shared.Config.ShopConfig)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)

local PassOwnership = {}

local ownedByUserId: { [number]: { [string]: boolean } } = {}
local checkedByUserId: { [number]: boolean } = {}
local changed = Instance.new("BindableEvent")
local started = false

local function applyAttributes(player: Player)
	local owned = ownedByUserId[player.UserId] or {}
	for key, definition in ShopConfig.PASSES do
		player:SetAttribute(definition.attribute, owned[key] == true)
	end
end

local function setOwned(userId: number, key: string)
	local owned = ownedByUserId[userId]
	if owned == nil then
		owned = {}
		ownedByUserId[userId] = owned
	end
	if owned[key] then
		return
	end
	owned[key] = true
	local player = Players:GetPlayerByUserId(userId)
	if player then
		applyAttributes(player)
	end
	changed:Fire(userId)
end

-- Checks every created pass; returns false if any check failed.
local function checkPasses(player: Player): boolean
	local allChecked = true
	for key, definition in ShopConfig.PASSES do
		if definition.passId ~= 0 and not (ownedByUserId[player.UserId] or {})[key] then
			local done = false
			for attempt = 1, ShopConfig.PASS_CHECK.RETRIES do
				local ok, owns = pcall(
					MarketplaceService.UserOwnsGamePassAsync,
					MarketplaceService,
					player.UserId,
					definition.passId
				)
				if ok then
					done = true
					if owns == true then
						setOwned(player.UserId, key)
					end
					break
				end
				if attempt < ShopConfig.PASS_CHECK.RETRIES then
					task.wait(ShopConfig.PASS_CHECK.RETRY_SECONDS)
				end
			end
			allChecked = allChecked and done
		end
	end
	return allChecked
end

local function watch(player: Player)
	applyAttributes(player)
	-- Keep retrying a failed check while the player is here, so a paying player
	-- isn't left without their pass for the whole session.
	while player.Parent == Players and not checkPasses(player) do
		task.wait(ShopConfig.PASS_CHECK.BACKGROUND_RETRY_SECONDS)
	end
	if player.Parent == Players then
		checkedByUserId[player.UserId] = true
		changed:Fire(player.UserId)
	end
end

export type StartOptions = {
	-- The game place keeps ownership after a player leaves (rejoins, departed
	-- participants' coins); the lobby clears it.
	keepAfterLeave: boolean,
}

function PassOwnership.Start(options: StartOptions)
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(function(player: Player)
		-- A rejoin checks again; until then the old result stands but isn't "checked".
		checkedByUserId[player.UserId] = nil
		task.spawn(watch, player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		if not options.keepAfterLeave then
			ownedByUserId[player.UserId] = nil
			checkedByUserId[player.UserId] = nil
		end
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(watch, player)
	end
	-- Passes received as gifts are saved in the profile
	-- (docs/specs/lobby-shop-gifting.md); every profile publish picks them up,
	-- including the first one after it loads.
	local ServerScriptService = game:GetService("ServerScriptService")
	local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
	PlayerDataService.OnSnapshotChanged(function(player: Player)
		local data = PlayerDataService.GetProfileData(player)
		local shop = if data then (data :: any).Shop else nil
		if type(shop) ~= "table" or type(shop.GiftedPasses) ~= "table" then
			return
		end
		for key, gifted in shop.GiftedPasses do
			if gifted == true and ShopConfig.PASSES[key] ~= nil then
				setOwned(player.UserId, key)
			end
		end
	end)
	-- The server-side event can't be faked by a client. UserOwnsGamePassAsync is
	-- probably cached per server, so a check right after buying could still say
	-- no; this purchase is trusted for the session and the next join confirms it.
	-- In Studio, test purchases never create ownership, so this is also how
	-- passes are tested there.
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, passId: number, wasPurchased: boolean)
			if not wasPurchased or type(passId) ~= "number" or passId == 0 then
				return
			end
			for key, definition in ShopConfig.PASSES do
				if definition.passId == passId then
					setOwned(player.UserId, key)
				end
			end
		end
	)
end

-- A copy of the passes this user owns, e.g. { TwoTimesCoins = true }.
function PassOwnership.Get(userId: number): { [string]: boolean }
	return table.clone(ownedByUserId[userId] or {})
end

function PassOwnership.Owns(userId: number, key: string): boolean
	local owned = ownedByUserId[userId]
	return owned ~= nil and owned[key] == true
end

-- True once every created pass has been checked for this user.
function PassOwnership.IsChecked(userId: number): boolean
	return checkedByUserId[userId] == true
end

function PassOwnership.GetCoinMultiplier(userId: number): number
	return ShopRules.GetCoinMultiplier(ownedByUserId[userId] or {})
end

function PassOwnership.GetExtraBraceletSlots(userId: number): number
	return ShopRules.GetExtraBraceletSlots(ownedByUserId[userId] or {})
end

-- Fires with a userId when that user's passes change or their check finishes.
function PassOwnership.OnChanged(callback: (number) -> ()): RBXScriptConnection
	return changed.Event:Connect(callback)
end

return PassOwnership
