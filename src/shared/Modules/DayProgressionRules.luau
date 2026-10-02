--!strict

local FIRST_DAY = 1

local DayProgressionRules = {}

function DayProgressionRules.CanAdvanceDay(
	currentDay: number,
	timerExpired: boolean,
	firstDayWeaponLatched: boolean,
	firstDayShieldReady: boolean,
	firstContactLeadElapsed: boolean
): boolean
	if not timerExpired then
		return false
	end
	return currentDay ~= FIRST_DAY or (firstDayWeaponLatched and firstDayShieldReady and firstContactLeadElapsed)
end

function DayProgressionRules.GetPreWarningLeadSeconds(
	weaponToHostileSeconds: number,
	warningSeconds: number,
	dropLeadSeconds: number
): number
	return math.max(0, weaponToHostileSeconds - warningSeconds - dropLeadSeconds)
end

function DayProgressionRules.ResolveFirstContactWarningAt(
	dayOneEndsAt: number,
	firstWeaponAt: number,
	shieldReadyAt: number,
	weaponToHostileSeconds: number,
	warningSeconds: number,
	dropLeadSeconds: number,
	preludeMinLeadSeconds: number
): number
	local preWarningLead =
		DayProgressionRules.GetPreWarningLeadSeconds(weaponToHostileSeconds, warningSeconds, dropLeadSeconds)
	return math.max(dayOneEndsAt, firstWeaponAt + preWarningLead, shieldReadyAt + preludeMinLeadSeconds)
end

function DayProgressionRules.GetHostilesNotBefore(
	warningAt: number,
	warningSeconds: number,
	dropLeadSeconds: number
): number
	return warningAt + warningSeconds + dropLeadSeconds
end

return table.freeze(DayProgressionRules)
