import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

// Exercise complete production modules against the HUD harness's engine doubles.
const sources = Object.fromEntries(Object.entries({
  HUDDay: 'src/client/UI/HUD/HUDDay.luau',
  HUDMotion: 'src/client/UI/HUD/HUDMotion.luau',
  HUDMotionProxy: 'src/client/UI/HUD/HUDMotionProxy.luau',
  HUDController: 'src/client/Controllers/HUDController.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  RunOpeningPresentationRules: 'src/shared/Modules/RunOpeningPresentationRules.luau',
}).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
function configTable(name) {
  const start = gameConfig.indexOf(`\t${name} = {`);
  if (start < 0) throw new Error(`Missing GameConfig.${name}`);
  const open = gameConfig.indexOf('{', start);
  let depth = 0;
  for (let index = open; index < gameConfig.length; index++) {
    if (gameConfig[index] === '{') depth++;
    if (gameConfig[index] === '}' && --depth === 0) return gameConfig.slice(open, index + 1);
  }
  throw new Error(`Unclosed GameConfig.${name}`);
}
const quote = (value) => `[====[${value}]====]`;
const hotbarFixture = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const prefixEnd = hotbarFixture.indexOf('local localPlayer = Instance.new("Player")');
if (prefixEnd < 0) throw new Error('Missing hotbar engine-double fixture boundary');
const prefix = hotbarFixture.slice(0, prefixEnd)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', [
    ...['LOADOUT', 'RUN', 'INFINITE_MODE', 'ONBOARDING_PRESENTATION'].map((name) => `GameConfig.${name} = ${configTable(name)}`),
    `GameConfig.RUN_OPENING.ATTRIBUTES = ${configTable('RUN_OPENING').match(/ATTRIBUTES\s*=\s*(\{[^}]*\})/)?.[1] ?? (() => { throw new Error('Missing opening attributes'); })()}`,
    settingsConfigFixture(),
  ].join('\n'));
const fixture = fs.readFileSync('tools/hud/day-tests.luau', 'utf8');
const output = path.resolve('tmp/hud/day-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) process.stderr.write(`${result.error.message}\n`);
if (result.status !== 0) {
  process.exitCode = result.status ?? 1;
} else {
  // Includes disabled legacy transition completion publication and raid ordering.
  const legacy = spawnSync(process.execPath, ['tools/onboarding/run-day-order-tests.mjs'], { encoding: 'utf8' });
  process.stdout.write(legacy.stdout || '');
  process.stderr.write(legacy.stderr || '');
  if (legacy.error) process.stderr.write(`${legacy.error.message}\n`);
  process.exitCode = legacy.status ?? 1;
}
