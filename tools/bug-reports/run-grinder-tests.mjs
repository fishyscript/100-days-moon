import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

let bundle = 'local sources = {}\n';
for (const [name, file] of Object.entries({
  Intake: 'src/shared/Modules/GrinderIntakeRules.luau',
  Placement: 'src/server/Modules/WorldItemPlacementRules.luau',
  Tests: 'src/server/Tests/GrinderIntakeRulesTests.luau',
})) {
  const source = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : 'return {}';
  bundle += `sources.${name} = [====[${source}]====]\n`;
}
const baseline = process.argv.includes('--baseline');
const readSystem = name => fs.readFileSync(`${baseline ? 'tmp/discord-bugfixes/baseline/' : ''}src/server/Systems/${name}.luau`, 'utf8');
const sack = readSystem('SackSystem');
const drop = sack.slice(sack.indexOf('function SackSystem.DropLast'), sack.indexOf('\n-- Server-only, non-yielding delivery.'));
const grinder = readSystem('GrinderSystem');
const extract = (start, end) => grinder.slice(grinder.indexOf(start), grinder.indexOf(end));
bundle += `sources.SackDrop = [====[${drop}\nreturn SackSystem]====]\n`;
const feed = sack.indexOf('local function feedGenerator(') < 0 ? 'return nil' : `${sack.slice(sack.indexOf('local function feedGenerator('), sack.indexOf('\nfunction SackSystem.DropLast'))}\nreturn feedGenerator`;
bundle += `sources.SackFeed = [====[${feed}]====]\n`;
const restoreStart = sack.indexOf('local function restoreStoredItem(');
const restore = `${sack.slice(restoreStart, sack.indexOf('\n-- Fuel dropped while facing the generator', restoreStart))}\nreturn restoreStoredItem`;
bundle += `sources.SackRestore = [====[${restore}]====]\n`;
bundle += `sources.Claim = [====[${extract('local function tryClaimItem', 'local function runProcess')}\nreturn { claim=tryClaimItem, finish=finishProcess }]====]\n`;
bundle += `sources.PowerLoss = [====[${extract('local function releaseProcess', 'local function tryClaimItem')}\nreturn stopForPowerLoss]====]\n`;
bundle += `sources.DragCapture = [====[${extract('local function onDragPositionChanged', 'local function onGrinderTouched')}\nreturn onDragPositionChanged]====]\n`;
bundle += `sources.Release = [====[${extract('local function onItemReleased', 'local function onDragPositionChanged')}\nreturn onItemReleased]====]\n`;
bundle += `sources.Scan = [====[${extract('local function scanTouchingWorldItems', '-- Read-only capture box.')}\nreturn scanTouchingWorldItems]====]\n`;
const world = fs.readFileSync('src/server/Systems/WorldItemSystem.luau', 'utf8');
const resolver = world.slice(world.indexOf('function WorldItemSystem.ResolveDropPosition'), world.indexOf('local function setServerNetworkOwner'));
bundle += `sources.DropResolver = [====[${resolver}\nreturn WorldItemSystem.ResolveDropPosition]====]\n`;
const storedSpawn = world.slice(world.indexOf('function WorldItemSystem.SpawnStoredItem('), world.indexOf('function WorldItemSystem.ConnectDragPositionChanged('));
bundle += `sources.StoredSpawn = [====[${storedSpawn}\nreturn WorldItemSystem.SpawnStoredItem]====]\n`;
const modelOffset = world.slice(world.indexOf('function WorldItemSystem.ResolveModelDropOffset('), world.indexOf('local function setServerNetworkOwner'));
bundle += `sources.ModelOffset = [====[${modelOffset}\nreturn WorldItemSystem.ResolveModelDropOffset]====]\n`;
const readRestoreSystem = name => process.argv.includes('--restore-baseline')
  ? fs.readFileSync(`tmp/discord-bugfixes/baseline/src/server/Systems/${name}.luau`, 'utf8')
  : readSystem(name);
const enemySystem = readRestoreSystem('EnemySystem');
const corpseRestore = enemySystem.slice(enemySystem.indexOf('local function restoreStoredCorpse('), enemySystem.indexOf('registerCorpse = function('));
bundle += `sources.CorpseRestore = [====[${corpseRestore}\nreturn restoreStoredCorpse]====]\n`;
const rescueSystem = readRestoreSystem('RescueSystem');
const astronautRestore = rescueSystem.slice(rescueSystem.indexOf('local function restoreStoredAstronaut('), rescueSystem.indexOf('local function isLineOfSightClear('));
bundle += `sources.AstronautRestore = [====[${astronautRestore}\nreturn restoreStoredAstronaut]====]\n`;
const queryStart = grinder.indexOf('local function configureDecorativeQueries');
const querySetup = queryStart < 0 ? 'return function() end' : `${grinder.slice(queryStart, grinder.indexOf('local function resolveAuthoredInstances', queryStart))}\nreturn configureDecorativeQueries`;
bundle += `sources.QuerySetup = [====[${querySetup}]====]\n`;
bundle += fs.readFileSync('tools/bug-reports/grinder-tests.luau', 'utf8');
fs.mkdirSync('tmp/discord-bugfixes', { recursive: true });
const target = path.resolve('tmp/discord-bugfixes/grinder-tests.luau');
fs.writeFileSync(target, bundle);
const executable = process.env.LUAU_BIN || path.resolve('tmp/class-integration/luau-cli/luau.exe');
const result = spawnSync(executable, [target], { encoding: 'utf8' });
if (result.error) throw result.error;
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
