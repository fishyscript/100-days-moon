import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
const source = name => fs.readFileSync(`src/${name}.luau`, 'utf8');
const world = source('server/Systems/WorldItemSystem');
const ranged = source('server/Systems/RangedWeaponSystem');
const sack = source('server/Systems/SackSystem');
const loadout = source('server/Systems/LoadoutSystem');
function region(text, start, end) {
  const from = text.indexOf(start), to = text.indexOf(end, from + start.length);
  if (from < 0 || to < 0) throw Error(`Missing production region ${start}`);
  return text.slice(from, to);
}
const authorization = world.includes('function WorldItemSystem.CanUseHeldCraftedOutput(')
  ? region(world,'function WorldItemSystem.CanUseHeldCraftedOutput(', '\nfunction WorldItemSystem.')
  : 'function WorldItemSystem.CanUseHeldCraftedOutput() return false end';
const fixture = `
type PlayerSack=any
type StoredItem=any
type RechargeRequest=any
type PlayerLoadout=any
type LoadoutItemType=string
local Players={}
local alive,cinematic,normalAct,craftingActive=true,false,false,true
local GameConfig={CRAFTING={ACTIVE_ATTRIBUTE_NAME="CraftingActive",OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME="Authorized",OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME="AuthorizedUserId"},WORLD_ITEMS={GRAB_DISTANCE=10,MAX_DRAG_DISTANCE=15},SACK={STORE_COOLDOWN_SECONDS=0}}
local RunState={CanPlayerAct=function() return normalAct end,IsPlayerAliveInRun=function() return alive end,IsCinematicActive=function() return cinematic end}
local RunOpeningRules=assert(loadstring([====[${source('shared/Modules/RunOpeningRules')}]====]))()
local Workspace={GetAttribute=function() return nil end}
GameConfig.RUN_OPENING={ATTRIBUTES={PHASE="RunOpeningPhase"}}
local WorldItemSystem={}
local CraftingOutputRules={CanUseDragAuthorization=function(owner,user,authorized,isAlive,cutscene) return authorized and owner==user and owner>0 and isAlive and not cutscene end}
local player={Parent=Players,Character={},UserId=101,GetAttribute=function(_,key) return if key=="CraftingActive" then craftingActive else nil end}
local folder={}
local attributes={Authorized=true,AuthorizedUserId=101,CraftedOutput=true,CraftedOutputId="paid-battery"}
local distanceValue=2
local positions=setmetatable({},{__sub=function() return {Magnitude=distanceValue} end})
local item={Position=positions,GetAttribute=function(_,key) return attributes[key] end,IsA=function(_,class) return class=="BasePart" end}
local foreign={Position=positions,GetAttribute=function() return nil end,IsA=item.IsA}
local record={part=item,owner=player,state="Dragged",revision=7,storable=true,destroyOnConsume=true,itemType="Battery",pickupOwnerUserId=101,root={Parent=folder}}
local recordsByPart={[item]=record}
local draggedByPlayer={[player]=record}
local WORLD_ITEM_TAG="WorldItem"
local CollectionService={HasTag=function() return true end}
local ensureWorldItemsFolder=function() return folder end
local getRootPart=function() return {Position=positions} end
local isFiniteNumber=function(v) return type(v)=="number" and v==v and v<math.huge and v>-math.huge end
local isFiniteVector3=function() return true end
local consumed,stored=0,0
WorldItemSystem.ConsumeWorldItem=function() consumed+=1; return "Battery" end
local takeRecordForStorage=function() stored+=1; return {itemType="Battery"} end
${region(world,'local function isReservedCraftingOutputInteraction(', '\nlocal function linkPresentationRoot')}
${authorization}
${region(world,'function WorldItemSystem.ConsumeNearbyWorldItem(', '\nlocal function validateLoadoutItemInteraction')}
${region(world,'function WorldItemSystem.TakeDraggedForStorage(', '\nfunction WorldItemSystem.TakeNearbyForStorage')}
WorldItemSystem.GetDraggedItem=function() return if draggedByPlayer[player] then draggedByPlayer[player].part else nil end
WorldItemSystem.IsStorableItem=function() return true end
local charge=25
local definition={maxCharge=100,rechargeItemType="Battery"}
local LoadoutSystem={}
local MANAGED_ATTRIBUTE,ITEM_TYPE_ATTRIBUTE,HOTBAR_SLOT_ATTRIBUTE="Managed","ItemType","Slot"
local function toolFor(slot,itemType)
  return {Parent=player.Character,GetAttribute=function(_,key)
    return if key==MANAGED_ATTRIBUTE then true elseif key==ITEM_TYPE_ATTRIBUTE then itemType elseif key==HOTBAR_SLOT_ATTRIBUTE then slot else nil
  end}
end
local loadoutRecord={equippedSlot=1,slotItemTypes={"EnergyRifle","LunarBraceletT1"},tools={toolFor(1,"EnergyRifle"),toolFor(2,"LunarBraceletT1")}}
local playerLoadouts={[player]=loadoutRecord}
local setEquippedSlot=function(_,record,slot) record.equippedSlot=slot end
${region(loadout,'local function getSlotItemType(', '\nlocal function syncSlotAttributes')}
${region(loadout,'local function isExpectedTool(', '\nlocal function isOwnedByPlayer')}
${region(loadout,'function LoadoutSystem.GetEquippedItem(', '\nfunction LoadoutSystem.TryRemoveEquippedItem')}
assert(LoadoutSystem.GetEquippedItem(player)==nil and LoadoutSystem.GetEquippedItemType(player)==nil,"ordinary loadout reads escaped crafting action lock")
assert(LoadoutSystem.GetEquippedItem(player,true)=="EnergyRifle","validated held-output read lost equipped rifle")
for _,restriction in {"dead","cinematic","outside crafting","departed","missing loadout"} do
  if restriction=="dead" then alive=false
  elseif restriction=="cinematic" then cinematic=true
  elseif restriction=="outside crafting" then craftingActive=false
  elseif restriction=="departed" then player.Parent=nil
  else playerLoadouts[player]=nil end
  assert(LoadoutSystem.GetEquippedItem(player,true)==nil and LoadoutSystem.GetEquippedItemType(player,true)==nil,"loadout read escaped restriction "..restriction)
  alive=true; cinematic=false; craftingActive=true; player.Parent=Players; playerLoadouts[player]=loadoutRecord
end
local rifleTool=loadoutRecord.tools[1]
rifleTool.Parent={}
assert(LoadoutSystem.GetEquippedItem(player,true)==nil and loadoutRecord.equippedSlot==nil,"held-output read bypassed character tool ownership")
rifleTool.Parent=player.Character; loadoutRecord.equippedSlot=1
loadoutRecord.tools[1]=toolFor(2,"EnergyRifle")
assert(LoadoutSystem.GetEquippedItem(player,true)==nil and loadoutRecord.equippedSlot==nil,"held-output read bypassed managed slot validation")
loadoutRecord.tools[1]=rifleTool; loadoutRecord.equippedSlot=1
local RangedWeaponCatalog={Get=function() return definition end,GetRechargeItem=function() return {itemType="Battery",chargeRestore=50} end}
local allowRequest=function() return true end
local getCharge=function() return charge end
local setCharge=function(_,_,nextCharge) charge=nextCharge end
local lastResult=nil
local sendRechargeResult=function(_,_,accepted,reason) lastResult={accepted=accepted,reason=reason} end
local RejectReason={InvalidState=1,NotEquipped=2,FullCharge=3,InvalidBattery=4,Busy=5,None=0}
${region(ranged,'local function handleRechargeRequest(', '\nlocal function stepProjectiles')}
local request={sequence=1,item=item,revision=7}
handleRechargeRequest(player,request)
assert(lastResult.accepted and charge==75 and consumed==1,"crafting lock rejected held crafted battery recharge")
assert(LoadoutSystem.GetEquippedItem(player)==nil,"crafted recharge unlocked ordinary loadout reads")
local function rejects(label,change,restore)
  change(); charge=25; lastResult=nil
  local before=consumed
  handleRechargeRequest(player,request)
  assert(lastResult and not lastResult.accepted and consumed==before,"recharge authorization escaped: "..label)
  assert(WorldItemSystem.ConsumeNearbyWorldItem(player,request.item,"Battery",request.revision)==nil,"consume authorization escaped: "..label)
  restore()
end
rejects("foreign item",function() request.item=foreign end,function() request.item=item end)
rejects("stale revision",function() request.revision=6 end,function() request.revision=7 end)
rejects("dead",function() alive=false end,function() alive=true end)
rejects("cinematic",function() cinematic=true end,function() cinematic=false end)
rejects("unauthorized",function() attributes.Authorized=false end,function() attributes.Authorized=true end)
rejects("different drag owner",function() record.owner={} end,function() record.owner=player end)
rejects("not current drag",function() draggedByPlayer[player]=nil end,function() draggedByPlayer[player]=record end)
rejects("ordinary held item",function() attributes.CraftedOutput=false end,function() attributes.CraftedOutput=true end)
rejects("output ID absent",function() attributes.CraftedOutputId="" end,function() attributes.CraftedOutputId="paid-battery" end)
rejects("loose world output",function() record.state="World" end,function() record.state="Dragged" end)
rejects("out of reach",function() distanceValue=20 end,function() distanceValue=2 end)
rejects("wrong battery type",function() record.itemType="Coal" end,function() record.itemType="Battery" end)
rejects("reserved for teammate",function() record.pickupOwnerUserId=202 end,function() record.pickupOwnerUserId=101 end)
charge=100; local beforeFull=consumed; handleRechargeRequest(player,request)
assert(not lastResult.accepted and consumed==beforeFull,"full rifle consumed held crafted battery")
charge=25; loadoutRecord.equippedSlot=nil
handleRechargeRequest(player,request)
assert(not lastResult.accepted and consumed==beforeFull,"battery use bypassed equipped rifle")
loadoutRecord.equippedSlot=1
assert(WorldItemSystem.ConsumeNearbyWorldItem(player,item,"Battery",nil)==nil,"missing revision authorized consume in crafting")
assert(not WorldItemSystem.CanUseHeldCraftedOutput(player,nil,7),"missing request item inherited server-only storage query")
assert(not WorldItemSystem.CanUseHeldCraftedOutput(player,item,nil),"missing request revision inherited server-only storage query")
local SackSystem={}
local SackReason={Invalid=1,NotAlive=2,NotEquipped=3,Full=4,Cooldown=5,Busy=6,None=0}
local UpgradeCatalog={IsStorageItem=function(itemType) return itemType=="LunarBraceletT1" end}
${region(sack,'local function hasSackEquipped(', '\nlocal function sendResult')}
loadoutRecord.equippedSlot=2
local playerSacks={[player]={items={},capacity=5,lastStoreAt=-math.huge}}
local syncAttributes=function() end
${region(sack,'local function getStoreContext(', '\nfunction SackSystem.StoreWorldItem')}
${region(sack,'function SackSystem.StoreWorldItem(', '\nlocal function restoreStoredItem')}
assert(SackSystem.StoreDragged(player),"crafting lock rejected held battery bracelet storage")
assert(stored==1 and #playerSacks[player].items==1,"battery storage did not finish once")
assert(LoadoutSystem.GetEquippedItemType(player)==nil,"crafted storage unlocked ordinary loadout reads")
for _,restriction in {"unauthorized","dead","cinematic","ordinary","owner"} do
  if restriction=="unauthorized" then attributes.Authorized=false
  elseif restriction=="dead" then alive=false
  elseif restriction=="cinematic" then cinematic=true
  elseif restriction=="ordinary" then attributes.CraftedOutput=false
  elseif restriction=="owner" then record.owner={} end
  local before=stored
  assert(not SackSystem.StoreDragged(player),"storage escaped restriction "..restriction)
  assert(WorldItemSystem.TakeDraggedForStorage(player)==nil and stored==before,"direct storage escaped restriction "..restriction)
  attributes.Authorized=true; alive=true; cinematic=false; attributes.CraftedOutput=true; record.owner=player
end
loadoutRecord.equippedSlot=1; assert(not SackSystem.StoreDragged(player),"storage bypassed equipped bracelet"); loadoutRecord.equippedSlot=2
playerSacks[player].capacity=1; assert(not SackSystem.StoreDragged(player),"storage bypassed bracelet capacity")
assert(not SackSystem.StoreWorldItem(player,foreign),"held output authorization admitted arbitrary world storage")
normalAct=true; craftingActive=false; attributes.CraftedOutput=false
assert(LoadoutSystem.GetEquippedItemType(player)=="LunarBraceletT1","ordinary equipped-item read regressed outside crafting")
assert(WorldItemSystem.ConsumeNearbyWorldItem(player,item,"Battery",7)=="Battery","normal recharge regressed")
print("Crafting action server PASS: actual Loadout getters, recharge/consume/store entry points and bounded authorization")
`;
fs.mkdirSync('tmp/bug-reports', { recursive: true });
const file = 'tmp/bug-reports/crafting-actions-fixture.luau';
fs.writeFileSync(file, process.argv.includes('--store-only')
  ? fixture.replace(/handleRechargeRequest\(player,request\)\nassert[\s\S]*?\nlocal SackSystem=/, 'local SackSystem=')
  : fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || ''); process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
