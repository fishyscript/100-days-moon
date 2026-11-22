--!strict
-- The Settings "Tutorial" row on the client (docs/specs/skip-tutorial.md): the confirm window,
-- sending the skip, the per-server hints override, and the GuidanceEnabled attribute every guidance
-- surface reads. FoundationUIClient starts it in both places; HUDPanels and LobbySettingsView draw
-- its row. From TUTORIAL.GUIDANCE_ENDS_ON_DAY of a run on, guidance is off for good.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local TutorialSkipRules = require(ReplicatedStorage.Shared.Modules.TutorialSkipRules)

local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local SKIP = TUTORIAL.SKIP
local localPlayer = Players.LocalPlayer

local changed = Instance.new("BindableEvent")

local TutorialSkipClient = {
	Changed = changed.Event,
}

local started = false
local place: TutorialSkipRules.Place = "Game"
-- A skip was sent this session: guidance hides at once, before the server marks it.
local requested = false
local sends = 0
local hintsOn = false
local confirmingSince: number? = nil
local confirmToken = 0

local function savedSkipped(): boolean
	return localPlayer:GetAttribute(SKIP.SKIPPED_ATTRIBUTE_NAME) == true
end

local function guidanceOver(): boolean
	if place ~= "Game" then
		return false
	end
	local day = Workspace:GetAttribute(TUTORIAL.CURRENT_DAY_ATTRIBUTE_NAME)
	return type(day) == "number" and day >= TUTORIAL.GUIDANCE_ENDS_ON_DAY
end

local function state(): TutorialSkipRules.State
	return {
		known = localPlayer:GetAttribute(SKIP.SKIPPED_ATTRIBUTE_NAME) ~= nil,
		skipped = requested or savedSkipped(),
		-- Unknown until the profile loads; warn about the reward until then.
		rewardEligible = localPlayer:GetAttribute(SKIP.REWARD_ELIGIBLE_ATTRIBUTE_NAME) ~= false,
		hintsOn = hintsOn,
		guidanceOver = guidanceOver(),
		confirmingSince = confirmingSince,
	}
end

local function apply(): ()
	local enabled = TutorialSkipRules.GuidanceEnabled(state())
	if localPlayer:GetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME) ~= enabled then
		localPlayer:SetAttribute(TUTORIAL.CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME, enabled)
	end
	changed:Fire()
end

local function endConfirm(): ()
	confirmingSince = nil
	confirmToken += 1
end

local function send(): ()
	sends += 1
	local sent = sends
	FoundationNetwork.Packets.TutorialCommand.send({
		action = FoundationNetwork.TutorialCommandAction.SkipTutorial,
		revision = 0,
	})
	-- The server can drop a skip (a save still loading after a teleport); try again a few times, then
	-- stop pretending: the row and the guidance go back to the saved state.
	task.delay(SKIP.RESEND_SECONDS, function()
		-- Nothing on the row changes anything once guidance is over, a pending resend included.
		if sends ~= sent or savedSkipped() or guidanceOver() then
			return
		end
		if sends < SKIP.MAX_SENDS then
			send()
		else
			requested = false
			sends = 0
			apply()
		end
	end)
end

function TutorialSkipClient.Start(placeKind: TutorialSkipRules.Place): ()
	if started then
		return
	end
	started = true
	place = placeKind
	localPlayer:GetAttributeChangedSignal(SKIP.SKIPPED_ATTRIBUTE_NAME):Connect(apply)
	localPlayer:GetAttributeChangedSignal(SKIP.REWARD_ELIGIBLE_ATTRIBUTE_NAME):Connect(apply)
	if placeKind == "Game" then
		Workspace:GetAttributeChangedSignal(TUTORIAL.CURRENT_DAY_ATTRIBUTE_NAME):Connect(apply)
	end
	apply()
end

function TutorialSkipClient.GetRow(): TutorialSkipRules.Row
	return TutorialSkipRules.Row(state(), place, os.clock())
end

-- A tap on the row's On (true) or Off (false) button. Returns what it did.
function TutorialSkipClient.Press(on: boolean): TutorialSkipRules.Press
	local now = os.clock()
	local result: TutorialSkipRules.Press = TutorialSkipRules.Press(state(), place, on, now)
	if result == "Confirm" then
		confirmingSince = now
		confirmToken += 1
		local token = confirmToken
		task.delay(SKIP.CONFIRM_SECONDS, function()
			if token == confirmToken then
				endConfirm()
				apply()
			end
		end)
	elseif result == "Skip" then
		endConfirm()
		requested = true
		send()
	elseif result == "Cancel" then
		endConfirm()
	elseif result == "HintsOn" then
		hintsOn = true
	elseif result == "HintsOff" then
		hintsOn = false
	end
	if result ~= "None" then
		apply()
	end
	return result
end

-- The panel closed or the row went away: drop an open confirm.
function TutorialSkipClient.CancelConfirm(): ()
	if confirmingSince ~= nil then
		endConfirm()
		apply()
	end
end

return TutorialSkipClient
