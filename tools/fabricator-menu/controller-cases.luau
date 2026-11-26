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
local Layout = loadModule("FabricatorMenuLayout")
local buy = gui.Main.DetailsF.CraftB
local exitButton = gui.ExitB
local cards = gui.Main.GridF.ScrollingFrame
local tabs = gui.Main.LevelsF.ListH
local nameLabel = gui.Main.DetailsF.BodyH.TopH.InfoH.NameT
local function selectedId()
	for _, child in cards:GetChildren() do
		if child:GetAttribute("RecipeId") and child.Visible and child.Selected.Visible then
			return child.Name
		end
	end
	return nil
end
check(not gui.Enabled, "Menu stays hidden outside session")
player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, true)
player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, true)
task.wait(2)
check(gui.Enabled, "Active session opens FabricatorUI")
-- The starter bracelet has no recipe (GRANT_ON_ARRIVAL), so level 1 starts on the knife.
local firstLevelOneId = if config.BRACELET_ONBOARDING.GRANT_ON_ARRIVAL then "SpaceKnife" else "LunarBraceletT1"
check(selectedId() == firstLevelOneId, "Opens on the first level with something ready, on its first card")
check(calls.clears > 0 and #calls.selections == 0, "v3 keeps the fabricator plate empty while choosing")
press(tabs.Level2)
check(selectedId() == "EnergyRifle", "A level tab selects that level's first card (catalog order)")
check(not cards.SpaceKnife.Visible and cards.LunarTechPickaxeT2.Visible, "A level tab shows only its cards")
check(gui.Main.GridF.HeadingT.Text == "LEVEL 2", "Grid heading follows the open level")
press(tabs.Level1)
check(selectedId() == firstLevelOneId, "Switching back repairs the selection")
press(cards.RepairHammer)
check(selectedId() == "RepairHammer", "The Repair Hammer card sits on level 1")
press(cards.SpaceKnife)
check(selectedId() == "SpaceKnife" and nameLabel.Text == "SPACE KNIFE", "Card pick paints the details")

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
	local row = cards.SpaceKnife
	local tab = tabs.Level1
	-- GuiButton.Active defaults to true in Roblox and the menu never changes it; the double starts nil.
	buy.Active, row.Active, tab.Active = true, true, true
	check(getCraftingControl(recipe) == buy, "Guidance targets CraftB for the selected recipe")
	row.Selected.Visible = false
	check(getCraftingControl(recipe) == row, "Guidance targets an unselected recipe card")
	row.Selected.Visible = true
	buy.Interactable = false
	check(getCraftingControl(recipe) == row, "Unavailable CraftB falls back to the card")
	buy.Interactable = true
	inputType = Enum.UserInputType.Gamepad1
	buy.Selectable = false
	check(getCraftingControl(recipe) == row, "Gamepad guidance skips an unselectable craft control")
	row.Selectable = false
	check(getCraftingControl(recipe) == nil, "Gamepad guidance requires an available selectable control")
	row.Selectable, buy.Selectable = true, true
	inputType = Enum.UserInputType.Keyboard
	row:SetAttribute("RecipeId", "DifferentRecipe")
	check(getCraftingControl(recipe) == tab, "A mismatched card sends guidance to the recipe's level tab")
	row:SetAttribute("RecipeId", recipe.id)
	row.Visible = false
	check(getCraftingControl(recipe) == tab, "A card on another level sends guidance to its level tab")
	tab.Interactable = false
	check(getCraftingControl(recipe) == nil, "An unavailable tab is not a guidance target")
	tab.Interactable = true
	row.Visible = true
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
	check(getCraftingControl(recipe) == tab, "A missing card falls back to the level tab")
	row.Parent = rowParent
end

for _, size in { Vector2.new(1920, 1080), Vector2.new(1024, 768), Vector2.new(844, 390) } do
	offlineViewport = size
	gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	for _, panel in { gui.Main.LevelsF, gui.Main.GridF, gui.Main.DetailsF, exitButton, buy } do
		local pos, extent = panel.AbsolutePosition, panel.AbsoluteSize
		check(
			pos.X >= -0.01 and pos.Y >= -0.01 and pos.X + extent.X <= size.X + 0.01 and pos.Y + extent.Y <= size.Y + 0.01,
			"Interactive bounds at " .. size.X .. ": " .. panel.Name
		)
	end
	for _, item in gui:GetDescendants() do
		if item:IsA("TextLabel") then
			check(item.TextSize >= 11, "Text floor " .. item:GetFullName())
		end
		if item:GetAttribute("RecipeId") or item:GetAttribute("Level") then
			check(item.AbsoluteSize.Y >= 44, "Card and tab target floor")
		end
	end
	local levels, grid, details = gui.Main.LevelsF, gui.Main.GridF, gui.Main.DetailsF
	check(
		levels.AbsolutePosition.X + levels.AbsoluteSize.X <= grid.AbsolutePosition.X
			and grid.AbsolutePosition.X + grid.AbsoluteSize.X <= details.AbsolutePosition.X,
		"Columns never overlap"
	)
	check(details.AbsolutePosition.Y + details.AbsoluteSize.Y <= exitButton.AbsolutePosition.Y + 0.01, "Panels end above Exit")
	if size.Y == 390 then
		check(
			levels.AbsoluteSize.X == 124 and levels.AbsoluteSize.Y == 288 and levels.AbsolutePosition.Y == 46,
			"Phone panel anchors match the draft"
		)
		check(details.AbsoluteSize.X == 262, "Phone details width matches the draft")
		check(details.BodyH.AutomaticCanvasSize == Enum.AutomaticSize.Y, "Phone details scroll instead of clipping")
		check(details.BodyH.CostsH.HeaderH.StockT.Visible, "Phone shows the stock beside the Costs heading")
	elseif size.Y == 1080 then
		check(
			levels.AbsoluteSize.X == 320 and levels.AbsoluteSize.Y == 822 and levels.AbsolutePosition.Y == 118,
			"Desktop panel anchors match the draft"
		)
		check(details.AbsoluteSize.X == 540 and details.BodyH.StockT.Visible, "Desktop details width and stock bar")
	end
	local ironRow = details.BodyH.CostsH.Iron
	local stable = ironRow.Position
	player:SetAttribute(catalog.GetMaterialAttributeName("Iron"), 998)
	check(ironRow.Position == stable, "Same-shape repaint keeps the cost row in place")
	player:SetAttribute(catalog.GetMaterialAttributeName("Iron"), 999)
end
offlineViewport = Vector2.new(1200, 800)
gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
for _, preference in { Enum.PreferredInput.Touch, Enum.PreferredInput.Gamepad, Enum.PreferredInput.KeyboardAndMouse } do
	services.UserInputService.PreferredInput = preference
	services.UserInputService:GetPropertyChangedSignal("PreferredInput"):Fire()
	local wantExit = if preference == Enum.PreferredInput.KeyboardAndMouse
		then "[Q] Exit"
		elseif preference == Enum.PreferredInput.Gamepad then "[B] Exit"
		else "Exit"
	local wantCraft = if preference == Enum.PreferredInput.KeyboardAndMouse then "[E] Craft" else "Craft"
	check(exitButton.T.Text == wantExit and buy.T.Text == wantCraft, "Labels follow preferred input")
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
press(tabs.Level5)
task.wait(0.4)
check(selectedId() == "LunarTechPickaxeT4", "Level 5 holds the T4 pickaxe")
marker:SetAttribute("Level", 1)
check(buy:GetAttribute("CraftState") == "LockedByShieldLevel", "A generator drop locks the open level")
check(buy.T.Text == "Generator Lv 5", "The locked craft label names the generator level")
check(tabs.Level5.Card.SubT.Text == crafting.MENU.TEXT.LEVEL_LOCKED, "The open tab reads Locked")
check(cards.LunarTechPickaxeT4.Card.ModelM.MarkH.TagF.T.Text == "Lv 5", "The locked card is tagged")
press(buy)
check(#calls.requests == 0 and #calls.notices > 0, "Locked press never sends")
marker:SetAttribute("Level", 5)
press(tabs.Level1)
press(cards.SpaceKnife)
task.wait(0.4)
for _ = 1, 20 do
	press(buy)
end
check(#calls.requests == 1, "In-flight spam sends only once")
check(buy.T.Text == Layout.DisplayCopy(crafting.MENU.TEXT.CRAFTING), "In-flight label")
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
check(calls.clears == beforeStale, "Stale output feedback must not repaint the menu")
press(buy)
check(
	#calls.requests == 2 and buy.T.Text == Layout.DisplayCopy(crafting.MENU.TEXT.CRAFTING),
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
check(calls.clears > beforeStale, "Accepted craft keeps the plate clear for the output")
check(played("ui_confirm") and not played("ui_close"), "An accepted craft confirms; handing off to its output is quiet")
table.clear(cuePlays)
result(true, reasons.OutputCollected)
task.wait(2)
check(gui.Enabled, "Output collection returns menu")
check(played("item_acquired") and hologramOpens == 1, "A collect chimes once; the menu's return stays quiet")
check(selectedId() == "SpaceKnife", "The return reopens on the crafted recipe's level and card")
local beforeSwipe = nameLabel.Text
local swipe = { UserInputType = Enum.UserInputType.Touch, Position = Vector3.new(20, 20, 0) }
cards.OxygenCapacityUpgradeT1.InputBegan:Fire(swipe)
swipe.Position = Vector3.new(20, 80, 0)
services.UserInputService.InputChanged:Fire(swipe)
cards.OxygenCapacityUpgradeT1.Activated:Fire(swipe)
task.wait(0.3)
check(nameLabel.Text == beforeSwipe, "Scrolling gesture does not select a recipe")
offlineViewport = Vector2.new(844, 380)
gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
local description = gui.Main.DetailsF.BodyH.DescriptionT
local inlineStock = gui.Main.DetailsF.BodyH.CostsH.HeaderH.StockT
check(description.AutomaticSize == Enum.AutomaticSize.Y, "Short-screen description grows instead of truncating")
check(inlineStock.Visible and inlineStock.Text == "2 Left", "Short-screen stock stays visible beside Costs")
check(not gui.Main.DetailsF.BodyH.StockT.Visible, "Short screens drop the stock bar")
local stableDescription = description.Position
gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
check(description.Position == stableDescription, "Repeated resize does not drift description")
press(cards.OxygenCapacityUpgradeT1)
task.wait(0.4)
check(description.Position == stableDescription, "Selection after resizing must preserve responsive text position")
press(cards.SpaceKnife)
task.wait(0.4)
offlineViewport = Vector2.new(1200, 800)
gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
local output = add(services.Workspace, "Model", "Output")
output:SetAttribute(crafting.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME, true)
table.insert(tags, output)
tagAdded:Fire(output)
check(buy.T.Text == Layout.DisplayCopy(crafting.MENU.TEXT.TAKE_ITEM_FIRST), "Replicated occupied slot blocks action")
press(buy)
check(#calls.requests == 2, "Occupied slot sends nothing")
output:SetAttribute(crafting.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME, false)
check(buy:GetAttribute("CraftState") == "Ready", "Slot attribute refreshes live")
local spentMaterial = next(catalog.GetRecipe("SpaceKnife").costs)
player:SetAttribute(catalog.GetMaterialAttributeName(spentMaterial), 0)
check(buy:GetAttribute("CraftState") == "ShortOnMaterials", "Shared material spend refreshes live")
check(gui.Main.ResourcesF.ChipsH[spentMaterial].ContentH.CountT.Text == "0", "The resource bar follows the spend")
player:SetAttribute(catalog.GetMaterialAttributeName(spentMaterial), 999)
player:SetAttribute(catalog.GetStockRemainingAttributeName("SpaceKnife"), 0)
check(buy:GetAttribute("CraftState") == "OutOfStock", "Stock refreshes live")
check(cards.SpaceKnife.Card.ModelM.MarkH.TagF.T.Text == "0 Left", "The out-of-stock card is tagged")
player:SetAttribute(catalog.GetStockRemainingAttributeName("SpaceKnife"), 2)
-- The hammer is a held hotbar tool (playtest 2026-11-22): Owned while one is in the hotbar.
do
	local slotName = `HotbarSlot{config.LOADOUT.HOTBAR_SIZE}ItemType`
	local slotWas = player:GetAttribute(slotName)
	player:SetAttribute(slotName, "RepairHammer")
	check(cards.RepairHammer.Card.ModelM.MarkH.TagF.T.Text == "Owned", "A held hammer's card is tagged Owned")
	player:SetAttribute(slotName, slotWas)
	check(cards.RepairHammer.Card.ModelM.MarkH.TagF.T.Text ~= "Owned", "Dropping the hammer clears Owned")
end
do
	local oxygenTierName = loadModule("UpgradeCatalog").GetOxygenTierAttributeName()
	local tierWas = player:GetAttribute(oxygenTierName)
	player:SetAttribute(oxygenTierName, 1)
	check(
		cards.OxygenCapacityUpgradeT1.Card.ModelM.MarkH.TagF.T.Text == "Owned",
		"An installed oxygen tier reads Owned, not Needs T0"
	)
	player:SetAttribute(oxygenTierName, tierWas)
end
table.clear(cuePlays)
local clicksBeforeBack = calls.clicks
press(exitButton)
task.wait(0.3)
check(played("ui_close") and calls.clicks == clicksBeforeBack, "Exit plays the menu's close cue alone")
check(
	#calls.exits == 1 and calls.exits[1].action == cache.Network.CraftingAction.Exit,
	"Exit sends the existing Exit packet"
)
press(exitButton)
check(#calls.exits == 1, "Exit spam cannot duplicate exits")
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
	gui.Main.DetailsF.BodyH.CostsH.Iron.ValueH.ValueT.Text == "0 / 1",
	"Resize flushes pending cost details"
)
check(buy.T.Text == "Need 1 Iron", "Resize flushes the pending craft label")
task.wait(crafting.MENU.MOTION.CARDS_DELAY)
check(buy.T.Text == "Need 1 Iron", "Pre-ready buffered state is flushed before input")
player:SetAttribute(catalog.GetMaterialAttributeName("Iron"), 999)
press(cards.OxygenCapacityUpgradeT1)
check(
	nameLabel.Text == "OXYGEN CAPACITY T1" and cards.OxygenCapacityUpgradeT1.Selected.Visible,
	"Early selection paints details and selected card together"
)
player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, false)
player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, false)
task.wait(0.3)
-- Day 1 oxygen lesson: the menu opens on the lesson's recipe and points at its red cost row.
do
	local lessons = config.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS
	local spot = crafting.MENU.SPOTLIGHT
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
	press(tabs.Level2)
	close()
	-- A fresh suit: the T1 tank is the next oxygen upgrade, and there's no iron yet.
	local oxygenTier = loadModule("UpgradeCatalog").GetOxygenTierAttributeName()
	local tierBefore = player:GetAttribute(oxygenTier)
	player:SetAttribute(oxygenTier, 0)
	player:SetAttribute(lessons.FABRICATOR_FOCUS_ATTRIBUTE_NAME, lessons.OXYGEN_RECIPE_ID)
	player:SetAttribute(catalog.GetMaterialAttributeName("Iron"), 0)
	open()
	check(selectedId() == lessons.OXYGEN_RECIPE_ID, "The oxygen lesson opens the menu on its recipe and level")
	local ironRow = gui.Main.DetailsF.BodyH.CostsH.Iron
	check(ironRow.ValueH.ValueT.Text == "0 / 1" and ironRow:GetAttribute("Enough") == false, "Iron is the short cost")
	local arrow = pointer()
	check(arrow ~= nil and arrow:IsA("Frame"), "A guidance chevron points at the short cost row")
	check(arrow.Arrow.Rotation == 0, "The chevron points right, at the row")
	local rowLeft = ironRow.AbsolutePosition.X - gui.AbsolutePosition.X
	check(arrow.Position.X.Offset < rowLeft, "The chevron sits left of the row")
	local rowMiddle = ironRow.AbsolutePosition.Y + ironRow.AbsoluteSize.Y * 0.5 - gui.AbsolutePosition.Y
	check(math.abs(arrow.Position.Y.Offset - rowMiddle) < 0.01, "The chevron is level with the row")
	check(ironRow:FindFirstChildOfClass("UIScale") == nil, "The row keeps its layout: no scale is added")
	press(cards.SpaceKnife)
	check(pointer() == nil, "Picking another recipe takes the pointer away")
	close()
	open()
	check(pointer() ~= nil, "Every open during the lesson points again")
	press(tabs.Level2)
	check(pointer() == nil, "A level switch takes the pointer away")
	close()
	open()
	-- The cost name is fully opaque; the flash (after the open finishes) must return to that.
	local textBaseline = 0
	offlineViewport = Vector2.new(844, 390)
	gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	local moved = pointer()
	local movedMiddle = ironRow.AbsolutePosition.Y + ironRow.AbsoluteSize.Y * 0.5 - gui.AbsolutePosition.Y
	check(
		moved ~= nil and math.abs(moved.Position.Y.Offset - movedMiddle) < 0.01,
		"A resize places the pointer beside the row again"
	)
	offlineViewport = Vector2.new(1200, 800)
	gui.Main:GetPropertyChangedSignal("AbsoluteSize"):Fire()
	task.wait(spot.POINTER_SECONDS)
	check(pointer() == nil, "The pointer goes after POINTER_SECONDS")
	check(ironRow.NameT.TextTransparency == textBaseline, "The row's flash ends on its own look")
	close()
	open()
	check(pointer() ~= nil, "The pointer is back on the next open")
	close()
	player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME, true)
	player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME, true)
	task.wait(crafting.MENU.MOTION.CARDS_DELAY + 0.05)
	check(pointer() == nil, "The pointer waits until the details card has slid in")
	task.wait(2)
	check(pointer() ~= nil, "The pointer appears once the open finishes")
	close()
	check(pointer() == nil, "Closing the menu takes the pointer away")
	-- The tank is installed but the lesson's payoff waits while the menu is open.
	player:SetAttribute(oxygenTier, 1)
	open()
	press(tabs.Level2)
	close()
	open()
	check(pointer() == nil, "An installed tank ends the spotlight even before the lesson moves on")
	check(not cards[lessons.OXYGEN_RECIPE_ID].Visible, "An installed tank leaves the player's level alone")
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
	built.NewCard = function()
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
