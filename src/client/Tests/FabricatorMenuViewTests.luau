--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local View = require(script.Parent.Parent.UI.FabricatorMenuView)
local Tests = {}

function Tests.Run(fireFocus: (() -> ())?): { casesTested: number }
	assert(type(View.new) == "function", "FabricatorMenuView must bind the authored menu")
	local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
	local Catalog = require(ReplicatedStorage.Shared.Modules.CraftingCatalog)
	local Rules = require(ReplicatedStorage.Shared.Modules.FabricatorMenuRules)
	local cases = 0
	local function check(value: boolean, message: string): ()
		assert(value, message)
		cases += 1
	end
	local source = Players.LocalPlayer.PlayerGui:FindFirstChild("FabricatorUI") :: ScreenGui
	local gui = source:Clone()
	gui.Parent = Players.LocalPlayer.PlayerGui
	local selections, crafts, backs, rejections = {}, 0, 0, {}
	local view = View.new(gui, {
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
			local header = at("ClassesF.Holder.ItemsHolder.ScrollingFrame.Category_" .. group.id)
			check(header.Visible and header.Text == group.title and header.LayoutOrder == order, "Group header/order")
			for _, row in group.rows do
				order += 1
				local root = at("ClassesF.Holder.ItemsHolder.ScrollingFrame." .. row.recipe.id)
				check(root.Visible and root.LayoutOrder == order, "Catalog/rule row order")
				check(root:GetAttribute("MarkKind") == row.mark.kind, "Row mark kind")
				check(string.find(root.Holder.OwnedT.Text, row.mark.text, 1, true) ~= nil, "Row mark text")
				check(root.FabricatorTouchMinimum.MinSize.Y >= 44, "Row touch minimum")
			end
		end
		for _, material in Rules.BuildMaterialRows(recipe, input.materials, { Coal = true, Iron = true }) do
			local row = at("PerksF.Holder.ItemsHolder.ScrollingFrame.Material_" .. material.id)
			check(
				row.T.Text == `{material.name}  {material.have} / {material.need}`,
				"Material have/need and discovery"
			)
			check(row:GetAttribute("Enough") == material.enough, "Enough/short material template")
		end
	end
	render()
	view:SetVisible(true)
	task.wait(2)
	check(at("TopInfoH.ClassH.ClassT").Text == recipe.displayName, "Selected name")
	check(at("TopInfoH.OwnedT").Text == recipe.displayType, "Selected type")
	check(at("BottomButtons.BuyB.T").Text == "CRAFT", "Ready label")
	check(at("BottomButtons.BuyB.FabricatorTouchMinimum").MinSize.Y == 44, "Craft touch minimum")
	check(at("BottomButtons.BackB.FabricatorTouchMinimum").MinSize.Y == 44, "Back touch minimum")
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
		check(at("BottomButtons.BuyB"):GetAttribute("CraftState") == scenario.state, scenario.state .. " rendered")
		task.wait(0.3)
		check(at("BottomButtons.BuyB").ImageColor3 == Config.CRAFTING.MENU.COLORS.CRAFT_BLOCKED, "Gray art")
		check(at("BottomButtons.BuyB.T").TextColor3 == Config.CRAFTING.MENU.COLORS.CRAFT_BLOCKED_TEXT, "Gray text")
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
	check(not at("ClassesF.Holder.ItemsHolder.ScrollingFrame.SpaceKnife").Visible, "Onboarding hides other recipes")
	check(not at("ClassesF.Holder.ItemsHolder.ScrollingFrame.Category_WEAPONS").Visible, "Empty group hidden")
	check(at("ClassesF.Holder.ItemsHolder.ScrollingFrame.LunarBraceletT1").Visible, "Onboarding bracelet retained")
	check(
		string.find(at("PerksF.Holder.ItemsHolder.ScrollingFrame.Material_Coal.T").Text, "???", 1, true) ~= nil,
		"Undiscovered material stays masked"
	)
	Players.LocalPlayer:SetAttribute("ReducedHudMotion", true)
	local positions: { [string]: UDim2 } = {}
	for _, panel in Config.CRAFTING.MENU.MOTION.PANELS do
		positions[panel.NAME] = at(panel.NAME).Position
	end
	view:SetVisible(true)
	task.wait(0.04)
	for name, position in positions do
		check(at(name).Position == position, "Reduced motion must not slide " .. name)
	end
	task.wait(0.2)
	check(at("BottomButtons.BuyB.FabricatorMenuMotionScale").Scale == 1, "Reduced motion must not scale")
	view:SetVisible(false)
	task.wait(0.2)
	Players.LocalPlayer:SetAttribute("ReducedHudMotion", false)
	view:Destroy()
	gui:Destroy()
	assert(#failures == 0, table.concat(failures, "; "))
	return { casesTested = cases }
end
return Tests
