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
effectsEnvironment.cue = { id = "RestoreEmergencyFuel", instruction = "LEGACY COPY" }
local emitObjective = assert(loadstring(objectiveEffectsSource, "Adaptive objective effects"))
setfenv(emitObjective, effectsEnvironment)
emitObjective()
last("objective", "Tip", "Carry the Alien Body to the Generator!", nil)
count = #published
emitObjective()
expect(#published == count, "Unchanged adaptive rerenders must not refresh or retype objective")
effectsEnvironment.cue = nil
effectsEnvironment.props.blocked = true
emitObjective()
expect(#published == count, "Transient UI blockers must retain the existing objective")
effectsEnvironment.props.blocked = false
emitObjective()
last("objective", "Tip", "Restore Power!", nil)
effectsEnvironment.props.phase = GameConfig.RUN_OPENING.PHASES.NORMAL_RUN
emitObjective()
expect(
	operations[#operations][1] == "Clear" and operations[#operations][2] == "objective",
	"No objective must clear its key"
)
local legacyEnvironment: any = setmetatable({
	HUDConfig = HUDConfig,
	UDim2 = UDim2,
	Vector2 = Vector2,
	MoonViews = { Notice = "Notice", CompactNotice = "CompactNotice", Icon = "Icon", Text = "Text" },
	Moon = { ASSETS = { Diamond = "Diamond", Timer = "Timer", Target = "Target", Check = "Check" } },
	Components = { MotionPanel = "MotionPanel" },
	TUTORIAL = {
		COMPLETION_REWARD_STAR_DUST = 50,
		HINTS = { OPENING_STRIP_HEIGHT_PIXELS = 40, PERSONAL_NOTICE_HEIGHT_PIXELS = 40 },
	},
	HINTS = { SUBTASK_CUE_WIDTH_SCALE = 1 },
	e = function(_kind: any, properties: any, _children: any): any
		return properties
	end,
	openingStripTop = function(): number
		return 0
	end,
	personalNoticeTop = function(): number
		return 0
	end,
	cueMaxWidth = function(): number
		return 300
	end,
}, { __index = getfenv() })
local loadLegacy = assert(loadstring(legacyComponentSource, "Legacy notification components"))
setfenv(loadLegacy, legacyEnvironment)
local legacyComponents = loadLegacy()
for _, renderComponent in legacyComponents do
	local rendered = renderComponent({
		visible = true,
		confirmed = true,
		bonusGranted = true,
		viewportSize = Vector2.new(800, 600),
		desktopScale = 1,
		topOffset = 0,
		text = "LEGACY NOTICE",
	})
	expect(
		rendered.visible == false,
		"Legacy notification component must hide its child despite active parent bookkeeping"
	)
end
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
