import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

const files = {
  HUDResults: 'src/client/UI/HUD/HUDResults.luau',
  RunRecapStore: 'src/shared/UI/Foundation/RunRecapStore.luau',
  HUDMotion: 'src/client/UI/HUD/HUDMotion.luau',
  HUDMotionProxy: 'src/client/UI/HUD/HUDMotionProxy.luau',
  HUDController: 'src/client/Controllers/HUDController.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  UIFeedbackConfig: 'src/shared/Config/UIFeedbackConfig.luau',
  RunOpeningPresentationRules: 'src/shared/Modules/RunOpeningPresentationRules.luau',
};
for (const file of Object.values(files)) assert(fs.existsSync(file), `Missing results implementation: ${file}`);
const sources = Object.fromEntries(Object.entries(files).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const foundation = fs.readFileSync('src/shared/UI/Foundation/FoundationUIClient.luau', 'utf8');
function region(source, first, last) {
  const begin = source.indexOf(first), end = source.indexOf(last, begin + first.length);
  assert(begin >= 0 && end > begin, `Missing source region ${first}`);
  return source.slice(begin, end);
}
sources.revisionCheck = region(foundation, 'local function revisionIsCurrentOrNewer(', 'local function removePacketListener(');
sources.recapListener = region(foundation, '\tlisten(Packets.RunRecapSnapshot,', '\n\tlisten(Packets.PendingRunRecapSnapshot,');
assert.equal((foundation.match(/listen\(Packets.RunRecapSnapshot/g) || []).length, 1);
assert(!foundation.includes('RunRecapReady.send'), 'Foundation must delegate ready to store');
const app = fs.readFileSync('src/shared/UI/Foundation/FoundationApp.luau', 'utf8');
assert(!app.includes('local function RunRecap(') && !app.includes('e(RunRecap,'), 'Retire game React recap');
assert(app.includes('local recapVisible =') && app.includes('or recapVisible'), 'Keep recap blockers');
assert(app.includes('AbandonConfirm = e(ConfirmSheet'), 'Preserve lobby abandon confirmation');
assert(app.includes('e(MoonViews.PendingRecap,'), 'Preserve lobby pending renderer');
for (const [file, pattern] of [
  ['src/client/Controllers/SurvivalHUDController.luau', /ShowResult|expectFrame\(gameHUD, "ResultOverlay"\)/],
  ['src/client/UI/VisualSystem.luau', /ShowResult|MoonRuntime\.Result|resultTextSize/],
]) assert(!pattern.test(fs.readFileSync(file, 'utf8')), `Retired result coupling in ${file}`);
const network = fs.readFileSync('src/shared/Modules/FoundationNetwork.luau', 'utf8');
const enums = ['RunRecapState', 'RunResult'].map(name => {
  const match = network.match(new RegExp(`local ${name} = table.freeze\\((\\{[^}]+\\})\\)`));
  assert(match, `Missing ${name}`);
  return `FoundationNetwork.${name} = ${match[1]}`;
}).join('\n');
const shared = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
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
// GENERATOR.HEALTH: the results card reads the Generator Destroyed loss reason.
const generatorHealth = gameConfig.slice(gameConfig.indexOf('\tGENERATOR = {')).match(/\n\t\tHEALTH = (\{[\s\S]*?\n\t\t\}),/)?.[1];
if (!generatorHealth) throw new Error('Missing GENERATOR.HEALTH');
// SETTLEMENT.PLAY_AGAIN: the results card's Play Again (Same Team) button.
const foundationConfig = fs.readFileSync('src/shared/Config/FoundationConfig.luau', 'utf8');
const playAgain = foundationConfig.match(/\n\t\tPLAY_AGAIN = (\{[\s\S]*?\n\t\t\}),/)?.[1];
if (!playAgain) throw new Error('Missing SETTLEMENT.PLAY_AGAIN');
const boundary = shared.indexOf('local localPlayer = Instance.new("Player")');
assert(boundary > 0);
const prefix = shared.slice(0, boundary)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = [====[${source}]====]`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', `GameConfig.LOADOUT = ${configTable('LOADOUT')}\nGameConfig.GENERATOR = GameConfig.GENERATOR or {}\nGameConfig.GENERATOR.HEALTH = ${generatorHealth}\nGameConfig.FOUNDATION = GameConfig.FOUNDATION or {}\nGameConfig.FOUNDATION.SETTLEMENT = { PLAY_AGAIN = ${playAgain} }\n${settingsConfigFixture()}`);
const fixture = fs.readFileSync('tools/hud/results-tests.luau', 'utf8').replace('-- NETWORK_ENUMS', enums);
const output = path.resolve('tmp/hud/results-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) throw result.error;
assert.equal(result.status, 0, 'Production results behavior tests failed');
console.log('PASS results single packet owner, retired game presentation, retained recap blockers and lobby contracts');
