import fs from 'node:fs';
import path from 'node:path';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

const files = {
  HUDAimMarker: 'src/client/UI/HUD/HUDAimMarker.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
};
for (const file of Object.values(files)) assert(fs.existsSync(file), `Missing aim marker source: ${file}`);
const sources = Object.fromEntries(Object.entries(files).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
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

// The visor controller must drive the marker rather than drawing its own glyph and labels.
const visor = fs.readFileSync('src/client/Controllers/HelmetVisorHUDController.luau', 'utf8');
assert(visor.includes('HUDAimMarker.Mount(proxyInstance'), 'Visor must mount the aim marker on the proxy');
assert(!/"MoonReticle"|"InteractionTargetIndicator"|"MiningReadyRing"/.test(visor), 'Retired reticle pieces must stay gone');
const overlay = fs.readFileSync('src/client/UI/ItemInfoOverlay.luau', 'utf8');
assert(!/ReticleArm|FIELD DATA|Moon\.Shell/.test(overlay), 'Info card must not use the old Mission Control style');

const shared = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const boundary = shared.indexOf('local localPlayer = Instance.new("Player")');
assert(boundary > 0);
const prefix = shared.slice(0, boundary)
  // The marker waits on a tween's Completed with :Once, which the shared signal double lacks.
  .replace('\tfunction signal:Count(): number', [
    '\tfunction signal:Once(callback: (...any) -> ()): any',
    '\t\tlocal connection: any',
    '\t\tconnection = self:Connect(function(...: any): ()',
    '\t\t\tconnection:Disconnect()',
    '\t\t\tcallback(...)',
    '\t\tend)',
    '\t\treturn connection',
    '\tend',
    '\tfunction signal:Count(): number',
  ].join('\n'))
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = [====[${source}]====]`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', `GameConfig.LOADOUT = ${configTable('LOADOUT')}\n${settingsConfigFixture()}`);
const fixture = fs.readFileSync('tools/hud/aim-marker-tests.luau', 'utf8')
  .replaceAll('HUD_REDUCED_MOTION_ATTRIBUTE', '"ReducedHudMotion"');
const output = path.resolve('tmp/hud/aim-marker-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) throw result.error;
assert.equal(result.status, 0, 'Aim marker behavior tests failed');
console.log('PASS aim marker wiring: visor mounts the marker, retired reticle and Mission Control info card stay gone');
