// Runs the production DayOneLessons hook (tutorial overhaul Part 2) with the real config,
// TutorialRules and DayOneLessonRules, against engine and React doubles: the 0.25 s loop,
// done-mark timing, pauses, Guide Me off, and the save command's order and retries.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const sources = {};
for (const directory of ['src/shared/Config', 'src/shared/Modules']) {
  for (const file of fs.readdirSync(directory)) {
    if (file.endsWith('.luau')) sources[file.slice(0, -5)] = fs.readFileSync(`${directory}/${file}`, 'utf8');
  }
}
sources.DayOneLessons = fs.readFileSync('src/shared/UI/Foundation/DayOneLessons.luau', 'utf8');

const fixture = String.raw`
local vectorMT = {}
local function vec(x, y, z) return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, vectorMT) end
vectorMT.__add = function(a, b) return vec(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
vectorMT.__sub = function(a, b) return vec(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
vectorMT.__unm = function(a) return vec(-a.X, -a.Y, -a.Z) end
vectorMT.__mul = function(a, b) if type(a) == 'number' then return vec(b.X * a, b.Y * a, b.Z * a) end return if type(b) == 'number' then vec(a.X * b, a.Y * b, a.Z * b) else vec(a.X * b.X, a.Y * b.Y, a.Z * b.Z) end
vectorMT.__div = function(a, b) return vec(a.X / b, a.Y / b, a.Z / b) end
vectorMT.__index = function(a, k) if k == 'Magnitude' then return math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z) end if k == 'Unit' then return a / a.Magnitude end end
local clock = 0
local threads = {}
local taskStub = { cancel = coroutine.close }
function taskStub.spawn(fn)
 local thread = coroutine.create(fn); table.insert(threads, thread)
 local ok, err = coroutine.resume(thread); assert(ok, err); return thread
end
function taskStub.wait() coroutine.yield() end
function taskStub.delay() error('DayOneLessons must not use task.delay') end
-- One loop tick: the clock moves on by the refresh interval and every waiting loop resumes.
local function step(seconds)
 clock += seconds or 0.25
 for _, thread in table.clone(threads) do
  if coroutine.status(thread) == 'suspended' then local ok, err = coroutine.resume(thread); assert(ok, err) end
 end
end
local nodes = {}
local function node(name)
 if not nodes[name] then nodes[name] = setmetatable({ Name = name, Value = 0, WaitForChild = function(_, child) return node(child) end }, { __index = function(_, key) return node(key) end }) end
 return nodes[name]
end
local function instance()
 local value = { attributes = {}, children = {} }
 function value:GetAttribute(name) return self.attributes[name] end
 function value:FindFirstChild(name) return self.children[name] end
 return value
end
local localPlayer = instance()
local Workspace = instance()
local gameMap = instance(); Workspace.children.GameMap = gameMap
local marker = instance(); gameMap.children.GeneratorMarker = marker
marker.attributes.Level = 1
marker.attributes.IsActive = true
localPlayer.attributes.IsInsideShield = true
local deliveryListeners = {}
-- The tutorial astronaut: tagged while in Workspace, gone from the tag list while stored.
local astronaut = instance()
function astronaut:IsDescendantOf(parent) return parent == Workspace end
local astronautsTagged = {}
-- Loose and carried ore pieces (WorldItem tag) for the mine and pick-up steps.
local worldItems = {}
localPlayer.UserId = 7
local function orePiece(attributes)
 local piece = instance()
 piece.attributes = attributes
 piece.attributes.ItemType = 'Iron_Fragment'
 function piece:IsDescendantOf(parent) return parent == Workspace end
 table.insert(worldItems, piece)
 return piece
end
local sent, published, fired = {}, {}, {}
local quiet = nil
local cache = {
 Network = { Packets = { GeneratorFuelBurst = { listen = function(fn) table.insert(deliveryListeners, fn) end, getListeners = function() return deliveryListeners end } } },
 FoundationNetwork = { TutorialCommandAction = { CompleteDayOneLessons = 7 }, Packets = { TutorialCommand = { send = function(value) table.insert(sent, { action = value.action, at = clock }) end } } },
 HUDNotificationSources = { LessonPayoff = function(id) return { id = id } end, Publish = function(value) table.insert(published, { id = value.id, at = clock }) end },
 GuidancePayoffs = { Fire = function(id) table.insert(fired, id) end },
 HUDNotifications = { SetQuietMode = function(active) quiet = active end },
 UpgradeCatalog = { GetOxygenTierAttributeName = function() return 'OxygenCapacityTier' end },
}
-- React: one component's hooks; an effect reruns when its dependencies change, after cleanup.
local hooks, hookIndex, dirty = {}, 0, false
local React = {}
local function hook() hookIndex += 1; hooks[hookIndex] = hooks[hookIndex] or {}; return hooks[hookIndex] end
function React.useState(value)
 local h = hook(); if not h.init then h.init = true; h.value = value end
 return h.value, function(nextValue) if h.value ~= nextValue then h.value = nextValue; dirty = true end end
end
function React.useRef(value) local h = hook(); if not h.ref then h.ref = { current = value } end; return h.ref end
function React.useEffect(fn, deps)
 local h = hook(); local same = h.deps ~= nil and #h.deps == #deps
 if same then for i = 1, #deps do if h.deps[i] ~= deps[i] then same = false end end end
 if not same then h.pending = fn; h.nextDeps = deps end
end
cache.React = React
local loadModule
loadModule = function(ref)
 local name = if type(ref) == 'string' then ref else ref.Name
 if cache[name] ~= nil then return cache[name] end
 local chunk = assert(loadstring(assert(sources[name], name), name))
 setfenv(chunk, setmetatable({
  game = { GetService = function(_, service)
   if service == 'Players' then return { LocalPlayer = localPlayer } elseif service == 'Workspace' then return Workspace end
   if service == 'CollectionService' then return { GetTagged = function(_, tag) return if tag == 'WorldItem' then worldItems else astronautsTagged end } end
   return node(service)
  end },
  script = node(name), require = loadModule, task = taskStub, os = { clock = function() return clock end },
  Vector3 = { new = vec, zero = vec(), one = vec(1, 1, 1), yAxis = vec(0, 1, 0), xAxis = vec(1, 0, 0), zAxis = vec(0, 0, 1) }, Vector2 = { new = vec, zero = vec(), one = vec(1, 1) },
  Color3 = { new = function(...) return { ... } end, fromRGB = function(...) return { ... } end },
  UDim2 = { new = function(...) return { ... } end, fromOffset = function(...) return { ... } end, fromScale = function(...) return { ... } end },
  UDim = { new = function(...) return { ... } end }, Enum = node('Enum'), Font = { new = function() return {} end },
  TweenInfo = { new = function(...) return { ... } end }, NumberRange = { new = function(...) return { ... } end },
  NumberSequence = { new = function(...) return { ... } end }, NumberSequenceKeypoint = { new = function(...) return { ... } end },
  ColorSequence = { new = function(...) return { ... } end }, ColorSequenceKeypoint = { new = function(...) return { ... } end },
  CFrame = { new = function(...) return { ... } end, identity = {}, Angles = function(...) return { ... } end, fromEulerAnglesXYZ = function(...) return { ... } end },
 }, { __index = getfenv() }))
 cache[name] = chunk(); return cache[name]
end
local GameConfig = loadModule('GameConfig')
local TUTORIAL = GameConfig.FOUNDATION.TUTORIAL
local LESSONS = TUTORIAL.DAY_ONE_LESSONS
local useDayOneLessons = loadModule('DayOneLessons')
local DayOneLessonRules = loadModule('DayOneLessonRules')
-- Only a few payoffs show text (2026-11-21); a hidden one waits a short beat, not the full gap.
local fuelHold = DayOneLessonRules.PayoffHoldSeconds('FuelGenerator')
local enabled, paused, mask = true, false, 0
local quietEligible = true
local view
local function render()
 local attempts = 0
 repeat
  dirty = false; hookIndex = 0
  view = useDayOneLessons(enabled, paused, mask, quietEligible)
  for _, h in hooks do
   if h.pending then
    if h.cleanup then h.cleanup() end
    local fn = h.pending; h.pending = nil; h.deps = h.nextDeps; h.cleanup = fn()
   end
  end
  attempts += 1; assert(attempts < 10, 'render loop')
 until not dirty
end
local function tick(seconds) step(seconds); render() end
local cases = 0
local function check(value, message) cases += 1; assert(value, message) end
local function lastFired() return fired[#fired] end

render()
check(view.step == nil, 'no lesson before the bracelet')
check(quiet == true, 'a player without the lessons gets a quiet screen')
quietEligible = false; render()
check(quiet == false, 'Guide Me off, or the save not known yet, is never quiet')
quietEligible = true; render()
Workspace.attributes[TUTORIAL.GOAL_LADDER.DAY_ATTRIBUTE_NAME] = LESSONS.QUIET_LAST_DAY + 1; render()
check(quiet == false, 'quiet ends after QUIET_LAST_DAY even with lessons left')
Workspace.attributes[TUTORIAL.GOAL_LADDER.DAY_ATTRIBUTE_NAME] = 1; render()
check(quiet == true, 'quiet through the first days')
check(fuelHold < LESSONS.PAYOFF_SECONDS and DayOneLessonRules.PayoffHoldSeconds('DomeAirOutside') == LESSONS.PAYOFF_SECONDS, 'a hidden payoff waits less than a shown one')
localPlayer.attributes[GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME] = true
tick()
-- The ore lessons in small steps (docs/specs/day-one-ore-steps.md): mine, pick up, store one.
local function tickUntil(predicate, limit)
 for _ = 1, limit do if predicate() then return true end; tick() end
 return predicate()
end
check(view.step == 'MineOre', 'the bracelet starts the mine-ore lesson')
orePiece({ State = 'World', SpawnSourceUserId = 999 }); tick()
check(view.step == 'MineOre', "another player's dropped piece isn't mining")
local mined = orePiece({ State = 'World', SpawnSourceUserId = 7 }); tick()
check(view.step == nil and view.completedCueId == 'LessonMineOre', 'a piece from your own swing finishes Mine Ore')
check(tickUntil(function() return view.step == 'PickUpOre' end, 40), 'Pick Up Ore follows')
check(clock < 30, 'quick steps follow each other without the long gap')
mined.attributes.State = 'Dragged'; mined.attributes.DragOwnerUserId = 7; tick()
check(view.step == nil and view.completedCueId == 'LessonPickUpOre', 'carrying a piece finishes Pick Up Ore')
check(tickUntil(function() return view.step == 'StoreOre' end, 40), 'Store Ore follows')
check(view.stored == 0, 'nothing is stored yet')
table.clear(published); table.clear(fired)
localPlayer.attributes.SackCount = 1; localPlayer.attributes.SackOreCount = 0; tick()
check(view.step == 'StoreOre' and view.stored == 0, 'the starting ration in the bracelet is not stored ore')
table.remove(worldItems, table.find(worldItems, mined))
localPlayer.attributes.SackCount = 2; localPlayer.attributes.SackOreCount = 1; tick()
check(view.step == nil and view.completedCueId == 'LessonStoreOre', 'storing one ends the card and marks it done')
check(#published == 0, 'the payoff waits for the done mark')
tick(); tick()
check(#published == 0, 'still inside the done mark')
tick()
check(#published == 1 and published[1].id == 'StoreOre' and lastFired() == 'StoreOre', 'the payoff shows after the done mark')
check(clock - 0.75 >= TUTORIAL.GUIDANCE_STYLE.STEP_DONE_SECONDS - 1e-9, 'not before the done mark has shown')
-- A pause that starts during the done mark holds the payoff, and the next card waits after it.
tick(LESSONS.PAYOFF_SECONDS)
check(view.step == 'FuelGenerator', 'the fuel card follows the gap')
for _, listener in deliveryListeners do listener() end
tick()
check(view.completedCueId == 'LessonFuelGenerator' and view.step == nil, 'a delivery finishes the fuel lesson')
-- As in the Studio playtest: a raid holds the payoff and empties the generator, so the shield
-- is down and IsInsideShield reads false with the player still inside.
paused = true; render()
marker.attributes.IsActive = false; localPlayer.attributes.IsInsideShield = false
tick(); tick(); tick(); tick(LESSONS.PAYOFF_SECONDS)
check(#published == 1 and view.step == nil, 'a pause holds the payoff, and the next card behind it')
paused = false; render()
check(view.step == nil, 'no card shows ahead of the held payoff')
tick()
check(#published == 2 and published[2].id == 'FuelGenerator', 'the held payoff shows when the pause ends')
check(view.step == nil and view.busy, 'the next card still waits so the payoff is read')
tick(); tick(fuelHold - 0.5)
check(#published == 2 and view.step == nil, 'no second payoff on the heels of the first')
tick(0.5)
check(view.step == 'OxygenCapacity', 'the oxygen lesson starts a full gap after the held payoff')
localPlayer.attributes.OxygenCapacityTier = 1; tick()
check(view.completedCueId == 'LessonOxygenCapacity', 'the oxygen tank finishes its lesson')
tick(1)
check(#published == 3 and published[3].id == 'OxygenCapacity', 'the oxygen payoff shows')
tick(LESSONS.PAYOFF_SECONDS)
check(view.step == 'LeaveShield', 'the dome lesson follows the oxygen tank')
tick(); tick()
check(#published == 3 and view.step == 'LeaveShield', 'a collapsed shield is not stepping outside')
marker.attributes.IsActive = true; localPlayer.attributes.IsInsideShield = true; tick()
check(view.step == 'LeaveShield' and view.busy, 'a lesson in progress keeps other hints away')
localPlayer.attributes.IsInsideShield = false; tick()
check(view.completedCueId == 'LessonLeaveShield', 'stepping out finishes the first half')
enabled = false; render()
check(view.step == nil, 'Guide Me off clears the lessons')
tick(); tick(); tick(); tick()
check(#published == 3, 'Guide Me off drops the waiting payoff')
enabled = true; render(); tick(LESSONS.PAYOFF_SECONDS)
check(view.step == 'ReturnShield', 'Guide Me on resumes where it was')
localPlayer.attributes.IsInsideShield = true
marker.attributes.Level = 2
localPlayer.attributes.OxygenCapacityTier = 1
Workspace.attributes[GameConfig.RESCUE.TUTORIAL_ID_ATTRIBUTE_NAME] = 'Astronaut01'
astronaut.attributes[GameConfig.RESCUE.TUTORIAL_ATTRIBUTE_NAME] = true
astronaut.attributes[LESSONS.ASTRONAUT_STATE_ATTRIBUTE_NAME] = LESSONS.ASTRONAUT_STRANDED_STATE
astronautsTagged = { astronaut }
tick()
check(view.completedCueId == 'LessonReturnShield', 'walking back in finishes the dome lesson')
tick(1)
check(published[#published].id == 'DomeAirInside', 'the dome payoff shows')
tick(LESSONS.PAYOFF_SECONDS)
check(view.step == 'RescueAstronaut', 'level 2 skips its lesson; the rescue lesson starts')
astronaut.attributes[LESSONS.ASTRONAUT_STATE_ATTRIBUTE_NAME] = 'Ragdolled'; tick()
check(view.step == 'ReturnAstronaut', 'a freed astronaut asks to be carried inside')
astronautsTagged = {}; tick()
check(view.step == 'ReturnAstronaut', 'stored in a bracelet it still has to come inside')
Workspace.attributes.RescuedAstronautCount = 1; tick()
check(view.step == 'ReturnAstronaut', 'another astronaut delivered first does not finish the rescue lesson')
Workspace.attributes[GameConfig.RESCUE.TUTORIAL_RESCUED_ATTRIBUTE_NAME] = true; tick()
check(view.completedCueId == 'LessonReturnAstronaut' and view.step == nil, 'the delivery finishes the rescue')
tick(1)
check(published[#published].id == 'RescueAstronaut', 'the rescue payoff shows')
tick(LESSONS.PAYOFF_SECONDS)
check(view.step == nil and #sent == 0, 'the raid lesson has no card')
-- The last payoff shows before the save is asked for, then the save is retried until it lands.
Workspace.attributes[GameConfig.RAIDS.ATTRIBUTES.STATE] = GameConfig.RAIDS.STATES.WARNING
paused = true; render(); tick()
check(#sent == 0, 'the raid payoff waits for the raid')
Workspace.attributes[GameConfig.RAIDS.ATTRIBUTES.STATE] = GameConfig.RAIDS.STATES.CLEARED
paused = false; render(); tick()
check(#sent == 0, 'the save waits for the last payoff')
tick()
check(published[#published].id == 'RaidWarning', 'the raid payoff shows')
check(#sent == 1 and sent[1].action == 7, 'then the lessons are sent once')
tick(); tick()
check(#sent == 1, 'not sent again straight away')
tick(LESSONS.COMPLETE_RETRY_SECONDS)
check(#sent == 2, 'sent again if the save has not arrived')
for _ = 1, 10 do tick(LESSONS.COMPLETE_RETRY_SECONDS) end
check(#sent == LESSONS.COMPLETE_MAX_SENDS, 'sends stop at the cap')
mask = TUTORIAL.DAY_ONE_LESSONS_DONE_BIT; render()
local firedBefore = #fired
tick(); tick()
check(view.step == nil and #fired == firedBefore, 'the saved bit ends the lessons')
check(quiet == false, 'the screen is no longer quiet once the lessons are saved')
print('PASS DayOneLessons hook: ' .. cases .. ' checks (production hook, offline doubles)')
`;

let bundle = 'local sources = {}\n';
for (const [name, source] of Object.entries(sources)) bundle += `sources["${name}"] = [====[${source}]====]\n`;
bundle += fixture;
fs.mkdirSync('tmp/onboarding-guidance', { recursive: true });
const output = path.resolve('tmp/onboarding-guidance/day-one-lessons-tests.luau');
fs.writeFileSync(output, bundle);
const result = spawnSync(process.env.LUAU_EXECUTABLE ?? path.resolve('tmp/class-integration/luau-cli/luau.exe'), [output], { encoding: 'utf8' });
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
