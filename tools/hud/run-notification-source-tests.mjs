import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

const read = (file) => fs.readFileSync(file, 'utf8');
const quote = (source) => `[====[${source}]====]`;
const files = {
  HUDNotificationSources: 'src/shared/UI/HUDNotificationSources.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  TitleCase: 'src/shared/Modules/TitleCase.luau',
  GoalLadderRules: 'src/shared/Modules/GoalLadderRules.luau',
};
const network = read('src/shared/Modules/Network.luau');
const enumNames = ['SackReason', 'DragReason', 'RescueFeedbackCode'];
const enums = enumNames.map((name) => {
  const match = network.match(new RegExp(`local ${name} = table\\.freeze\\((\\{[\\s\\S]*?\\n\\})\\)`));
  if (!match) throw new Error(`Missing Network.${name}`);
  return `${name} = ${match[1]},`;
}).join('\n');
const gameConfig = read('src/shared/Config/GameConfig.luau');
const foundationConfig = read('src/shared/Config/FoundationConfig.luau');
// The goal line's ladder, copied whole so the copy tests follow the real config.
function luaTable(source, name) {
  const start = source.indexOf(`${name} = {`);
  if (start < 0) throw new Error(`Missing config table ${name}`);
  const open = source.indexOf('{', start);
  let depth = 0;
  for (let index = open; index < source.length; index++) {
    if (source[index] === '{') depth++;
    if (source[index] === '}' && --depth === 0) return source.slice(open, index + 1);
  }
  throw new Error(`Unclosed config table ${name}`);
}
function number(source, name) {
  const value = source.match(new RegExp(`\\b${name} = (\\d+)`))?.[1];
  if (!value) throw new Error(`Missing numeric config ${name}`);
  return value;
}
const original = read('tools/hud/hotbar-tests.luau');
const boundary = original.indexOf('local localPlayer = Instance.new("Player")');
if (boundary < 0) throw new Error('Missing HUD fixture boundary');
const prefix = original.slice(0, boundary)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(files).map(([name, file]) => `sources.${name} = ${quote(read(file))}`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', `
GameConfig.RESCUE = { REWARD_STARDUST = ${number(gameConfig, 'REWARD_STARDUST')} }
GameConfig.BRACELET_ONBOARDING = { COAL_COST = ${number(gameConfig.slice(gameConfig.indexOf('\tBRACELET_ONBOARDING = {')), 'COAL_COST')} }
GameConfig.FOUNDATION = { TUTORIAL = { COMPLETION_REWARD_STAR_DUST = ${number(foundationConfig, 'COMPLETION_REWARD_STAR_DUST')}, DAY_ONE_LESSONS = { STORE_ORE_COUNT = ${number(foundationConfig, 'STORE_ORE_COUNT')}, SHOWN_PAYOFFS = ${luaTable(foundationConfig, 'SHOWN_PAYOFFS')} }, GOAL_LADDER = ${luaTable(foundationConfig, 'GOAL_LADDER')} } }
GameConfig.RAIDS = GameConfig.RAIDS or {}
GameConfig.LOADOUT = { PRESENTATION = { NAME_HOLD_SECONDS = 1.35 } }
GameConfig.SACK = GameConfig.SACK or {}
GameConfig.SACK.STORE_KEY_CODE = { Name = "${gameConfig.match(/\bSTORE_KEY_CODE = Enum\.KeyCode\.(\w+)/)?.[1] ?? 'MISSING'}" }
${settingsConfigFixture()}
local Network = { ${enums} }
`);
const output = path.resolve('tmp/hud/notification-source-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + read('tools/hud/notification-source-tests.luau'));
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) process.stderr.write(`${result.error.message}\n`);
process.exitCode = result.status ?? 1;
