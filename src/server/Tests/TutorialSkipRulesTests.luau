--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Rules = require(ReplicatedStorage.Shared.Modules.TutorialSkipRules)

local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local SKIP = TUTORIAL.SKIP
local COPY = SKIP.COPY
local Tests = {}

local function state(overrides: { [string]: any }?): Rules.State
	local value: { [string]: any } = {
		known = true,
		skipped = false,
		rewardEligible = true,
		hintsOn = false,
		guidanceOver = false,
		confirmingSince = nil,
	}
	if overrides ~= nil then
		for key, override in overrides do
			value[key] = override
		end
	end
	return value :: any
end

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		cases += 1
		assert(condition, message)
	end

	-- Before a skip: the plain row, On lit, guidance on.
	local fresh = state()
	local row = Rules.Row(fresh, "Game", 10)
	check(row.title == COPY.TITLE and row.offText == nil and row.enabled and row.onActive, "plain row before a skip")
	check(Rules.GuidanceEnabled(fresh), "guidance is on before a skip")
	check(Rules.Press(fresh, "Game", true, 10) == "None", "On before a skip does nothing")
	check(Rules.Press(fresh, "Game", false, 10) == "Confirm", "the first Off asks first")
	check(Rules.Press(fresh, "Lobby", false, 10) == "Confirm", "the lobby asks first too")
	check(
		Rules.Press(state({ known = false }), "Game", false, 10) == "None",
		"no skip before the server has published the saved record"
	)

	-- Confirming: the warning names the reward only while it is still to come.
	local confirming = state({ confirmingSince = 10 })
	row = Rules.Row(confirming, "Game", 11)
	check(
		row.title == string.format(COPY.CONFIRM_LOSE_REWARD, TUTORIAL.COMPLETION_REWARD_STAR_DUST)
			and string.find(row.title, tostring(TUTORIAL.COMPLETION_REWARD_STAR_DUST), 1, true) ~= nil,
		"the confirm names the StarDust reward"
	)
	check(row.offText == COPY.YES and row.enabled, "Off reads YES and On stays lit while confirming")
	row = Rules.Row(state({ confirmingSince = 10, rewardEligible = false }), "Game", 11)
	check(row.title == COPY.CONFIRM, "a paid reward gets the plain confirm")
	check(
		Rules.Press(confirming, "Game", false, 10 + SKIP.CONFIRM_SECONDS - 0.01) == "Skip",
		"YES inside the window skips"
	)
	check(
		Rules.Press(confirming, "Game", false, 10 + SKIP.CONFIRM_MIN_SECONDS / 2) == "None",
		"a double tap can't confirm"
	)
	check(
		Rules.Press(confirming, "Game", false, 10 + SKIP.CONFIRM_MIN_SECONDS + 0.001) == "Skip",
		"a tap right after the double-tap guard skips"
	)
	check(Rules.Press(confirming, "Game", true, 11) == "Cancel", "On cancels the confirm")
	local late = 10 + SKIP.CONFIRM_SECONDS + 0.01
	check(not Rules.IsConfirming(confirming, late), "the confirm times out")
	check(Rules.Row(confirming, "Game", late).title == COPY.TITLE, "a timed-out confirm shows the plain row")
	check(Rules.Press(confirming, "Game", false, late) == "Confirm", "Off after the time-out asks again")
	check(Rules.Press(confirming, "Game", true, late) == "None", "On after the time-out does nothing")
	check(
		SKIP.CONFIRM_MIN_SECONDS > 0 and SKIP.CONFIRM_MIN_SECONDS < SKIP.CONFIRM_SECONDS,
		"the double-tap guard sits inside the window"
	)

	-- After a skip, in a run: Off lit, hints come back for this server only.
	local skipped = state({ skipped = true })
	row = Rules.Row(skipped, "Game", 20)
	check(row.title == COPY.TITLE and not row.enabled and row.onActive, "a skipped run row has Off lit")
	check(not Rules.GuidanceEnabled(skipped), "a skip turns guidance off")
	check(Rules.Press(skipped, "Game", false, 20) == "None", "Off after a skip does nothing")
	check(Rules.Press(skipped, "Game", true, 20) == "HintsOn", "On after a skip brings hints back")
	local hints = state({ skipped = true, hintsOn = true })
	check(Rules.GuidanceEnabled(hints) and Rules.Row(hints, "Game", 20).enabled, "hints on lights On")
	check(Rules.Press(hints, "Game", false, 20) == "HintsOff", "Off turns them off again, no confirm")
	check(Rules.Press(hints, "Game", true, 20) == "None", "On while on does nothing")
	check(
		Rules.Press(state({ skipped = true, confirmingSince = 20 }), "Game", false, 20.5) == "None",
		"a stale confirm can't skip twice"
	)

	-- After a skip, in the lobby: it says so, and On stays dark.
	row = Rules.Row(skipped, "Lobby", 20)
	check(row.title == COPY.SKIPPED_LOBBY and not row.enabled and not row.onActive, "the lobby shows Tutorial Skipped")
	check(Rules.Press(skipped, "Lobby", true, 20) == "None", "On in the lobby does nothing after a skip")
	check(Rules.Press(skipped, "Lobby", false, 20) == "None", "Off in the lobby does nothing after a skip")

	-- From GUIDANCE_ENDS_ON_DAY on: no guidance, and the row can't bring it back or skip.
	check(TUTORIAL.GUIDANCE_ENDS_ON_DAY == 10, "guidance ends on day 10, as asked")
	local over = state({ guidanceOver = true })
	check(not Rules.GuidanceEnabled(over), "no guidance once the run reaches the day")
	check(
		not Rules.GuidanceEnabled(state({ guidanceOver = true, skipped = true, hintsOn = true })),
		"hints turned back on end too"
	)
	row = Rules.Row(over, "Game", 30)
	check(row.title == COPY.GUIDANCE_OVER and not row.enabled and not row.onActive, "the row says the tutorial is done")
	check(Rules.Press(over, "Game", true, 30) == "None", "On does nothing once guidance is over")
	check(Rules.Press(over, "Game", false, 30) == "None", "Off sends no skip once guidance is over")
	check(
		Rules.Press(state({ guidanceOver = true, confirmingSince = 29.5 }), "Game", false, 30) == "None",
		"a confirm open at the day change can't skip"
	)

	return { casesTested = cases }
end

return Tests
