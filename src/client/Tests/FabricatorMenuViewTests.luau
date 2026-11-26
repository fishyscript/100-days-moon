--!strict
-- Offline behaviour checks for the fabricator menu v3 view (tools/fabricator-menu/run-tests.mjs).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Layout = require(script.Parent.Parent.UI.FabricatorMenuLayout)
local View = require(script.Parent.Parent.UI.FabricatorMenuView)
local Tests = {}

-- The blueprint field items have no hotbar icon yet, so their cards use the fallback icon.
local NO_ICON_YET: { [string]: boolean } = { Flare = true, MedGel = true, Scanner = true }

function Tests.Run(fireFocus: (() -> ())?): { casesTested: number }
	assert(type(View.new) == "function", "FabricatorMenuView must bind the code-built menu")
	local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
	local Catalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
	local Rules = require(ReplicatedStorage.Shared.Modules.FabricatorMenuRules)
	local menu = Config.CRAFTING.MENU
	local cases = 0
	local function check(value: boolean, message: string): ()
		assert(value, message)
		cases += 1
	end
	local source = Players.LocalPlayer.PlayerGui:FindFirstChild("FabricatorUI") :: ScreenGui
	local layout = Layout.new(Players.LocalPlayer.PlayerGui, menu)
	local gui = layout.gui
	local template = layout.list:FindFirstChild("CardTemp") :: ImageButton
	local card = template:FindFirstChild("Card") :: Frame?
	assert(card and card.AnchorPoint == Vector2.new(0.5, 0.5), "Cards need a fixed input slot with a centred Card")
	assert(
		(card:FindFirstChildOfClass("UIStroke") :: UIStroke).BorderStrokePosition == Enum.BorderStrokePosition.Inner,
		"Card borders stay inside"
	)
	check(source.Parent == nil, "Stale same-name ScreenGui is removed")
	local selections, levels, crafts, backs, rejections = {}, {}, 0, 0, {}
	local view = View.new(layout, {
		selectLevel = function(level: number): ()
			table.insert(levels, level)
		end,
		selectRecipe = function(id: string): ()
			table.insert(selections, id)
		end,
		craft = function(): ()
			crafts += 1
		end,
		back = function(): ()
			backs += 1
		end,
		reject = function(message: string): ()
			table.insert(rejections, message)
		end,
	})
	local function at(path: string): any
		local current: Instance = gui
		for _, name in string.split(path, ".") do
			current = assert(current:FindFirstChild(name), path)
		end
		return current
	end
	local recipe = assert(Catalog.GetRecipe("SpaceKnife"))
	local input: Rules.CraftInput = {
		recipe = recipe,
		materials = { Coal = 3, Iron = 1, Lunacite = 0, Crimsonite = 0 },
		shieldLevel = 2,
		remainingStock = 2,
		prerequisiteMet = true,
		coalReserved = false,
		requestInFlight = false,
		outputSlotOccupied = false,
	}
	local discovered: { [string]: boolean } = { Coal = true, Iron = true }
	local function snapshot(braceletAcquired: boolean, level: number, selected: Rules.Recipe): View.Snapshot
		local built = Rules.BuildLevels(
			Catalog.GetOrderedRecipes(),
			menu.UI.LEVEL_COUNT,
			input.shieldLevel,
			function(other: Rules.Recipe): Rules.CraftState
				local item = table.clone(input)
				item.recipe = other
				return Rules.GetCraftState(item)
			end,
			{ braceletAcquired = braceletAcquired }
		)
		local state = table.clone(input)
		state.recipe = selected
		return {
			levels = built,
			level = level,
			selectedRecipeId = selected.id,
			craftState = Rules.GetCraftState(state),
			costs = Rules.BuildMaterialRows(selected, input.materials, discovered),
			resources = Rules.BuildResourceRows(built[level].rows, input.materials, discovered),
			onboarding = not braceletAcquired,
		}
	end
	local function render(): View.Snapshot
		local value = snapshot(true, recipe.requiredShieldLevel, recipe)
		view:Render(value)
		local open = value.levels[value.level]
		for index, row in open.rows do
			local root = at("Main.GridF.ScrollingFrame." .. row.recipe.id)
			check(root.Visible and root.LayoutOrder == index, "Cards keep catalog order")
			check(root:GetAttribute("RecipeId") == row.recipe.id, "Cards carry their recipe id")
			check(root:GetAttribute("MarkKind") == row.mark.kind, "Card mark kind")
			check(
				if row.mark.kind == "Ready"
					then root.Card.ModelM.MarkH.Dot.Visible and not root.Card.ModelM.MarkH.TagF.Visible
					elseif row.mark.kind == "None" then not root.Card.ModelM.MarkH.TagF.Visible
					else root.Card.ModelM.MarkH.TagF.T.Text == Layout.DisplayCopy(row.mark.text),
				"Card dot or tag"
			)
			-- Only the three field items with no icon yet show the configured fallback icon, so a
			-- lost icon for any other item still fails.
			local icons = require(ReplicatedStorage.Shared.Config.HUDConfig).HOTBAR.ITEM_ICONS :: { [string]: string }
			local expectedIcon = icons[row.recipe.outputItemType]
			if expectedIcon == nil and NO_ICON_YET[row.recipe.outputItemType] then
				expectedIcon = icons[menu.UI.FALLBACK_ICON_ITEM_TYPE]
			end
			check(
				expectedIcon ~= nil and root.Card.ModelM.IconI.Image == expectedIcon,
				`Card shows the colour icon ({row.recipe.outputItemType})`
			)
			check(root.FabricatorTouchMinimum.MinSize.Y >= 44, "Card touch minimum")
		end
		for _, other in Catalog.GetOrderedRecipes() do
			if other.requiredShieldLevel ~= value.level then
				local root = layout.list:FindFirstChild(other.id)
				check(root == nil or not (root :: GuiObject).Visible, "Only the open level's cards show")
			end
		end
		for _, material in value.costs do
			local row = at("Main.DetailsF.BodyH.CostsH." .. material.id)
			check(
				row.NameT.Text == material.name and row.ValueH.ValueT.Text == `{material.have} / {material.need}`,
				"Cost have/need and discovery"
			)
			check(row:GetAttribute("Enough") == material.enough, "Enough/short cost row")
		end
		for _, resource in value.resources do
			local chip = at("Main.ResourcesF.ChipsH." .. resource.id)
			check(chip.Visible and chip.ContentH.CountT.Text == tostring(resource.count), "Resource bar counts")
		end
		return value
	end
	for _, size in { Vector2.new(1920, 1080), Vector2.new(1024, 768), Vector2.new(844, 390), Vector2.new(667, 375) } do
		local m = Layout.GetMetrics(size, menu.UI)
		check(m.PANEL_Y + m.PANEL_HEIGHT <= m.BUTTON_Y, "Panels end above Exit")
		check(m.BUTTON_Y + m.BUTTON_HEIGHT <= size.Y, "Exit fits the screen")
		check(
			m.SIDE_MARGIN * 2 + m.LEVELS_WIDTH + m.GRID_WIDTH + m.DETAILS_WIDTH + m.COLUMN_GAP * 2 <= size.X + 0.5,
			"Columns fit the width"
		)
		check(m.GRID_WIDTH >= menu.UI.MIN_GRID_PIXELS - 0.5 or m.LEVELS_WIDTH > 0, "Grid keeps its minimum")
		check(m.TAB_HEIGHT >= 44 and m.CRAFT_HEIGHT >= 44 and m.BUTTON_HEIGHT >= 44, "Touch floors")
		check(m.CARD_TEXT >= 11 and m.TAB_SUB_TEXT >= 11 and m.BADGE_TEXT >= 11, "Text floors")
		check((m.COMPACT == 1) == (size.Y < menu.UI.COMPACT_MAX_HEIGHT), "Compact details on short screens")
	end
	for _, path in
		{
			"DimF",
			"Main.ResourcesF.LineL",
			"Main.ResourcesF.ChipsH.MaterialTemp.ContentH.IconI",
			"Main.LevelsF.HeadingT",
			"Main.LevelsF.ListH.Level1.Card.LevelT",
			"Main.LevelsF.ListH.Level5.Card.MarkH.LockI",
			"Main.GridF.ScrollingFrame.CardTemp.Selected",
			"Main.GridF.ScrollingFrame.CardTemp.Card.ModelM.IconI",
			"Main.GridF.ScrollingFrame.CardTemp.Card.ModelM.MarkH.TagF.T",
			"Main.DetailsF.BodyH.TopH.InfoH.TypeRowH.LevelBadge.T",
			"Main.DetailsF.BodyH.TopH.ModelM.IconI",
			"Main.DetailsF.BodyH.StockT.ValueT",
			"Main.DetailsF.BodyH.CostsH.HeaderH.StockT",
			"Main.DetailsF.BodyH.CostsH.CostTemp.Track.Fill",
			"Main.DetailsF.CraftB.T",
			"ExitB.T",
		}
	do
		check(at(path) ~= nil, "Approved tree: " .. path)
	end
	check(not gui.Enabled and not gui.ResetOnSpawn and gui.IgnoreGuiInset, "Builder screen contract")
	check(
		gui.ScreenInsets == Enum.ScreenInsets.DeviceSafeInsets
			and gui.SafeAreaCompatibility == Enum.SafeAreaCompatibility.None,
		"Full-screen main respects device safe bounds without extension"
	)
	render()
	view:SetVisible(true)
	task.wait(2)
	check(at("Main.DetailsF.BodyH.TopH.InfoH.NameT").Text == string.upper(recipe.displayName), "Selected name")
	check(at("Main.DetailsF.BodyH.TopH.InfoH.TypeRowH.TypeT").Text == string.upper(recipe.displayType), "Selected type")
	check(at("Main.DetailsF.BodyH.TopH.InfoH.TypeRowH.LevelBadge.T").Text == "Lv 1", "Level badge")
	check(at("Main.DetailsF.BodyH.StockT.ValueT").Text == "2 Left", "Stock bar")
	check(
		at("Main.GridF.HeadingT").Text == "LEVEL 1" and at("Main.GridF.SubT").Text == menu.TEXT.GRID_SUBTITLE,
		"Grid heading"
	)
	check(at("Main.DetailsF.CraftB.T").Text == "[E] Craft", "Ready keyboard label")
	check(at("ExitB.T").Text == "[Q] Exit", "Exit keyboard label")
	check(at("Main.DetailsF.CraftB.FabricatorTouchMinimum").MinSize.Y == 44, "Craft touch minimum")
	check(at("ExitB.FabricatorTouchMinimum").MinSize.Y == 44, "Exit touch minimum")
	check(at("ExitB.Border").Color == menu.UI.COLORS.RED, "Exit is drawn red")
	local levelOneCount = 0
	for _, levelRecipe in Catalog.GetOrderedRecipes() do
		-- The starter bracelet's recipe isn't offered (BRACELET_ONBOARDING.GRANT_ON_ARRIVAL).
		local hidden = Config.BRACELET_ONBOARDING.GRANT_ON_ARRIVAL
			and levelRecipe.id == Config.BRACELET_ONBOARDING.RECIPE_ID
		if levelRecipe.requiredShieldLevel == 1 and not hidden then
			levelOneCount += 1
		end
	end
	check(at("Main.LevelsF.ListH.Level1.Card.SubT").Text == `{levelOneCount} Items`, "Unlocked tab counts its items")
	check(at("Main.LevelsF.ListH.Level1.Card.MarkH.Dot").Visible, "A level with something ready shows the dot")
	check(at("Main.LevelsF.ListH.Level3.Card.SubT").Text == menu.TEXT.LEVEL_LOCKED, "Locked tab")
	check(at("Main.LevelsF.ListH.Level3.Card.MarkH.LockI").Visible, "Locked tab shows the lock")
	check(at("Main.LevelsF.ListH.Level1.Card").BackgroundColor3 == menu.UI.COLORS.WHITE, "Open tab is light")
	view:Activate("Select", "OxygenCapacityUpgradeT1")
	check(selections[1] == "OxygenCapacityUpgradeT1", "Card selection intent")
	view:Activate("Level", 3)
	check(levels[1] == 3, "Level tab intent")
	view:Activate("Level", 99)
	check(#levels == 1, "Unknown levels are ignored")
	view:Activate("Craft")
	check(crafts == 1, "Ready sends one intent")
	local scenarios: { { state: string, field: string, value: any } } = {
		{ state = "ShortOnMaterials", field = "materials", value = {} },
		{ state = "LockedByShieldLevel", field = "shieldLevel", value = 0 },
		{ state = "OutOfStock", field = "remainingStock", value = 0 },
		{ state = "NeedsPreviousTier", field = "prerequisiteMet", value = false },
		{ state = "CoalReserved", field = "coalReserved", value = true },
		{ state = "RequestInFlight", field = "requestInFlight", value = true },
		{ state = "ItemWaiting", field = "outputSlotOccupied", value = true },
	}
	for _, scenario in scenarios do
		local mutable = input :: any
		local previous = mutable[scenario.field]
		mutable[scenario.field] = scenario.value
		render()
		check(at("Main.DetailsF.CraftB"):GetAttribute("CraftState") == scenario.state, scenario.state .. " rendered")
		task.wait(0.3)
		check(at("Main.DetailsF.CraftB").BackgroundColor3 == menu.UI.COLORS.BLACK, "Blocked dark fill")
		check(
			at("Main.GridF.ScrollingFrame." .. recipe.id).Card.NameT.TextTransparency == 0,
			scenario.state .. ": the selected card stays readable even when unavailable"
		)
		check(at("Main.DetailsF.CraftB.T").TextColor3 == menu.UI.COLORS.WHITE, "Blocked label colour")
		view:Activate("Craft")
		check(crafts == 1, scenario.state .. " must not send")
		mutable[scenario.field] = previous
	end
	check(#rejections == 6, "In-flight silently ignores; six blocked states notify")
	-- Blocked labels carry the reason in Title Case.
	input.materials = { Coal = 3 }
	render()
	check(at("Main.DetailsF.CraftB.T").Text == "Need 1 Iron", "Short label")
	input.materials = { Coal = 3, Iron = 1, Lunacite = 0, Crimsonite = 0 }
	local hammer = assert(Catalog.GetRecipe("RepairHammer"))
	-- A held tool in the hotbar reads Owned (playtest 2026-11-22: the hammer is a hotbar tool).
	input.owned, input.remainingStock = true, 0
	local owned = snapshot(true, 1, hammer)
	view:Render(owned)
	check(at("Main.DetailsF.CraftB.T").Text == "Owned", "Owned label")
	check(
		at("Main.GridF.ScrollingFrame.RepairHammer").Card.ModelM.MarkH.TagF.T.Text == "Owned",
		"An owned hammer's card is tagged Owned"
	)
	check(at("Main.DetailsF.BodyH.StockT.ValueT").Text == "0 Left", "Empty stock")
	input.owned, input.prerequisiteMet, input.remainingStock = nil, true, 2
	local pickaxe = assert(Catalog.GetRecipe("LunarTechPickaxeT3"))
	local locked = snapshot(true, 3, pickaxe)
	view:Render(locked)
	check(at("Main.GridF.HeadingT").Text == "LEVEL 3", "Locked level heading")
	check(
		at("Main.GridF.SubT").Text == string.format(menu.TEXT.GRID_SUBTITLE_LOCKED, 3),
		"Locked level explains how to unlock"
	)
	check(at("Main.DetailsF.CraftB.T").Text == "Generator Lv 3", "Locked craft label says Generator")
	check(
		at("Main.GridF.ScrollingFrame.OxygenCapacityUpgradeT2").Card.ModelM.MarkH.TagF.T.Text == "Lv 3",
		"Locked cards are tagged with their level"
	)
	check(
		at("Main.GridF.ScrollingFrame.OxygenCapacityUpgradeT2").Card.ModelM.IconI.ImageTransparency
			== menu.UI.ALPHA.DISABLED,
		"Unselected locked cards dim"
	)
	check(at("Main.LevelsF.ListH.Level3.Card").BackgroundColor3 == menu.UI.COLORS.WHITE, "Open locked tab is light")
	check(not at("Main.LevelsF.ListH.Level3.Card.MarkH.LockI").Visible, "The open tab hides its lock")
	view:Activate("Back")
	check(backs == 1, "Back intent")
	view:SetVisible(false)
	task.wait(0.3)
	view:Activate("Craft")
	check(crafts == 1, "Closed menu must not send")
	render()
	view:SetVisible(true)
	task.wait(0.02)
	render() -- A ready snapshot queues while the opening is still noninteractive.
	task.wait(1)
	check(layout.craftText.Text == "[E] Craft", "Queued ready snapshot retains the inline keyboard hint")
	view:SetVisible(false)
	task.wait(0.3)
	local failures: { string } = {}
	local function regression(value: boolean, message: string): ()
		if not value then
			table.insert(failures, message)
		end
		cases += 1
	end
	render()
	view:SetVisible(true)
	task.wait(0.02)
	-- The offline harness supplies a focus event; native focus acceptance is separate.
	if fireFocus then
		fireFocus()
	end
	task.wait(1)
	view:Activate("Craft")
	regression(crafts == 2, "Focus loss during open must not strand interaction")
	view:SetVisible(false)
	task.wait(0.02)
	if fireFocus then
		fireFocus()
	end
	task.wait(0.3)
	regression(not gui.Enabled, "Focus loss during close must finish hiding")
	view:SetVisible(true)
	task.wait(1)
	view:SetVisible(false)
	task.wait(0.02)
	Players.LocalPlayer:SetAttribute("ReducedHudMotion", true)
	task.wait(0.3)
	regression(not gui.Enabled, "Reduced motion during close must finish hiding")
	Players.LocalPlayer:SetAttribute("ReducedHudMotion", false)
	-- The bracelet-only onboarding menu exists only while the bracelet is crafted
	-- (BRACELET_ONBOARDING.GRANT_ON_ARRIVAL off).
	if not Config.BRACELET_ONBOARDING.GRANT_ON_ARRIVAL then
		local bracelet = assert(Catalog.GetRecipe("LunarBraceletT1"))
		discovered = {}
		local onboarding = snapshot(false, 1, bracelet)
		view:Render(onboarding)
		check(not at("Main.GridF.ScrollingFrame.SpaceKnife").Visible, "Onboarding hides other recipes")
		check(at("Main.GridF.ScrollingFrame.LunarBraceletT1").Visible, "Onboarding bracelet retained")
		check(at("Main.GridF.SubT").Text == menu.TEXT.GRID_SUBTITLE_ONBOARDING, "Onboarding subtitle")
		check(at("Main.LevelsF.ListH.Level1.Card.SubT").Text == menu.TEXT.LEVEL_ITEM, "One item reads singular")
		check(
			string.find(at("Main.DetailsF.BodyH.CostsH.Coal.NameT").Text, "???", 1, true) ~= nil,
			"Undiscovered material stays masked"
		)
		check(
			at("Main.ResourcesF.ChipsH.Coal.ContentH.IconI").ImageColor3 == menu.UI.COLORS.BLACK,
			"Undiscovered ore is a silhouette"
		)
		check(not at("Main.ResourcesF.ChipsH.Iron").Visible, "The bar lists only the open level's materials")
	end
	discovered = { Coal = true, Iron = true }
	-- Compact (phone) details: preview beside the name, stock beside the Costs heading.
	layout.Resize(Vector2.new(844, 390))
	check(layout.compact, "Phone uses compact details")
	check(not at("Main.DetailsF.BodyH.StockT").Visible, "Compact hides the stock bar")
	check(at("Main.DetailsF.BodyH.CostsH.HeaderH.StockT").Visible, "Compact shows inline stock")
	check(not at("Main.LevelsF.SubT").Visible, "Compact drops the levels subtitle")
	check(
		at("Main.DetailsF.BodyH.TopH.UIListLayout").FillDirection == Enum.FillDirection.Horizontal,
		"Compact preview sits beside the name"
	)
	layout.Resize(Vector2.new(1920, 1080))
	check(not layout.compact and at("Main.DetailsF.BodyH.StockT").Visible, "Desktop shows the stock bar")
	check(
		layout.metrics.CARD_COLUMNS == 4 and layout.metrics.CARD_W > 190,
		"Desktop grid fits four wide cards like the draft"
	)
	-- The view tells the layout how many cards the largest level has, so a 1365 x 768 window
	-- keeps one card size on every level. The Flare's level is the largest (five cards: level 1
	-- with the Crashed Probe on, else level 2); its fifth card takes a second row there.
	view:Render(snapshot(true, 1, recipe))
	layout.Resize(Vector2.new(1365, 768))
	-- Without the starter bracelet's recipe (GRANT_ON_ARRIVAL) level 1 has one card fewer.
	local cardsPerLevel: { [number]: number } = {}
	for _, levelRecipe in Catalog.GetOrderedRecipes() do
		if
			not (Config.BRACELET_ONBOARDING.GRANT_ON_ARRIVAL and levelRecipe.id == Config.BRACELET_ONBOARDING.RECIPE_ID)
		then
			local level = math.clamp(levelRecipe.requiredShieldLevel, 1, menu.UI.LEVEL_COUNT)
			cardsPerLevel[level] = (cardsPerLevel[level] or 0) + 1
		end
	end
	local largest = 0
	for _, count in cardsPerLevel do
		largest = math.max(largest, count)
	end
	check(layout.cardCount == largest and layout.metrics.CARD_COLUMNS == 4, "Four columns fit the largest level")
	view:Render(snapshot(true, 3, assert(Catalog.GetRecipe("LunarTechPickaxeT3"))))
	layout.Resize(Vector2.new(1365, 768))
	check(layout.metrics.CARD_COLUMNS == 4, "Switching tabs keeps the card size")
	layout.Resize(Vector2.new(1024, 768))
	check(layout.metrics.CARD_COLUMNS == 3, "Tablet grid uses three columns like the draft")
	layout.Resize(Vector2.new(844, 390))
	-- A phone has no room for a second row, so the layout's own rule (smaller cards beat a
	-- scroll) puts the largest level's cards in one row (four with the starter bracelet). The draft had four (verify with the artist).
	check(
		layout.metrics.CARD_COLUMNS == math.max(largest, 4) and layout.metrics.CARD_W >= menu.UI.MIN_TARGET_PIXELS,
		"Phone grid fits the largest level's cards in one row of tappable cards"
	)
	layout.Resize()
	Players.LocalPlayer:SetAttribute("ReducedHudMotion", true)
	local positions: { [string]: UDim2 } = {}
	for _, panel in menu.MOTION.PANELS do
		positions[panel.NAME] = (gui:FindFirstChild(panel.NAME, true) :: GuiObject).Position
	end
	view:SetVisible(true)
	task.wait(0.04)
	for name, position in positions do
		check(
			(gui:FindFirstChild(name, true) :: GuiObject).Position == position,
			"Reduced motion must not slide " .. name
		)
	end
	task.wait(0.2)
	check(at("Main.DetailsF.CraftB.FabricatorMenuMotionScale").Scale == 1, "Reduced motion must not scale")
	view:SetVisible(false)
	task.wait(0.2)
	Players.LocalPlayer:SetAttribute("ReducedHudMotion", false)
	view:Destroy()
	gui:Destroy()
	assert(#failures == 0, table.concat(failures, "; "))
	return { casesTested = cases }
end
return Tests
