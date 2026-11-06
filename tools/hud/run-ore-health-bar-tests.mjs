import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Runs the production OreHealthBarController, WorldHealthBar and EnemyHealthBarRules against
// the shared engine doubles.
const sources = Object.fromEntries(Object.entries({
  EnemyHealthBarRules: 'src/shared/Modules/EnemyHealthBarRules.luau',
  WorldHealthBar: 'src/client/UI/WorldHealthBar.luau',
  OreHealthBarController: 'src/client/Controllers/OreHealthBarController.luau',
}).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
const miningConfig = fs.readFileSync('src/shared/Config/MiningConfig.luau', 'utf8');

// Returns the `{ ... }` literal that follows `marker`, searching from `from`.
function tableAfter(source, marker, from = 0) {
  const start = source.indexOf(marker, from);
  if (start < 0) throw new Error(`Missing ${marker.trim()}`);
  const open = source.indexOf('{', start);
  let depth = 0;
  for (let index = open; index < source.length; index++) {
    if (source[index] === '{') depth++;
    if (source[index] === '}' && --depth === 0) return source.slice(open, index + 1);
  }
  throw new Error(`Unclosed ${marker.trim()}`);
}
const enemiesAt = gameConfig.indexOf('\n\tENEMIES = {');
if (enemiesAt < 0) throw new Error('Missing ENEMIES');
const healthBar = tableAfter(gameConfig, '\n\t\tHEALTH_BAR = {', enemiesAt);
const billboardAt = gameConfig.indexOf('\n\t\tGENERATOR_BILLBOARD = {');
if (billboardAt < 0) throw new Error('Missing GENERATOR_BILLBOARD');
const style = tableAfter(gameConfig, '\n\t\t\tSTYLE = {', billboardAt);
const oreBar = tableAfter(miningConfig, '\n\tORE_HEALTH_BAR = {');

const quote = (value) => `[====[${value}]====]`;
const shared = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const boundary = shared.indexOf('local GameConfig: any = {');
if (boundary < 0) throw new Error('Missing shared HUD engine-double boundary');
const prefix = shared.slice(0, boundary)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'));
const body = fs.readFileSync('tools/hud/ore-health-bar-tests.luau', 'utf8').replace('-- LOAD_PRODUCTION_CONFIG', [
  `GameConfig.ENEMIES.HEALTH_BAR = ${healthBar}`,
  `GameConfig.HUD.GENERATOR_BILLBOARD.STYLE = ${style}`,
  `GameConfig.MINING.ORE_HEALTH_BAR = ${oreBar}`,
].join('\n'));
const output = path.resolve('tmp/hud/ore-health-bar-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + body);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
