--!strict

local Players = game:GetService("Players")

local RunState = require(script.Parent.RunState)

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

	local awardedPlayers = 0
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			local current = player:GetAttribute(PENDING_STAR_DUST_ATTRIBUTE)
			local currentAmount = if type(current) == "number" then current else 0
			player:SetAttribute(PENDING_STAR_DUST_ATTRIBUTE, currentAmount + amount)
			awardedPlayers += 1
		end
	end
	return awardedPlayers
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
