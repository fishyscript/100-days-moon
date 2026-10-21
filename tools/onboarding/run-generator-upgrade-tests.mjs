import fs from 'node:fs';
import { spawnSync } from 'node:child_process';

const read = path => fs.readFileSync(path, 'utf8').replaceAll('\r\n', '\n');
const server = read('src/server/Systems/ShieldGenerator.luau');
const client = read('src/client/Controllers/CampConstructionController.luau');
const config = read('src/shared/Config/GameConfig.luau');
const section = (source, start, end) => {
  const a = source.indexOf(start), b = source.indexOf(end, a);
  if (a < 0 || b < 0) throw Error(`Missing source boundary ${a < 0 ? start : end}`);
  return source.slice(a, b);
};
// Slices from `start` through the end of the `last` function. It stops at the next top-level
// `local function`, so renaming or moving that neighbour can't break the slice.
const functionsThrough = (source, start, last) => {
  const a = source.indexOf(start), l = source.indexOf(last, a);
  if (a < 0 || l < 0) throw Error(`Missing source boundary ${a < 0 ? start : last}`);
  const b = source.indexOf('\nlocal function ', l + last.length);
  if (b < 0) throw Error(`No top-level local function follows ${last}`);
  return source.slice(a, b);
};
const resizeConfig = section(config, '\t\t\tSHIELD_RESIZE_TWEEN = {', '\n\t\t},');
const duration = Number(resizeConfig.match(/DURATION_SECONDS = ([\d.]+)/)[1]);
const startupRatio = Number(resizeConfig.match(/STARTUP_SCALE_RATIO = ([\d.]+)/)?.[1] ?? 1);
const lua = `--!strict
local checks = 0
local function expect(ok, message) checks += 1; assert(ok, message) end
local function compile(source, env)
 local chunk = assert(loadstring(source))
 setfenv(chunk, setmetatable(env, {__index=getfenv()}))
 return chunk()
end
local clock = 100
local published = {}
local workspace = {GetServerTimeNow=function() return clock end, GetAttribute=function(_,name) return published[name] end}
local construction = {GENERATOR_STARTED_AT_ATTRIBUTE='GeneratorBuildStartedAt', MACHINES_STARTED_AT_ATTRIBUTE='CampMachinesBuildStartedAt', DURATION_SECONDS=2.4}
local visualConfig = {RUNTIME_MODEL_NAME='Generator', LEVEL_ATTRIBUTE_NAME='GeneratorLevel'}
local function model()
 local m={Parent={},attributes={},destroyed=false}
 function m:SetAttribute(k,v) self.attributes[k]=v end
 function m:GetAttribute(k) return self.attributes[k] end
 function m:PivotTo(_) end
 function m:Destroy() self.destroyed=true; self.Parent=nil end
 return m
end
local env={activeGeneratorVisual=nil,activeGeneratorVisualLevel=0,generatorVisualPivot={},VISUAL_CONFIG=visualConfig,
 CONSTRUCTION_CONFIG=construction, GameConfig={RUN_OPENING={CONSTRUCTION=construction}}, Workspace=workspace,
 generatorVisualTemplates={},configureRuntimeGeneratorVisual=function() end,updateFuelIntakeTransform=function() end,
 getGeneratorMarker=function() return {Parent={}} end}
for level=1,5 do env.generatorVisualTemplates[level]={Clone=model} end
local apply=compile([====[${section(server, 'local function applyGeneratorLevelVisual(', '\nlocal function getShieldCenter(')}
return applyGeneratorLevelVisual]====],env)
apply(1)
expect(env.activeGeneratorVisual.attributes.GeneratorBuildStartedAt==nil,'Initial visual must use the opening build schedule')
local first=env.activeGeneratorVisual
clock=110; apply(2)
expect(env.activeGeneratorVisual.attributes.GeneratorBuildStartedAt==110,'Upgrade must publish its own build timestamp before parenting')
expect(first.destroyed,'Previous generator visual must be removed')
local second=env.activeGeneratorVisual
clock=111; apply(2)
expect(env.activeGeneratorVisual==second and second.attributes.GeneratorBuildStartedAt==110,'Fuel updates must not replay construction')
for level=3,5 do clock+=5; apply(level); expect(env.activeGeneratorVisual.attributes.GeneratorBuildStartedAt==clock,'Every later level must build') end
expect(next(published)==nil,'Upgrade must not republish opening camera or collision schedules')

local rules=compile([====[${read('src/shared/Modules/CampConstructionRules.luau')} ]====],{
 game={GetService=function() return {Shared={Config={GameConfig={}}}} end},require=function() return {RUN_OPENING={CONSTRUCTION=construction}} end})
local motion=false
local clientEnv={Workspace=workspace,CONFIG=construction,completedStarts={},Rules=rules,player={GetAttribute=function() return motion end}}
local getStart,getStage=compile([====[${functionsThrough(client, 'local function getStartedAt(', 'local function getStage(')}
return getStartedAt,getStage]====],clientEnv)
published.GeneratorBuildStartedAt=10
published.CampMachinesBuildStartedAt=20
local upgrade=model(); upgrade:SetAttribute('GeneratorBuildStartedAt',clock)
expect(getStart(upgrade,'Generator')==clock,'Generator root timestamp must override the completed opening')
expect(getStage(upgrade,'Generator')=='Building','Fresh upgrade must animate')
local intake=model()
expect(getStage(intake,'Generator')=='Visible','Fuel intake must remain available during upgrades')
expect(getStart(model(),'Machines')==20,'Machine construction must keep its separate schedule')
clock+=1
expect(getStage(upgrade,'Generator')=='Building','Another generator root must not complete this upgrade')
motion=true
expect(getStage(upgrade,'Generator')=='Visible','Reduced motion must reveal the final generator immediately')
motion=false
expect(getStage(upgrade,'Generator')=='Visible','Turning motion back on must not replay a completed build')
local late=model(); late:SetAttribute('GeneratorBuildStartedAt',clock-10)
expect(getStage(late,'Generator')=='Visible','Late arrivals must see a completed generator')

expect(${duration} >= 2,'Shield expansion must be long enough to read clearly')
expect(${startupRatio} > 0 and ${startupRatio} < 1,'First activation needs a smaller visible starting scale')
local jobs={}
local now=0
local resizeEnv={shieldScaleTweenRevision=0,Workspace={},getShieldCenter=function() return 0 end,
 CFrame={new=function() return 1 end},TweenService={GetValue=function(_,alpha) return alpha end},
 SHIELD_RESIZE_TWEEN={DURATION_SECONDS=${duration},UPDATE_INTERVAL_SECONDS=0.1,EASING_STYLE={},EASING_DIRECTION={}},
 os={clock=function() return now end},task={spawn=function(callback) table.insert(jobs,coroutine.create(callback)) end,wait=function() coroutine.yield() end}}
local resize=compile([====[${section(server, 'local function resizeShieldVisual(', '\nlocal function applyReplicatedState(')}
return resizeShieldVisual]====],resizeEnv)
local shield={scale=1,alive=true,history={}}
function shield:GetPivot() return {Rotation=1} end
function shield:PivotTo(_) end
function shield:GetScale() return self.scale end
function shield:ScaleTo(value) self.scale=value; table.insert(self.history,value) end
function shield:IsDescendantOf(_) return self.alive end
local function step(time)
 now=time
 for _,job in jobs do if coroutine.status(job)~='dead' then assert(coroutine.resume(job)) end end
end
resize(shield,2,true)
step(0); expect(shield.scale==1,'Upgrade must begin at the current shield scale')
step(${duration}/2); expect(shield.scale>1 and shield.scale<2,'Shield must have intermediate expansion sizes')
step(${duration}); expect(shield.scale==2,'Shield must finish at the exact target')
now=10; resize(shield,3,true); step(10); step(10+${duration}/2)
local interrupted=shield.scale
resize(shield,4,true); step(now)
expect(shield.scale==interrupted,'Rapid upgrades must continue from the displayed size')
step(now+${duration}); expect(shield.scale==4,'A stale expansion must not overwrite the newer target')
resize(shield,1,true,0.05); step(now)
expect(shield.scale==0.05,'First activation must grow from its configured small scale')
step(now+${duration}); expect(shield.scale==1,'First activation must finish at full size')
resize(shield,5,false); expect(shield.scale==5,'Initial inactive setup must snap without an extra animation')
print('PASS',checks,'generator upgrade presentation checks')
`;
fs.mkdirSync('tmp/generator-upgrade', { recursive: true });
fs.writeFileSync('tmp/generator-upgrade/tests.luau', lua);
const result = spawnSync('tmp/class-integration/luau-cli/luau.exe', ['tmp/generator-upgrade/tests.luau'], { encoding: 'utf8' });
process.stdout.write(result.stdout || ''); process.stderr.write(result.stderr || ''); process.exitCode = result.status ?? 1;
