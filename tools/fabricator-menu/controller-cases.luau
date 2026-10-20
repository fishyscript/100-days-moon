--!strict
-- Executes the complete production controller with packet/flow boundaries
-- doubled. Preview geometry and camera behavior remain step 4's responsibility.
local config = loadModule("GameConfig")
local crafting = config.CRAFTING
local catalog = loadModule("CraftingCatalog")
local recipes = catalog.GetOrderedRecipes()
local calls = { requests = {}, exits = {}, selections = {}, clears = 0, focus = {}, notices = {}, clicks = 0 }
local listeners = {}
local reasons = { OutputCollected = 1, OutputGrabbed = 2, OutputOccupied = 3, Crafted = 4, Rejected = 5 }
cache.Network = {
	CraftingResultReason = reasons, CraftingAction = { Exit = 1 },
	Packets = {
		CraftingRequest = { send = function(packet) table.insert(calls.requests, packet) end },
		CraftingSessionRequest = { send = function(packet) table.insert(calls.exits, packet) end },
		CraftingResult = { listen = function(callback) table.insert(listeners, callback) end },
	},
}
cache.CraftingFlowController = {
	SetSelectedRecipe = function(id, locked) table.insert(calls.selections, {id=id,locked=locked}); return true end,
	ClearPreview = function() calls.clears += 1 end,
	PlayHologramClick = function() calls.clicks += 1 end,
	ShowNotification = function(message, success) table.insert(calls.notices, {message=message,success=success}) end,
	FocusFabricator = function(id)
		table.insert(calls.focus,id)
		player:SetAttribute(crafting.OUTPUT_INTERACTION_ATTRIBUTE_NAME,true)
	end,
	HandleOutputFeedback = function(id, reason)
		if id == "previous-output" then return false end
		if reason == reasons.OutputCollected then player:SetAttribute(crafting.OUTPUT_INTERACTION_ATTRIBUTE_NAME,false) end
		return true
	end,
}
local tags, tagAdded, tagRemoved = {}, signal(), signal()
services.CollectionService = {
	GetTagged = function() return table.clone(tags) end,
	GetInstanceAddedSignal = function() return tagAdded end,
	GetInstanceRemovedSignal = function() return tagRemoved end,
}
local map=add(services.Workspace,"Model",crafting.GAME_MAP_NAME)
local marker=add(map,"BasePart","GeneratorMarker"); marker:SetAttribute("Level",5)
for _,material in catalog.GetFabricatorMaterials() do
	player:SetAttribute(catalog.GetMaterialAttributeName(material.id),999)
end
for _,recipe in recipes do
	player:SetAttribute(catalog.GetStockRemainingAttributeName(recipe.id),2)
end
player:SetAttribute(config.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME,true)
local controller=loadModule("CraftingUIController")
controller.Init()
local cases=0
local function check(value, message) assert(value,message); cases+=1 end
local function result(accepted, reason, message, outputId)
	for _,listener in listeners do listener({accepted=accepted,reason=reason,message=message or "",outputId=outputId or "output-1",recipeId="SpaceKnife"}) end
