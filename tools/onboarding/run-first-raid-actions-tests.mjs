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
print('PASS',checks,'first tutorial raid action checks')
`;
fs.mkdirSync('tmp/first-raid-actions', { recursive: true });
fs.writeFileSync('tmp/first-raid-actions/tests.luau', body);
const run=spawnSync('tmp/class-integration/luau-cli/luau.exe',['tmp/first-raid-actions/tests.luau'],{encoding:'utf8'});
process.stdout.write(run.stdout || ''); process.stderr.write(run.stderr || ''); process.exitCode=run.status ?? 1;
