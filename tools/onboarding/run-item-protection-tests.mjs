import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
const read = file => fs.readFileSync(file, 'utf8');
const world = read('src/server/Systems/WorldItemSystem.luau');
const sack = read('src/server/Systems/SackSystem.luau');
const organic = read('src/server/Systems/OrganicProcessorSystem.luau');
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
 return {Connect=function(_,fn) local c={active=true}; function c:Disconnect() self.active=false end; table.insert(entries,{fn=fn,c=c}); return c end,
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
local machinesReady=true
local workspace={Raycast=function() return {Position=vector(0,0,0),Normal=vector(0,1,0)} end,GetAttribute=function(_,key) return if key=='OpeningMachinesReady' then machinesReady else nil end}
local Workspace=workspace
local player={Parent=Players,GetAttribute=function(_,key) return if key=='RunSessionAuthorized' then true else nil end}
local unfunded=true
local BraceletOnboardingSystem={HasUnfundedDemand=function() return unfunded end}
local GameConfig={RUN_OPENING={CONSTRUCTION={MACHINES_READY_ATTRIBUTE='OpeningMachinesReady'}},MINING={DROP_HEIGHT=2,RESOURCES={Coal={pickupItemTypes={Fragment='Coal_Fragment',Chunk='Coal_Chunk'}}}},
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
${region(sack,'local function getLoadoutStorageCapacity','local function syncCapacityFromLoadout')}
expect(getLoadoutStorageCapacity(capacityPlayer)==0,'empty equipment still grants storage')
storageType='LunarBraceletT1'
expect(getLoadoutStorageCapacity(capacityPlayer)==10,'T1 does not unlock storage')
local SackSystem={}
local playerSacks={[player]={items={},capacity=0}}
local function syncAttributes() end
${region(sack,'function SackSystem.TryGrantStartingItem','function SackSystem.SetCapacity')}
expect(not SackSystem.TryGrantStartingItem(player,'Lunar_MRE'),'food kit delivered before bracelet')
playerSacks[player].capacity=10
expect(SackSystem.TryGrantStartingItem(player,'Lunar_MRE'),'pending food could not deliver after bracelet')
local function node(name) return setmetatable({Name=name},{__index=function(_,key) return node(key) end}) end
local Rules=(function() ${sources.Rules} end)()
local modules={GameConfig=GameConfig,OpeningCoalRules=Rules,BraceletOnboardingSystem=BraceletOnboardingSystem,RunState=RunState,WorldItemSystem=WorldItemSystem}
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
expect(not WorldItemSystem.IsStorableItem(item) and WorldItemSystem.GetFuelValue(item)==nil,'protected Coal can be stored or burned')
local before=created
expect(coal.SpawnDrop('node','Small',1,'Coal_Fragment',vector(0,2,0),player)==nil and created==before,'duplicate callback minted Coal')
item:SetAttribute('State','Dragged'); item.Position=vector(0,-200,0)
coal.RecoverRequiredDrops()
expect(created==before and item.Parent~=nil,'carried material was replaced')
item:SetAttribute('State','Locked')
coal.RecoverRequiredDrops()
expect(created==before,'processor-owned material was replaced')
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
expect(not WorldItemSystem.TryLockWorldItem(corpse,'Corpse'),'required corpse accepted by unrelated processor')
expect(WorldItemSystem.GetFuelValue(corpse)==3,'required corpse cannot refuel shield')
corpse:SetAttribute('OpeningRequiredFuel',false)
expect(WorldItemSystem.TryLockWorldItem(corpse,'Corpse'),'startup completion did not release corpse restrictions')
do
 local ShieldGenerator={IsActive=function() return true end}
 local OrganicProcessorRules={CanAcceptFuel=function() return true end}
 local currentFuel=0
 local CONFIG={CAPACITY=120}
 local function resolveInputValue() return 3 end
 local function overlapsIntake() return true end
 local function updateReplicatedState() end
 local function updateFuelBar() end
 local function startProducer() end
 WorldItemSystem.GetItemType=function(item) return recordsByPart[item].itemType end
 ${region(organic,'local function tryClaimInput','local function onItemReleased')}
 local protected=createItem('Coal_Chunk',vector(0,2,0),false,true)
 protected:SetAttribute('OpeningRequiredCoal',true); unfunded=true
 expect(not tryClaimInput(protected,true) and protected.Parent~=nil and currentFuel==0,'Organic Processor burned bracelet lesson material')
 unfunded=false
 machinesReady=false
 expect(not tryClaimInput(protected,true) and protected.Parent~=nil and currentFuel==0 and recordsByPart[protected].state=='World','unfinished Organic Processor consumed or locked a valid input')
 machinesReady=true
 expect(tryClaimInput(protected,true) and currentFuel==3,'funded surplus Coal stayed blocked from ordinary processing')
end
print('PASS '..checks..' production item protection and Coal recovery checks')
`;
const file=path.resolve('tmp/onboarding-overhaul-20261009/item-protection-tests.luau');
fs.mkdirSync(path.dirname(file),{recursive:true}); fs.writeFileSync(file,fixture);
const result=spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'),[file],{encoding:'utf8'});
process.stdout.write(result.stdout||'');process.stderr.write(result.stderr||'');process.exitCode=result.status??1;
