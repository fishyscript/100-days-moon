--!strict
-- The production Init router is injected here. Initialization of the legacy
-- art is observed at its boundary; the existing crafting runners cover it.
local CONFIG=loadModule("GameConfig").CRAFTING
local LOCAL_PLAYER=Instance.new("Player")
local fixtureGui=add(LOCAL_PLAYER,"PlayerGui","PlayerGui")
local FabricatorMenu=0
local Hologram=0
local exits=0
local clears=0
local CraftingUIController={}
local CraftingFlowController={ClearPreview=function() clears+=1 end}
local Network={CraftingAction={Exit=1}}
local Packets={CraftingSessionRequest={send=function(packet) assert(packet.action==1); exits+=1 end}}
local function initMenu(_gui) FabricatorMenu+=1 end
local function initHologram() Hologram+=1 end
local warningCount=0
local function warn(_message) warningCount+=1 end
-- INIT_ROUTER
local legacy=add(fixtureGui,"SurfaceGui",CONFIG.RESOURCE_UI_NAME)
CraftingUIController.Init()
assert(Hologram==1 and FabricatorMenu==0,"Missing menu must route to old hologram")
assert(warningCount==1,"Missing menu warns once on initialization")
local screen=add(fixtureGui,"ScreenGui",CONFIG.MENU.SCREEN_GUI_NAME)
CraftingUIController.Init()
assert(FabricatorMenu==1 and Hologram==1,"ScreenGui takes precedence over hologram")
screen:Destroy()
local wrong=add(fixtureGui,"Folder",CONFIG.MENU.SCREEN_GUI_NAME)
CraftingUIController.Init()
assert(Hologram==2,"Wrong menu class must not replace hologram")
wrong:Destroy(); legacy:Destroy()
CraftingUIController.Init()
local warningsBefore=warningCount
for _=1,2 do
	LOCAL_PLAYER:SetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME,true)
	LOCAL_PLAYER:SetAttribute(CONFIG.ACTIVE_ATTRIBUTE_NAME,false)
end
assert(exits==2 and clears==2,"No UI must exit each session and clear preview")
assert(warningCount==warningsBefore,"Missing UI must not warn on every session")
print("Fabricator fallback PASS 6 checks (production Init routing)")
