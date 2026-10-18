import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Load the real controller with offline engine doubles. Expose private selection
// and tag membership only in this test bundle; production exports stay unchanged.
const source = fs.readFileSync('src/client/Controllers/EnemyHUDController.luau', 'utf8');
const instrumented = source.replace(/return EnemyHUDController\s*$/, `
return { Controller = EnemyHUDController, Choose = chooseTarget, Enemies = enemies }
`);
if (instrumented === source) throw Error('Controller return not found');
const bundle = `--!strict
local source = [====[${instrumented}]====]
local now = 10
local diagnostics = false
local studio = true
local logs = {}
local config = {
	ENEMIES = { HUD = { FOCUS_HOLD_SECONDS = 2, MAX_THREAT_DISTANCE_STUDS = 50 } },
	MELEE = { DIAGNOSTICS_ATTRIBUTE_NAME = "QA_MeleeDiagnostics" },
}
local function node(name)
	return setmetatable({ Name = name }, {
		__index = function(_, key)
			return node(key)
		end,
	})
end
local workspace = {
	GetAttribute = function()
		return diagnostics
	end,
}
local localRoot = {
	Position = 0,
	IsA = function()
		return true
	end,
}
local services = {
	Workspace = workspace,
	Players = { LocalPlayer = { UserId = 7, Character = {
		FindFirstChild = function()
			return localRoot
		end,
	} } },
	RunService = {
		IsStudio = function()
			return studio
		end,
	},
}
local function loadController()
	local chunk = assert(loadstring(source, "EnemyHUDController"))
	setfenv(
		chunk,
		setmetatable({
			game = {
				GetService = function(_, name)
					return services[name] or node(name)
				end,
			},
			require = function(ref)
				return if ref.Name == "GameConfig" then config else {}
			end,
			os = {
				clock = function()
					return now
				end,
			},
			print = function(message)
				table.insert(logs, message)
			end,
		}, { __index = getfenv() })
	)
	return chunk()
end
local function enemy(name, distance)
	local humanoid = { Health = 75, MaxHealth = 100 }
	local model = { Name = name, alive = true, tagged = true, dead = false, humanoid = humanoid }
	function model:IsDescendantOf(_)
		return self.alive
	end
	function model:GetAttribute(key)
		return if key == "EnemyDead" then self.dead elseif key == "TargetUserId" then 7 else nil
	end
	function model:FindFirstChildOfClass(_)
		return self.humanoid
	end
	function model:FindFirstChild(_)
		return {
			Position = setmetatable({}, {
				__sub = function()
					return { Magnitude = distance }
				end,
			}),
			IsA = function()
				return true
			end,
		}
	end
	return model
end
local cases = 0
local function expect(actual, expected, label)
	assert(actual == expected, label)
	cases += 1
end
local function scene()
	now = 10
	local state = loadController()
	local aim, hit, threat = enemy("Aim", 8), enemy("Hit", 6), enemy("Threat", 3)
	state.Enemies[aim], state.Enemies[hit], state.Enemies[threat] = true, true, true
	state.Controller.SetAimTarget(aim)
	return state, aim, hit, threat
end
local state, aim, hit, threat = scene()
state.Controller.Focus(hit, nil, true)
expect(state.Choose(), hit, "accepted melee must override different valid aim")
now = 11.999
expect(state.Choose(), hit, "accepted focus lasts through hold window")
now = 12
expect(state.Choose(), hit, "hold boundary remains inclusive")
now = 12.001
expect(state.Choose(), aim, "expired melee focus falls back to aim")
state.Controller.SetAimTarget(nil)
expect(state.Choose(), threat, "expired focus falls back to nearest threat")

state, aim, hit, threat = scene()
state.Controller.Focus(hit)
expect(state.Choose(), aim, "ordinary focus stays below aim")
state.Controller.SetAimTarget(nil)
expect(state.Choose(), hit, "ordinary focus stays above nearest threat")
now = 13
expect(state.Choose(), threat, "ordinary focus still expires")

for _, invalidation in { "dead", "health", "removed", "untagged", "noHumanoid" } do
	state, aim, hit, threat = scene()
	state.Controller.Focus(hit, nil, true)
	if invalidation == "dead" then
		hit.dead = true
	elseif invalidation == "health" then
		hit.humanoid.Health = 0
	elseif invalidation == "removed" then
		hit.alive = false
	elseif invalidation == "untagged" then
		state.Enemies[hit] = nil
	else
		hit.humanoid = nil
	end
	expect(state.Choose(), aim, invalidation .. " melee target falls back to aim")
	state.Controller.SetAimTarget(nil)
	expect(state.Choose(), threat, invalidation .. " melee target falls back to threat")
end

state, aim, hit, threat = scene()
state.Controller.Focus(hit, nil, true)
now = 11
state.Controller.Focus(threat, 5)
expect(state.Choose(), hit, "ordinary focus cannot interrupt accepted melee window")
now = 12.001
expect(state.Choose(), aim, "ordinary focus does not extend melee priority")
state.Controller.SetAimTarget(nil)
expect(state.Choose(), threat, "ordinary focus survives beneath melee priority")

state, aim, hit, threat = scene()
state.Controller.Focus(hit, nil, true)
now = 11
state.Controller.Focus(threat, nil, true)
expect(state.Choose(), threat, "new accepted melee replaces previous hit")
now = 12.5
expect(state.Choose(), threat, "new accepted melee refreshes hold")
now = 13.001
expect(state.Choose(), aim, "refreshed melee hold expires")
state.Controller.Focus(nil, nil, true)
expect(state.Choose(), aim, "invalid accepted focus cannot gain priority")

state, aim, hit, threat = scene()
state.Controller.Focus(hit, 0.5, true)
now = 10.501
expect(state.Choose(), aim, "explicit hold duration is respected")

diagnostics = true
state, aim, hit, threat = scene()
state.Controller.Focus(hit, nil, true)
expect(
	string.find(logs[#logs], 'selected="Hit" selectedHealth=75.00/100.00', 1, true) ~= nil,
	true,
	"H diagnostic reports actual chosen hit"
)
expect(
	string.find(logs[#logs], "displayed=nil", 1, true) ~= nil,
	true,
	"H diagnostic does not claim a rendered panel before render"
)
local count = #logs
studio = false
state.Controller.Focus(hit, nil, true)
expect(#logs, count, "H diagnostic stays Studio-only")
print("EnemyHUDSelectionTests PASS", cases)
`;

const output = 'tmp/qa/enemy-hud-selection-tests.luau';
fs.mkdirSync(path.dirname(output), { recursive: true });
fs.writeFileSync(output, bundle);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
if (result.error) console.error(result.error.message);
process.exitCode = result.status ?? 1;
