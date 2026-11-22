import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Execute production modules; only Roblox services/instances are doubled.
const sources = Object.fromEntries(Object.entries({
  HUDMotion: 'src/client/UI/HUD/HUDMotion.luau',
  HUDMotionProxy: 'src/client/UI/HUD/HUDMotionProxy.luau',
  HUDPanels: 'src/client/UI/HUD/HUDPanels.luau',
  HUDController: 'src/client/Controllers/HUDController.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  UIFeedbackConfig: 'src/shared/Config/UIFeedbackConfig.luau',
  PlayerSettingsClient: 'src/shared/Modules/PlayerSettingsClient.luau',
  TutorialSkipClient: 'src/shared/Modules/TutorialSkipClient.luau',
  TutorialSkipRules: 'src/shared/Modules/TutorialSkipRules.luau',
  FoundationConfig: 'src/shared/Config/FoundationConfig.luau',
  RunOpeningPresentationRules: 'src/shared/Modules/RunOpeningPresentationRules.luau',
}).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
function configTable(name) {
  const start = gameConfig.indexOf(`\n\t${name} = {`);
  if (start < 0) throw new Error(`Missing GameConfig.${name}`);
  const open = gameConfig.indexOf('{', start);
  let depth = 0;
  for (let index = open; index < gameConfig.length; index++) {
    if (gameConfig[index] === '{') depth++;
    if (gameConfig[index] === '}' && --depth === 0) return gameConfig.slice(open, index + 1);
  }
  throw new Error(`Unclosed GameConfig.${name}`);
}
function region(source, first, last) {
  const start = source.indexOf(first);
  const end = source.indexOf(last, start + first.length);
  if (start < 0 || end < 0) throw new Error(`Missing production region ${first}`);
  return source.slice(start, end);
}
const foundation = fs.readFileSync('src/shared/UI/Foundation/FoundationApp.luau', 'utf8');
// The old Field Manual was deleted; the guide panel replaces it.
if (foundation.includes('FieldManual')) throw new Error('Old Field Manual returned to FoundationApp');
const quote = (value) => `[====[${value}]====]`;
const shared = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const prefixEnd = shared.indexOf('local localPlayer = Instance.new("Player")');
const enumStart = shared.indexOf('local Enum: any =');
const enumEnd = shared.indexOf('local clockNow =', enumStart);
if (prefixEnd < 0 || enumStart < 0 || enumEnd < 0) throw new Error('Missing shared HUD engine-double boundary');
let prefix = shared.slice(0, enumStart) + String.raw`
local Enum: any = setmetatable({}, {
  __index = function(self: any, categoryName: string): any
    local category = setmetatable({}, {
      __index = function(owner: any, name: string): any
        local item = setmetatable({ Name = name, Value = 1 }, { __tostring = function(): string return categoryName .. "." .. name end })
        rawset(owner, name, item)
        return item
      end,
    })
    rawset(self, categoryName, category)
    return category
  end,
})
local Vector3 = { new = function(x: number, y: number, z: number): any return { X = x, Y = y, Z = z } end, zero = {} }
local Color3 = { new = function(r: number, g: number, b: number): any return { R = r, G = g, B = b } end, fromRGB = function(r: number, g: number, b: number): any return { R = r / 255, G = g / 255, B = b / 255 } end }
` + shared.slice(enumEnd, prefixEnd);
prefix = prefix
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', ['CAMERA', 'LOADOUT', 'SACK', 'WORLD_ITEMS', 'GROUND_TOOLS', 'UPGRADES', 'OXYGEN']
    .map((name) => `GameConfig.${name} = ${configTable(name)}`).join('\n'));
const output = path.resolve('tmp/hud/panels-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + fs.readFileSync('tools/hud/panels-tests.luau', 'utf8'));
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
