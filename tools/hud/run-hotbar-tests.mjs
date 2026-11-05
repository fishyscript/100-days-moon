import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

// Runs the complete production view, not extracted render/source-regex copies.
const sourceFiles = {
  HUDHotbar: 'src/client/UI/HUD/HUDHotbar.luau',
  HUDMotion: 'src/client/UI/HUD/HUDMotion.luau',
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  DropHintRules: 'src/shared/Modules/DropHintRules.luau',
  UIFeedbackConfig: 'src/shared/Config/UIFeedbackConfig.luau',
  ProductionHotbarController: 'src/client/Controllers/HotbarController.luau',
  TitleCase: 'src/shared/Modules/TitleCase.luau',
};
const sources = Object.fromEntries(Object.entries(sourceFiles).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
const start = gameConfig.indexOf('\tLOADOUT = {');
if (start < 0) throw new Error('Missing GameConfig.LOADOUT');
const open = gameConfig.indexOf('{', start);
let depth = 0;
let close = -1;
for (let index = open; index < gameConfig.length; index++) {
  if (gameConfig[index] === '{') depth++;
  if (gameConfig[index] === '}' && --depth === 0) { close = index; break; }
}
if (close < 0) throw new Error('Unclosed GameConfig.LOADOUT');
const quote = (value) => `[====[${value}]====]`;
const fixture = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const code = fixture
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'))
  .replace('-- LOAD_PRODUCTION_LOADOUT', `GameConfig.LOADOUT = ${gameConfig.slice(open, close + 1)}\n${settingsConfigFixture()}`);
const output = path.resolve('tmp/hud/hotbar-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, code);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) process.stderr.write(`${result.error.message}\n`);
process.exitCode = result.status ?? 1;
