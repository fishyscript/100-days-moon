import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { spawn } from 'node:child_process';

// Offline seed sweep of the real world-generation pipeline: WorldManifestBuilderV3 builds each
// manifest and MapGenerationValidator validates it, exactly as MapGenerationSystem.Init does,
// with engine doubles for Vector2/Vector3/CFrame (real math) and Random (mulberry32, NOT Roblox's
// generator). A seed therefore builds a representative world, not the world Studio builds for
// that seed, and digests do not match Studio. Terrain writing, assets and publication still need
// Studio (MapGenerationTests, tools/terrain-rework/chunk5-seed-sweep.luau).
//
// Usage: node tools/world-generation/manifest-sweep.mjs [--seeds N | --seed-list a,b,c]
//        [--start S] [--party 1,6] [--offset DEG] [--jobs J] [--out file.json] [--diagnose]
//        [--probe on|off] [--sites on|off] [--ground flat|terrain]
// --probe overrides CrashedProbeConfig.ENABLED in the bundle only (the file is not changed), so the
// Crashed Probe can be swept while it ships disabled. --sites does the same for
// ExplorationPhase2Config.SITES_ENABLED (the Lava Tube and the Alien Nest).
// --diagnose adds, per build, how many Crashed Probe lattice sites pass and which single rule
// alone blocks the rest. A 100-seed, two-party sweep takes about 30 minutes on 10 jobs.
const args = process.argv.slice(2);
function option(name, fallback) {
  const index = args.indexOf(`--${name}`);
  return index >= 0 ? args[index + 1] : fallback;
}
const seedCount = Number(option('seeds', '4'));
const start = Number(option('start', '1'));
const seeds = option('seed-list', null)
  ? option('seed-list').split(',').map(Number)
  : Array.from({ length: seedCount }, (_, i) => start + i);
const partySizes = option('party', '1,6').split(',').map(Number);
const offset = Number(option('offset', '0'));
const jobs = Math.max(1, Math.min(Number(option('jobs', String(Math.max(1, os.cpus().length - 2)))), seeds.length));
const out = option('out', null);
const diagnose = args.includes('--diagnose');
const probeOverride = option('probe', null);
if (probeOverride !== null && probeOverride !== 'on' && probeOverride !== 'off') {
  throw new Error('--probe takes on or off');
}
// --ground flat|terrain overrides MapGenerationConfig's GROUND_MODE in the bundle only.
const groundOverride = option('ground', null);
if (groundOverride !== null && groundOverride !== 'flat' && groundOverride !== 'terrain') {
  throw new Error('--ground takes flat or terrain');
}
const sitesOverride = option('sites', null);
if (sitesOverride !== null && sitesOverride !== 'on' && sitesOverride !== 'off') {
  throw new Error('--sites takes on or off');
}

const files = {};
for (const directory of ['src/shared/Config', 'src/shared/Modules']) {
  for (const entry of fs.readdirSync(directory)) {
    if (entry.endsWith('.luau')) files[entry.slice(0, -5)] = `${directory}/${entry}`;
  }
}
for (const name of [
  'WorldManifestBuilderV3', 'TerrainHeightmap', 'ResourceAllocator', 'MapGenerationTypes',
  'OutcropManifestBuilder', 'OutcropManifestValidator', 'MapGenerationValidator', 'POIContentValidator',
  'POIAssetRegistry', 'CrashedProbePlacement', 'CrashedProbeModelFactory', 'POIPlaceholderModelFactory',
]) {
  const file = `src/server/Modules/${name}.luau`;
  if (fs.existsSync(file)) files[name] = file;
}
let bundle = 'local sources = {}\n';
for (const [name, file] of Object.entries(files)) {
  let source = fs.readFileSync(file, 'utf8');
  if (name === 'CrashedProbeConfig' && probeOverride !== null) {
    const pattern = /^(\s*ENABLED = )(true|false),/m;
    if (!pattern.test(source)) throw new Error('CrashedProbeConfig.ENABLED not found');
    source = source.replace(pattern, `$1${probeOverride === 'on'},`);
  }
  if (name === 'ExplorationPhase2Config' && sitesOverride !== null) {
    const pattern = /^(\s*SITES_ENABLED = )(true|false),/m;
    if (!pattern.test(source)) throw new Error('ExplorationPhase2Config.SITES_ENABLED not found');
    source = source.replace(pattern, `$1${sitesOverride === 'on'},`);
  }
  if (name === 'MapGenerationConfig' && groundOverride !== null) {
    const pattern = /^(local GROUND_MODE: "FlatParts" \| "Terrain" = )"(FlatParts|Terrain)"/m;
    if (!pattern.test(source)) throw new Error('MapGenerationConfig GROUND_MODE not found');
    source = source.replace(pattern, `$1"${groundOverride === 'flat' ? 'FlatParts' : 'Terrain'}"`);
  }
  if (source.includes(']====]')) throw new Error(`Conflicting delimiter in ${file}`);
  bundle += `sources["${name}"] = [====[${source}]====]\n`;
}
bundle += fs.readFileSync('tools/world-generation/manifest-sweep-prelude.luau', 'utf8');

