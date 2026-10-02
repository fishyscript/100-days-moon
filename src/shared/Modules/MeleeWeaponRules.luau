--!strict

export type Profile = { DAMAGE: number, SWING_COOLDOWN_SECONDS: number }
type Config = {
	DAMAGE: number,
	SWING_COOLDOWN_SECONDS: number,
	PICKAXE: {
		DAMAGE: number,
		REACH: number,
		HIT_CONE_DEGREES: number,
		AIM_ASSIST_DESKTOP_RADIUS_PIXELS: number,
		AIM_ASSIST_TOUCH_RADIUS_PIXELS: number,
		SWING_COOLDOWN_SECONDS: number,
		MOBILE_BUTTON_TEXT: string,
		ITEM_TYPES: { [string]: boolean },
	},
}

local Rules = {}

function Rules.GetProfile(itemType: string?, config: Config): Profile?
	if itemType == "SpaceKnife" then
		return config
	end
	if itemType ~= nil and config.PICKAXE.ITEM_TYPES[itemType] == true then
		return config.PICKAXE
	end
	return nil
end

function Rules.ReserveSwing(now: number, nextAllowedAt: number, cooldown: number, grace: number): (boolean, number)
	if now < nextAllowedAt - grace then
		return false, nextAllowedAt
	end
	return true, math.max(now, nextAllowedAt) + cooldown
end

return Rules
