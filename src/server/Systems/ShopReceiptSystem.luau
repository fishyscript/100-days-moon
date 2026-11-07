--!strict

-- Game place side of the lobby shop (docs/specs/lobby-shop.md "Receipts" and
-- "Pass ownership"): delivers a purchase whose receipt reaches this server, and
-- tracks pass ownership for the run-coin multiplier and the bracelet slot.
-- There's no shop screen here, so a grant only refreshes the profile snapshot.

local ServerScriptService = game:GetService("ServerScriptService")

local PassOwnership = require(ServerScriptService.ServerShared.Shop.PassOwnership)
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
	ShopReceipts.Start(function()
		-- The grant already republished the profile snapshot before its save.
	end)
end

return ShopReceiptSystem
