import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const client = fs.readFileSync('src/client/Controllers/InteractionController.luau', 'utf8');
const server = fs.readFileSync('src/server/Systems/WorldItemSystem.luau', 'utf8');
const network = fs.readFileSync('src/shared/Modules/Network.luau', 'utf8');
function region(source, start, end) {
  const a = source.indexOf(start), b = source.indexOf(end, a + start.length);
  if (a < 0 || b < 0) throw Error(`Missing production region ${start}`);
  return source.slice(a, b);
}
const engine = fs.readFileSync('tools/bug-reports/grinder-tests.luau', 'utf8').split('local rules = load("Intake")')[0];
const schema = region(network, '\t\tDragState = ByteNet.definePacket(', '\t\tSackRequest =');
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
local updateGrinderVisualHitboxPresentation,updateMobileControls,updateDesktopStorePrompt,updateDesktopEatPrompt=noOp,noOp,noOp,noOp
local setItemHighlight,setPresentedCFrame=noOp,noOp
local clearScreenDragPresentation=function()activeScreenDragData=nil;screenPresentedPosition=nil end
local clearDragState=function()activeDraggedItem=nil;clearScreenDragPresentation()end
local ReleasePresentationController={Clear=noOp}
local WorldItemReleaseRules={Begin=function(position)return {position=position}end}
local RunService={RenderStepped={Connect=function(_,callback)return {Disconnect=noOp,callback=callback}end}}
local Network={DragReason={None=0}}
local dragStateChanged={Fire=noOp}
local InteractionController={_requestEndDrag=function()error('unexpected release')end}
${region(client, 'local function createScreenDragData(', 'local function setPresentedCFrame(')}
${region(client, 'local function beginScreenDragPresentation(', 'local function clearDragState(')}
${region(client, 'function InteractionController._onDragState(', 'function InteractionController.Init(')}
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
print('PASS '..count..' accepted drag pose, input, and packet assertions')
`;
const file = path.resolve('tmp/onboarding-overhaul-20261009/drag-acceptance-tests.luau');
fs.mkdirSync(path.dirname(file), { recursive: true });
fs.writeFileSync(file, code);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
