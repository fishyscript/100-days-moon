--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Layout = require(script.Parent.Parent.UI.FabricatorMenuLayout)
local View = require(script.Parent.Parent.UI.FabricatorMenuView)
local Tests = {}

function Tests.Run(fireFocus: (() -> ())?): { casesTested: number }
	assert(type(View.new) == "function", "FabricatorMenuView must bind the code-built menu")
	local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
	local Catalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
	local Rules = require(ReplicatedStorage.Shared.Modules.FabricatorMenuRules)
	local cases = 0
	local function check(value: boolean, message: string): ()
		assert(value, message)
		cases += 1
	end
	local source = Players.LocalPlayer.PlayerGui:FindFirstChild("FabricatorUI") :: ScreenGui
	local layout = Layout.new(Players.LocalPlayer.PlayerGui, Config.CRAFTING.MENU)
	local gui = layout.gui
	local template = layout.list:FindFirstChild("ItemTemp") :: ImageButton
	local card = template:FindFirstChild("Card") :: Frame?
	assert(card and card.AnchorPoint == Vector2.new(0.5, 0.5), "Rows need a fixed input slot with a centered Card")
	assert(
		(card:FindFirstChildOfClass("UIStroke") :: UIStroke).BorderStrokePosition == Enum.BorderStrokePosition.Inner,
		"Card borders stay inside"
	)
	check(source.Parent == nil, "Stale same-name ScreenGui is removed")
	local selections, crafts, backs, rejections = {}, 0, 0, {}
	local view = View.new(layout, {
		filter = function(_id: string): () end,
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
		materials = { Coal = 999, Iron = 999, Lunacite = 999, Crimsonite = 999 },
		shieldLevel = 5,
		remainingStock = 2,
		prerequisiteMet = true,
		coalReserved = false,
		requestInFlight = false,
		outputSlotOccupied = false,
	}
	local function render(): ()
		local state = Rules.GetCraftState(input)
		local groups, errors = Rules.BuildList(
			Catalog.GetOrderedRecipes(),
			Config.CRAFTING.MENU.CATEGORIES,
			function(other: Rules.Recipe): Rules.CraftState
				local item = table.clone(input)
				item.recipe = other
				return Rules.GetCraftState(item)
			end,
			{ braceletAcquired = true }
		)
		check(#errors == 0, "Catalog categories must validate")
		view:Render({
			groups = groups,
			selectedRecipeId = recipe.id,
			craftState = state,
			materials = Rules.BuildMaterialRows(recipe, input.materials, { Coal = true, Iron = true }),
		})
		local order = 0
		for _, group in groups do
			order += 1
			local header = at("Main.ListF.ScrollingFrame.Category_" .. group.id)
			check(
				header.Visible
					and header.T.Text == string.gsub(
						Layout.DisplayCopy(group.title),
						".",
						"%0" .. Config.CRAFTING.MENU.TEXT.HEADER_SPACING
					)
					and header.LayoutOrder == order,
				"Group header/order"
			)
			for _, row in group.rows do
				order += 1
				local root = at("Main.ListF.ScrollingFrame." .. row.recipe.id)
				check(root.Visible and root.LayoutOrder == order, "Catalog/rule row order")
				check(root:GetAttribute("MarkKind") == row.mark.kind, "Row mark kind")
				check(
					if row.mark.kind == "Ready"
						then root.Card.MarkH.Dot.Visible
						else root.Card.MarkH.T.Text == Layout.DisplayCopy(row.mark.text),
					"Row mark text or image"
				)
				check(root.FabricatorTouchMinimum.MinSize.Y >= 44, "Row touch minimum")
			end
		end
		for _, material in Rules.BuildMaterialRows(recipe, input.materials, { Coal = true, Iron = true }) do
			local row = at("Main.DetailsF.BodyH.MaterialsH.Material_" .. material.id)
			check(
				row.NameT.Text == material.name and row.ValueH.ValueT.Text == `{material.have} / {material.need}`,
				"Material have/need and discovery"
			)
			check(row:GetAttribute("Enough") == material.enough, "Enough/short material template")
		end
	end
	for _, size in { Vector2.new(1920, 1080), Vector2.new(1024, 768), Vector2.new(844, 390) } do
		local m = Layout.GetMetrics(size, Config.CRAFTING.MENU.UI)
		check(m.PANEL_WIDTH * 2 + m.SIDE_MARGIN * 2 < size.X, "Clear world centre at every viewport")
		check(m.PANEL_Y + m.PANEL_HEIGHT <= size.Y, "Panels fit height")
		check(m.ROW_HEIGHT >= 44 and m.ROW_TEXT >= 11 and m.HEADER_TEXT >= 11, "Touch and text floors")
	end
	-- 4:3 tablets (Studio's emulator and a 1024x768 iPad) keep the machine in view.
	for _, size in { Vector2.new(1374, 1031), Vector2.new(1024, 768) } do
		local m = Layout.GetMetrics(size, Config.CRAFTING.MENU.UI)
		check(
			size.X - (m.PANEL_WIDTH + m.SIDE_MARGIN) * 2 >= Config.CRAFTING.MENU.UI.MIN_CENTRE_PIXELS,
			"Tablet keeps the configured minimum centre clear"
		)
	end
	for _, path in
		{
			"Main.TopInfoH.StatusH.Bck",
			"Main.TopInfoH.StatusH.Dot",
			"Main.TopInfoH.StatusH.T",
			"Main.ListF.FiltersH.WeaponsB.Card.T",
			"Main.ListF.ScrollingFrame.HeaderTemp.Underline",
			"Main.ListF.ScrollingFrame.ItemTemp.Card.OuterEdge",
			"Main.DetailsF.BodyH.UnlockH.ValueT",
			"Main.DetailsF.BodyH.MaterialsH.MatTemp.Track.Fill",
			"Main.BottomButtons.BackB.T",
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
	check(at("Main.TopInfoH.ItemT").Text == string.upper(recipe.displayName), "Selected name")
	check(at("Main.TopInfoH.TypeT").Text == string.upper(recipe.displayType), "Selected type")
	check(at("Main.BottomButtons.CraftB.T").Text == "[E] Craft", "Ready keyboard label")
	check(at("Main.BottomButtons.CraftB.FabricatorTouchMinimum").MinSize.Y == 44, "Craft touch minimum")
	check(at("Main.BottomButtons.BackB.FabricatorTouchMinimum").MinSize.Y == 44, "Back touch minimum")
	view:Activate("Select", "EnergyRifle")
	check(selections[1] == "EnergyRifle", "List selection intent")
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
		check(
			at("Main.BottomButtons.CraftB"):GetAttribute("CraftState") == scenario.state,
			scenario.state .. " rendered"
		)
		task.wait(0.3)
		check(
			at("Main.BottomButtons.CraftB").BackgroundColor3 == Config.CRAFTING.MENU.UI.COLORS.BLACK,
			"Blocked dark fill"
		)
		check(
			at("Main.ListF.ScrollingFrame." .. recipe.id).Card.NameT.TextTransparency == 0,
			scenario.state .. ": the selected row stays readable even when unavailable"
		)
		check(at("Main.BottomButtons.CraftB.T").TextColor3 == Config.CRAFTING.MENU.UI.COLORS.WHITE, "Gray text")
		view:Activate("Craft")
		check(crafts == 1, scenario.state .. " must not send")
		mutable[scenario.field] = previous
	end
	check(#rejections == 6, "In-flight silently ignores; six blocked states notify")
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
	local groups = Rules.BuildList(
		Catalog.GetOrderedRecipes(),
		Config.CRAFTING.MENU.CATEGORIES,
		function(other: Rules.Recipe): Rules.CraftState
			local copy = table.clone(input)
			copy.recipe = other
			return Rules.GetCraftState(copy)
		end,
		{ braceletAcquired = false }
	)
	local bracelet = assert(Catalog.GetRecipe("LunarBraceletT1"))
	local copy = table.clone(input)
	copy.recipe = bracelet
	view:Render({
		groups = groups,
		selectedRecipeId = bracelet.id,
		craftState = Rules.GetCraftState(copy),
		materials = Rules.BuildMaterialRows(bracelet, {}, {}),
	})
	check(not at("Main.ListF.ScrollingFrame.SpaceKnife").Visible, "Onboarding hides other recipes")
	check(not at("Main.ListF.ScrollingFrame.Category_WEAPONS").Visible, "Empty group hidden")
	check(at("Main.ListF.ScrollingFrame.LunarBraceletT1").Visible, "Onboarding bracelet retained")
	check(
		string.find(at("Main.DetailsF.BodyH.MaterialsH.Material_Coal.NameT").Text, "???", 1, true) ~= nil,
		"Undiscovered material stays masked"
	)
	Players.LocalPlayer:SetAttribute("ReducedHudMotion", true)
	local positions: { [string]: UDim2 } = {}
	for _, panel in Config.CRAFTING.MENU.MOTION.PANELS do
		positions[panel.NAME] = at("Main." .. panel.NAME).Position
	end
	view:SetVisible(true)
	task.wait(0.04)
	for name, position in positions do
		check(at("Main." .. name).Position == position, "Reduced motion must not slide " .. name)
	end
	task.wait(0.2)
	check(at("Main.BottomButtons.CraftB.FabricatorMenuMotionScale").Scale == 1, "Reduced motion must not scale")
	view:SetVisible(false)
	task.wait(0.2)
	Players.LocalPlayer:SetAttribute("ReducedHudMotion", false)
	view:Destroy()
	gui:Destroy()
	assert(#failures == 0, table.concat(failures, "; "))
	return { casesTested = cases }
end
return Tests
