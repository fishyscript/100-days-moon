import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

// RescueUIController's white HUD prompt (Figma Rescue/Prompt, approved 2026-11-15) on the
// shared HUD engine doubles. Run from the repo root: node tools/hud/run-rescue-prompt-tests.mjs
const files = {
  RescueUIController: 'src/client/Controllers/RescueUIController.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
};
for (const file of Object.values(files)) assert(fs.existsSync(file), `Missing rescue prompt source: ${file}`);
const sources = Object.fromEntries(Object.entries(files).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
assert(!/MoonPresentation|MoonUIConfig|Moon\.Shell/.test(sources.RescueUIController), 'Rescue prompt must not use the old blue Moon shell');

const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
function configTable(name) {
  const start = gameConfig.indexOf(`\t${name} = {`);
  assert(start >= 0, `Missing config ${name}`);
  const open = gameConfig.indexOf('{', start);
  let depth = 0;
  for (let index = open; index < gameConfig.length; index++) {
    if (gameConfig[index] === '{') depth++;
    if (gameConfig[index] === '}' && --depth === 0) return gameConfig.slice(open, index + 1);
  }
  throw new Error(`Unclosed ${name}`);
}
const dialFill = gameConfig.match(/\n\t+DIAL_FILL = ("rbxassetid:\/\/\d+")/);
assert(dialFill, 'Missing GameConfig.HUD.LUNAR_STYLE.ASSETS.DIAL_FILL');

const shared = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const boundary = shared.indexOf('local localPlayer = Instance.new("Player")');
assert(boundary > 0);
const prefix = shared.slice(0, boundary)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = [====[${source}]====]`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', [
    `GameConfig.LOADOUT = ${configTable('LOADOUT')}`,
    settingsConfigFixture(),
    `GameConfig.HUD = { LUNAR_STYLE = { ASSETS = { DIAL_FILL = ${dialFill[1]} } } }`,
  ].join('\n'));
const fixture = fs.readFileSync('tools/hud/rescue-prompt-tests.luau', 'utf8');
const output = path.resolve('tmp/hud/rescue-prompt-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) throw result.error;
assert.equal(result.status, 0, 'Rescue prompt behavior tests failed');
