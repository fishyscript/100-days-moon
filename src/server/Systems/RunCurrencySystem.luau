--!strict

local Players = game:GetService("Players")

local RunSessionSystem = require(script.Parent.RunSessionSystem)

local PENDING_STAR_DUST_ATTRIBUTE = "PendingStarDust"

local initialized = false

local RunCurrencySystem = {
	Priority = 20,
}

local function setupPlayer(player: Player)
	if type(player:GetAttribute(PENDING_STAR_DUST_ATTRIBUTE)) ~= "number" then
		player:SetAttribute(PENDING_STAR_DUST_ATTRIBUTE, 0)
	end
end

function RunCurrencySystem.AwardParty(amount: number): number
	if amount ~= amount or amount <= 0 or amount == math.huge then
		return 0
	end

	return RunSessionSystem.AwardPendingStarDust(amount)
end

-- What `player` gets from AwardParty(amount), for messages that name the amount.
function RunCurrencySystem.GetPartyShare(player: Player, amount: number): number
	return RunSessionSystem.GetStarDustShare(player.UserId, amount)
end

function RunCurrencySystem.GetPendingStarDust(player: Player): number
	local value = player:GetAttribute(PENDING_STAR_DUST_ATTRIBUTE)
	return if type(value) == "number" then value else 0
end

function RunCurrencySystem.Init()
	if initialized then
		return
	end
	initialized = true
	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
end

return RunCurrencySystem
