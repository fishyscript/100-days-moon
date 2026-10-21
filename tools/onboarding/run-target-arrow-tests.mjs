import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import targetArrowFixture from './target-arrow-fixture.mjs';

const sources = {};
for (const directory of ['src/shared/Config', 'src/shared/Modules']) {
  for (const file of fs.readdirSync(directory)) {
    if (file.endsWith('.luau')) sources[file.slice(0, -5)] = fs.readFileSync(`${directory}/${file}`, 'utf8');
  }
}
sources.AdaptiveGuidance = process.argv.includes('--baseline')
  ? spawnSync('git', ['show', 'HEAD:src/shared/UI/Foundation/AdaptiveGuidance.luau'], { encoding: 'utf8' }).stdout
  : fs.readFileSync('src/shared/UI/Foundation/AdaptiveGuidance.luau', 'utf8');
let bundle = 'local sources = {}\n';
for (const [name, source] of Object.entries(sources)) bundle += `sources["${name}"] = [====[${source}]====]\n`;
bundle += targetArrowFixture;
fs.mkdirSync('tmp/onboarding-guidance', { recursive: true });
const output = path.resolve('tmp/onboarding-guidance/arrow-tests.luau');
fs.writeFileSync(output, bundle);
const result = spawnSync(process.env.LUAU_EXECUTABLE ?? path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
