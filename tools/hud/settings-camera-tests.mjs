import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { runCameraSensitivityTests } from './camera-sensitivity-tests.mjs';

const read = (file) => fs.readFileSync(file, 'utf8').replaceAll('\r\n', '\n');
const region = (source, start, end) => {
  const first = source.indexOf(start);
  const last = source.indexOf(end, first + start.length);
  assert(first >= 0 && last > first, `Missing production region: ${start}`);
  return source.slice(first, last);
};
const callRegion = (source, prefix) => {
  const first = source.indexOf(prefix);
  if (first < 0) return '';
  const opening = source.indexOf('(', first + prefix.length - 1);
  let depth = 0;
  let quote = null;
  for (let index = opening; index < source.length; index += 1) {
    const character = source[index];
    if (quote) {
      if (character === quote && source[index - 1] !== '\\') quote = null;
    } else if (character === '"' || character === "'") quote = character;
    else if (character === '(') depth += 1;
    else if (character === ')' && --depth === 0) return source.slice(first, index + 1);
  }
  throw new Error(`Unclosed production call ${prefix}`);
};

export function runCameraTests() {
  const camera = read('src/client/Controllers/CameraModeController.luau');
  const gate = region(camera, 'local function addCameraImpact(', '\nfunction CameraModeController.Init(');
  const reduced = callRegion(camera, '\tlocalPlayer:GetAttributeChangedSignal("ReducedHudMotion"):Connect(');
  const settings = callRegion(camera, '\tPlayerSettingsClient.Changed:Connect(');
  const fixture = `--!strict
local checks = 0
local function expect(value: boolean, message: string): ()
  assert(value, message)
  checks += 1
end
local function signal(): any
  local callbacks = {}
  return {
    Connect = function(_self: any, callback: (...any) -> ()): any
      table.insert(callbacks, callback)
      return { Disconnect = function(): () end }
    end,
    Fire = function(_self: any, ...: any): ()
      for _, callback in callbacks do callback(...) end
    end,
  }
end
local settings: any = { CameraShake = true }
local attributes: any = { ReducedHudMotion = false }
local reducedChanged = signal()
local PlayerSettingsClient = {
  Get = function(name: string): any return settings[name] end,
  Changed = signal(),
}
local localPlayer = {
  GetAttribute = function(_self: any, name: string): any return attributes[name] end,
  GetAttributeChangedSignal = function(_self: any, _name: string): any return reducedChanged end,
}
local cancelledFocus = 0
local function cancelActiveFocusMoment(_owner: string?): () cancelledFocus += 1 end
local appliedFirstPerson = true
local externalCameraActive = false
local touchPreferred = false
local MINING_PRESENTATION = { CAMERA_BREAK_STRENGTH = 3, CAMERA_KICK_DURATION_SECONDS = 0.2, CAMERA_KICK_TOUCH_MULTIPLIER = 0.5 }
local MELEE_FEEDBACK = { CAMERA_TOUCH_MULTIPLIER = 0.6 }
local RANGED_PRESENTATION = { CAMERA_TOUCH_MULTIPLIER = 0.4 }
local MINING_SHAKE_PHASE_STEP = 0.7
local TAU = math.pi * 2
local miningImpactStrength = 0
local miningImpactElapsed = 0.2
local miningImpactPhase = 0
local CameraModeController = {}
${gate}
${reduced}
${settings}
local function reset(): ()
  miningImpactStrength = 0
  miningImpactElapsed = 0.2
end
local impacts = { CameraModeController.AddMiningImpact, CameraModeController.AddCombatImpact, CameraModeController.AddRangedImpact }
for _, impact in impacts do
  reset()
  settings.CameraShake = false
  impact(1)
  expect(miningImpactStrength == 0 and miningImpactElapsed == 0.2, "CameraShake false blocks every impact funnel")
  settings.CameraShake = true
  impact(1)
  expect(miningImpactStrength == 1 and miningImpactElapsed == 0, "CameraShake true admits impacts")
  PlayerSettingsClient.Changed:Fire("MusicVolume", 0)
  expect(miningImpactStrength == 1, "Unrelated settings preserve active impact")
  settings.CameraShake = false
  PlayerSettingsClient.Changed:Fire("CameraShake", false)
  expect(miningImpactStrength == 0 and miningImpactElapsed == 0.2, "Disabling shake clears active envelope immediately")
  expect(cancelledFocus == 0, "CameraShake does not cancel cinematic focus")
end
settings.CameraShake = true
attributes.ReducedHudMotion = true
for _, impact in impacts do
  reset()
  impact(1)
  expect(miningImpactStrength == 0, "ReducedHudMotion continues to block all impacts")
end
attributes.ReducedHudMotion = false
CameraModeController.AddMiningImpact(1)
attributes.ReducedHudMotion = true
reducedChanged:Fire()
expect(miningImpactStrength == 0 and miningImpactElapsed == 0.2, "Reduced motion clears active envelope")
expect(cancelledFocus == 1, "Existing reduced-motion focus behavior survives")
attributes.ReducedHudMotion = false
settings.CameraShake = nil
CameraModeController.AddMiningImpact(1)
expect(miningImpactStrength == 1, "Uninitialized shake value preserves default enabled behavior")
reset()
appliedFirstPerson = false
CameraModeController.AddMiningImpact(1)
expect(miningImpactStrength == 0, "Third-person guard survives")
appliedFirstPerson = true
externalCameraActive = true
CameraModeController.AddMiningImpact(1)
expect(miningImpactStrength == 0, "External-camera guard survives")
externalCameraActive = false
for _, value in { 0, -1, 0 / 0 } do
  CameraModeController.AddMiningImpact(value)
  expect(miningImpactStrength == 0, "Invalid strengths remain ignored")
end
touchPreferred = true
CameraModeController.AddMiningImpact(2)
expect(miningImpactStrength == 1, "Touch multiplier is retained")
print("PASS " .. checks .. " settings camera assertions")
`;
  const output = path.resolve('tmp/hud-step9/settings-camera-tests.luau');
  fs.mkdirSync(path.dirname(output), { recursive: true });
  fs.writeFileSync(output, fixture);
  const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
  process.stdout.write(result.stdout ?? '');
  process.stderr.write(result.stderr ?? '');
  if (result.error) throw result.error;
  assert.equal(result.status, 0, 'Production camera-impact behavior');

  for (const [file, call, minimum, label] of [
    ['MiningPresentationController', 'AddMiningImpact', 2, 'confirmed mining and predicted mining'],
    ['MeleeController', 'AddCombatImpact', 1, 'melee hits'],
    ['RangedWeaponController', 'AddRangedImpact', 2, 'rifle fire and confirmed hits'],
    ['RaidPresentationController', 'AddCombatImpact', 1, 'raid drops'],
  ]) {
    const source = read(`src/client/Controllers/${file}.luau`);
    assert((source.match(new RegExp(`CameraModeController\\.${call}\\(`, 'g')) ?? []).length >= minimum,
      `${label} must continue through the shared impact gate`);
  }
  console.log('PASS camera integration: all six trigger paths retain the shared gate');
  // Camera Sensitivity (QA hotfix 7): the touch-only turn multiplier.
  const sensitivityChecks = runCameraSensitivityTests();
  return Number(result.stdout.match(/PASS (\d+)/)?.[1] ?? 0) + 4 + sensitivityChecks;
}

if (process.argv[1] && path.resolve(process.argv[1]) === path.resolve('tools/hud/settings-camera-tests.mjs')) runCameraTests();
