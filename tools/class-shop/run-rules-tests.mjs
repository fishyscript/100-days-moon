import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const files = {
  ClassConfig: 'src/shared/Config/ClassConfig.luau',
  ClassRules: 'src/shared/Modules/ClassRules.luau',
  ClassRulesTests: 'src/server-shared/Tests/ClassRulesTests.luau',
  RunRouteRules: 'src/shared/Modules/RunRouteRules.luau',
  RunModeRules: 'src/shared/Modules/RunModeRules.luau',
  RunSessionRouting: 'src/server-shared/RunSessionRouting.luau',
  ClassRouteTests: 'src/server-shared/Tests/ClassRouteTests.luau',
  ClassStockRules: 'src/shared/Modules/ClassStockRules.luau',
  ClassStockRulesTests: 'src/server-shared/Tests/ClassStockRulesTests.luau',
  ProfileTemplate: 'src/server-shared/Data/ProfileTemplate.luau',
  // ProfileTemplate's Shop table comes from the real (pure) shop rules.
  ShopConfig: 'src/shared/Config/ShopConfig.luau',
  ShopRules: 'src/shared/Modules/ShopRules.luau',
  QuestConfig: 'src/shared/Config/QuestConfig.luau',
  QuestRules: 'src/shared/Modules/QuestRules.luau',
  DailyRewardConfig: 'src/shared/Config/DailyRewardConfig.luau',
  DailyRewardRules: 'src/shared/Modules/DailyRewardRules.luau',
  UtcDay: 'src/shared/Modules/UtcDay.luau',
  ExpeditionClassRules: 'src/shared/Modules/ExpeditionClassRules.luau',
  ExpeditionClassTests: 'src/server-shared/Tests/ExpeditionClassTests.luau',
  ExpeditionClassState: 'src/server/Modules/ExpeditionClassState.luau',
  ExpeditionClassStateTests: 'src/server-shared/Tests/ExpeditionClassStateTests.luau',
};
let bundle = 'local sources = {}\n';
for (const [name, relative] of Object.entries(files)) {
  const source = fs.readFileSync(path.join(root, relative), 'utf8');
  if (source.includes(']====]')) throw Error('Source conflicts with bundle delimiter');
  bundle += `sources["${name}"] = [====[${source}]====]\n`;
}
const foundationSource = fs.readFileSync('src/shared/Config/FoundationConfig.luau', 'utf8');
const routeConfig = foundationSource.match(/\tRUN_SESSION = (\{[\s\S]*?\n\t\}),/)[1];
const settingsConfig = foundationSource.match(/\tSETTINGS = (table\.freeze\(\{[\s\S]*?\n\t\}\)),/)[1];
const gameConfigSource = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
const maxPartySize = gameConfigSource.match(/MAX_PARTY_SIZE = (\d+)/)[1];
// RunRouteRules needs RunModeRules, which reads the production RUN and INFINITE_MODE tables.
const configTable = (name) => gameConfigSource.match(new RegExp(`\\n\\t${name} = (\\{[\\s\\S]*?\\n\\t\\}),`))[1];
// ProfileTemplate needs only the index shape; IndexRulesTests covers the real rules.
bundle += `sources.IndexRules = [====[return { CreateEmpty=function() return {Revision=0, Entries={}} end }]====]\n`;
bundle += `sources.GameConfig = [====[return { CLASSES=require("ClassConfig"), LOBBY_QUEUE={MAX_PARTY_SIZE=${maxPartySize}}, RUN=${configTable('RUN')}, INFINITE_MODE=${configTable('INFINITE_MODE')}, FOUNDATION={RUN_SESSION=${routeConfig}, SETTINGS=${settingsConfig}} }]====]\n`;
bundle += `
local replicated = {Shared={Config={ClassConfig="ClassConfig",GameConfig="GameConfig",ShopConfig="ShopConfig",QuestConfig="QuestConfig",DailyRewardConfig="DailyRewardConfig"},Modules={ShopRules="ShopRules",QuestRules="QuestRules",DailyRewardRules="DailyRewardRules",UtcDay="UtcDay",ClassStockRules="ClassStockRules",ClassRules="ClassRules",RunRouteRules="RunRouteRules",RunModeRules="RunModeRules",ExpeditionClassRules="ExpeditionClassRules",IndexRules="IndexRules"}}}
local guidSequence = 0
local services = {
  ReplicatedStorage=replicated,
  ServerScriptService={Server={Data={ProfileTemplate="ProfileTemplate"},Modules={ExpeditionClassState="ExpeditionClassState"}}},
  RunService={IsStudio=function() return true end},
  MemoryStoreService={GetHashMap=function() return {} end},
  TeleportService={},
  HttpService={GenerateGUID=function() guidSequence += 1; return "class-test-guid-"..guidSequence end},
}
local host = getfenv()
local cache = {}
local function loadModule(name)
  if cache[name] ~= nil then return cache[name] end
  local chunk = assert(loadstring(assert(sources[name], name), name))
  setfenv(chunk, setmetatable({
    game={GetService=function(_, service) return assert(services[service], service) end},
    script={Parent={Parent={RunSessionRouting="RunSessionRouting"}}},
    Instance={new=function(kind)
      assert(kind=="BindableEvent", kind)
      local callbacks = {}
      return {Event={Connect=function(_,callback) table.insert(callbacks,callback); return {Disconnect=function() end} end},
        Fire=function(_,...) for _, callback in callbacks do callback(...) end end}
    end},
    require=loadModule,
    -- Value stubs for configs that carry UI values (DailyRewardConfig).
    UDim2={fromScale=function(...) return {...} end, new=function(...) return {...} end},
    Color3={fromRGB=function(...) return {...} end, new=function(...) return {...} end},
    Enum=setmetatable({}, {__index=function(_, group) return setmetatable({}, {__index=function(_, item) return group.."."..item end}) end}),
  }, {__index=host}))
  local result = chunk()
  cache[name] = result
  return result
end
local failures = 0
for _, name in {"ClassStockRulesTests", "ClassRulesTests"} do
 local ok, report = pcall(function() return loadModule(name).Run() end)
 if ok then print(name, "PASS", report.casesTested) else failures += 1; print(name, "FAIL", report) end
end
local routeReport = loadModule("ClassRouteTests").Run()
print("ClassRouteTests PASS", routeReport.casesTested, "cases (existing Studio routing adapter)")
local expeditionReport = loadModule("ExpeditionClassTests").Run()
print("ExpeditionClassTests PASS", expeditionReport.casesTested, "cases")
local stateReport = loadModule("ExpeditionClassStateTests").Run()
print("ExpeditionClassStateTests PASS", stateReport.casesTested, "cases (Player/Humanoid doubles)")
if failures > 0 then error("Rule suite failures: "..failures) end
`;
const bundlePath = path.join(root, 'tmp/class-integration/rules-test-bundle.luau');
fs.mkdirSync(path.dirname(bundlePath), { recursive: true });
fs.writeFileSync(bundlePath, bundle);
const result = spawnSync(process.env.LUAU_BIN || path.join(root, 'tmp/class-integration/luau-cli/luau.exe'), [bundlePath], { encoding: 'utf8' });
fs.writeFileSync(path.join(root, 'tmp/class-integration/rules-tests.txt'), `${result.stdout ?? ''}${result.stderr ?? ''}`);
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exit(result.status ?? 1);
