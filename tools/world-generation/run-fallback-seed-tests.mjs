import fs from 'node:fs';
import os from 'node:os';
import { spawnSync } from 'node:child_process';

// Builds and validates every RECOVERY.FALLBACK_SEEDS seed at party sizes 1 and 6 in the shipping
// GROUND_MODE, through the offline manifest sweep (manifest-sweep.mjs: the real builder and
// validator with engine doubles, so these are representative worlds, not the ones Studio builds).
// A fallback seed that fails can't rescue a failed start (docs/systems/MapGenerationSystem.md).
// Usage: node tools/world-generation/run-fallback-seed-tests.mjs [--ground flat|terrain] [--jobs N]
const config = fs.readFileSync('src/shared/Config/MapGenerationConfig.luau', 'utf8');
const match = config.match(/FALLBACK_SEEDS = \{([^}]*)\}/);
if (!match) throw new Error('RECOVERY.FALLBACK_SEEDS not found in MapGenerationConfig');
const seeds = match[1].split(',').map((value) => value.trim()).filter(Boolean).map(Number);
if (seeds.length === 0 || seeds.some((seed) => !Number.isInteger(seed))) {
  throw new Error(`FALLBACK_SEEDS did not parse: ${match[1]}`);
}
const args = process.argv.slice(2);
const option = (name) => {
  const index = args.indexOf(`--${name}`);
  return index >= 0 ? args[index + 1] : null;
};
const jobs = option('jobs') ?? String(Math.max(1, Math.min(seeds.length * 2, os.cpus().length - 2)));
const sweepArgs = ['tools/world-generation/manifest-sweep.mjs', '--seed-list', seeds.join(','), '--party', '1,6', '--jobs', jobs];
const ground = option('ground');
if (ground !== null) sweepArgs.push('--ground', ground);
const mode = ground ?? (config.match(/^local GROUND_MODE: [^=]+= "(\w+)"/m) ?? [])[1] ?? 'shipping';
console.log(`Fallback seeds ${seeds.join(', ')} in ${mode} mode, party sizes 1 and 6`);
const result = spawnSync(process.execPath, sweepArgs, { encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 });
const lines = (result.stdout || '').split('\n').filter((line) => line.startsWith('seed '));
for (const line of lines) console.log(line);
process.stderr.write(result.stderr || '');
const failed = lines.filter((line) => !/: ok /.test(line));
if (result.status !== 0 || failed.length > 0 || lines.length !== seeds.length * 2) {
  console.log(`Fallback seed builds FAIL: ${failed.length} failed, ${lines.length} of ${seeds.length * 2} reported`);
  process.exitCode = 1;
} else {
  console.log(`Fallback seed builds PASS: ${lines.length} builds`);
}
