--!strict
-- Loaded after the production mapping module and shared HUD engine doubles.
local HUDConfig = environment.require("HUDConfig")
local notices = {
	RECOVERING_ATTRIBUTE_NAME = "Recovering",
	RECOVERY_USED_ATTRIBUTE_NAME = "RecoveryUsed",
	EMERGENCY_WEAPON_CLEAR_NOTICE_REVISION_ATTRIBUTE_NAME = "ClearRevision",
	EMERGENCY_WEAPON_GRANTED = "LEGACY EMERGENCY",
	EMERGENCY_WEAPON_EXPIRING = "LEGACY WEAKENING",
	RECOVERY_COMPLETE = "LEGACY REVIVE",
}
GameConfig.RUN_OPENING.NOTICES = notices
GameConfig.RUN_OPENING.FALLBACK_GRANTED_ATTRIBUTE_NAME = "Emergency"
GameConfig.GENERATOR.FUEL_INTAKE = {
	REJECTION_NOTICE_REVISION_ATTRIBUTE = "FuelRevision",
	REJECTION_NOTICE_TEXT = "LEGACY FUEL REFUSAL",
}
GameConfig.WORLD_ITEMS =
	{ PICKUP_FEEDBACK = { REVISION_ATTRIBUTE_NAME = "PickupRevision", TEXT_ATTRIBUTE_NAME = "PickupText" } }
GameConfig.OXYGEN =
	{ UPGRADE_HINT = { REVISION_ATTRIBUTE_NAME = "OxygenRevision", TEXT_ATTRIBUTE_NAME = "OxygenText" } }
