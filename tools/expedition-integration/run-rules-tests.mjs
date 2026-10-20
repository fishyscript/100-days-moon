import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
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
files.RaidCadenceRules = 'src/server/Modules/RaidCadenceRules.luau';
files.POIContentValidator = 'src/server/Modules/POIContentValidator.luau';
files.OutcropRewardTransaction = 'src/server/Modules/OutcropRewardTransaction.luau';
files.OutcropManifestValidator = 'src/server/Modules/OutcropManifestValidator.luau';
files.OutcropManifestBuilder = 'src/server/Modules/OutcropManifestBuilder.luau';
// Loaded only by the Studio hook's offline scheduler fixture, never the generic service doubles.
for (const name of ['DayCycle', 'RaidDirector', 'StudioDebugHook']) {
  files[name] = `src/server/Systems/${name}.luau`;
}
let bundle = 'local sources = {}\n';
for (const [name, file] of Object.entries(files)) {
  const source = fs.readFileSync(file, 'utf8');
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
values.__sub=function(a,b) return value(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
values.__mul=function(a,b) return if type(b)=="number" then value(a.X*b,a.Y*b,a.Z*b) else value() end
values.__div=function(a,b) return value(a.X/b,a.Y/b,a.Z/b) end
values.__index=function(a,key)
  if key=="Magnitude" then return math.sqrt(a.X^2+a.Y^2+a.Z^2) end
  if key=="Unit" then return a / a.Magnitude end
  if key=="Dot" then return function(x,y) return x.X*y.X+x.Y*y.Y+x.Z*y.Z end end
  if key=="Cross" then return function(x,y) return value(x.Y*y.Z-x.Z*y.Y,x.Z*y.X-x.X*y.Z,x.X*y.Y-x.Y*y.X) end end
  return value
end
local constructor = {new=value,fromRGB=value,fromHSV=value,fromHex=value,fromOffset=value,fromScale=value,Angles=value,identity=value(),zero=value(),one=value(1,1,1)}
local function color(...) local v=value(...); v.__type="Color3"; return v end
local function vector2(...) local v=value(...); v.__type="Vector2"; return v end
local vector2Constructor={new=vector2,zero=vector2()}
local colorConstructor={new=color,fromRGB=color,fromHSV=color,fromHex=color}
local randomDouble = {new=function(seed)
  local state = seed % 2147483647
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
    Vector2=vector2Constructor,Vector3=constructor,CFrame=constructor,Color3=colorConstructor,UDim=constructor,UDim2=constructor,
    typeof=function(v) return if type(v)=="table" and rawget(v,"__type") then v.__type else host.typeof(v) end,
    NumberSequence=constructor,NumberSequenceKeypoint=constructor,ColorSequence=constructor,ColorSequenceKeypoint=constructor,
    NumberRange=constructor,Rect=constructor,Font=constructor,Enum=node("Enum"),Random=randomDouble,
  },{__index=host}))
  local result=chunk(); cache[name]=result; return result
end
local requested = {...}
for _, name in requested do
  local report=loadModule(name).Run()
  print(name.." PASS",report.casesTested or "")
  if name == "StudioDebugCommandRulesTests" then
    local runtimeReport=loadModule(name).RunRuntime(sources)
    print("StudioDebugHook offline runtime PASS",runtimeReport.casesTested)
  end
end
`;
fs.mkdirSync('tmp/expedition-integration', { recursive: true });
const file = path.join(root, 'tmp/expedition-integration/rules-bundle.luau');
fs.writeFileSync(file, bundle);
const tests = process.argv.slice(2);
if (!tests.length) tests.push('StudioDebugCommandRulesTests', 'RifleBatteryCraftingTests', 'ExpeditionIntegrationTests', 'ExpeditionLootTests', 'POIExpansionTests', 'UpgradeCatalogTests', 'OutcropRulesTests', 'OutcropRewardTests', 'OutcropFoodTests', 'OutcropPlacementTests', 'OutcropManifestTests', 'POILODRulesTests');
const result = spawnSync(path.join(root, 'tmp/class-integration/luau-cli/luau.exe'), [file, '-a', ...tests], { encoding: 'utf8' });
process.stdout.write(result.stdout || ''); process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
