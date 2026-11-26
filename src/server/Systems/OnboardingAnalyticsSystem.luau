--!strict

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local OnboardingAnalyticsRules = require(ReplicatedStorage.Shared.Modules.OnboardingAnalyticsRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local DevRun = require(ServerScriptService.ServerShared.DevPanel.DevRun)
local RunState = require(script.Parent.RunState)

type StepDefinition = {
	step: number,
	name: string,
}

type PlayerAnalyticsState = {
	runId: string,
	firstTime: boolean,
	inputClass: string,
	maximumHintTier: number,
	fallbackUsed: boolean,
	recoveryUsed: boolean,
	lastClientEventAt: number,
	lastCueRevision: number,
	onboardingAchieved: { [string]: boolean },
	onboardingLogged: { [number]: boolean },
	openingLogged: { [number]: boolean },
	observations: OnboardingAnalyticsRules.State,
}

type ExitReason = "Completed" | "Skipped" | "Disconnected" | "RunEnded"

local OnboardingAnalyticsSystem = {
	Priority = 11,
}

local CONFIG = GameConfig.ONBOARDING_ANALYTICS
local ONBOARDING_STEPS: { [string]: StepDefinition } = CONFIG.ONBOARDING_STEPS
local OPENING_STEPS: { [string]: StepDefinition } = CONFIG.OPENING_STEPS
local CUSTOM_FIELD_KEYS = table.freeze({
	Enum.AnalyticsCustomFieldKeys.CustomField01.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField02.Name,
	Enum.AnalyticsCustomFieldKeys.CustomField03.Name,
})
-- Slot meaning is stable within each event family. Numeric metrics belong in
-- the event value; custom fields contain bounded categories for breakdowns.
local COMBAT_FIELD_LAYOUT = table.freeze({ "outcome", "attempt", "participation" })
local CUSTOM_FIELD_LAYOUTS = table.freeze({
	[CONFIG.ACTION_EVENT_NAME] = { "action", "item", "source" },
	[CONFIG.FIRST_HIT_TIMING_EVENT_NAME] = { "attempt", "input", "cohort" },
	[CONFIG.COMBAT_SUMMARY_EVENT_NAME] = COMBAT_FIELD_LAYOUT,
	[CONFIG.COMBAT_KILLS_EVENT_NAME] = COMBAT_FIELD_LAYOUT,
	[CONFIG.COMBAT_DAMAGE_EVENT_NAME] = COMBAT_FIELD_LAYOUT,
	[CONFIG.COMBAT_DURATION_EVENT_NAME] = COMBAT_FIELD_LAYOUT,
	[CONFIG.CUSTOM_CONTEXT_EVENT_NAME] = { "fallback", "recovery", "outcome" },
	[CONFIG.HINT_EVENT_NAME] = { "cue", "reason", "input" },
})
local ORDERED_ONBOARDING_STEPS: { { id: string, definition: StepDefinition } } = {}
for id, definition in ONBOARDING_STEPS do
	table.insert(ORDERED_ONBOARDING_STEPS, { id = id, definition = definition })
end
table.sort(ORDERED_ONBOARDING_STEPS, function(a, b): boolean
	return a.definition.step < b.definition.step
end)
local playerStates: { [Player]: PlayerAnalyticsState } = {}
local fallbackRunId = if game.JobId ~= "" then game.JobId else "StudioRun"
local activeEncounterStartedAt: number? = nil
local ONBOARDING_BY_OPENING = table.freeze({
	RunStarted = "JoinedExpedition",
	PowerRestored = "RestoredPower",
	FirstContactStarted = "FirstContactStarted",
	FirstContactCompleted = "CompletedFirstContact",
})

local function isFinite(value: number): boolean
	return value == value and value > -math.huge and value < math.huge
end

local function getRunId(player: Player): string
	local value = player:GetAttribute("ActiveRunId")
	return if type(value) == "string" and value ~= "" then value else fallbackRunId
end

local function isFirstTimePlayer(player: Player): boolean
	local data = PlayerDataService.GetProfileData(player)
	if data == nil then
		return false
	end
	local tutorial = data.Tutorial
	return tutorial.FirstContactComplete ~= true and tutorial.Status ~= "Completed" and tutorial.Status ~= "Skipped"
end

local function ensureState(player: Player): PlayerAnalyticsState
	local runId = getRunId(player)
	local state = playerStates[player]
	if state ~= nil and state.runId == runId then
		return state
	end
	state = {
		runId = runId,
		firstTime = isFirstTimePlayer(player),
		inputClass = "Unknown",
		maximumHintTier = 0,
		fallbackUsed = false,
		recoveryUsed = false,
		lastClientEventAt = -math.huge,
		lastCueRevision = 0,
		onboardingAchieved = {},
		onboardingLogged = {},
		openingLogged = {},
		observations = OnboardingAnalyticsRules.New(),
	}
	if activeEncounterStartedAt ~= nil then
		OnboardingAnalyticsRules.BeginEncounter(state.observations, activeEncounterStartedAt)
	end
	playerStates[player] = state
	return state
end

local function countFirstTimeParticipants(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) and ensureState(player).firstTime then
			count += 1
		end
	end
	return count
end

local function getFunnelFields(player: Player, state: PlayerAnalyticsState): { [string]: string }
	local partySize = math.max(1, RunState.GetParticipantCount())
	-- Funnel slots: input, party size/new-player count, cohort/version/variant.
	return {
		[CUSTOM_FIELD_KEYS[1]] = state.inputClass,
		[CUSTOM_FIELD_KEYS[2]] = `{partySize}:{countFirstTimeParticipants()}`,
		[CUSTOM_FIELD_KEYS[3]] = `{if state.firstTime then "New" else "Returning"}:v{CONFIG.OPENING_VERSION}:{CONFIG.VARIANT}`,
	}
end

local function canSend(player: Player): boolean
	-- A dev run sends no analytics (docs/specs/dev-panel.md).
	return not RunService:IsStudio() and not DevRun.IsActive() and player.Parent == Players
end

local function logOnboardingStep(player: Player, state: PlayerAnalyticsState, definition: StepDefinition)
	if not canSend(player) then
		return
	end
	local ok, failure = pcall(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(
			player,
			definition.step,
			definition.name,
			getFunnelFields(player, state)
		)
	end)
	if not ok then
		warn(`[OnboardingAnalyticsSystem] Onboarding step {definition.name} failed: {failure}`)
	end
end

local function logOpeningStep(player: Player, state: PlayerAnalyticsState, definition: StepDefinition)
	if not canSend(player) then
		return
	end
	local ok, failure = pcall(function()
		AnalyticsService:LogFunnelStepEvent(
			player,
			CONFIG.RECURRING_FUNNEL_NAME,
			state.runId,
			definition.step,
			definition.name,
			getFunnelFields(player, state)
		)
	end)
	if not ok then
		warn(`[OnboardingAnalyticsSystem] Opening step {definition.name} failed: {failure}`)
	end
end

local function logContextEvent(
	player: Player,
	eventName: string,
	value: number,
	fields: { [string]: string | number | boolean }
)
	if not canSend(player) then
		return
	end
	local layout = (CUSTOM_FIELD_LAYOUTS :: { [string]: { string } })[eventName]
	assert(layout ~= nil, `[OnboardingAnalyticsSystem] Missing custom-field layout for {eventName}`)
	local wireFields: { [string]: string } = {}
	for index, name in layout do
		local value = fields[name]
		wireFields[CUSTOM_FIELD_KEYS[index]] = if value == nil then "" else tostring(value)
	end
	local ok, failure = pcall(function()
		AnalyticsService:LogCustomEvent(player, eventName, value, wireFields)
	end)
	if not ok then
		warn(`[OnboardingAnalyticsSystem] Context event {eventName} failed: {failure}`)
	end
end

local function refreshOutcomeFlags(player: Player, state: PlayerAnalyticsState)
	state.fallbackUsed = state.fallbackUsed or player:GetAttribute("OpeningPickaxeFallback") == true
	state.recoveryUsed = state.recoveryUsed or player:GetAttribute("OpeningRecoveryUsed") == true
end

local function recoveryContext(state: PlayerAnalyticsState): string
	return if state.recoveryUsed then "RefuelingRecovery" else "None"
end

local function flushOnboardingSteps(player: Player, state: PlayerAnalyticsState)
	if not state.firstTime then
		return
	end
	-- This system owns only some steps of the shared funnel (the numbers have gaps), so
	-- it walks its own steps in order and stops at the first one not yet achieved.
	for _, entry in ORDERED_ONBOARDING_STEPS do
		local stepIndex = entry.definition.step
		if state.onboardingLogged[stepIndex] then
			continue
		end
		if not state.onboardingAchieved[entry.id] then
			break
		end
		state.onboardingLogged[stepIndex] = true
		logOnboardingStep(player, state, entry.definition)
	end
end

function OnboardingAnalyticsSystem.RecordOnboardingMilestone(player: Player, milestoneId: string): boolean
	-- Optional actions must not enter an ordered funnel: a later crew milestone
	-- cannot establish that this player crafted, hit an enemy, or interacted.
	if milestoneId == "FirstEnemyHit" or milestoneId == "FirstCraft" then
		return false
	elseif milestoneId == "FirstMeaningfulInteraction" then
		if player.Parent ~= Players or not RunState.IsParticipant(player) then
			return false
		end
		local state = ensureState(player)
		if not OnboardingAnalyticsRules.RecordOnce(state.observations, "FirstMeaningfulInteraction") then
			return false
		end
		logContextEvent(player, CONFIG.ACTION_EVENT_NAME, 1, {
			action = "Interaction",
			item = "",
			source = "AcceptedServerAction",
		})
		return true
	end
	local definition = ONBOARDING_STEPS[milestoneId]
	if definition == nil or player.Parent ~= Players or not RunState.IsParticipant(player) then
		return false
	end
	local state = ensureState(player)
	if state.onboardingAchieved[milestoneId] then
		return false
	end
	state.onboardingAchieved[milestoneId] = true
	refreshOutcomeFlags(player, state)
	flushOnboardingSteps(player, state)
	return true
end

function OnboardingAnalyticsSystem.RecordOpeningMilestoneForPlayer(player: Player, milestoneId: string): boolean
	local definition = OPENING_STEPS[milestoneId]
	if definition == nil or player.Parent ~= Players or not RunState.IsParticipant(player) then
		return false
	end
	local state = ensureState(player)
	if state.openingLogged[definition.step] then
		return false
	end
	state.openingLogged[definition.step] = true
	local onboardingId = (ONBOARDING_BY_OPENING :: { [string]: string })[milestoneId]
	if onboardingId ~= nil then
		OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, onboardingId)
	end
	refreshOutcomeFlags(player, state)
	logOpeningStep(player, state, definition)
	if milestoneId == "FirstContactCompleted" then
		logContextEvent(player, CONFIG.CUSTOM_CONTEXT_EVENT_NAME, 1, {
			fallback = state.fallbackUsed,
			recovery = recoveryContext(state),
			outcome = `Completed:v{CONFIG.OPENING_VERSION}:{CONFIG.VARIANT}`,
		})
	end
	return true
