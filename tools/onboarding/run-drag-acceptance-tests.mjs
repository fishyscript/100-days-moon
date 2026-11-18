import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const client = fs.readFileSync('src/client/Controllers/InteractionController.luau', 'utf8');
const hotbar = fs.readFileSync('src/client/Controllers/HotbarController.luau', 'utf8');
const config = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
const hudConfig = fs.readFileSync('src/shared/Config/HUDConfig.luau', 'utf8');
const notificationSources = fs.readFileSync('src/shared/UI/HUDNotificationSources.luau', 'utf8');
const foundation = fs.readFileSync('src/shared/UI/Foundation/FoundationApp.luau', 'utf8');
const server = fs.readFileSync('src/server/Systems/WorldItemSystem.luau', 'utf8');
const network = fs.readFileSync('src/shared/Modules/Network.luau', 'utf8');
function region(source, start, end) {
  const a = source.indexOf(start), b = source.indexOf(end, a + start.length);
  if (a < 0 || b < 0) throw Error(`Missing production region ${start}`);
  return source.slice(a, b);
}
function tableLiteral(source, marker) {
  const markerIndex = source.indexOf(marker);
  if (markerIndex < 0) throw Error(`Missing production table ${marker}`);
  const start = source.indexOf('{', markerIndex);
  let depth = 0;
  for (let i = start; i < source.length; i++) {
    if (source[i] === '{') depth++;
    if (source[i] === '}' && --depth === 0) return source.slice(start, i + 1);
  }
  throw Error(`Unclosed production table ${marker}`);
}
const engine = fs.readFileSync('tools/bug-reports/grinder-tests.luau', 'utf8').split('local rules = load("Intake")')[0];
const schema = region(network, '\t\tDragState = ByteNet.definePacket(', '\t\tSackRequest =');
const noticeHook = region(foundation, 'local function usePersonalOpeningNotice(', 'local function usePresentationInterruption(');
const noticeSubscriptions = region(noticeHook, '\tReact.useEffect(function()', '\tend, { placeKind })') + '\tend, { placeKind })';
const busyAttribute = foundation.indexOf('localPlayer:SetAttribute(TUTORIAL.CLIENT_PRIMARY_NOTICE_VISIBLE_ATTRIBUTE_NAME, primaryNoticeBusy)');
if (busyAttribute < 0) throw Error('Missing Foundation busy attribute publication');
const busyEffectStart = foundation.lastIndexOf('\tReact.useEffect(function()', busyAttribute);
const busyEffect = foundation.slice(busyEffectStart, foundation.indexOf('\tReact.useEffect(function()', busyAttribute));
const code = `${engine}
local Vector3=vector
local function typeof(value)
 return if type(value)=='table' and getmetatable(value)==vectorMeta then 'Vector3' else host.typeof(value)
end
local CFrame=frame
local rayOrigin,rayDirection=vector.new(0,0,0),vector.new(1,0,0)
local identityRotation={VectorToWorldSpace=function(_,v)return v end,VectorToObjectSpace=function(_,v)return v end}
local rolledRotation={
 VectorToWorldSpace=function(_,v)return vector.new(v.X,-v.Z,v.Y)end,
 VectorToObjectSpace=function(_,v)return vector.new(v.X,v.Z,-v.Y)end,
}
local camera={CFrame=identityRotation,ViewportPointToRay=function()return {Origin=rayOrigin,Direction=rayDirection}end}
local Workspace={CurrentCamera=camera,Raycast=function()return nil end}
local root={Position=vector.zero}
local getRootPart=function()return root end
local getAimViewportPosition=function()return {X=0,Y=0}end
local GameConfig={WORLD_ITEMS={DESKTOP_MIN_DRAG_DEPTH=1,DESKTOP_DRAG_DEPTH_BIAS=0,DESKTOP_MAX_DRAG_DISTANCE=14,MAX_DRAG_DISTANCE=18,ITEM_SIZE=2}}
GameConfig.WORLD_ITEMS.PICKUP_FEEDBACK=${tableLiteral(config, 'PICKUP_FEEDBACK = {')}
local clockNow=0
local os={clock=function()return clockNow end}
local VECTOR_EPSILON=1e-5
local dragRaycastParams={}
local activeScreenDragData,pendingScreenDragData=nil,nil
local activeDraggedItem,pendingDraggedItem=nil,nil
local dragUsesTouch,pendingDragUsesTouch,pendingReleaseRequested,endingDrag=false,false,false,false
local screenPresentedPosition,screenRenderConnection,localDragMotionState=nil,nil,nil
local activeRevision=0
local primaryMouseHeld=true
local noOp=function()end
local updateInteractionTargetIndicator,refreshRaycastFilter,updateFuelIntakePresentation=noOp,noOp,noOp
local updateGrinderVisualHitboxPresentation,updateMobileControls=noOp,noOp
local setItemHighlight,setPresentedCFrame=noOp,noOp
local clearScreenDragPresentation=function()activeScreenDragData=nil;screenPresentedPosition=nil end
local clearDragState=function()activeDraggedItem=nil;clearScreenDragPresentation()end
local ReleasePresentationController={Clear=noOp,ClearFor=noOp}
local WorldItemReleaseRules={Begin=function(position)return {position=position}end}
local RunService={RenderStepped={Connect=function(_,callback)return {Disconnect=noOp,callback=callback}end}}
${region(network, 'local SackAction =', 'local RescueFeedbackCode =')}
${region(network, 'local DragReason =', 'local GeneratorFuelRejectionReason =')}
local Network={DragReason=DragReason,SackReason=SackReason,SackAction=SackAction}
local newNotices={}
local HUDNotificationSources=(function()
 local Color3={fromRGB=function()return {} end}
 local CONFIG=${tableLiteral(hudConfig, 'NOTIFICATIONS = table.freeze({')}
 local COPY=CONFIG.COPY
 local Sources={}
 local HUDNotifications={Show=function(key,text,kind,seconds)table.insert(newNotices,{key=key,text=text,kind=kind,seconds=seconds})end}
 ${region(notificationSources, 'local function message(', 'function Sources.Objective(')}
 ${region(notificationSources, 'function Sources.SackRefusal(', 'function Sources.GeneratorRefusal(')}
 return Sources
end)()
local feedbackAttributes,feedbackWrites,attributeListeners={},{},{}
local LOCAL_PLAYER={
 GetAttribute=function(_,name)return feedbackAttributes[name]end,
 SetAttribute=function(_,name,value)
  feedbackAttributes[name]=value
  table.insert(feedbackWrites,{name=name,value=value})
  for _,listener in attributeListeners[name] or {} do
   if listener.active then listener.callback()end
  end
 end,
 GetAttributeChangedSignal=function(_,name)
  return {Connect=function(_,callback)
   local listener={callback=callback,active=true}
   attributeListeners[name]=attributeListeners[name] or {}
   table.insert(attributeListeners[name],listener)
   return {Disconnect=function()listener.active=false end}
  end}
 end,
}
local localPlayer=LOCAL_PLAYER
local dragStateChanged={Fire=noOp}
local InteractionController={
 _requestEndDrag=function()error('unexpected release')end,
 _getWorldItemTargetPresentation=function(item)return item.presentationName end,
}
${region(client, 'local function createScreenDragData(', 'local function setPresentedCFrame(')}
${region(client, 'local function beginScreenDragPresentation(', 'local function clearDragState(')}
${region(client, 'function InteractionController._showPickupFeedback(', 'function InteractionController._onDragState(')}
${region(client, 'function InteractionController._onDragState(', 'function InteractionController.Init(')}
local equipSounds=0
local playEquipSound=function()equipSounds+=1 end
local storeSounds=0
local SoundCues={play=function(name)if name=='sack_store' then storeSounds+=1 else equipSounds+=1 end end}
${region(hotbar, 'local function handleSackResult(', 'local function getHotbarSlotAttributeName(')}
local count=0
local function expect(value,message)count+=1;assert(value,message)end
local function close(a,b)return math.abs(a.X-b.X)<1e-5 and math.abs(a.Y-b.Y)<1e-5 and math.abs(a.Z-b.Z)<1e-5 end
local function makeItem(position)
 local rotation={VectorToWorldSpace=function(_,v)return v end}
 local item={Position=position,IsA=function(_,name)return name=='BasePart'end,GetAttribute=function()return nil end}
 item.CFrame={Rotation=rotation,PointToObjectSpace=function(_,point)return point-item.Position end}
 return item
end
local function request(item,hit,touch)
 activeDraggedItem=nil;activeScreenDragData=nil;screenPresentedPosition=nil
 pendingDraggedItem=item;pendingDragUsesTouch=touch;pendingReleaseRequested=false
 pendingScreenDragData=createScreenDragData(item,hit,touch)
 return pendingScreenDragData
end
local function acknowledge(item,position,revision)
 InteractionController._onDragState({accepted=true,item=item,position=position,revision=revision or 1,reason=0})
end
-- The server accepted a one-stud clearance lift while physical replication
-- still shows the original floor pose. First prediction must use the ack now.
local corpse=makeItem(vector.new(10,0,0))
local pending=request(corpse,corpse.Position,false)
local originalDepth,originalHit=pending.depth,pending.hitOffset
acknowledge(corpse,vector.new(10,1,0))
expect(feedbackAttributes.PickupFeedbackText==nil and #newNotices==0,'accepted carry still published removed feedback')
expect(close(getScreenDragPosition(),vector.new(10,1,0)),'accepted server lift lost before physical position replicated')
expect(corpse.Position.Y==0,'test no longer models delayed physical replication')
expect(close(screenPresentedPosition,vector.new(10,1,0)),'initial presentation did not start at accepted position')
expect(close(localDragMotionState.position,vector.new(10,1,0)),'release motion seeded from stale physical pose')
expect(activeScreenDragData==pending and pending.depth==originalDepth and pending.hitOffset==originalHit,'ack replaced the original grab depth or hit offset')
expect(close(pending.initialPosition,vector.new(10,0,0)) and close(pending.cameraOffset,vector.new(0,1,0)),'ack correction was not relative to original request pose')
screenPresentedPosition=vector.new(10,1.25,0)
acknowledge(corpse,vector.new(10,2,0),2)
expect(activeScreenDragData==pending and close(pending.cameraOffset,vector.new(0,1,0)),'same-item ack applied the lift twice')
expect(close(getScreenDragPosition(),vector.new(10,1,0)),'same-item ack changed ongoing drag target')
expect(close(screenPresentedPosition,vector.new(10,1.25,0)),'same-item ack snapped ongoing presentation')
expect(activeRevision==2,'same-item ack failed to advance revision')
-- Camera roll/orbit transports the correction in view space instead of
-- preserving an arbitrary world-up offset as the player turns their view.
camera.CFrame=rolledRotation
expect(close(getScreenDragPosition(),vector.new(10,0,1)),'accepted offset did not rotate with camera space')
expect(close(pending.cameraOffset,vector.new(0,1,0)) and pending.hitOffset==originalHit and pending.depth==originalDepth,'camera orbit rewrote the original grab contract')
camera.CFrame=identityRotation
-- New pickup after release records a fresh baseline and cannot inherit the
-- earlier correction even when it targets the same physical instance.
corpse.Position=vector.new(10,2,0);rayOrigin=vector.new(0,2,0)
local fresh=request(corpse,corpse.Position,false)
acknowledge(corpse,corpse.Position,3)
expect(fresh~=pending and close(fresh.cameraOffset,vector.zero),'new request retained the old pickup correction')
expect(close(getScreenDragPosition(),corpse.Position),'fresh pickup moved an already clear item')
-- Off-center desktop grip is preserved when no correction is required.
local desktop=makeItem(vector.new(12,3,4))
rayOrigin=vector.new(0,3.4,4.7)
local desktopHit=vector.new(12,3.4,4.7)
local desktopData=request(desktop,desktopHit,false)
acknowledge(desktop,desktop.Position)
expect(close(desktopData.hitOffset,vector.new(0,.4,.7)),'desktop hit offset was lost')
expect(close(getScreenDragPosition(),desktop.Position),'ordinary off-center desktop drag changed')
expect(close(desktopData.cameraOffset,vector.zero),'ordinary desktop grab gained a correction')
-- A touch grab centers the item even when the selected hit is off-center.
local touch=makeItem(vector.new(9,2,1))
rayOrigin=vector.new(0,2,1)
local touchData=request(touch,vector.new(9,2.8,1.9),true)
acknowledge(touch,touch.Position)
expect(dragUsesTouch and close(touchData.hitOffset,vector.zero),'touch pickup stopped centering the item')
expect(close(getScreenDragPosition(),touch.Position),'ordinary touch-center target changed')
-- Crafted output packets share this path and must keep their clear tray pose.
local crafted=makeItem(vector.new(8,5,-2))
rayOrigin=vector.new(0,5,-2)
local craftedData=request(crafted,crafted.Position,false)
acknowledge(crafted,crafted.Position)
expect(close(getScreenDragPosition(),crafted.Position) and close(craftedData.cameraOffset,vector.zero),'clear crafted output changed pose')
-- A camera already rotated when acceptance arrives uses inverse camera space
-- exactly once, so converting the correction back recovers the accepted pose.
camera.CFrame=rolledRotation;rayOrigin=vector.zero
local rotated=makeItem(vector.new(10,0,0))
local rotatedData=request(rotated,rotated.Position,false)
acknowledge(rotated,vector.new(10,1,0))
expect(close(rotatedData.cameraOffset,vector.new(0,0,-1)),'ack offset was not transformed into camera space')
expect(close(getScreenDragPosition(),vector.new(10,1,0)),'rotated-camera acceptance did not recover authoritative pose')
camera.CFrame=identityRotation
for _, invalid in {'invalid',vector.new(0/0,1,0),vector.new(0,math.huge,0),vector.new(0,0,-math.huge)} do
 local invalidItem=makeItem(vector.new(10,0,0))
 local invalidData=request(invalidItem,invalidItem.Position,false)
 acknowledge(invalidItem,invalid)
 expect(close(invalidData.cameraOffset,vector.zero) and close(screenPresentedPosition,invalidItem.Position),'invalid accepted position contaminated presentation')
 expect(close(getScreenDragPosition(),invalidItem.Position),'invalid accepted position contaminated drag target')
end
local legacy=makeItem(vector.new(10,0,0))
local legacyData=request(legacy,legacy.Position,false)
acknowledge(legacy,nil)
expect(close(legacyData.cameraOffset,vector.zero) and close(getScreenDragPosition(),legacy.Position),'absent optional ack position broke old pickup behavior')
-- Camera availability and range limits remain in the production calculation.
Workspace.CurrentCamera=nil
expect(createScreenDragData(crafted,crafted.Position,false)==nil and getScreenDragPosition()==nil,'missing camera path changed')
Workspace.CurrentCamera=camera
local transient=makeItem(vector.new(10,0,0))
local transientData=request(transient,transient.Position,false)
Workspace.CurrentCamera=nil
local acknowledged=pcall(acknowledge,transient,vector.new(10,1,0))
expect(acknowledged and close(transientData.cameraOffset,vector.zero),'camera loss during acceptance caused an error or invalid camera correction')
expect(close(screenPresentedPosition,vector.new(10,1,0)),'camera loss discarded the authoritative initial presentation pose')
Workspace.CurrentCamera=camera
local far=makeItem(vector.new(60,0,0));rayOrigin=vector.zero
request(far,far.Position,false);acknowledge(far,far.Position)
expect(close(getScreenDragPosition(),vector.new(14,0,0)),'accepted pose bypassed screen-drag range clamp')
-- Camera-space acceptance and an off-center grab may add beyond the grab
-- point limit. The final predicted center must respect the server's range.
local offcenterFar=makeItem(vector.new(60,0,0))
local offcenterFarData=request(offcenterFar,vector.new(58,0,0),false)
acknowledge(offcenterFar,vector.new(63,0,0))
expect(close(offcenterFarData.hitOffset,vector.new(-2,0,0)) and close(offcenterFarData.cameraOffset,vector.new(3,0,0)),'far acceptance fixture lost the off-center grip or correction')
expect(close(getScreenDragPosition(),vector.new(18,0,0)),'corrected off-center prediction exceeded authoritative drag range')
-- Execute feedback handlers with the real reason enums/config. Only Roblox
-- player attributes, item display presentation, and the clock are doubled.
local newCopyForLegacy={
 ['CANNOT DO THAT RIGHT NOW']="Can't Do That Right Now",
 ['MOVE CLOSER TO THE ITEM']='Move Closer to the Item',
 ['ITEM CHANGED - TRY AGAIN']='Item Changed — Try Again',
 ['BRACELET FULL']='Bracelet Full',
 ['WAIT A MOMENT - TRY AGAIN']='Wait a Moment, Then Try Again',
 ['EQUIP A BRACELET FIRST']='Equip a Bracelet First',
}
local function expectNotice(action,text,key)
 local before=#feedbackWrites
 local newBefore=#newNotices
 local revision=feedbackAttributes.PickupFeedbackRevision
 action()
 expect(#feedbackWrites==before+2,'feedback did not publish exactly one text/revision pair: '..text)
 local textWrite,revisionWrite=feedbackWrites[before+1],feedbackWrites[before+2]
 expect(textWrite.name=='PickupFeedbackText' and textWrite.value==text,'feedback selected incorrect copy: '..text)
 expect(revisionWrite.name=='PickupFeedbackRevision' and revisionWrite.value==(if type(revision)=='number' then revision+1 else 1),'feedback revision did not follow the text write')
 expect(#newNotices==newBefore+1,'refusal did not publish exactly one replacement notification')
 local shown=newNotices[#newNotices]
 expect(shown.text==newCopyForLegacy[text] and shown.kind=='Problem' and shown.seconds==3.5,'new refusal copy/kind/lifetime changed')
 expect(shown.key==(key or 'pickup-refusal'),'refusal used incorrect stable key')
end
local function expectSilent(action,message)
 local before,newBefore=#feedbackWrites,#newNotices
 action()
 expect(#feedbackWrites==before and #newNotices==newBefore,message)
end
clockNow=100
local firstCarry=makeItem(vector.new(10,0,0));firstCarry.presentationName='COAL CHUNK'
request(firstCarry,firstCarry.Position,false)
expectSilent(function()acknowledge(firstCarry,firstCarry.Position)end,'first accepted pickup published removed carrying notice')
clockNow=103.999
local secondCarry=makeItem(vector.new(9,0,0));secondCarry.presentationName='ASTRONAUT'
request(secondCarry,secondCarry.Position,true)
expectSilent(function()acknowledge(secondCarry,secondCarry.Position)end,'switching items published removed carrying notice')
expect(activeDraggedItem==secondCarry and dragUsesTouch,'silent accepted pickup blocked touch carry')
expectNotice(function()
 InteractionController._onDragState({accepted=true,item=secondCarry,revision=2,reason=DragReason.Busy})
end,'CANNOT DO THAT RIGHT NOW')
expect(activeDraggedItem==secondCarry and activeRevision==2,'accepted=true refusal dropped the existing carry')
clockNow=104
local thirdCarry=makeItem(vector.new(8,0,0));thirdCarry.presentationName='IRON CHUNK'
request(thirdCarry,thirdCarry.Position,false)
expectSilent(function()acknowledge(thirdCarry,thirdCarry.Position)end,'later accepted pickup published removed carrying notice')
clockNow=108
expectSilent(function()acknowledge(thirdCarry,thirdCarry.Position,3)end,'same-item re-ack published removed carrying notice')
expect(activeDraggedItem==thirdCarry,'same-item re-ack changed active carry')
expectSilent(function()
 InteractionController._onDragState({accepted=false,item=nil,revision=4,reason=DragReason.None})
end,'ordinary release emitted a false success or refusal')
expect(activeDraggedItem==nil,'ordinary release stopped clearing the carry')
local emptyNameCarry=makeItem(vector.new(10,0,0));emptyNameCarry.presentationName=''
request(emptyNameCarry,emptyNameCarry.Position,false)
expectSilent(function()acknowledge(emptyNameCarry,emptyNameCarry.Position)end,'empty item name published removed carrying fallback')
-- Immediate releases must remain silent and keep their existing release behavior.
clockNow=120
local releaseRequests=0
InteractionController._requestEndDrag=function()releaseRequests+=1 end
request(firstCarry,firstCarry.Position,false);pendingReleaseRequested=true
expectSilent(function()acknowledge(firstCarry,firstCarry.Position)end,'pending release announced a carry')
expect(releaseRequests==1,'pending release handling changed')
request(secondCarry,secondCarry.Position,false);primaryMouseHeld=false
expectSilent(function()acknowledge(secondCarry,secondCarry.Position)end,'released desktop button announced a carry')
expect(releaseRequests==2,'desktop acknowledgement stopped releasing an unheld pickup')
primaryMouseHeld=true
-- Refusal copy must cover every known enum, including generic overloaded
-- codes, and remain visible while an item is carried.
local dragExpected={Invalid='CANNOT DO THAT RIGHT NOW',TooFar='MOVE CLOSER TO THE ITEM',Busy='CANNOT DO THAT RIGHT NOW',NotAlive='CANNOT DO THAT RIGHT NOW',Stale='ITEM CHANGED - TRY AGAIN'}
for name,reason in DragReason do
 if name~='None' then
  expect(type(dragExpected[name])=='string','new DragReason needs explicit feedback coverage: '..name)
  expectNotice(function()
   InteractionController._onDragState({accepted=false,item=nil,revision=5,reason=reason})
  end,dragExpected[name])
 end
end
expectNotice(function()InteractionController._showPickupFeedback(DragReason.Busy)end,'CANNOT DO THAT RIGHT NOW')
expectNotice(function()InteractionController._showPickupFeedback(DragReason.Busy)end,'CANNOT DO THAT RIGHT NOW')
expectSilent(function()InteractionController._showPickupFeedback(DragReason.None)end,'None without an item produced feedback')
expectSilent(function()InteractionController._showPickupFeedback(255)end,'unknown drag reason produced invented feedback')
expectSilent(function()
 InteractionController._onDragState({accepted=true,item={IsA=function()return false end},revision=6,reason=DragReason.None})
end,'invalid accepted instance produced carry feedback')
local sackExpected={Invalid='CANNOT DO THAT RIGHT NOW',Full='BRACELET FULL',Cooldown='WAIT A MOMENT - TRY AGAIN',NotAlive='CANNOT DO THAT RIGHT NOW',NotEquipped='EQUIP A BRACELET FIRST',Busy='CANNOT DO THAT RIGHT NOW'}
for _,action in SackAction do
 for name,reason in SackReason do
  if name~='None' then
   expect(type(sackExpected[name])=='string','new SackReason needs explicit feedback coverage: '..name)
   expectNotice(function()handleSackResult({action=action,reason=reason})end,sackExpected[name],'bracelet-refusal')
  end
 end
end
expect(equipSounds==0 and storeSounds==0,'bracelet refusals played a success sound')
for _,action in {SackAction.StoreDragged,SackAction.StoreWorldItem} do
 expectSilent(function()handleSackResult({action=action,reason=SackReason.None})end,'successful storage added an unrequested toast')
end
expect(storeSounds==2 and equipSounds==0,'successful storage lost its store sound')
expectSilent(function()handleSackResult({action=SackAction.DropLast,reason=SackReason.None})end,'successful bracelet drop emitted refusal feedback')
expectSilent(function()handleSackResult({action=SackAction.StoreDragged,reason=255})end,'unknown sack reason produced invented feedback')
expect(storeSounds==2 and equipSounds==0,'drop or unknown bracelet result played a storage sound')
feedbackAttributes.PickupFeedbackRevision='invalid'
expectNotice(function()handleSackResult({action=SackAction.StoreDragged,reason=SackReason.Full})end,'BRACELET FULL','bracelet-refusal')
expectNotice(function()InteractionController._showPickupFeedback(DragReason.TooFar)end,'MOVE CLOSER TO THE ITEM')
-- Execute the real Foundation subscription effect. Unrelated opening/map
-- attributes are fixtures; pickup producers and their config remain real.
GameConfig.RUN_OPENING={FALLBACK_GRANTED_ATTRIBUTE_NAME='Emergency'}
GameConfig.GENERATOR={FUEL_INTAKE={REJECTION_NOTICE_REVISION_ATTRIBUTE='FuelRevision'}}
-- Discovery notices (materials, oxygen hint) have their own runners; stub them here.
GameConfig.OXYGEN={UPGRADE_HINT={REVISION_ATTRIBUTE_NAME='OxygenHintRevision',TEXT_ATTRIBUTE_NAME='OxygenHintText'}}
GameConfig.FIELD_ITEMS={NOTICE={REVISION_ATTRIBUTE_NAME='FieldItemNoticeRevision',TEXT_ATTRIBUTE_NAME='FieldItemNoticeText'}}
local refinedEnqueue=nil
local bindRefinedMaterialNotices=function(enqueue) refinedEnqueue=enqueue return function() end end
local noticeConfig={RECOVERING_ATTRIBUTE_NAME='Recovering',EMERGENCY_WEAPON_CLEAR_NOTICE_REVISION_ATTRIBUTE_NAME='ClearRevision'}
local discoveryConfig={PLAYER_NOTICE_REVISION_ATTRIBUTE='ResourceRevision'}
local mapAttributes={REVEAL_HINT_REVISION='RevealRevision'}
Workspace.FindFirstChild=function()return nil end
Workspace.ChildAdded={Connect=function()return {Disconnect=function()end}end}
Workspace.ChildRemoved={Connect=function()return {Disconnect=function()end}end}
local HUDConfig={NAMES={GAME_MAP='GameMap',GENERATOR_MARKER='GeneratorMarker'},NOTIFICATIONS={GENERATOR_LEVEL_ATTRIBUTE='Level'}}
local placeKind='Game'
local queuedNotices={}
local enqueueRef={current=function(text)table.insert(queuedNotices,text)end}
local cleanupNoticeSubscriptions=nil
local React={useEffect=function(effect)cleanupNoticeSubscriptions=effect()end}
${noticeSubscriptions}
expect(#queuedNotices==0,'mount replayed stale pickup feedback')
InteractionController._showPickupFeedback(DragReason.TooFar)
expect(#queuedNotices==1 and queuedNotices[1]=='MOVE CLOSER TO THE ITEM','drag refusal did not reach the existing notice queue')
handleSackResult({action=SackAction.StoreWorldItem,reason=SackReason.Full})
expect(#queuedNotices==2 and queuedNotices[2]=='BRACELET FULL','bracelet refusal did not reach the existing notice queue')
LOCAL_PLAYER:SetAttribute('PickupFeedbackText',42)
LOCAL_PLAYER:SetAttribute('PickupFeedbackRevision',feedbackAttributes.PickupFeedbackRevision+1)
expect(#queuedNotices==2,'non-text pickup attribute reached the notice queue')
cleanupNoticeSubscriptions()
InteractionController._showPickupFeedback(DragReason.TooFar)
expect(#queuedNotices==2,'unmounted notice hook retained pickup subscription')
local function noticesBlocked(state)
 local recapVisible,abandonConfirmOpen=state.recap,state.abandon
 local craftingOpen,craftingMenuOpen=state.output or state.menu,state.menu
 local raidInterrupting,raidObjectiveWindow=state.raid,state.raidObjective
 ${region(foundation, 'local personalNoticeBlocked =', '\tlocal personalNoticeText, primaryNoticeBusy, personalNoticeBlocksGuidance =')}
 return personalNoticeBlocked==true
end
expect(not noticesBlocked({output=true}),'crafted-output interaction hid refusal feedback')
expect(noticesBlocked({menu=true}),'crafting menu stopped deferring personal notices')
for _,state in {{recap=true},{abandon=true},{raid=true}} do
 expect(noticesBlocked(state),'modal or cinematic stopped deferring personal notices')
end
expect(not noticesBlocked({raid=true,raidObjective=true}),'raid objective window stopped allowing personal notices')
-- The production AdaptiveGuidance blocked expression: only notices that block guidance freeze it (2026-10-20).
local function guidanceBlocked(adaptiveBlocked, personalNoticeVisible, personalNoticeBlocksGuidance)
 return ${(() => { const m = foundation.match(/^\t+blocked = (adaptiveBlocked[^\n]*?),\r?$/m); if (!m) throw Error('Missing AdaptiveGuidance blocked expression'); return m[1]; })()}
end
expect(not guidanceBlocked(false,true,false),'refined-material notice froze adaptive guidance (production expression)')
expect(guidanceBlocked(false,true,true),'blocking personal notice no longer froze adaptive guidance')
expect(guidanceBlocked(true,true,false) and guidanceBlocked(true,false,true),'adaptive blockers stopped freezing guidance')
expect(not guidanceBlocked(false,false,true),'hidden notice froze adaptive guidance')
-- Execute the complete old hook with its real busy publisher: visually hidden
-- notices must still dequeue, finish their timers, and release day/completion gates.
do
 local stateCells,refCells,effectCells={},{},{}
 local stateIndex,refIndex,effectIndex=0,0,0
 local effectsToRun={}
 local dirty=false
 local now=0
 local timers={}
 local task={}
 function task.delay(seconds,callback)
  local timer={at=now+seconds,thread=coroutine.create(callback)}
  table.insert(timers,timer)
  return timer.thread
 end
 function task.cancel(thread)coroutine.close(thread)end
 function task.defer(callback)return task.delay(0,callback)end
 local React={}
 function React.useState(initial)
  stateIndex+=1
  local index=stateIndex
  if stateCells[index]==nil then stateCells[index]={value=initial}end
  return stateCells[index].value,function(nextValue)
   local value=if type(nextValue)=='function' then nextValue(stateCells[index].value) else nextValue
   if value~=stateCells[index].value then stateCells[index].value=value;dirty=true end
  end
 end
 function React.useRef(initial)
  refIndex+=1
  if refCells[refIndex]==nil then refCells[refIndex]={current=initial}end
  return refCells[refIndex]
 end
 function React.useEffect(callback,dependencies)
  effectIndex+=1
  local index=effectIndex
  local previous=effectCells[index]
  local changed=previous==nil or #previous.dependencies~=#dependencies
  if not changed then
   for key,value in dependencies do if previous.dependencies[key]~=value then changed=true;break end end
  end
  if changed then
   if previous and previous.cleanup then previous.cleanup()end
   effectCells[index]={dependencies=table.clone(dependencies)}
   table.insert(effectsToRun,function()effectCells[index].cleanup=callback()end)
  end
 end
 local noop=function()end
 local HUDConfig={NAMES=HUDConfig.NAMES,NOTIFICATIONS=HUDConfig.NOTIFICATIONS}
 local TUTORIAL={CLIENT_PRIMARY_NOTICE_VISIBLE_ATTRIBUTE_NAME='FoundationPrimaryNoticeVisible'}
 GameConfig.RUN_OPENING.NOTICES=${tableLiteral(config, '\t\tNOTICES = {')}
 GameConfig.MAP_GENERATION={DISCOVERY=discoveryConfig,ATTRIBUTES=mapAttributes}
 GameConfig.GENERATOR.FUEL_INTAKE.REJECTION_NOTICE_TEXT='GENERATOR REFUSAL'
 GameConfig.GENERATOR.FUEL_INTAKE.REJECTION_NOTICE_SECONDS=2
 ${noticeHook}
 local lastText,lastBusy,lastBlocksGuidance='',false,true
 local function render()
  repeat
   dirty=false;stateIndex=0;refIndex=0;effectIndex=0;effectsToRun={}
   local primaryNoticeBusy
   lastText,primaryNoticeBusy,lastBlocksGuidance=usePersonalOpeningNotice('Game',false)
   lastBusy=primaryNoticeBusy
   ${busyEffect}
   for _,effect in effectsToRun do effect()end
  until not dirty
 end
 local function advance(seconds)
  now+=seconds
  for _,timer in timers do
   if timer.at<=now and coroutine.status(timer.thread)=='suspended' then
    local ok,err=coroutine.resume(timer.thread);assert(ok,err)
   end
  end
  render()
 end
 render()
 expect(not lastBusy and feedbackAttributes.FoundationPrimaryNoticeVisible==false,'empty notice queue began busy')
 InteractionController._showPickupFeedback(DragReason.TooFar)
 handleSackResult({action=SackAction.StoreWorldItem,reason=SackReason.Full})
 render()
 expect(lastText=='MOVE CLOSER TO THE ITEM' and feedbackAttributes.FoundationPrimaryNoticeVisible==true,'hidden notice hook failed to start queued timer')
 expect(lastBlocksGuidance==true,'refusal notice stopped blocking adaptive guidance')
 advance(GameConfig.RUN_OPENING.NOTICES.DISPLAY_SECONDS)
 expect(lastText=='BRACELET FULL' and lastBusy,'first hidden notice failed to hand off to next queued refusal')
 advance(GameConfig.RUN_OPENING.NOTICES.DISPLAY_SECONDS)
 expect(lastText=='' and not lastBusy and feedbackAttributes.FoundationPrimaryNoticeVisible==false,'hidden notice timers left FoundationPrimaryNoticeVisible stuck')
 -- Refined-material notices keep their queue slot and busy flag but must not freeze guidance (2026-10-20).
 assert(refinedEnqueue~=nil,'refined material binder was not given an enqueue callback')
 refinedEnqueue('+1 Coal Refined (1 Total)')
 render()
 expect(lastText=='+1 Coal Refined (1 Total)' and lastBusy and feedbackAttributes.FoundationPrimaryNoticeVisible==true,'refined notice left the personal queue')
 expect(lastBlocksGuidance==false,'refined-material notice froze adaptive guidance')
 InteractionController._showPickupFeedback(DragReason.TooFar)
 advance(GameConfig.RUN_OPENING.NOTICES.DISPLAY_SECONDS)
 expect(lastText=='MOVE CLOSER TO THE ITEM' and lastBlocksGuidance==true,'refusal after a refined notice did not block guidance')
 advance(GameConfig.RUN_OPENING.NOTICES.DISPLAY_SECONDS)
 expect(lastText=='' and lastBlocksGuidance==true,'empty notice slot reported non-blocking')
 for _,effect in effectCells do if effect.cleanup then effect.cleanup()end end
end
-- The actual server packet must include the already-resolved accepted pose.
local Players={}
local player={Parent=Players}
local sent,recipient=nil,nil
local Packets={DragState={sendTo=function(packet,target)sent=packet;recipient=target end}}
${region(server, 'local function isFiniteNumber(', 'local function validateResourcePickupDefinitions(')}
${region(server, 'local function sendDragState(', 'local function notifyItemReleased(')}
local authoritative=makeItem(vector.new(10,1,0))
sendDragState(player,true,authoritative,7,0)
expect(sent~=nil and sent.accepted and sent.item==authoritative and sent.revision==7 and recipient==player,'accepted packet contract changed')
expect(sent.position~=nil and close(sent.position,authoritative.Position),'accepted server packet omitted authoritative lift')
sendDragState(player,false,nil,8,1)
expect(not sent.accepted and sent.position==nil and sent.item==nil,'rejected packet supplied a phantom accepted pose')
sendDragState(player,false,authoritative,9,1)
expect(sent.position==nil,'rejected item packet leaked an accepted pose')
for _, invalid in {vector.new(0/0,1,0),vector.new(0,math.huge,0),vector.new(0,0,-math.huge)} do
 authoritative.Position=invalid
 sendDragState(player,true,authoritative,10,0)
 expect(sent.position==nil,'server packet transmitted a nonfinite accepted position')
end
local previous=sent;player.Parent=nil;sendDragState(player,true,authoritative,10,0)
expect(sent==previous,'server acknowledged a departed player')
local schema=[====[${schema}]====]
expect(string.match(schema,'position%s*=%s*ByteNet%.optional%(%s*ByteNet%.vec3%s*%)')~=nil,'DragState schema does not transmit optional accepted position')
print('PASS '..count..' accepted drag pose, input, packet, and pickup feedback assertions')
`;
const file = path.resolve('tmp/onboarding-overhaul-20261009/drag-acceptance-tests.luau');
fs.mkdirSync(path.dirname(file), { recursive: true });
fs.writeFileSync(file, code);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
