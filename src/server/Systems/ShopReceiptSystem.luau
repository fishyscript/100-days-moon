--!strict

-- Game place side of the lobby shop (docs/specs/lobby-shop.md "Receipts" and
-- "Pass ownership"): delivers a purchase whose receipt reaches this server, and
-- tracks pass ownership for the run-coin multiplier and the bracelet slot.
-- There's no shop screen here, so a grant only refreshes the profile snapshot.

local ServerScriptService = game:GetService("ServerScriptService")

local PassOwnership = require(ServerScriptService.ServerShared.Shop.PassOwnership)
local ShopGifts = require(ServerScriptService.ServerShared.Shop.ShopGifts)
local ShopPolicy = require(ServerScriptService.ServerShared.Shop.ShopPolicy)
local ShopReceipts = require(ServerScriptService.ServerShared.Shop.ShopReceipts)

local ShopReceiptSystem = {
	-- After PlayerDataSystem (1), before the systems that read pass ownership.
	Priority = 2,
}

function ShopReceiptSystem.Init()
	ShopPolicy.Start()
	-- Kept after a player leaves: coins credited to a departed or rejoining
	-- participant still get their pass bonus.
	PassOwnership.Start({ keepAfterLeave = true })
	-- Grants and gifts already republish the profile snapshot before their save.
	-- The "gifted you" notice waits in the save for the next lobby visit.
	local function nothing() end
	ShopReceipts.Start({ onGrant = nothing, onGiftSent = nothing, onGiftReturned = nothing })
	ShopGifts.Start({ onReceived = nothing })
end

return ShopReceiptSystem
