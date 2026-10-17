import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Executes the real startup orchestration with injected engine dependencies.
// Terrain, asset geometry and published servers still require Roblox validation.
const sources = {
  MapGenerationSystem: 'src/server/Systems/MapGenerationSystem.luau',
  SeedUtil: 'src/shared/Modules/SeedUtil.luau',
  MapGenerationConfig: 'src/shared/Config/MapGenerationConfig.luau',
};
let bundle = 'local sources = {}\n';
for (const [name, file] of Object.entries(sources)) {
  const source = fs.readFileSync(file, 'utf8');
  if (source.includes(']====]')) throw new Error('Conflicting delimiter');
  bundle += `sources["${name}"] = [====[${source}]====]\n`;
}
const loading = fs.readFileSync('src/loading/init.client.luau', 'utf8').replaceAll('\r\n', '\n');
const readiness = loading.split('\t\tlocal startedAt = os.clock()\n')[1]?.split('\n\tend)\nend\n')[0];
const failsafe = loading.split('task.delay(BOOTSTRAP_FAILSAFE_SECONDS, function()\n')[1]?.split('\nend)')[0];
if (!readiness || !failsafe) throw new Error('Loading lifecycle test boundaries changed');
bundle += `sources.LoadingReadiness = [====[local startedAt = os.clock()\n${readiness}]====]\n`;
bundle += `sources.LoadingFailsafe = [====[${failsafe}]====]\n`;
bundle += fs.readFileSync('tools/world-generation/recovery-tests.luau', 'utf8');
fs.mkdirSync('tmp/world-generation', { recursive: true });
const file = path.resolve('tmp/world-generation/recovery-tests.luau');
fs.writeFileSync(file, bundle);
const executable = process.env.LUAU_BIN || path.resolve('tmp/class-integration/luau-cli/luau.exe');
const result = spawnSync(executable, [file], { encoding: 'utf8' });
if (result.error) throw result.error;
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
