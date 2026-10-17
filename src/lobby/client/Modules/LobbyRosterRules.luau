--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config.GameConfig).LOBBY_QUEUE.PLAYER_LIST_UI

local Rules = {}

function Rules.FormatUsername(username: string): string
	local maximum = Config.USERNAME_MAX_CHARACTERS
	local prefixed = "@" .. username
	return if #prefixed <= maximum then prefixed else "@" .. string.sub(username, 1, maximum - 4) .. "..."
end

function Rules.GetAction(localUserId: number, leaderUserId: number, targetUserId: number, locked: boolean): string?
	if locked then
		return nil
	end
	if localUserId == leaderUserId then
		return if targetUserId == localUserId then "Disband" else "Kick"
	end
	return if targetUserId == localUserId then "Leave" else nil
end

return table.freeze(Rules)
