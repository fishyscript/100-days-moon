--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local actionBits: { [string]: number } = {}
local observedActionMasks: { [string]: number } = {}
local requiredRecipeIds: { [string]: string } = {}

export type OreNodeProgress = {
	layersCompleted: number,
	layersRequired: number,
	nodeId: string,
	nextSize: string,
}

export type MissingMaterialSet = { [string]: boolean }
export type CraftingGuidancePhase = "Acquire" | "Grinder" | "Fabricator"
export type MigratedTutorialRecord = {
	Version: number,
	Status: string,
	CompletedMask: number,
	ObservedMask: number,
	FirstContactComplete: boolean,
}

for _, objective in TUTORIAL.OBJECTIVES do
	actionBits[objective.actionId] = objective.bit
	if type(objective.recipeId) == "string" and objective.recipeId ~= "" then
		requiredRecipeIds[objective.actionId] = objective.recipeId
	end
end

for _, observation in TUTORIAL.OBSERVATIONS do
	observedActionMasks[observation.id] = observation.bit
end

local function combineObservedActions(...: string): number
	local mask = 0
	for _, actionId in { ... } do
		mask = bit32.bor(mask, observedActionMasks[actionId] or 0)
	end
	return mask
end

-- Compatibility aliases let already-published server systems report accepted
-- gameplay while call sites migrate to the V3 observational vocabulary.
observedActionMasks.HandleFuel = observedActionMasks.PickUpFuel
observedActionMasks.InsertFuel = observedActionMasks.DeliverFuel
observedActionMasks.PickedUpItem = observedActionMasks.PickUpFuel
observedActionMasks.InsertedFuel = observedActionMasks.DeliverFuel
observedActionMasks.MinedResource = observedActionMasks.BreakOreStage
observedActionMasks.ProcessedResource = observedActionMasks.ProcessMaterial
observedActionMasks.CraftedItem = observedActionMasks.CraftItem
observedActionMasks.EquippedWeapon = observedActionMasks.AcquireWeapon
observedActionMasks.CollectCraftedWeapon = combineObservedActions("CollectCraftedItem", "AcquireWeapon")
observedActionMasks.CraftWeapon = combineObservedActions("CraftItem", "AcquireWeapon")
observedActionMasks.ClearFirstRaid = observedActionMasks.FirstContactComplete

local TutorialRules = {}

function TutorialRules.GetBit(actionId: string): number?
	return actionBits[actionId]
end

function TutorialRules.GetObservedBits(actionId: string): number?
	return observedActionMasks[actionId]
end

function TutorialRules.GetRequiredRecipeId(actionId: string): string?
	return requiredRecipeIds[actionId]
end

function TutorialRules.GetCraftingRecipeLock(activeStep: number): string?
	-- Recipe authorization was retired in V3. Keep this compatibility seam so
	-- older UI code sees an unlocked catalog during rolling deploys.
	local _ = activeStep
	return nil
end

function TutorialRules.IsCraftingRecipeAllowed(activeStep: number, recipeId: string): boolean
	local _ = activeStep
	local _recipeId = recipeId
	return true
end

function TutorialRules.GetNeededRawMaterialId(itemType: string, missingMaterialIds: MissingMaterialSet): string?
	local definition = GameConfig.CRAFTING.GRINDER.ITEMS[itemType]
	if definition == nil or missingMaterialIds[definition.materialId] ~= true then
		return nil
	end
	return definition.materialId
end

function TutorialRules.GetRawMaterialYield(itemType: string, materialId: string): number
	local definition = GameConfig.CRAFTING.GRINDER.ITEMS[itemType]
	if definition == nil or definition.materialId ~= materialId then
		return 0
	end
	local yieldCount = definition.yieldCount
	return if type(yieldCount) == "number"
			and yieldCount == yieldCount
			and yieldCount > 0
			and yieldCount < math.huge
		then math.floor(yieldCount)
		else 0
end

function TutorialRules.ResolveCraftingGuidancePhase(
	missingMaterialCount: number,
	hasRequiredRawInput: boolean
): CraftingGuidancePhase
	if missingMaterialCount <= 0 then
		return "Fabricator"
	end
	return if hasRequiredRawInput then "Grinder" else "Acquire"
