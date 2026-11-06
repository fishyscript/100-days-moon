--!strict

-- Infinite mode notices (docs/specs/infinite-mode.md): one when an infinite run's first
-- normal day starts, one when it passes day 100. Display only; the server owns the mode
-- (Workspace RunMode) and the milestone (Workspace InfiniteMilestoneReached). A player who
-- joins after either moment doesn't get its notice late.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)

local RUN = GameConfig.RUN
local INFINITE = GameConfig.INFINITE_MODE
local OPENING = GameConfig.RUN_OPENING

local startShown = false
local milestoneShown = false

local InfiniteModeController = {}

local function isInfinite(): boolean
	return Workspace:GetAttribute(RUN.MODE_ATTRIBUTE) == RUN.MODES.INFINITE
end

local function isNormalRun(): boolean
	return Workspace:GetAttribute(OPENING.ATTRIBUTES.PHASE) == OPENING.PHASES.NORMAL_RUN
end

local function isMilestoneReached(): boolean
	return Workspace:GetAttribute(INFINITE.MILESTONE_ATTRIBUTE) == true
end

local function refresh(): ()
	if not isInfinite() then
		return
	end
	if not startShown and isNormalRun() then
		startShown = true
		HUDNotificationSources.Publish(HUDNotificationSources.InfiniteStart())
	end
	if not milestoneShown and isMilestoneReached() then
		milestoneShown = true
		HUDNotificationSources.Publish(HUDNotificationSources.InfiniteMilestone())
	end
end

function InfiniteModeController.Init(): ()
	-- Joined mid-run: the moments already passed.
	local day = Workspace:GetAttribute("CurrentDay")
	startShown = isNormalRun() and type(day) == "number" and day > 1
	milestoneShown = isMilestoneReached()
	for _, attribute in { RUN.MODE_ATTRIBUTE, OPENING.ATTRIBUTES.PHASE, INFINITE.MILESTONE_ATTRIBUTE } do
		Workspace:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	refresh()
end

return InfiniteModeController
