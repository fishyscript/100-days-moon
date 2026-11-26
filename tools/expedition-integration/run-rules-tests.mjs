import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
// --probe on|off overrides CrashedProbeConfig.ENABLED in the bundle only (the file is not
// changed), so the suite can run in both states: node run-rules-tests.mjs --probe on [tests...]
// --sites on|off does the same for ExplorationPhase2Config.SITES_ENABLED (the Lava Tube and the
// Alien Nest).
const args = process.argv.slice(2);
const probeIndex = args.indexOf('--probe');
const probeOverride = probeIndex >= 0 ? args[probeIndex + 1] : null;
if (probeIndex >= 0) {
  if (probeOverride !== 'on' && probeOverride !== 'off') throw Error('--probe takes on or off');
  args.splice(probeIndex, 2);
}
const sitesIndex = args.indexOf('--sites');
const sitesOverride = sitesIndex >= 0 ? args[sitesIndex + 1] : null;
if (sitesIndex >= 0) {
  if (sitesOverride !== 'on' && sitesOverride !== 'off') throw Error('--sites takes on or off');
  args.splice(sitesIndex, 2);
}
const files = {};
for (const entry of fs.readdirSync('src/shared/Config')) {
  if (entry.endsWith('.luau')) files[entry.slice(0, -5)] = `src/shared/Config/${entry}`;
}
for (const directory of ['src/shared/Modules', 'src/server/Tests']) {
  for (const entry of fs.readdirSync(directory)) {
    if (entry.endsWith('.luau')) files[entry.slice(0, -5)] = `${directory}/${entry}`;
  }
}
files.ResourceAllocator = 'src/server/Modules/ResourceAllocator.luau';
// The Crashed Probe's placement rules, tested with terrain doubles in CrashedProbeTests.
files.CrashedProbePlacement = 'src/server/Modules/CrashedProbePlacement.luau';
// The analytics sender and run-side system, tested with fakes in AnalyticsFunnelTests.
files.GameAnalytics = 'src/server-shared/Analytics/GameAnalytics.luau';
// The dev-run flag GameAnalytics and the reward systems ask (DevPanelRulesTests).
files.DevRun = 'src/server-shared/DevPanel/DevRun.luau';
files.RunAnalyticsSystem = 'src/server/Systems/RunAnalyticsSystem.luau';
files.CoinFlowAnalytics = 'src/server-shared/Analytics/CoinFlowAnalytics.luau';
files.LobbyAnalyticsSystem = 'src/lobby/server/Systems/LobbyAnalyticsSystem.luau';
files.AnalyticsLobbyTests = 'src/lobby/server/Tests/AnalyticsLobbyTests.luau';
// Data Tapes: the real system bound to fakes, and the profile's once-only grant ledger.
files.TapeSystem = 'src/server/Systems/TapeSystem.luau';
files.ProfileMutationRules = 'src/server-shared/Data/ProfileMutationRules.luau';
// The shop's receipt handler, tested with a fake profile store.
files.ShopReceipts = 'src/server-shared/Shop/ShopReceipts.luau';
// Daily quest tracking, bound to fake event sources in QuestTrackingTests.
files.QuestTrackingSystem = 'src/server/Systems/QuestTrackingSystem.luau';
files.RaidPresentationController = 'src/client/Controllers/RaidPresentationController.luau';
files.RaidCutsceneController = 'src/client/Controllers/RaidCutsceneController.luau';
files.RaidArrival = 'src/server/Modules/RaidArrival.luau';
files.RaidCutsceneSystem = 'src/server/Modules/RaidCutsceneSystem.luau';
files.RaidWaveScaling = 'src/server/Modules/RaidWaveScaling.luau';
files.EnemyLatchRules = 'src/server/Modules/EnemyLatchRules.luau';
// EnemySystem's objective targets (the Signal Beacon's mast), tested in SignalBeaconRulesTests.
files.EnemyObjectiveRules = 'src/server/Modules/EnemyObjectiveRules.luau';
files.RaidWaveFocusRules = 'src/server/Modules/RaidWaveFocusRules.luau';
files.RaidCadenceRules = 'src/server/Modules/RaidCadenceRules.luau';
files.POIContentValidator = 'src/server/Modules/POIContentValidator.luau';
files.OutcropRewardTransaction = 'src/server/Modules/OutcropRewardTransaction.luau';
files.OutcropManifestValidator = 'src/server/Modules/OutcropManifestValidator.luau';
files.OutcropManifestBuilder = 'src/server/Modules/OutcropManifestBuilder.luau';
// Loaded only inside the arm tests' isolated client/server lifecycle fixtures.
files.FabricatorArmController = 'src/client/Controllers/FabricatorArmController.luau';
files.CraftingFlowController = 'src/client/Controllers/CraftingFlowController.luau';
files.CraftingSystem = 'src/server/Systems/CraftingSystem.luau';
// Loaded only by IndexControllerTests' GUI doubles.
files.IndexController = 'src/lobby/client/Controllers/IndexController.luau';
files.IndexLayout = 'src/lobby/client/UI/IndexLayout.luau';
// Loaded only by the Studio hook's offline scheduler fixture, never the generic service doubles.
for (const name of ['DayCycle', 'RaidDirector', 'StudioDebugHook']) {
  files[name] = `src/server/Systems/${name}.luau`;
}
let bundle = 'local sources = {}\n';
for (const [name, file] of Object.entries(files)) {
  let source = fs.readFileSync(file, 'utf8');
  if (name === 'CrashedProbeConfig' && probeOverride !== null) {
    const pattern = /^(\s*ENABLED = )(true|false),/m;
    if (!pattern.test(source)) throw Error('CrashedProbeConfig.ENABLED not found');
    source = source.replace(pattern, `$1${probeOverride === 'on'},`);
  }
  if (name === 'ExplorationPhase2Config' && sitesOverride !== null) {
    const pattern = /^(\s*SITES_ENABLED = )(true|false),/m;
    if (!pattern.test(source)) throw Error('ExplorationPhase2Config.SITES_ENABLED not found');
    source = source.replace(pattern, `$1${sitesOverride === 'on'},`);
  }
  if (source.includes(']====]')) throw Error('Conflicting delimiter');
  bundle += `sources["${name}"] = [====[${source}]====]\n`;
}
bundle += `
-- Offline rule harness: Roblox presentation types and RNG are doubles.
-- Native placement, assets, networking and rendering require Studio checks.
local host = getfenv()
local function node(name)
  return setmetatable({Name=name, Value=0, WaitForChild=function(_, child) return node(child) end}, {
    __index=function(_, key) return node(key) end,
  })
end
local values = {}
local function value(...)
  local args = {...}
  return setmetatable({X=args[1] or 0,Y=args[2] or 0,Z=args[3] or 0}, values)
end
values.__add=function(a,b) return value(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
values.__unm=function(a) return value(-a.X,-a.Y,-a.Z) end
values.__sub=function(a,b) return value(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
values.__mul=function(a,b) return if type(b)=="number" then value(a.X*b,a.Y*b,a.Z*b) else value() end
values.__div=function(a,b) return value(a.X/b,a.Y/b,a.Z/b) end
values.__eq=function(a,b) return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
values.__index=function(a,key)
  if key=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) end
  if key=="Unit" then return a / a.Magnitude end
  if key=="Dot" then return function(x,y) return x.X*y.X+x.Y*y.Y+x.Z*y.Z end end
  if key=="Cross" then return function(x,y) return value(x.Y*y.Z-x.Z*y.Y,x.Z*y.X-x.X*y.Z,x.X*y.Y-x.Y*y.X) end end
  return value
end
local constructor = {new=value,fromRGB=value,fromHSV=value,fromHex=value,fromOffset=value,fromScale=value,Angles=value,identity=value(),zero=value(),one=value(1,1,1)}
local function color(...) local v=value(...); v.__type="Color3"; v.R=v.X; v.G=v.Y; v.B=v.Z; return v end
local function rgb(r,g,b) local v=color(r,g,b); v.R=r/255; v.G=g/255; v.B=b/255; return v end
local function vector2(...) local v=value(...); v.__type="Vector2"; return v end
local vector2Constructor={new=vector2,zero=vector2()}
local colorConstructor={new=color,fromRGB=rgb,fromHSV=color,fromHex=color}
local armVector=setmetatable({new=function(...)
  local v=value(...); v.__type="Vector3"; return v
end},{__index=constructor})
armVector.zero=armVector.new()
armVector.one=armVector.new(1,1,1)
armVector.xAxis=armVector.new(1,0,0)
armVector.yAxis=armVector.new(0,1,0)
armVector.zAxis=armVector.new(0,0,1)
-- Rigid-transform double for arm rules only. The generic presentation stub above
-- deliberately cannot prove joint composition; these tests need real matrix math.
local frameMethods = {}
local frameMeta = {__index=frameMethods}
local function frame(px,py,pz,r00,r01,r02,r10,r11,r12,r20,r21,r22)
  return setmetatable({
    p=value(px,py,pz), r={r00 or 1,r01 or 0,r02 or 0,r10 or 0,r11 or 1,r12 or 0,r20 or 0,r21 or 0,r22 or 1},
    __type="CFrame",
  },frameMeta)
end
function frameMethods:VectorToWorldSpace(v)
  local r=self.r
  return value(r[1]*v.X+r[2]*v.Y+r[3]*v.Z,r[4]*v.X+r[5]*v.Y+r[6]*v.Z,r[7]*v.X+r[8]*v.Y+r[9]*v.Z)
end
function frameMethods:Inverse()
  local r=self.r
  local inverse=frame(0,0,0,r[1],r[4],r[7],r[2],r[5],r[8],r[3],r[6],r[9])
  inverse.p=inverse:VectorToWorldSpace(self.p)*-1
  return inverse
end
function frameMethods:ToObjectSpace(other) return self:Inverse()*other end
function frameMethods:GetComponents() return self.p.X,self.p.Y,self.p.Z,table.unpack(self.r) end
frameMeta.__index=function(self,key)
  if key=="Position" then return self.p end
  if key=="RightVector" then return value(self.r[1],self.r[4],self.r[7]) end
  if key=="UpVector" then return value(self.r[2],self.r[5],self.r[8]) end
  if key=="LookVector" then return value(-self.r[3],-self.r[6],-self.r[9]) end
  return frameMethods[key]
end
frameMeta.__eq=function(a,b)
  if a.p.X~=b.p.X or a.p.Y~=b.p.Y or a.p.Z~=b.p.Z then return false end
  for i=1,9 do if a.r[i]~=b.r[i] then return false end end
  return true
end
frameMeta.__mul=function(a,b)
  if getmetatable(b)~=frameMeta then return a.p+a:VectorToWorldSpace(b) end
  local p=a.p+a:VectorToWorldSpace(b.p)
  local r={}
  for row=0,2 do for col=1,3 do
    r[row*3+col]=a.r[row*3+1]*b.r[col]+a.r[row*3+2]*b.r[col+3]+a.r[row*3+3]*b.r[col+6]
  end end
  return frame(p.X,p.Y,p.Z,table.unpack(r))
end
local rigidFrame={}
function rigidFrame.new(x,y,z,...)
  if type(x)=="table" then return frame(x.X,x.Y,x.Z) end
  return frame(x or 0,y or 0,z or 0,...)
end
function rigidFrame.fromAxisAngle(axis,angle)
  local x,y,z=axis.X,axis.Y,axis.Z
  local c,s=math.cos(angle),math.sin(angle)
  local t=1-c
  return frame(0,0,0,t*x*x+c,t*x*y-s*z,t*x*z+s*y,t*x*y+s*z,t*y*y+c,t*y*z-s*x,t*x*z-s*y,t*y*z+s*x,t*z*z+c)
end
function rigidFrame.Angles(x,y,z)
  return rigidFrame.fromAxisAngle(value(1,0,0),x)*rigidFrame.fromAxisAngle(value(0,1,0),y)*rigidFrame.fromAxisAngle(value(0,0,1),z)
end
function rigidFrame.lookAt(position,target,up)
  local z=(position-target).Unit
  local x=(up or value(0,1,0)):Cross(z).Unit
  local y=z:Cross(x)
  return frame(position.X,position.Y,position.Z,x.X,y.X,z.X,x.Y,y.Y,z.Y,x.Z,y.Z,z.Z)
end
rigidFrame.identity=rigidFrame.new()
local randomDouble = {new=function(seed)
  local state = (seed or 731) % 2147483647
  local function nextUnit() state = (state * 48271) % 2147483647; return state / 2147483647 end
  return {NextNumber=function(_,a,b) return (a or 0)+nextUnit()*((b or 1)-(a or 0)) end,
    NextInteger=function(_,a,b) return a+math.floor(nextUnit()*(b-a+1)) end}
end}
local cache = {MapGenerationTypes={},POIAssetRegistry={}}
local function loadModule(ref)
  local name = if type(ref)=="string" then ref else ref.Name
  if cache[name]~=nil then return cache[name] end
  local chunk=assert(loadstring(assert(sources[name],name),name))
  setfenv(chunk,setmetatable({
    task={wait=function() end},script=node(name),require=loadModule,game={GetService=function(_,service) return node(service) end},
    Vector2=vector2Constructor,Vector3=armVector,CFrame=if name=="FabricatorArmRig" or name=="FabricatorArmRigTests" or name=="CrashedProbeLayout" or name=="CrashedProbeTests" or name=="POIPlaceholderLayout" or name=="ExplorationSitesTests" or name=="RaidCutsceneShotRules" or name=="RaidCutsceneShotRulesTests" or name=="RaidCutsceneRuntimeTests" or name=="RunIntroShotRules" or name=="RunIntroShotRulesTests" then rigidFrame else constructor,Color3=colorConstructor,UDim=constructor,UDim2=constructor,
    typeof=function(v) return if type(v)=="table" and rawget(v,"__type") then v.__type else host.typeof(v) end,
    NumberSequence=constructor,NumberSequenceKeypoint=constructor,ColorSequence=constructor,ColorSequenceKeypoint=constructor,
    NumberRange=constructor,Rect=constructor,Font=constructor,Enum=node("Enum"),Random=randomDouble,
  },{__index=host}))
  local result=chunk(); cache[name]=result; return result
end
local requested = {...}
for _, name in requested do
  local report=if name=="RaidCutsceneRuntimeTests" or name=="RaidPresentationRuntimeTests" or name=="IndexControllerTests" then loadModule(name).RunRuntime(sources) else loadModule(name).Run()
  print(name.." PASS",report.casesTested or "")
  if name == "FabricatorMenuCameraTests" then
    local runtimeReport=loadModule(name).RunRuntime(sources.CraftingFlowController)
    print("Fabricator menu camera lifecycle PASS",runtimeReport.casesTested)
  end
  if name == "StudioDebugCommandRulesTests" then
    local runtimeReport=loadModule(name).RunRuntime(sources)
    print("StudioDebugHook offline runtime PASS",runtimeReport.casesTested)
  end
  if name == "FabricatorArmRigTests" then
    local runtimeReport=loadModule(name).RunRuntime(sources)
    print("FabricatorArmController offline runtime PASS",runtimeReport.casesTested)
    local serverReport=loadModule(name).RunServer(sources.CraftingSystem)
    print("FabricatorArm server acceptance PASS",serverReport.casesTested)
  end
end
`;
fs.mkdirSync('tmp/expedition-integration', { recursive: true });
const file = path.join(root, 'tmp/expedition-integration/rules-bundle.luau');
fs.writeFileSync(file, bundle);
const tests = args;
if (!tests.length) tests.push('AnalyticsFunnelTests', 'AnalyticsLobbyTests', 'ShieldCollapseRulesTests', 'SapperRulesTests', 'SignalBeaconRulesTests', 'AirZoneRulesTests', 'MeteorShowerRulesTests', 'BlueprintRulesTests', 'TapeRulesTests', 'CrashedProbeTests', 'FieldItemRulesTests', 'RunModeRulesTests', 'EnemyHealthBarRulesTests', 'IndexRulesTests', 'IndexControllerTests', 'RaidPresentationRuntimeTests', 'RaidCutsceneRuntimeTests', 'RaidCutsceneTimelineTests', 'RaidCutsceneShotRulesTests', 'RaidLandingRulesTests', 'RunIntroTimelineTests', 'RunIntroCaptionTests', 'DayClockRulesTests', 'RunIntroShotRulesTests', 'RunIntroRequestTests', 'FabricatorMenuCameraTests', 'FabricatorMenuRulesTests', 'FabricatorArmRigTests', 'StudioDebugCommandRulesTests', 'RifleBatteryCraftingTests', 'ExpeditionIntegrationTests', 'CacheLootRulesTests', 'ScreenEdgeRulesTests', 'ExpeditionLootTests', 'POIExpansionTests', 'UpgradeCatalogTests', 'OutcropRulesTests', 'OutcropRewardTests', 'OutcropFoodTests', 'OutcropPlacementTests', 'OutcropManifestTests', 'POILODRulesTests', 'ShopRulesTests', 'ShopReceiptsTests', 'ShopPresentationTests', 'QuestRulesTests', 'QuestTrackingTests', 'DailyRewardRulesTests', 'DayOneLessonRulesTests', 'StarterOreRulesTests', 'SackInputRulesTests', 'PlayAgainRulesTests', 'FogOfWarRulesTests', 'GoalLadderRulesTests', 'RaidWarningRulesTests', 'GeneratorHealthRulesTests', 'HeldToolRulesTests', 'DayNightRulesTests', 'BurrowerRulesTests', 'ExplorationSitesTests', 'NestRulesTests', 'LavaTubeRulesTests', 'TutorialSkipRulesTests', 'DevPanelRulesTests', 'ReturnWaypointRulesTests', 'FlatGroundRulesTests', 'GroundQueryTests');
const result = spawnSync(path.join(root, 'tmp/class-integration/luau-cli/luau.exe'), [file, '-a', ...tests], { encoding: 'utf8' });
process.stdout.write(result.stdout || ''); process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
