--!strict

local HUDConfig = require(script.Parent.Parent.Config.HUDConfig)
local TitleCase = require(script.Parent.Parent.Modules.TitleCase)
local CONFIG = HUDConfig.TOUCH_BUTTONS

export type State = "Ready" | "NotReady" | "Blocked" | "On"
export type VisualState = State | "Pressed"
export type Color = { R: number, G: number, B: number }
export type Look = {
	fillColor: Color,
	fillTransparency: number,
	iconColor: Color,
	iconTransparency: number,
	labelColor: Color,
	labelTransparency: number,
	scale: number,
}
export type Presentation = {
	label: string,
	actionLabel: string,
	state: State,
	reason: string?,
}

local TouchActionPresentation = {}

function TouchActionPresentation.Label(rawLabel: string): string
	local overrides: { [string]: string } = CONFIG.LABEL_OVERRIDES
	return TitleCase.Convert(overrides[string.upper(rawLabel)] or rawLabel)
end

function TouchActionPresentation.Icon(rawLabel: string): string
	local actionName = string.gsub(string.upper(rawLabel), " %d+%%$", "")
	local icons: { [string]: string } = CONFIG.LABEL_ICONS
	return icons[actionName] or ""
end

function TouchActionPresentation.Look(state: VisualState): Look
	return CONFIG.STATES[state]
end

function TouchActionPresentation.Resolve(actionLabel: string, ready: boolean, reason: string?): Presentation
	local label = TouchActionPresentation.Label(actionLabel)
	local normalizedReason = if reason ~= nil and reason ~= "" then TouchActionPresentation.Label(reason) else nil
	local state: State = if normalizedReason ~= nil and not ready
		then "Blocked"
		elseif ready then "Ready"
		else "NotReady"
	return {
		label = if state == "Blocked" then CONFIG.BLOCKED_LABEL else label,
		actionLabel = label,
		state = state,
		reason = normalizedReason,
	}
end

return table.freeze(TouchActionPresentation)
