import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const read = (file) => fs.readFileSync(file, 'utf8').replaceAll('\r\n', '\n');
const quote = (source) => `[====[${source}]====]`;
const region = (source, start, end) => {
  const first = source.indexOf(start);
  const last = source.indexOf(end, first + start.length);
  assert(first >= 0 && last > first, `Missing production region ${start}`);
  return source.slice(first, last);
};

export function runGraphicsTests() {
  const hud = read('src/shared/Config/HUDConfig.luau');
  const performance = hud.match(/\n\tPERFORMANCE = (table\.freeze\(\{[\s\S]*?\n\t\}\)),/);
  assert(performance, 'HUDConfig owns performance tunables');
  const sites = [];
  // RaidPresentationController has no direct Emit: landings go through VFXEmit, which scales its own bursts.
  for (const [name, count] of [
    ['MiningPresentationController', 4], ['GeneratorFuelVfxController', 1],
    ['RangedExplosionController', 1], ['RaidPresentationController', 0],
    ['GeneratorRevealPresentationController', 1],
  ]) {
    const source = read(`src/client/Controllers/${name}.luau`);
    const emissions = [...source.matchAll(/:Emit\(([^\n]*)\)/g)];
    assert.equal(emissions.length, count, `${name}: audit any added/removed particle emit site`);
    for (const [index, match] of emissions.entries()) {
      let expression = match[1];
      if (expression === 'emitCount') {
        const prior = source.slice(0, match.index);
        const assignment = [...prior.matchAll(/local emitCount\s*=\s*(GraphicsQuality\.ScaleParticleCount\([^)]*\))/g)].at(-1);
        assert(assignment, `${name}: authored emitCount must be quality-scaled`);
        expression = assignment[1];
      }
      assert(expression.includes('GraphicsQuality.ScaleParticleCount('), `${name}: each Emit uses the current quality scale`);
      sites.push(`{ name = "${name}:${index + 1}", evaluate = function(original: number): number
        local dustCount, chipCount, boundedCount = original, original, original
        local strong = false
        local impactProfile = { DUST_COUNT_MULTIPLIER = 1, CHIP_COUNT_MULTIPLIER = 1, SPARK_COUNT = original, AUTHORED_EMITTER_MULTIPLIER = 1 }
        local authoredEmitter = { emitCount = original }
        local emission = { count = original, emitCount = original }
        local CONFIG = { DUST_EMIT_COUNT = original }
        return ${expression}
      end }`);
    }
  }
  const construction = read('src/client/Controllers/CampConstructionController.luau');
  const explosion = read('src/client/Controllers/RangedExplosionController.luau');
  const raid = read('src/client/Controllers/RaidPresentationController.luau');
  assert(explosion.includes('task.delay(group.delaySeconds, emitGroup, slot, group, revision)'),
    'Delayed explosions must execute the same current-setting emitGroup');
  assert(raid.includes('VFXEmit.play('), 'Raid landings must stay on quality-scaled VFXEmit');
  const sources = {
    HUDConfig: `return { PERFORMANCE = ${performance[1]} }`,
    GraphicsQuality: read('src/shared/Modules/GraphicsQuality.luau'),
    EmissionSites: `return { ${sites.join(',\n')} }`,
    Construction: 'local reconcileRoot\n'
      + region(construction, 'local function setEffectHidden(', '\nlocal function clearPartAnimation(')
      + region(construction, 'local function observeDescendant(', '\nlocal function unbindRoot(')
      + '\nreturn { Observe = observeDescendant, Reconcile = reconcileRoot }',
    ExplosionGroup: region(explosion, 'local function emitGroup(', '\nlocal function playExplosion(') + '\nreturn emitGroup',
    RaidLighting: 'local gradeBaseline, bloomBaseline\nlocal lightingTweens = {}\n'
      + region(raid, 'local function bindLighting(', '\nlocal function sweepLighting(')
      + '\nreturn { Bind = bindLighting, Restore = restoreLighting }',
    POILODRules: read('src/shared/Modules/POILODRules.luau'),
    POILODConfig: read('src/shared/Config/POILODConfig.luau'),
  };
  const fixture = read('tools/hud/settings-graphics-tests.luau').replace('-- LOAD_PRODUCTION_SOURCES',
    Object.entries(sources).map(([name, source]) => `sources.${name} = ${quote(source)}`).join('\n'));
  const output = path.resolve('tmp/hud-step9/settings-graphics-tests.luau');
  fs.mkdirSync(path.dirname(output), { recursive: true });
  fs.writeFileSync(output, fixture);
  const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
  process.stdout.write(result.stdout ?? '');
  process.stderr.write(result.stderr ?? '');
  if (result.error) throw result.error;
  assert.equal(result.status, 0, 'Production graphics quality behavior');
  console.log(`PASS particle integration: ${sites.length} actual emission expressions across four controllers`);
  return Number(result.stdout.match(/PASS (\d+)/)?.[1] ?? 0) + sites.length;
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve('tools/hud/settings-graphics-tests.mjs')) runGraphicsTests();
