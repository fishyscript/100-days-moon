--!strict

-- The game's day boundary: midnight UTC. The shop's daily deal uses it, and so
-- will Daily Rewards, so both change at the same moment as the class stock
-- (ClassConfig.SHOP.RESET_INTERVAL_SECONDS is the same 86 400 s).

local DAY_SECONDS = 86_400

local UtcDay = {}

function UtcDay.GetDay(now: number): number
	return math.floor(now / DAY_SECONDS)
end

function UtcDay.GetNextResetAt(now: number): number
	return (UtcDay.GetDay(now) + 1) * DAY_SECONDS
end

UtcDay.DAY_SECONDS = DAY_SECONDS

return table.freeze(UtcDay)
