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
	value = input()
	value.recipe = hammerRecipe
	value.prerequisiteMet = false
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
	value.prerequisiteMet = true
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
		v.materials = { Coal = 99, Iron = 99, Lunacite = 99, Crimsonite = 99 }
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
	check(total == #recipes, "complete catalog")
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
	check(seen == #recipes, "every recipe appears on exactly one level")
	check(levels[1].rows[1].recipe.id == "LunarBraceletT1", "level 1 opens on the bracelet (catalog order)")
	local levelOneIds = {}
	for _, row in levels[1].rows do
		table.insert(levelOneIds, row.recipe.id)
	end
	check(
		table.concat(levelOneIds, ",") == "LunarBraceletT1,SpaceKnife,OxygenCapacityUpgradeT1,RepairHammer",
		"level 1 holds the four Level 1 recipes, hammer included"
	)
	check(levels[1].readyCount == 4 and levels[3].readyCount == 0, "ready counts per level")
	check(levels[3].rows[1].mark.kind == "Lock", "a locked level marks its cards with the level")
	local onboardingLevels = Rules.BuildLevels(recipes, levelCount, 1, at, { braceletAcquired = false })
	check(
		#onboardingLevels[1].rows == 1
			and onboardingLevels[1].rows[1].recipe.id == GameConfig.BRACELET_ONBOARDING.RECIPE_ID,
		"before a bracelet only the T1 bracelet shows"
	)
	check(#onboardingLevels[2].rows == 0 and not onboardingLevels[2].unlocked, "other levels are empty and locked")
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
	check(Rules.ResolveLevelSelection(onboardingLevels[2], "SpaceKnife") == nil, "an empty level selects nothing")
	check(Rules.ResolveLevelSelection(nil, "SpaceKnife") == nil, "no level selects nothing")
	local resources = Rules.BuildResourceRows(levels[1].rows, { Coal = 3 }, { Coal = true })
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
	check(GameConfig.CRAFTING.MENU.SCREEN_GUI_NAME == "FabricatorUI", "screen name")
	check(
		GameConfig.CRAFTING.MENU.CAMERA.PREVIEW_MIN.X == 0.3 and GameConfig.CRAFTING.MENU.CAMERA.PREVIEW_MAX.X == 0.7,
		"center forty percent"
	)
	return { casesTested = cases }
end

return table.freeze(Tests)