end

function OnboardingAnalyticsSystem.RecordOpeningMilestone(milestoneId: string): number
	if OPENING_STEPS[milestoneId] == nil then
		return 0
	end
	local recorded = 0
	for _, player in Players:GetPlayers() do
		if OnboardingAnalyticsSystem.RecordOpeningMilestoneForPlayer(player, milestoneId) then
			recorded += 1
		end
	end
	return recorded
end

function OnboardingAnalyticsSystem.RecordCraft(player: Player, recipeId: string): boolean
	if
		player.Parent ~= Players
		or not RunState.IsParticipant(player)
		or GameConfig.CRAFTING.RECIPES[recipeId] == nil
	then
		return false
	end
	local state = ensureState(player)
	if not OnboardingAnalyticsRules.RecordCraft(state.observations, recipeId) then
		return false
	end
	logContextEvent(player, CONFIG.ACTION_EVENT_NAME, 1, { action = "Craft", item = recipeId, source = "OwnCraft" })
	return true
end

function OnboardingAnalyticsSystem.RecordWeaponAcquisition(player: Player, source: string, itemType: string): boolean
	local definition = (GameConfig.GROUND_TOOLS :: { [string]: any })[itemType]
	if
		player.Parent ~= Players
		or not RunState.IsParticipant(player)
		or definition == nil
		or definition.isWeapon ~= true
	then
		return false
	end
	local state = ensureState(player)
	if not OnboardingAnalyticsRules.RecordWeapon(state.observations, source, itemType) then
		return false
	end
	state.fallbackUsed = state.fallbackUsed or source == "Fallback"
	logContextEvent(
		player,
		CONFIG.ACTION_EVENT_NAME,
		1,
		{ action = "WeaponAcquired", item = itemType, source = source }
	)
	return true
