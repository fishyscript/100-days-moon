--!strict

-- The raid callout (docs/specs/astronaut-tutorial-and-raid-warning.md): on the day before a
-- raid, RAIDS.WARNING.CALLOUT_SECONDS before the day ends, a notice and an alarm, once per
-- raid. It wakes on attribute changes and once at the callout time; nothing runs per frame.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RaidWarningRules = require(ReplicatedStorage.Shared.Modules.RaidWarningRules)
local SoundCues = require(ReplicatedStorage.Shared.Modules.SoundCues)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)

local WARNING = GameConfig.RAIDS.WARNING
local OPENING = GameConfig.RUN_OPENING
local DAY_ENDS_AT_ATTRIBUTE = GameConfig.RUN.DAY_ENDS_AT_ATTRIBUTE
local CURRENT_DAY_ATTRIBUTE = "CurrentDay"

local RaidWarningController = { Priority = 60 }

function RaidWarningController.Init(): ()
	local lastCalloutDay: number? = nil
	local wakeRevision = 0
	local evaluate: () -> ()

	evaluate = function(): ()
		wakeRevision += 1
		if
			Workspace:GetAttribute("RunState") ~= "Active"
			or Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE) ~= OPENING.PHASES.NORMAL_RUN
		then
			return
		end
		local cycles = Workspace:GetAttribute(WARNING.CYCLES_ATTRIBUTE_NAME)
		local endsAt = Workspace:GetAttribute(DAY_ENDS_AT_ATTRIBUTE)
		local day = Workspace:GetAttribute(CURRENT_DAY_ATTRIBUTE)
		if not RaidWarningRules.IsRaidNext(cycles) or type(endsAt) ~= "number" or endsAt ~= endsAt then
			return
		end
		local secondsLeft = endsAt - Workspace:GetServerTimeNow()
		if
			RaidWarningRules.ShouldCallout(
				cycles,
				secondsLeft,
				WARNING.CALLOUT_SECONDS,
				WARNING.CALLOUT_MIN_SECONDS,
				day,
				lastCalloutDay
			)
		then
			lastCalloutDay = day :: number
			HUDNotificationSources.Publish(HUDNotificationSources.RaidSoon())
			if SoundCues.has(WARNING.CALLOUT_SOUND) then
				SoundCues.play(WARNING.CALLOUT_SOUND)
			end
		elseif secondsLeft > WARNING.CALLOUT_SECONDS and day ~= lastCalloutDay then
			local expected = wakeRevision
			task.delay(secondsLeft - WARNING.CALLOUT_SECONDS + WARNING.WAKE_MARGIN_SECONDS, function(): ()
				if wakeRevision == expected then
					evaluate()
				end
			end)
		end
	end

	for _, name in
		{
			WARNING.CYCLES_ATTRIBUTE_NAME,
			DAY_ENDS_AT_ATTRIBUTE,
			CURRENT_DAY_ATTRIBUTE,
			"RunState",
			OPENING.ATTRIBUTES.PHASE,
		}
	do
		Workspace:GetAttributeChangedSignal(name):Connect(evaluate)
	end
	evaluate()
end

return RaidWarningController
