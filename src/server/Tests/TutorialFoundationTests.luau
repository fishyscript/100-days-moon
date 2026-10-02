--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local FoundationNetwork = require(ReplicatedStorage.Shared.Modules.FoundationNetwork)
local TutorialRules = require(ReplicatedStorage.Shared.Modules.TutorialRules)

export type TestReport = {
	actionsTested: number,
	oreLayerCasesTested: number,
	outOfOrderCasesTested: number,
	masksTested: number,
	craftingGuidanceCasesTested: number,
	migrationCasesTested: number,
	observationCasesTested: number,
	replayAvailabilityCasesTested: number,
	rewardStateCasesTested: number,
	transitionsTested: number,
}

local TutorialFoundationTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[TutorialFoundationTests] {message}`, 3)
	end
end

function TutorialFoundationTests.Run(): TestReport
	local tutorial = GameConfig.FOUNDATION.TUTORIAL
	expect(tutorial.VERSION == 3, "tutorial version is not V3")
	expect(tutorial.V2_VERSION == 2, "V2 migration source version changed")
	expect(#tutorial.OBJECTIVES == 3, "tutorial must expose exactly three missions")
	expect(tutorial.ALL_COMPLETED_MASK == 7, "three-bit completion mask changed")
	expect(tutorial.LEGACY_VERSION == 1, "V1 migration source version changed")
	expect(tutorial.LEGACY_ALL_COMPLETED_MASK == 127, "V1 migration mask changed")
	expect(#tutorial.OBSERVATIONS == 11, "V3 observation vocabulary changed")
	expect(tutorial.OBSERVED_ALL_MASK == 2047, "V3 observation mask changed")
	expect(tutorial.FIRST_CONTACT_OBSERVATION_BIT == 512, "First Contact no longer owns the terminal observation bit")
	local configuredObservedMask = 0
	for index, observation in tutorial.OBSERVATIONS do
		expect(observation.bit == 2 ^ (index - 1), `{observation.id} observation bit is not deterministic`)
		expect(
			TutorialRules.GetObservedBits(observation.id) == observation.bit,
			`{observation.id} lookup drifted from config`
		)
		configuredObservedMask = bit32.bor(configuredObservedMask, observation.bit)
	end
	expect(configuredObservedMask == tutorial.OBSERVED_ALL_MASK, "observation bits do not cover the configured mask")
	expect(tutorial.COMPLETION_REWARD_STAR_DUST == 50, "completion reward changed")
	expect(tutorial.FUEL_GUIDANCE_RADIUS_STUDS == 50, "nearby fuel guidance radius changed")
	expect(tutorial.FUEL_GUIDANCE_MAX_TARGETS >= 1, "nearby fuel guidance has no safe display budget")
	expect(
		tutorial.FUEL_HIGHLIGHT_COLOR.R > tutorial.FUEL_HIGHLIGHT_COLOR.G
			and tutorial.FUEL_HIGHLIGHT_COLOR.G > tutorial.FUEL_HIGHLIGHT_COLOR.B,
		"tutorial fuel highlight is not orange"
	)
	expect(
		tutorial.FUEL_HIGHLIGHT_FILL_TRANSPARENCY >= 0
			and tutorial.FUEL_HIGHLIGHT_FILL_TRANSPARENCY <= 1
			and tutorial.FUEL_HIGHLIGHT_OUTLINE_TRANSPARENCY >= 0
			and tutorial.FUEL_HIGHLIGHT_OUTLINE_TRANSPARENCY <= 1,
		"tutorial fuel highlight transparency is invalid"
	)
	local cameraLanePosition = tutorial.TOUCH_CAMERA_LANE_POSITION_SCALE
	local cameraLaneSize = tutorial.TOUCH_CAMERA_LANE_SIZE_SCALE
	expect(tutorial.TOUCH_CAMERA_LANE_GUARD_NAME ~= "", "tutorial camera lane guard has no name")
	expect(
		cameraLanePosition.X >= 0
			and cameraLanePosition.Y >= 0
			and cameraLaneSize.X > 0
			and cameraLaneSize.Y > 0
			and cameraLanePosition.X + cameraLaneSize.X <= 1
			and cameraLanePosition.Y + cameraLaneSize.Y <= 1,
		"tutorial camera lane guard is outside the viewport"
	)
	expect(tutorial.PANEL_ENTRY_SECONDS > 0 and tutorial.PANEL_EXIT_SECONDS > 0, "tutorial panel motion is invalid")
	expect(
		tutorial.ORE_TRACKED_NODE_ID_ATTRIBUTE_NAME ~= ""
			and tutorial.ORE_LAYERS_COMPLETED_ATTRIBUTE_NAME ~= ""
			and tutorial.ORE_LAYERS_REQUIRED_ATTRIBUTE_NAME ~= "",
		"ore guidance attributes are not configured"
	)
	for _, contextualAction in { "EquipPickaxe", "BreakOreStage", "ProcessMaterial", "OpenFieldManual" } do
		expect(TutorialRules.GetBit(contextualAction) == nil, `{contextualAction} entered the legacy checklist`)
	end
	for _, observedAction in { "EquipPickaxe", "BreakOreStage", "ProcessMaterial" } do
		expect(TutorialRules.GetObservedBits(observedAction) ~= nil, `{observedAction} is not observable in V3`)
	end
	expect(TutorialRules.GetObservedBits("OpenFieldManual") == nil, "opening Help became an onboarding action")
	expect(TutorialRules.GetBit("DeliverAstronaut") == nil, "astronaut delivery advances V2 training")
	expect(FoundationNetwork.TutorialCommandAction.Skip == 2, "retired skip command value was reused")
	expect(
		FoundationNetwork.TutorialCommandAction.OpenFieldManual == 5,
		"retired field manual command value was reused"
	)
	expect(FoundationNetwork.TutorialCommandAction.Continue == 6, "retired continue command value was reused")
	expect(
		FoundationNetwork.TutorialEntryMode.None == 0
			and FoundationNetwork.TutorialEntryMode.Automatic == 1
			and FoundationNetwork.TutorialEntryMode.ResumeChoice == 2
			and FoundationNetwork.TutorialEntryMode.ExperiencedChoice == 3,
		"tutorial entry modes changed"
	)
	local fieldManual = GameConfig.FOUNDATION.HUD.FIELD_MANUAL
	local controlCluster = GameConfig.FOUNDATION.HUD.CONTROL_CLUSTER
	expect(
		controlCluster.BUTTON_SIZE_PIXELS >= tutorial.MOBILE_TOUCH_TARGET_PIXELS,
		"foundation control buttons are below the minimum touch target"
	)
	expect(
		controlCluster.RIGHT_INSET_PIXELS > 0
			and controlCluster.BOTTOM_INSET_PIXELS > 0
			and controlCluster.BUTTON_GAP_PIXELS > 0
			and controlCluster.TOUCH_RIGHT_INSET_PIXELS > controlCluster.RIGHT_INSET_PIXELS
			and controlCluster.TOUCH_BOTTOM_INSET_PIXELS > controlCluster.BOTTOM_INSET_PIXELS,
		"bottom-right foundation control cluster has invalid spacing"
	)
	expect(
		fieldManual.PANEL_WIDTH_PIXELS > fieldManual.COMPACT_PANEL_WIDTH_PIXELS
			and fieldManual.PANEL_HEIGHT_PIXELS > fieldManual.CONTENT_ROW_HEIGHT_PIXELS,
		"field manual panel dimensions are invalid"
	)
	expect(#fieldManual.SECTIONS == 4, "field manual must teach exactly four core expedition procedures")
	for _, section in fieldManual.SECTIONS do
		expect(section.title ~= "" and section.body ~= "", `{section.id} field manual copy is incomplete`)
	end

	local configuredMask = 0
	local seenBits: { [number]: boolean } = {}
	local expectedMissions = {
		{ id = "RestoreShieldPower", actionId = "UpgradeGenerator" },
		{ id = "PrepareFirstContact", actionId = "CollectCraftedWeapon" },
		{ id = "SurviveFirstContact", actionId = "ClearFirstRaid" },
	}
	for index, objective in tutorial.OBJECTIVES do
		expect(objective.bit == 2 ^ (index - 1), `{objective.id} no longer owns checklist bit {index}`)
		expect(not seenBits[objective.bit], `{objective.id} reuses another objective bit`)
		expect(objective.id == expectedMissions[index].id, `mission {index} ID drifted`)
		expect(objective.actionId == expectedMissions[index].actionId, `mission {index} authority drifted`)
		expect(
			TutorialRules.GetBit(objective.actionId) == objective.bit,
			`{objective.actionId} lookup drifted from config`
		)
		expect(TutorialRules.GetBit(objective.id) == nil, `{objective.id} became a gameplay authority action`)
		seenBits[objective.bit] = true
		configuredMask = bit32.bor(configuredMask, objective.bit)
	end
	expect(configuredMask == tutorial.ALL_COMPLETED_MASK, "configured objective bits do not cover the full mask")

	local mask = 0
	for index, objective in tutorial.OBJECTIVES do
		local nextMask, changed = TutorialRules.Record(mask, objective.actionId)
		expect(changed, `{objective.id} did not record`)
		expect(
			TutorialRules.FirstIncompleteStep(nextMask) == (if index == 3 then 0 else index + 1),
			"active row drifted"
		)
		expect(TutorialRules.ContiguousPrefix(nextMask) == index, "contiguous prefix drifted")
		local duplicateMask, duplicateChanged = TutorialRules.Record(nextMask, objective.actionId)
		expect(not duplicateChanged and duplicateMask == nextMask, "duplicate action changed the mask")
		mask = nextMask
	end
	expect(TutorialRules.IsComplete(mask), "all valid actions did not complete training")
	expect(not TutorialRules.IsComplete(mask - 1), "partial mask reported complete")

	local futureMask, futureChanged = TutorialRules.Record(0, "CollectCraftedWeapon")
	expect(futureChanged and futureMask == 2, "future action was not retained")
	expect(TutorialRules.FirstIncompleteStep(futureMask) == 1, "guidance did not return to the first unfinished row")
	expect(TutorialRules.ContiguousPrefix(futureMask) == 0, "future action polluted onboarding prefix")

	local withFirst, firstChanged = TutorialRules.Record(futureMask, "UpgradeGenerator")
	expect(firstChanged and withFirst == 3, "first mission did not merge with future progress")
	expect(TutorialRules.ContiguousPrefix(withFirst) == 2, "prefix did not include contiguous future progress")

	local invalidMask, invalidChanged = TutorialRules.Record(withFirst, "ClientClaimedVictory")
	expect(not invalidChanged and invalidMask == withFirst, "unknown action modified authoritative progress")
	local helpMask, helpChanged = TutorialRules.Record(withFirst, "OpenFieldManual")
	expect(not helpChanged and helpMask == withFirst, "opening the field manual modified V2 progress")
	local astronautMask, astronautChanged = TutorialRules.Record(withFirst, "DeliverAstronaut")
	expect(not astronautChanged and astronautMask == withFirst, "legacy astronaut delivery modifies V2 progress")

	local craftingStep = TutorialRules.FirstIncompleteStep(1)
	expect(craftingStep == 2, "crafting mission is no longer the second active step")
	expect(TutorialRules.GetCraftingRecipeLock(craftingStep) == nil, "V3 retained the tutorial recipe lock")
	expect(GameConfig.GROUND_TOOLS.EnergyRifle.droppable == true, "Energy Rifle is no longer configured as droppable")
	expect(GameConfig.GROUND_TOOLS.Pickaxe == nil, "Pickaxe entered the droppable ground-tool catalog")
	expect(GameConfig.GROUND_TOOLS.Sack == nil, "Sack entered the droppable ground-tool catalog")
	expect(GameConfig.LOADOUT.DROP_KEY_CODE == Enum.KeyCode.Q, "keyboard drop binding changed")
	expect(GameConfig.LOADOUT.DROP_GAMEPAD_KEY_CODE == Enum.KeyCode.ButtonX, "gamepad drop binding changed")
	for _, activeStep in { 0, 1, 2, 3, 4 } do
		expect(
			TutorialRules.GetCraftingRecipeLock(activeStep) == nil,
			`tutorial step {activeStep} unexpectedly locked recipes`
		)
		for _, recipe in CraftingCatalog.GetOrderedRecipes() do
			expect(
				TutorialRules.IsCraftingRecipeAllowed(activeStep, recipe.id),
				`tutorial step {activeStep} restricted {recipe.id}`
			)
		end
	end
	for _, recipeId in { "SpaceKnife", "EnergyRifle" } do
		expect(
			TutorialRules.IsActionEvidenceValid("CollectCraftedWeapon", { recipeId = recipeId }),
			`authoritative {recipeId} collection evidence was rejected`
		)
	end
	expect(
		not TutorialRules.IsActionEvidenceValid("CollectCraftedWeapon", nil),
		"missing collection evidence satisfied the observation contract"
	)
	expect(
		not TutorialRules.IsActionEvidenceValid("CollectCraftedWeapon", { recipeId = "UnknownRecipe" }),
		"unknown recipe evidence satisfied the observation contract"
	)

	local observationCases = 0
	local observedMask = 0
	local observationOrder = {
		"ProcessMaterial",
		"EquipPickaxe",
		"DeliverFuel",
		"OpenFabricator",
		"PickUpFuel",
	}
	for _, actionId in observationOrder do
		local nextObservedMask, changed = TutorialRules.RecordObserved(observedMask, actionId)
		expect(changed, `{actionId} was not recorded out of order`)
		expect(
			bit32.band(nextObservedMask, TutorialRules.GetObservedBits(actionId) or 0) ~= 0,
			`{actionId} observation bit was missing`
		)
		observedMask = nextObservedMask
		observationCases += 1
	end
	local weaponObservedMask, weaponChanged =
		TutorialRules.RecordObserved(observedMask, "CollectCraftedWeapon", { recipeId = "EnergyRifle" })
	expect(weaponChanged, "accepted crafted weapon collection was not observed")
	expect(
		bit32.band(weaponObservedMask, TutorialRules.GetObservedBits("CollectCraftedWeapon") or 0)
			== TutorialRules.GetObservedBits("CollectCraftedWeapon"),
		"crafted weapon compatibility action did not record collection and acquisition"
	)
	local duplicateObservedMask, duplicateObserved =
		TutorialRules.RecordObserved(weaponObservedMask, "CollectCraftedWeapon", { recipeId = "EnergyRifle" })
	expect(not duplicateObserved and duplicateObservedMask == weaponObservedMask, "observation replay changed the mask")
	local unknownObservedMask, unknownObserved = TutorialRules.RecordObserved(weaponObservedMask, "ClientClaimedAction")
	expect(not unknownObserved and unknownObservedMask == weaponObservedMask, "unknown observation changed the mask")
	observationCases += 3

	local craftingGuidanceCases = 0
	local function expectCraftingGuidancePhase(
		missingMaterialCount: number,
		hasRequiredRawInput: boolean,
		expectedPhase: TutorialRules.CraftingGuidancePhase
	)
		expect(
			TutorialRules.ResolveCraftingGuidancePhase(missingMaterialCount, hasRequiredRawInput) == expectedPhase,
			`crafting guidance did not resolve {expectedPhase}`
		)
		craftingGuidanceCases += 1
	end
	expectCraftingGuidancePhase(3, false, "Acquire")
	expectCraftingGuidancePhase(1, false, "Acquire")
	expectCraftingGuidancePhase(3, true, "Grinder")
	expectCraftingGuidancePhase(0, true, "Fabricator")
	expect(
		GameConfig.FOUNDATION.TUTORIAL.HINTS.FABRICATOR_GUIDANCE_DELAY_SECONDS == 4,
		"fabricator guidance no longer appears four seconds after refining"
	)
	craftingGuidanceCases += 1
	local fabricatorDelay = GameConfig.FOUNDATION.TUTORIAL.HINTS.FABRICATOR_GUIDANCE_DELAY_SECONDS
	expect(
		not TutorialRules.IsFabricatorGuidanceReady(fabricatorDelay - 0.001, fabricatorDelay),
		"fabricator guidance appeared before the configured delay"
	)
	expect(
		TutorialRules.IsFabricatorGuidanceReady(fabricatorDelay, fabricatorDelay),
		"fabricator guidance did not appear when the configured delay elapsed"
	)
	expect(
		not TutorialRules.IsFabricatorGuidanceReady(0 / 0, fabricatorDelay),
		"non-finite elapsed time unlocked fabricator guidance"
	)
	craftingGuidanceCases += 3
	for _, looseStateCase in
		{
			{ state = "World", owner = 0, expected = true },
			{ state = "World", owner = 42, expected = false },
			{ state = "Dragged", owner = 0, expected = false },
			{ state = "Dragged", owner = 42, expected = false },
		}
	do
		expect(
			TutorialRules.IsLooseWorldItemState(looseStateCase.state, looseStateCase.owner) == looseStateCase.expected,
			`{looseStateCase.state}/{looseStateCase.owner} loose-item guidance state was misclassified`
		)
		craftingGuidanceCases += 1
	end
	expect(
		GameConfig.CRAFTING.GRINDER.CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME ~= "",
		"grinder contributor attribute must be configured"
	)
	expect(GameConfig.MINING.NODE_RESPAWN_ENABLED == false, "ore nodes must remain exhausted for the run")
	expect(GameConfig.MINING.REWARDS.Medium.fragmentCount == 1, "Medium ore base fragment reward drifted")
	expect(
		GameConfig.MINING.REWARDS.Small.chunkCountByInitialSize.Medium == 2,
		"Medium-origin ore chunk reward drifted"
	)
	expect(
		GameConfig.MINING.REWARDS.Small.chunkCountByInitialSize.Large == 3,
		"Large-origin ore base chunk reward drifted"
	)
	craftingGuidanceCases += 5

	local missingIron = { Iron = true }
	local ironResource = GameConfig.MINING.RESOURCES.Iron
	for _, pickupCase in
		{
			{ form = "Fragment", itemType = ironResource.pickupItemTypes.Fragment },
			{ form = "Chunk", itemType = ironResource.pickupItemTypes.Chunk },
		}
	do
		expect(
			TutorialRules.GetNeededRawMaterialId(pickupCase.itemType, missingIron) == "Iron",
			`{pickupCase.form} Iron stopped routing to the grinder`
		)
		craftingGuidanceCases += 1
	end
	local coalFragment = GameConfig.MINING.RESOURCES.Coal.pickupItemTypes.Fragment
	expect(
		TutorialRules.GetNeededRawMaterialId(coalFragment, missingIron) == nil,
		"Coal incorrectly satisfied missing Iron guidance"
	)
	craftingGuidanceCases += 1
	for _, yieldCase in
		{
			{ itemType = ironResource.pickupItemTypes.Fragment, materialId = "Iron", expected = 1 },
			{ itemType = ironResource.pickupItemTypes.Chunk, materialId = "Iron", expected = 2 },
			{ itemType = coalFragment, materialId = "Iron", expected = 0 },
			{ itemType = "Unknown", materialId = "Iron", expected = 0 },
		}
	do
		expect(
			TutorialRules.GetRawMaterialYield(yieldCase.itemType, yieldCase.materialId) == yieldCase.expected,
			`raw material yield drifted for {yieldCase.itemType}`
		)
		craftingGuidanceCases += 1
	end
	expect(GameConfig.SACK.RAW_IRON_UNITS_ATTRIBUTE_NAME ~= "", "sack Iron guidance attribute is missing")
	expect(
		GameConfig.FOUNDATION.TUTORIAL.RAW_IRON_GUIDANCE_RADIUS_STUDS > 0,
		"raw Iron guidance must use a positive local radius"
	)
	local starterMinimums = GameConfig.MINING.REGION_TYPES.StarterSurface.minimumLiveMaterials
	expect(
		type(starterMinimums) == "table" and starterMinimums.Iron >= 1,
		"starter surface must always retain an Iron node for onboarding guidance"
	)
	craftingGuidanceCases += 1

	local function oreEvidence(nodeId: string, hitSize: string): any
		if hitSize == "Large" then
			return {
				currentSize = "Medium",
				destroyed = false,
				hitSize = "Large",
				nodeId = nodeId,
				stageBroken = true,
			}
		elseif hitSize == "Medium" then
			return {
				currentSize = "Small",
				destroyed = false,
				hitSize = "Medium",
				nodeId = nodeId,
				stageBroken = true,
			}
		end
		return {
			currentSize = nil,
			destroyed = true,
			hitSize = "Small",
			nodeId = nodeId,
			stageBroken = true,
		}
	end

	local oreLayerCases = 0
	local function advanceOre(
		progress: TutorialRules.OreNodeProgress?,
		evidence: any,
		expectedComplete: boolean
	): TutorialRules.OreNodeProgress?
		local nextProgress, completed = TutorialRules.AdvanceOreNodeProgress(progress, evidence)
		expect(completed == expectedComplete, `ore completion drifted for {tostring(evidence.hitSize)}`)
		oreLayerCases += 1
		return nextProgress
	end

	expect(
		not TutorialRules.IsActionEvidenceValid("BreakOreStage", nil),
		"missing ore evidence satisfied the mining objective"
	)
	oreLayerCases += 1
	local hitOnlyEvidence = oreEvidence("Node-HitOnly", "Large")
	hitOnlyEvidence.stageBroken = false
	expect(
		not TutorialRules.IsActionEvidenceValid("BreakOreStage", hitOnlyEvidence),
		"a normal ore hit satisfied the layer-break contract"
	)
	oreLayerCases += 1
	local invalidTransition = oreEvidence("Node-Invalid", "Large")
	invalidTransition.currentSize = "Small"
	expect(
		not TutorialRules.IsActionEvidenceValid("BreakOreStage", invalidTransition),
		"an impossible Large-to-Small transition satisfied the mining objective"
	)
	oreLayerCases += 1

	local largeProgress = advanceOre(nil, oreEvidence("Node-A", "Large"), false)
	expect(
		largeProgress ~= nil
			and largeProgress.nodeId == "Node-A"
			and largeProgress.nextSize == "Medium"
			and largeProgress.layersCompleted == 1
			and largeProgress.layersRequired == 3,
		"Large break did not track the same node's Medium layer"
	)
	local mediumProgress = advanceOre(largeProgress, oreEvidence("Node-A", "Medium"), false)
	expect(
		mediumProgress ~= nil
			and mediumProgress.nodeId == "Node-A"
			and mediumProgress.nextSize == "Small"
			and mediumProgress.layersCompleted == 2
			and mediumProgress.layersRequired == 3,
		"Medium break did not track the same node's Small layer"
	)
	local completedProgress = advanceOre(mediumProgress, oreEvidence("Node-A", "Small"), true)
	expect(completedProgress == nil, "completed ore progress was not cleared")

	local remainingMedium = advanceOre(nil, oreEvidence("Node-Medium", "Medium"), false)
	advanceOre(remainingMedium, oreEvidence("Node-Medium", "Small"), true)
	advanceOre(nil, oreEvidence("Node-Small", "Small"), true)

	local switchedProgress = advanceOre(nil, oreEvidence("Node-Old", "Large"), false)
	switchedProgress = advanceOre(switchedProgress, oreEvidence("Node-New", "Large"), false)
	expect(
		switchedProgress ~= nil
			and switchedProgress.nodeId == "Node-New"
			and switchedProgress.nextSize == "Medium"
			and switchedProgress.layersCompleted == 1
			and switchedProgress.layersRequired == 3,
		"switching nodes did not abandon the previous tracked node"
	)
	local skippedProgress = advanceOre(switchedProgress, oreEvidence("Node-New", "Small"), false)
	expect(skippedProgress == nil, "a teammate-skipped Medium layer left stale ore progress")

	local transitionCases = 0
	for candidateMask = 0, tutorial.ALL_COMPLETED_MASK do
		local expectedFirstIncomplete = 0
		local expectedPrefix = 0
		for index, objective in tutorial.OBJECTIVES do
			local completed = bit32.band(candidateMask, objective.bit) ~= 0
			if not completed and expectedFirstIncomplete == 0 then
				expectedFirstIncomplete = index
			end
			if completed and expectedPrefix == index - 1 then
				expectedPrefix = index
			end

			local nextMask, changed = TutorialRules.Record(candidateMask, objective.actionId)
			expect(changed == not completed, `mask {candidateMask} changed flag drifted for {objective.id}`)
			expect(
				nextMask == bit32.bor(candidateMask, objective.bit),
				`mask {candidateMask} transition drifted for {objective.id}`
			)
			transitionCases += 1
		end

		expect(
			TutorialRules.FirstIncompleteStep(candidateMask) == expectedFirstIncomplete,
			`first incomplete row drifted for mask {candidateMask}`
		)
		expect(
			TutorialRules.ContiguousPrefix(candidateMask) == expectedPrefix,
			`contiguous prefix drifted for mask {candidateMask}`
		)
		expect(
			TutorialRules.IsComplete(candidateMask) == (candidateMask == tutorial.ALL_COMPLETED_MASK),
			`completion state drifted for mask {candidateMask}`
		)
	end

	local migrationCases = 0
	for legacyMask = 0, tutorial.LEGACY_ALL_COMPLETED_MASK do
		local v2Mask = 0
		if bit32.band(legacyMask, 4) ~= 0 then
			v2Mask = bit32.bor(v2Mask, 1)
		end
		if bit32.band(legacyMask, 16) ~= 0 then
			v2Mask = bit32.bor(v2Mask, 2)
		end
		if bit32.band(legacyMask, 64) ~= 0 then
			v2Mask = bit32.bor(v2Mask, 4)
		end

		for _, status in { "NotStarted", "Active", "Completed", "Skipped" } do
			local migrated = TutorialRules.MigratePersistedRecord(1, status, legacyMask, 0, false)
			local expectedFirstContact = status == "Completed" or status == "Skipped" or bit32.band(v2Mask, 4) ~= 0
			local expectedStatus = if expectedFirstContact and status ~= "Skipped" then "Completed" else status
			local expectedMask = if expectedFirstContact then tutorial.ALL_COMPLETED_MASK else v2Mask
			local expectedObservedMask = if status == "Completed" or status == "Skipped"
				then tutorial.OBSERVED_ALL_MASK
				else 0
			if status ~= "Completed" and status ~= "Skipped" and bit32.band(v2Mask, 2) ~= 0 then
				expectedObservedMask =
					bit32.bor(expectedObservedMask, TutorialRules.GetObservedBits("CraftedItem") or 0)
			end
			if expectedFirstContact then
				expectedObservedMask = bit32.bor(expectedObservedMask, tutorial.FIRST_CONTACT_OBSERVATION_BIT)
			end
			expect(migrated.Version == tutorial.VERSION, `{status} V1 profile did not migrate to V3`)
			expect(migrated.Status == expectedStatus, `{status} V1 migration resolved status incorrectly`)
			expect(migrated.CompletedMask == expectedMask, `{status} V1 mask {legacyMask} migrated incorrectly`)
			expect(
				migrated.ObservedMask == expectedObservedMask,
				`{status} V1 mask {legacyMask} inferred the wrong observations`
			)
			expect(
				migrated.FirstContactComplete == expectedFirstContact,
				`{status} V1 mask {legacyMask} inferred First Contact incorrectly`
			)
			migrationCases += 1
		end
	end

	for v2Mask = 0, tutorial.ALL_COMPLETED_MASK do
		for _, status in { "NotStarted", "Active", "Completed", "Skipped" } do
			local migrated = TutorialRules.MigratePersistedRecord(2, status, v2Mask, 0, false)
			local expectedFirstContact = status == "Completed" or status == "Skipped" or bit32.band(v2Mask, 4) ~= 0
			local expectedStatus = if expectedFirstContact and status ~= "Skipped" then "Completed" else status
			expect(migrated.Version == 3, `{status} V2 record did not migrate to V3`)
			expect(migrated.FirstContactComplete == expectedFirstContact, `{status} V2 First Contact migration drifted`)
			expect(migrated.Status == expectedStatus, `{status} V2 status migration drifted`)
			expect(
				migrated.CompletedMask == (if expectedFirstContact then tutorial.ALL_COMPLETED_MASK else v2Mask),
				`{status} V2 compatibility mask migration drifted`
			)
			if status == "Completed" or status == "Skipped" then
				expect(
					migrated.ObservedMask == tutorial.OBSERVED_ALL_MASK,
					`{status} V2 terminal profile retained personal guidance gaps`
				)
			elseif bit32.band(v2Mask, 2) ~= 0 then
				expect(
					bit32.band(migrated.ObservedMask, TutorialRules.GetObservedBits("CraftedItem") or 0) ~= 0,
					`{status} V2 crafted item was not grandfathered as observed`
				)
			end
			migrationCases += 1
		end
	end
	local grandfatheredFirstRaid = TutorialRules.MigratePersistedRecord(2, "Active", 4, 0, false)
	expect(
		grandfatheredFirstRaid.FirstContactComplete
			and grandfatheredFirstRaid.Status == "Completed"
			and grandfatheredFirstRaid.CompletedMask == tutorial.ALL_COMPLETED_MASK,
		"V2 active ClearFirstRaid was not grandfathered into reward-eligible First Contact completion"
	)
	migrationCases += 1

	local v3AllLegacyRows = TutorialRules.MigratePersistedRecord(
		3,
		"Active",
		tutorial.ALL_COMPLETED_MASK,
		TutorialRules.GetObservedBits("EquipPickaxe") or 0,
		false
	)
	expect(
		v3AllLegacyRows.Status == "Active" and not v3AllLegacyRows.FirstContactComplete,
		"V3 compatibility rows incorrectly completed the lifetime milestone"
	)
	migrationCases += 1

	local rewardStateCasesTested = 0
	for _, rewardState in { "Eligible", "Granted", "Forfeited" } do
		local shouldGrant = rewardState == "Eligible"
		expect(
			TutorialRules.ShouldGrantCompletionReward(rewardState) == shouldGrant,
			`{rewardState} completion eligibility drifted`
		)
		expect(
			TutorialRules.ResolveCompletionRewardState(rewardState) == (if shouldGrant then "Granted" else rewardState),
			`{rewardState} completion resolution drifted`
		)
		expect(
			TutorialRules.ResolveSkippedRewardState(rewardState)
				== (if rewardState == "Granted" then "Granted" else "Forfeited"),
			`{rewardState} skip resolution drifted`
		)
		expect(
			TutorialRules.IsTerminalRewardState(rewardState) == (rewardState ~= "Eligible"),
			`{rewardState} terminal-save resolution drifted`
		)
		rewardStateCasesTested += 4
	end

	local replayAvailabilityCasesTested = 0
	local function expectReplayAvailability(
		currentDay: number,
		raidNumber: number,
		raidState: string,
		generatorLevel: number,
		expected: boolean
	)
		expect(
			TutorialRules.CanStartReplay(
				currentDay,
				raidNumber,
				raidState,
				"Idle",
				generatorLevel,
				GameConfig.RAIDS.FIRST_CONTACT.REQUIRED_GENERATOR_LEVEL
			) == expected,
			"replay availability drifted"
		)
		replayAvailabilityCasesTested += 1
	end
	expectReplayAvailability(1, 0, "Idle", 0, false)
	expectReplayAvailability(1, 0, "Idle", 1, false)
	expectReplayAvailability(1, 1, "Warning", 0, false)
	expectReplayAvailability(2, 0, "Idle", 0, false)

	local externalBitMask = bit32.lshift(1, #tutorial.OBJECTIVES + 1)
	expect(TutorialRules.FirstIncompleteStep(externalBitMask) == 1, "unowned bit changed active guidance")
	expect(TutorialRules.ContiguousPrefix(externalBitMask) == 0, "unowned bit changed analytics prefix")
	expect(
		TutorialRules.IsComplete(bit32.bor(tutorial.ALL_COMPLETED_MASK, externalBitMask)),
		"unowned bit invalidated a complete checklist"
	)

	local report: TestReport = table.freeze({
		actionsTested = #tutorial.OBJECTIVES,
		craftingGuidanceCasesTested = craftingGuidanceCases,
		migrationCasesTested = migrationCases,
		oreLayerCasesTested = oreLayerCases,
		outOfOrderCasesTested = 4,
		masksTested = tutorial.ALL_COMPLETED_MASK + 1,
		observationCasesTested = observationCases,
		replayAvailabilityCasesTested = replayAvailabilityCasesTested,
		rewardStateCasesTested = rewardStateCasesTested,
		transitionsTested = transitionCases,
	})
	print(
		`[TutorialFoundationTests] Passed {report.actionsTested} compatibility missions, {report.observationCasesTested} observations, {report.craftingGuidanceCasesTested} crafting-guidance cases, {report.oreLayerCasesTested} ore-layer cases, {report.migrationCasesTested} migrations, {report.rewardStateCasesTested} reward-state cases, {report.replayAvailabilityCasesTested} retired-replay cases, {report.masksTested} masks, and {report.transitionsTested} transitions`
	)
	return report
end

return table.freeze(TutorialFoundationTests)
