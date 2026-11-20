import fs from 'node:fs';
import { spawnSync } from 'node:child_process';
import { touchPresentationFixture } from './touch-presentation-fixture.mjs';

const read = p => fs.readFileSync(p, 'utf8').replaceAll('\r\n', '\n');
function fn(file, name) {
  const source = read(file), index = source.indexOf(`function ${name}(`);
  if (index < 0) throw Error(`Missing ${name}`);
  const start = source.slice(index - 6, index) === 'local ' ? index - 6 : index;
  const tail = source.slice(start), end = tail.search(/^end$/m);
  if (end < 0) throw Error(`Missing end ${name}`);
  return `${tail.slice(0, end + 3)}\nreturn ${name}`;
}
const clientFile = 'src/client/Controllers/InteractionController.luau';
const worldFile = 'src/server/Systems/WorldItemSystem.luau';
const functions = {
  canAct: fn('src/server/Systems/RunState.luau', 'RunState.CanPlayerAct'),
  mining: fn('src/server/Systems/MiningSystem.luau', 'handleMiningRequest'),
  miningSwing: fn('src/server/Systems/MiningSystem.luau', 'reserveMiningSwing'),
  miningHit: fn('src/server/Systems/MiningSystem.luau', 'applyAcceptedHit'),
  miningNode: fn('src/server/Systems/MiningSystem.luau', 'resolveTargetNode'),
  miningStudio: fn('src/server/Systems/MiningSystem.luau', 'MiningSystem.StudioMineNode'),
  miningReason: fn('src/server/Systems/MiningSystem.luau', 'rejectReasonName'),
  melee: fn('src/server/Systems/MeleeSystem.luau', 'validateActionState'),
  fire: fn('src/server/Systems/RangedWeaponSystem.luau', 'handleFireRequest'),
  recharge: fn('src/server/Systems/RangedWeaponSystem.luau', 'handleRechargeRequest'),
  store: fn('src/server/Systems/SackSystem.luau', 'getStoreContext'),
  interactionAction: fn(worldFile, 'getInteractionAction'),
  crafted: fn(worldFile, 'isReservedCraftingOutputInteraction'),
  beginDrag: fn(worldFile, 'WorldItemSystem.TryBeginDrag'),
  dropTool: fn(worldFile, 'WorldItemSystem.DropEquippedLoadoutItem'),
  useUpgrade: fn(worldFile, 'WorldItemSystem.TryUseUpgradeItem'),
  validatePickup: fn(worldFile, 'validateLoadoutItemInteraction'),
  clientAllowed: fn(clientFile, 'InteractionController._canUseWorldActions'),
  miningAim: fn(clientFile, 'getMiningAim'),
  miningSend: fn(clientFile, 'sendMiningHit'),
  mobile: fn(clientFile, 'getPrimaryInteractPresentation'),
};
const requests = ['_requestStoreDraggedItem','_requestStoreHoveredItem','_requestEatItem','_requestPickupItem','_requestUseUpgradeItem','_requestRechargeItem','_requestDropLastItem','RequestHeldItemDrop','_requestBeginDrag'];
for (const name of requests) functions[name] = fn(clientFile, `InteractionController.${name}`);
const sources = Object.entries(functions).map(([key,value]) => `sources.${key}=[====[${value}]====]`).join('\n');
const body = `--!strict
local sources={}
${sources}
local function compile(source, env)
 local chunk=assert(loadstring(source))
 setfenv(chunk,setmetatable(env,{__index=getfenv()}))
 return chunk()
end
local Rules=compile([====[${read('src/shared/Modules/RunOpeningRules.luau')}]====],{})
${touchPresentationFixture()}
local checks=0
local function expect(ok,message) checks+=1; assert(ok,message) end
local phase='FirstContact'
local attrs={IsAlive=true,RunParticipant=true}
local config={RUN_OPENING={ATTRIBUTES={PHASE='Phase'},PICKAXES={ITEM_ATTRIBUTE_NAME='OpeningStarterPickaxe',CLAIMED_ATTRIBUTE_NAME='OpeningPickaxeClaimed'}},CRAFTING={ACTIVE_ATTRIBUTE_NAME='CraftingActive'},MELEE={PICKAXE={MOBILE_BUTTON_TEXT='HIT'}}}
local workspace={GetAttribute=function() return phase end}
local players={}
local player={Parent=players,UserId=17,GetAttribute=function(_,key) return attrs[key] end}
local alive=true
local run={IsPlayerAliveInRun=function() return alive end,IsCinematicActive=function() return false end}
local stateEnv={RunState=run,RunOpeningRules=Rules,workspace=workspace,GameConfig=config,cinematicActive=false}
run.CanPlayerAct=compile(sources.canAct,stateEnv)
expect(not run.CanPlayerAct(player),'World requests must be rejected throughout First Contact')
for _,action in {'Combat','Equip','Move','StarterPickaxe'} do
 expect(run.CanPlayerAct(player,action),action..' must remain available')
 stateEnv.cinematicActive=true
 expect(not run.CanPlayerAct(player,action),'Action exception must not bypass cinematics')
 stateEnv.cinematicActive=false
 alive=false
 expect(not run.CanPlayerAct(player,action),'Action exception must not bypass death or participation')
 alive=true
 attrs.CraftingActive=true
 expect(not run.CanPlayerAct(player,action),'Action exception must not bypass crafting')
 attrs.CraftingActive=false
end
local reject={InvalidState=1,NotEquipped=2,Busy=3,None=0}
local result
local env={Players=players,RunState=run,GameConfig=config,RunOpeningRules=Rules,Workspace=workspace,
 allowRequest=function() return true end,MiningRejectReason=reject,RejectReason=reject,
 LoadoutSystem={GetEquippedItemType=function() return nil end,GetEquippedItem=function() return nil,nil end,CanAcquireStarterPickaxe=function() return true end},
 UpgradeCatalog={GetStartingPickaxeItemType=function() return 'Pickaxe' end,GetPickaxeStats=function() return nil end},
 WorldItemSystem={CanUseHeldCraftedOutput=function() return false end,GetDraggedItem=function() return nil end},
 MeleeWeaponRules={GetProfile=function() return {} end},CONFIG={},
 sendRejectedFeedback=function(_,_,reason) result=reason end,
 sendFireResult=function(_,_,_,reason) result=reason end,
 sendRechargeResult=function(_,_,_,reason) result=reason end}
env.reserveMiningSwing=compile(sources.miningSwing,env)
local mine=compile(sources.mining,env)
mine(player,{sequence=1})
expect(result==reject.InvalidState,'Actual mining handler must reject forged mining requests before damage/rewards')
local melee=compile(sources.melee,env)
expect(melee(player)==reject.None,'Actual melee validator must still allow combat')
local fire=compile(sources.fire,env)
fire(player,{sequence=2})
expect(result==reject.NotEquipped,'Ranged combat must pass the first-raid state gate')
local recharge=compile(sources.recharge,env)
recharge(player,{sequence=3})
expect(result==reject.InvalidState,'Battery consumption must remain blocked')
env.SackReason={NotAlive=7,Invalid=8}
local store=compile(sources.store,env)
local sack,_,reason=store(player)
expect(sack==nil and reason==7,'Sack storage must reject first-raid requests')
local itemAttrs={}
local item={GetAttribute=function(_,key) return itemAttrs[key] end}
local record={part=item,revision=2,loadoutItemType='Battery'}
env.getInteractionAction=compile(sources.interactionAction,env)
env.isReservedCraftingOutputInteraction=compile(sources.crafted,env)
env.recordsByPart={[item]=record}; env.draggedByPlayer={}; env.getRootPart=function() return nil end
env.DragReason={NotAlive=7,Invalid=8,Busy=9,Stale=10}
env.isRecordRootInWorkspace=function() return true end
env.CollectionService={HasTag=function() return true end}
env.WORLD_ITEM_TAG='WorldItem'
local drag=compile(sources.beginDrag,env)
local accepted,_,dragReason=drag(player,item)
expect(not accepted and dragReason==7,'Ordinary items and corpses cannot be dragged during the raid')
expect(not env.isReservedCraftingOutputInteraction(player,record),'Old crafted-item authorization must not bypass first-raid restrictions')
local drop=compile(sources.dropTool,env)
expect(not drop(player),'Equipped tools cannot be dropped during the raid')
local pickup=compile(sources.validatePickup,env)
local picked,pickupReason=pickup(player,item,2)
expect(picked==nil and pickupReason==7,'Ordinary pickup or upgrade requests must be rejected')
itemAttrs.OpeningStarterPickaxe=true
expect(env.getInteractionAction(record)==nil,'An unrelated item cannot gain the starter-pickaxe exception')
record.loadoutItemType='Pickaxe'; record.state='World'; record.pickupOwnerUserId=0
expect(env.getInteractionAction(record)=='StarterPickaxe','Authentic starter pickaxe must remain claimable')
accepted,_,dragReason=drag(player,item)
expect(not accepted and dragReason==8,'Starter pickaxe passes the phase gate but still needs a valid character and range')

local client={}
local clientEnv={InteractionController=client,RunOpeningRules=Rules,Workspace=workspace,GameConfig=config,localPlayer=player,
 TouchActionPresentation=TouchActionPresentation,HUDConfig=HUDConfig,
 UpgradeCatalog=env.UpgradeCatalog,isMiningActionAvailable=function() return true end,primaryToolActions={Melee={label='HIT',ready=true}}}
client._canUseWorldActions=compile(sources.clientAllowed,clientEnv)
expect(not client._canUseWorldActions(),'Client world input must be suppressed during the raid')
itemAttrs.LoadoutItemType='Pickaxe'
expect(client._canUseWorldActions(item),'Client must target unclaimed tutorial pickaxes')
attrs.OpeningPickaxeClaimed=true
expect(not client._canUseWorldActions(item),'Claimed tutorial pickaxes must not steal combat input')
attrs.OpeningPickaxeClaimed=false; itemAttrs.OpeningStarterPickaxe=false
expect(not client._canUseWorldActions(item),'Other pickups must not steal combat input')
local aim=compile(sources.miningAim,clientEnv)
expect(aim(nil)==nil,'First-raid aim must not raycast or highlight ores')
local send=compile(sources.miningSend,clientEnv)
expect(pcall(send,1,{}),'In-flight mining must stop before impact prediction or a remote send')
for _,name in {${requests.map(x=>`'${x}'`).join(',')}} do
 local request=compile(sources[name],clientEnv)
 expect(pcall(request,item,false,nil),'Blocked client request attempted work: '..name)
end
local mobile=compile(sources.mobile,clientEnv)
local presentation=mobile()
expect(presentation.label=='Hit' and presentation.state=='Ready','Touch action must show combat instead of mining')
phase='RestoreGenerator'
expect(run.CanPlayerAct(player) and client._canUseWorldActions(),'World actions must unlock for corpse refueling')
result=nil; mine(player,{sequence=4})
expect(result==reject.NotEquipped,'Mining must pass its state gate after the raid')
phase='NormalRun'
expect(run.CanPlayerAct(player) and client._canUseWorldActions(),'Later raids must preserve normal actions')
-- Exercise the actual shared mining extraction and gated entry point. Node physics,
-- aim/raycast and ToolSwingCooldown timing remain engine/dependency doubles here.
do
 local studio,fast,dragged,equipped,reserved=true,true,false,true,false
 local reserveCalls,damageCalls,drops,feedback,observations=0,0,0,0,0
 local valid,capacity,required,targetReason=true,true,false,0
 local vectorMeta={}
 vectorMeta.__sub=function(a,b) return setmetatable({X=a.X-b.X,Y=a.Y-b.Y,Z=a.Z-b.Z,Magnitude=1,Unit=a},vectorMeta) end
 local function v(x,y,z) return setmetatable({X=x,Y=y,Z=z,Magnitude=1,Unit={X=x,Y=y,Z=z}},vectorMeta) end
 local position=v(10,0,0)
 local ore={IsDescendantOf=function() return valid end,GetAttribute=function() return required end}
 local replacement={}
 local miningReasons={None=0,InvalidState=1,NotEquipped=2,Busy=3,Cooldown=4,InvalidTarget=5,Capacity=6,TooFar=7,OutsideCone=8}
 local miningEnv={MiningSystem={},Players=players,Workspace={GetAttribute=function() return fast end},
  RunService={IsStudio=function() return studio end},GameConfig={STUDIO_TEST={ATTRIBUTE_NAME='StudioFastMode'},MINING={SERVER_COOLDOWN_GRACE_SECONDS=0.14}},
  RunState=run,MiningRejectReason=miningReasons,Vector3={new=v,yAxis=v(0,1,0)},
  LoadoutSystem={GetEquippedItemType=function() return if equipped then 'PickaxeT2' else nil end},
  UpgradeCatalog={GetPickaxeStats=function() return {damage=38,swingCooldownSeconds=0.7} end},
  WorldItemSystem={GetDraggedItem=function() return if dragged then {} else nil end,HasSpawnCapacity=function() return capacity end},
  ToolSwingCooldown={Reserve=function(_,cooldown,grace)
   reserveCalls+=1
   expect(cooldown==0.7 and grace==0.14,'held pickaxe cooldown and server grace retained')
   if reserved then return false end
   reserved=true; return true
  end},
  ClassState={GetModifier=function(_,key) expect(key=='miningDamageMultiplier','class damage modifier retained'); return 0.9 end},
  resolveNode=function() return ore end,isNodeTarget=function() return valid end,getTargetRadius=function() return 5 end,
  isFiniteNumber=function(n) return n==n and math.abs(n)<math.huge end,isFiniteVector3=function() return true end,
  getRootPart=function() return {Position=v(0,0,0)} end,getTargetPosition=function() return position end,
  getRequiredRewardCapacity=function() return if valid then 1 else nil end,
  tryDamage=function(node,damage,impact,miner)
   damageCalls+=1
   expect(node==ore and math.abs(damage-34.2)<0.001 and impact==position and miner==player,'accepted damage and attribution preserved')
   return {applied=true,stageBroken=true,replacementTarget=replacement,currentSize='Medium',hitSize='Large',nodeId='coal'}
  end,
  spawnDrops=function(_,miner,isRequired) expect(miner==player and isRequired==required,'real drop dispatch receives required-coal flag and miner'); drops+=1; return 1 end,
  OnboardingAnalyticsSystem={RecordMilestone=function(_,name) expect(name=='FirstOreDrop','drop analytics retained'); observations+=1 end},
  TutorialProgressSystem={RecordAction=function(_,name) expect(name=='BreakOreStage','stage tutorial action retained'); observations+=1 end},
  sendAcceptedFeedback=function(_,sequence) feedback+=1; expect(sequence==0 or sequence==23,'feedback sequence retained') end,
  sendRejectedFeedback=function(_,_,reason) result=reason end,
  allowRequest=function() return true end,
  nodeHitCallbacks={},
  validateRequestedTarget=function()
   expect(reserved,'swing reserved BEFORE aim validation')
   return if targetReason==0 then {node=ore,position=position,normal=position} else nil,targetReason
  end,
 }
 for _,pair in {{'reserveMiningSwing','miningSwing'},{'applyAcceptedHit','miningHit'},{'resolveTargetNode','miningNode'},{'rejectReasonName','miningReason'}} do
  miningEnv[pair[1]]=compile(sources[pair[2]],miningEnv)
 end
 local studioMine=compile(sources.miningStudio,miningEnv)
 local normalMine=compile(sources.mining,miningEnv)
 studio=false
 expect(not studioMine(player,ore) and reserveCalls==0,'live StudioMineNode inert')
 studio=true; fast=false
 expect(not studioMine(player,ore) and reserveCalls==0,'disabled StudioMineNode inert')
 fast=true
 expect(not studioMine({Parent={}},ore) and reserveCalls==0,'disconnected caller rejected')
 equipped=false
 local ok,reason=studioMine(player,ore)
 expect(not ok and reason=='NotEquipped','studio mining requires held pickaxe')
 equipped=true; dragged=true
 ok,reason=studioMine(player,ore)
 expect(not ok and reason=='Busy' and reserveCalls==0,'dragging blocks studio mining before swing')
 dragged=false; phase='FirstContact'
 ok,reason=studioMine(player,ore)
 expect(not ok and reason=='InvalidState','studio mining preserves action gate')
 phase='NormalRun'; capacity=false
 ok,reason=studioMine(player,ore)
 expect(not ok and reason=='Capacity' and damageCalls==0,'ordinary drops keep capacity gate')
 reserved=false; required=true
 local nextNode
 ok,reason,nextNode=studioMine(player,ore)
 expect(ok and reason=='None' and nextNode==replacement and damageCalls==1 and drops==1 and feedback==1 and observations==2,'studio hit shares damage drops observations feedback and stage replacement')
 ok,reason=studioMine(player,ore)
 expect(not ok and reason=='Cooldown' and damageCalls==1,'studio mining preserves shared swing cooldown')
 reserved=false; valid=false
 ok,reason=studioMine(player,ore)
 expect(not ok and reason=='InvalidTarget' and damageCalls==1,'studio mining preserves node eligibility')
 valid=true; capacity=true; required=false
 for _,aimReason in {miningReasons.TooFar,miningReasons.OutsideCone} do
  reserved=false; targetReason=aimReason; result=nil
  normalMine(player,{sequence=23})
  expect(result==aimReason and damageCalls==1,'normal handler retains target rejection without damage')
  result=nil
  normalMine(player,{sequence=23})
  expect(result==miningReasons.Cooldown,'rejected aim still burns shared swing')
 end
 reserved=false; targetReason=0
 normalMine(player,{sequence=23})
 expect(damageCalls==2 and drops==2 and feedback==2 and observations==4,'normal handler shares accepted-hit effects')
end
print('PASS',checks,'first tutorial raid action checks')
`;
fs.mkdirSync('tmp/first-raid-actions', { recursive: true });
fs.writeFileSync('tmp/first-raid-actions/tests.luau', body);
const run=spawnSync('tmp/class-integration/luau-cli/luau.exe',['tmp/first-raid-actions/tests.luau'],{encoding:'utf8'});
process.stdout.write(run.stdout || ''); process.stderr.write(run.stderr || ''); process.exitCode=run.status ?? 1;