end

function TutorialRules.IsLooseWorldItemState(state: any, dragOwnerUserId: any): boolean
	return state == "World" and dragOwnerUserId == 0
end

function TutorialRules.IsFabricatorGuidanceReady(elapsedSeconds: number, delaySeconds: number): boolean
	return elapsedSeconds == elapsedSeconds
		and elapsedSeconds > -math.huge
		and elapsedSeconds < math.huge
		and delaySeconds == delaySeconds
		and delaySeconds >= 0
		and delaySeconds < math.huge
		and elapsedSeconds >= delaySeconds
end

function TutorialRules.IsActionEvidenceValid(actionId: string, evidence: any?): boolean
	if actionId == "BreakOreStage" then
		if type(evidence) ~= "table" or type(evidence.nodeId) ~= "string" or evidence.nodeId == "" then
			return false
		end
		if evidence.stageBroken ~= true then
			return false
		end
		if evidence.hitSize == "Large" then
			return evidence.currentSize == "Medium" and evidence.destroyed == false
		elseif evidence.hitSize == "Medium" then
			return evidence.currentSize == "Small" and evidence.destroyed == false
		elseif evidence.hitSize == "Small" then
			return evidence.currentSize == nil and evidence.destroyed == true
		end
		return false
	end
	if actionId == "EquippedWeapon" then
		if type(evidence) ~= "table" or type(evidence.itemType) ~= "string" then
			return false
		end
		local definition = GameConfig.GROUND_TOOLS[evidence.itemType]
		return definition ~= nil and definition.isWeapon == true
	end

	if
		actionId == "CraftItem"
		or actionId == "CollectCraftedItem"
		or actionId == "AcquireWeapon"
		or actionId == "CollectCraftedWeapon"
		or actionId == "CraftWeapon"
	then
		if type(evidence) ~= "table" or type(evidence.recipeId) ~= "string" then
			return false
		end
		return GameConfig.CRAFTING.RECIPES[evidence.recipeId] ~= nil
	end

	return observedActionMasks[actionId] ~= nil or actionBits[actionId] ~= nil
end

function TutorialRules.AdvanceOreNodeProgress(progress: OreNodeProgress?, evidence: any?): (OreNodeProgress?, boolean)
	if not TutorialRules.IsActionEvidenceValid("BreakOreStage", evidence) then
		return progress, false
	end

	local nodeId = evidence.nodeId :: string
	local hitSize = evidence.hitSize :: string
	if progress ~= nil and progress.nodeId == nodeId and progress.nextSize ~= hitSize then
		-- Another miner advanced this tracked node, or duplicate evidence arrived.
		-- The current break cannot repair the missing personal layer.
		return nil, false
	end

	if progress == nil or progress.nodeId ~= nodeId then
		if hitSize == "Small" then
			return nil, true
		end
		return {
			layersCompleted = 1,
			layersRequired = if hitSize == "Large" then 3 else 2,
			nodeId = nodeId,
			nextSize = evidence.currentSize :: string,
		},
			false
	end

	if hitSize == "Small" then
		return nil, true
	end
	return {
		layersCompleted = progress.layersCompleted + 1,
		layersRequired = progress.layersRequired,
		nodeId = nodeId,
		nextSize = evidence.currentSize :: string,
	},
		false
end

function TutorialRules.Record(mask: number, actionId: string): (number, boolean)
	local bit = actionBits[actionId]
	if bit == nil or bit32.band(mask, bit) ~= 0 then
		return mask, false
	end
	return bit32.bor(mask, bit), true
end

function TutorialRules.RecordObserved(mask: number, actionId: string, evidence: any?): (number, boolean)
	local observedBits = observedActionMasks[actionId]
	if
		observedBits == nil
		or not TutorialRules.IsActionEvidenceValid(actionId, evidence)
		or bit32.band(mask, observedBits) == observedBits
	then
		return mask, false
	end
	return bit32.band(bit32.bor(mask, observedBits), TUTORIAL.SAVED_OBSERVED_MASK), true
end