const spec = JSON.parse(fs.readFileSync('tools/model-install/poi-install-spec.json', 'utf8'));
function luauSites() {
  let text = '{';
  for (const site of spec.sites) {
    text += `{poiId="${site.poiId}",variantId="${site.variantId}",footprint={${site.footprint[0]},${site.footprint[1]}},sockets={`;
    for (const [folder, sockets] of Object.entries(site.sockets)) {
      text += `${folder}={`;
      for (const socket of sockets) {
        text += `{name="${socket.name}",position={${socket.position.join(',')}},yawDegrees=${socket.yawDegrees ?? 0}},`;
      }
      text += '},';
    }
    text += '}},';
  }
  return `${text}}`;
}
// The Crashed Probe, the Lava Tube and the Alien Nest have no installed asset; their metadata
// comes from the code-built placeholders (only for enabled sites, as POIAssetRegistry does).
const extraAssets = [
  'function()',
  'local assets = { CrashedProbe = harness.require("CrashedProbeLayout").GetAssetMetadata() }',
  'local POIS = harness.require("GameConfig").POIS',
  'local phase2 = harness.require("ExplorationPhase2Config")',
  'local Layout = harness.require("POIPlaceholderLayout")',
  'for _, site in { phase2.LAVA_TUBE, phase2.NEST } do',
  'if POIS.DEFINITIONS[site.POI_ID].enabled then',
  'assets[site.POI_ID] = Layout.GetAssetMetadata(site.POI_ID, site.PLACEHOLDER)',
  'end',
  'end',
  'return assets',
  'end',
].join(' ');

