import assert from 'node:assert/strict';
import fs from 'node:fs';
import { runAudioTests } from './settings-audio-tests.mjs';
import { runGraphicsTests } from './settings-graphics-tests.mjs';
import { runCameraTests } from './settings-camera-tests.mjs';

let assertions = runAudioTests() + runGraphicsTests() + runCameraTests();
const read = (file) => fs.readFileSync(file, 'utf8');
for (const place of ['src/client/init.client.luau', 'src/lobby/client/init.client.luau']) {
  const source = read(place);
  for (const module of ['AudioMixer', 'GraphicsQuality']) {
    assert.equal((source.match(new RegExp(`${module}\\.Start\\(\\)`, 'g')) ?? []).length, 1, `${place} starts ${module} once`);
    assert(source.indexOf(`${module}.Start()`) < source.indexOf('local controllersFolder'), `${place} starts ${module} before controller creation/playback`);
    assertions += 2;
  }
}

// These contracts supplement runtime module tests: each visual owner must use the shared mask.
for (const [file, hooks] of [
  ['Controllers/RevealBoundaryController.luau', ['GraphicsQuality.SuppressInPerformanceMode(emitter)', 'GraphicsQuality.SetEnabled(', 'dustEmitters[index]']],
  ['NightSkyGFX.client.luau', ['if GraphicsQuality.IsOn() then', 'GraphicsQuality.Changed:Connect(', 'shootingStarFolder:ClearAllChildren()', 'not SHOOTING_CONFIG.ENABLED or GraphicsQuality.IsOn()']],
  ['Controllers/CrimsonPulseController.luau', ['GraphicsQuality.SuppressInPerformanceMode(light)', 'GraphicsQuality.Changed:Connect(', 'local visible = not GraphicsQuality.IsOn()', 'GraphicsQuality.SetEnabled(vein.light, visible)', 'vein.part.Color = vein.originalColor']],
  ['Controllers/MeleeController.luau', ['GraphicsQuality.SuppressInPerformanceMode(', 'GraphicsQuality.SetEnabled(trail, enabled)', 'character.DescendantAdded:Connect(observeToolTrail)']],
  ['Modules/RangedShotPresentation.luau', ['GraphicsQuality.SuppressInPerformanceMode(light)', 'GraphicsQuality.SetEnabled(slot.light, true)', 'GraphicsQuality.SetEnabled(slot.light, false)']],
  ['Controllers/CampConstructionController.luau', ['GraphicsQuality.SetConstructionHidden(state.instance, hidden)', 'GraphicsQuality.GetEnabled(instance)', 'setEffectHidden(effect, stage ~= "Visible")']],
  ['Controllers/RaidPresentationController.luau', ['GraphicsQuality.GetEnabled(bloom) == true', 'GraphicsQuality.SetEnabled(bloom.instance, bloom.enabled)', 'GraphicsQuality.SetEnabled(bloom.instance, true)']],
  ['Controllers/POILODController.luau', ['if GraphicsQuality.IsOn() then HUDConfig.PERFORMANCE.POI_LOD_NEAR_STUDS else nil', 'selected = 0', 'clone:PivotTo(root.CFrame)']],
]) {
  const source = read(`src/client/${file}`);
  for (const hook of hooks) {
    assert(source.includes(hook), `${file}: missing quality integration ${hook}`);
    assertions += 1;
  }
}
for (const module of ['AudioMixer', 'GraphicsQuality']) {
  const source = read(`src/shared/Modules/${module}.luau`);
  assert(source.startsWith('--!strict'), `${module} must remain strict`);
  assert(!/RunService\.(Heartbeat|RenderStepped)|RunService:(BindToRenderStep)|while\s+true|task\.wait\(/.test(source), `${module} uses events rather than continuous work`);
  assertions += 2;
}
console.log(`PASS ${assertions} settings-effects assertions (offline production behavior and integration contracts)`);
