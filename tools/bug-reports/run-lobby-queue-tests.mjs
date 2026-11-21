import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const systemFile = process.argv[2] || 'src/lobby/server/Systems/PartyQueueSystem.luau';
const configFile = process.argv[3] || 'src/shared/Config/GameConfig.luau';
const sources = {
  PartyQueueSystem: fs.readFileSync(systemFile, 'utf8').replace(/return PartyQueueSystem\s*$/, `return {
    startCountdown=startCountdown, tryEnterZone=tryEnterZone, handleConfirm=handleConfirm,
    handleRosterRequest=handleRosterRequest, resetZone=resetZone, handlePlayerRemoving=handlePlayerRemoving,
    handleTeleportInitFailed=handleTeleportInitFailed, zoneByPlayer=zoneByPlayer,
    configureCollisionGroups=configureCollisionGroups, IsTeleportPending=PartyQueueSystem.IsTeleportPending,
    zones=zones, sameZoneBlockedUntil=sameZoneBlockedUntil, reentryBlockedUntil=reentryBlockedUntil,
    leavingPlayers=leavingPlayers, handleCancel=handleCancel,
  }`),
};
// Bundle only the queue table; its end is immediately before the next top-level config key.
const config = fs.readFileSync(configFile, 'utf8');
const start = config.indexOf('\tLOBBY_QUEUE = ') + '\tLOBBY_QUEUE = '.length;
const end = config.indexOf('\n\t},', start) + '\n\t}'.length;
sources.QueueConfig = `return ${config.slice(start, end)}`;
let bundle = 'local sources = {}\n';
for (const [name, source] of Object.entries(sources)) {
  if (source.includes(']====]')) throw Error('Conflicting source delimiter');
  bundle += `sources["${name}"] = [====[${source}]====]\n`;
}
bundle += fs.readFileSync('tools/bug-reports/lobby-queue-tests.luau', 'utf8');
fs.mkdirSync('tmp/discord-bugfixes/lobby', { recursive: true });
const file = path.join(root, 'tmp/discord-bugfixes/lobby/queue-fixture.luau');
fs.writeFileSync(file, bundle);
const result = spawnSync(path.join(root, 'tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
