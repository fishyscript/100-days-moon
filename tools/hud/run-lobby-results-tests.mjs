import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

// The lobby run results card (docs/systems/LobbyResults.md): production view, controller,
// store and configs, run against the shared HUD engine doubles.
const files = {
  LobbyResultsView: 'src/lobby/client/UI/LobbyResultsView.luau',
  LobbyResultsController: 'src/lobby/client/Controllers/LobbyResultsController.luau',
  PendingRecapStore: 'src/shared/UI/Foundation/PendingRecapStore.luau',
  LobbyResultsConfig: 'src/shared/Config/LobbyResultsConfig.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  IndexConfig: 'src/shared/Config/IndexConfig.luau',
};
for (const file of Object.values(files)) assert(fs.existsSync(file), `Missing lobby results implementation: ${file}`);
const sources = Object.fromEntries(Object.entries(files).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const foundation = fs.readFileSync('src/shared/UI/Foundation/FoundationUIClient.luau', 'utf8');
function region(source, first, last) {
  const begin = source.indexOf(first), end = source.indexOf(last, begin + first.length);
  assert(begin >= 0 && end > begin, `Missing source region ${first}`);
  return source.slice(begin, end);
}
sources.revisionCheck = region(foundation, 'local function revisionIsCurrentOrNewer(', 'local function removePacketListener(');
sources.pendingListener = region(foundation, '\tlisten(Packets.PendingRunRecapSnapshot,', '\n\tlisten(Packets.RejoinSnapshot,');
assert(!foundation.includes('onPendingRecapCommand'), 'The store, not a React prop, sends the acknowledgement');
assert(foundation.includes('PendingRecapStore.Reset()'), 'Unmount clears the lobby recap store');

// The old blue recap is gone; the lobby keeps hiding the rejoin card while a recap shows.
const app = fs.readFileSync('src/shared/UI/Foundation/FoundationApp.luau', 'utf8');
assert(!/MoonViews|PendingRunRecap\(|onPendingRecapCommand/.test(app), 'Retire the React lobby recap');
assert(app.includes('local pendingRecapVisible =') && app.includes('not pendingRecapVisible'), 'Keep the rejoin blocker');
for (const file of ['src/shared/UI/Foundation/MoonViews.luau', 'src/shared/UI/Foundation/useRecapReveal.luau']) {
  assert(!fs.existsSync(file), `Retired recap renderer still present: ${file}`);
}

const network = fs.readFileSync('src/shared/Modules/FoundationNetwork.luau', 'utf8');
const enums = ['PendingRunRecapState', 'PendingRunRecapCommandAction', 'RunResult'].map(name => {
  const match = network.match(new RegExp(`local ${name} = table.freeze\\((\\{[^}]+\\})\\)`));
  assert(match, `Missing ${name}`);
  return `FoundationNetwork.${name} = ${match[1]}`;
}).join('\n');
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
const winDay = gameConfig.match(/\n\t\tTOTAL_DAYS_TO_WIN = (\d+),/);
assert(winDay, 'Missing GameConfig.RUN.TOTAL_DAYS_TO_WIN');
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
const shared = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const boundary = shared.indexOf('local localPlayer = Instance.new("Player")');
assert(boundary > 0);
const prefix = shared.slice(0, boundary)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = [====[${source}]====]`).join('\n'))
  .replace(
    '-- LOAD_PRODUCTION_LOADOUT',
    `GameConfig.LOADOUT = ${configTable('LOADOUT')}\n${settingsConfigFixture()}\nGameConfig.RUN.TOTAL_DAYS_TO_WIN = ${winDay[1]}`,
  );
const fixture = fs.readFileSync('tools/hud/lobby-results-tests.luau', 'utf8').replace('-- NETWORK_ENUMS', enums);
const output = path.resolve('tmp/hud/lobby-results-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) throw result.error;
assert.equal(result.status, 0, 'Production lobby results behavior tests failed');
console.log('PASS lobby results source contracts: store-owned acknowledgement, retired React recap, rejoin blocker');
