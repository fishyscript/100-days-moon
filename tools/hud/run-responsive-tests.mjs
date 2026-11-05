import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

// Runs the production ResponsiveUIRules suite and HUDResponsive view against the shared engine doubles.
const sources = Object.fromEntries(Object.entries({
  HUDConfig: 'src/shared/Config/HUDConfig.luau',
  ResponsiveUIRules: 'src/shared/Modules/ResponsiveUIRules.luau',
  ResponsiveUIRulesTests: 'src/server/Tests/ResponsiveUIRulesTests.luau',
  HUDResponsive: 'src/client/UI/HUD/HUDResponsive.luau',
}).map(([name, file]) => [name, fs.readFileSync(file, 'utf8')]));
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
const foundation = fs.readFileSync('src/shared/Config/FoundationConfig.luau', 'utf8');
function configTable(source, name) {
  const start = source.indexOf(`\n\t${name} = {`);
  if (start < 0) throw new Error(`Missing top-level ${name}`);
  const open = source.indexOf('{', start);
  let depth = 0;
  for (let index = open; index < source.length; index++) {
    if (source[index] === '{') depth++;
    if (source[index] === '}' && --depth === 0) return source.slice(open, index + 1);
  }
  throw new Error(`Unclosed ${name}`);
}
function field(table, name) {
  const match = table.match(new RegExp(`\\n\\t\\t${name} = (Vector2\\.new\\([^)]*\\)|[^,\\n]+),`));
  if (!match) throw new Error(`Missing ${name}`);
  return match[1];
}
const hud = configTable(gameConfig, 'HUD');
const hudFields = [
  'DESKTOP_UI_REFERENCE_SIZE',
  'DESKTOP_UI_MIN_SCALE',
  'MOBILE_NOTIFICATION_SCALE',
  'TABLET_NOTIFICATION_SCALE',
  'DESKTOP_UI_MAX_SCALE',
  'DESKTOP_PRIMARY_HUD_MIN_SCALE',
  'PHONE_MAX_SHORT_SIDE_PIXELS',
  'PHONE_HUD_SCALE',
].map((name) => `${name} = ${field(hud, name)}`).join(', ');
const tutorial = configTable(foundation, 'TUTORIAL');
const tutorialFields = ['COMPACT_VIEWPORT_WIDTH_PIXELS', 'COMPACT_LANDSCAPE_MAX_WIDTH_PIXELS', 'COMPACT_VIEWPORT_HEIGHT_PIXELS']
  .map((name) => `${name} = ${field(tutorial, name)}`).join(', ');
const quote = (value) => `[====[${value}]====]`;
const shared = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
const boundary = shared.indexOf('local localPlayer = Instance.new("Player")');
if (boundary < 0) throw new Error('Missing shared HUD engine-double boundary');
const prefix = shared.slice(0, boundary)
  .replace('-- LOAD_PRODUCTION_SOURCES', Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'));
const body = fs.readFileSync('tools/hud/responsive-tests.luau', 'utf8').replace('-- LOAD_PRODUCTION_CONFIG', [
  `GameConfig.LOADOUT = ${configTable(gameConfig, 'LOADOUT')}`,
  settingsConfigFixture(),
  `GameConfig.FOUNDATION.TUTORIAL = { ${tutorialFields} }`,
  `GameConfig.HUD = { ${hudFields} }`,
].join('\n'));
const output = path.resolve('tmp/hud/responsive-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, prefix + body);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