end

function OnboardingAnalyticsSystem.BeginActiveFirstContact(): boolean
	if activeEncounterStartedAt ~= nil then
		return false
	end
	local now = os.clock()
	activeEncounterStartedAt = now
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) then
			OnboardingAnalyticsRules.BeginEncounter(ensureState(player).observations, now)
		end
	end
	return true
end

function OnboardingAnalyticsSystem.RecordCombatAction(
	player: Player,
	actionId: string,
	damage: number?,
	sourceId: string?
): boolean
	if
		player.Parent ~= Players
		or not RunState.IsParticipant(player)
		or not OnboardingAnalyticsRules.IsFirstContactSource(sourceId)
	then
		return false
	end
	local state = ensureState(player)
	local accepted, firstHitSeconds =
		OnboardingAnalyticsRules.RecordCombat(state.observations, actionId, damage or 0, os.clock())
	if firstHitSeconds ~= nil then
		logContextEvent(player, CONFIG.FIRST_HIT_TIMING_EVENT_NAME, firstHitSeconds, {
			attempt = if state.observations.attempt == 1 then "Initial" else "Retry",
			input = state.inputClass,
			cohort = if state.firstTime then "New" else "Returning",
		})
	end
	return accepted
end

local function finishParticipation(player: Player, state: PlayerAnalyticsState, outcome: string)
	local summary = OnboardingAnalyticsRules.FinishEncounter(state.observations, os.clock())
	if summary == nil then
		return
	end
	local fields: { [string]: boolean | number | string } = {
		outcome = outcome,
		attempt = if summary.attempt == 1 then "Initial" else "Retry",
		participation = if summary.hits > 0 then "Hit" else "NoHit",
	}
	logContextEvent(player, CONFIG.COMBAT_SUMMARY_EVENT_NAME, summary.hits, fields)
	logContextEvent(player, CONFIG.COMBAT_KILLS_EVENT_NAME, summary.kills, fields)
	logContextEvent(player, CONFIG.COMBAT_DAMAGE_EVENT_NAME, summary.damage, fields)
	logContextEvent(player, CONFIG.COMBAT_DURATION_EVENT_NAME, summary.durationSeconds, fields)
