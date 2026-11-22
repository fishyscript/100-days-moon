--!strict

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local TutorialRules = require(ReplicatedStorage.Shared.Modules.TutorialRules)
local UpgradeCatalog = require(ReplicatedStorage.Shared.Modules.UpgradeCatalog)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local DevRun = require(ServerScriptService.ServerShared.DevPanel.DevRun)
local OnboardingAnalyticsSystem = require(script.Parent.OnboardingAnalyticsSystem)
local RunState = require(script.Parent.RunState)

type TutorialRecord = {
	Version: number,
	Status: string,
	CompletedMask: number,
	ObservedMask: number,
	FirstContactComplete: boolean,
	RewardState: string,
}

local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local LESSONS = TUTORIAL.DAY_ONE_LESSONS
local SKIP = TUTORIAL.SKIP
local Packets = FoundationNetwork.Packets
local TutorialStatus = FoundationNetwork.TutorialStatus
local TutorialCommandAction = FoundationNetwork.TutorialCommandAction
local TutorialEntryMode = FoundationNetwork.TutorialEntryMode
local TutorialRewardState = FoundationNetwork.TutorialRewardState
local ORE_TRACKED_NODE_ID_ATTRIBUTE = TUTORIAL.ORE_TRACKED_NODE_ID_ATTRIBUTE_NAME
local ORE_LAYERS_COMPLETED_ATTRIBUTE = TUTORIAL.ORE_LAYERS_COMPLETED_ATTRIBUTE_NAME
local ORE_LAYERS_REQUIRED_ATTRIBUTE = TUTORIAL.ORE_LAYERS_REQUIRED_ATTRIBUTE_NAME

local TutorialProgressSystem = {
	Priority = 12,
}

local revisions: { [Player]: number } = {}
local replayMasks: { [Player]: number } = {}
local clientReady: { [Player]: boolean } = {}
local lastCommandAt: { [Player]: number } = {}
local lastSyncAt: { [Player]: number } = {}
local lastSkipAt: { [Player]: number } = {}
local reconcilingReward: { [Player]: boolean } = {}
local criticalSaveMarker: { [Player]: string } = {}
local criticalSaveVerified: { [Player]: boolean } = {}
local criticalSaveFailureLogged: { [Player]: boolean } = {}
local progressSaveMarker: { [Player]: string } = {}
local pendingRewardEconomyEvent: { [Player]: boolean } = {}
type ExitReason = "Completed" | "Skipped"
local pendingOnboardingExitReason: { [Player]: ExitReason } = {}
local pendingCompletionPresentation: { [Player]: boolean } = {}
local completionBonusGranted: { [Player]: boolean } = {}
local completionEvents: { [Player]: number } = {}
local pendingSharedActions: { [Player]: { [string]: boolean } } = {}
local stepEvents: { [Player]: number } = {}
local completedSteps: { [Player]: number } = {}
local stepDetails: { [Player]: string } = {}
local oreNodeProgress: { [Player]: TutorialRules.OreNodeProgress } = {}
-- Runs started before this one, by user id, once this server's run has been counted for them.
-- One server holds one run, so a rejoin keeps its entry and isn't counted twice.
local priorRunsByUserId: { [number]: number } = {}
local initialized = false

local function syncOreNodeProgress(player: Player, progress: TutorialRules.OreNodeProgress?)
	if player.Parent ~= Players then
		return
	end
	player:SetAttribute(ORE_TRACKED_NODE_ID_ATTRIBUTE, if progress ~= nil then progress.nodeId else "")
	player:SetAttribute(ORE_LAYERS_COMPLETED_ATTRIBUTE, if progress ~= nil then progress.layersCompleted else 0)
	player:SetAttribute(ORE_LAYERS_REQUIRED_ATTRIBUTE, if progress ~= nil then progress.layersRequired else 0)
end

local function clearOreNodeProgress(player: Player)
	oreNodeProgress[player] = nil
	syncOreNodeProgress(player, nil)
end

local function nextRevision(player: Player): number
	local revision = ((revisions[player] or 0) + 1) % 65536
	revisions[player] = revision
	return revision
end

local function firstIncompleteStep(mask: number): number
	return TutorialRules.FirstIncompleteStep(mask)
end

