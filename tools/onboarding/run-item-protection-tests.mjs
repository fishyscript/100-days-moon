import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
const read = file => fs.readFileSync(file, 'utf8');
const world = read('src/server/Systems/WorldItemSystem.luau');
const sack = read('src/server/Systems/SackSystem.luau');
const region = (source, start, end) => {
  const a = source.indexOf(start), b = source.indexOf(end, a + start.length);
  if (a < 0 || b < 0) throw Error(`Missing ${start}`);
  return source.slice(a,b);
};
const sources = {
  Rules: read('src/shared/Modules/OpeningCoalRules.luau'),
  Coal: read('src/server/Systems/OpeningCoalSystem.luau'),
};
const fixture = `
local checks = 0
local function expect(ok, message) assert(ok,message); checks+=1 end
local function signal()
 local entries={}
 return {entries=entries,Connect=function(_,fn) local c={active=true}; function c:Disconnect() self.active=false end; table.insert(entries,{fn=fn,c=c}); return c end,
 Fire=function(_,...) for _,e in entries do if e.c.active then e.fn(...) end end end}
end
local vectorMethods={}
local function vector(x,y,z) return setmetatable({X=x,Y=y,Z=z},vectorMethods) end
vectorMethods.__add=function(a,b) return vector(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
vectorMethods.__mul=function(a,b) return vector(a.X*b,a.Y*b,a.Z*b) end
vectorMethods.__unm=function(a) return vector(-a.X,-a.Y,-a.Z) end
vectorMethods.__index=function(a,key) if key=='Magnitude' then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end end
local Vector3={new=vector,yAxis=vector(0,1,0)}
local Players={GetPlayers=function() return {} end}
local workspace={FindFirstChild=function() return nil end,Raycast=function() return {Position=vector(0,0,0),Normal=vector(0,1,0)} end}
local Workspace=workspace
local player={Parent=Players,GetAttribute=function(_,key) return if key=='RunSessionAuthorized' then true else nil end}
local unfunded=true
local BraceletOnboardingSystem={HasUnfundedDemand=function() return unfunded end}
local GameConfig={RAIDS={GAME_MAP_NAME='GameMap'},GENERATOR={FIRST_ACTIVE_LEVEL=1,LEVELS={1,2,3,4,5}},RUN_OPENING={CONSTRUCTION={MACHINES_READY_ATTRIBUTE='OpeningMachinesReady'}},MINING={DROP_HEIGHT=2,RESOURCES={Coal={pickupItemTypes={Fragment='Coal_Fragment',Chunk='Coal_Chunk'}}}},
 WORLD_ITEMS={OPENING_COAL_RECOVERY={INTERVAL_SECONDS=1,GROUND_RAY_HEIGHT_STUDS=64,GROUND_RAY_DEPTH_STUDS=160,BURIED_MARGIN_STUDS=1,MIN_GROUND_NORMAL_Y=.7}},
 MAP_GENERATION={TERRAIN={BOTTOM_Y=-100}},CONSUMABLES={Lunar_MRE={storable=true}},CLASSES={STARTING_ITEM_TYPES={Lunar_MRE=true}}}
local UpgradeCatalog={GetStartingPickaxeItemType=function() return 'Pickaxe' end}
local WorldItemSystem={}
local recordsByPart={}
local created=0
local function createItem(itemType,position,stored,capBypass)
 expect(capBypass,'required supply did not bypass ordinary cap')
 created+=1
 local attrs={State='World'}
 local item={Parent=workspace,Position=position,Size=vector(1,1,1),Destroying=signal(),GetAttribute=function(_,k) return attrs[k] end,SetAttribute=function(_,k,v) attrs[k]=v end}
 function item:IsA(kind) return kind=='BasePart' end
 function item:Destroy() self.Destroying:Fire(); self.Parent=nil end
 recordsByPart[item]={part=item,root=item,itemType=itemType,state='World',storable=true,fuelValue=3,revision=1}
 return item
end
${region(world,'function WorldItemSystem.SpawnRequiredOpeningItem','function WorldItemSystem.SpawnConsumable')}
local WORLD_ITEM_TAG='WorldItem'
local CollectionService={HasTag=function() return true end}
local function isFiniteNumber(n) return n==n and math.abs(n)<math.huge end
local function isRecordRootInWorkspace(record) return record.root.Parent==workspace end
local function nextRevision(n) return n+1 end
local function transition(record,old,new) if record.state~=old then return false end; record.state=new; return true end
WorldItemSystem.ResolveItemHandle=function(item) return if recordsByPart[item] then item else nil end
WorldItemSystem.GetItemRoot=function(item) return if recordsByPart[item] then item else nil end
WorldItemSystem.SetLastInteractor=function() end
WorldItemSystem.GetWorldItemsContainer=function() return {} end
WorldItemSystem.IsWorldItemLocked=function(item) return item:GetAttribute('State')=='Locked' end
WorldItemSystem.DestroyItem=function(item) if item.Parent then item:Destroy() end; recordsByPart[item]=nil; return true end
${region(world,'function WorldItemSystem.GetFuelValue','function WorldItemSystem.ConsumeFuelItem')}
${region(world,'function WorldItemSystem.IsStorableItem','function WorldItemSystem.ConsumeWorldItem')}
${region(world,'function WorldItemSystem.TryLockWorldItem','function WorldItemSystem.UnlockWorldItem')}
local RunState={IsActive=function() return true end,IsPlayerAliveInRun=function() return true end}
local ClassState={IsReady=function() return true end}
local storageType=nil
local STORAGE_ITEM_ATTRIBUTE='HotbarSlot2ItemType'
local capacityPlayer={GetAttribute=function() return storageType end}
UpgradeCatalog.IsStorageItem=function(value) return value=='LunarBraceletT1' end
UpgradeCatalog.GetStorageCapacity=function() return 10 end
local extraSlots=0
local PassOwnership={GetExtraBraceletSlots=function() return extraSlots end}
${region(sack,'local function getLoadoutStorageCapacity','local function syncCapacityFromLoadout')}
expect(getLoadoutStorageCapacity(capacityPlayer)==0,'empty equipment still grants storage')
extraSlots=1
expect(getLoadoutStorageCapacity(capacityPlayer)==0,'bracelet slot pass grants storage without a bracelet')
extraSlots=0
storageType='LunarBraceletT1'
expect(getLoadoutStorageCapacity(capacityPlayer)==10,'T1 does not unlock storage')
extraSlots=1
expect(getLoadoutStorageCapacity(capacityPlayer)==11,'bracelet slot pass did not add a slot')
extraSlots=0
local SackSystem={}
local playerSacks={[player]={items={},capacity=0}}
local function syncAttributes() end
local function notifyStored() end
${region(sack,'function SackSystem.TryGrantStartingItem','function SackSystem.SetCapacity')}
expect(not SackSystem.TryGrantStartingItem(player,'Lunar_MRE'),'food kit delivered before bracelet')
playerSacks[player].capacity=10
expect(SackSystem.TryGrantStartingItem(player,'Lunar_MRE'),'pending food could not deliver after bracelet')
local function node(name) return setmetatable({Name=name},{__index=function(_,key) return node(key) end}) end
local Rules=(function() ${sources.Rules} end)()
local modules={GameConfig=GameConfig,WorldGeometry={GetRevealRadius=function()return 128 end},OpeningCoalRules=Rules,GroundQuery={GroundRaycastParams=function() return {FilterDescendantsInstances={workspace.Terrain}} end,SyncGroundRaycastParams=function(params) return params end},BraceletOnboardingSystem=BraceletOnboardingSystem,RunState=RunState,WorldItemSystem=WorldItemSystem}
local services={ReplicatedStorage=node('ReplicatedStorage'),Players=Players,Workspace=workspace}
local game={GetService=function(_,name) return services[name] end}
local script=node('OpeningCoalSystem')
local require=function(ref) return assert(modules[ref.Name],ref.Name) end
local RaycastParams={new=function() return {} end}
local Enum={RaycastFilterType={Exclude=1}}
local coal=(function() ${sources.Coal} end)()
expect(WorldItemSystem.SpawnRequiredOpeningItem('SpaceKnife',vector(0,2,0))==nil,'cap bypass accepted unrelated item')
local item=coal.SpawnDrop('node','Small',1,'Coal_Fragment',vector(0,2,0),player)
expect(item~=nil and item:GetAttribute('SourceOreNodeId')=='node','configured Coal reward did not spawn with provenance')
-- Crew coal goes in a bracelet but never in the generator (docs/specs/bracelet-crew-coal.md).
expect(WorldItemSystem.IsStorableItem(item) and WorldItemSystem.GetFuelValue(item)==nil,'protected Coal must store but never burn')
local before=created
expect(coal.SpawnDrop('node','Small',1,'Coal_Fragment',vector(0,2,0),player)==nil and created==before,'duplicate callback minted Coal')
item:SetAttribute('State','Dragged'); item.Position=vector(0,-200,0)
coal.RecoverRequiredDrops()
expect(created==before and item.Parent~=nil,'carried material was replaced')
item:SetAttribute('State','Locked')
coal.RecoverRequiredDrops()
expect(created==before,'locked material was replaced')
item:SetAttribute('State','World'); coal.RecoverRequiredDrops()
expect(created==before+1 and item.Parent==nil,'lost material was not atomically retired and restored')
local replacement=nil
for candidate in recordsByPart do replacement=candidate end
expect(replacement and replacement:GetAttribute('OpeningCoalDropId')==item:GetAttribute('OpeningCoalDropId'),'recovery minted a new resource identity')
replacement:SetAttribute('OpeningCoalProcessed',true); WorldItemSystem.DestroyItem(replacement)
before=created; coal.RecoverRequiredDrops()
expect(created==before,'processed resource replenished shared materials')
local chunk=coal.SpawnDrop('node','Small',2,'Coal_Chunk',vector(0,2,0),player)
unfunded=false
expect(WorldItemSystem.IsStorableItem(chunk) and WorldItemSystem.GetFuelValue(chunk)==3,'fully funded crew left surplus Coal unusable')
chunk:Destroy(); before=created; coal.RecoverRequiredDrops()
expect(created==before,'fully funded demand still restored excess raw Coal')
local corpse=createItem('Corpse',vector(0,2,0),false,true); corpse:SetAttribute('OpeningRequiredFuel',true)
expect(not WorldItemSystem.IsStorableItem(corpse),'required corpse entered storage')
expect(not WorldItemSystem.TryLockWorldItem(corpse,'Corpse'),'required corpse accepted an unrelated item lock')
expect(WorldItemSystem.GetFuelValue(corpse)==3,'required corpse cannot refuel shield')
corpse:SetAttribute('OpeningRequiredFuel',false)
expect(WorldItemSystem.TryLockWorldItem(corpse,'Corpse'),'startup completion did not release corpse restrictions')
-- Crew coal carried in a bracelet (docs/specs/bracelet-crew-coal.md): the real OpeningCoalSystem,
-- WorldItemSystem snapshot and storage, and SackSystem restore, spill, rejoin, feed and fuel code.
unfunded=true
GameConfig.WORLD_ITEMS.SPILL_RADIUS=4
local warnings=0
local function warn() warnings+=1 end
local draggedByPlayer={}
local function beginRigidCarry() return true end
local function finishRigidCarry() end
local function sendDragState() end
local function removeRecord(record) recordsByPart[record.part]=nil end
${region(world,'local function snapshotStoredItem(','local function takeRecordForStorage(')}
${region(world,'local function takeRecordForStorage(','function WorldItemSystem.CanUseHeldCraftedOutput')}
local function storeInBracelet(piece)
 local record=assert(recordsByPart[piece],'piece has no world-item record')
 record.storedItem={kind='WorldItem',itemType=record.itemType}
 record.destroyOnConsume=true
 return takeRecordForStorage(record,player)
end
local function liveWithId(id)
 local count=0
 for candidate in recordsByPart do if candidate:GetAttribute('OpeningCoalDropId')==id then count+=1 end end
 return count
end
local function findLive(id)
 for candidate in recordsByPart do if candidate:GetAttribute('OpeningCoalDropId')==id then return candidate end end
 return nil
end
local held=coal.SpawnDrop('vein','Small',1,'Coal_Chunk',vector(0,2,0),player)
local heldId=held:GetAttribute('OpeningCoalDropId')
expect(type(heldId)=='string' and not coal.IsHeldDrop(heldId),'a loose piece counted as held')
local shared={kind='WorldItem',itemType='Coal_Chunk'}
local plain={GetAttribute=function() return nil end}
expect(snapshotStoredItem({storedItem=shared,part=plain})==shared,'ordinary coal carried a crew identity')
local entry=storeInBracelet(held)
expect(entry~=nil and entry.kind=='WorldItem' and entry.openingCoalDropId==heldId,'crew coal entered the bracelet without its identity')
expect(held.Parent==nil and held:GetAttribute('State')=='Stored','the real storage path did not mark and destroy the piece')
expect(coal.IsHeldDrop(heldId),'a stored piece was not held')
coal.RecoverRequiredDrops()
expect(liveWithId(heldId)==0,'recovery respawned crew coal that is in a bracelet')
local restorers={}
local OpeningCoalSystem=coal
local spawnedStored={}
local spawnFails=false
WorldItemSystem.SpawnStoredItem=function(itemType,position,bypass,source,exact)
 if spawnFails then return nil end
 local piece=createItem(itemType,position,true,true)
 table.insert(spawnedStored,{bypass=bypass,source=source,exact=exact})
 return piece
end
${region(sack,'local function restoreStoredItem(','\n-- Fuel dropped while facing the generator')}
spawnFails=true
expect(restoreStoredItem(entry,vector(5,2,0),'Drop',player)==nil and coal.IsHeldDrop(heldId),'a failed drop released held coal')
spawnFails=false
local dropped=restoreStoredItem(entry,vector(5,2,0),'Drop',player)
expect(dropped~=nil and dropped:GetAttribute('OpeningCoalDropId')==heldId and dropped:GetAttribute('OpeningRequiredCoal')==true,'dropped crew coal lost its identity')
expect(not coal.IsHeldDrop(heldId),'a dropped piece stayed held')
local last=spawnedStored[#spawnedStored]
expect(last.bypass==true and last.source==player and last.exact==false,'a crew coal drop did not bypass the world-item cap')
restoreStoredItem({kind='WorldItem',itemType='Coal_Chunk'},vector(5,2,0),'Drop',player)
expect(spawnedStored[#spawnedStored].bypass==false,'an ordinary drop bypassed the world-item cap')
expect(WorldItemSystem.IsStorableItem(dropped) and WorldItemSystem.GetFuelValue(dropped)==nil,'dropped crew coal became fuel')
dropped.Position=vector(0,-200,0)
before=created; coal.RecoverRequiredDrops()
expect(created==before+1,'a dropped piece that was lost never came back')
local recovered=findLive(heldId)
expect(liveWithId(heldId)==1 and recovered~=nil and recovered~=dropped,'recovery did not restore exactly one piece with the same identity')
-- Deferred signals: storage marked and destroyed the piece, but its Destroying handler hasn't run.
local pendingRecord=recordsByPart[recovered]
pendingRecord.storedItem={kind='WorldItem',itemType=pendingRecord.itemType}
pendingRecord.destroyOnConsume=true
local lateHandlers={}
for _,connection in recovered.Destroying.entries do table.insert(lateHandlers,connection.fn) end
recovered.Destroying.Fire=function() end
entry=takeRecordForStorage(pendingRecord,player)
expect(entry~=nil and entry.openingCoalDropId==heldId,'a second store lost the identity')
coal.RecoverRequiredDrops()
expect(liveWithId(heldId)==0 and coal.IsHeldDrop(heldId),'a stored piece awaiting its Destroying signal was respawned')
for _,handler in lateHandlers do handler() end
expect(coal.IsHeldDrop(heldId),'a late Destroying handler unheld stored coal')
local RESOURCE_PICKUP_FUEL_VALUES={Coal_Chunk=3}
${region(sack,'local function isReservedCoal(','local function cloneStoredItems(')}
${region(sack,'local function cloneStoredItems(','local function getStoredRawIronUnits(')}
local FULL_CIRCLE_RADIANS=math.pi*2
local pendingSpills={}
local function getSpillPosition() return vector(0,2,20) end
${region(sack,'local function spillItems(','function SackSystem.RestoreRejoinSnapshot')}
${region(sack,'function SackSystem.ReleaseRejoinSnapshot','function SackSystem.Init')}
-- A death spill restores held crew coal as the same piece.
local sackOfPlayer=playerSacks[player]
sackOfPlayer.items={entry}
SackSystem.SpillContents(player,vector(0,2,9))
expect(#sackOfPlayer.items==0 and liveWithId(heldId)==1 and not coal.IsHeldDrop(heldId),'a death spill did not restore crew coal')
expect(spawnedStored[#spawnedStored].source==nil and spawnedStored[#spawnedStored].bypass==true,'a death spill did not spill crew coal')
entry=storeInBracelet(findLive(heldId))
-- Disconnecting while a crewmate needs coal: it spills at once; the rest waits in the snapshot.
local mre={kind='WorldItem',itemType='Lunar_MRE'}
sackOfPlayer.items={mre,entry}
local snapshotTaken=SackSystem.TakeRejoinSnapshot(player)
expect(#snapshotTaken.items==1 and snapshotTaken.items[1].itemType=='Lunar_MRE','the rejoin snapshot kept crew coal a crewmate needs')
expect(#sackOfPlayer.items==0 and liveWithId(heldId)==1 and not coal.IsHeldDrop(heldId),'disconnecting did not spill crew coal')
entry=storeInBracelet(findLive(heldId))
expect(getStoredFuelValue(entry)==0,'crew coal in a bracelet counted as fuel')
expect(getStoredFuelValue({kind='WorldItem',itemType='Coal_Chunk'})==3,'ordinary coal in a bracelet lost its fuel value')
local hand={asked=0,consumed=0}
local ShieldGenerator={ResolveHandFeedPosition=function() hand.asked+=1; return vector(0,0,0) end,ConsumeHandFedItem=function() hand.consumed+=1; return true end}
WorldItemSystem.GetStoredFuelValue=function(itemType) return RESOURCE_PICKUP_FUEL_VALUES[itemType] end
WorldItemSystem.TakeNearbyForStorage=function() return nil end
${region(sack,'local function feedGenerator(','\nfunction SackSystem.DropLast')}
local fed,again=feedGenerator(player,entry)
expect(not fed and again==nil and hand.asked==0 and coal.IsHeldDrop(heldId),'crew coal fed the generator while a crewmate needs it')
fed=feedGenerator(player,{kind='WorldItem',itemType='Coal_Chunk'})
expect(fed and hand.consumed==1,'ordinary coal in a bracelet stopped feeding the generator')
unfunded=false
expect(getStoredFuelValue(entry)==3,'crew coal stayed unusable after every bracelet was paid')
-- Paid up: a disconnected bracelet keeps its coal for the rejoin, then the release spills it.
sackOfPlayer.items={entry}
snapshotTaken=SackSystem.TakeRejoinSnapshot(player)
expect(#snapshotTaken.items==1 and snapshotTaken.items[1].openingCoalDropId==heldId and coal.IsHeldDrop(heldId),'a paid-up crew snapshot dropped its coal')
SackSystem.ReleaseRejoinSnapshot(snapshotTaken,vector(0,2,30))
expect(liveWithId(heldId)==1 and not coal.IsHeldDrop(heldId),'a released rejoin snapshot did not restore crew coal')
entry=storeInBracelet(findLive(heldId))
fed=feedGenerator(player,entry)
expect(fed and hand.consumed==2 and not coal.IsHeldDrop(heldId),'paid-up crew coal could not feed the generator')
expect(warnings==0 and #pendingSpills==0,'a crew coal restore warned or queued a spill')
print('PASS '..checks..' production item protection and Coal recovery checks')
`;
const file=path.resolve('tmp/onboarding-overhaul-20261009/item-protection-tests.luau');
fs.mkdirSync(path.dirname(file),{recursive:true}); fs.writeFileSync(file,fixture);
const result=spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'),[file],{encoding:'utf8'});
process.stdout.write(result.stdout||'');process.stderr.write(result.stderr||'');process.exitCode=result.status??1;