end

function OnboardingAnalyticsSystem.RecordClientCue(
	player: Player,
	cueId: string,
	cueRevision: number,
	reason: string,
	inputClass: string,
	hintTier: number
): boolean
	if
		player.Parent ~= Players
		or not RunState.IsParticipant(player)
		or CONFIG.CUE_IDS[cueId] ~= true
		or CONFIG.CUE_REASONS[reason] ~= true
		or (inputClass ~= "Touch" and inputClass ~= "KeyboardMouse" and inputClass ~= "Gamepad")
		or not isFinite(cueRevision)
		or cueRevision <= 0
		or cueRevision % 1 ~= 0
		or not isFinite(hintTier)
		or hintTier < 0
		or hintTier > 4
		or hintTier % 1 ~= 0
	then
		return false
	end
	local state = ensureState(player)
	local now = os.clock()
	if cueRevision <= state.lastCueRevision or now - state.lastClientEventAt < CONFIG.CLIENT_EVENT_COOLDOWN_SECONDS then
		return false
	end
	state.lastCueRevision = cueRevision
	state.lastClientEventAt = now
	state.inputClass = inputClass
	state.maximumHintTier = math.max(state.maximumHintTier, hintTier)
	logContextEvent(player, CONFIG.HINT_EVENT_NAME, hintTier, {
		cue = cueId,
		reason = reason,
		input = inputClass,
	})
	return true
end

-- Compatibility surface for the already-published V2 callers. These wrappers
-- observe accepted events; they never authorize or order gameplay.
function OnboardingAnalyticsSystem.StartAttempt(
	player: Player,
	_activeMission: number,
	_completedMask: number?
): boolean
	return OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "JoinedExpedition")
end

function OnboardingAnalyticsSystem.RecordMissionCompleted(player: Player, missionId: string): boolean
	if missionId == "RestoreShieldPower" then
		return OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "RestoredPower")
	elseif missionId == "PrepareFirstContact" then
		return false
	elseif missionId == "SurviveFirstContact" then
		return OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "CompletedFirstContact")
	end
	return false
end

function OnboardingAnalyticsSystem.RecordMilestone(player: Player, milestone: string): boolean
	if milestone == "WeaponCollected" then
		-- A collection alone does not identify its creator or acquisition source.
		return false
	end
	local mapped = CONFIG.MILESTONE_ALIASES[milestone]
	if type(mapped) == "string" then
		return OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, mapped)
	elseif milestone == "FirstDeath" then
		local state = ensureState(player)
		refreshOutcomeFlags(player, state)
		logContextEvent(player, CONFIG.CUSTOM_CONTEXT_EVENT_NAME, 0, {
			fallback = state.fallbackUsed,
			recovery = recoveryContext(state),
			outcome = "Death",
		})
		return true
	end
	return false
