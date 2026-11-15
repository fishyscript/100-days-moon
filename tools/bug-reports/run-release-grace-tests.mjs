import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// StyLua writes CRLF; normalize so the source-order checks below are line-ending agnostic.
const read = file => fs.readFileSync(file, 'utf8').replace(/\r\n/g, '\n');
function region(source, start, end) {
  const a = source.indexOf(start);
  const b = source.indexOf(end, a + start.length);
  if (a < 0 || b < 0) throw Error(`Missing production region ${start}`);
  return source.slice(a, b);
}
function value(block, name) {
  const match = block.match(new RegExp(`\\b${name} = ("[^"]*"|[0-9.]+),`));
  if (!match) throw Error(`Missing production config ${name}`);
  return match[1];
}

const world = read('src/server/Systems/WorldItemSystem.luau');
const config = read('src/shared/Config/GameConfig.luau');
const worldItems = config.slice(config.indexOf('\tWORLD_ITEMS = {'));
const boundary = config.slice(config.indexOf('\t\tPLAYER_BOUNDARY = {'));
const worldItemsConfig = ['COLLISION_GROUP_NAME', 'RELEASE_GRACE_COLLISION_GROUP_NAME', 'RELEASE_GRACE_MIN_SECONDS',
  'RELEASE_GRACE_MAX_SECONDS', 'RELEASE_GRACE_REST_SPEED_STUDS_PER_SECOND', 'RELEASE_GRACE_POLL_SECONDS',
  'RELEASE_GRACE_CHARACTER_MARGIN_STUDS'].map(name => `${name}=${value(worldItems, name)}`).join(',');
const enemiesConfig = ['PLAYER_COLLISION_GROUP_NAME', 'LIVE_COLLISION_GROUP_NAME', 'CORPSE_COLLISION_GROUP_NAME']
  .map(name => `${name}=${value(config, name)}`).join(',');

// Wiring that the lifecycle doubles cannot observe is checked against the production source.
const init = region(world, 'function WorldItemSystem.Init()', 'function WorldItemSystem.Start()');
const start = region(world, 'function WorldItemSystem.Start()', '\nreturn WorldItemSystem');
if (!init.includes('validateDropConfiguration()\n\tconfigureReleaseGraceCollisionGroup()')) {
  throw Error('Init must register the release-grace group after validating its configuration');
}
if (!start.includes('task.wait(GameConfig.WORLD_ITEMS.RELEASE_GRACE_POLL_SECONDS)') || !start.includes('runReleaseGracePass()') || /RunService\.\w+:Connect|BindToRenderStep/.test(start)) {
  throw Error('Start must poll release graces with task.wait, not a RunService callback');
}
if (start.includes('updateReleaseGraces(')) {
  throw Error('Start must run release-grace passes through the error-guarded runReleaseGracePass');
}
for (const file of fs.readdirSync('src/server', { recursive: true })) {
  const full = path.join('src/server', file);
  if (!full.endsWith('.luau') || full.endsWith('WorldItemSystem.luau')) continue;
  if (/ReleasedWorldItems|RELEASE_GRACE_COLLISION_GROUP/.test(read(full))) {
    throw Error(`${full} touches the release-grace collision group owned by WorldItemSystem`);
  }
}

const sources = {
  Rules: read('src/shared/Modules/WorldItemReleaseRules.luau'),
  RulesTests: read('src/server/Tests/WorldItemReleaseRulesTests.luau'),
  World: [
    region(world, 'local RELEASE_GRACE_CONFIG', 'local GROUND_TOOL_DEFINITIONS'),
    region(world, 'local releaseGraces', 'local worldItemsFolder'),
    region(world, 'local function finishRigidCarry(', 'local function getInteractionAction('),
    region(world, 'local function configureReleaseGraceCollisionGroup(', 'local function destroyRecord('),
    region(world, 'local function destroyRecord(', 'local function scheduleIdleCleanup('),
    region(world, 'local function releaseDrag(', 'local function startDragWatchdog('),
    region(world, 'function WorldItemSystem.ReleaseParticipantDragsForCinematic(', 'function WorldItemSystem.GetWorldItemsContainer('),
    region(world, 'function WorldItemSystem.TryLockWorldItem(', 'function WorldItemSystem.UnlockWorldItem('),
    'return { configure = configureReleaseGraceCollisionGroup, begin = beginReleaseGrace, finish = endReleaseGrace,',
    '\tupdate = updateReleaseGraces, pass = runReleaseGracePass, transition = transition, removeRecord = removeRecord,',
    '\treleaseDrag = releaseDrag, graces = releaseGraces, finished = finishedReleaseGraces,',
    '\treleaseForCinematic = WorldItemSystem.ReleaseParticipantDragsForCinematic,',
    '\toverlapParams = releaseGraceOverlapParams, config = RELEASE_GRACE_CONFIG }',
  ].join('\n'),
  Grinder: `${region(read('src/server/Systems/GrinderSystem.luau'), 'local function configureCollisionGroups(', 'local function configureDecorativeQueries(')}\nreturn configureCollisionGroups`,
  EnemyFactory: `${region(read('src/server/Modules/EnemyFactory.luau'), 'function EnemyFactory.InitCollisionGroups(', 'return table.freeze(EnemyFactory)')}\nreturn EnemyFactory.InitCollisionGroups`,
  MapReveal: `${region(read('src/server/Systems/MapRevealSystem.luau'), 'local function registerBoundaryCollisionGroup(', 'local function createPlayerBoundaryCollider(')}\nreturn { register = registerBoundaryCollisionGroup, configure = configureBoundaryCollisionGroup }`,
};
let bundle = 'local sources = {}\n';
for (const [name, source] of Object.entries(sources)) {
  if (source.includes(']====]')) throw Error('Conflicting delimiter');
  bundle += `sources.${name} = [====[${source}]====]\n`;
}
bundle += `local productionConfig = { WORLD_ITEMS = { ${worldItemsConfig} }, ENEMIES = { ${enemiesConfig} }, BOUNDARY_COLLISION_GROUP_NAME = ${value(boundary, 'COLLISION_GROUP_NAME')} }\n`;
bundle += read('tools/bug-reports/release-grace-tests.luau');

fs.mkdirSync('tmp/bug-reports', { recursive: true });
const target = path.resolve('tmp/bug-reports/release-grace-tests.luau');
fs.writeFileSync(target, bundle);
const executable = process.env.LUAU_BIN || path.resolve('tmp/class-integration/luau-cli/luau.exe');
const result = spawnSync(executable, [target], { encoding: 'utf8' });
if (result.error) throw result.error;
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
