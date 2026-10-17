import fs from "node:fs";
import path from "node:path";
import { spawnSync } from "node:child_process";

const root = process.cwd();
const config = fs.readFileSync("src/shared/Config/GameConfig.luau", "utf8");
const opening = config.slice(config.indexOf("\tRUN_OPENING = {"));
const raids = config.slice(config.indexOf("\tRAIDS = {"));
const field = (source, name) => {
  const match = source.match(new RegExp(`\\b${name} = ([^,\\r\\n]+),`));
  if (!match) throw new Error(`Missing config field ${name}`);
  return `${name}=${match[1]}`;
};
const phases = opening.match(/^\t\tPHASES = (\{[\s\S]*?\n\t\t\}),/m)[1];
const states = raids.match(/^\t\tSTATES = (\{[\s\S]*?\n\t\t\}),/m)[1];
const notices = ["EMERGENCY_WEAPON_GRANTED", "EMERGENCY_WEAPON_EXPIRING", "RECOVERY_COMPLETE"].map(name => field(opening, name)).join(",");
const raidCopy = ["ENEMY_LEFT_SINGULAR_TEXT", "ENEMY_LEFT_PLURAL_TEXT", "DEFEND_OBJECTIVE_TEXT", "RAID_SURVIVED_TEXT"].map(name => field(raids, name)).join(",");
const files = {
  RunOpeningPresentationRules: "src/shared/Modules/RunOpeningPresentationRules.luau",
  RunOpeningPresentationRulesTests: "src/server/Tests/RunOpeningPresentationRulesTests.luau",
  OpeningLessonRules: "src/shared/Modules/OpeningLessonRules.luau",
  OpeningLessonRulesTests: "src/server/Tests/OpeningLessonRulesTests.luau",
};
let bundle = "local sources = {}\n";
for (const [name, file] of Object.entries(files)) bundle += `sources["${name}"] = [====[${fs.readFileSync(file, "utf8")}]====]\n`;
bundle += `
local config = {
 RUN_OPENING={PHASES=${phases},NOTICES={${notices}}},
 ONBOARDING_PRESENTATION={${field(config, "DAY_COUNTER_DELAY_SECONDS")}},
 RAIDS={STATES=${states},PRESENTATION={${raidCopy}}},
}
local host = getfenv()
local cache = {GameConfig=config}
local modules = {}
for name in sources do modules[name] = name end
local replicated = {Shared={Config={GameConfig="GameConfig"},Modules=modules}}
local function loadModule(name)
 if cache[name] ~= nil then return cache[name] end
 local chunk = assert(loadstring(assert(sources[name]),name))
 setfenv(chunk,setmetatable({game={GetService=function(_,service) assert(service=="ReplicatedStorage"); return replicated end},require=loadModule},{__index=host}))
 cache[name]=chunk()
 return cache[name]
end
loadModule("RunOpeningPresentationRulesTests").Run()
loadModule("OpeningLessonRulesTests").Run()
`;
const directory = path.join(root, "tmp/onboarding-overhaul-20261009");
fs.mkdirSync(directory, {recursive:true});
const output = path.join(directory, "presentation-tests.luau");
fs.writeFileSync(output, bundle);
const executable = process.env.LUAU_EXECUTABLE ?? path.join(root, "tmp/class-integration/luau-cli/luau.exe");
const result = spawnSync(executable, [output], {encoding:"utf8"});
process.stdout.write(result.stdout ?? "");
process.stderr.write(result.stderr ?? "");
if (result.error) throw result.error;
process.exit(result.status ?? 1);
