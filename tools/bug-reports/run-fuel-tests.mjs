import fs from 'node:fs';
import path from 'node:path';
import {spawnSync} from 'node:child_process';
const source=fs.readFileSync('src/server/Systems/ShieldGenerator.luau','utf8').replaceAll('\r\n','\n');
const enemyRules=fs.readFileSync('src/server/Modules/EnemyGeneratorFocusRules.luau','utf8');
const fuelRules=fs.readFileSync('src/shared/Modules/ShieldFuelRules.luau','utf8');
const gameConfig=fs.readFileSync('src/shared/Config/GameConfig.luau','utf8').replaceAll('\r\n','\n');
const generatorLevels=gameConfig.slice(gameConfig.indexOf('\tGENERATOR = {')).match(/\bLEVELS = (\{[\s\S]*?\n\t\t\}),/)?.[1];
if(!generatorLevels)throw Error('Missing generator level configuration');
const requiredCorpseAttribute=gameConfig.match(/CORPSE_FUEL = \{[\s\S]*?REQUIRED_ATTRIBUTE_NAME = "([^"]+)"/)?.[1];
if(!requiredCorpseAttribute)throw Error('Missing required opening corpse attribute');
// The shipped intake settings; the intake-logic cases below run with the block on and no credit
// multiplier, then the shipped values get their own cases.
const configuredCreditMultiplier=gameConfig.match(/\bFUEL_CREDIT_MULTIPLIER = ([0-9.]+),/)?.[1];
if(!configuredCreditMultiplier)throw Error('Missing GENERATOR.FUEL_CREDIT_MULTIPLIER');
const configuredOreMultiplier=gameConfig.match(/\bORE_FUEL_CREDIT_MULTIPLIER = ([0-9.]+),/)?.[1];
if(!configuredOreMultiplier)throw Error('Missing GENERATOR.ORE_FUEL_CREDIT_MULTIPLIER');
const miningConfig=fs.readFileSync('src/shared/Config/MiningConfig.luau','utf8');
const minedResources=[...miningConfig.matchAll(/defineResource\("(\w+)", "[^"]+", "(Metal|Crystal)"/g)].map(match=>match[1]);
if(minedResources.length<9)throw Error('Missing MINING.RESOURCES definitions');
const minedResourcesLua=minedResources.map(name=>`${name}={pickupItemTypes={Fragment="${name}_Fragment",Chunk="${name}_Chunk"}}`).join(',');
const configuredBlock=gameConfig.match(/\bBLOCK_NEAR_ENEMIES = (true|false),/)?.[1];
if(!configuredBlock)throw Error('Missing GENERATOR.FUEL_INTAKE.BLOCK_NEAR_ENEMIES');
const generatorSettings=['FIRST_ACTIVE_LEVEL','ONBOARDING_FUEL_REQUIREMENT','RESTART_FUEL_REQUIREMENT','MAX_FUEL_PERCENT','RESTART_FUEL_PERCENT','LEVEL_UP_FUEL_PERCENT','MAX_LEVEL_SHIELD_RAW_CAPACITY'];
const generatorConstants=generatorSettings.map(name=>{
 const configured=gameConfig.match(new RegExp(`\\b${name} = ([0-9.]+),`));
 if(!configured)throw Error(`Missing generator balance ${name}`);
 return `local ${name}=${configured[1]}`;
}).join('\n');
function extract(start,end,optional=false){const a=source.indexOf(start);if(a<0&&optional)return '';const b=source.indexOf(end,a);if(a<0||b<0)throw Error(start);return source.slice(a,b);}
const code=`--!strict
local now, notices, consumed, credited = 10,0,0,0
local active, accepts = true,true
local currentLevel,fuelPercent,FIRST_ACTIVE_LEVEL,MAX_LEVEL=1,0,1,5
local FUEL_INTAKE_CONFIG={REJECTION_NOTICE_COOLDOWN_SECONDS=2,ENEMY_BLOCK_RADIUS_STUDS=10,BLOCK_NEAR_ENEMIES=true}
local FUEL_CREDIT_MULTIPLIER=1
local ORE_FUEL_CREDIT_MULTIPLIER=1
local lastRejectedRevisionByItem=setmetatable({}, {__mode="k"})
local lastFuelRejectionAtByPlayer=setmetatable({}, {__mode="k"})
local warnedFuelRejectionSendFailure=false
local warnedFuelBurstSendFailure=false
local os={clock=function() return now end}
local player={UserId=42}
local other={UserId=99}
local Network={GeneratorFuelRejectionReason={NearbyAliens=1},DragReason={None=0}}
local function item(owner,revision,state,value)
 local attrs={Revision=revision,State=state,ItemType="EnemyCorpse"}
 return {owner=owner,attrs=attrs,value=value or 20,overlap=true,Position={},GetAttribute=function(self,k)return self.attrs[k]end}
end
local WorldItemSystem={ResolveItemHandle=function(v)return v end,GetFuelValue=function(v)return v.value end,GetLastInteractor=function(v)return v.owner end,ConsumeFuelItem=function(v)consumed+=1;return v.value end}
local RunState={IsActive=function()return active end,IsPlayerAliveInRun=function(p)return p==player or p==other end}
local ShieldFuelRules={CanAcceptFuel=function()return accepts end}
local ClassState={GetModifier=function()return 1 end}
local Packets={GeneratorFuelRejected={sendTo=function(data,p)assert(data.reason==1 and p~=nil);notices+=1 end},GeneratorFuelBurst={sendToAll=function()end}}
local ShieldGenerator={AddFuel=function(v)credited+=v end}
local Vector3,Vector2={},{}
local vectorMeta={}
function Vector3.new(x,y,z)return setmetatable({X=x,Y=y,Z=z},vectorMeta)end
function Vector2.new(x,y)return setmetatable({X=x,Y=y,Z=0},vectorMeta)end
vectorMeta.__sub=function(a,b)return Vector3.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
vectorMeta.__index=function(v,key)if key=="Magnitude" then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z)end end
local ruleChunk=assert(loadstring([====[${enemyRules}]====],"EnemyGeneratorFocusRules"))
setfenv(ruleChunk,setmetatable({Vector2=Vector2,Vector3=Vector3},{__index=getfenv()}))
local EnemyGeneratorFocusRules=ruleChunk()
local openingPhase='RestoreGenerator'
local RunOpeningRules={CanAcceptFuel=function(phase)return phase=='RestoreGenerator' or phase=='NormalRun' end}
local Workspace={GetAttribute=function()return openingPhase end}
local GameConfig={MINING={RESOURCES={${minedResourcesLua}}},ENEMIES={TAG_NAME="Enemy"},RUN_OPENING={ATTRIBUTES={PHASE='RunOpeningPhase'},CORPSE_FUEL={REQUIRED_ATTRIBUTE_NAME=${JSON.stringify(requiredCorpseAttribute)}}}}
local WorldGeometry={GetPhysicalShieldRadius=function()return 30 end}
${extract('-- Every mined pickup\'s item type', '\nlocal RESTART_FUEL_REQUIREMENT')}
local function getShieldCenter()return Vector3.new(0,0,0)end
local function getPresentationLevel(level)return level end
local function enemy(x,y,z,health,dead,isInWorkspace,isModel)
 return {
  IsA=function(_,class)return class=="Model" and isModel~=false end,
  IsDescendantOf=function(_,ancestor)return ancestor==Workspace and isInWorkspace~=false end,
  GetAttribute=function(_,key)return if key=="EnemyDead" then dead else nil end,
  FindFirstChildOfClass=function()return if health~=nil then {Health=health} else nil end,
  GetPivot=function()return {Position=Vector3.new(x,y,z)}end,
 }
end
local taggedEnemies={enemy(5,0,0,100,false)}
local CollectionService={GetTagged=function(_,tag)assert(tag=="Enemy");return taggedEnemies end}
local fuelAccepted={Fire=function()end}
local OnboardingAnalyticsSystem={RecordMilestone=function()end}
local TutorialProgressSystem={RecordAcceptedAction=function()end}
${extract('local function hasFuelBlockingEnemy()', '\nlocal function notifyRejectedFuelAttempt(')}
local function isFinite(v)return v==v and v<math.huge and v>-math.huge end
local function isInsideGrinderCapture(v)return v.grinder==true end
local function overlapsFuelIntake(v)return v.overlap end
local function canAcceptFuelAmount()return true end
${extract('local function notifyRejectedFuelAttempt(', '\nlocal function tryConsumeFuelItem(',true)}
${extract('local function tryConsumeFuelItem(', '\nlocal function consumeOverlappingFuelItems(')}
local fuel=item(player,1,"World")
openingPhase='FirstContact'
tryConsumeFuelItem(fuel,true)
assert(consumed==0 and credited==0 and notices==0,'pre-victory intake consumed or credited fuel')
openingPhase='RestoreGenerator'
tryConsumeFuelItem(fuel,true)
assert(notices==1,"valid blocked drop must notify the player")
assert(consumed==0 and credited==0,"blocked fuel was consumed")
now=15;tryConsumeFuelItem(fuel,true);assert(notices==1,"intake scan repeated rejection notice")
fuel.attrs.Revision=2;tryConsumeFuelItem(fuel,true);assert(notices==2,"new release attempt suppressed")
local second=item(player,1,"World");tryConsumeFuelItem(second,true);assert(notices==2,"cooldown spam")
now=20;tryConsumeFuelItem(second,true);assert(notices==2,"suppressed attempt replayed after cooldown")
local thrown=item(other,1,"World");thrown.overlap=false;tryConsumeFuelItem(thrown,false);assert(notices==2,"notice before throw reached intake")
thrown.overlap=true;tryConsumeFuelItem(thrown,false);assert(notices==3,"thrown fuel arrival missing notice")
local held=item(player,3,"Dragged");tryConsumeFuelItem(held,true);assert(notices==3,"hovering fuel should not notify")
local foreign=item(nil,1,"World");tryConsumeFuelItem(foreign,true);assert(notices==3,"unattributed fuel notified")
local ore=item(player,4,"World");ore.grinder=true;tryConsumeFuelItem(ore,true);assert(notices==3,"grinder ore incorrectly rejected by generator")
local wrong=item(player,5,"World",0);tryConsumeFuelItem(wrong,true);assert(notices==3,"nonfuel notified")
active=false;tryConsumeFuelItem(item(player,6,"World"),true);assert(notices==3,"inactive run notified");active=true
accepts=false;tryConsumeFuelItem(item(player,7,"World"),true);assert(notices==3,"full generator notified");accepts=true
taggedEnemies={};tryConsumeFuelItem(fuel,true);assert(consumed==1 and credited==20,"fuel did not resume after nearby enemy cleared")
print("Fuel rejection PASS: 14 drop/throw/hover/priority/cooldown/conservation cases")

local predicateChecks=0
local function expect(value,message)predicateChecks+=1;assert(value,message)end
local function attemptWithEnemies(enemies,blocked,message)
 taggedEnemies=enemies
 expect(ShieldGenerator.IsFuelIntakeBlocked()==blocked,message..": public blocked predicate")
 now+=5
 local beforeConsumed,beforeCredited,beforeNotices=consumed,credited,notices
 local dropped=item(player,predicateChecks+100,"World")
 tryConsumeFuelItem(dropped,true)
 expect(consumed==beforeConsumed+(if blocked then 0 else 1),message..": item conservation")
 expect(credited==beforeCredited+(if blocked then 0 else 20),message..": fuel credit")
 expect(notices==beforeNotices+(if blocked then 1 else 0),message..": contextual rejection")
end
attemptWithEnemies({enemy(5,0,0,100,false)},true,"living nearby alien")
attemptWithEnemies({enemy(5,0,0,100,true)},false,"EnemyDead corpse")
attemptWithEnemies({enemy(5,0,0,0,false)},false,"zero-health nearby humanoid")
attemptWithEnemies({enemy(5,0,0,nil,false)},false,"nearby model without humanoid")
attemptWithEnemies({enemy(5,0,0,100,false,false)},false,"nearby removed enemy")
attemptWithEnemies({enemy(5,0,0,100,false,true,false)},false,"tagged nonmodel")
RunState.IsRaidActive=function()return true end
GameConfig.RAID={ACTIVE=true}
attemptWithEnemies({enemy(100,0,0,100,false)},false,"living distant alien during active raid")
attemptWithEnemies({enemy(25,0,0,100,false)},true,"living alien inside physical shield")
attemptWithEnemies({enemy(5,100,0,100,false)},true,"living alien horizontally near intake above shield")
attemptWithEnemies({enemy(50,50,0,100,false),enemy(5,0,0,0,true)},false,"distant living alien plus nearby corpse")
print("Fuel predicate PASS: "..predicateChecks.." actual predicate/public API/consumption assertions")

-- The shipped settings: no nearby-alien block (fuel goes in mid-raid) and the credit multiplier.
local shippedChecks=0
local function expectShipped(value,message)shippedChecks+=1;assert(value,message)end
FUEL_INTAKE_CONFIG.BLOCK_NEAR_ENEMIES=${configuredBlock}
FUEL_CREDIT_MULTIPLIER=${configuredCreditMultiplier}
ORE_FUEL_CREDIT_MULTIPLIER=${configuredOreMultiplier}
expectShipped(FUEL_INTAKE_CONFIG.BLOCK_NEAR_ENEMIES==false,"fuel must be allowed mid-raid near aliens")
expectShipped(FUEL_CREDIT_MULTIPLIER==1.5,"fuel must credit 1.5x")
expectShipped(ORE_FUEL_CREDIT_MULTIPLIER==2.5,"ore must credit 2.5x on top")
taggedEnemies={enemy(5,0,0,100,false),enemy(25,0,0,100,false)}
expectShipped(not ShieldGenerator.IsFuelIntakeBlocked(),"living aliens at the intake must not block fuel")
now+=5
do
 local beforeConsumed,beforeCredited,beforeNotices=consumed,credited,notices
 tryConsumeFuelItem(item(player,900,"World"),true)
 expectShipped(consumed==beforeConsumed+1,"fuel beside living aliens must be consumed")
 expectShipped(math.abs(credited-beforeCredited-20*1.5)<1e-9,"a 20-fuel item must credit 30")
 expectShipped(notices==beforeNotices,"accepted fuel must not show the nearby-aliens notice")
 local beforeEngineer=credited
 ClassState.GetModifier=function()return 1.15 end
 tryConsumeFuelItem(item(player,901,"World"),true)
 expectShipped(math.abs(credited-beforeEngineer-20*1.15*1.5)<1e-9,"the class bonus must stack with the multiplier")
 ClassState.GetModifier=function()return 1 end
 -- Ore credits ORE_FUEL_CREDIT_MULTIPLIER more; corpses (the 20-fuel items above) don't.
 local beforeOre=credited
 local chunk=item(player,902,"World",15);chunk.attrs.ItemType="Coal_Chunk"
 tryConsumeFuelItem(chunk,true)
 expectShipped(math.abs(credited-beforeOre-15*1.5*2.5)<1e-9,"a Coal Chunk must credit 56.25")
 expectShipped(15*1.5*2.5>35*1.5,"a Coal Chunk must credit more than a Brute corpse")
 local beforeFragment=credited
 local fragment=item(player,903,"World",3);fragment.attrs.ItemType="Coal_Fragment"
 tryConsumeFuelItem(fragment,true)
 expectShipped(math.abs(credited-beforeFragment-3*1.5*2.5)<1e-9,"a Coal Fragment must credit 11.25")
 local beforeIron=credited
 local iron=item(player,904,"World",15.75);iron.attrs.ItemType="Iron_Chunk"
 tryConsumeFuelItem(iron,true)
 expectShipped(math.abs(credited-beforeIron-15.75*1.5*2.5)<1e-9,"every metal pickup must get the ore credit")
 expectShipped(ORE_PICKUP_ITEM_TYPES.EnemyCorpse==nil and ORE_PICKUP_ITEM_TYPES.EmergencyFuelCell==nil,"corpses and fuel cells are not ore")
end
FUEL_INTAKE_CONFIG.BLOCK_NEAR_ENEMIES=true
FUEL_CREDIT_MULTIPLIER=1
ORE_FUEL_CREDIT_MULTIPLIER=1
taggedEnemies={}
print("Fuel shipped settings PASS: "..shippedChecks.." mid-raid and credit-multiplier assertions")

local releaseCallback=nil
WorldItemSystem.OnItemReleased=function(callback)releaseCallback=callback end
${extract('WorldItemSystem.OnItemReleased(function(', '\n\tWorldItemSystem.ConnectDragPositionChanged(')}
assert(releaseCallback~=nil,"production item release callback was not registered")
local releaseChecks=0
local function expectRelease(value,message)releaseChecks+=1;assert(value,message)end
taggedEnemies={enemy(5,0,0,100,false)}
for _, forcedReason in {1,2} do
 now+=5
 local forced=item(player,forcedReason+500,"World")
 local beforeNotices,beforeConsumed,beforeCredited=notices,consumed,credited
 releaseCallback(player,forced,{},forcedReason)
 expectRelease(lastRejectedRevisionByItem[forced]==forced.attrs.Revision,"forced release did not mark exact revision suppressed")
 tryConsumeFuelItem(forced,true)
 now+=5;tryConsumeFuelItem(forced,true)
 expectRelease(notices==beforeNotices,"forced release followed by scans replayed a rejection notice")
 expectRelease(consumed==beforeConsumed and credited==beforeCredited,"blocked forced release lost or credited fuel")
 forced.attrs.Revision+=1
 releaseCallback(player,forced,{},Network.DragReason.None)
 expectRelease(notices==beforeNotices+1,"new voluntary release revision retained forced-release suppression")
 tryConsumeFuelItem(forced,true)
 expectRelease(notices==beforeNotices+1,"voluntary release revision repeated on intake scan")
end
taggedEnemies={}
local resumed=item(player,800,"World")
local beforeConsumed,beforeCredited=consumed,credited
releaseCallback(player,resumed,{},Network.DragReason.None)
expectRelease(consumed==beforeConsumed+1 and credited==beforeCredited+20,"voluntary release did not accept after enemies cleared")
print("Fuel release PASS: "..releaseChecks.." actual OnItemReleased suppression/continuation assertions")
do
 local checks=0
 local function expectOpening(value,message)checks+=1;assert(value,message)end
 local requiredAttribute=GameConfig.RUN_OPENING.CORPSE_FUEL.REQUIRED_ATTRIBUTE_NAME
 local function corpse(owner,revision,state)
  local value=item(owner,revision,state)
  value.attrs[requiredAttribute]=true
  return value
 end
 taggedEnemies={}
 openingPhase='RestoreGenerator'
 for _, fixture in {
  {label='untouched corpse',revision=0},
  {label='missing revision',revision=nil},
  {label='negative revision',revision=-1},
  {label='nonnumeric revision',revision='1'},
 } do
  local untouched=corpse(nil,fixture.revision,'World')
  local beforeConsumed,beforeCredited,beforeNotices=consumed,credited,notices
  tryConsumeFuelItem(untouched,true)
  tryConsumeFuelItem(untouched,false)
  expectOpening(consumed==beforeConsumed and credited==beforeCredited,fixture.label..' inside enlarged intake was passively consumed')
  expectOpening(untouched.attrs[requiredAttribute]==true and untouched.attrs.Revision==fixture.revision and untouched.value==20,fixture.label..' was mutated by rejection')
  expectOpening(notices==beforeNotices,fixture.label..' produced an attempted-delivery notice')
 end
 local dropped=corpse(player,2,'World')
 local beforeConsumed,beforeCredited=consumed,credited
 releaseCallback(player,dropped,{},Network.DragReason.None)
 expectOpening(consumed==beforeConsumed+1 and credited==beforeCredited+20,'claimed then dropped opening corpse was not accepted')
 local departed=corpse(nil,2,'World')
 beforeConsumed,beforeCredited=consumed,credited
 tryConsumeFuelItem(departed,true)
 expectOpening(consumed==beforeConsumed+1 and credited==beforeCredited+20,'claimed corpse became unusable after its contributor left')
 local carried=corpse(player,1,'Dragged')
 beforeConsumed,beforeCredited=consumed,credited
 openingPhase='FirstContact'
 tryConsumeFuelItem(carried,true)
 expectOpening(consumed==beforeConsumed and credited==beforeCredited,'claimed corpse bypassed the pre-victory fuel gate')
 openingPhase='RestoreGenerator'
 tryConsumeFuelItem(carried,true)
 expectOpening(consumed==beforeConsumed+1 and credited==beforeCredited+20,'corpse carried before victory was not accepted once refueling opened')
 for _, revision in {0,1} do
  local ordinary=item(nil,revision,'World')
  beforeConsumed,beforeCredited=consumed,credited
  tryConsumeFuelItem(ordinary,true)
  expectOpening(consumed==beforeConsumed+1 and credited==beforeCredited+20,'ordinary unattributed fuel was restricted by the lesson')
 end
 local ordinaryWithoutRevision=item(nil,nil,'World')
 beforeConsumed,beforeCredited=consumed,credited
 tryConsumeFuelItem(ordinaryWithoutRevision,true)
 expectOpening(consumed==beforeConsumed+1 and credited==beforeCredited+20,'ordinary fuel without interaction history was rejected')
 openingPhase='NormalRun'
 local retired=corpse(nil,0,'World')
 retired.attrs[requiredAttribute]=nil
 beforeConsumed,beforeCredited=consumed,credited
 tryConsumeFuelItem(retired,true)
 expectOpening(consumed==beforeConsumed+1 and credited==beforeCredited+20,'corpse remained protected after its opening obligation ended')
 openingPhase='RestoreGenerator'
 -- A bracelet drop at the generator is a crew delivery, so it skips the pickup check.
 local fed=corpse(player,0,'World')
 beforeConsumed,beforeCredited=consumed,credited
 expectOpening(tryConsumeFuelItem(fed,true)==false and consumed==beforeConsumed,'an opening corpse nobody picked up must stay out and report it')
 expectOpening(tryConsumeFuelItem(fed,true,true)==true and consumed==beforeConsumed+1 and credited==beforeCredited+20,'a hand-fed opening corpse must go in')
 accepts=false
 expectOpening(tryConsumeFuelItem(item(player,951,'World'),true,true)==false,'a full generator must report a refused hand feed')
 accepts=true
 local outside=item(player,953,'World');outside.overlap=false
 expectOpening(tryConsumeFuelItem(outside,false,true)==false,'a hand feed outside the intake was taken')
 openingPhase='FirstContact'
 expectOpening(tryConsumeFuelItem(item(player,952,'World'),true,true)==false,'a hand feed must not bypass the pre-victory fuel gate')
 openingPhase='RestoreGenerator'
 print('Fuel opening delivery PASS: '..checks..' actual intake/release conservation and lesson assertions')
end
do
 local ShieldFuelRules=(function() ${fuelRules} end)()
 ${generatorConstants}
 local currentLevel,fuelPercent,rechargePercent=0,0,0
 local hasAcceptedFuel=false
 local ShieldGenerator={}
 local publications,levelChanges=0,0
 local levelChanged={Fire=function()levelChanges+=1 end}
 local TutorialProgressSystem={RecordSharedAction=function()end}
 local OnboardingAnalyticsSystem={RecordSharedMilestone=function()end}
 local function applyReplicatedState()publications+=1 end
 local function getFuelRequirement(level)return if level<FIRST_ACTIVE_LEVEL then ONBOARDING_FUEL_REQUIREMENT else 100 end
 ${extract('function ShieldGenerator.AddFuel(', '\nlocal function getShieldRawCapacity(')}
 openingPhase='RestoreGenerator'
 assert(ShieldGenerator.AddFuel(20) and currentLevel==1 and fuelPercent==50 and levelChanges==1,'one opening corpse must activate level one at half fuel')
 openingPhase='NormalRun'
 for level=1,5 do
  currentLevel,fuelPercent,rechargePercent=level,0,0
  local beforeLevels=levelChanges
  assert(ShieldGenerator.AddFuel(20) and fuelPercent==0 and rechargePercent==40,'ordinary restart activated from the easier one-corpse opening requirement')
  assert(ShieldGenerator.AddFuel(29.5) and fuelPercent==0 and rechargePercent==99,'ordinary restart activated before 50 raw fuel')
  assert(ShieldGenerator.AddFuel(.5) and fuelPercent==20 and rechargePercent==0 and currentLevel==level and levelChanges==beforeLevels,'50-raw restart must restore 20 percent without a level upgrade')
 end
 assert(publications==16,'fuel transaction publication count changed')
 print('Fuel transaction PASS: 17 actual AddFuel startup-versus-restart assertions')
end
do
 local ShieldFuelRules=(function() ${fuelRules} end)()
 ${generatorConstants}
 local LEVEL_CONFIGS=${generatorLevels}
 local MAX_LEVEL,MIN_FUEL_PERCENT=#LEVEL_CONFIGS,0
 local currentLevel,fuelPercent,lastShieldDamageAt=1,40,0
 local ShieldGenerator={}
 local publications,checks=0,0
 local function applyReplicatedState(): () publications+=1 end
 local function expect(condition: boolean,message: string): ()
  checks+=1
  assert(condition,'Shield damage: '..message)
 end
 local function near(actual: number,expected: number): boolean return math.abs(actual-expected)<0.000001 end
 ${extract('local function getLevelConfig(', '\nlocal function getFuelRequirement(')}
 ${extract('local function isFinite(', '\nlocal function publishRevealWaitHint(')}
 ${extract('local function getShieldRawCapacity(', '\nfunction ShieldGenerator.GetLevel(')}
 expect(near(ShieldGenerator.DamageShield(3),1.05),'level 1 consumes 1.05 raw per SwordAlien hit')
 expect(near(fuelPercent,38.95),'level 1 loses 1.05 percentage points')
 currentLevel,fuelPercent=2,40
 expect(near(ShieldGenerator.DamageShield(3),3),'next hit uses the current level after upgrade')
 expect(near(fuelPercent,39),'level 2 loses one percentage point')
 for level=3,5 do
  currentLevel,fuelPercent=level,40
  expect(near(ShieldGenerator.DamageShield(3),3),'later levels retain 3 raw damage')
  expect(near(fuelPercent,if level==3 then 39.6 else 39.8),'later level raw capacity is preserved, including max level')
 end
 currentLevel,fuelPercent=1,0.5
 expect(near(ShieldGenerator.DamageShield(3),0.5),'scaled damage is capped by available raw fuel')
 expect(fuelPercent==0,'lethal shield damage depletes fuel exactly')
 expect(ShieldGenerator.DamageShield(3)==0,'empty shield ignores further damage')
 currentLevel,fuelPercent,lastShieldDamageAt=1,40,0
 local beforePublications=publications
 for _,amount in {0,-1,math.huge,-math.huge,0/0} do
  expect(ShieldGenerator.DamageShield(amount)==0,'invalid raw damage is rejected')
 end
 active=false
 expect(ShieldGenerator.DamageShield(3)==0,'inactive run rejects shield damage')
 active=true
 currentLevel=0
 expect(ShieldGenerator.DamageShield(3)==0,'onboarding generator rejects shield damage')
 expect(fuelPercent==40 and lastShieldDamageAt==0 and publications==beforePublications,'rejected hits do not mutate shield state')
 print('Shield damage PASS: '..checks..' actual DamageShield consumption assertions')
end
`;
fs.mkdirSync('tmp/discord-bugfixes',{recursive:true});
const file='tmp/discord-bugfixes/fuel-tests.luau';fs.writeFileSync(file,code);
const result=spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'),[file],{encoding:'utf8'});
process.stdout.write(result.stdout||'');process.stderr.write(result.stderr||'');process.exitCode=result.status??1;
