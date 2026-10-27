import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

const read = (file) => fs.readFileSync(file, 'utf8');
const quote = (source) => `[====[${source}]====]`;
const files = {
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  UIFeedbackConfig: 'src/shared/Config/UIFeedbackConfig.luau',
  TitleCase: 'src/shared/Modules/TitleCase.luau',
  TouchActionPresentation: 'src/shared/UI/TouchActionPresentation.luau',
  MobileActionButton: 'src/client/UI/MobileActionButton.luau',
  HUDNotificationSources: 'src/shared/UI/HUDNotificationSources.luau',
  SprintController: 'src/client/Controllers/SprintController.luau',
  TouchJumpController: 'src/client/Controllers/TouchJumpController.luau',
};
assert.ok(fs.existsSync(files.TouchActionPresentation), 'Touch action presentation rules must exist');
const config = read('src/shared/Config/GameConfig.luau');
function configTable(name) {
  const start = config.indexOf(`\n\t${name} = {`);
  assert.ok(start >= 0, `Missing GameConfig.${name}`);
  const open = config.indexOf('{', start);
  let depth = 0;
  for (let i = open; i < config.length; i++) {
    if (config[i] === '{') depth++;
    if (config[i] === '}' && --depth === 0) return config.slice(open, i + 1);
  }
  throw new Error(`Unclosed GameConfig.${name}`);
}
const shared = read('tools/hud/hotbar-tests.luau');
const boundary = shared.indexOf('local localPlayer = Instance.new("Player")');
assert.ok(boundary >= 0, 'Missing shared HUD engine-double boundary');
const prefix = shared.slice(0, boundary)
  .replace('local clockNow = 0', `
local Vector3 = { new = function(x: number, y: number, z: number): any return { X = x, Y = y, Z = z } end }
local Color3 = {
  new = function(r: number, g: number, b: number): any return { R = r, G = g, B = b } end,
  fromRGB = function(r: number, g: number, b: number): any return { R = r / 255, G = g / 255, B = b / 255 } end,
}
local Font = { new = function(...: any): any return {} end }
local clockNow = 0`)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(files)
    .filter(([, file]) => fs.existsSync(file))
    .map(([name, file]) => `sources.${name} = ${quote(read(file))}`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', [
    ...['HUD', 'LOADOUT', 'MOBILE_ACTION_BUTTONS'].map((name) => `GameConfig.${name} = ${configTable(name)}`),
    settingsConfigFixture(),
  ].join('\n'));
const output = path.resolve('tmp/hud/touch-buttons-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
const jumpFixture = 'tools/hud/touch-jump-tests.luau';
fs.writeFileSync(output, prefix + read('tools/hud/touch-buttons-tests.luau')
  + (fs.existsSync(jumpFixture) ? `\ndo\n${read(jumpFixture)}\nend\n` : ''));
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
