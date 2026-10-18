import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Reuse the real-copy/module-loader fixture, then exercise the actual Foundation hooks.
const sourceBuild = spawnSync(process.execPath, ['tools/hud/run-notification-source-tests.mjs'], { encoding: 'utf8' });
if (sourceBuild.status !== 0) {
  process.stdout.write(sourceBuild.stdout ?? '');
  process.stderr.write(sourceBuild.stderr ?? '');
  process.exit(sourceBuild.status ?? 1);
}
const mappingFixture = fs.readFileSync('tmp/hud/notification-source-tests.luau', 'utf8');
const prefixEnd = mappingFixture.indexOf('local PHASES = GameConfig.RUN_OPENING.PHASES');
if (prefixEnd < 0) throw new Error('Missing source module-loader fixture boundary');
const foundation = fs.readFileSync('src/shared/UI/Foundation/FoundationApp.luau', 'utf8');
const adaptive = fs.readFileSync('src/shared/UI/Foundation/AdaptiveGuidance.luau', 'utf8');
function region(source, first, last) {
  const start = source.indexOf(first), end = source.indexOf(last, start + first.length);
  if (start < 0 || end < 0) throw new Error(`Missing production region ${first}`);
  return source.slice(start, end);
}
const hook = region(foundation, 'local function usePersonalOpeningNotice(', 'local function usePresentationInterruption(');
const subscriptions = region(hook, '\tReact.useEffect(function()', '\tend, { placeKind })') + '\tend, { placeKind })';
const effects = region(foundation, '\tlocal completionSequenceActive =', '\n\tReact.useEffect(function()\n\t\tif not completionActuallyVisible then');
const notificationEffects = effects.slice(effects.indexOf('\tReact.useEffect(function(): () -> ()'));
const objectiveEffects = region(adaptive, '\tlocal objective = HUDNotificationSources.Objective(', '\n\tReact.useEffect(function()\n\t\tif not helpRequested then');
const component = (source, name) => {
  const found = source.match(new RegExp(`local function ${name}\\(props: any\\)[\\s\\S]*?^end`, 'm'));
  if (!found) throw new Error(`Missing legacy component ${name}`);
  return found[0];
};
const componentSources = ['CompletionToast', 'OpeningPhaseStrip', 'PersonalNoticeToast'].map(name => component(foundation, name)).join('\n')
  + '\n' + component(adaptive, 'InstructionPill') + '\nreturn { CompletionToast, OpeningPhaseStrip, PersonalNoticeToast, InstructionPill }';
const completionStart = '\tReact.useEffect(function()\n\t\tif not completionActuallyVisible then';
const completionTimer = region(foundation, completionStart, '\tend, { completionActuallyVisible })') + '\tend, { completionActuallyVisible })';
const completionSeconds = fs.readFileSync('src/shared/Config/FoundationConfig.luau', 'utf8').match(/\bCOMPLETION_TOAST_SECONDS = ([\d.]+)/)?.[1];
if (!completionSeconds) throw new Error('Missing completion timer config');
for (const retained of ['local highlights: { Highlight }', 'Chevron = e(EdgeChevron', 'Interact = e(InteractPulse']) {
  if (!adaptive.includes(retained)) throw new Error(`Retained world guidance missing: ${retained}`);
}
const quote = (value) => `[====[${value}]====]`;
const output = path.resolve('tmp/hud/notification-foundation-tests.luau');
fs.writeFileSync(output, mappingFixture.slice(0, prefixEnd) + `
local subscriptionSource = ${quote(subscriptions)}
local notificationEffectsSource = ${quote(notificationEffects)}
local objectiveEffectsSource = ${quote(objectiveEffects)}
local legacyComponentSource = ${quote(componentSources)}
local completionTimerSource = ${quote(completionTimer)}
local completionSeconds = ${completionSeconds}
` + fs.readFileSync('tools/hud/notification-foundation-tests.luau', 'utf8'));
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
