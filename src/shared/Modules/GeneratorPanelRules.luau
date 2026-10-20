--!strict

local GeneratorPanelRules = {}

export type Mode = "Fuel" | "Startup" | "Recharge"
export type State = {
	level: number,
	percent: number,
	ratio: number,
	mode: Mode,
	active: boolean,
}
export type Presentation = State & {
	levelText: string,
	percentText: string,
	statusText: string,
	fillTone: "Green" | "White" | "Red",
}
export type Constants = { STARTING_LEVEL: number, FIRST_ACTIVE_LEVEL: number, MAX_FUEL_PERCENT: number }

function GeneratorPanelRules.Resolve(
	level: unknown,
	restarting: boolean,
	fuel: unknown,
	recharge: unknown,
	active: boolean,
	constants: Constants
): Presentation
	local currentLevel = if type(level) == "number" and level == level
		then math.clamp(math.floor(level), 0, 99)
		else constants.STARTING_LEVEL
	local value = if restarting then recharge else fuel
	local fuelPercent = if type(value) == "number" and value == value
		then math.clamp(value, 0, constants.MAX_FUEL_PERCENT)
		else 0
	local charging = restarting or currentLevel < constants.FIRST_ACTIVE_LEVEL
	local percent = if charging then math.min(99, math.floor(fuelPercent)) else math.floor(fuelPercent + 0.5)
	return GeneratorPanelRules.Present({
		level = currentLevel,
		percent = percent,
		ratio = fuelPercent / constants.MAX_FUEL_PERCENT,
		mode = if restarting then "Recharge" elseif charging then "Startup" else "Fuel",
		active = active,
	})
end

function GeneratorPanelRules.Present(state: State): Presentation
	return {
		level = state.level,
		percent = state.percent,
		ratio = state.ratio,
		mode = state.mode,
		active = state.active,
		levelText = string.format("Lv %02d", state.level),
		percentText = string.format("%d%%", state.percent),
		statusText = if state.mode == "Recharge"
			then "Recharge to 100%"
			elseif state.mode == "Startup" then "Charge to 100%"
			elseif state.active then "Shield Online"
			else "Shield Offline",
		fillTone = if state.active then "Green" elseif state.mode ~= "Fuel" then "White" else "Red",
	}
end

return GeneratorPanelRules