local function statusValue(status: string): number
	if status == "Completed" then
		return TutorialStatus.Completed
	elseif status == "Skipped" then
		return TutorialStatus.Skipped
	elseif status == "Active" then
		return TutorialStatus.Active
	end
	return TutorialStatus.Unavailable
end

local function rewardStateValue(rewardState: string): number
	if rewardState == "Granted" then
		return TutorialRewardState.Granted
	elseif rewardState == "Forfeited" then
		return TutorialRewardState.Forfeited
	end
	return TutorialRewardState.Eligible
end

local function getTutorial(player: Player): TutorialRecord?
	local data = PlayerDataService.GetProfileData(player)
	return if data then data.Tutorial :: TutorialRecord else nil
end

local function getEntryMode(player: Player): number
	if replayMasks[player] ~= nil then
		return TutorialEntryMode.None
	end
	local tutorial = getTutorial(player)
	if tutorial == nil or tutorial.Status == "Completed" or tutorial.Status == "Skipped" then
		return TutorialEntryMode.None
	end
	return TutorialEntryMode.Automatic
end

local function getActiveStep(player: Player): number
	if criticalSaveMarker[player] ~= nil then
		return 0
	end
	local replayMask = replayMasks[player]
	if replayMask ~= nil then
		return firstIncompleteStep(replayMask)
	end
	local tutorial = getTutorial(player)
	if tutorial == nil or tutorial.Status ~= "Active" then
		return 0
	end
	return firstIncompleteStep(tutorial.CompletedMask)
end

local function objectiveIndexForBit(bit: number): number
	for index, objective in TUTORIAL.OBJECTIVES do
		if objective.bit == bit then
			return index
		end
	end
	return 0
end

local function stepCompletionCopy(actionId: string, evidence: any?): string
	if actionId == "CollectCraftedWeapon" and type(evidence) == "table" then
		local recipeId = evidence.recipeId
		local recipe = if type(recipeId) == "string" then GameConfig.CRAFTING.RECIPES[recipeId] else nil
		if type(recipe) == "table" and type(recipe.displayName) == "string" then
			return `WEAPON SECURED // {string.upper(recipe.displayName)}`
		end
	end
	local copies = {
		UpgradeGenerator = "SHIELD POWER RESTORED",
		CollectCraftedWeapon = "WEAPON SECURED",
		ClearFirstRaid = "HOSTILE CONTACT CONFIRMED",
	}
	return copies[actionId] or "OBJECTIVE CONFIRMED"
end

local function markStepPresentation(player: Player, actionId: string, bit: number, evidence: any?)
	stepEvents[player] = ((stepEvents[player] or 0) + 1) % 65536
	completedSteps[player] = objectiveIndexForBit(bit)
	stepDetails[player] = stepCompletionCopy(actionId, evidence)
end

local function publish(player: Player)
	if player.Parent ~= Players then
		return
	end
	local tutorial = getTutorial(player)
	local replayMask = replayMasks[player]
	local savingCriticalState = criticalSaveMarker[player] ~= nil
	local mask = replayMask or (if tutorial then tutorial.CompletedMask else 0)
	local activeStep = getActiveStep(player)
	local status = if replayMask ~= nil
		then TutorialStatus.Active
		else if savingCriticalState
				and tutorial ~= nil
				and tutorial.Status == "Completed"
			then TutorialStatus.Active
			else if savingCriticalState
				then TutorialStatus.Unavailable
				else if tutorial then statusValue(tutorial.Status) else TutorialStatus.Unavailable
	-- The old recipe-lock attribute stays empty for rolling client compatibility.
	player:SetAttribute(TUTORIAL.CRAFTING_RECIPE_LOCK_ATTRIBUTE_NAME, "")
	-- Unset until the profile is ready, so the client can tell "not loaded" from "nothing seen".
	player:SetAttribute(TUTORIAL.CLIENT_OBSERVED_MASK_ATTRIBUTE_NAME, if tutorial then tutorial.ObservedMask else nil)
	local priorRuns = priorRunsByUserId[player.UserId]
	player:SetAttribute(
		TUTORIAL.CLIENT_FULL_GUIDANCE_ATTRIBUTE_NAME,
		if priorRuns ~= nil then TutorialRules.IsFullGuidance(priorRuns) else nil
	)
	player:SetAttribute(
		TUTORIAL.CLIENT_FIRST_CONTACT_COMPLETE_ATTRIBUTE_NAME,
		tutorial ~= nil and tutorial.FirstContactComplete
	)
	-- From the saved record, not `status`, which reads Unavailable while a critical save runs.
	player:SetAttribute(SKIP.SKIPPED_ATTRIBUTE_NAME, if tutorial then tutorial.Status == "Skipped" else nil)
	player:SetAttribute(
		SKIP.REWARD_ELIGIBLE_ATTRIBUTE_NAME,
		if tutorial then tutorial.RewardState == "Eligible" and not tutorial.FirstContactComplete else nil
	)
	Packets.TutorialSnapshot.sendTo({
		revision = nextRevision(player),
		completionEvent = completionEvents[player] or 0,
		stepEvent = stepEvents[player] or 0,
		completedStep = completedSteps[player] or 0,
		stepDetail = stepDetails[player] or "",
		status = status,
		version = TUTORIAL.VERSION,
		entryMode = getEntryMode(player),
		activeStep = activeStep,
		completedMask = mask,
		replaying = replayMask ~= nil,
		rewardState = if tutorial then rewardStateValue(tutorial.RewardState) else TutorialRewardState.Eligible,
		bonusGranted = not savingCriticalState and completionBonusGranted[player] == true,
		canSkip = false,
		canReplay = false,
		saving = savingCriticalState,
	}, player)
