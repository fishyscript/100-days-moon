import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const read = (file) => fs.readFileSync(file, 'utf8');
const hudConfig = read('src/shared/Config/HUDConfig.luau');
const crewConfig = hudConfig.match(/\n\tCREWMATES = (table\.freeze\(\{[\s\S]*?\n\t\}\)),/);
assert(crewConfig, 'Missing production HUDConfig.CREWMATES');
const session = read('src/server/Systems/RunSessionSystem.luau');
const start = session.indexOf('local function restoreAliveSnapshot(');
const end = session.indexOf('\nlocal function restoreSnapshot(', start);
assert(start >= 0 && end > start, 'Missing production restoreAliveSnapshot boundary');
const sources = {
  PlayerLifeSystem: read('src/server/Systems/PlayerLifeSystem.luau'),
  RestoreAliveSnapshot: session.slice(start, end) + '\nreturn restoreAliveSnapshot',
};
const quote = (source) => `[====[${source}]====]`;
const fixture = read('tools/hud/crew-health-tests.luau')
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources)
    .map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'))
  .replace('-- LOAD_CREW_CONFIG', `local CrewConfig = ${crewConfig[1]}`);
const output = path.resolve('tmp/hud/crew-health-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
