// Infinite-mode food resupply in the production ConsumableSpawner
// (docs/specs/infinite-mode.md), against doubles with a fake clock.
//
//   node tools/bug-reports/run-consumable-resupply-tests.mjs
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const source = fs.readFileSync('src/server/Systems/ConsumableSpawner.luau', 'utf8');
if (source.includes(']====]')) throw new Error('Long string delimiter collision');
const bundle = `local source = [====[${source}]====]\n` + fs.readFileSync('tools/bug-reports/consumable-resupply-tests.luau', 'utf8');
fs.mkdirSync('tmp/infinite-mode', { recursive: true });
const file = path.join(root, 'tmp/infinite-mode/consumable-resupply-tests.luau');
fs.writeFileSync(file, bundle);
const result = spawnSync(path.join(root, 'tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
