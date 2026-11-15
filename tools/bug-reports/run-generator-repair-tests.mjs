// GeneratorRepairSystem (docs/specs/generator-health-and-oxygen-bubble.md): the real module runs
// against engine doubles. Checks the prompt's visibility and text, hold tracking, and that each
// tick re-validates the holder (participant, acting, in range) before calling RepairGenerator.
// Also the Repair Hammer ownership (docs/specs/repair-hammer.md): grant, refusals, and the
// attribute clearing on death and on leaving.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const source = fs.readFileSync('src/server/Systems/GeneratorRepairSystem.luau', 'utf8').replaceAll('\r\n', '\n');
const gameConfig = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8').replaceAll('\r\n', '\n');
const health = gameConfig.slice(gameConfig.indexOf('\tGENERATOR = {')).match(/\n\t\tHEALTH = (\{[\s\S]*?\n\t\t\}),/)?.[1];
if (!health) throw Error('Missing GENERATOR.HEALTH');
if (source.includes(']====]')) throw Error('Conflicting delimiter');

const code = `--!strict
local checks = 0
local function expect(ok: boolean, message: string): () checks += 1; assert(ok, 'Generator repair: '..message) end
local function signal()
 local handlers = {}
 return {
  Connect = function(_, fn) table.insert(handlers, fn); return { Disconnect = function() end } end,
  Fire = function(_, ...) for _, fn in handlers do fn(...) end end,
 }
end
local HEALTH = ${health}
local GameConfig = { GENERATOR = { HEALTH = HEALTH, FIRST_ACTIVE_LEVEL = 1 } }
local attributeSignals = {}
local Workspace = {}
function Workspace:GetAttributeChangedSignal(name) attributeSignals[name] = attributeSignals[name] or signal(); return attributeSignals[name] end
local marker = { Name = 'GeneratorMarker', Position = Vector3.new(0, 0, 0) }
function marker:IsA(class) return class == 'BasePart' end
local gameMap = {}
function gameMap:FindFirstChild(name) return if name == 'GeneratorMarker' then marker else nil end
function Workspace:FindFirstChild(name) return if name == 'GameMap' then gameMap else nil end
local prompts = {}
local Instance = { new = function(class)
 assert(class == 'ProximityPrompt')
 local prompt = { PromptButtonHoldBegan = signal(), PromptButtonHoldEnded = signal(), Triggered = signal() }
 table.insert(prompts, prompt)
 return prompt
end }
local playersList = {}
local Players = { PlayerRemoving = signal(), PlayerAdded = signal() }
function Players:GetPlayers() return playersList end
local function newPlayer(id, position)
 local root = { Position = position }
 function root:IsA(class) return class == 'BasePart' end
 local character = {}
 function character:FindFirstChild(name) return if name == 'HumanoidRootPart' then root else nil end
 local attributes, signals = {}, {}
 local player = { UserId = id, Parent = Players, Character = character, root = root, acting = true, participant = true, alive = true }
 function player:GetAttribute(name) return attributes[name] end
 function player:SetAttribute(name, value)
  attributes[name] = value
  if signals[name] then signals[name]:Fire() end
 end
 function player:GetAttributeChangedSignal(name) signals[name] = signals[name] or signal(); return signals[name] end
 return player
end
local runActive, runStateSignal = true, signal()
local RunState = {
 IsActive = function() return runActive end,
 IsParticipant = function(p) return p.participant end,
 IsPlayerAliveInRun = function(p) return p.participant and p.alive end,
 CanPlayerAct = function(p, action) assert(action == nil, 'world interaction'); return p.acting end,
 OnStateChanged = function(fn) return runStateSignal:Connect(fn) end,
}
local level, healthNow, maxHealth, critical = 2, 450, 450, false
local repairs = {}
local ShieldGenerator = {
 GetLevel = function() return level end,
 GetHealth = function() return healthNow end,
 GetMaxHealth = function() return maxHealth end,
 IsCritical = function() return critical end,
 GetShieldCenter = function() return Vector3.new(0, 0, 0) end,
 RepairGenerator = function(player, seconds) table.insert(repairs, { player = player, seconds = seconds }); return 1 end,
}
local chunk = assert(loadstring([====[${source}]====], 'GeneratorRepairSystem'))
setfenv(chunk, setmetatable({
 game = { GetService = function(_, name) return if name == 'Players' then Players elseif name == 'Workspace' then Workspace else {} end },
 require = function(target) return target end,
 script = { Parent = { RunState = RunState, ShieldGenerator = ShieldGenerator } },
 Instance = Instance,
}, { __index = getfenv() }))
-- The module requires ReplicatedStorage.Shared.Config.GameConfig: route it to the fixture.
local env = getfenv(chunk)
env.game = { GetService = function(_, name)
 if name == 'Players' then return Players elseif name == 'Workspace' then return Workspace end
 return { Shared = { Config = { GameConfig = GameConfig } } }
end }
local System = chunk()
local function notify() for _, name in { HEALTH.ATTRIBUTES.HEALTH, HEALTH.ATTRIBUTES.MAX_HEALTH, HEALTH.ATTRIBUTES.CRITICAL } do if attributeSignals[name] then attributeSignals[name]:Fire() end end end

local preJoined = newPlayer(9, Vector3.new(0, 0, 0))
preJoined:SetAttribute(HEALTH.ATTRIBUTES.HAS_REPAIR_HAMMER, true)
table.insert(playersList, preJoined)
System.Init()
expect(preJoined:GetAttribute(HEALTH.ATTRIBUTES.HAS_REPAIR_HAMMER) == false, 'players already in the server are bound at Init')
local prompt = prompts[1]
expect(prompt ~= nil and prompt.Parent == marker, 'the prompt sits on the generator marker')
expect(prompt.ActionText == HEALTH.PROMPT.ACTION_TEXT and prompt.ObjectText == HEALTH.PROMPT.OBJECT_TEXT, 'prompt text')
expect(prompt.HoldDuration == HEALTH.PROMPT.HOLD_DURATION_SECONDS and prompt.MaxActivationDistance == HEALTH.REPAIR_RANGE_STUDS, 'prompt hold and range')
expect(prompt.Enabled == false, 'a full generator shows no prompt')
healthNow = 200; notify()
expect(prompt.Enabled == true, 'a damaged generator shows the prompt')
critical = true; notify()
expect(prompt.ActionText == HEALTH.PROMPT.CRITICAL_ACTION_TEXT, 'critical reads Repair Now!')
critical = false; notify()
expect(prompt.ActionText == HEALTH.PROMPT.ACTION_TEXT, 'back to Repair after recovery')

local near = newPlayer(1, Vector3.new(5, 0, 0))
local far = newPlayer(2, Vector3.new(HEALTH.REPAIR_RANGE_STUDS + 1, 0, 0))
prompt.PromptButtonHoldBegan:Fire(near)
prompt.PromptButtonHoldBegan:Fire(far)
System.Tick(HEALTH.REPAIR_TICK_SECONDS)
expect(#repairs == 1 and repairs[1].player == near and repairs[1].seconds == HEALTH.REPAIR_TICK_SECONDS, 'only an in-range holder repairs')
System.Tick(HEALTH.REPAIR_TICK_SECONDS)
expect(#repairs == 2, 'holding keeps repairing every tick')
near.root.Position = Vector3.new(HEALTH.REPAIR_RANGE_STUDS + 5, 0, 0)
System.Tick(HEALTH.REPAIR_TICK_SECONDS)
expect(#repairs == 2, 'walking out of range stops the repair')
near.root.Position = Vector3.new(3, 0, 0)
System.Tick(HEALTH.REPAIR_TICK_SECONDS)
expect(#repairs == 2, 'a dropped holder must hold again')
prompt.PromptButtonHoldBegan:Fire(near)
near.acting = false
System.Tick(HEALTH.REPAIR_TICK_SECONDS)
expect(#repairs == 2, 'a player who cannot act (dead, crafting, cinematic) does not repair')
near.acting = true
prompt.PromptButtonHoldBegan:Fire(near)
prompt.PromptButtonHoldEnded:Fire(near)
System.Tick(HEALTH.REPAIR_TICK_SECONDS)
expect(#repairs == 2, 'letting go stops the repair')
prompt.PromptButtonHoldBegan:Fire(near)
near.participant = false
System.Tick(HEALTH.REPAIR_TICK_SECONDS)
expect(#repairs == 2, 'non-participants never repair')
near.participant = true
prompt.PromptButtonHoldBegan:Fire(near)
runActive = false
System.Tick(HEALTH.REPAIR_TICK_SECONDS)
expect(#repairs == 2, 'no repairs once the run ends')
runActive = true
prompt.PromptButtonHoldBegan:Fire(near)
healthNow = 450; notify()
System.Tick(HEALTH.REPAIR_TICK_SECONDS)
expect(prompt.Enabled == false and #repairs == 2, 'a repaired generator hides the prompt and clears holders')

-- Repair Hammer ownership.
local HAMMER = HEALTH.ATTRIBUTES.HAS_REPAIR_HAMMER
local smith = newPlayer(4, Vector3.new(0, 0, 0))
Players.PlayerAdded:Fire(smith)
expect(smith:GetAttribute(HAMMER) == false, 'a joining player starts without a hammer')
expect(System.CanReceiveHammer(smith) and not System.HasHammer(smith), 'a living participant can receive one')
expect(System.TryGrantHammer(smith) and System.HasHammer(smith), 'using the output grants the hammer')
expect(not System.CanReceiveHammer(smith) and not System.TryGrantHammer(smith), 'one hammer per player')
smith:SetAttribute('IsAlive', true)
expect(System.HasHammer(smith), 'staying alive keeps it')
smith:SetAttribute('IsAlive', false)
expect(not System.HasHammer(smith), 'death clears the hammer')
smith.alive = false
expect(not System.TryGrantHammer(smith), 'the dead cannot receive one')
smith.alive = true
smith.participant = false
expect(not System.TryGrantHammer(smith), 'non-participants cannot receive one')
smith.participant = true
expect(System.TryGrantHammer(smith), 'a respawned participant can own one again')
Players.PlayerRemoving:Fire(smith)
expect(not System.HasHammer(smith), 'leaving clears the hammer')
smith.Parent = nil
expect(not System.TryGrantHammer(smith), 'a departed player cannot receive one')
print('PASS '..checks..' generator repair prompt and tick checks')
`;
const file = path.resolve('tmp/bug-reports/generator-repair-tests.luau');
fs.mkdirSync(path.dirname(file), { recursive: true });
fs.writeFileSync(file, code.replace(/Vector3\.new\(/g, 'vector3('));
const prelude = `local function vector3(x,y,z) local v = {X=x,Y=y,Z=z}; return setmetatable(v, {__sub=function(a,b) return vector3(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end, __index=function(t,k) if k=='Magnitude' then return math.sqrt(t.X*t.X+t.Y*t.Y+t.Z*t.Z) end end}) end\nlocal Vector3 = { new = vector3 }\n`;
fs.writeFileSync(file, prelude + fs.readFileSync(file, 'utf8'));
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