end

local function logSaveRetry(player: Player, marker: string)
	if RunService:IsStudio() then
		return
	end
	pcall(function()
		-- Roblox keeps only the CustomField01-03 keys (Enum.AnalyticsCustomFieldKeys names).
		AnalyticsService:LogCustomEvent(player, "TutorialSaveRetry", 1, { CustomField01 = marker })
	end)
end

local function requireCriticalSave(player: Player, marker: string)
	if criticalSaveVerified[player] or criticalSaveMarker[player] ~= nil then
		return
	end
	criticalSaveMarker[player] = marker
	criticalSaveFailureLogged[player] = nil
	task.defer(function()
		while player.Parent == Players and PlayerDataService.IsReady(player) and criticalSaveMarker[player] == marker do
			if PlayerDataService.SaveAndConfirm(player, marker) then
				if criticalSaveMarker[player] ~= marker then
					-- A skip replaced this save while it ran; the skip's save owns the state now.
					return
				end
				criticalSaveMarker[player] = nil
				criticalSaveVerified[player] = true
				criticalSaveFailureLogged[player] = nil
				if pendingCompletionPresentation[player] then
					pendingCompletionPresentation[player] = nil
					completionEvents[player] = ((completionEvents[player] or 0) + 1) % 65536
				end

				if pendingRewardEconomyEvent[player] then
					pendingRewardEconomyEvent[player] = nil
				end

				local onboardingExitReason: ExitReason? = pendingOnboardingExitReason[player]
				if onboardingExitReason ~= nil then
					pendingOnboardingExitReason[player] = nil
					OnboardingAnalyticsSystem.RecordExit(player, onboardingExitReason)
				end

				publish(player)
				return
			end
			if not criticalSaveFailureLogged[player] then
				criticalSaveFailureLogged[player] = true
				logSaveRetry(player, marker)
			end
			task.wait(TUTORIAL.CRITICAL_SAVE_RETRY_SECONDS)
		end
	end)
end

local function queueProgressSave(player: Player, mask: number)
	local marker = `TutorialMask:{mask}`
	progressSaveMarker[player] = marker
	task.defer(function()
		local failureLogged = false
		while player.Parent == Players and PlayerDataService.IsReady(player) and progressSaveMarker[player] == marker do
			if PlayerDataService.SaveAndConfirm(player, marker) then
				if progressSaveMarker[player] == marker then
					progressSaveMarker[player] = nil
				end
				return
			end
			if not failureLogged then
				failureLogged = true
				logSaveRetry(player, "TutorialProgress")
			end
			task.wait(TUTORIAL.CRITICAL_SAVE_RETRY_SECONDS)
		end
	end)
end

