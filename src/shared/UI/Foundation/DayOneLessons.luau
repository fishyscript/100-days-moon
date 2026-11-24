--!strict

-- Day 1 lessons (docs/specs/tutorial-overhaul.md, Part 2) for AdaptiveGuidance. Watches the
-- replicated state each lesson needs, runs DayOneLessonRules, publishes each payoff after the
-- finished card's done mark, and asks the server to save the lessons once all are done.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local React = require(ReplicatedStorage:WaitForChild("Packages"):WaitForChild("React")) :: any

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local DayOneLessonRules = require(ReplicatedStorage.Shared.Modules.DayOneLessonRules)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local TutorialRules = require(ReplicatedStorage.Shared.Modules.TutorialRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local GuidancePayoffs = require(ReplicatedStorage.Shared.UI.GuidancePayoffs)
local HUDNotificationSources = require(ReplicatedStorage.Shared.UI.HUDNotificationSources)
local HUDNotifications = require(ReplicatedStorage.Shared.UI.HUDNotifications)

local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local LESSONS = TUTORIAL.DAY_ONE_LESSONS
local RAID_STATES = GameConfig.RAIDS.STATES
local localPlayer = Players.LocalPlayer

export type View = {
	-- The current lesson's step for OpeningCueArbiter, or nil.
	step: string?,
	-- Successful stores while the store-ore lesson is up, for its card's count.
	stored: number,
	-- The cue id of the lesson just finished, so its card shows the done mark.
	completedCueId: string?,
	-- The current lesson is done and its payoff waits for the pause to end.
	payoffPending: boolean,
	-- A lesson card, payoff or the gap between them is in progress, so other hints stay away.
	busy: boolean,
	-- Every lesson and its payoff are done this run (the goal line can start before the save).
	finished: boolean,
}

type PendingPayoff = { payoff: DayOneLessonRules.PayoffId, at: number }

local EMPTY_VIEW: View = table.freeze({
	step = nil,
	stored = 0,
	completedCueId = nil,
	payoffPending = false,
	busy = false,
	finished = false,
})

local function noop() end

local function numberAttribute(instance: Instance?, name: string): number
	local value = if instance ~= nil then instance:GetAttribute(name) else nil
	return if type(value) == "number" and value == value and math.abs(value) < math.huge then value else 0
end

local function generatorMarker(): Instance?
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	return if gameMap ~= nil then gameMap:FindFirstChild(LESSONS.GENERATOR_MARKER_NAME) else nil
end

local function removePacketListener(packet: any, callback: (...any) -> ())
	local listeners = packet.getListeners()
	for index = #listeners, 1, -1 do
		if listeners[index] == callback then
			table.remove(listeners, index)
		end
	end
end

local function braceletAcquired(): boolean
	return localPlayer:GetAttribute(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME) == true
		or numberAttribute(localPlayer, LESSONS.SACK_CAPACITY_ATTRIBUTE_NAME) > 0
end

-- The rescue lesson's astronaut model while it is in Workspace (it leaves while stored).
local function findTutorialAstronaut(): Instance?
	for _, model in CollectionService:GetTagged(GameConfig.RESCUE.CARRYABLE_TAG) do
		if
			model:GetAttribute(GameConfig.RESCUE.TUTORIAL_ATTRIBUTE_NAME) == true and model:IsDescendantOf(Workspace)
		then
			return model
		end
	end
	return nil
end

-- Loose ore pieces this player's swings dropped, and whether they carry one.
local function observeOre(): (number, boolean)
	local grinderItems = GameConfig.CRAFTING.GRINDER.ITEMS
	local userId = localPlayer.UserId
	local mined, carrying = 0, false
	for _, item in CollectionService:GetTagged("WorldItem") do
		local itemType = item:GetAttribute("ItemType")
		if type(itemType) == "string" and grinderItems[itemType] ~= nil and item:IsDescendantOf(Workspace) then
			local state = item:GetAttribute("State")
			if state == "Dragged" and item:GetAttribute("DragOwnerUserId") == userId then
				carrying = true
			elseif state == "World" and item:GetAttribute("SpawnSourceUserId") == userId then
				mined += 1
			end
		end
	end
	return mined, carrying
end

-- `scanOre`: the mine and pick-up lessons need the world's ore pieces; later lessons skip the scan.
local function observe(deliveries: number, scanOre: boolean): DayOneLessonRules.Observation
	local raidState = Workspace:GetAttribute(GameConfig.RAIDS.ATTRIBUTES.STATE)
	local marker = generatorMarker()
	local tutorialAstronaut = Workspace:GetAttribute(GameConfig.RESCUE.TUTORIAL_ID_ATTRIBUTE_NAME) ~= nil
	local astronaut = findTutorialAstronaut()
	-- Out of Workspace means stored in a bracelet; the model is Persistent, so it is otherwise here.
	local astronautFreed = tutorialAstronaut
		and (
			astronaut == nil
			or astronaut:GetAttribute(LESSONS.ASTRONAUT_STATE_ATTRIBUTE_NAME) ~= LESSONS.ASTRONAUT_STRANDED_STATE
		)
	local minedCount, carryingOre = 0, false
	if scanOre then
		minedCount, carryingOre = observeOre()
	end
	return {
		storedCount = numberAttribute(localPlayer, LESSONS.SACK_ORE_COUNT_ATTRIBUTE_NAME),
		minedCount = minedCount,
		carryingOre = carryingOre,
		deliveries = deliveries,
		generatorLevel = numberAttribute(marker, LESSONS.GENERATOR_LEVEL_ATTRIBUTE_NAME),
		insideShield = localPlayer:GetAttribute(LESSONS.INSIDE_SHIELD_ATTRIBUTE_NAME) == true,
		shieldActive = marker ~= nil and marker:GetAttribute(LESSONS.GENERATOR_ACTIVE_ATTRIBUTE_NAME) == true,
		oxygenTier = numberAttribute(localPlayer, UpgradeCatalog.GetOxygenTierAttributeName()),
		-- The lessons start after the opening, so any raid now is a recurring one. The day
		-- before a raid (the HUD clock reads "RAID IN") counts too, so the tip comes first.
		raidWarning = Workspace:GetAttribute(GameConfig.RAIDS.WARNING.CYCLES_ATTRIBUTE_NAME) == 0
			or raidState == RAID_STATES.WARNING
			or raidState == RAID_STATES.DROPPING
			or raidState == RAID_STATES.ACTIVE
			or raidState == RAID_STATES.INTERMISSION,
		tutorialRescued = Workspace:GetAttribute(GameConfig.RESCUE.TUTORIAL_RESCUED_ATTRIBUTE_NAME) == true,
		tutorialAstronaut = tutorialAstronaut,
		astronautFreed = astronautFreed,
	}
end

-- `enabled`: Guide Me is on, the saved tutorial mask has loaded, and the run is past the
-- opening. `paused`: a raid, low oxygen or a screen in the way. Actions still count while
-- paused, but their payoffs wait.
local function useDayOneLessons(
	enabled: boolean,
	paused: boolean,
	observedMask: number,
	-- Guide Me is on and the saved lessons are known (before that, the mask reads 0 for everyone).
	quietEligible: boolean
): View
	local view, setView = React.useState(EMPTY_VIEW)
	local stateRef = React.useRef(nil :: DayOneLessonRules.State?)
	local deliveriesRef = React.useRef(0)
	local pausedRef = React.useRef(paused)
	local sendsRef = React.useRef(0)
	local lastSendRef = React.useRef(-math.huge)
	pausedRef.current = paused
	local done = TutorialRules.IsDayOneLessonsDone(observedMask)
	-- A player who hasn't finished the Day 1 lessons gets a quiet screen, no good-news finds, until they
	-- have or the run passes QUIET_LAST_DAY (human, 2026-11-21: "way too much text on the players
	-- screen"). Read each render; the guidance re-renders often enough to catch the day.
	local day = numberAttribute(Workspace, TUTORIAL.GOAL_LADDER.DAY_ATTRIBUTE_NAME)
	local quiet = quietEligible and not done and not view.finished and day <= LESSONS.QUIET_LAST_DAY
	React.useEffect(function(): () -> ()
		HUDNotifications.SetQuietMode(quiet)
		return function(): ()
			HUDNotifications.SetQuietMode(false)
		end
	end, { quiet })

	-- Every client hears every delivery, so a teammate's delivery counts too.
	React.useEffect(function(): () -> ()
		local function onDelivery(): ()
			deliveriesRef.current += 1
		end
		Network.Packets.GeneratorFuelBurst.listen(onDelivery)
		return function(): ()
			removePacketListener(Network.Packets.GeneratorFuelBurst, onDelivery)
		end
	end, {})

	React.useEffect(function(): () -> ()
		if not enabled or done then
			setView(EMPTY_VIEW)
			return noop
		end
		local cancelled = false
		local current: View = EMPTY_VIEW
		-- Payoffs shown after the finished card's done mark. They die with this effect (Guide Me
		-- off hides everything) and wait out a pause that starts in the meantime.
		local pending: { PendingPayoff } = {}
		local function show(nextView: View): ()
			if
				nextView.step ~= current.step
				or nextView.stored ~= current.stored
				or nextView.completedCueId ~= current.completedCueId
				or nextView.payoffPending ~= current.payoffPending
				or nextView.busy ~= current.busy
				or nextView.finished ~= current.finished
			then
				current = nextView
				setView(nextView)
			end
		end
		local function tick(): ()
			local now = os.clock()
			while #pending > 0 and not pausedRef.current and now >= pending[1].at do
				local payoff = (table.remove(pending, 1) :: PendingPayoff).payoff
				local nextRaidDay = Workspace:GetAttribute(GameConfig.RAIDS.WARNING.NEXT_DAY_ATTRIBUTE_NAME)
				-- Nil for the payoffs that show no text (LESSONS.SHOWN_PAYOFFS).
				HUDNotificationSources.Publish(
					HUDNotificationSources.LessonPayoff(
						payoff,
						if type(nextRaidDay) == "number" then nextRaidDay else nil
					)
				)
				GuidancePayoffs.Fire(payoff)
				-- A payoff held by a pause still gets its reading time before the next card.
				local held = stateRef.current
				if held ~= nil then
					held.resumeAt = math.max(held.resumeAt, now + DayOneLessonRules.PayoffHoldSeconds(payoff))
				end
			end
			if not braceletAcquired() then
				return
			end
			local lesson = if stateRef.current ~= nil then DayOneLessonRules.GetLesson(stateRef.current) else nil
			local observation =
				observe(deliveriesRef.current, stateRef.current == nil or lesson == "MineOre" or lesson == "PickUpOre")
			local state = stateRef.current or DayOneLessonRules.Start(observation, now)
			-- One payoff at a time: while one is queued, the next lesson doesn't start.
			if #pending > 0 then
				state.resumeAt = math.max(state.resumeAt, now + DayOneLessonRules.PayoffHoldSeconds(pending[1].payoff))
			end
			local finishedStep = DayOneLessonRules.GetCardStep(state, now)
			local nextState, payoff = DayOneLessonRules.Step(state, observation, pausedRef.current, now)
			stateRef.current = nextState
			local completedCueId = current.completedCueId
			if payoff ~= nil then
				completedCueId = if finishedStep ~= nil then `Lesson{finishedStep}` else nil
				-- The finished card shows its done mark first (AdaptiveGuidance's objective effect).
				local delay = if finishedStep ~= nil then TUTORIAL.GUIDANCE_STYLE.STEP_DONE_SECONDS else 0
				local entry: PendingPayoff = { payoff = payoff :: DayOneLessonRules.PayoffId, at = now + delay }
				table.insert(pending, entry)
			end
			-- The server saves the lessons only when its own state agrees; a lost or early request
			-- is sent again until the saved bit arrives (which ends this effect).
			-- Sent after the last payoff has shown: the saved bit ends this effect and its queue.
			if
				DayOneLessonRules.IsDone(nextState)
				and #pending == 0
				and sendsRef.current < LESSONS.COMPLETE_MAX_SENDS
				and now - lastSendRef.current >= LESSONS.COMPLETE_RETRY_SECONDS
			then
				sendsRef.current += 1
				lastSendRef.current = now
				FoundationNetwork.Packets.TutorialCommand.send({
					action = FoundationNetwork.TutorialCommandAction.CompleteDayOneLessons,
					revision = 0,
				})
			end
			show({
				step = DayOneLessonRules.GetCardStep(nextState, now),
				stored = DayOneLessonRules.GetStoreCount(nextState),
				completedCueId = completedCueId,
				payoffPending = nextState.payoff ~= nil,
				-- The raid lesson has no card, so other hints may show while it waits.
				busy = #pending > 0
					or nextState.payoff ~= nil
					or (
						nextState.index <= #DayOneLessonRules.ORDER
						and (DayOneLessonRules.GetLesson(nextState) ~= "RaidWarning" or now < nextState.resumeAt)
					),
				finished = DayOneLessonRules.IsDone(nextState) and #pending == 0,
			})
		end
		local loop = task.spawn(function(): ()
			while not cancelled do
				tick()
				task.wait(TUTORIAL.WORLD_TARGET_REFRESH_SECONDS)
			end
		end)
		return function(): ()
			cancelled = true
			if coroutine.status(loop) ~= "dead" and coroutine.running() ~= loop then
				task.cancel(loop)
			end
		end
	end, { enabled, done })

	return view
end

return useDayOneLessons
