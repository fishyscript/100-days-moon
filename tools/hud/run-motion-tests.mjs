import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

const files = {
  HUDMotion: 'src/client/UI/HUD/HUDMotion.luau',
  HUDMotionProxy: 'src/client/UI/HUD/HUDMotionProxy.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  HUDController: 'src/client/Controllers/HUDController.luau',
  RunOpeningPresentationRules: 'src/shared/Modules/RunOpeningPresentationRules.luau',
};
const sources = Object.fromEntries(Object.entries(files).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const config = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
function table(name) {
  const start = config.indexOf(`\t${name} = {`);
  assert(start >= 0, `Missing config ${name}`);
  const open = config.indexOf('{', start);
  let depth = 0;
  for (let index = open; index < config.length; index++) {
    if (config[index] === '{') depth++;
    if (config[index] === '}' && --depth === 0) return config.slice(open, index + 1);
  }
  throw new Error(`Unclosed ${name}`);
}
const harness = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const boundary = harness.indexOf('local localPlayer = Instance.new("Player")');
assert(boundary > 0);
const prefix = harness.slice(0, boundary)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = [====[${source}]====]`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', `GameConfig.LOADOUT = ${table('LOADOUT')}\n${settingsConfigFixture()}`);
const output = path.resolve('tmp/hud/motion-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + fs.readFileSync('tools/hud/motion-tests.luau', 'utf8'));
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) throw result.error;
assert.equal(result.status, 0, 'Production motion behavior tests failed');

for (const file of [files.HUDMotion, ...fs.readdirSync('src/client/UI/HUD').filter(name => name.endsWith('.luau')).map(name => `src/client/UI/HUD/${name}`)]) {
  const source = fs.readFileSync(file, 'utf8');
  assert(source.startsWith('--!strict'), `${file} must stay strict`);
  assert(!/RunService|RenderStepped|Heartbeat|while\s+true\s+do/.test(source), `${file} cannot drive motion on a frame loop`);
}
console.log('PASS HUD motion event-only / strict source contracts');

// These production-view suites include motion-specific clock assertions: padlock
// digit order/cleanup, eviction during arrival, and the complete interaction paths.
for (const runner of ['run-day-tests', 'run-notification-tests', 'run-hotbar-tests', 'run-vitals-tests', 'run-hints-tests', 'run-panels-tests', 'run-crewmates-tests']) {
  const view = spawnSync(process.execPath, [`tools/hud/${runner}.mjs`], { encoding: 'utf8' });
  process.stdout.write(view.stdout || '');
  process.stderr.write(view.stderr || '');
  if (view.error) throw view.error;
  assert.equal(view.status, 0, `Motion integration failed: ${runner}`);
}
console.log('PASS HUD motion view integration');