fs.mkdirSync('tmp/world-generation', { recursive: true });
const executable = process.env.LUAU_BIN || path.resolve('tmp/class-integration/luau-cli/luau.exe');
const chunks = Array.from({ length: jobs }, () => []);
seeds.forEach((seed, index) => chunks[index % jobs].push(seed));
const startedAt = Date.now();
const results = [];
await Promise.all(chunks.map((chunk, index) => new Promise((resolve) => {
  const file = path.resolve(`tmp/world-generation/manifest-sweep-${index}.luau`);
  const input = `sweepInput = { seeds = {${chunk.join(',')}}, partySizes = {${partySizes.join(',')}}, raidOffsetDegrees = ${offset}, diagnose = ${diagnose}, sites = ${luauSites()}, extraAssets = ${extraAssets} }\n`;
  fs.writeFileSync(file, bundle + input + fs.readFileSync('tools/world-generation/manifest-sweep-driver.luau', 'utf8'));
  const child = spawn(executable, [file]);
  let buffer = '';
  child.stdout.on('data', (data) => {
    buffer += data;
    let newline;
    while ((newline = buffer.indexOf('\n')) >= 0) {
      const line = buffer.slice(0, newline).trim();
      buffer = buffer.slice(newline + 1);
      if (line.startsWith('CASE ')) {
        const row = JSON.parse(line.slice(5));
        results.push(row);
        const probe = row.probe ? ` probe=${row.probe.distance.toFixed(1)}` : '';
        let sites = '';
        for (const [poiId, site] of Object.entries(row.sites || {})) sites += ` ${poiId}=${site.distance.toFixed(1)}`;
        process.stdout.write(`seed ${row.seed} party ${row.partySize}: ${row.ok ? 'ok' : `FAIL ${row.stage}`} build=${row.buildSeconds.toFixed(2)}s${probe}${sites}${row.ok ? '' : ` ${row.error.slice(0, 220)}`}\n`);
      } else if (line) {
        process.stdout.write(`[job ${index}] ${line}\n`);
      }
    }
  });
  child.stderr.on('data', (data) => process.stderr.write(`[job ${index}] ${data}`));
  child.on('close', resolve);
})));
results.sort((a, b) => a.seed - b.seed || a.partySize - b.partySize);
const summary = { cases: results.length, ok: 0, failed: 0, probePlaced: 0, probeMissing: 0, distance: { min: null, max: null }, buildSeconds: { mean: 0, max: 0 }, probeSeconds: { mean: 0, max: 0 }, failures: [] };
for (const row of results) {
  if (row.ok) summary.ok += 1; else { summary.failed += 1; summary.failures.push({ seed: row.seed, partySize: row.partySize, stage: row.stage, error: row.error.slice(0, 400) }); }
  if (row.probe) {
    summary.probePlaced += 1;
    summary.distance.min = summary.distance.min === null ? row.probe.distance : Math.min(summary.distance.min, row.probe.distance);
    summary.distance.max = summary.distance.max === null ? row.probe.distance : Math.max(summary.distance.max, row.probe.distance);
  } else if (row.stage !== 'build') summary.probeMissing += 1;
  summary.buildSeconds.mean += row.buildSeconds / results.length;
  summary.buildSeconds.max = Math.max(summary.buildSeconds.max, row.buildSeconds);
  if (typeof row.probeSeconds === 'number') {
    summary.probeSeconds.mean += row.probeSeconds / results.length;
    summary.probeSeconds.max = Math.max(summary.probeSeconds.max, row.probeSeconds);
  }
}
// The Probe is placed from six-crew data, so every party size of a seed must agree.
const bySeed = new Map();
summary.partyMismatches = [];
// Builds that needed more than one Probe search: the first starter-core choice left it no site.
summary.probeRetried = 0;
summary.probeRelaxed = 0;
for (const row of results) {
  if (row.probeSearches > 1) summary.probeRetried += 1;
  if (row.probeRelaxed === true) summary.probeRelaxed += 1;
  if (!row.probe) continue;
  const key = `${row.probe.x.toFixed(4)},${row.probe.z.toFixed(4)}`;
  if (bySeed.has(row.seed) && bySeed.get(row.seed) !== key) summary.partyMismatches.push(row.seed);
  bySeed.set(row.seed, key);
}
// The phase-2 sites: on every passing build when enabled, with their distance from the camp centre,
// the smallest margin any cave operation keeps from them under SubsurfaceCarver's POI rule (it needs
// at least 0) and whether both party sizes put them in the same place.
summary.sites = {};
const siteKeys = new Map();
for (const row of results) {
  for (const [poiId, site] of Object.entries(row.sites || {})) {
    summary.sites[poiId] ??= { placed: 0, distance: { min: null, max: null }, minimumCaveMargin: null, partyMismatches: [] };
    const entry = summary.sites[poiId];
    entry.placed += 1;
    entry.distance.min = entry.distance.min === null ? site.distance : Math.min(entry.distance.min, site.distance);
    entry.distance.max = entry.distance.max === null ? site.distance : Math.max(entry.distance.max, site.distance);
    if (typeof site.caveMargin === 'number') {
      entry.minimumCaveMargin = entry.minimumCaveMargin === null ? site.caveMargin : Math.min(entry.minimumCaveMargin, site.caveMargin);
    }
    const key = `${poiId}:${row.seed}`;
    const where = `${site.x.toFixed(4)},${site.z.toFixed(4)}`;
    if (siteKeys.has(key) && siteKeys.get(key) !== where && !entry.partyMismatches.includes(row.seed)) entry.partyMismatches.push(row.seed);
    siteKeys.set(key, where);
  }
}
summary.wallSeconds = (Date.now() - startedAt) / 1000;
console.log(JSON.stringify(summary, null, 2));
if (out) fs.writeFileSync(out, JSON.stringify({ kind: 'offline manifest sweep (engine doubles; not Studio worlds)', offsetDegrees: offset, summary, rows: results }, null, 2));
process.exitCode = summary.failed > 0 ? 1 : 0;
