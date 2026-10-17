import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Run the same pure mouse-restore cases used by the Studio lobby flow suite.
const root = process.cwd();
function extractFunction(file, name) {
  const source = fs.readFileSync(path.join(root, file), 'utf8');
  const start = source.indexOf(`function ${name}(`);
  if (start < 0) throw new Error(`Missing regression-test function: ${name}`);
  const end = source.indexOf('\nend', start);
  if (end < 0) throw new Error(`Missing function end: ${name}`);
  return source.slice(start, end + '\nend'.length);
}
const helper = extractFunction('src/lobby/client/Controllers/ClassMenuController.luau', 'Controller.GetRestoredMouseState');
const tests = extractFunction('src/lobby/client/Tests/ClassMenuFlowTests.luau', 'Tests.TestMouseRestore');
const bundle = path.join(root, 'tmp/class-integration/class-menu-mouse-tests.luau');
fs.mkdirSync(path.dirname(bundle), { recursive: true });
fs.writeFileSync(bundle, `local Enum = { MouseBehavior = { Default = "Default", LockCurrentPosition = "LockCurrentPosition", LockCenter = "LockCenter" } }
local Controller = {}
local Tests = {}
${helper}
${tests}
print("PASS class menu mouse restore: " .. Tests.TestMouseRestore(Controller) .. " cases")
`);
const result = spawnSync(process.env.LUAU_BIN || path.join(root, 'tmp/class-integration/luau-cli/luau.exe'), [bundle], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
if (result.status !== 0) process.exit(result.status ?? 1);

// This boundary runner exits the process, so run the pure menu cases first.
process.argv[2] = 'controller';
await import('./run-profile-tests.mjs');
