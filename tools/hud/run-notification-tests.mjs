import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

const sources = Object.fromEntries(Object.entries({
  HUDNotifications: 'src/shared/UI/HUDNotifications.luau',
  HUDNotificationView: 'src/client/UI/HUD/HUDNotificationView.luau',
  HUDMotion: 'src/client/UI/HUD/HUDMotion.luau',
  HUDMotionProxy: 'src/client/UI/HUD/HUDMotionProxy.luau',
  HUDController: 'src/client/Controllers/HUDController.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  UIFeedbackConfig: 'src/shared/Config/UIFeedbackConfig.luau',
  RunOpeningPresentationRules: 'src/shared/Modules/RunOpeningPresentationRules.luau',
}).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
function configTable(name) {
  const start = gameConfig.indexOf(`\t${name} = {`);
  if (start < 0) throw new Error(`Missing GameConfig.${name}`);
  const open = gameConfig.indexOf('{', start);
  let depth = 0;
  for (let index = open; index < gameConfig.length; index++) {
    if (gameConfig[index] === '{') depth++;
    if (gameConfig[index] === '}' && --depth === 0) return gameConfig.slice(open, index + 1);
  }
  throw new Error(`Unclosed GameConfig.${name}`);
}
const quote = (value) => `[====[${value}]====]`;
const hotbarFixture = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const prefixEnd = hotbarFixture.indexOf('local localPlayer = Instance.new("Player")');
if (prefixEnd < 0) throw new Error('Missing hotbar engine-double fixture boundary');
const prefix = hotbarFixture.slice(0, prefixEnd)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', [
    ...['PLACE_IDS', 'LOADOUT', 'RUN', 'ONBOARDING_PRESENTATION'].map((name) => `GameConfig.${name} = ${configTable(name)}`),
    `GameConfig.RUN_OPENING.ATTRIBUTES = ${configTable('RUN_OPENING').match(/ATTRIBUTES\s*=\s*(\{[^}]*\})/)?.[1] ?? (() => { throw new Error('Missing opening attributes'); })()}`,
    settingsConfigFixture(),
  ].join('\n'));
const fixture = fs.readFileSync('tools/hud/notification-tests.luau', 'utf8');
const output = path.resolve('tmp/hud/notification-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) process.stderr.write(`${result.error.message}\n`);
process.exitCode = result.status ?? 1;
for (const runner of [
  'tools/hud/run-notification-source-tests.mjs',
  'tools/hud/notification-controller-tests.mjs',
  'tools/hud/notification-foundation-tests.mjs',
]) {
  if (process.exitCode !== 0) break;
  const checks = spawnSync(process.execPath, [runner], { encoding: 'utf8' });
  process.stdout.write(checks.stdout || '');
  process.stderr.write(checks.stderr || '');
  if (checks.error) process.stderr.write(`${checks.error.message}\n`);
  process.exitCode = checks.status ?? 1;
}