end
local function press(button) button.Activated:Fire(nil) end
local buy=gui.BottomButtons.BuyB
local classList=gui.ClassesF.Holder.ItemsHolder.ScrollingFrame
check(not gui.Enabled,"Menu stays hidden outside session")
player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME,true)
player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME,true)
task.wait(2)
check(gui.Enabled,"Active session opens FabricatorUI")
check(calls.selections[#calls.selections].id=="SpaceKnife","Initial selection reaches step 4")
local lastInput=Enum.UserInputType.Touch
services.UserInputService.GetLastInputType=function() return lastInput end
buy.MouseLeave:Fire()
buy.MouseEnter:Fire()
task.wait(0.3)
check(buy.FabricatorMenuMotionScale.Scale==1,"Touch never starts hover scaling")
lastInput=Enum.UserInputType.MouseMovement
buy.MouseEnter:Fire()
task.wait(0.3)
check(buy.FabricatorMenuMotionScale.Scale==crafting.MENU.MOTION.HOVER_SCALE,"Mouse hover uses configured scale")
buy.MouseLeave:Fire()
task.wait(0.3)
press(classList.LunarTechPickaxeT4.SelectHit)
task.wait(0.4)
marker:SetAttribute("Level",1)
check(calls.selections[#calls.selections].locked,"Locked selection passes locked=true to step 4")
press(buy)
check(#calls.requests==0 and #calls.notices>0,"Locked press never sends")
marker:SetAttribute("Level",5)
press(classList.SpaceKnife.SelectHit)
task.wait(0.4)
for _=1,20 do press(buy) end
check(#calls.requests==1,"In-flight spam sends only once")
check(buy.T.Text==crafting.MENU.TEXT.CRAFTING,"In-flight label")
buy.InputEnded:Fire({UserInputType=Enum.UserInputType.MouseButton1,KeyCode=Enum.KeyCode.Unknown})
task.wait(0.08)
check(buy.FabricatorMenuMotionScale.Scale==crafting.MENU.MOTION.PRESS_SCALE,"In-flight stays held after pointer release")
result(false,reasons.Rejected,"SERVER REJECT")
check(calls.notices[#calls.notices].message=="SERVER REJECT","Server rejection remains visible")
for _=1,20 do press(buy) end
check(#calls.requests==1,"Fast rejection does not bypass cooldown")
task.wait(crafting.CRAFT_REQUEST_COOLDOWN_SECONDS)
press(buy)
check(#calls.requests==2,"Cooldown expiry permits next request")
local beforeStale = calls.clears
result(true,reasons.OutputGrabbed,"","previous-output")
check(calls.clears==beforeStale,"Stale output feedback must not delete current preview")
press(buy)
check(#calls.requests==2 and buy.T.Text==crafting.MENU.TEXT.CRAFTING,"Old output feedback must not release pending request")
result(true,reasons.Crafted)
task.wait(0.3)
check(not gui.Enabled and #calls.focus==1,"Accepted craft closes panels and focuses output")
check(calls.clears>0,"Accepted craft clears preview")
result(true,reasons.OutputCollected)
task.wait(2)
check(gui.Enabled,"Output collection returns menu")
local title=gui.TopInfoH.ClassH.ClassT
local beforeSwipe=title.Text
local swipe={UserInputType=Enum.UserInputType.Touch,Position=Vector3.new(20,20,0)}
classList.EnergyRifle.SelectHit.InputBegan:Fire(swipe)
swipe.Position=Vector3.new(20,80,0)
services.UserInputService.InputChanged:Fire(swipe)
classList.EnergyRifle.SelectHit.Activated:Fire(swipe)
task.wait(0.3)
check(title.Text==beforeSwipe,"Scrolling gesture does not select a recipe")
offlineViewport=Vector2.new(844,380)
gui:GetPropertyChangedSignal("AbsoluteSize"):Fire()
local description=gui.PerksF.Holder.Top.T2
local stockLine=gui.PerksF.Holder.Top.ExpeditionStock
check(description.Size.Y.Offset<=description.TextSize*3,"Short-screen description clamps to three lines")
check(stockLine.Visible and stockLine.Text=="Expedition stock: 2 left","Short-screen stock remains visible")
local stableDescription=description.Position
gui:GetPropertyChangedSignal("AbsoluteSize"):Fire()
check(description.Position==stableDescription,"Repeated resize does not drift description")
check(stockLine.AbsolutePosition.Y+0.001>=description.AbsolutePosition.Y+description.AbsoluteSize.Y,
	`Stock overlap: {stockLine.AbsolutePosition.Y} vs {description.AbsolutePosition.Y+description.AbsoluteSize.Y}; top {description.Parent.AbsoluteSize.Y}; offset {description.Position.Y.Offset}`)
press(classList.EnergyRifle.SelectHit)
task.wait(0.4)
check(description.Position==stableDescription,"Selection after resizing must preserve responsive text position")
press(classList.SpaceKnife.SelectHit)
task.wait(0.4)
offlineViewport=Vector2.new(1200,800)
gui:GetPropertyChangedSignal("AbsoluteSize"):Fire()
local output=add(services.Workspace,"Model","Output")
output:SetAttribute(crafting.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME,true)
table.insert(tags,output); tagAdded:Fire(output)
check(buy.T.Text==crafting.MENU.TEXT.TAKE_ITEM_FIRST,"Replicated occupied slot blocks action")
press(buy)
check(#calls.requests==2,"Occupied slot sends nothing")
output:SetAttribute(crafting.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME,false)
check(buy:GetAttribute("CraftState")=="Ready","Slot attribute refreshes live")
local spentMaterial = next(catalog.GetRecipe("SpaceKnife").costs)
player:SetAttribute(catalog.GetMaterialAttributeName(spentMaterial),0)
check(buy:GetAttribute("CraftState")=="ShortOnMaterials","Shared material spend refreshes live")
player:SetAttribute(catalog.GetMaterialAttributeName(spentMaterial),999)
player:SetAttribute(catalog.GetStockRemainingAttributeName("SpaceKnife"),0)
check(buy:GetAttribute("CraftState")=="OutOfStock","Stock refreshes live")
player:SetAttribute(catalog.GetStockRemainingAttributeName("SpaceKnife"),2)
press(gui.BottomButtons.BackB)
task.wait(0.3)
check(#calls.exits==1 and calls.exits[1].action==cache.Network.CraftingAction.Exit,"Back sends existing Exit packet")
press(gui.BottomButtons.BackB)
check(#calls.exits==1,"Back spam cannot duplicate exits")
player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME,false)
player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME,false)
task.wait(0.4)
check(not gui.Enabled,"Session exit keeps menu closed")
for _,why in {"death","power loss","cinematic"} do
	player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME,true)
	player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME,true)
	task.wait(0.5)
	local before=calls.clears
	player:SetAttribute(crafting.ACTIVE_ATTRIBUTE_NAME,false)
	player:SetAttribute(crafting.PRESENTATION_ATTRIBUTE_NAME,false)
	task.wait(0.4)
	check(not gui.Enabled and calls.clears>before,why.." closes and clears")
end
print("Fabricator controller PASS",cases,"checks (full controller; packet/flow boundaries doubled)")