end

function OnboardingAnalyticsSystem.RecordSharedMilestone(milestone: string): number
	local recorded = 0
	for _, player in Players:GetPlayers() do
		if OnboardingAnalyticsSystem.RecordMilestone(player, milestone) then
			recorded += 1
		end
	end
	return recorded
end

function OnboardingAnalyticsSystem.RecordDeath(player: Player)
	OnboardingAnalyticsSystem.RecordMilestone(player, "FirstDeath")
end

function OnboardingAnalyticsSystem.RecordExit(player: Player, reason: ExitReason): boolean
	local state = playerStates[player]
	if state == nil then
		return false
	end
	refreshOutcomeFlags(player, state)
	finishParticipation(player, state, reason)
	logContextEvent(player, CONFIG.CUSTOM_CONTEXT_EVENT_NAME, state.maximumHintTier, {
		outcome = reason,
		fallback = state.fallbackUsed,
		recovery = recoveryContext(state),
	})
	return true
end

function OnboardingAnalyticsSystem.BeginFirstContactCohort(_warningAt: number, _partySize: number): boolean
	-- RunOpeningSystem owns phase milestones; warnings are not combat start.
	return false
end

function OnboardingAnalyticsSystem.ResolveFirstContact(outcome: "Cleared" | "Aborted" | "RunEnded")
	activeEncounterStartedAt = nil
	for _, player in Players:GetPlayers() do
		local state = playerStates[player]
		if state ~= nil then
			finishParticipation(player, state, outcome)
		end
	end
end

local function validateStepMap(name: string, definitions: { [string]: StepDefinition })
	local seenSteps: { [number]: boolean } = {}
	for id, definition in definitions do
		if
			type(id) ~= "string"
			or id == ""
			or type(definition.step) ~= "number"
			or definition.step < 1
			or definition.step % 1 ~= 0
			or seenSteps[definition.step]
			or type(definition.name) ~= "string"
			or definition.name == ""
		then
			error(`[OnboardingAnalyticsSystem] {name} must use unique positive steps and non-empty names`, 2)
		end
		seenSteps[definition.step] = true
	end
end

function OnboardingAnalyticsSystem.Init()
	validateStepMap("ONBOARDING_STEPS", ONBOARDING_STEPS)
	validateStepMap("OPENING_STEPS", OPENING_STEPS)
	if CONFIG.OPENING_VERSION ~= GameConfig.RUN_OPENING.VERSION then
		error("[OnboardingAnalyticsSystem] Analytics and run-opening versions must match", 2)
	end

	FoundationNetwork.Packets.GuidanceCueTelemetry.listen(function(data: any, player: Player?)
		if player == nil then
			return
		end
		OnboardingAnalyticsSystem.RecordClientCue(
			player,
			data.cueId,
			data.cueRevision,
			data.reason,
			data.inputClass,
			data.maxHintTier
		)
	end)

	-- With the starter bracelet granted on arrival, step 9 "Bracelet Equipped" means the
	-- first time the player holds it (it used to fire when the crafted bracelet appeared).
	if GameConfig.BRACELET_ONBOARDING.GRANT_ON_ARRIVAL then
		local function watchEquip(player: Player)
			player:GetAttributeChangedSignal("EquippedItemType"):Connect(function()
				local itemType = player:GetAttribute("EquippedItemType")
				if type(itemType) == "string" and UpgradeCatalog.IsStorageItem(itemType) then
					OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "CraftedBracelet")
				end
			end)
		end
		Players.PlayerAdded:Connect(watchEquip)
		for _, player in Players:GetPlayers() do
			watchEquip(player)
		end
	end

	Players.PlayerRemoving:Connect(function(player)
		OnboardingAnalyticsSystem.RecordExit(player, "Disconnected")
		playerStates[player] = nil
	end)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			for _, player in Players:GetPlayers() do
				if RunState.IsParticipant(player) then
					ensureState(player)
				end
			end
		elseif state == "Won" or state == "Lost" then
			OnboardingAnalyticsSystem.ResolveFirstContact("RunEnded")
			for _, player in Players:GetPlayers() do
				if playerStates[player] ~= nil then
					OnboardingAnalyticsSystem.RecordExit(player, "RunEnded")
				end
			end
		end
	end)
end

return OnboardingAnalyticsSystem