local function queueObservationSave(player: Player, mask: number)
	local marker = `TutorialObserved:{mask}`
	progressSaveMarker[player] = marker
	task.defer(function()
		local failureLogged = false
		while player.Parent == Players and PlayerDataService.IsReady(player) and progressSaveMarker[player] == marker do
			if PlayerDataService.SaveAndConfirm(player, marker) then
				if progressSaveMarker[player] == marker then
					progressSaveMarker[player] = nil
				end
				return
			end
			if not failureLogged then
				failureLogged = true
				logSaveRetry(player, "TutorialObservation")
			end
			task.wait(TUTORIAL.CRITICAL_SAVE_RETRY_SECONDS)
		end
	end)
end

-- Counts this run once per player for the returning-player guidance (FULL_GUIDANCE_RUNS).
local function countRunStart(player: Player, tutorial: TutorialRecord): ()
	if priorRunsByUserId[player.UserId] ~= nil then
		return
	end
	local data = PlayerDataService.GetProfileData(player)
	local saved = if data ~= nil and type(data.Stats) == "table" then data.Stats.RunsPlayed else nil
	local runsPlayed: number = if type(saved) == "number" then saved else 0
	local nextMask, prior = TutorialRules.RecordRunStarted(tutorial.ObservedMask, runsPlayed)
	-- Recorded first: the profile update below republishes and re-enters ensureStarted.
	priorRunsByUserId[player.UserId] = prior
	if nextMask == tutorial.ObservedMask then
		return
	end
	local changed = PlayerDataService.UpdateTutorial(player, function(record: TutorialRecord)
		local updatedMask = TutorialRules.RecordRunStarted(record.ObservedMask, runsPlayed)
		if updatedMask == record.ObservedMask then
			return false
		end
		record.ObservedMask = updatedMask
		return true
	end)
	if changed then
		queueObservationSave(player, nextMask)
	end
end

local function ensureStarted(player: Player): boolean
	if not clientReady[player] or not RunState.IsActive() or not RunState.IsParticipant(player) then
		return false
	end
	local tutorial = getTutorial(player)
	if tutorial == nil then
		return false
	end
	countRunStart(player, tutorial)
	if tutorial.Status == "NotStarted" then
		PlayerDataService.UpdateTutorial(player, function(record: TutorialRecord)
			record.Version = TUTORIAL.VERSION
			record.Status = "Active"
			return true
		end)
	end
	if tutorial.Status == "Active" then
		local activeStep = firstIncompleteStep(tutorial.CompletedMask)
		if activeStep > 0 then
			OnboardingAnalyticsSystem.StartAttempt(player, activeStep, tutorial.CompletedMask)
		end
	end
	publish(player)
	return tutorial.Status == "Active"
end

local function reconcileReward(player: Player)
	if reconcilingReward[player] then
		return
	end
	reconcilingReward[player] = true
	local tutorial = getTutorial(player)
	if tutorial == nil then
		reconcilingReward[player] = nil
		return
	end
	if tutorial.Status == "Skipped" then
		requireCriticalSave(player, "TutorialSkipped")
		local resolvedRewardState = TutorialRules.ResolveSkippedRewardState(tutorial.RewardState)
		if resolvedRewardState ~= tutorial.RewardState then
			PlayerDataService.UpdateTutorial(player, function(record: TutorialRecord)
				record.RewardState = resolvedRewardState
				return true
			end)
		end
	elseif tutorial.FirstContactComplete or tutorial.Status == "Completed" then
		local _, rewardGranted = PlayerDataService.ApplyFirstContactCompletion(player)
		if rewardGranted then
			pendingRewardEconomyEvent[player] = true
		end
		requireCriticalSave(player, "TutorialCompleted")
	end
	reconcilingReward[player] = nil
end

local function recordLegacyPresentationProgress(player: Player, actionId: string, evidence: any?): boolean
	local bit = TutorialRules.GetBit(actionId)
	local tutorial = getTutorial(player)
	if bit == nil or tutorial == nil or bit32.band(tutorial.CompletedMask, bit) ~= 0 then
		return false
	end
	local nextMask = bit32.bor(tutorial.CompletedMask, bit)
	local changed = PlayerDataService.UpdateTutorial(player, function(record: TutorialRecord)
		if bit32.band(record.CompletedMask, bit) ~= 0 then
			return false
		end
		record.CompletedMask = bit32.bor(record.CompletedMask, bit)
		return true
	end)
	if not changed then
		return false
	end
	markStepPresentation(player, actionId, bit, evidence)
	local completedMissionIndex = objectiveIndexForBit(bit)
	if completedMissionIndex > 0 then
		OnboardingAnalyticsSystem.RecordMissionCompleted(player, TUTORIAL.OBJECTIVES[completedMissionIndex].id)
	end
	queueProgressSave(player, nextMask)
	publish(player)
	return true
