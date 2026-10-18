import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

export function runAudioTests() {
  const read = (file) => fs.readFileSync(file, 'utf8');
  const config = read('src/shared/Config/HUDConfig.luau');
  const audio = config.match(/\tAUDIO = table\.freeze\(\{[\s\S]*?\n\t\}\),/);
  assert(audio, 'HUDConfig must define AUDIO routing names');
  const sources = {
    HUDConfig: `return {\n${audio[0]}\n}`,
    AudioMixer: read('src/shared/Modules/AudioMixer.luau'),
  };
  const fixture = read('tools/hud/settings-audio-tests.luau').replace('-- LOAD_PRODUCTION_SOURCES',
    Object.entries(sources).map(([name, source]) => `sources.${name} = [====[${source}]====]`).join('\n'));
  const output = path.resolve('tmp/hud/settings-audio-tests.luau');
  fs.mkdirSync(path.dirname(output), { recursive: true });
  fs.writeFileSync(output, fixture);
  const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
  process.stdout.write(result.stdout ?? '');
  process.stderr.write(result.stderr ?? '');
  if (result.error) throw result.error;
  assert.equal(result.status, 0, 'Production AudioMixer behavior tests must pass');
  const count = result.stdout.match(/PASS (\d+) audio settings assertions/);
  assert(count, 'Audio fixture must report its assertions');
  return Number(count[1]);
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) runAudioTests();