GameConfig.FIELD_ITEMS = { NOTICE = { REVISION_ATTRIBUTE_NAME = "FieldRevision", TEXT_ATTRIBUTE_NAME = "FieldText" } }
GameConfig.RAIDS.STATES = { ACTIVE = "Active", IDLE = "Idle", CLEARED = "Cleared" }
local discovery = { PLAYER_NOTICE_REVISION_ATTRIBUTE = "DiscoveryRevision", PLAYER_NOTICE_ATTRIBUTE = "DiscoveryText" }
local mapAttributes = { REVEAL_HINT_REVISION = "RevealRevision", REVEAL_HINT = "RevealText" }
local Workspace = Instance.new("Folder")
local localPlayer = Instance.new("Player")
local legacy: { string } = {}
local deferred: { () -> () } = {}
local cleanups: { () -> () } = {}
local refinedCallback: ((string, number, number) -> ())? = nil
local refinedDisconnected = false
local hookEnvironment: any = setmetatable({
	GameConfig = GameConfig,
	HUDConfig = HUDConfig,
	HUDNotificationSources = Sources,
	Workspace = Workspace,
	localPlayer = localPlayer,
	noticeConfig = notices,
	discoveryConfig = discovery,
	mapAttributes = mapAttributes,
	placeKind = "Game",
	enqueueRef = {
		current = function(text: string): ()
			table.insert(legacy, text)
		end,
	},
	noop = function(): () end,
	React = {
		useEffect = function(callback: () -> () -> ()): ()
			table.insert(cleanups, callback())
		end,
	},
	task = {
		defer = function(callback: () -> ()): ()
			table.insert(deferred, callback)
		end,
	},
	bindRefinedMaterialNotices = function(
		_enqueue: (string) -> (),
		onRefined: (string, number, number) -> ()
	): () -> ()
		refinedCallback = onRefined
		return function(): ()
			refinedDisconnected = true
		end
	end,
}, { __index = getfenv() })
local bind = assert(loadstring(subscriptionSource, "Foundation subscriptions"))
setfenv(bind, hookEnvironment)
bind()
expect(#published == 0 and #legacy == 0, "Foundation mount must not replay stale notices")
local function last(key: string, kind: string, text: string, seconds: number?): ()
	local value = published[#published]
	expect(
		value ~= nil and value.key == key and value.kind == kind and value.text == text and value.seconds == seconds,
		"Foundation emitted the wrong notification for " .. key
	)
end
localPlayer:SetAttribute("Emergency", true)
last("emergency-knife", "Good", "Emergency Knife Equipped", CONFIG.GOOD_SECONDS)
localPlayer:SetAttribute("ClearRevision", 1)
last("emergency-knife", "Problem", "Emergency Knife Weakening — Get a Replacement", CONFIG.PROBLEM_SECONDS)
localPlayer:SetAttribute("Recovering", true)
localPlayer:SetAttribute("RecoveryUsed", true)
localPlayer:SetAttribute("IsAlive", true)
localPlayer:SetAttribute("Recovering", false)
for _, callback in deferred do
	callback()
end
table.clear(deferred)
last("revive", "Problem", "Revived — Next Death Is Final", CONFIG.PROBLEM_SECONDS)
localPlayer:SetAttribute("FuelRevision", 1)
last("generator-refusal", "Problem", "Can't Refuel During a Raid While Aliens Are Nearby", 2)
assert(refinedCallback)("IRON", 3, 7)
last("refined:Iron", "Good", "+3 Iron Refined (7 Total)", CONFIG.GOOD_SECONDS)

-- Flare, Med Gel, Scanner and blueprint notices have no controller source: Foundation publishes them.
localPlayer:SetAttribute("FieldText", "BLUEPRINT FOUND: FLARE. CRAFT IT AT THE FABRICATOR")
localPlayer:SetAttribute("FieldRevision", 1)
last("field-item", "Tip", "Blueprint Found: Flare. Craft It at the Fabricator", CONFIG.HINT_SECONDS)

local count = #published
for _, names in
	{ { "PickupText", "PickupRevision" }, { "OxygenText", "OxygenRevision" }, { "DiscoveryText", "DiscoveryRevision" } }
do
	localPlayer:SetAttribute(names[1], "Legacy Text Is Not a Mapping Key")
	localPlayer:SetAttribute(names[2], 1)
end
expect(#published == count, "Foundation must not duplicate notices already published at controller sources")

local gameMap = Instance.new("Folder")
gameMap.Name = HUDConfig.NAMES.GAME_MAP
gameMap:SetAttribute("RevealRevision", 10)
gameMap.Parent = Workspace
local marker = Instance.new("Part")
marker.Name = HUDConfig.NAMES.GENERATOR_MARKER
marker:SetAttribute(CONFIG.EXPLORATION_RADIUS_ATTRIBUTE, 100)
marker.Parent = gameMap
expect(#published == count, "Late map/marker snapshots must remain silent")
marker:SetAttribute("Level", 2)
gameMap:SetAttribute("WorldRevealLevelReady_2", true)
gameMap:SetAttribute("RevealText", "Preparing Next Level")
gameMap:SetAttribute("RevealRevision", 11)
expect(#published == count, "Preparing a future level must not claim expansion of the ready current level")
marker:SetAttribute(CONFIG.EXPLORATION_RADIUS_ATTRIBUTE, 150)
last("map-expansion", "Good", "Shield Level Increased — The Map Has Expanded!", CONFIG.GOOD_SECONDS)
gameMap:SetAttribute("RevealText", "Arbitrary Legacy Copy")
gameMap:SetAttribute("RevealRevision", 12)
expect(#published == count + 1, "Hint text/revision must not duplicate the confirmed radius expansion")
marker.Parent = nil
marker:SetAttribute(CONFIG.EXPLORATION_RADIUS_ATTRIBUTE, 160)
expect(#published == count + 1, "Removed marker retained expansion listener")
local replacementMarker = Instance.new("Part")
replacementMarker.Name = HUDConfig.NAMES.GENERATOR_MARKER
replacementMarker.Parent = gameMap
replacementMarker:SetAttribute(CONFIG.EXPLORATION_RADIUS_ATTRIBUTE, 200)
expect(#published == count + 1, "First radius hydration must be a silent baseline")
replacementMarker:SetAttribute(CONFIG.EXPLORATION_RADIUS_ATTRIBUTE, 240)
expect(#published == count + 2, "Replacement marker failed to publish expansion")
gameMap.Parent = nil
replacementMarker:SetAttribute(CONFIG.EXPLORATION_RADIUS_ATTRIBUTE, 280)
expect(#published == count + 2, "Removed map retained marker listener")
local nextMap = Instance.new("Folder")
nextMap.Name = HUDConfig.NAMES.GAME_MAP
local nextMarker = Instance.new("Part")
nextMarker.Name = HUDConfig.NAMES.GENERATOR_MARKER
nextMarker:SetAttribute(CONFIG.EXPLORATION_RADIUS_ATTRIBUTE, 300)
nextMarker.Parent = nextMap
nextMap.Parent = Workspace
nextMarker:SetAttribute(CONFIG.EXPLORATION_RADIUS_ATTRIBUTE, 350)
expect(#published == count + 3, "Replacement GameMap failed to rebind")
localPlayer:SetAttribute("Recovering", true)
localPlayer:SetAttribute("Recovering", false)
for _, cleanup in cleanups do
	cleanup()
end
count = #published
for _, callback in deferred do
	callback()
end
nextMarker:SetAttribute(CONFIG.EXPLORATION_RADIUS_ATTRIBUTE, 400)
localPlayer:SetAttribute("FuelRevision", 2)
expect(
	#published == count and refinedDisconnected,
	"Unmount must stop events, deferred recovery, and refined subscription"
)

local operations: { any } = {}
local effectsEnvironment: any = setmetatable({
	GameConfig = GameConfig,
	HUDNotificationSources = Sources,
	HUDNotifications = {
		Update = function(key: string, text: string): ()
			table.insert(operations, { "Update", key, text })
		end,
		Clear = function(key: string): ()
			table.insert(operations, { "Clear", key })
		end,
	},
	React = {
		useEffect = function(callback: () -> () -> ()): ()
			callback()
		end,
	},
	noop = function(): () end,
	props = { placeKind = "Game", tutorial = { bonusGranted = true } },
	raidObjectiveWindow = true,
	raidSnapshot = { enemiesRemaining = 3 },
	raidState = GameConfig.RAIDS.STATES.ACTIVE,
	raidNotificationActiveRef = { current = false },
	previousRaidStateRef = { current = GameConfig.RAIDS.STATES.IDLE },
	completionToastVisible = false,
	completionReceiptConfirmed = true,
}, { __index = getfenv() })
local emitEffects = assert(loadstring(notificationEffectsSource, "Foundation notification effects"))
setfenv(emitEffects, effectsEnvironment)
emitEffects()
last("raid", "Problem", "3 Enemies Left", nil)
effectsEnvironment.raidSnapshot.enemiesRemaining = 1
emitEffects()
expect(
	operations[#operations][1] == "Update" and operations[#operations][3] == "1 Enemy Left",
	"Raid count must update without retyping"
)
effectsEnvironment.raidObjectiveWindow = false
effectsEnvironment.raidState = GameConfig.RAIDS.STATES.CLEARED
emitEffects()
last("raid-survived", "Good", "Raid Survived!", CONFIG.GOOD_SECONDS)
effectsEnvironment.completionToastVisible = true
emitEffects()
last("training", "Good", "Training Complete! +50 Coins", CONFIG.GOOD_SECONDS)
effectsEnvironment.completionReceiptConfirmed = false
emitEffects()
last("training", "Good", "Training Complete! Coins Reward — Syncing", CONFIG.GOOD_SECONDS)

effectsEnvironment.props = { phase = GameConfig.RUN_OPENING.PHASES.RESTORE_GENERATOR, visible = true, blocked = false }
effectsEnvironment.helpRequested = true
effectsEnvironment.openingState = { pickaxeClaimed = false }
effectsEnvironment.objectiveTextRef = { current = nil }
effectsEnvironment.objectiveStepRef = { current = nil }
effectsEnvironment.cue = { id = "RestoreEmergencyFuel", instruction = "LEGACY COPY" }
-- Day 1 lessons and returning-player guidance (Part 2); first-run defaults.
effectsEnvironment.lessons = { stored = 0, completedCueId = nil }
effectsEnvironment.fullGuidance = true
effectsEnvironment.isLessonCue = false
effectsEnvironment.TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
-- Step cards: done mark + confirm sound on progress, then the next card after a delay.
local sounds: { string } = {}
local delayed: { { seconds: number, thread: thread } } = {}
local playerAttributes: { [string]: any } = {}
effectsEnvironment.SoundCues = {
	play = function(name: string): ()
		table.insert(sounds, name)
	end,
}
effectsEnvironment.GUIDANCE_STYLE = { STEP_DONE_SOUND = "ui_confirm", STEP_DONE_SECONDS = 0.7 }
effectsEnvironment.FINAL_OBJECTIVE_STEP = "OBJECTIVE_EQUIP_BRACELET"
effectsEnvironment.localPlayer = {
	GetAttribute = function(_self: any, name: string): any
		return playerAttributes[name]
	end,
}
GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME = "StorageBraceletAcquired"
effectsEnvironment.task = {
	delay = function(seconds: number, callback: () -> ()): thread
		local thread = coroutine.create(callback)
		table.insert(delayed, { seconds = seconds, thread = thread })
		return thread
	end,
	cancel = coroutine.close,
}
local function runDelayed(): ()
	local entry = table.remove(delayed, 1)
	expect(entry ~= nil and entry.seconds == 0.7, "A finished step must hold its done mark for the configured time")
	assert(coroutine.resume((entry :: any).thread))
end
-- React semantics for the objective effects: an effect reruns only when its dependencies
-- change, running the previous cleanup first.
local hookIndex = 0
local hookState: { [number]: { deps: { any }?, cleanup: (() -> ())? } } = {}
local function sameDependencies(left: { any }?, right: { any }): boolean
	if left == nil or #left ~= #right then
		return false
	end
	for index = 1, #right do
		if left[index] ~= right[index] then
			return false
		end
	end
	return true
end
effectsEnvironment.React = {
	useEffect = function(callback: () -> (() -> ())?, dependencies: { any }): ()
		hookIndex += 1
		local state = hookState[hookIndex] or {}
		hookState[hookIndex] = state
		if sameDependencies(state.deps, dependencies) then
			return
		end
		if state.cleanup then
			state.cleanup()
		end
		state.deps = dependencies
		state.cleanup = callback()
	end,
}
local objectiveChunk = assert(loadstring(objectiveEffectsSource, "Adaptive objective effects"))
setfenv(objectiveChunk, effectsEnvironment)
local function emitObjective(): ()
	hookIndex = 0
	objectiveChunk()
end
emitObjective()
last("objective", "Tip", "Carry Alien Body", nil)
expect(published[#published].spotlight == true, "A new step must ask for the step card")
count = #published
emitObjective()
expect(#published == count, "Unchanged adaptive rerenders must not refresh or retype objective")
effectsEnvironment.cue = nil
effectsEnvironment.props.blocked = true
emitObjective()
expect(#published == count, "Transient UI blockers must retain the existing objective")
effectsEnvironment.props.blocked = false
emitObjective()
last("objective", "Tip", "Restore Power", nil)
expect(#sounds == 0 and #delayed == 0, "A step of the same rank is not a finished step")
effectsEnvironment.cue = { id = "RestoreGeneratorIntake", instruction = "LEGACY COPY" }
count = #published
emitObjective()
expect(
	operations[#operations][1] == "Update" and operations[#operations][3] == "Restore Power \u{2705}",
	"A finished step must flash its done mark in place"
)
expect(sounds[#sounds] == "ui_confirm" and #published == count, "The done mark plays the confirm sound and waits")
runDelayed()
last("objective", "Tip", "Fuel the Generator", nil)
effectsEnvironment.props.phase = GameConfig.RUN_OPENING.PHASES.NORMAL_RUN
effectsEnvironment.openingState = { pickaxeClaimed = true, braceletCoal = 1 }
effectsEnvironment.cue = { id = "BraceletMineCoal", instruction = "LEGACY COPY" }
emitObjective()
runDelayed()
last("objective", "Tip", "Mine Coal 1/3", nil)
local soundCount = #sounds
count = #published
effectsEnvironment.openingState.braceletCoal = 2
emitObjective()
expect(
	operations[#operations][1] == "Update" and operations[#operations][3] == "Mine Coal 2/3",
	"A new count on the same step must update in place"
)
expect(#published == count and #sounds == soundCount and #delayed == 0, "A count change is not a new step")
effectsEnvironment.cue = { id = "BraceletCollectCoal", instruction = "LEGACY COPY" }
emitObjective()
runDelayed()
last("objective", "Tip", "Grab Coal 2/3", nil)
soundCount = #sounds
effectsEnvironment.cue = { id = "BraceletMineCoal", instruction = "LEGACY COPY" }
emitObjective()
last("objective", "Tip", "Mine Coal 2/3", nil)
expect(#sounds == soundCount and #delayed == 0, "Going back for more coal is not a finished step")
-- A blocker arriving during the done mark cancels the next card; unblocking shows it fresh
-- instead of leaving the done mark up for the whole next step.
effectsEnvironment.cue = { id = "BraceletCraftBracelet", instruction = "LEGACY COPY" }
emitObjective()
expect(
	operations[#operations][1] == "Update" and operations[#operations][3] == "Mine Coal 2/3 \u{2705}",
	"Fixture: the coal step must be marked done"
)
effectsEnvironment.props.blocked = true
emitObjective()
local cancelled = table.remove(delayed, 1)
expect(cancelled ~= nil and coroutine.status((cancelled :: any).thread) == "dead", "Blocking must cancel the next card")
effectsEnvironment.props.blocked = false
count = #published
emitObjective()
expect(#published == count + 1, "Unblocking after a cancelled done mark must show the step")
last("objective", "Tip", "Craft Bracelet", nil)
expect(published[#published].spotlight == true, "The step shown after a cancelled done mark still pops")
effectsEnvironment.cue = { id = "BraceletEquipBracelet", instruction = "LEGACY COPY" }
emitObjective()
runDelayed()
last("objective", "Tip", "Equip Bracelet", nil)
playerAttributes.StorageBraceletAcquired = true
effectsEnvironment.cue = nil
soundCount = #sounds
emitObjective()
expect(
	operations[#operations][1] == "Update" and operations[#operations][3] == "Equip Bracelet \u{2705}",
	"Equipping the bracelet must mark the last step done"
)
expect(#sounds == soundCount + 1, "The last step plays the confirm sound too")
runDelayed()
expect(
	operations[#operations][1] == "Clear" and operations[#operations][2] == "objective",
	"No objective must clear its key"
)
-- The "Mine Ore" context hint and the Mine Ore lesson card share their text: the lesson card must
-- still take over as its own step (pop) and get its done mark (docs/specs/day-one-ore-steps.md).
effectsEnvironment.cue = { id = "ContextOre", instruction = "LEGACY COPY" }
effectsEnvironment.isLessonCue = false
effectsEnvironment.lessons = { stored = 0, completedCueId = nil }
emitObjective()
last("objective", "Tip", "Mine Ore", nil)
local hintPublished = #published
effectsEnvironment.cue = { id = "LessonMineOre", instruction = "LEGACY COPY" }
effectsEnvironment.isLessonCue = true
emitObjective()
expect(
	#published == hintPublished + 1 and published[#published].spotlight == true,
	"The lesson card replacing a same-text hint pops as a new step"
)
soundCount = #sounds
effectsEnvironment.cue = nil
effectsEnvironment.isLessonCue = false
effectsEnvironment.lessons = { stored = 0, completedCueId = "LessonMineOre" }
emitObjective()
expect(
	operations[#operations][1] == "Update" and operations[#operations][3] == "Mine Ore \u{2705}",
	"The Mine Ore lesson shows its done mark"
)
runDelayed()
-- Day 1 lessons: each card pops and shows its done mark when DayOneLessons reports it finished,
-- before the card clears for the payoff. Store Ore needs one piece, so it reads without a count
-- (docs/specs/day-one-ore-steps.md).
effectsEnvironment.cue = { id = "LessonStoreOre", instruction = "LEGACY COPY" }
effectsEnvironment.isLessonCue = true
effectsEnvironment.lessons = { stored = 0, completedCueId = nil }
emitObjective()
last("objective", "Tip", "Store Ore", nil)
expect(published[#published].spotlight == true, "A lesson card must pop")
soundCount = #sounds
effectsEnvironment.cue = nil
effectsEnvironment.isLessonCue = false
effectsEnvironment.lessons = { stored = 1, completedCueId = "LessonStoreOre" }
emitObjective()
expect(
	operations[#operations][1] == "Update" and operations[#operations][3] == "Store Ore \u{2705}",
	"A finished lesson must show its done mark"
)
expect(#sounds == soundCount + 1, "A finished lesson plays the confirm sound")
runDelayed()
expect(
	operations[#operations][1] == "Clear" and operations[#operations][2] == "objective",
	"The card clears while the payoff is read"
)
effectsEnvironment.cue = { id = "LessonFuelGenerator", instruction = "LEGACY COPY" }
effectsEnvironment.isLessonCue = true
emitObjective()
last("objective", "Tip", "Fuel the Generator", nil)
expect(#delayed == 0, "A new lesson after the gap is not a finished step")
-- Leaving a lesson card without finishing it (a raid pauses it) is not a done mark.
soundCount = #sounds
effectsEnvironment.cue = nil
effectsEnvironment.isLessonCue = false
emitObjective()
expect(#sounds == soundCount and #delayed == 0, "A paused lesson is not finished")
-- Coming back from that pause with the lesson already done doesn't pop its card again.
count = #published
effectsEnvironment.cue = { id = "LessonFuelGenerator", instruction = "LEGACY COPY" }
effectsEnvironment.isLessonCue = true
effectsEnvironment.lessons = { stored = 2, completedCueId = "LessonStoreOre", payoffPending = true }
emitObjective()
expect(#published == count, "A held lesson card must not pop again before its payoff")
effectsEnvironment.cue = nil
effectsEnvironment.isLessonCue = false
effectsEnvironment.lessons = { stored = 2, completedCueId = "LessonFuelGenerator", payoffPending = false }
emitObjective()
expect(#published == count and #delayed == 0, "Its payoff follows without a second done mark")
-- A returning player's opening cards take their slot without the centre pop; lessons still pop.
effectsEnvironment.fullGuidance = false
effectsEnvironment.cue = { id = "BraceletMineCoal", instruction = "LEGACY COPY" }
emitObjective()
expect(published[#published].spotlight == false, "A returning player's opening card must not pop")
effectsEnvironment.cue = { id = "LessonOxygenCapacity", instruction = "LEGACY COPY" }
effectsEnvironment.isLessonCue = true
emitObjective()
-- Leaving an opening step for a later one still marks it done first.
runDelayed()
last("objective", "Tip", "Craft Oxygen Capacity", nil)
expect(published[#published].spotlight == true, "Lessons pop for returning players too")
effectsEnvironment.cue = nil
effectsEnvironment.isLessonCue = false
effectsEnvironment.fullGuidance = true
emitObjective()
local timerThread: thread? = nil
local completionVisible, completionPending = true, true
local timerEnvironment: any = setmetatable({
	completionActuallyVisible = true,
	TUTORIAL = { COMPLETION_TOAST_SECONDS = completionSeconds },
	React = {
		useEffect = function(callback: () -> () -> ()): ()
			callback()
		end,
	},
	noop = function(): () end,
	setCompletionToastVisible = function(value: boolean): ()
		completionVisible = value
	end,
	setCompletionPresentationPending = function(value: boolean): ()
		completionPending = value
	end,
	task = {
		delay = function(seconds: number, callback: () -> ()): thread
			expect(seconds == completionSeconds, "Hidden completion must retain its own configured timer")
			timerThread = coroutine.create(callback)
			return timerThread :: thread
		end,
		cancel = coroutine.close,
	},
}, { __index = getfenv() })
local startCompletionTimer = assert(loadstring(completionTimerSource, "Hidden completion timer"))
setfenv(startCompletionTimer, timerEnvironment)
startCompletionTimer()
expect(
	timerThread ~= nil and completionVisible and completionPending,
	"Hidden completion presentation must keep running its timer"
)
assert(coroutine.resume(timerThread :: thread))
expect(
	not completionVisible and not completionPending,
	"Hidden completion timer must release visibility and sequence-pending flags"
)
print("PASS notification Foundation source hooks, map lifecycle, raid updates, training, and adaptive objective")