end

local function serverGeneratorLevel(): number
	-- ShieldGenerator requires this system, so read the level it replicates on its marker.
	local gameMap = Workspace:FindFirstChild(GameConfig.RAIDS.GAME_MAP_NAME)
	local marker = if gameMap ~= nil then gameMap:FindFirstChild(LESSONS.GENERATOR_MARKER_NAME) else nil
	local level = if marker ~= nil then marker:GetAttribute(LESSONS.GENERATOR_LEVEL_ATTRIBUTE_NAME) else nil
	return if type(level) == "number" then level else 0
end

-- The client says it finished the Day 1 lessons. Its word is only a request: the server saves
-- the lessons as done when its own state shows their payoffs could have happened this run.
local function completeDayOneLessons(player: Player): boolean
	if not RunState.IsActive() or not RunState.IsParticipant(player) or not PlayerDataService.IsReady(player) then
		return false
	end
	local tutorial = getTutorial(player)
	if tutorial == nil or TutorialRules.IsDayOneLessonsDone(tutorial.ObservedMask) then
		return false
	end
	local sackCapacity = player:GetAttribute(LESSONS.SACK_CAPACITY_ATTRIBUTE_NAME)
	local braceletAcquired = player:GetAttribute(GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME) == true
		or (type(sackCapacity) == "number" and sackCapacity > 0)
	local oxygenTier = player:GetAttribute(UpgradeCatalog.GetOxygenTierAttributeName())
	local rescueDone = Workspace:GetAttribute(GameConfig.RESCUE.TUTORIAL_RESCUED_ATTRIBUTE_NAME) == true
		or Workspace:GetAttribute(GameConfig.RESCUE.TUTORIAL_ID_ATTRIBUTE_NAME) == nil
	if
		not TutorialRules.CanCompleteDayOneLessons(
			braceletAcquired,
			serverGeneratorLevel(),
			if type(oxygenTier) == "number" then oxygenTier else 0,
			rescueDone
		)
	then
		return false
	end
	local nextMask = TutorialRules.RecordDayOneLessonsDone(tutorial.ObservedMask)
	local changed = PlayerDataService.UpdateTutorial(player, function(record: TutorialRecord)
		local updatedMask, recordChanged = TutorialRules.RecordDayOneLessonsDone(record.ObservedMask)
		if not recordChanged then
			return false
		end
		record.ObservedMask = updatedMask
		return true
	end)
	if not changed then
		return false
	end
	queueObservationSave(player, nextMask)
	publish(player)
	return true
end

-- The player skipped the tutorial from Settings (docs/specs/skip-tutorial.md). It is their own
-- choice and only gives up a reward, so a loaded profile is all the request needs.
local function skipTutorial(player: Player): boolean
	if not PlayerDataService.IsReady(player) then
		return false
	end
	local tutorial = getTutorial(player)
	if tutorial == nil or tutorial.Status == "Skipped" then
		return false
	end
	-- A pending "TutorialCompleted" save can never confirm against a Skipped record, so the
	-- "TutorialSkipped" save below takes its place (and its pending presentation and analytics).
	criticalSaveMarker[player] = nil
	criticalSaveVerified[player] = nil
	-- Only a player still in onboarding leaves it by skipping; a finished one has nothing to exit.
	local exitReasonBefore: ExitReason? = pendingOnboardingExitReason[player]
	if exitReasonBefore == nil and (tutorial.Status == "NotStarted" or tutorial.Status == "Active") then
		pendingOnboardingExitReason[player] = "Skipped"
	end
	if not PlayerDataService.ApplyTutorialSkip(player) then
		if exitReasonBefore == nil then
			pendingOnboardingExitReason[player] = nil
		end
		return false
	end
	requireCriticalSave(player, "TutorialSkipped")
	publish(player)
	return true
end

