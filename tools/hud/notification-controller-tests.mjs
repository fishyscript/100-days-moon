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
local HUDConfig={NOTIFICATIONS=${tableLiteral(hudConfig, 'NOTIFICATIONS = table.freeze({')},LEGACY_ENABLED=${tableLiteral(hudConfig, 'LEGACY_ENABLED = table.freeze({')}}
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
local modules={GameConfig=GameConfig,HUDConfig=HUDConfig,Network=Network,HUDNotifications=HUDNotifications,
 TitleCase=loadSource(${quote(read('src/shared/Modules/TitleCase.luau'))})}
local HUDNotificationSources=loadSource(${quote(read('src/shared/UI/HUDNotificationSources.luau'))},{
 game={GetService=function()return {Shared={Config={GameConfig='GameConfig',HUDConfig='HUDConfig'},Modules={Network='Network',TitleCase='TitleCase'}}}end},
 script={Parent={HUDNotifications='HUDNotifications'}},require=function(name)return assert(modules[name],name)end,
})
expect(HUDConfig.LEGACY_ENABLED.NOTICES==false,'controller tests require disabled legacy notices')
do
 local oldFeedbackCalls=0
 local findFeedbackTarget=function()oldFeedbackCalls+=1;return nil,nil end
 local RescueFeedbackCode=Network.RescueFeedbackCode
 ${region(astronaut, 'local function showFeedback(', 'function AstronautController.Init(')}
 for _,case in {{1,'Astronaut Ready for Transport','Good'},{2,'Astronaut Stored','Good'},{3,'Astronaut Rescued! +25 Coins','Good'},{4,'Shield Offline — Restore Power to Revive','Problem'}} do
  local before=#calls
  onRescueFeedback({code=case[1],message='UNTRUSTED LEGACY COPY'})
  expect(#calls==before+1 and calls[#calls].text==case[2] and calls[#calls].kind==case[3],'rescue code did not route to new configured message')
  expect(calls[#calls].key=='rescue' and calls[#calls].seconds==3.5,'rescue key/lifetime changed')
 end
 onRescueFeedback({code=255,message='UNKNOWN'})
 expect(#calls==4,'unknown rescue code invented a notification')
 expect(oldFeedbackCalls==0,'disabled legacy rescue feedback reached its renderer')
 expect(not string.find(${quote(astronaut)},'Packets.SackResult.listen',1,true),'Astronaut retained duplicate bracelet-full owner')
end
do
 local currentDay=1
 local attrs={RunState='Active',RescuedAstronautCount=1}
 local workspace={GetAttribute=function(_,name)return attrs[name]end}
 local lastRenderedDay=nil
 local dayPanelRevealed=true
 local dayValue={Text=''}
 local getCurrentDay=function()return currentDay end
 local blocked=false
 local isFoundationPresentationBlockingDayTransition=function()return blocked end
 local queueCount,deferCount=0,0
 local queueDayTransition=function()queueCount+=1 end
 local deferDayTransition=function()deferCount+=1 end
 local clearPendingDayTransition,cancelDayTransition,updateOpeningPresentation=noop,noop,noop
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
 attrs.RescuedAstronautCount=3;currentDay=8;blocked=true;updateDay()
 expect(calls[#calls].text=='Rescue Bonus! +3 Days' and deferCount==1,'queued day transition lost plural rescue bonus')
 attrs.RescuedAstronautCount=0;currentDay=10;updateDay()
 expect(#calls==before+2,'zero rescued astronauts announced rescue bonus')
 attrs.RescuedAstronautCount=0/0;currentDay=12;updateDay()
 expect(#calls==before+2,'invalid rescue count announced bonus')
 attrs.RunState='Lost';attrs.RescuedAstronautCount=1;currentDay=14;updateDay()
 expect(#calls==before+2,'ended run announced rescue bonus')
 expect(queueCount==2 and dayValue.Text=='014','notification routing changed day transition or day formatting')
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
 local CONFIG={WARNING_DISTANCE_STUDS=10,WARNING_HYSTERESIS_STUDS=2,CONTACT_DISTANCE_STUDS=1,VIEW_DISTANCE_STUDS=200,WARNING_VIEWPORT_MARGIN=10,WARNING_WIDTH=300,
  STARTUP_TEXT='STARTUP',CONTACT_TEXT='CONTACT',WARNING_TEXT='WARNING',STARTUP_DETAIL='STARTUP DETAIL',MAX_LEVEL_DETAIL='MAX',WARNING_DETAIL='DETAIL',
  EDGE_INSET_STUDS=0,SAMPLE_SPACING_STUDS=5,SURFACE_QUERY_INTERVAL_SECONDS=1,SURFACE_REFRESH_SECONDS=1,REACTIVE_DISTANCE_STUDS=10,
  EDGE_FAR_TRANSPARENCY=.8,EDGE_NEAR_TRANSPARENCY=.2,SHIMMER_PERIOD_SECONDS=2,SHIMMER_TRANSPARENCY=.1,EDGE_WIDTH_STUDS=1,REACTIVE_WIDTH_STUDS=1}
 local ATTRIBUTES={LEVEL_READY_PREFIX='Ready'}
 local OPENING={ATTRIBUTES={PHASE='Phase'}}
 local GameConfig={RAIDS={GAME_MAP_NAME='GameMap'},GENERATOR={FIRST_ACTIVE_LEVEL=1,LEVELS={{},{},{},{},{}}},FOUNDATION={TUTORIAL={CLIENT_GUIDANCE_ENABLED_ATTRIBUTE_NAME='Guidance'}}}
 local phase='NormalRun'
 local marker={IsA=function(_,name)return name=='BasePart'end,GetAttribute=function(_,name)return if name=='ExplorationCenter' then vector.zero else 100 end}
 local map={FindFirstChild=function()return marker end,GetAttribute=function(_,name)return name=='Ready1'end}
 local root={Position=vector.new(95,0,0),IsA=function(_,name)return name=='BasePart'end}
 local playerAttrs={RunParticipant=true,IsAlive=true,Guidance=true}
 local player={Character={FindFirstChild=function()return root end},GetAttribute=function(_,name)return playerAttrs[name]end}
 local Workspace={CurrentCamera={CFrame={Position=vector.new(95,5,0)},ViewportSize={X=900}},FindFirstChild=function()return map end,
  GetAttribute=function(_,name)return if name=='Phase' then phase else 'Active'end}
 local WorldGeometry={GetRevealRadius=function(level)return level*100 end,GetPhysicalShieldRadius=function()return 20 end}
 local RunOpeningRules={IsPhase=function()return true end,ShouldConfineToStartupCamp=function(value)return value=='CollectPickaxes'end}
 local pool={count=3,positions={}}
 local folderAttrs={}
 local folder={SetAttribute=function(_,name,value)folderAttrs[name]=value end}
 local panel,title,detail,uiScale={Visible=false},{Text=''},{Text=''},{Scale=1}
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
 ${region(boundary, 'local function hide(', 'local function createWarning(')}
 ${region(boundary, 'local function update(', 'function Controller.Init(')}
 local before=#calls
 update()
 expect(active.boundary and active.boundary.text=='Exploration Limit — Upgrade the Generator to Explore Farther' and active.boundary.seconds==nil,'near edge did not show persistent exploration notice')
 expect(not panel.Visible and worldRenders==1 and folderAttrs.Visible==true,'hidden legacy boundary panel disabled world boundary presentation')
 update()
 expect(#calls==before+1,'unchanged boundary repeatedly restarted notification')
 root.Position=vector.new(99.5,0,0);update()
 expect(active.boundary.text=='Field Boundary — Turn Back' and #updates==1,'contact boundary did not update persistent copy without retyping')
 root.Position=vector.new(89,0,0);update()
 expect(active.boundary~=nil,'warning hysteresis was lost')
 root.Position=vector.new(87,0,0);update()
 expect(active.boundary==nil,'leaving boundary did not clear persistent message')
 phase='CollectPickaxes';root.Position=vector.new(19,0,0);update()
 expect(active.boundary==nil and folderAttrs.Startup==true,'startup boundary duplicate objective was not dropped')
 phase='NormalRun';root.Position=vector.new(99,0,0);update()
 playerAttrs.Guidance=false;update()
 expect(active.boundary==nil and not panel.Visible,'disabled guidance retained boundary text')
 playerAttrs.Guidance=true;update();playerAttrs.IsAlive=false;update()
 expect(active.boundary==nil and worldHides>0,'character invalidation failed to clear boundary notice/world presentation')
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
