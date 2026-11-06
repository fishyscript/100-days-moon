// MiningPresentationController's target hook (GetTarget, OnTargetChanged, SetTarget, Clear),
// which OreHealthBarController follows for the aimed ore. Runs the controller's own
// functions with doubles; listeners must run after the highlight and HUD update.
//
//   node tools/vfx/run-mining-target-tests.mjs
import fs from 'node:fs';
import { spawnSync } from 'node:child_process';

const source = fs.readFileSync('src/client/Controllers/MiningPresentationController.luau', 'utf8');
function slice(startText, endText) {
  const start = source.indexOf(startText);
  const end = source.indexOf(endText, start);
  if (start < 0 || end < 0) throw Error(`Section starting "${startText}" was not found`);
  return source.slice(start, end);
}
const hook = slice('local function notifyTargetChanged(): ()', '\n-- InteractionController calls this only on a full miss');
const clear = slice('function MiningPresentationController.Clear()', '\nfunction MiningPresentationController.Init()');

const body = `
local checks = 0
local function expect(value, message)
 checks += 1
 assert(value, message)
end
local MiningPresentationController = {}
local currentTarget = nil
local targetListeners = {}
local pendingPredictions = { [1] = true }
local initialized = false
local readyLog = {}
local targetHighlight = { Adornee = nil, Enabled = false }
local HelmetVisorHUDController = { SetMiningTargetReady = function(ready) table.insert(readyLog, ready) end }
local Workspace = {}
local function node(inWorkspace)
 return { IsDescendantOf = function(_self, ancestor) return inWorkspace and ancestor == Workspace end }
end
${hook}
${clear}

local calls = 0
local seenAdornee = "unset"
MiningPresentationController.OnTargetChanged(function()
 calls += 1
 seenAdornee = targetHighlight.Adornee
end)
local a, b, loose = node(true), node(true), node(false)

-- Before Init: listeners still hear changes; the highlight is untouched.
MiningPresentationController.SetTarget(a)
expect(calls == 1 and MiningPresentationController.GetTarget() == a, "SetTarget notifies and GetTarget reads it")
expect(targetHighlight.Adornee == nil and #readyLog == 0, "No highlight before Init")
MiningPresentationController.SetTarget(a)
expect(calls == 1, "The same target does not notify again")
MiningPresentationController.SetTarget(loose)
expect(calls == 2 and MiningPresentationController.GetTarget() == nil, "A target outside Workspace reads as nil")
MiningPresentationController.SetTarget(nil)
expect(calls == 2, "nil after nil does not notify")

-- After Init: the highlight and HUD update before listeners run.
initialized = true
MiningPresentationController.SetTarget(b)
expect(calls == 3 and seenAdornee == b, "Listeners see the highlight already on the new target")
expect(targetHighlight.Enabled == true and readyLog[#readyLog] == true, "Highlight and HUD follow the target")

-- Clear notifies only when there was a target, after clearing the highlight.
MiningPresentationController.Clear()
expect(calls == 4 and seenAdornee == nil, "Clear notifies after clearing the highlight")
expect(MiningPresentationController.GetTarget() == nil and next(pendingPredictions) == nil, "Clear resets state")
MiningPresentationController.Clear()
expect(calls == 4, "Clear without a target does not notify")

-- A failing listener cannot leave the highlight on the old target.
MiningPresentationController.OnTargetChanged(function() error("listener failed") end)
local ok = pcall(MiningPresentationController.SetTarget, a)
expect(not ok, "The failing listener's error surfaces")
expect(targetHighlight.Adornee == a and targetHighlight.Enabled == true, "Highlight moved before the listener failed")

print(\`PASS\\t{checks}\\tmining target hook checks\`)
`;
fs.mkdirSync('tmp/mining-feedback', { recursive: true });
const file = 'tmp/mining-feedback/target-tests.luau';
fs.writeFileSync(file, body);
const result = spawnSync('tmp/class-integration/luau-cli/luau.exe', [file], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
