import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Runs the production ledger and crafting transaction. Roblox instances and
// networking are doubles; authored-model physics still require Studio.
const onboarding = fs.readFileSync('src/server/Systems/BraceletOnboardingSystem.luau', 'utf8');
const runSession = fs.readFileSync('src/server/Systems/RunSessionSystem.luau', 'utf8');
const adapter = runSession.slice(runSession.indexOf('local function bindBraceletOnboarding()'),runSession.indexOf('function RunSessionSystem.Init()'));
const rules = fs.readFileSync('src/shared/Modules/BraceletOnboardingRules.luau', 'utf8');
const crafting = fs.readFileSync('src/server/Systems/CraftingSystem.luau', 'utf8');
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
const configFrom = gameConfig.indexOf('\tBRACELET_ONBOARDING = {');
const configTo = gameConfig.indexOf('\n\tCRAFTING = {', configFrom);
const config = gameConfig.slice(configFrom, configTo);
function extract(start, end) {
  const from = crafting.indexOf(start), to = crafting.indexOf(end, from + start.length);
  if (from < 0 || to < 0) throw Error(`Missing production region ${start}`);
  return crafting.slice(from, to);
}
const fixture = `--!strict
local tested=0
local function expect(condition,message) assert(condition,message); tested+=1 end
local Rules=(function() ${rules} end)()
local GameConfig={RUN_OPENING={CONSTRUCTION={MACHINES_READY_ATTRIBUTE='OpeningMachinesReady'}},${config}}
-- This suite covers the crafted-bracelet ledger, which GRANT_ON_ARRIVAL=false restores.
GameConfig.BRACELET_ONBOARDING.GRANT_ON_ARRIVAL=false
local function signal()
 local listeners={}
 return {Connect=function(_,callback)
   local connection={connected=true}; function connection:Disconnect() self.connected=false end
   table.insert(listeners,{connection=connection,callback=callback}); return connection
 end,Fire=function(_,...) for _,listener in listeners do if listener.connection.connected then listener.callback(...) end end end}
end
local function node(name) return setmetatable({Name=name},{__index=function(_,key) return node(key) end}) end
local function position(x,y,z)
 return setmetatable({X=x,Y=y,Z=z},{__sub=function(a,b) local dx,dy,dz=a.X-b.X,a.Y-b.Y,a.Z-b.Z; return {Magnitude=math.sqrt(dx*dx+dy*dy+dz*dz)} end})
end
local function makeEnvironment(expectedIds,connectedIds,initiallyActive)
 local Players={PlayerAdded=signal()}
 local players={}
 local function newPlayer(userId)
  local attributes={CraftingActive=true,IsAlive=true}
  return {UserId=userId,Parent=Players,GetAttribute=function(_,name) return attributes[name] end,SetAttribute=function(_,name,value) attributes[name]=value end}
 end
 for _,userId in connectedIds do table.insert(players,newPlayer(userId)) end
 function Players:GetPlayers() return players end
 function Players:GetPlayerByUserId(userId) for _,player in players do if player.UserId==userId then return player end end; return nil end
 local workspaceAttributes={}
 local Workspace={SetAttribute=function(_,name,value) workspaceAttributes[name]=value end,GetAttribute=function(_,name) return workspaceAttributes[name] end}
 local active=initiallyActive
 local stateChanged,departed=signal(),signal()
 local RunState={IsActive=function() return active end,OnStateChanged=function(callback) return stateChanged:Connect(callback) end,
  GetParticipantUserIds=function() return connectedIds end,IsPlayerAliveInRun=function(player) return active and player:GetAttribute("IsAlive")==true end,
  CanPlayerAct=function(player) return active and player:GetAttribute("IsAlive")==true end,GetOriginalCrewSize=function() return #expectedIds end}
 local RunSessionSystem={GetExpectedParticipantUserIds=function() return expectedIds end,OnParticipantDeparted=function(callback) return departed:Connect(callback) end}
 local guid=0
 local services={Players=Players,Workspace=Workspace,ReplicatedStorage=node("ReplicatedStorage"),HttpService={GenerateGUID=function() guid+=1; return "receipt-"..guid end}}
 local game={GetService=function(_,service) return assert(services[service],service) end}
 local script=node("BraceletOnboardingSystem")
 local modules={GameConfig=GameConfig,BraceletOnboardingRules=Rules,RunState=RunState,RunSessionSystem=RunSessionSystem}
 local require=function(ref) return assert(modules[ref.Name],ref.Name) end
 local module=(function() ${onboarding} end)()
 local function item(id)
  local attrs={ItemType="LunarBraceletT1",CraftedOutputId=id}
  local result={Parent=Workspace,Position=position(0,0,0),Destroying=signal(),GetAttribute=function(_,key) return attrs[key] end,
   SetAttribute=function(_,key,value) attrs[key]=value end,IsDescendantOf=function(self,parent) return self.Parent==parent end}
  function result:Destroy() self.Destroying:Fire(); self.Parent=nil end
  return result
 end
 module.Init()
 local BraceletOnboardingSystem=module
 ${adapter}
 bindBraceletOnboarding()
 return {module=module,Players=Players,Workspace=Workspace,RunState=RunState,players=players,item=item,departed=departed,
  start=function() active=true; stateChanged:Fire("Active") end,
  addPlayer=function(userId) local player=newPlayer(userId); table.insert(players,player); Players.PlayerAdded:Fire(player); return player end}
end

local env=makeEnvironment({101,202,303},{101,202},true)
local system=env.module
local first,second=env.players[1],env.players[2]
expect(system.GetReservedCoal()==9,"missing original late participant not reserved")
expect(env.Workspace:GetAttribute("OpeningBraceletUnfundedCount")==3,"initial demand not replicated")
first:SetAttribute("TutorialComplete",true)
expect(not system.IsRecipeAllowed(first,"SpaceKnife"),"lifetime tutorial completion bypassed personal acquisition")
local failed=env.item("failed")
expect(not system.TryPurchaseOutput(first,failed,function() return false end),"failed spend created paid receipt")
expect(system.GetReservedCoal()==9 and failed:GetAttribute("OpeningBraceletReceiptId")==nil,"failed spend altered ledger")
local paid=env.item("first")
local spendCalls=0
expect(system.TryPurchaseOutput(first,paid,function() spendCalls+=1; return true end),"paid purchase rejected")
local receipt=paid:GetAttribute("OpeningBraceletReceiptId")
expect(type(receipt)=="string" and receipt~="first","receipt reused physical output id")
expect(spendCalls==1 and system.GetReservedCoal()==6,"purchase did not atomically reduce reserve")
expect(not system.TryPurchaseOutput(first,paid,function() spendCalls+=1; return true end),"same physical output purchased twice")
expect(spendCalls==1,"duplicate purchase charged twice")
expect(not system.TryRedeemOutput(second,paid,function() return false end),"failed equipment apply consumed receipt")
expect(system.CanRedeemOutput(second,paid),"failed apply lost teammate eligibility")
paid:SetAttribute("State","Dragged")
expect(first:GetAttribute("OpeningBraceletAcquired")==false,"grab unlocked the catalog")
paid:Destroy()
expect(system.GetReservedCoal()==6 and system.GetNextMissingReceiptId()==receipt,"physical loss erased payment or restoration")
local restored=env.item("replacement")
expect(system.RestoreOutput(receipt,restored),"paid restoration rejected")
expect(restored:GetAttribute("OpeningBraceletReceiptId")==receipt,"restoration changed purchase identity")
expect(not system.CanRedeemOutput(second,paid),"destroyed original still redeemable")
expect(system.TryRedeemOutput(second,restored,function()
 return system.RecordAcquired(second,"LunarBraceletT1")
end),"teammate equip failed when loadout records acquisition inside callback")
expect(system.IsRecipeAllowed(second,"SpaceKnife"),"successful equipment acquisition did not unlock catalog")
expect(system.GetReservedCoal()==6 and env.Workspace:GetAttribute("OpeningBraceletOutstandingCount")==0,"redemption left an obligation or changed remaining demand")
restored:Destroy()
expect(system.GetNextMissingReceiptId()==nil,"consumed output incorrectly queued for restoration")
expect(not system.TryRedeemOutput(first,restored,function() error("must not apply twice") end),"receipt redeemed twice")
local teammatePaid=env.item("teammate")
expect(system.TryPurchaseOutput(second,teammatePaid,function() return true end),"equipped player cannot fund a teammate")
second:SetAttribute("IsAlive",false)
expect(env.Workspace:GetAttribute("OpeningBraceletUnacquiredCount")==2,"ordinary death changed crew demand")
env.departed:Fire({userId=101})
expect(env.Workspace:GetAttribute("OpeningBraceletUnacquiredCount")==1 and system.GetReservedCoal()==0,"final departure did not release only departing demand")
env.departed:Fire({userId=202})
teammatePaid:Destroy()
expect(system.GetNextMissingReceiptId()~=nil,"crafter departure destroyed surviving teammate's paid output")
local late=env.addPlayer(303)
expect(late:GetAttribute("OpeningBraceletAcquired")==false and system.GetReservedCoal()==0,"late original arrival duplicated demand")
local lastReceipt=system.GetNextMissingReceiptId()
local invalid=env.item("invalid-position")
expect(system.RestoreOutput(lastReceipt,invalid),"late participant output restoration failed")
invalid.Position=position(0,-101,0)
local lost=system.GetLostOutputs(position(0,0,0))
expect(#lost==1 and lost[1]==invalid,"out-of-bounds paid output not retired")
expect(not system.CanRedeemOutput(late,invalid),"out-of-bounds old physical output remained redeemable")
system.MarkFinallyDeparted(303)
expect(system.GetNextMissingReceiptId()==nil and not system.CanFundBracelet(),"final elimination retained acquisition demand")
local early=makeEnvironment({11,22},{11},false)
early.module.MarkFinallyDeparted(22); early.start()
expect(early.module.GetReservedCoal()==3,"pre-start final departure was forgotten when roster froze")

-- Execute the real CraftingSystem affordability/spend/stock/output transaction.
do
 type RecipeDefinition=any
 local env=makeEnvironment({401,402},{401,402},true)
 local Players,RunState,Workspace=env.Players,env.RunState,env.Workspace
 local player,teammate=env.players[1],env.players[2]
 local BraceletOnboardingSystem=env.module
 local BraceletOnboardingRules=Rules
 local BRACELET_CONFIG=GameConfig.BRACELET_ONBOARDING
 local CONFIG={ACTIVE_ATTRIBUTE_NAME="CraftingActive"}
 local bracelet={id="LunarBraceletT1",outputItemType="LunarBraceletT1",stockPerCrewMember=1,requiredShieldLevel=1,costs={Coal=3}}
 local battery={id="Battery",outputItemType="Battery",stockPerCrewMember=24,requiredShieldLevel=2,costs={Iron=1,Coal=2}}
 local recipes={LunarBraceletT1=bracelet,Battery=battery}
 local CraftingCatalog={GetRecipe=function(id) return recipes[id] end,GetOrderedRecipes=function() return {bracelet,battery} end,
  GetStockRemainingAttributeName=function(id) return "Remaining_"..id end,GetStockLimitAttributeName=function(id) return "Limit_"..id end}
 local CraftingSystem={}
 local CraftingResultReason={None=0,InvalidSession=1,OutputOccupied=2,Busy=3,LockedRecipe=4,InsufficientMaterials=5,
  UpgradePrerequisite=6,InventoryBlocked=7,OutputUnavailable=8,TutorialRestricted=9,OutOfStock=12}
 local stockByRecipe={}
 local sharedMaterials={Coal=6,Iron=10}
 local pendingOutput=nil
 local ShieldGenerator={IsActive=function() return true end,GetLevel=function() return 2 end}
 local UpgradeCatalog={IsUpgradeOutput=function(itemType) return itemType=="LunarBraceletT1" end}
 local WorldItemSystem={CanReceiveLoadoutPickup=function() return false end}
 local TutorialProgressSystem={RecordAcceptedAction=function() end}
 local OnboardingAnalyticsSystem={RecordCraft=function() end}
 local craftedCallbacks={}
 local publishMaterialCount=function() end
 local startOutputReveal=function() end
 local destroyPendingOutput=function(output) output.item:Destroy(); pendingOutput=nil end
 local outputNumber=0
 local capped=false
 local createPendingOutput=function(owner,recipe)
  if capped then return nil end
  outputNumber+=1
  return {owner=owner,recipe=recipe,item=env.item("craft-"..outputNumber),outputId="craft-"..outputNumber}
 end
 ${extract('local function syncStock(', '\nlocal function publishMaterialCount')}
 ${extract('local function spendRecipeMaterials(', '\nlocal function configureOutputPhysics')}
 local function isHeldToolOutput() return false end
 ${extract('local function canReceiveRecipeOutput(', '\nlocal function spawnRecipeOutput')}
 ${extract('function CraftingSystem.CanAfford(', '\nfunction CraftingSystem.TryCollectReadyWeaponOutput')}
 Workspace:SetAttribute('OpeningMachinesReady',false)
 local ok,reason=CraftingSystem.TryCraft(player,"LunarBraceletT1")
 expect(not ok and reason==CraftingResultReason.InvalidSession and sharedMaterials.Coal==6 and next(stockByRecipe)==nil and outputNumber==0 and BraceletOnboardingSystem.GetReservedCoal()==6,'unfinished fabricator spent bracelet materials, stock, or receipt')
 Workspace:SetAttribute('OpeningMachinesReady',true)
 ok,reason=CraftingSystem.TryCraft(player,"Battery")
 expect(not ok and reason==CraftingResultReason.TutorialRestricted,"remote craft bypassed first-bracelet gate")
 capped=true; ok=CraftingSystem.TryCraft(player,"LunarBraceletT1")
 expect(not ok and sharedMaterials.Coal==6 and BraceletOnboardingSystem.GetReservedCoal()==6,"item cap charged Coal or receipt")
 capped=false; ok=CraftingSystem.TryCraft(player,"LunarBraceletT1")
 expect(ok and sharedMaterials.Coal==3 and BraceletOnboardingSystem.GetReservedCoal()==3,"first bracelet not charged once")
 expect(CraftingSystem.GetRemainingStock("LunarBraceletT1")==1,"purchase did not consume original crew stock")
 local output=pendingOutput; pendingOutput=nil
 expect(BraceletOnboardingSystem.TryRedeemOutput(player,output.item,function() return BraceletOnboardingSystem.RecordAcquired(player,"LunarBraceletT1") end),"crafter failed to equip")
 expect(not CraftingSystem.CanAfford(player,"Battery"),"ordinary recipe affordability ignored Coal floor")
 ok,reason=CraftingSystem.TryCraft(player,"Battery")
 expect(not ok and reason==CraftingResultReason.InsufficientMaterials and sharedMaterials.Coal==3,"ordinary craft spent protected Coal")
 sharedMaterials.Coal=5; ok=CraftingSystem.TryCraft(player,"Battery")
 expect(ok and sharedMaterials.Coal==3,"ordinary craft did not spend exactly surplus")
 pendingOutput=nil; ok=CraftingSystem.TryCraft(player,"LunarBraceletT1")
 expect(ok and sharedMaterials.Coal==0,"equipped crafter could not produce teammate bracelet")
 local second=pendingOutput; pendingOutput=nil
 second.item:Destroy()
 expect(BraceletOnboardingSystem.GetReservedCoal()==0,"missing paid output reserved another three Coal")
 expect(CraftingSystem.GetRemainingStock("LunarBraceletT1")==0,"loss restored expedition stock")
 sharedMaterials.Coal=3; ok,reason=CraftingSystem.TryCraft(player,"LunarBraceletT1")
 expect(not ok and reason==CraftingResultReason.OutOfStock,"lost paid output bought again instead of restored")
 local restored=env.item("craft-restored")
 expect(BraceletOnboardingSystem.RestoreOutput(BraceletOnboardingSystem.GetNextMissingReceiptId(),restored),"stock-exhausted paid output failed restoration")
 expect(sharedMaterials.Coal==3 and CraftingSystem.GetRemainingStock("LunarBraceletT1")==0,"restoration charged materials or stock")
 expect(BraceletOnboardingSystem.TryRedeemOutput(teammate,restored,function() return BraceletOnboardingSystem.RecordAcquired(teammate,"LunarBraceletT1") end),"surviving teammate cannot equip restored output")
end

-- A paid output must recover even while its only eligible recipient has the
-- craft menu open (CanPlayerAct deliberately excludes that state).
do
 local env=makeEnvironment({101},{101},true)
 local player=env.players[1]
 local BraceletOnboardingSystem=env.module
 local lost=env.item("lost-in-menu")
 expect(BraceletOnboardingSystem.TryPurchaseOutput(player,lost,function() return true end),"recovery setup purchase failed")
 lost:Destroy()
 local BRACELET_CONFIG=GameConfig.BRACELET_ONBOARDING
 local Players,Workspace,RunState=env.Players,env.Workspace,env.RunState
 RunState.IsCinematicActive=function() return false end
 RunState.CanPlayerAct=function() return false end
 local hoverPart=env.item("marker")
 local pendingOutput=nil
 local activeOutputs={}
 local CraftingCatalog={GetRecipe=function(id) return {id=id} end}
 local WorldItemSystem={DestroyItem=function(item) item:Destroy() end}
 local createPendingOutput=function(owner,recipe) return {owner=owner,recipe=recipe,item=env.item("restored-in-menu")} end
 local destroyPendingOutput=function(output) output.item:Destroy() end
 local startOutputReveal=function(output) output.ready=true end
 ${extract('local function restoreMissingBraceletOutput(', '\nfunction CraftingSystem.Init(')}
 restoreMissingBraceletOutput()
 expect(pendingOutput~=nil and pendingOutput.ready,"open craft menu blocked paid output restoration")
 expect(pendingOutput.item:GetAttribute("OpeningBraceletReceiptId")==lost:GetAttribute("OpeningBraceletReceiptId"),"recovery replaced paid receipt identity")
end

-- Only a newly paid output reaching pickup-ready state completes personal
-- crafting analytics. Restoring another player's paid obligation does not.
do
 local BRACELET_CONFIG=GameConfig.BRACELET_ONBOARDING
 local OUTPUT_CONFIG={REVEAL_SECONDS=1}
 local readyCallback=nil
 local task={delay=function(_,callback) readyCallback=callback end}
 local TweenService={Create=function() return {Play=function() end} end}
 local TweenInfo={new=function() return {} end}
 local Enum={EasingStyle={Linear=0},EasingDirection={Out=0}}
 local canUnlock=true
 local WorldItemSystem={UnlockWorldItem=function() return canUnlock end}
 local milestones=0
 local OnboardingAnalyticsSystem={RecordOnboardingMilestone=function(_,step) assert(step=="CraftedBracelet"); milestones+=1 end}
 local env=makeEnvironment({101},{101},true)
 local output={owner=env.players[1],item=env.item("reveal"),paidOpeningBracelet=true,highlight={Parent=true,Destroy=function(self) self.Parent=nil end}}
 local pendingOutput=output
 local destroyPendingOutput=function(value) value.item:Destroy(); pendingOutput=nil end
 ${extract('local function startOutputReveal(', '\nlocal function canReceiveRecipeOutput')}
 startOutputReveal(output)
 expect(milestones==0 and not output.ready,"craft milestone recorded before output readiness")
 readyCallback()
 expect(milestones==1 and output.ready and output.owner:GetAttribute("OpeningBraceletCrafted")==true,"paid ready output did not complete personal craft")
 output.paidOpeningBracelet=false; output.ready=false
 startOutputReveal(output); readyCallback()
 expect(milestones==1 and output.ready,"restored receipt counted as another personal craft")
 output.paidOpeningBracelet=true; output.ready=false; canUnlock=false
 startOutputReveal(output); readyCallback()
 expect(milestones==1 and not output.ready,"failed unlock counted as completed craft")
end

-- The runtime support must exactly match the authored plate, remain idempotent,
-- and preserve the existing collision volume and hover marker.
do
 local CONFIG={COLLISION_CONTAINER_NAME="Collision",BUILD_PLATE_NAME="Runtime_FAB_BuildPlate_LunarSilver",BUILD_PLATE_SUPPORT_NAME="FabricatorBuildPlateSupport",BUILD_PLATE_SUPPORT_MIN_THICKNESS_STUDS=0.6}
 local frameMeta={__mul=function(a,b) return {Y=a.Y+b.Y} end}
 local CFrame={new=function(_,y) return setmetatable({Y=y},frameMeta) end}
 local Vector3={new=function(x,y,z) return {X=x,Y=y,Z=z} end}
 local children={}
 local collision={FindFirstChild=function(_,name) for _,part in children do if part.Name==name then return part end end; return nil end}
 local floor={Size={X=6,Y=0.045,Z=6},CFrame=CFrame.new(0,0.5875,0),IsA=function(_,class) return class=="BasePart" end}
 local oldCollision={Name="AuthoredCollision",CFrame={Y=0}}
 table.insert(children,oldCollision)
 local hover={Name="HoverPart",CanCollide=false}
 local fabricator={FindFirstChild=function(_,name,recursive)
  if name=="Collision" then return collision elseif name=="Runtime_FAB_BuildPlate_LunarSilver" and recursive then return floor elseif name=="HoverPart" then return hover end
 end}
 local Instance={new=function(class)
  assert(class=="Part")
  return setmetatable({IsA=function(_,name) return name=="BasePart" end},{__newindex=function(self,key,value)
   rawset(self,key,value); if key=="Parent" then table.insert(children,self) end
  end})
 end}
 ${extract('local function ensureBuildPlateSupport(', '\nlocal function resolveHoverPart')}
 ensureBuildPlateSupport(fabricator)
 local support=collision:FindFirstChild("FabricatorBuildPlateSupport")
 expect(support~=nil and support.Size.X==floor.Size.X and support.Size.Z==floor.Size.Z and math.abs(support.CFrame.Y+support.Size.Y/2-floor.CFrame.Y-floor.Size.Y/2)<1e-6,"support does not match authored top surface")
 expect(support.Size.Y>=0.6,"thin visual plate created equally thin physical support")
 expect(support.Anchored and support.CanCollide and support.CanQuery and support.Transparency==1,"support has unsafe physics properties")
 ensureBuildPlateSupport(fabricator)
 expect(#children==2 and children[1]==oldCollision,"support duplicated or replaced authored collision")
 expect(hover.CanCollide==false,"support changed hover marker collision")
 floor.Size={X=8,Y=0.3,Z=8}; ensureBuildPlateSupport(fabricator)
 expect(support.Size.X==floor.Size.X and support.Size.Z==floor.Size.Z and #children==2,"repeat setup failed to refresh authored geometry")
end
print("Bracelet onboarding server PASS",tested,"receipt, reserve, craft transaction and support cases")
`;
fs.mkdirSync('tmp/expedition-integration', { recursive: true });
const file = 'tmp/expedition-integration/bracelet-onboarding-fixture.luau';
fs.writeFileSync(file, fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