-- Runs this player started, as saved in the observation mask (0 to FULL_GUIDANCE_RUNS).
function TutorialRules.GetRunsStarted(mask: number): number
	local count = bit32.extract(mask, TUTORIAL.RUNS_STARTED_FIRST_BIT, TUTORIAL.RUNS_STARTED_BIT_WIDTH)
	return math.min(count, TUTORIAL.FULL_GUIDANCE_RUNS)
end

-- Counts a run start. Returns the new mask and the runs started before this one. Profiles
-- from before the counter use their settled runs (Stats.RunsPlayed) as the floor.
function TutorialRules.RecordRunStarted(mask: number, runsPlayed: number): (number, number)
	local settled = if runsPlayed == runsPlayed and runsPlayed > 0
		then math.min(math.floor(runsPlayed), TUTORIAL.FULL_GUIDANCE_RUNS)
		else 0
	local prior = math.max(TutorialRules.GetRunsStarted(mask), settled)
	local nextCount = math.min(prior + 1, TUTORIAL.FULL_GUIDANCE_RUNS)
	return bit32.replace(mask, nextCount, TUTORIAL.RUNS_STARTED_FIRST_BIT, TUTORIAL.RUNS_STARTED_BIT_WIDTH), prior
end

-- Full tutorial marks for a player's first runs, given the runs started before this one.
function TutorialRules.IsFullGuidance(priorRuns: number): boolean
	return priorRuns ~= priorRuns or priorRuns < TUTORIAL.FULL_GUIDANCE_RUNS
end

function TutorialRules.IsDayOneLessonsDone(mask: number): boolean
	return bit32.band(mask, TUTORIAL.DAY_ONE_LESSONS_DONE_BIT) ~= 0
end

function TutorialRules.RecordDayOneLessonsDone(mask: number): (number, boolean)
	if TutorialRules.IsDayOneLessonsDone(mask) then
		return mask, false
	end
	return bit32.bor(mask, TUTORIAL.DAY_ONE_LESSONS_DONE_BIT), true
end

-- The server's own check before saving the lessons: their payoffs could have happened.
-- `rescueDone`: an astronaut was delivered this run, or there was no tutorial astronaut to
-- rescue (the lesson skips itself then).
function TutorialRules.CanCompleteDayOneLessons(
	braceletAcquired: boolean,
	generatorLevel: number,
	oxygenTier: number,
	rescueDone: boolean
): boolean
	return braceletAcquired
		and generatorLevel == generatorLevel
		and generatorLevel >= TUTORIAL.DAY_ONE_LESSONS.REQUIRED_GENERATOR_LEVEL
		and oxygenTier == oxygenTier
		and oxygenTier > 0
		and rescueDone
end

function TutorialRules.FirstIncompleteStep(mask: number): number
	for index, objective in TUTORIAL.OBJECTIVES do
		if bit32.band(mask, objective.bit) == 0 then
			return index
		end
	end
	return 0
end

function TutorialRules.ContiguousPrefix(mask: number): number
	local prefix = 0
	for index, objective in TUTORIAL.OBJECTIVES do
		if bit32.band(mask, objective.bit) == 0 then
			break
		end
		prefix = index
	end
	return prefix
end

function TutorialRules.IsComplete(mask: number): boolean
	return bit32.band(mask, TUTORIAL.ALL_COMPLETED_MASK) == TUTORIAL.ALL_COMPLETED_MASK
end

function TutorialRules.ResolvePersistedStatus(status: string, mask: number): string
	if (status == "NotStarted" or status == "Active") and TutorialRules.IsComplete(mask) then
		return "Completed"
	end
	return status
end

function TutorialRules.ShouldGrantCompletionReward(rewardState: string): boolean
	return rewardState == "Eligible"
end

function TutorialRules.ResolveCompletionRewardState(rewardState: string): string
	return if rewardState == "Eligible" then "Granted" else rewardState
end

function TutorialRules.ResolveSkippedRewardState(rewardState: string): string
	return if rewardState == "Granted" then "Granted" else "Forfeited"
end

function TutorialRules.IsTerminalRewardState(rewardState: string): boolean
	return rewardState == "Granted" or rewardState == "Forfeited"