function TutorialProgressSystem.CompleteFirstContact(player: Player): boolean
	if player.Parent ~= Players or not PlayerDataService.IsReady(player) then
		return false
	end
	-- A dev run saves nothing, so First Contact stays unfinished (docs/specs/dev-panel.md).
	if DevRun.IsActive() then
		return false
	end
	local tutorial = getTutorial(player)
	if tutorial == nil or tutorial.FirstContactComplete then
		return false
	end

	criticalSaveVerified[player] = nil
	pendingCompletionPresentation[player] = true
	-- A skipped player already left onboarding (as "Skipped"); finishing First Contact isn't a completion.
	local skipped = tutorial.Status == "Skipped"
	local exitReasonBefore: ExitReason? = pendingOnboardingExitReason[player]
	if not skipped then
		pendingOnboardingExitReason[player] = "Completed"
	end
	completionBonusGranted[player] = false
	local changed, rewardGranted = PlayerDataService.ApplyFirstContactCompletion(player)
	if not changed then
		pendingCompletionPresentation[player] = nil
		if exitReasonBefore == nil then
			pendingOnboardingExitReason[player] = nil
		end
		return false
	end
	completionBonusGranted[player] = rewardGranted
	if rewardGranted then
		pendingRewardEconomyEvent[player] = true
	end
	markStepPresentation(player, "ClearFirstRaid", 4, nil)
	OnboardingAnalyticsSystem.RecordMissionCompleted(player, TUTORIAL.OBJECTIVES[3].id)
	-- A skipped record keeps its status, and "TutorialCompleted" would never confirm against it. Its
	-- own marker also waits for the milestone, which a skip save still in flight may not include.
	if skipped then
		criticalSaveMarker[player] = nil
		requireCriticalSave(player, "TutorialSkippedFirstContact")
	else
		requireCriticalSave(player, "TutorialCompleted")
	end
	publish(player)
	return true
end

function TutorialProgressSystem.CompleteFirstContactForUserId(userId: number, completionId: string): boolean
	if DevRun.IsActive() then
		return false
	end
	local player = Players:GetPlayerByUserId(userId)
	if player ~= nil and PlayerDataService.IsReady(player) then
		return TutorialProgressSystem.CompleteFirstContact(player)
	end
	local receipt = PlayerDataService.CreateFirstContactCompletionReceipt(completionId)
	return receipt ~= nil and PlayerDataService.MessageFirstContactCompletionAsync(userId, receipt)
end

function TutorialProgressSystem.CompleteFirstContactForConnectedParticipants(): number
	local completedCount = 0
	for _, player in Players:GetPlayers() do
		-- Run participation is the cohort boundary. Being downed or dead at the
		-- authoritative clear never removes lifetime-onboarding credit.
		if RunState.IsParticipant(player) and TutorialProgressSystem.CompleteFirstContact(player) then
			completedCount += 1
		end
	end
	return completedCount
end

function TutorialProgressSystem.RecordAcceptedAction(player: Player, actionId: string, evidence: any?): boolean
	if player.Parent ~= Players or not PlayerDataService.IsReady(player) then
		return false
	end
	-- A dev run saves no tutorial progress (docs/specs/dev-panel.md).
	if DevRun.IsActive() then
		return false
	end
	if actionId == "FirstContactComplete" or actionId == "ClearFirstRaid" then
		return TutorialProgressSystem.CompleteFirstContact(player)
	end
	if not TutorialRules.IsActionEvidenceValid(actionId, evidence) then
		return false
	end
	OnboardingAnalyticsSystem.RecordOnboardingMilestone(player, "FirstMeaningfulInteraction")

	if actionId == "BreakOreStage" then
		local previousProgress = oreNodeProgress[player]
		local nextProgress, completed = TutorialRules.AdvanceOreNodeProgress(previousProgress, evidence)
		if nextProgress ~= nil then
			oreNodeProgress[player] = nextProgress
		else
			oreNodeProgress[player] = nil
		end
		if completed then
			local layersRequired = if previousProgress ~= nil then previousProgress.layersRequired else 1
			syncOreNodeProgress(player, {
				layersCompleted = layersRequired,
				layersRequired = layersRequired,
				nodeId = evidence.nodeId,
				nextSize = "",
			})
		else
			syncOreNodeProgress(player, nextProgress)
		end
	end

	local tutorial = getTutorial(player)
	if tutorial == nil then
		return false
	end
	local nextMask, wouldChange = TutorialRules.RecordObserved(tutorial.ObservedMask, actionId, evidence)
	if not wouldChange then
		return false
	end
	local changed = PlayerDataService.UpdateTutorial(player, function(record: TutorialRecord)
		local updatedMask, recordChanged = TutorialRules.RecordObserved(record.ObservedMask, actionId, evidence)
		if not recordChanged then
			return false
		end
		record.Version = TUTORIAL.VERSION
		record.ObservedMask = updatedMask
		if record.Status == "NotStarted" then
			record.Status = "Active"
		end
		return true
	end)
	if not changed then
		return false
	end
	queueObservationSave(player, nextMask)
	publish(player)
	return true
