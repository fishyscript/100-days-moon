--!strict

export type State = "Offline" | "Online" | "Armed" | "Clear"

export type Inputs = {
	shieldActive: boolean,
	generatorLevel: number,
	weaponSecured: boolean,
	firstRaidCleared: boolean,
}

export type ActiveGroups = {
	emergency: boolean,
	powered: boolean,
	armed: boolean,
	clear: boolean,
}

local CampPresentationRules = {}

function CampPresentationRules.ResolveState(inputs: Inputs): State
	if not inputs.shieldActive then
		return "Offline"
	elseif inputs.firstRaidCleared then
		return "Clear"
	elseif inputs.weaponSecured then
		return "Armed"
	end
	return "Online"
end

function CampPresentationRules.GetActiveGroups(state: State): ActiveGroups
	return {
		emergency = state == "Offline",
		powered = state == "Online" or state == "Armed" or state == "Clear",
		armed = state == "Armed" or state == "Clear",
		clear = state == "Clear",
	}
end

function CampPresentationRules.ShouldFlickerEmergencyLights(state: State): boolean
	return state == "Offline"
end

function CampPresentationRules.ShouldPlayEmergencyAlarm(state: State): boolean
	return state == "Offline"
end

function CampPresentationRules.ShouldPlayShieldHum(state: State): boolean
	return state ~= "Offline"
end

function CampPresentationRules.ShouldPlayGeneratorStartupSound(
	previousLevel: number,
	currentLevel: number,
	wasActive: boolean,
	isActive: boolean
): boolean
	return currentLevel > previousLevel or (isActive and not wasActive)
end

function CampPresentationRules.ShouldOpenBlastDoor(state: State): boolean
	return state == "Online" or state == "Armed" or state == "Clear"
end

return table.freeze(CampPresentationRules)