end

function TutorialRules.CanStartReplay(
	_currentDay: number,
	_raidNumber: number,
	_raidState: string,
	_idleRaidState: string,
	_generatorLevel: number,
	_requiredGeneratorLevel: number
): boolean
	-- Replay training was retired with the V3 adaptive, non-blocking model.
	return false
end

local function migrateV1Mask(mask: number): number
	local migratedMask = 0
	if bit32.band(mask, 4) ~= 0 then
		migratedMask = bit32.bor(migratedMask, 1)
	end
	if bit32.band(mask, 16) ~= 0 then
		migratedMask = bit32.bor(migratedMask, 2)
	end
	if bit32.band(mask, 64) ~= 0 then
		migratedMask = bit32.bor(migratedMask, 4)
	end
	return migratedMask
end

function TutorialRules.MigratePersistedRecord(
	version: number,
	status: string,
	completedMask: number,
	observedMask: number,
	firstContactComplete: boolean
): MigratedTutorialRecord
	local normalizedVersion = math.max(1, math.floor(version))
	local normalizedCompletedMask =
		bit32.band(math.max(0, math.floor(completedMask)), TUTORIAL.LEGACY_ALL_COMPLETED_MASK)
	local normalizedObservedMask = bit32.band(math.max(0, math.floor(observedMask)), TUTORIAL.SAVED_OBSERVED_MASK)
	local completedFirstContact = firstContactComplete == true

	if normalizedVersion <= TUTORIAL.LEGACY_VERSION then
		normalizedCompletedMask = migrateV1Mask(normalizedCompletedMask)
		if status == "Completed" then
			normalizedCompletedMask = TUTORIAL.ALL_COMPLETED_MASK
		end
		normalizedVersion = TUTORIAL.V2_VERSION
	end

	if normalizedVersion == TUTORIAL.V2_VERSION then
		normalizedCompletedMask = bit32.band(normalizedCompletedMask, TUTORIAL.ALL_COMPLETED_MASK)
		if status == "Completed" or status == "Skipped" then
			-- Terminal V2 players have already completed the old onboarding and must
			-- not be forced back into any personal guidance after migration.
			normalizedObservedMask = bit32.bor(normalizedObservedMask, TUTORIAL.OBSERVED_ALL_MASK)
		elseif bit32.band(normalizedCompletedMask, 2) ~= 0 then
			-- The old weapon-collection objective proves crafting competence only;
			-- it does not prove collection, ownership, or equipment knowledge.
			normalizedObservedMask = bit32.bor(normalizedObservedMask, observedActionMasks.CraftItem or 0)
		end
		-- Clearing the old First Raid objective is authoritative proof that this
		-- player already reached the lifetime First Contact milestone.
		completedFirstContact = completedFirstContact
			or bit32.band(normalizedCompletedMask, 4) ~= 0
			or status == "Completed"
			or status == "Skipped"
		normalizedVersion = TUTORIAL.VERSION
	end

	if status == "Completed" then
		completedFirstContact = true
	end
	if completedFirstContact then
		normalizedObservedMask = bit32.bor(normalizedObservedMask, TUTORIAL.FIRST_CONTACT_OBSERVATION_BIT)
		normalizedCompletedMask = TUTORIAL.ALL_COMPLETED_MASK
		if status ~= "Skipped" then
			status = "Completed"
		end
	else
		normalizedCompletedMask = bit32.band(normalizedCompletedMask, TUTORIAL.ALL_COMPLETED_MASK)
	end

	return {
		Version = normalizedVersion,
		Status = status,
		CompletedMask = normalizedCompletedMask,
		ObservedMask = bit32.band(normalizedObservedMask, TUTORIAL.SAVED_OBSERVED_MASK),
		FirstContactComplete = completedFirstContact,
	}
end

function TutorialRules.MigratePersistedProgress(version: number, status: string, mask: number): (number, number)
	local migrated = TutorialRules.MigratePersistedRecord(version, status, mask, 0, false)
	return migrated.Version, migrated.CompletedMask
end

return table.freeze(TutorialRules)