end

-- Compatibility entrypoint for already-published authoritative systems. It
-- observes accepted gameplay and maintains the old three-bit presentation only;
-- neither result is an authorization decision.
function TutorialProgressSystem.RecordAction(player: Player, actionId: string, evidence: any?): boolean
	local observed = TutorialProgressSystem.RecordAcceptedAction(player, actionId, evidence)
	local presented = false
	if actionId ~= "ClearFirstRaid" then
		presented = recordLegacyPresentationProgress(player, actionId, evidence)
	end
	return observed or presented
end

function TutorialProgressSystem.GetActiveStep(player: Player): number
	return getActiveStep(player)
end

-- Gameplay easing for a player's first run (Oxygen's TUTORIAL_DRAIN_MULTIPLIER). A skip removes the
-- guidance only, so a skipped player keeps the easing until First Contact, like everyone else
-- (docs/specs/skip-tutorial.md).
function TutorialProgressSystem.IsTutorialActive(player: Player): boolean
	local tutorial = getTutorial(player)
	return replayMasks[player] ~= nil
		or (
			tutorial ~= nil
			and (tutorial.Status == "Active" or (tutorial.Status == "Skipped" and not tutorial.FirstContactComplete))
		)
end

function TutorialProgressSystem.GetPlayerState(player: Player): {
	activeStep: number,
	entryMode: number,
	replaying: boolean,
	status: string,
}
	local tutorial = getTutorial(player)
	local replaying = replayMasks[player] ~= nil
	return {
		activeStep = getActiveStep(player),
		entryMode = getEntryMode(player),
		replaying = replaying,
		status = if replaying then "Active" else if tutorial ~= nil then tutorial.Status else "Unavailable",
	}
end

function TutorialProgressSystem.IsCraftingRecipeAllowed(player: Player, recipeId: string): boolean
	local _ = player
	local _recipeId = recipeId
	return true
end

function TutorialProgressSystem.RecordSharedAction(actionId: string, aliveOnly: boolean?): number
	if actionId == "ClearFirstRaid" then
		local _ = aliveOnly
		return TutorialProgressSystem.CompleteFirstContactForConnectedParticipants()
	end
	local credited = 0
	if TutorialRules.GetBit(actionId) == nil then
		return credited
	end
	for _, player in Players:GetPlayers() do
		if RunState.IsParticipant(player) and (not aliveOnly or RunState.IsPlayerAliveInRun(player)) then
			if clientReady[player] then
				if TutorialProgressSystem.RecordAction(player, actionId) then
					credited += 1
				end
			else
				local pending = pendingSharedActions[player]
				if pending == nil then
					pending = {}
					pendingSharedActions[player] = pending
				end
				pending[actionId] = true
			end
		end
	end
	return credited
end

local function flushPendingSharedActions(player: Player)
	local pending = pendingSharedActions[player]
	if pending == nil then
		return
	end
	pendingSharedActions[player] = nil
	for actionId in pending do
		-- Eligibility, including alive-only raid credit, was captured when the
		-- authoritative shared event occurred. Do not re-evaluate a later state.
		TutorialProgressSystem.RecordAction(player, actionId)
	end
end

local function startReplay(player: Player): boolean
	local _ = player
	return false
end

local function startRequestedReplay(player: Player): boolean
	-- Consume the retired flag so an older lobby cannot keep replay state alive.
	player:SetAttribute("ReplayTrainingRequested", false)
	return false
end

