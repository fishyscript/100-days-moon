import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const read = file => fs.readFileSync(file, 'utf8');
const controllers = name => read(`src/client/Controllers/${name}.luau`);
const astronaut = controllers('AstronautController');
const survival = controllers('SurvivalHUDController');
const boundary = controllers('RevealBoundaryController');
const mining = controllers('MiningPresentationController');
const hudConfig = read('src/shared/Config/HUDConfig.luau');
const config = read('src/shared/Config/GameConfig.luau');
const network = read('src/shared/Modules/Network.luau');
function region(source, start, end) {
  const a = source.indexOf(start), b = source.indexOf(end, a + start.length);
  if (a < 0 || b < 0) throw Error(`Missing production region ${start}`);
  return source.slice(a, b);
}
function tableLiteral(source, marker) {
  const at = source.indexOf(marker);
  if (at < 0) throw Error(`Missing table ${marker}`);
  const start = source.indexOf('{', at);
  let depth = 0;
  for (let i = start; i < source.length; i++) {
    if (source[i] === '{') depth++;
    if (source[i] === '}' && --depth === 0) return source.slice(start, i + 1);
  }
  throw Error(`Unclosed table ${marker}`);
}
const mapReveal = tableLiteral(config, '\tMAP_REVEAL = {');
function revealNumber(name) {
  const value = mapReveal.match(new RegExp(`\\b${name} = ([\\d.]+)`))?.[1];
  if (!value) throw Error(`Missing MAP_REVEAL number ${name}`);
  return value;
}
const quote = text => `[====[${text}]====]`;
const engine = read('tools/bug-reports/grinder-tests.luau').split('local rules = load("Intake")')[0];
const code = `${engine}
local checks=0
local function expect(value,message)checks+=1;assert(value,message)end
local noop=function()end
local Vector3=vector
local Vector2={new=function(x,y)return {Magnitude=math.sqrt(x*x+y*y)}end}
local Color3={fromRGB=function()return {}end}
local UDim2={fromScale=function()return {}end}
local function typeof(value)
 return if type(value)=='table' and getmetatable(value)==vectorMeta then 'Vector3' else host.typeof(value)
end
local function loadSource(source,env)
 local chunk=assert(loadstring(source))
 setfenv(chunk,setmetatable(env or {},{__index=getfenv()}))
 return chunk()
end
local HUDConfig={NOTIFICATIONS=${tableLiteral(hudConfig, 'NOTIFICATIONS = table.freeze({')}}
local GameConfig={RESCUE=${tableLiteral(config, '\tRESCUE = {')}}
local Network={SackReason=${tableLiteral(network, 'local SackReason =')},DragReason=${tableLiteral(network, 'local DragReason =')},RescueFeedbackCode=${tableLiteral(network, 'local RescueFeedbackCode =')}}
local calls,updates,active={},{},{}
local HUDNotifications={
 Show=function(key,text,kind,seconds)
  local value={key=key,text=text,kind=kind,seconds=seconds}
  active[key]=value;table.insert(calls,value)
 end,
 Update=function(key,text)
  if active[key] then active[key].text=text end
  table.insert(updates,{key=key,text=text})
 end,
 Clear=function(key)active[key]=nil end,
}
-- The goal line isn't exercised here; its copy is covered by the source tests.
local modules={GameConfig=GameConfig,HUDConfig=HUDConfig,Network=Network,HUDNotifications=HUDNotifications,
 GoalLadderRules={GetGoal=function()return nil end,GetRank=function()return nil end},
 TitleCase=loadSource(${quote(read('src/shared/Modules/TitleCase.luau'))})}
local HUDNotificationSources=loadSource(${quote(read('src/shared/UI/HUDNotificationSources.luau'))},{
 game={GetService=function()return {Shared={Config={GameConfig='GameConfig',HUDConfig='HUDConfig'},Modules={Network='Network',TitleCase='TitleCase',GoalLadderRules='GoalLadderRules'}}}end},
 script={Parent={HUDNotifications='HUDNotifications'}},require=function(name)return assert(modules[name],name)end,
})
do
 ${region(astronaut, 'local function onRescueFeedback(', 'function AstronautController.Init(')}
 for _,case in {{1,'Astronaut Ready for Transport','Good'},{2,'Astronaut Stored','Good'},{3,'Astronaut Rescued! +'..GameConfig.RESCUE.REWARD_STARDUST..' Coins','Good'},{4,'Shield Offline — Restore Power to Revive','Problem'}} do
  local before=#calls
  onRescueFeedback({code=case[1],message='UNTRUSTED LEGACY COPY'})
  expect(#calls==before+1 and calls[#calls].text==case[2] and calls[#calls].kind==case[3],'rescue code did not route to new configured message')
  expect(calls[#calls].key=='rescue' and calls[#calls].seconds==3.5,'rescue key/lifetime changed')
 end
 onRescueFeedback({code=255,message='UNKNOWN'})
 expect(#calls==4,'unknown rescue code invented a notification')
 expect(not string.find(${quote(astronaut)},'Packets.SackResult.listen',1,true),'Astronaut retained duplicate bracelet-full owner')
end
do
 local currentDay=1
 local attrs={RunState='Active',Phase='NormalRun',RescuedAstronautCount=1}
 local workspace={GetAttribute=function(_,name)return attrs[name]end}
 local lastRenderedDay=nil
 local getCurrentDay=function()return currentDay end
 local OPENING_ATTRIBUTES={PHASE='Phase'}
 local GameConfig={RESCUE=GameConfig.RESCUE,RUN_OPENING={PHASES={NORMAL_RUN='NormalRun'}}}
 ${region(survival, 'local function updateDay(', 'local function updateGenerator(')}
 local before=#calls
 updateDay()
 expect(#calls==before,'initial day snapshot replayed rescue bonus')
 currentDay=2;updateDay()
 expect(#calls==before,'ordinary day advance announced rescue bonus')
 currentDay=4;updateDay()
 expect(#calls==before+1 and calls[#calls].text=='Rescue Bonus! +1 Day','single rescue day jump lost bonus notification')
 expect(calls[#calls].key=='rescue-bonus' and calls[#calls].kind=='Good','rescue bonus key/kind changed')
 updateDay()
 expect(#calls==before+1,'same day refresh duplicated rescue bonus')
 attrs.RescuedAstronautCount=3;currentDay=8;updateDay()
 expect(calls[#calls].text=='Rescue Bonus! +3 Days','plural rescue bonus copy changed')
 attrs.RescuedAstronautCount=0;currentDay=10;updateDay()
 expect(#calls==before+2,'zero rescued astronauts announced rescue bonus')
 attrs.RescuedAstronautCount=0/0;currentDay=12;updateDay()
 expect(#calls==before+2,'invalid rescue count announced bonus')
 attrs.RunState='Lost';attrs.RescuedAstronautCount=1;currentDay=14;updateDay()
 expect(#calls==before+2,'ended run announced rescue bonus')
 attrs.RunState='Active';attrs.Phase='CollectPickaxes';currentDay=16;updateDay()
 expect(#calls==before+2,'opening phase announced rescue bonus')
end
do
 local attributes={}
 local localPlayer={GetAttribute=function(_,name)return attributes[name]end,SetAttribute=function(_,name,value)attributes[name]=value end}
 local discoveredResourceTypes={}
 local GameConfig={MAP_GENERATION={RESOURCES={DEFINITIONS={Iron={}}},DISCOVERY={PLAYER_NOTICE_ATTRIBUTE='Discovery',PLAYER_NOTICE_REVISION_ATTRIBUTE='DiscoveryRevision',TITLE_PREFIX='DISCOVERED // '}},CRAFTING={DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX='Discovered_'}}
 ${region(mining, 'local function publishResourceDiscovery(', 'local function onMiningFeedback(')}
 local before=#calls
 publishResourceDiscovery('Iron');publishResourceDiscovery('Iron');publishResourceDiscovery('');publishResourceDiscovery('Unknown')
 expect(#calls==before+1 and calls[#calls].text=='Iron Discovered!' and calls[#calls].kind=='Good','discovery did not publish exactly once for known ore')
 expect(attributes.Discovered_Iron and attributes.Discovery=='DISCOVERED // IRON' and attributes.DiscoveryRevision==1,'new discovery route broke legacy attributes')
end
do
 local Rules=loadSource(${quote(read('src/shared/Modules/RevealBoundaryRules.luau'))})
 local CONFIG={WARNING_DISTANCE_STUDS=${revealNumber('WARNING_DISTANCE_STUDS')},WARNING_HYSTERESIS_STUDS=${revealNumber('WARNING_HYSTERESIS_STUDS')},VIEW_DISTANCE_STUDS=200,
  EDGE_INSET_STUDS=0,SAMPLE_SPACING_STUDS=5,SURFACE_QUERY_INTERVAL_SECONDS=1,SURFACE_REFRESH_SECONDS=1,REACTIVE_DISTANCE_STUDS=10,
  EDGE_FAR_TRANSPARENCY=.8,EDGE_NEAR_TRANSPARENCY=.2,SHIMMER_PERIOD_SECONDS=2,SHIMMER_TRANSPARENCY=.1,EDGE_WIDTH_STUDS=1,REACTIVE_WIDTH_STUDS=1}
 local ATTRIBUTES={LEVEL_READY_PREFIX='Ready'}
 local OPENING={ATTRIBUTES={PHASE='Phase'}}
 local GameConfig={RAIDS={GAME_MAP_NAME='GameMap'},GENERATOR={FIRST_ACTIVE_LEVEL=1,LEVELS={{},{},{},{},{}}},FOUNDATION={TUTORIAL={CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME='Guidance'}},RUN_INTRO={LOCAL_ACTIVE_ATTRIBUTE_NAME='RunIntroActive'}}
 local phase='NormalRun'
 local explorationRadius=100
 local SAFE_INSET=${revealNumber('SAFE_INSET_STUDS')}
 local marker={IsA=function(_,name)return name=='BasePart'end,GetAttribute=function(_,name)return if name=='ExplorationCenter' then vector.zero else explorationRadius end}
 local map={FindFirstChild=function()return marker end,GetAttribute=function(_,name)return name=='Ready1' or name=='Ready5' end}
 local root={Position=vector.new(100-CONFIG.WARNING_DISTANCE_STUDS-1,0,0),IsA=function(_,name)return name=='BasePart'end}
 local playerAttrs={RunParticipant=true,IsAlive=true,Guidance=true}
 local player={Character={FindFirstChild=function()return root end},GetAttribute=function(_,name)return playerAttrs[name]end}
 local Workspace={CurrentCamera={CFrame={Position=vector.new(95,5,0)},ViewportSize={X=900}},FindFirstChild=function()return map end,
  GetAttribute=function(_,name)return if name=='Phase' then phase else 'Active'end}
 local WorldGeometry={GetRevealRadius=function(level)return level*100 end,GetPhysicalShieldRadius=function()return 20 end}
 local RunOpeningRules={IsPhase=function()return true end,ShouldConfineToStartupCamp=function(value)return value=='CollectPickaxes'end}
 local pool={count=3,positions={}}
 local folderAttrs={}
 local folder={SetAttribute=function(_,name,value)folderAttrs[name]=value end}
 local warningVisible=false
 local notificationText=nil
 local observedMarker,committedRadius,lastRadius,lastCenter,lastStartAngle=nil,nil,nil,nil,nil
 local lastSampleAt=-math.huge
 local sampleCount=0
 local dustAnchors,dustEmitters={},{}
 local worldRenders,worldHides=0,0
 local Surface={Hide=function()worldHides+=1 end,HasTerrainAbove=function()return false end,Sample=function()return 3 end,Render=function()worldRenders+=1 end}
 local clearDust=noop
 local expanded={Fire=noop}
 ${region(boundary, 'local function hide(', 'local function createDust(')}
 ${region(boundary, 'local function update(', 'function Controller.Init(')}
 local before=#calls
 update()
 expect(active.boundary==nil and #calls==before and folderAttrs.WarningVisible==false,'approaching the wall showed the boundary notice')
 root.Position=vector.new(100-SAFE_INSET,0,0);update()
 expect(active.boundary and active.boundary.text=='Exploration Limit — Upgrade the Generator to Explore Farther' and active.boundary.seconds==nil,'server-corrected player at the wall did not get the persistent exploration notice')
 expect(worldRenders==2 and folderAttrs.Visible==true,'boundary notice disabled world boundary presentation')
 update()
 expect(#calls==before+1,'unchanged boundary repeatedly restarted notification')
 root.Position=vector.new(99.5,0,0);update()
 expect(active.boundary.text=='Exploration Limit — Upgrade the Generator to Explore Farther' and #updates==0,'pressing into the wall swapped the boundary copy')
 root.Position=vector.new(100-CONFIG.WARNING_DISTANCE_STUDS-CONFIG.WARNING_HYSTERESIS_STUDS,0,0);update()
 expect(active.boundary~=nil,'warning hysteresis was lost')
 root.Position=vector.new(100-CONFIG.WARNING_DISTANCE_STUDS-CONFIG.WARNING_HYSTERESIS_STUDS-1,0,0);update()
 expect(active.boundary==nil,'leaving boundary did not clear persistent message')
 phase='CollectPickaxes';root.Position=vector.new(19,0,0);update()
 expect(active.boundary==nil and folderAttrs.Startup==true,'startup boundary duplicate objective was not dropped')
 phase='NormalRun';root.Position=vector.new(99,0,0);update()
 playerAttrs.Guidance=false;update()
 expect(active.boundary==nil,'disabled guidance retained boundary text')
 playerAttrs.Guidance=true;update();playerAttrs.IsAlive=false;update()
 expect(active.boundary==nil and worldHides>0,'character invalidation failed to clear boundary notice/world presentation')
 playerAttrs.IsAlive=true;explorationRadius=500;root.Position=vector.new(499.5,0,0);update()
 expect(active.boundary and active.boundary.text=='Field Boundary — Turn Back','max-level wall still told the player to upgrade the generator')
end
print('PASS '..checks..' notification controller source, rescue bonus, boundary lifecycle and discovery checks')
`;
const output = path.resolve('tmp/hud/notification-controller-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, code);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) process.stderr.write(`${result.error.message}\n`);
process.exitCode = result.status ?? 1;
