import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const read = (file) => fs.readFileSync(file, 'utf8');
function region(source, first, last) {
  const start = source.indexOf(first);
  const end = source.indexOf(last, start + first.length);
  assert(start >= 0 && end > start, `Missing production region ${first}`);
  return source.slice(start, end);
}
const hudConfig = read('src/shared/Config/HUDConfig.luau');
const network = read('src/shared/Modules/FoundationNetwork.luau');
// The Base Marker setting syncs from the attribute ReturnWaypointController reads; only its name is needed.
const waypointAttribute = read('src/shared/Config/ReturnWaypointConfig.luau').match(/ENABLED_ATTRIBUTE_NAME = ("[^"]+")/);
assert(waypointAttribute, 'Missing ReturnWaypointConfig.ENABLED_ATTRIBUTE_NAME');
const sources = {
  ReturnWaypointAttribute: `return ${waypointAttribute[1]}`,
  FoundationConfig: read('src/shared/Config/FoundationConfig.luau'),
  HUDConfig: 'local GameConfig = { FOUNDATION = require("FoundationConfig") }\nreturn {\n'
    + region(hudConfig, '\tSETTINGS = table.freeze({', '\tNAMES = table.freeze({') + '\n}',
  SettingsAction: region(network, 'local SettingsAction =', '\nlocal TutorialStatus =') + '\nreturn SettingsAction',
  PlayerSettingsClient: read('src/shared/Modules/PlayerSettingsClient.luau'),
};
const foundation = read('src/shared/UI/Foundation/FoundationUIClient.luau');
for (const call of [
  'local settingsBinding = PlayerSettingsClient.Start(localPlayer)',
  'settingsBinding.ApplySnapshot(data)',
  'settingsBinding.RequestSync()',
  'settingsBinding.SetReducedHudMotion(enabled)',
  'settingsBinding.Destroy()',
]) assert(foundation.includes(call), `Foundation lifecycle is missing ${call}`);
for (const [file, place] of [
  ['src/client/Controllers/FoundationUIController.luau', 'Game'],
  ['src/lobby/client/Controllers/FoundationUIController.luau', 'Lobby'],
]) assert(read(file).includes(`FoundationUIClient.Mount("${place}", script)`), `${place} mounts shared settings initialization`);
const quote = (source) => `[====[${source}]====]`;
const fixture = read('tools/hud/settings-client-tests.luau').replace('-- LOAD_PRODUCTION_SOURCES',
  Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'));
const output = path.resolve('tmp/hud/settings-client-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
