--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingCatalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
local Rules = require(ReplicatedStorage.Shared.Modules.FabricatorMenuRules)
local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(condition: boolean, message: string): ()
		assert(condition, message)
		cases += 1
	end
	local catalogRecipe = CraftingCatalog.GetRecipe("LunarBraceletT2")
	assert(catalogRecipe ~= nil)
	local recipe: Rules.Recipe = catalogRecipe
	local function makeRecipe(id: string, shieldLevel: number, costs: { [string]: number }): Rules.Recipe
		local result = table.clone(recipe)
		result.id = id
		result.outputItemType = id
		result.requiredShieldLevel = shieldLevel
		result.costs = costs
		return result
	end
	local function input(): Rules.CraftInput
		return {
			recipe = recipe,
			materials = { Coal = 2, Iron = 1 },
			shieldLevel = 2,
			remainingStock = 3,
			prerequisiteMet = true,
			coalReserved = false,
			requestInFlight = false,
			outputSlotOccupied = false,
		}
	end
	local text = GameConfig.CRAFTING.MENU.TEXT
	local short = input()
	short.materials = {}
	check(Rules.GetCraftState(short).statusText == "Need 2 More Coal", "First shortage follows material order")
	check(Rules.GetCraftState(short).label == "NEED 2 COAL", "Shortage is actionable on craft button")
	check(text.CRAFTING == "CRAFTING…" and text.ROW_READY == "●", "authored ellipsis and ready dot")
	local notifications = GameConfig.CRAFTING.NOTIFICATION
	local expected: { { state: string, labelKey: string, label: string, notificationKey: string?, notification: string? } } =
		{
			{ state = "RequestInFlight", labelKey = "CRAFTING", label = text.CRAFTING },
			{
				state = "ItemWaiting",
				labelKey = "TAKE_ITEM_FIRST",
				label = text.TAKE_ITEM_FIRST,
				notificationKey = "MESSAGE_PICKUP_FIRST",
				notification = notifications.MESSAGE_PICKUP_FIRST,
			},
			{
				state = "LockedByShieldLevel",
				labelKey = "SHIELD_LEVEL",
				label = "GENERATOR LV 2",
				notificationKey = "MESSAGE_LOCKED",
				notification = notifications.MESSAGE_LOCKED,
			},
			{
				state = "OutOfStock",
				labelKey = "OUT_OF_STOCK",
				label = text.OUT_OF_STOCK,
				notificationKey = "MESSAGE_OUT_OF_STOCK",
				notification = notifications.MESSAGE_OUT_OF_STOCK,
			},
			{
				state = "NeedsPreviousTier",
				labelKey = "NEEDS_TIER",
				label = "NEEDS T1",
				notificationKey = "MESSAGE_UPGRADE_PREREQUISITE",
				notification = notifications.MESSAGE_UPGRADE_PREREQUISITE,
			},
			{
				state = "CoalReserved",
				labelKey = "RESERVED",
				label = text.RESERVED,
				notificationKey = "COAL_RESERVED_MESSAGE",
				notification = GameConfig.ONBOARDING_PRESENTATION.COAL_RESERVED_MESSAGE,
			},
			{
				state = "ShortOnMaterials",
				labelKey = "NEED_MATERIAL",
				label = "NEED 1 IRON",
				notificationKey = "MESSAGE_INSUFFICIENT",
				notification = notifications.MESSAGE_INSUFFICIENT,
			},
			{ state = "Ready", labelKey = "CRAFT", label = text.CRAFT },
		}
	local statuses = {
		RequestInFlight = "Crafting\u{2026}",
		ItemWaiting = "Take Your Item First",
		LockedByShieldLevel = "Unlocks at Generator Lv 2",
		OutOfStock = "Out of Stock",
		NeedsPreviousTier = "Craft T1 First",
		CoalReserved = "Coal Reserved for the Generator",
		ShortOnMaterials = "Need 1 More Iron",
		Ready = "Ready to Craft",
	}
	-- All 128 overlapping blocker combinations: the first active blocker wins.
	for mask = 0, 127 do
		local value = input()
		local blockers = {}
		for bit = 0, 6 do
			blockers[bit + 1] = bit32.band(mask, bit32.lshift(1, bit)) ~= 0
		end
		value.requestInFlight = blockers[1]
		value.outputSlotOccupied = blockers[2]
		value.shieldLevel = if blockers[3] then 1 else 2
		value.remainingStock = if blockers[4] then 0 else 3
		value.prerequisiteMet = not blockers[5]
		value.coalReserved = blockers[6]
		value.materials.Iron = if blockers[7] then 0 else 1
		local winner = #expected
		for index, blocked in blockers do
			if blocked then
				winner = index
				break
			end
		end
		local result = Rules.GetCraftState(value)
		local want = expected[winner]
		check(result.statusText == statuses[want.state], `status mask {mask}`)
		check(result.state == want.state, `precedence mask {mask}: {result.state}`)
		check(result.labelKey == want.labelKey and result.label == want.label, `label mask {mask}`)
		check(
			result.notificationKey == want.notificationKey and result.notification == want.notification,
			`notification mask {mask}`
		)
	end
	local value = input()
	value.materials = { Coal = 2 }
	check(Rules.GetCraftState(value).state == "ShortOnMaterials", "absent material counts as zero")
	value.remainingStock = -1
	check(Rules.GetCraftState(value).state == "OutOfStock", "negative stock is depleted")
	for _, itemType in { "LunarTechPickaxeT3", "LunarTechPickaxeT4", "OxygenCapacityUpgradeT1" } do
		local definition = GameConfig.UPGRADES.DEFINITIONS[itemType]
		value = input()
		value.recipe = makeRecipe(itemType, 1, {})
		value.prerequisiteMet = false
		check(
			Rules.GetCraftState(value).label
				== string.format(text.NEEDS_TIER, definition.previousTier or definition.tier - 1),
			`previous tier for {itemType}`
		)
	end
	local hammerRecipe = CraftingCatalog.GetRecipe("RepairHammer")
	assert(hammerRecipe ~= nil)
	-- A held tool (playtest 2026-11-22): the controller sets `owned` while one is in the hotbar.
	value = input()
	value.recipe = hammerRecipe
	value.prerequisiteMet = true
	value.owned = true
	value.remainingStock = 0
	local owned = Rules.GetCraftState(value)
	check(
		owned.state == "Owned"
			and owned.labelKey == "OWNED"
			and owned.label == text.OWNED
			and owned.statusText == text.STATUS_OWNED
			and owned.notification == GameConfig.CRAFTING.NOTIFICATION.MESSAGE_ALREADY_OWNED,
		"an owned hammer reads Owned, even after its owner used the last stock"
	)
	value.owned = false
	check(Rules.GetCraftState(value).state == "OutOfStock", "an unowned hammer with no stock is out of stock")
	-- An upgrade the player already has (or has passed) reads Owned, not "Needs T0".
	local passed = input()
	passed.recipe = makeRecipe("OxygenCapacityUpgradeT1", 1, {})
	passed.prerequisiteMet, passed.owned, passed.remainingStock = false, true, 0
	local passedState = Rules.GetCraftState(passed)
	check(
		passedState.state == "Owned" and passedState.label == text.OWNED and passedState.statusText == text.STATUS_OWNED,
		"an owned upgrade reads Owned ahead of stock and the tier check"
	)
	passed.shieldLevel = 0
	check(Rules.GetCraftState(passed).state == "LockedByShieldLevel", "the generator lock still comes first")
	passed.shieldLevel, passed.owned = 2, nil
	check(Rules.GetCraftState(passed).state == "OutOfStock", "without owned the old order holds")
	value.remainingStock = 1
	value.materials = { Coal = hammerRecipe.costs.Coal }
	check(Rules.GetCraftState(value).state == "Ready", "an unowned hammer with Coal is ready")
	value = input()
	value.recipe = makeRecipe("UnknownUpgrade", 1, {})
	value.prerequisiteMet = false
	local fallback = Rules.GetCraftState(value)
	check(
		fallback.labelKey == "NEEDS_PREVIOUS_TIER" and fallback.label == text.NEEDS_PREVIOUS_TIER,
		"unknown prerequisite has matching fallback key"
	)
	local recipes = CraftingCatalog.GetOrderedRecipes()
	local function ready(r: Rules.Recipe): Rules.CraftState
		local v = input()
		v.recipe = r
		v.shieldLevel = 5
		v.materials =
			{ Coal = 99, Iron = 99, Lunacite = 99, Crimsonite = 99, Silver = 99, Rosalite = 99, Veridite = 99 }
		return Rules.GetCraftState(v)
	end
	-- Everything affordable at level 5: every card shows the ready dot.
	local allReady =
		Rules.BuildLevels(recipes, GameConfig.CRAFTING.MENU.UI.LEVEL_COUNT, 5, ready, { braceletAcquired = true })
	local total = 0
	for _, level in allReady do
		for _, row in level.rows do
			total += 1
			check(row.mark.kind == "Ready" and row.mark.text == text.ROW_READY, "ready dot")
		end
	end
	-- The T1 bracelet is a starter item, so its recipe isn't in the menu (GRANT_ON_ARRIVAL).
	local hiddenCount = if GameConfig.BRACELET_ONBOARDING.GRANT_ON_ARRIVAL then 1 else 0
	check(total == #recipes - hiddenCount, "complete catalog")
	local synthetic: { Rules.Recipe } = {}
	for _, id in { "locked", "blocked", "short", "readyA", "readyB", "waiting", "reserved", "prerequisite" } do
		table.insert(synthetic, makeRecipe(id, 3, {}))
	end
	local function varied(r: Rules.Recipe): Rules.CraftState
		local v = input()
		v.recipe = r
		v.shieldLevel = 3
		if r.id == "locked" then
			v.shieldLevel = 1
		elseif r.id == "blocked" then
			v.remainingStock = 0
		elseif r.id == "short" then
			v.recipe = makeRecipe(r.id, 3, { Iron = 2 })
		elseif r.id == "waiting" then
			v.outputSlotOccupied = true
		elseif r.id == "reserved" then
			v.coalReserved = true
		elseif r.id == "prerequisite" then
			v.prerequisiteMet = false
		end
		return Rules.GetCraftState(v)
	end
	local marked = Rules.BuildLevels(synthetic, 5, 3, varied, { braceletAcquired = true })[3].rows
	check(#marked == #synthetic, "every synthetic recipe sits on level 3")
	local markedById: { [string]: Rules.Row } = {}
	for index, row in marked do
		check(row.recipe.id == synthetic[index].id, `cards keep catalog order whatever their state {index}`)
		markedById[row.recipe.id] = row
	end
	check(markedById.readyA.mark.kind == "Ready" and markedById.readyB.mark.kind == "Ready", "ready cards show the dot")
	check(markedById.short.mark.kind == "None" and markedById.short.mark.text == "", "short has no mark")
	check(markedById.blocked.mark.kind == "Stock" and markedById.blocked.mark.text == "0 LEFT", "out of stock mark")
	check(
		markedById.waiting.mark.kind == "None" and markedById.reserved.mark.kind == "None",
		"waiting and reserved cards have no mark"
	)
	check(
		markedById.prerequisite.mark.kind == "Tier" and markedById.prerequisite.mark.text == text.NEEDS_PREVIOUS_TIER,
		"a missing prerequisite marks the card with its craft label"
	)
	check(markedById.locked.mark.kind == "Lock" and markedById.locked.mark.text == "LV 3", "locked mark")
	check(#Rules.BuildLevels({}, 5, 1, ready, { braceletAcquired = true })[1].rows == 0, "empty catalog")
	local materials = Rules.BuildMaterialRows(recipe, { Coal = 2 }, { Coal = true })
	check(
		#materials == 2 and materials[1].id == "Coal" and materials[2].id == "Iron",
		"material rows follow fabricator material order"
	)
	check(
		materials[1].name == "Coal" and materials[1].have == 2 and materials[1].need == 2 and materials[1].enough,
		"discovered and exactly enough"
	)
	check(
		materials[2].name == "???" and materials[2].have == 0 and materials[2].need == 1 and not materials[2].enough,
		"undiscovered and absent material"
	)
	check(#Rules.BuildMaterialRows(makeRecipe("free", 1, {}), {}, {}) == 0, "no unused materials")
	-- Level tabs (fabricator menu v3).
	local levelCount = GameConfig.CRAFTING.MENU.UI.LEVEL_COUNT
	local function at(r: Rules.Recipe): Rules.CraftState
		local v = input()
		v.recipe = r
		v.materials = { Coal = 99, Iron = 99, Lunacite = 99, Crimsonite = 99 }
		return Rules.GetCraftState(v)
	end
	local levels = Rules.BuildLevels(recipes, levelCount, 2, function(r: Rules.Recipe): Rules.CraftState
		local v = input()
		v.recipe = r
		v.materials = { Coal = 3, Iron = 1 }
		return Rules.GetCraftState(v)
	end, { braceletAcquired = true })
	check(#levels == levelCount, "one entry per generator level")
	local seen = 0
	for index, level in levels do
		check(level.level == index and level.unlocked == (index <= 2), `level {index} lock follows the generator`)
		local previous = -1
		for _, row in level.rows do
			seen += 1
			check(row.recipe.requiredShieldLevel == index, `{row.recipe.id} sits on its generator level`)
			check(row.recipe.index > previous, `level {index} keeps catalog order`)
			previous = row.recipe.index
		end
	end
	local granted = GameConfig.BRACELET_ONBOARDING.GRANT_ON_ARRIVAL
	local braceletPrefix = if granted then "" else "LunarBraceletT1,"
	check(seen == #recipes - (if granted then 1 else 0), "every recipe appears on exactly one level")
	check(
		levels[1].rows[1].recipe.id == (if granted then "SpaceKnife" else "LunarBraceletT1"),
		"level 1 opens in catalog order (the starter bracelet has no recipe)"
	)
	local levelOneIds = {}
	for _, row in levels[1].rows do
		table.insert(levelOneIds, row.recipe.id)
	end
	check(
		table.concat(levelOneIds, ",")
			== (
				if GameConfig.CRASHED_PROBE.ENABLED
					then braceletPrefix .. "SpaceKnife,OxygenCapacityUpgradeT1,RepairHammer,Flare"
					else braceletPrefix .. "SpaceKnife,OxygenCapacityUpgradeT1,RepairHammer"
			),
		"level 1 holds its recipes in catalog order (the Flare too while the Crashed Probe is on)"
	)
	check(levels[1].readyCount == (if granted then 3 else 4) and levels[3].readyCount == 0, "ready counts per level")
	check(levels[3].rows[1].mark.kind == "Lock", "a locked level marks its cards with the level")
	local onboardingLevels = Rules.BuildLevels(recipes, levelCount, 1, at, { braceletAcquired = false })
	if granted then
		check(
			#onboardingLevels[1].rows == #levels[1].rows
				and onboardingLevels[1].rows[1].recipe.id ~= GameConfig.BRACELET_ONBOARDING.RECIPE_ID,
			"with the starter bracelet nothing waits for one"
		)
	else
		check(
			#onboardingLevels[1].rows == 1
				and onboardingLevels[1].rows[1].recipe.id == GameConfig.BRACELET_ONBOARDING.RECIPE_ID,
			"before a bracelet only the T1 bracelet shows"
		)
	end
	check(
		(granted or #onboardingLevels[2].rows == 0) and not onboardingLevels[2].unlocked,
		"other levels are locked (and empty while a bracelet is still to craft)"
	)
	local high = makeRecipe("beyond", 9, {})
	local clamped = Rules.BuildLevels({ high }, 3, 9, at, { braceletAcquired = true })
	check(#clamped == 3 and clamped[3].rows[1].recipe.id == "beyond", "recipes above the last level join it")
	check(Rules.ResolveLevel(levels, 3, "SpaceKnife") == 3, "an existing requested level wins")
	check(Rules.ResolveLevel(levels, 9, "EnergyRifle") == 2, "an unknown level falls back to the selection's level")
	check(Rules.ResolveLevel(levels, nil, nil) == 1, "no selection opens the first unlocked level with something ready")
	local nothingReady = Rules.BuildLevels(recipes, levelCount, 2, function(r: Rules.Recipe): Rules.CraftState
		local v = input()
		v.recipe = r
		v.materials = {}
		return Rules.GetCraftState(v)
	end, { braceletAcquired = true })
	check(Rules.ResolveLevel(nothingReady, nil, nil) == 1, "nothing ready opens level 1")
	check(Rules.ResolveLevelSelection(levels[2], "EnergyRifle") == "EnergyRifle", "selection kept on its level")
	check(
		Rules.ResolveLevelSelection(levels[2], "SpaceKnife") == levels[2].rows[1].recipe.id,
		"selection moves to the first card"
	)
	local emptyLevel: Rules.Level = { level = 2, unlocked = false, rows = {}, readyCount = 0 }
	check(Rules.ResolveLevelSelection(emptyLevel, "SpaceKnife") == nil, "an empty level selects nothing")
	check(Rules.ResolveLevelSelection(nil, "SpaceKnife") == nil, "no level selects nothing")
	-- Level 1 also holds the Flare; with its blueprint not found, Rosalite adds no chip.
	local resources = Rules.BuildResourceRows(
		levels[1].rows,
		{ Coal = 3 },
		{ Coal = true },
		{ Flare = false, MedGel = false, Scanner = false }
	)
	check(
		#resources == 2 and resources[1].id == "Coal" and resources[2].id == "Iron",
		"resource bar lists the level's materials in fabricator order"
	)
	check(resources[1].count == 3 and resources[1].discovered and resources[1].name == "Coal", "discovered count")
	check(
		resources[2].count == 0 and not resources[2].discovered and resources[2].name == "???",
		"undiscovered material reads ???"
	)
	local lateResources = Rules.BuildResourceRows(levels[5].rows, {}, { Lunacite = true, Crimsonite = true })
	check(
		#lateResources == 2 and lateResources[1].id == "Lunacite" and lateResources[2].id == "Crimsonite",
		"level 5 needs Lunacite and Crimsonite"
	)
	check(#Rules.BuildResourceRows({}, {}, {}) == 0, "an empty level has no resources")

	-- Blueprint recipes (docs/specs/exploration-content.md): locked with a reason until the crew
	-- finds the blueprint, and their materials join the resource bar only then (or once owned).
	local blueprints = GameConfig.CACHES.BLUEPRINTS.DEFINITIONS
	local blueprintCosts: { { recipeId: string, materialId: string, amount: number } } = {
		{ recipeId = "Flare", materialId = "Rosalite", amount = 1 },
		{ recipeId = "MedGel", materialId = "Veridite", amount = 1 },
		{ recipeId = "Scanner", materialId = "Silver", amount = 2 },
	}
	for _, cost in blueprintCosts do
		local recipeId, materialId, amount = cost.recipeId, cost.materialId, cost.amount
		local blueprintRecipe = assert(CraftingCatalog.GetRecipe(recipeId))
		check(blueprintRecipe.requiresBlueprint == recipeId, `{recipeId} needs its blueprint`)
		local onlyCost = true
		for id, need in blueprintRecipe.costs do
			onlyCost = onlyCost and id == materialId and need == amount
		end
		check(onlyCost and blueprintRecipe.costs[materialId] == amount, `{recipeId} costs {amount} {materialId}`)
		local locked = input()
		locked.recipe = blueprintRecipe
		locked.shieldLevel = blueprintRecipe.requiredShieldLevel
		locked.materials = { [materialId] = amount }
		locked.blueprintFound = false
		local lockedState = Rules.GetCraftState(locked)
		check(
			lockedState.state == "NeedsBlueprint"
				and lockedState.labelKey == "NEEDS_BLUEPRINT"
				and lockedState.label == text.NEEDS_BLUEPRINT
				and lockedState.statusText == string.format(text.STATUS_BLUEPRINT, blueprints[recipeId].siteName)
				and lockedState.notification == notifications.MESSAGE_BLUEPRINT_REQUIRED,
			`{recipeId} is locked with its site as the reason`
		)
		locked.shieldLevel = blueprintRecipe.requiredShieldLevel - 1
		check(Rules.GetCraftState(locked).state == "LockedByShieldLevel", `{recipeId} shows the generator level first`)
		locked.shieldLevel = blueprintRecipe.requiredShieldLevel
		locked.blueprintFound = true
		check(Rules.GetCraftState(locked).state == "Ready", `{recipeId} is craftable once the blueprint is found`)
		locked.blueprintFound = nil
		check(Rules.GetCraftState(locked).state == "Ready", `{recipeId} treats a missing flag as found`)
		locked.materials = {}
		local shortState = Rules.GetCraftState(locked)
		check(
			shortState.state == "ShortOnMaterials"
				and shortState.statusText
					== string.format(text.STATUS_SHORT, amount, text.MATERIAL_NAMES[materialId]),
			`{recipeId} names its missing material`
		)
		locked.remainingStock = 0
		locked.blueprintFound = false
		check(Rules.GetCraftState(locked).state == "NeedsBlueprint", `{recipeId} shows the blueprint before stock`)

		local costRows = Rules.BuildMaterialRows(blueprintRecipe, { [materialId] = amount }, {})
		check(
			#costRows == 1
				and costRows[1].id == materialId
				and costRows[1].need == amount
				and costRows[1].enough
				and costRows[1].name == "???",
			`{recipeId} has one cost row, masked until the material is discovered`
		)
		costRows = Rules.BuildMaterialRows(blueprintRecipe, {}, { [materialId] = true })
		check(
			costRows[1].name == text.MATERIAL_NAMES[materialId] and not costRows[1].enough,
			`{recipeId} cost row names a discovered material`
		)
	end
	check(not input().recipe.requiresBlueprint, "an ordinary recipe needs no blueprint")
	local ordinary = input()
	ordinary.blueprintFound = false
	check(Rules.GetCraftState(ordinary).state == "Ready", "the blueprint flag never locks an ordinary recipe")

	local blueprintLevels = Rules.BuildLevels(recipes, levelCount, 4, function(r: Rules.Recipe): Rules.CraftState
		local v = input()
		v.recipe = r
		v.shieldLevel = 4
		v.materials = { Coal = 99, Iron = 99, Lunacite = 99, Rosalite = 99, Veridite = 99, Silver = 99 }
		v.blueprintFound = false
		return Rules.GetCraftState(v)
	end, { braceletAcquired = true })
	local flareLevel = assert(CraftingCatalog.GetRecipe("Flare")).requiredShieldLevel
	for level, recipeId in { [flareLevel] = "Flare", [3] = "MedGel", [4] = "Scanner" } do
		local found = false
		for _, row in blueprintLevels[level].rows do
			if row.recipe.id == recipeId then
				found = true
				check(
					row.mark.kind == "Lock" and row.mark.text == text.ROW_BLUEPRINT,
					`{recipeId} card carries the blueprint lock tag`
				)
			end
		end
		check(found, `{recipeId} shows on level {level} while locked`)
	end
	local noneFound = { Flare = false, MedGel = false, Scanner = false }
	-- The Flare's level (1 with the Crashed Probe, else 2) also needs Coal and Iron.
	local levelOne = blueprintLevels[flareLevel].rows
	local hidden = Rules.BuildResourceRows(levelOne, { Coal = 1 }, {}, noneFound)
	check(
		#hidden == 2 and hidden[1].id == "Coal" and hidden[2].id == "Iron",
		"a locked blueprint recipe adds no chip to the resource bar"
	)
	local ownedChips = Rules.BuildResourceRows(levelOne, { Rosalite = 2 }, { Rosalite = true }, noneFound)
	check(
		#ownedChips == 3
			and ownedChips[3].id == "Rosalite"
			and ownedChips[3].count == 2
			and ownedChips[3].name == "Rosalite",
		"owning the material shows its chip, after the level's others"
	)
	local unlocked = Rules.BuildResourceRows(levelOne, {}, {}, { Flare = true, MedGel = false, Scanner = false })
	check(
		#unlocked == 3 and unlocked[3].id == "Rosalite" and unlocked[3].name == "???",
		"finding the blueprint shows the chip, masked until the ore is discovered"
	)
	check(#Rules.BuildResourceRows(levelOne, {}, {}) == 3, "without blueprint flags every cost shows")
	local levelFour = Rules.BuildResourceRows(blueprintLevels[4].rows, {}, {}, { Scanner = true })
	check(
		#levelFour == 2 and levelFour[1].id == "Lunacite" and levelFour[2].id == "Silver",
		"level 4 lists Lunacite then Silver"
	)
	local mostChips = 0
	for _, level in blueprintLevels do
		mostChips = math.max(mostChips, #Rules.BuildResourceRows(level.rows, {}, {}))
	end
	check(mostChips == 3, "no level ever shows more than three resource chips")
	check(GameConfig.CRAFTING.MENU.SCREEN_GUI_NAME == "FabricatorUI", "screen name")
	check(
		GameConfig.CRAFTING.MENU.CAMERA.PREVIEW_MIN.X == 0.3 and GameConfig.CRAFTING.MENU.CAMERA.PREVIEW_MAX.X == 0.7,
		"center forty percent"
	)
	return { casesTested = cases }
end

return table.freeze(Tests)
