import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

// Execute the whole production view/rules with the HUD harness engine doubles.
const sources = Object.fromEntries(Object.entries({
  HUDMotion: 'src/client/UI/HUD/HUDMotion.luau',
  HUDMotionProxy: 'src/client/UI/HUD/HUDMotionProxy.luau',
  HUDHints: 'src/client/UI/HUD/HUDHints.luau',
  HUDController: 'src/client/Controllers/HUDController.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  DropHintRules: 'src/shared/Modules/DropHintRules.luau',
  UpgradeCatalog: 'src/shared/Modules/UpgradeCatalog.luau',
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
const quote = (value) => `[====[${value}]====]`;
const foundation = fs.readFileSync('src/shared/UI/Foundation/FoundationApp.luau', 'utf8');
sources.FoundationDropHook = region(foundation, 'local function getDropHintInput(', 'local function useServerTime(')
  + '\nreturn useDropActionHint';
sources.FoundationDropProps = 'return ({' + region(foundation, '\t\tDropHint = e(DropActionHint, {', '\t\tAdaptiveGuidance =') + '}).DropHint';
const shared = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const prefixEnd = shared.indexOf('local localPlayer = Instance.new("Player")');
if (prefixEnd < 0) throw new Error('Missing shared HUD engine-double boundary');
const enumStart = shared.indexOf('local Enum: any =');
const enumEnd = shared.indexOf('local clockNow =', enumStart);
if (enumStart < 0 || enumEnd < 0) throw new Error('Missing shared enum-double boundary');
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
local Color3 = { fromRGB = function(r: number, g: number, b: number): any return { R = r / 255, G = g / 255, B = b / 255 } end }
` + shared.slice(enumEnd, prefixEnd);
prefix = prefix
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', [
    ...['CAMERA', 'LOADOUT', 'SACK', 'WORLD_ITEMS', 'GROUND_TOOLS', 'UPGRADES', 'OXYGEN']
      .map((name) => `GameConfig.${name} = ${configTable(name)}`),
    settingsConfigFixture(),
  ].join('\n'));
const output = path.resolve('tmp/hud/hints-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
const camera = fs.readFileSync('src/client/Controllers/CameraModeController.luau', 'utf8');
const interaction = fs.readFileSync('src/client/Controllers/InteractionController.luau', 'utf8');
const legacy = fs.readFileSync('tools/hud/hints-legacy-tests.luau', 'utf8')
  .replace('-- LOAD_CAMERA_POINTER', region(camera, 'local function isPointerPreferred(', 'local function prepareFirstPersonCamera('))
  .replace('-- LOAD_CAMERA_UPDATE', region(camera, 'local function updateButton(', 'local function updateToggleLayout('))
  .replace('-- LOAD_CAMERA_TOGGLE', region(camera, 'local function toggleCursorLock(', 'local function unbindCharacter('))
  .replace('-- LOAD_CAMERA_CREATE', region(camera, 'local function createTemporaryToggle(', 'function CameraModeController.SetCursorUnlocked('))
  .replace('-- LOAD_CAMERA_API', region(camera, 'function CameraModeController.SetCursorUnlocked(', 'function CameraModeController.SetCustomCursorVisible('))
  .replace('-- LOAD_CAMERA_BIND', region(camera, '\tContextActionService:BindAction(', '\n\tlocalPlayer.CharacterAdded'))
  .replace('-- LOAD_INTERACTION_PROMPTS', region(interaction, 'local function updateDesktopStorePrompt(', 'local function setHoveredWorldItem('));
const fixture = fs.readFileSync('tools/hud/hints-tests.luau', 'utf8').replace('-- LOAD_LEGACY_TESTS', legacy);
fs.writeFileSync(output, prefix + fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
