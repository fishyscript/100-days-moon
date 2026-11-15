--!strict
-- Executes the complete production controller with packet/flow boundaries
-- doubled. Preview geometry and camera behavior remain step 4's responsibility.
local config = loadModule("GameConfig")
local crafting = config.CRAFTING
local catalog = loadModule("CraftingCatalog")
local recipes = catalog.GetOrderedRecipes()
local calls =
	{ requests = {}, exits = {}, selections = {}, clears = 0, focus = {}, autoExits = {}, notices = {}, clicks = 0 }
local listeners = {}
local reasons = { OutputCollected = 1, OutputGrabbed = 2, OutputOccupied = 3, Crafted = 4, Rejected = 5 }
cache.Network = {
	CraftingResultReason = reasons,
	CraftingAction = { Exit = 1 },
	Packets = {
		CraftingRequest = {
			send = function(packet)
				table.insert(calls.requests, packet)
			end,
		},
		CraftingSessionRequest = {
			send = function(packet)
				table.insert(calls.exits, packet)
			end,
		},
		CraftingResult = {
			listen = function(callback)
				table.insert(listeners, callback)
			end,
		},
	},
}
cache.CraftingFlowController = {
	SetSelectedRecipe = function(id, locked)
		table.insert(calls.selections, { id = id, locked = locked })
		return true
	end,
	ClearPreview = function()
		calls.clears += 1
	end,
	PlayHologramClick = function()
		calls.clicks += 1
	end,
	ShowNotification = function(message, success)
		table.insert(calls.notices, { message = message, success = success })
	end,
	FocusFabricator = function(id)
		table.insert(calls.focus, id)
		player:SetAttribute(crafting.OUTPUT_INTERACTION_ATTRIBUTE_NAME, true)
	end,
	ExitAfterCraftOutput = function(id)
		table.insert(calls.autoExits, id)
	end,
	HandleOutputFeedback = function(id, reason)
		if id == "previous-output" then
			return false
		end
		if reason == reasons.OutputCollected then
			player:SetAttribute(crafting.OUTPUT_INTERACTION_ATTRIBUTE_NAME, false)
		end
		return true
	end,
}
-- The hotbar's shared item-cue window; every collect may chime here.
cache.HotbarController = {
	ClaimItemCue = function()
		return true
	end,
}
-- The adapter's SoundCues stub is already captured by the loaded view, so record through it.
local cuePlays = {}
cache.SoundCues.play = function(name)
	table.insert(cuePlays, name)
end
local function played(name)
	return table.find(cuePlays, name) ~= nil
end
local hologramOpens = 0
local hologram = add(services.SoundService, "Sound", crafting.UI.OPEN_SOUND_NAME)
hologram.Play = function()
	hologramOpens += 1
end
local tags, tagAdded, tagRemoved = {}, signal(), signal()
services.CollectionService = {
	GetTagged = function()
		return table.clone(tags)
	end,
	GetInstanceAddedSignal = function()
		return tagAdded
	end,
	GetInstanceRemovedSignal = function()
		return tagRemoved
	end,
}
local map = add(services.Workspace, "Model", crafting.GAME_MAP_NAME)
local marker = add(map, "BasePart", "GeneratorMarker")
marker:SetAttribute("Level", 5)
for _, material in catalog.GetFabricatorMaterials() do
	player:SetAttribute(catalog.GetMaterialAttributeName(material.id), 999)
end
for _, recipe in recipes do
	player:SetAttribute(catalog.GetStockRemainingAttributeName(recipe.id), 2)
end
player:SetAttribute(config.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME, true)
local controller = loadModule("CraftingUIController")
controller.Init()
gui = playerGui:FindFirstChild("FabricatorUI")
local cases = 0
local function check(value, message)
	assert(value, message)
	cases += 1
end
local function result(accepted, reason, message, outputId)
	for _, listener in listeners do
		listener({
			accepted = accepted,
			reason = reason,
			message = message or "",
			outputId = outputId or "output-1",
			recipeId = "SpaceKnife",
		})
	end
