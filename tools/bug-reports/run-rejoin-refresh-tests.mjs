import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const systemFile = process.argv[2] || 'src/lobby/server/Systems/RejoinSystem.luau';
const source = fs.readFileSync(systemFile, 'utf8');
if (source.includes(']====]')) throw Error('Conflicting source delimiter');
const bundle = `local sources = {}\nsources["RejoinSystem"] = [====[${source}]====]\n`
  + fs.readFileSync('tools/bug-reports/rejoin-refresh-tests.luau', 'utf8');
fs.mkdirSync('tmp/discord-bugfixes/lobby', { recursive: true });
const file = path.join(root, 'tmp/discord-bugfixes/lobby/rejoin-refresh-fixture.luau');
fs.writeFileSync(file, bundle);
const result = spawnSync(path.join(root, 'tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
