--!strict

-- Lets other lobby screens open the shop on a page without requiring the shop
-- controller (docs/specs/lobby-shop.md "What players see"): the class menu's
-- coin + and empty Lucky button, the LobbyHUD Shop and coin buttons, and later
-- Daily Rewards. ShopController listens; the page is "Featured", "Coins",
-- "Passes", "Lucky" or "Codes".
--
-- A caller may close its own screen and call Open in the same frame: the shop
-- waits for the class menu and party picker to finish closing before it shows.

local opened = Instance.new("BindableEvent")
local listeners = 0

local ShopLink = {}

-- False when no shop is listening, so the caller keeps its own fallback.
function ShopLink.IsAvailable(): boolean
	return listeners > 0
end

function ShopLink.Open(page: string): boolean
	if listeners == 0 then
		return false
	end
	opened:Fire(page)
	return true
end

function ShopLink.OnOpen(callback: (string) -> ()): () -> ()
	listeners += 1
	local connection = opened.Event:Connect(callback)
	local connected = true
	return function()
		if connected then
			connected = false
			listeners -= 1
			connection:Disconnect()
		end
	end
end

return table.freeze(ShopLink)
