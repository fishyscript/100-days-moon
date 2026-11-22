--!strict
-- What the Settings "Tutorial" row shows and what a tap on it does (docs/specs/skip-tutorial.md).
-- Pure: TutorialSkipClient keeps the state and passes the clock in.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local SKIP = TUTORIAL.SKIP

export type Place = "Game" | "Lobby"

export type State = {
	-- The server has published the saved record (its TutorialSkipped attribute is set). Before that
	-- a skip would be dropped, so Off doesn't offer one.
	known: boolean,
	-- Saved as Skipped, or a skip was sent this session and the server hasn't marked it yet.
	skipped: boolean,
	-- The First Contact reward is still to come, so skipping gives it up.
	rewardEligible: boolean,
	-- After a skip, hints turned back on for this server only (game place).
	hintsOn: boolean,
	-- The run has reached TUTORIAL.GUIDANCE_ENDS_ON_DAY (game place only): no guidance from here,
	-- and the row can't change that.
	guidanceOver: boolean,
	-- os.clock() of the first tap on Off, while it asks to confirm.
	confirmingSince: number?,
}

export type Row = {
	title: string,
	-- Replaces the Off button's text; nil keeps the artist's.
	offText: string?,
	-- Which button is lit: On when true, Off when false.
	enabled: boolean,
	-- Whether On responds to taps.
	onActive: boolean,
}

export type Press = "Confirm" | "Skip" | "Cancel" | "HintsOn" | "HintsOff" | "None"

local TutorialSkipRules = {}

function TutorialSkipRules.IsConfirming(state: State, now: number): boolean
	local since = state.confirmingSince
	return since ~= nil and now - since <= SKIP.CONFIRM_SECONDS
end

function TutorialSkipRules.GuidanceEnabled(state: State): boolean
	return not state.guidanceOver and (not state.skipped or state.hintsOn)
end

function TutorialSkipRules.Row(state: State, place: Place, now: number): Row
	local copy = SKIP.COPY
	if state.guidanceOver then
		return { title = copy.GUIDANCE_OVER, offText = nil, enabled = false, onActive = false }
	end
	if not state.skipped then
		if TutorialSkipRules.IsConfirming(state, now) then
			return {
				title = if state.rewardEligible
					then string.format(copy.CONFIRM_LOSE_REWARD, TUTORIAL.COMPLETION_REWARD_STAR_DUST)
					else copy.CONFIRM,
				offText = copy.YES,
				enabled = true,
				onActive = true,
			}
		end
		return { title = copy.TITLE, offText = nil, enabled = true, onActive = true }
	end
	if place == "Lobby" then
		-- A lobby choice can't follow the player into the run, so On stays dark here.
		return { title = copy.SKIPPED_LOBBY, offText = nil, enabled = false, onActive = false }
	end
	return { title = copy.TITLE, offText = nil, enabled = state.hintsOn, onActive = true }
end

-- What a tap does: `on` is true for the On button, false for Off.
function TutorialSkipRules.Press(state: State, place: Place, on: boolean, now: number): Press
	if state.guidanceOver then
		return "None"
	end
	if not state.skipped then
		local confirming = TutorialSkipRules.IsConfirming(state, now)
		if on then
			return if confirming then "Cancel" else "None"
		end
		if not state.known then
			return "None"
		end
		if not confirming then
			return "Confirm"
		end
		-- A double tap lands inside this; only a second, deliberate tap skips.
		if now - (state.confirmingSince :: number) < SKIP.CONFIRM_MIN_SECONDS then
			return "None"
		end
		return "Skip"
	end
	if place == "Lobby" then
		return "None"
	end
	if on then
		return if state.hintsOn then "None" else "HintsOn"
	end
	return if state.hintsOn then "HintsOff" else "None"
end

return table.freeze(TutorialSkipRules)
