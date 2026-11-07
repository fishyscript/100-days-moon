// Offline tests for the lobby leaderboard rules (docs/specs/lobby-leaderboards.md).
// Bundles the real config, rules and tests for the Luau CLI with a small require shim.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const sources = {
  LeaderboardConfig: 'src/shared/Config/LeaderboardConfig.luau',
  LeaderboardRules: 'src/server-shared/Data/LeaderboardRules.luau',
  LeaderboardRulesTests: 'src/server-shared/Tests/LeaderboardRulesTests.luau',
};
let text = 'local sources = {}\n';
for (const [name, file] of Object.entries(sources)) {
  const source = fs.readFileSync(path.join(root, file), 'utf8');
  if (source.includes(']====]')) throw new Error('Long string delimiter collision');
  text += `sources.${name} = [====[${source}]====]\n`;
}
text += `
local host = getfenv()
local cache = {}
-- Any indexing chain ending in a module name requires that module.
local function ref(name)
  return setmetatable({ _name = name }, { __index = function(_, key) return ref(key) end })
end
local load
load = function(reference)
  local name = type(reference) == "string" and reference or reference._name
  if cache[name] ~= nil then return cache[name] end
  local chunk = assert(loadstring(assert(sources[name], "Missing module " .. tostring(name)), "@" .. name))
  setfenv(chunk, setmetatable({
    require = load,
    script = ref(name),
    game = { GetService = function() return ref("Service") end },
    Color3 = { fromRGB = function(...) return { ... } end },
    Enum = ref("Enum"),
  }, { __index = host }))
  cache[name] = chunk()
  return cache[name]
end
local result = load("LeaderboardRulesTests").Run()
print("LeaderboardRulesTests passed " .. result.casesTested .. " checks")
`;
const outDir = path.join(root, 'tmp/leaderboards');
fs.mkdirSync(outDir, { recursive: true });
const bundle = path.join(outDir, 'leaderboard-rules-bundle.luau');
fs.writeFileSync(bundle, text);
const luau = process.env.LUAU_BIN || path.join(root, 'tmp/class-integration/luau-cli/luau.exe');
const result = spawnSync(luau, [bundle], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exit(result.status ?? 1);
