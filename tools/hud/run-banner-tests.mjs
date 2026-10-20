import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { settingsConfigFixture } from './settings-config-fixture.mjs';

const rules = fs.readFileSync('src/shared/Modules/HUDBannerRules.luau', 'utf8');
const fixture = fs.readFileSync('tools/hud/banner-tests.luau', 'utf8');
const output = path.resolve('tmp/hud/banner-tests.luau');
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, `local Rules = (function()\n${rules}\nend)()\n${fixture}`);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
if (result.status === 0) {
  const sourceFiles = {
    HUDBanner: 'src/client/UI/HUD/HUDBanner.luau',
    HUDBannerRules: 'src/shared/Modules/HUDBannerRules.luau',
    HUDConfig: 'src/shared/Config/HUDConfig.luau',
  };
  const sources = Object.entries(sourceFiles).map(([name, file]) =>
    `sources.${name} = [====[${fs.readFileSync(file, 'utf8')}]====]`).join('\n');
  const harness = fs.readFileSync('tools/hud/hotbar-tests.luau', 'utf8');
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
  const prefix = harness.slice(0, harness.indexOf('local localPlayer = Instance.new("Player")'))
    .replace('-- LOAD_PRODUCTION_SOURCES', sources)
    .replace('-- LOAD_PRODUCTION_LOADOUT', [
      ...['LOADOUT', 'RUN', 'ONBOARDING_PRESENTATION'].map(name => `GameConfig.${name} = ${configTable(name)}`),
      settingsConfigFixture(),
    ].join('\n'));
  const viewOutput = path.resolve('tmp/hud/banner-view-tests.luau');
  fs.writeFileSync(viewOutput, prefix + fs.readFileSync('tools/hud/banner-view-tests.luau', 'utf8'));
  const view = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [viewOutput], { encoding: 'utf8' });
  process.stdout.write(view.stdout || '');
  process.stderr.write(view.stderr || '');
  if (view.error) throw view.error;
  process.exitCode = view.status ?? 1;
}
