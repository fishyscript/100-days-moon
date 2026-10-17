--!strict

local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)

local Rules = {}

function Rules.GetDuration(previousDay: number, currentDay: number): number
	return GameConfig.HUD.DAY_TRANSITION_FADE_IN_SECONDS
		+ math.max(0, currentDay - previousDay) * GameConfig.HUD.DAY_TRANSITION_TICK_SECONDS
		+ GameConfig.HUD.DAY_TRANSITION_HOLD_SECONDS
		+ GameConfig.HUD.DAY_TRANSITION_FADE_OUT_SECONDS
end

function Rules.GetStageDuration(deadline: number?, now: number, duration: number, reservedSeconds: number): number
	if deadline == nil then
		return duration
	end
	return math.min(duration, math.max(0, deadline - now - reservedSeconds))
end

return table.freeze(Rules)
