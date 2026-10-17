import fs from 'node:fs';
import {spawnSync} from 'node:child_process';

// Execute actual vendor methods with deterministic scheduler and data-store doubles.
// A stalled API probe leaves is_ready=false; explicit Mock must remain usable.
const source = fs.readFileSync('src/server-shared/Vendor/ProfileStore.luau', 'utf8');
function extract(name) {
  const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const match = source.match(new RegExp(`^(?:local )?function ${escaped}\\(`, 'm'));
  if (!match) throw Error(`Missing production function ${name}`);
  const tail = source.slice(match.index);
  const end = tail.search(/^end\r?$/m);
  if (end < 0) throw Error(`Missing end for ${name}`);
  return tail.slice(0, end + 3);
}
const functions = [
  'ReadMockFlag', 'WaitForStoreReady', 'ProfileStore.New',
  'ProfileStore:StartSessionAsync', 'ProfileStore:MessageAsync',
  'ProfileStore:GetAsync', 'ProfileStore:RemoveAsync',
  'ProfileVersionQuery.New', 'ProfileVersionQuery:NextAsync', 'ProfileStore:VersionQuery',
];
const fixture = fs.readFileSync('tools/bug-reports/profile-mock-readiness-fixture.luau', 'utf8');
const output = 'tmp/loading-profile-20261010/profile-mock-readiness-tests.luau';
fs.mkdirSync('tmp/loading-profile-20261010', {recursive:true});
fs.writeFileSync(output, fixture.replace('-- PRODUCTION_METHODS', functions.map(extract).join('\n\n')));
const result = spawnSync('tmp/class-integration/luau-cli/luau.exe', [output], {encoding:'utf8'});
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
process.exitCode = result.status ?? 1;
