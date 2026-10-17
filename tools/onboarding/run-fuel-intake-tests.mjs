import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const source = fs.readFileSync('src/server/Systems/ShieldGenerator.luau', 'utf8');
const config = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
const region = (start, end) => {
  const a = source.indexOf(start);
  const b = source.indexOf(end, a + start.length);
  if (a < 0 || b < 0) throw Error(`Missing production region ${start}`);
  return source.slice(a, b);
};
const configStart = config.indexOf('\t\tFUEL_INTAKE = {');
const configEnd = config.indexOf('\n\t\tCOLLISION = {', configStart);
if (configStart < 0 || configEnd < 0) throw Error('Missing intake configuration');
const configBlock = config.slice(configStart, configEnd).trim().replace(/,$/, '');
const validationStart = source.match(/\tlocal intake(?:Size|Margin) = FUEL_INTAKE_CONFIG\.[^\n]+/g)?.at(-1);
if (!validationStart) throw Error('Missing intake validation');
const functions = region('local function configureFuelIntake(', 'local function applyGeneratorVisualPower(');
const cases = fs.readFileSync('tools/onboarding/fuel-intake-tests.luau', 'utf8');
const bundle = cases
  .replace('-- CONFIGURATION', `local ${configBlock}\nlocal FUEL_INTAKE_CONFIG = FUEL_INTAKE`)
  .replace('-- PRODUCTION FUNCTIONS', functions)
  .replace('-- PRODUCTION VALIDATION', region(validationStart, '\tlocal collisionSize ='));
const file = path.resolve('tmp/onboarding-overhaul-20261009/fuel-intake-tests.luau');
fs.mkdirSync(path.dirname(file), { recursive: true });
fs.writeFileSync(file, bundle);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