if (process.exitCode === 0) {
  const client = source('client/Controllers/InteractionController');
  const bindFrom = client.indexOf('\tif not dropButton or not dropButton:IsDescendantOf(gameHUD) then');
  const bindTo = client.indexOf('\tif not dropLastButton or', bindFrom);
  const touchFixture = `
local activeDraggedItem=nil
local activeRevision=42
local pendingDraggedItem=nil
local dragUsesTouch=true
local endingDrag=false
local draggedFuelAtIntake=false
local UserInputService={TouchEnabled=true,GetFocusedTextBox=function() return nil end}
local localPlayer={UserId=101,GetAttribute=function(_,name) return if name=="IsAlive" then true else 0 end}
local GameConfig={CRAFTING={OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME="Authorized",OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME="Owner"},WORLD_ITEMS={RELEASE_PREDICTION_HANDOFF_SECONDS=0.1},SACK={STORE_KEY_CODE="F"},LOADOUT={DROP_KEY_CODE="Q",DROP_GAMEPAD_KEY_CODE="Y"}}
local isSackEquipped=function() return true end
local isStorable=function() return true end
local getPrimaryInteractPresentation=function() return "USE",true end
local VisualSystem={SetMobileActionVisible=function(button,visible) button.Visible=visible end,SetMobileActionState=function(button,enabled) button.Active=enabled end,BindMobileActionToJump=function(button,placement) button.placement=placement end}
local LunarControls={Action=function(button,label) button.label=label end}
local storeButton,eatButton,dropLastButton,mineButton=nil,nil,nil,nil
local dropButton=nil
local bound=nil
local gameHUD={}
local DROP_BUTTON_NAMES={"DropButton"}
local STORE_BUTTON_NAMES={"StoreButton"}
local storeBound=nil
local storeAttributes={}
local dropAttributes={}
local storeControl={Visible=false,Active=false,IsDescendantOf=function() return true end,SetAttribute=function(_,name,value) storeAttributes[name]=value end,Activated={Connect=function(_,callback) storeBound=callback end}}
local button={Visible=false,Active=false,IsDescendantOf=function() return true end,SetAttribute=function(_,name,value) dropAttributes[name]=value end,Activated={Connect=function(_,callback) bound=callback end}}
local InteractionController={IsEquippedLoadoutItemDroppable=function() return true end,_findGuiButton=function(_,names) return if names==STORE_BUTTON_NAMES then storeControl else button end}
InteractionController._canUseWorldActions=function() return true end
-- Eligibility labels are covered by the bracelet interaction runner; keep crafting bindings isolated.
InteractionController._getPickupBlockedText=function() return nil end
InteractionController._getUpgradeRequirementText=function() return nil end
InteractionController._getStoreActionText=function() return "STORE",true end
local setButtonText=function(button,label) button.label=label end
local isCinematicActive=function() return false end
local isCraftingActive=function() return true end
local isCraftingOutputInteractionActive=function() return true end
${region(client,'local function isReservedCraftedOutput(', '\nlocal function findTaggedAncestor')}
${region(client,'updateMobileControls = function()', '\nlocal function isDesktopPointerAvailable')}
local screenPresentedPosition=nil
local activeScreenDragData=nil
local localDragMotionState=nil
local RELEASE_MOTION_CONFIG={}
local getScreenDragPosition=function() return nil end
local WorldItemReleaseRules={ResolveVelocity=function() return 0 end}
local WorldItemAction={EndDrag=2}
local sent=nil
local storeSent=nil
local storeRequestPayload={action=1,item=nil}
local Packets={WorldItemRequest={send=function(packet) sent=packet end},SackRequest={send=function(packet) storeSent=packet end}}
local clearScreenDragPresentation=function() end
local ReleasePresentationController={Begin=function() end}
local updateDesktopStorePrompt=function() end
local updateDesktopEatPrompt=function() end
${region(client,'function InteractionController._requestEndDrag()', '\nfunction InteractionController._requestStoreDraggedItem')}
${region(client,'function InteractionController._requestStoreDraggedItem()', '\nfunction InteractionController._requestStoreHoveredItem')}
${client.slice(bindFrom,bindTo)}
local actionType="EnergyRifle"
local held={Position={},CFrame={Rotation={}},GetAttribute=function(_,name) return if name=="Owner" then 101 else true end}
activeDraggedItem=held
updateMobileControls()
assert(dropButton.Visible and dropButton.Active,"mobile crafted spare has no explicit Drop action")
assert(bound~=nil,"Drop control did not bind authoritative release dispatcher")
assert(dropAttributes.CraftingOutputAction and storeAttributes.CraftingOutputAction,"Drop/Store binding omitted real visibility markers")
local contextRequests=0
InteractionController._canUseUpgradeItem=function() return false end
local isRechargeItem=function() return actionType=="Battery" end
local isLoadoutPickup=function() return actionType=="EnergyRifle" end
local isConsumable=function() return false end
InteractionController._requestPickupItem=function(_,revision) assert(revision==42); contextRequests+=1 end
InteractionController._requestRechargeItem=function(_,revision) assert(revision==42); contextRequests+=1 end
${region(client,'function InteractionController._requestContextItem(', '\nfunction InteractionController._requestContextHoveredItem')}
${region(client,'function InteractionController._requestContextDraggedItem()', '\nfunction InteractionController._requestDropLastItem')}
${region(client,'function InteractionController._activatePrimaryInteract()', '\nfunction InteractionController._ensureInteractButton')}
for _,itemType in {"EnergyRifle","Battery"} do
  actionType=itemType; endingDrag=false; sent=nil; activeDraggedItem=held
  InteractionController._activatePrimaryInteract()
  assert(sent==nil,"contextual pickup/recharge unexpectedly dropped held output")
  updateMobileControls()
  assert(dropButton.Visible and dropButton.Active,"failed use removed explicit Drop action")
  bound()
  assert(sent and sent.action==2 and sent.revision==42 and sent.item==nil,"touch Drop did not send exact authoritative EndDrag")
  assert(endingDrag and activeDraggedItem==held,"touch Drop locally destroyed or prematurely cleared output")
end
assert(contextRequests==2,"touch primary lost pickup/recharge dispatch")
local INTERACT_BUTTON_NAME="MineButton"
local primaryAttributes={RepoMobileActionButton=true}
local primaryControl={IsA=function(_,class) return class=="GuiButton" or class=="TextButton" end,
GetAttribute=function(_,name) return primaryAttributes[name] end,SetAttribute=function(_,name,value) primaryAttributes[name]=value end,
Activated={Connect=function(_,callback) assert(callback==InteractionController._activatePrimaryInteract) end}}
gameHUD.FindFirstChild=function() return primaryControl end
VisualSystem.StyleMobileActionButton=function() end
${region(client,'function InteractionController._ensureInteractButton(', '\nfunction InteractionController._tryBindHudControls')}
assert(InteractionController._ensureInteractButton(gameHUD)==primaryControl and primaryAttributes.CraftingOutputAction,"real primary control omitted output visibility marker")
endingDrag=false; sent=nil; storeSent=nil; actionType="Battery"; updateMobileControls()
assert(storeButton.Visible and storeBound,"held battery missing mobile Store action")
storeBound()
assert(storeSent==storeRequestPayload and sent==nil,"touch Store dispatched drop instead of storage")
local Enum={KeyCode={ButtonR2="R2"},UserInputType={MouseButton1="Mouse1"}}
local CONTEXT_KEY_CODE="E"
${region(client,'function InteractionController._onInputBegan(', '\nfunction InteractionController._onInputChanged')}
storeSent=nil; InteractionController._onInputBegan({KeyCode="F"},false)
assert(storeSent==storeRequestPayload,"crafting branch swallowed desktop Store key")
sent=nil; endingDrag=false; InteractionController._onInputBegan({KeyCode="Q"},false)
assert(sent and sent.action==2 and sent.revision==42,"crafting branch swallowed explicit Drop key")
UserInputService.TouchEnabled=false; endingDrag=false; updateMobileControls()
assert(not dropButton.Visible,"touch Drop appeared on desktop")
dragUsesTouch=false
local isDesktopPointerAvailable=function() return true end
local workspace={GetAttribute=function() return "Active" end}
local hoveredWorldItem=nil
local storePromptVisible=false
local setSackStorePromptVisible=function(visible) storePromptVisible=visible end
${region(client,'local function updateDesktopStorePrompt()', '\nlocal function updateDesktopEatPrompt')}
updateDesktopStorePrompt()
assert(storePromptVisible,"held crafted battery missing desktop Store guidance")
activeDraggedItem=nil; hoveredWorldItem=held; updateDesktopStorePrompt()
assert(not storePromptVisible,"crafting view offered arbitrary nearby storage")
print("Crafting touch actions PASS: real spare pickup/recharge, Drop/Store bindings, exact EndDrag and PC Store/Drop keys")
`;
  const touchFile = 'tmp/bug-reports/crafting-touch-fixture.luau';
  fs.writeFileSync(touchFile,touchFixture);
  const touch = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [touchFile], { encoding:'utf8' });
  process.stdout.write(touch.stdout || ''); process.stderr.write(touch.stderr || '');
  process.exitCode = touch.status ?? 1;
}
