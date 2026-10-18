import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

// Execute the complete view and controller against the existing HUD engine doubles.
const files = {
  HUDMotion: 'src/client/UI/HUD/HUDMotion.luau',
  HUDMotionProxy: 'src/client/UI/HUD/HUDMotionProxy.luau',
  HUDCrewmates: 'src/client/UI/HUD/HUDCrewmates.luau',
  HUDController: 'src/client/Controllers/HUDController.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  RunOpeningPresentationRules: 'src/shared/Modules/RunOpeningPresentationRules.luau',
};
for (const file of Object.values(files)) {
  if (!fs.existsSync(file)) throw new Error(`Missing crew implementation: ${file}`);
}
const sources = Object.fromEntries(Object.entries(files).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
const start = gameConfig.indexOf('\n\tLOADOUT = {');
if (start < 0) throw new Error('Missing production GameConfig.LOADOUT');
const open = gameConfig.indexOf('{', start);
let depth = 0;
let loadout;
for (let index = open; index < gameConfig.length; index++) {
  if (gameConfig[index] === '{') depth++;
  if (gameConfig[index] === '}' && --depth === 0) {
    loadout = gameConfig.slice(open, index + 1);
    break;
  }
}
if (!loadout) throw new Error('Unclosed production GameConfig.LOADOUT');
const shared = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const boundary = shared.indexOf('local localPlayer = Instance.new("Player")');
if (boundary < 0) throw new Error('Missing shared HUD fixture boundary');
const quote = (value) => `[====[${value}]====]`;
const prefix = shared.slice(0, boundary)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', `GameConfig.LOADOUT = ${loadout}\n${settingsConfigFixture()}`);
const output = path.resolve('tmp/hud/crewmates-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + fs.readFileSync('tools/hud/crewmates-tests.luau', 'utf8'));
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