local function endReplay(player: Player)
	if replayMasks[player] == nil then
		return
	end
	clearOreNodeProgress(player)
	replayMasks[player] = nil
	publish(player)
end

function TutorialProgressSystem.Init()
	if initialized then
		return
	end
	if TUTORIAL.CRITICAL_SAVE_RETRY_SECONDS <= 0 then
		error("Foundation tutorial critical-save retry timing must be positive")
	end
	initialized = true
	for _, player in Players:GetPlayers() do
		player:SetAttribute(TUTORIAL.CRAFTING_RECIPE_LOCK_ATTRIBUTE_NAME, "")
		player:SetAttribute(TUTORIAL.CLIENT_OBSERVED_MASK_ATTRIBUTE_NAME, nil)
		player:SetAttribute(TUTORIAL.CLIENT_FIRST_CONTACT_COMPLETE_ATTRIBUTE_NAME, false)
		syncOreNodeProgress(player, nil)
	end
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute(TUTORIAL.CRAFTING_RECIPE_LOCK_ATTRIBUTE_NAME, "")
		player:SetAttribute(TUTORIAL.CLIENT_OBSERVED_MASK_ATTRIBUTE_NAME, nil)
		player:SetAttribute(TUTORIAL.CLIENT_FIRST_CONTACT_COMPLETE_ATTRIBUTE_NAME, false)
		syncOreNodeProgress(player, nil)
	end)

	Packets.TutorialCommand.listen(function(request: any, player: Player?)
		if player == nil or player.Parent ~= Players or type(request) ~= "table" then
			return
		end
		if request.action == TutorialCommandAction.Sync then
			local now = os.clock()
			if now - (lastSyncAt[player] or -math.huge) < TUTORIAL.COMMAND_COOLDOWN_SECONDS then
				return
			end
			lastSyncAt[player] = now
			clientReady[player] = true
			reconcileReward(player)
			ensureStarted(player)
			startRequestedReplay(player)
			flushPendingSharedActions(player)
			publish(player)
			return
		end
		if request.action == TutorialCommandAction.SkipTutorial then
			local now = os.clock()
			if now - (lastSkipAt[player] or -math.huge) < SKIP.COMMAND_COOLDOWN_SECONDS then
				return
			end
			lastSkipAt[player] = now
			skipTutorial(player)
			return
		end
		local now = os.clock()
		if now - (lastCommandAt[player] or -math.huge) < TUTORIAL.COMMAND_COOLDOWN_SECONDS then
			return
		end
		lastCommandAt[player] = now
		if request.action == TutorialCommandAction.Replay then
			startReplay(player)
		elseif request.action == TutorialCommandAction.EndReplay then
			endReplay(player)
		elseif request.action == TutorialCommandAction.CompleteDayOneLessons then
			completeDayOneLessons(player)
		end
	end)

	PlayerDataService.OnSnapshotChanged(function(player)
		if PlayerDataService.IsReady(player) then
			reconcileReward(player)
			ensureStarted(player)
		end
		publish(player)
	end)
	RunState.OnStateChanged(function(state)
		if state == "Active" then
			for _, player in Players:GetPlayers() do
				ensureStarted(player)
				startRequestedReplay(player)
				if clientReady[player] then
					publish(player)
				end
			end
		else
			table.clear(oreNodeProgress)
			for _, player in Players:GetPlayers() do
				syncOreNodeProgress(player, nil)
				if clientReady[player] then
					publish(player)
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		revisions[player] = nil
		replayMasks[player] = nil
		clientReady[player] = nil
		lastCommandAt[player] = nil
		lastSyncAt[player] = nil
		lastSkipAt[player] = nil
		reconcilingReward[player] = nil
		criticalSaveMarker[player] = nil
		criticalSaveVerified[player] = nil
		criticalSaveFailureLogged[player] = nil
		progressSaveMarker[player] = nil
		pendingRewardEconomyEvent[player] = nil
		pendingOnboardingExitReason[player] = nil
		pendingCompletionPresentation[player] = nil
		completionBonusGranted[player] = nil
		completionEvents[player] = nil
		pendingSharedActions[player] = nil
		stepEvents[player] = nil
		completedSteps[player] = nil
		stepDetails[player] = nil
		oreNodeProgress[player] = nil
	end)
end

return TutorialProgressSystem