end
local function press(button)
	button.Activated:Fire(nil)
end
local buy = gui.Main.BottomButtons.CraftB
local classList = gui.Main.ListF.ScrollingFrame
check(not gui.Enabled, "Menu stays hidden outside session")
player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, true)
player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, true)
task.wait(2)
check(gui.Enabled, "Active session opens FabricatorUI")
check(calls.selections[#calls.selections].id == "SpaceKnife", "Initial selection reaches step 4")
press(gui.Main.ListF.FiltersH.MiningB)
-- The level-1 Repair Hammer sorts ahead of the pickaxes, which unlock at level 2.
check(calls.selections[#calls.selections].id == "RepairHammer", "Filter selects first visible mining recipe")
check(not classList.SpaceKnife.Visible and classList.LunarTechPickaxeT2.Visible, "Filter hides other categories")
press(gui.Main.ListF.FiltersH.WeaponsB)
check(calls.selections[#calls.selections].id == "SpaceKnife", "Filter repairs hidden selection")
press(gui.Main.ListF.FiltersH.AllB)
check(calls.selections[#calls.selections].id == "SpaceKnife", "All retains valid selection")

do
	local GameConfig, localPlayer = config, player
	local inputType = Enum.UserInputType.Keyboard
	local UserInputService = {
		GetLastInputType = function(): any
			return inputType
		end,
	}
	-- GUIDANCE_CONTROLS
	local recipe = assert(catalog.GetRecipe("SpaceKnife"))
	local row = classList.SpaceKnife
	-- GuiButton.Active defaults to true in Roblox and the menu never changes it; the double starts nil.
	buy.Active, row.Active = true, true
	check(getCraftingControl(recipe) == buy, "Guidance targets CraftB for the selected recipe")
	row.Selected.Visible = false
	check(getCraftingControl(recipe) == row, "Guidance targets an unselected recipe row")
	row.Selected.Visible = true
	buy.Interactable = false
	check(getCraftingControl(recipe) == row, "Unavailable CraftB falls back to the row")
	buy.Interactable = true
	inputType = Enum.UserInputType.Gamepad1
	buy.Selectable = false
	check(getCraftingControl(recipe) == row, "Gamepad guidance skips an unselectable craft control")
	row.Selectable = false
	check(getCraftingControl(recipe) == nil, "Gamepad guidance requires an available selectable control")
	row.Selectable, buy.Selectable = true, true
	inputType = Enum.UserInputType.Keyboard
	row:SetAttribute("RecipeId", "DifferentRecipe")
	check(getCraftingControl(recipe) == nil, "Guidance checks the recipe row identity")
	row:SetAttribute("RecipeId", recipe.id)
	row.Selected.Visible, row.Visible = false, false
	check(getCraftingControl(recipe) == nil, "Hidden recipe row is not a guidance target")
	row.Selected.Visible, row.Visible = true, true
	gui.Enabled = false
	check(getCraftingControl(recipe) == nil, "Disabled menu has no guidance target")
	gui.Enabled = true
	gui.Main.Visible = false
	check(getCraftingControl(recipe) == nil, "Hidden menu panels have no guidance target")
	gui.Main.Visible = true
	player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, false)
	check(getCraftingControl(recipe) == nil, "Closed presentation has no guidance target")
	player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, true)
	local rowParent = row.Parent
	row.Parent = nil
	check(getCraftingControl(recipe) == nil, "Missing recipe row has no guidance target")
	row.Parent = rowParent
end

for _, size in { Vector2.new(1920, 1080), Vector2.new(1024, 768), Vector2.new(844, 390) } do
	offlineViewport = size
	gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	for _, panel in { gui.Main.ListF, gui.Main.DetailsF, gui.Main.BottomButtons.BackB, gui.Main.BottomButtons.CraftB } do
		local pos, extent = panel.AbsolutePosition, panel.AbsoluteSize
		check(
			pos.X >= 0 and pos.Y >= 0 and pos.X + extent.X <= size.X + 0.01 and pos.Y + extent.Y <= size.Y + 0.01,
			"Interactive bounds at " .. size.X
		)
	end
	for _, item in gui:GetDescendants() do
		if item:IsA("TextLabel") then
			check(item.TextSize >= 11, "Text floor " .. item:GetFullName())
		end
		if item:GetAttribute("RecipeId") then
			check(item.AbsoluteSize.Y >= 44, "Row target floor")
		end
	end
	local left, right = gui.Main.ListF, gui.Main.DetailsF
	check(left.AbsolutePosition.X + left.AbsoluteSize.X < right.AbsolutePosition.X, "World preview remains clear")
	if size.Y == 390 then
		check(
			left.AbsoluteSize.X == 250 and left.AbsoluteSize.Y == 244 and left.AbsolutePosition.Y == 84,
			"Phone panel anchors"
		)
		local body = right.BodyH
		check(body.UnlockH.Visible, "Phone retains the unlock bar")
		check(
			body.AutomaticCanvasSize == Enum.AutomaticSize.Y,
			"Phone details scroll instead of clipping material bars"
		)
	elseif size.Y == 1080 then
		check(
			left.AbsoluteSize.X == 456 and left.AbsoluteSize.Y == 736 and left.AbsolutePosition.Y == 222,
			"Desktop panel anchors"
		)
	end
	local dot = gui.Main.TopInfoH.StatusH.Dot
	local stable = dot.Position
	player:SetAttribute(catalog.GetMaterialAttributeName("Iron"), 998)
	check(dot.Position == stable, "Same status repaint keeps dot centered")
	player:SetAttribute(catalog.GetMaterialAttributeName("Iron"), 999)
end
offlineViewport = Vector2.new(1200, 800)
gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
for _, preference in { Enum.PreferredInput.Touch, Enum.PreferredInput.Gamepad, Enum.PreferredInput.KeyboardAndMouse } do
	services.UserInputService.PreferredInput = preference
	services.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	local wantBack = if preference == Enum.PreferredInput.KeyboardAndMouse
		then "[Q] Back"
		elseif preference == Enum.PreferredInput.Gamepad then "[B] Back"
		else "Back"
	local wantCraft = if preference == Enum.PreferredInput.KeyboardAndMouse then "[E] Craft" else "Craft"
	check(gui.Main.BottomButtons.BackB.T.Text == wantBack and buy.T.Text == wantCraft, "Labels follow preferred input")
end
local lastInput = Enum.UserInputType.Touch
services.UserInputService.GetLastInputType = function()
	return lastInput
end
buy.MouseLeave:Fire()
buy.MouseEnter:Fire()
task.wait(0.3)
check(buy.FabricatorMenuMotionScale.Scale == 1, "Touch never starts hover scaling")
lastInput = Enum.UserInputType.MouseMovement
buy.MouseEnter:Fire()
task.wait(0.3)
check(buy.FabricatorMenuMotionScale.Scale == crafting.MENU.MOTION.HOVER_SCALE, "Mouse hover uses configured scale")
buy.MouseLeave:Fire()
task.wait(0.3)
press(classList.LunarTechPickaxeT4)
task.wait(0.4)
marker:SetAttribute("Level", 1)
check(calls.selections[#calls.selections].locked, "Locked selection passes locked=true to step 4")
press(buy)
check(#calls.requests == 0 and #calls.notices > 0, "Locked press never sends")
marker:SetAttribute("Level", 5)
press(classList.SpaceKnife)
task.wait(0.4)
for _ = 1, 20 do
	press(buy)
end
check(#calls.requests == 1, "In-flight spam sends only once")
check(buy.T.Text == loadModule("FabricatorMenuLayout").DisplayCopy(crafting.MENU.TEXT.CRAFTING), "In-flight label")
buy.InputEnded:Fire({ UserInputType = Enum.UserInputType.MouseButton1, KeyCode = Enum.KeyCode.Unknown })
task.wait(0.11)
check(
	buy.FabricatorMenuMotionScale.Scale == crafting.MENU.MOTION.PRESS_SCALE,
	"In-flight stays held after pointer release"
)
table.clear(cuePlays)
result(false, reasons.Rejected, "SERVER REJECT")
check(played("ui_error"), "A server rejection plays the refusal cue")
check(calls.notices[#calls.notices].message == "SERVER REJECT", "Server rejection remains visible")
check(buy.T.TextTransparency > 0, "Server rejection feedback survives state repaint")
for _ = 1, 20 do
	press(buy)
end
check(#calls.requests == 1, "Fast rejection does not bypass cooldown")
task.wait(crafting.CRAFT_REQUEST_COOLDOWN_SECONDS)
press(buy)
check(#calls.requests == 2, "Cooldown expiry permits next request")
local beforeStale = calls.clears
result(true, reasons.OutputGrabbed, "", "previous-output")
check(calls.clears == beforeStale, "Stale output feedback must not delete current preview")
press(buy)
check(
	#calls.requests == 2 and buy.T.Text == loadModule("FabricatorMenuLayout").DisplayCopy(crafting.MENU.TEXT.CRAFTING),
	"Old output feedback must not release pending request"
)
check(hologramOpens == 1, "The session's first open plays the authored hologram sound")
table.clear(cuePlays)
result(true, reasons.Crafted)
task.wait(0.3)
check(not gui.Enabled and #calls.focus == 1, "Accepted craft closes panels and focuses output")
check(
	#calls.autoExits == 1 and calls.autoExits[1] == "output-1",
	"Accepted craft leaves the fabricator after its output"
)
check(calls.clears > 0, "Accepted craft clears preview")
check(played("ui_confirm") and not played("ui_close"), "An accepted craft confirms; handing off to its output is quiet")
table.clear(cuePlays)
result(true, reasons.OutputCollected)
task.wait(2)
check(gui.Enabled, "Output collection returns menu")
check(played("item_acquired") and hologramOpens == 1, "A collect chimes once; the menu's return stays quiet")
local title = gui.Main.TopInfoH.ItemT
local beforeSwipe = title.Text
local swipe = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(20, 20, 0) }
classList.EnergyRifle.InputBegan:Fire(swipe)
swipe.Position = Vector3.new(20, 80, 0)
services.UserInputService.InputChanged:Fire(swipe)
classList.EnergyRifle.Activated:Fire(swipe)
task.wait(0.3)
check(title.Text == beforeSwipe, "Scrolling gesture does not select a recipe")
offlineViewport = Vector2.new(844, 380)
gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
local description = gui.Main.DetailsF.BodyH.DescriptionT
local stockLine = gui.Main.DetailsF.BodyH.StockH
check(description.AutomaticSize == Enum.AutomaticSize.Y, "Short-screen description grows instead of truncating")
check(stockLine.Visible and stockLine.ValueT.Text == "2 Left", "Short-screen stock remains visible")
local stableDescription = description.Position
gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
check(description.Position == stableDescription, "Repeated resize does not drift description")
check(
	stockLine.AbsolutePosition.Y + 0.001 >= description.AbsolutePosition.Y + description.AbsoluteSize.Y,
	`Stock overlap: {stockLine.AbsolutePosition.Y} vs {description.AbsolutePosition.Y + description.AbsoluteSize.Y}; top {description.Parent.AbsoluteSize.Y}; offset {description.Position.Y.Offset}`
)
press(classList.EnergyRifle)
task.wait(0.4)
check(description.Position == stableDescription, "Selection after resizing must preserve responsive text position")
press(classList.SpaceKnife)
task.wait(0.4)
offlineViewport = Vector2.new(1200, 800)
gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
local output = add(services.Workspace, "Model", "Output")
output:SetAttribute(crafting.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME, true)
table.insert(tags, output)
tagAdded:Fire(output)
check(
	buy.T.Text == loadModule("FabricatorMenuLayout").DisplayCopy(crafting.MENU.TEXT.TAKE_ITEM_FIRST),
	"Replicated occupied slot blocks action"
)
press(buy)
check(#calls.requests == 2, "Occupied slot sends nothing")
output:SetAttribute(crafting.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME, false)
check(buy:GetAttribute("CraftState") == "Ready", "Slot attribute refreshes live")
local spentMaterial = next(catalog.GetRecipe("SpaceKnife").costs)
player:SetAttribute(catalog.GetMaterialAttributeName(spentMaterial), 0)
check(buy:GetAttribute("CraftState") == "ShortOnMaterials", "Shared material spend refreshes live")
player:SetAttribute(catalog.GetMaterialAttributeName(spentMaterial), 999)
player:SetAttribute(catalog.GetStockRemainingAttributeName("SpaceKnife"), 0)
check(buy:GetAttribute("CraftState") == "OutOfStock", "Stock refreshes live")
player:SetAttribute(catalog.GetStockRemainingAttributeName("SpaceKnife"), 2)
table.clear(cuePlays)
local clicksBeforeBack = calls.clicks
press(gui.Main.BottomButtons.BackB)
task.wait(0.3)
check(played("ui_close") and calls.clicks == clicksBeforeBack, "Back plays the menu's close cue alone")
check(
	#calls.exits == 1 and calls.exits[1].action == cache.Network.CraftingAction.Exit,
	"Back sends existing Exit packet"
)
press(gui.Main.BottomButtons.BackB)
check(#calls.exits == 1, "Back spam cannot duplicate exits")
player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, false)
player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, false)
task.wait(0.4)
check(not gui.Enabled, "Session exit keeps menu closed")
for _, why in { "death", "power loss", "cinematic" } do
	player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, true)
	player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, true)
	task.wait(0.5)
	local before = calls.clears
	table.clear(cuePlays)
	player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, false)
	player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, false)
	task.wait(0.4)
	check(not gui.Enabled and calls.clears > before, why .. " closes and clears")
	check(not played("ui_close"), why .. " closes the menu quietly")
end
player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, true)
player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, true)
task.wait(0.01)
player:SetAttribute(catalog.GetMaterialAttributeName("Iron"), 0)
gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
check(
	gui.Main.DetailsF.BodyH.MaterialsH.Material_Iron.ValueH.ValueT.Text == "0 / 1",
	"Resize flushes pending material details"
)
check(gui.Main.TopInfoH.StatusH.T.Text == "Need 1 More Iron", "Resize flushes pending status")
task.wait(crafting.MENU.MOTION.CARDS_DELAY)
check(gui.Main.TopInfoH.StatusH.T.Text == "Need 1 More Iron", "Pre-ready buffered state is flushed before input")
player:SetAttribute(catalog.GetMaterialAttributeName("Iron"), 999)
press(classList.EnergyRifle)
check(
	gui.Main.TopInfoH.ItemT.Text == "ENERGY RIFLE" and classList.EnergyRifle.Selected.Visible,
	"Early selection paints details and selected row together"
)
player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, false)
player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, false)
task.wait(0.3)
-- Day 1 oxygen lesson: the menu opens on the lesson's recipe and points at the status pill.
do
	local lessons = config.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS
	local spot = crafting.MENU.SPOTLIGHT
	local pill = gui.Main.TopInfoH.StatusH
	local function pointer()
		return gui:FindFirstChild(spot.POINTER_NAME)
	end
	local function open()
		player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, true)
		player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, true)
		task.wait(2)
	end
	local function close()
		player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, false)
		player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, false)
		task.wait(0.3)
	end
	open()
	check(pointer() == nil, "Without the lesson the menu points at nothing")
	press(gui.Main.ListF.FiltersH.WeaponsB)
	close()
	-- A fresh suit: the T1 tank is the next oxygen upgrade, and there's no iron yet.
	local oxygenTier = loadModule("UpgradeCatalog").GetOxygenTierAttributeName()
	local tierBefore = player:GetAttribute(oxygenTier)
	player:SetAttribute(oxygenTier, 0)
	player:SetAttribute(lessons.FABRICATOR_FOCUS_ATTRIBUTE_NAME, lessons.OXYGEN_RECIPE_ID)
	player:SetAttribute(catalog.GetMaterialAttributeName("Iron"), 0)
	open()
	check(
		calls.selections[#calls.selections].id == lessons.OXYGEN_RECIPE_ID,
		"The oxygen lesson opens the menu on its recipe"
	)
	check(classList[lessons.OXYGEN_RECIPE_ID].Visible, "The lesson's recipe is listed: the filter is back on All")
	check(pill.T.Text == "Need 1 More Iron", "The status pill names what the oxygen tank is missing")
	local arrow = pointer()
	check(arrow ~= nil and arrow:IsA("Frame"), "A guidance chevron points at the status pill")
	check(arrow.Arrow.Rotation == -90, "The chevron points up")
	local pillBottom = pill.AbsolutePosition.Y + pill.AbsoluteSize.Y - gui.AbsolutePosition.Y
	check(arrow.Position.Y.Offset > pillBottom, "The chevron sits under the pill")
	local centre = pill.AbsolutePosition.X + pill.AbsoluteSize.X * 0.5 - gui.AbsolutePosition.X
	check(math.abs(arrow.Position.X.Offset - centre) < 0.01, "The chevron is centred on the pill")
	check(pill:FindFirstChildOfClass("UIScale") == nil, "The pill keeps the artist's layout: no scale is added")
	press(classList.EnergyRifle)
	check(pointer() == nil, "Picking another recipe takes the pointer away")
	close()
	open()
	check(pointer() ~= nil, "Every open during the lesson points again")
	press(gui.Main.ListF.FiltersH.WeaponsB)
	check(pointer() == nil, "A filter that hides the recipe takes the pointer away")
	close()
	open()
	local textBaseline = pill.T.TextTransparency
	offlineViewport = Vector2.new(844, 390)
	gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	local moved = pointer()
	local pillCentre = pill.AbsolutePosition.X + pill.AbsoluteSize.X * 0.5 - gui.AbsolutePosition.X
	check(
		moved ~= nil and math.abs(moved.Position.X.Offset - pillCentre) < 0.01,
		"A resize places the pointer under the pill again"
	)
	offlineViewport = Vector2.new(1200, 800)
	gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	task.wait(spot.POINTER_SECONDS)
	check(pointer() == nil, "The pointer goes after POINTER_SECONDS")
	check(pill.T.TextTransparency == textBaseline, "The pill's flash ends on its own look")
	close()
	open()
	check(pointer() ~= nil, "The pointer is back on the next open")
	close()
	check(pointer() == nil, "Closing the menu takes the pointer away")
	-- The tank is installed but the lesson's payoff waits while the menu is open.
	player:SetAttribute(oxygenTier, 1)
	open()
	press(gui.Main.ListF.FiltersH.WeaponsB)
	close()
	open()
	check(pointer() == nil, "An installed tank ends the spotlight even before the lesson moves on")
	check(not classList[lessons.OXYGEN_RECIPE_ID].Visible, "An installed tank leaves the player's filter alone")
	close()
	player:SetAttribute(lessons.FABRICATOR_FOCUS_ATTRIBUTE_NAME, nil)
	player:SetAttribute(catalog.GetMaterialAttributeName("Iron"), 999)
	player:SetAttribute(oxygenTier, tierBefore)
	open()
	check(pointer() == nil, "Once the lesson is over the menu points at nothing")
	close()
end
gui:Destroy()
local realBuilder = cache.FabricatorMenuLayout.new
cache.FabricatorMenuLayout.new = function(...)
	local built = realBuilder(...)
	built.NewItem = function()
		error("Injected late binding failure")
	end
	return built
end
cache.CraftingUIController = nil
loadModule("CraftingUIController").Init()
local noticesBefore = #calls.notices
result(false, reasons.Rejected, "Must not be handled by disposed listeners")
check(#calls.notices == noticesBefore, "Late bind failure disposes packet callbacks")
local exitsBefore = #calls.exits
player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, true)
task.wait(0.01)
check(#calls.exits == exitsBefore + 1, "Late bind failure leaves one unavailable-menu exit path")
player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, false)
cache.FabricatorMenuLayout.new = realBuilder
print("Fabricator controller PASS", cases, "checks (full controller; packet/flow boundaries doubled)")
