// HeldToolSystem (docs/specs/playtest-2026-11-22-features.md, parts 2 and 3): the real request
// handler against stand-in modules, and LoadoutSystem's slot choice for held tools. Every refusal
// the spec lists (wrong tool, dead, carrying, cinematic, flood, departed) and the dispatch.
import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const read = file => fs.readFileSync(file, 'utf8').replaceAll('\r\n', '\n');
const system = read('src/server/Systems/HeldToolSystem.luau');
const rules = read('src/shared/Modules/HeldToolRules.luau');
const loadout = read('src/server/Systems/LoadoutSystem.luau');
const gameConfig = read('src/shared/Config/GameConfig.luau');
const heldTools = gameConfig.match(/\n\tHELD_TOOLS = (\{[\s\S]*?\n\t\}),/)?.[1];
if (!heldTools) throw Error('Missing HELD_TOOLS');
const slotStart = loadout.indexOf('local function findAvailablePickupSlot(');
const slotEnd = loadout.indexOf('\nlocal function setEquippedSlot(', slotStart);
if (slotStart < 0 || slotEnd < 0) throw Error('Missing findAvailablePickupSlot');
const slotSource = `${loadout.slice(slotStart, slotEnd)}\nreturn findAvailablePickupSlot`;
for (const source of [system, rules, slotSource]) if (source.includes(']====]')) throw Error('Conflicting delimiter');

const code = `--!strict
local checks = 0
local function expect(ok: boolean, message: string): () checks += 1; assert(ok, 'Held tools: '..message) end
local function signal()
 local handlers = {}
 return {
  Connect = function(_, fn) table.insert(handlers, fn); return { Disconnect = function() end } end,
  Fire = function(_, ...) for _, fn in handlers do fn(...) end end,
 }
end
local HELD_TOOLS = ${heldTools}
local GROUND_TOOLS = {}
for itemType in HELD_TOOLS.ITEM_KINDS do GROUND_TOOLS[itemType] = { droppable = true } end
GROUND_TOOLS.SpaceKnife = { isWeapon = true, droppable = true }
local GameConfig = { HELD_TOOLS = HELD_TOOLS, GROUND_TOOLS = GROUND_TOOLS, LOADOUT = { HOTBAR_SIZE = 5, PICKAXE_SLOT = 1, STORAGE_SLOT = 2 }, BRACELET_ONBOARDING = { GRANT_ON_ARRIVAL = true } }
local HeldToolRules = assert(loadstring([====[${rules}]====], 'HeldToolRules'))()
local clockNow = 100
local Players = { PlayerRemoving = signal() }
local listener = nil
local Network = { Packets = { HeldToolRequest = { listen = function(fn) listener = fn end } } }
local runActive = true
local RunState = {
 IsActive = function() return runActive end,
 IsParticipant = function(p) return p.participant end,
 IsPlayerAliveInRun = function(p) return p.alive end,
 CanPlayerAct = function(p, action) assert(action == nil, 'a held tool is a world interaction'); return p.acting end,
}
local equipped, dragging = {}, {}
local LoadoutSystem = { GetEquippedItemType = function(p) return equipped[p] end }
local WorldItemSystem = { GetDraggedItem = function(p) return dragging[p] end }
local swings, scans = {}, {}
local GeneratorRepairSystem = { TrySwing = function(p) table.insert(swings, p); return 1 end }
local FieldItemSystem = { TryScan = function(p) table.insert(scans, p); return true end }
local function load(config)
 local chunk = assert(loadstring([====[${system}]====], 'HeldToolSystem'))
 setfenv(chunk, setmetatable({
  game = { GetService = function(_, name)
   if name == 'Players' then return Players end
   return { Shared = { Config = { GameConfig = config }, Modules = { HeldToolRules = HeldToolRules, Network = Network } } }
  end },
  require = function(target) return target end,
  script = { Parent = {
   FieldItemSystem = FieldItemSystem, GeneratorRepairSystem = GeneratorRepairSystem, LoadoutSystem = LoadoutSystem,
   RunState = RunState, WorldItemSystem = WorldItemSystem,
  } },
  os = { clock = function() return clockNow end },
 }, { __index = getfenv() }))
 return chunk()
end
local function newPlayer()
 return { Parent = Players, participant = true, alive = true, acting = true }
end

local System = load(GameConfig)
System.Init()
expect(listener ~= nil, 'Init listens for HeldToolRequest')

local hammerType = HELD_TOOLS.HAMMER.ITEM_TYPE
local smith = newPlayer()
equipped[smith] = hammerType
expect(System.HandleRequest(smith) == 'Hammer' and #swings == 1 and swings[1] == smith, 'a held hammer swings')
local function refused(label: string, mutate: () -> (), restore: () -> ()): ()
 clockNow += 1
 local before = #swings
 mutate()
 expect(System.HandleRequest(smith) == nil and #swings == before, label)
 restore()
end
refused('a knife does nothing', function() equipped[smith] = 'SpaceKnife' end, function() equipped[smith] = hammerType end)
refused('nothing equipped does nothing', function() equipped[smith] = nil end, function() equipped[smith] = hammerType end)
refused('the dead do nothing', function() smith.alive = false end, function() smith.alive = true end)
refused('non-participants do nothing', function() smith.participant = false end, function() smith.participant = true end)
refused('a player who cannot act (cinematic, crafting) does nothing', function() smith.acting = false end, function() smith.acting = true end)
refused('a player carrying an item does nothing', function() dragging[smith] = {} end, function() dragging[smith] = nil end)
refused('nothing after the run ends', function() runActive = false end, function() runActive = true end)
refused('a departed player does nothing', function() smith.Parent = nil end, function() smith.Parent = Players end)

-- Flood: at most MAX_REQUESTS_PER_SECOND in one second, refused requests included.
clockNow += 5
local flooder = newPlayer()
equipped[flooder] = hammerType
local accepted = 0
for _ = 1, HELD_TOOLS.MAX_REQUESTS_PER_SECOND + 5 do
 if System.HandleRequest(flooder) then accepted += 1 end
end
expect(accepted == HELD_TOOLS.MAX_REQUESTS_PER_SECOND, 'a flood is cut at the per-second limit')
clockNow += 1
expect(System.HandleRequest(flooder) == 'Hammer', 'the next second is allowed again')

-- The packet listener routes the sender and ignores a missing one.
local before = #swings
clockNow += 1
listener({ sequence = 7 }, smith)
listener({ sequence = 8 }, nil)
expect(#swings == before + 1 and swings[#swings] == smith, 'the listener routes the sender only')

-- A scanner, once it is a held tool (part 3), scans.
if HELD_TOOLS.ITEM_KINDS.Scanner ~= nil then
 local seeker = newPlayer()
 equipped[seeker] = 'Scanner'
 expect(System.HandleRequest(seeker) == 'Scanner' and scans[#scans] == seeker, 'a held scanner scans')
end

-- Init refuses an ITEM_KINDS entry that isn't a ground tool or a known kind.
local brokenKinds = table.clone(HELD_TOOLS.ITEM_KINDS)
brokenKinds.Wrench = 'Hammer'
local broken = { HELD_TOOLS = table.clone(HELD_TOOLS), GROUND_TOOLS = GROUND_TOOLS, LOADOUT = GameConfig.LOADOUT }
broken.HELD_TOOLS.ITEM_KINDS = brokenKinds
expect(not pcall(function() load(broken).Init() end), 'Init refuses a held tool missing from GROUND_TOOLS')

-- LoadoutSystem: a held tool takes the first free slot after the pickaxe and bracelet slots.
local slotChunk = assert(loadstring([====[${slotSource}]====], 'findAvailablePickupSlot'))
setfenv(slotChunk, setmetatable({
 GameConfig = GameConfig, HeldToolRules = HeldToolRules, FIRST_HOTBAR_SLOT = 1,
 UpgradeCatalog = { IsStorageItem = function(itemType) return string.sub(itemType, 1, 13) == 'LunarBracelet' end },
 getSlotItemType = function(loadoutState, slot) return loadoutState.slots[slot] end,
}, { __index = getfenv() }))
local findSlot = slotChunk()
expect(findSlot({ slots = {} }, hammerType) == 3, 'an empty hotbar puts the hammer in slot 3, not 1')
expect(findSlot({ slots = {} }, 'SpaceKnife') == 1, 'a knife still takes the first free slot')
-- With the starter bracelet granted on arrival, nothing else takes the bracelet's slot.
expect(findSlot({ slots = { 'Pickaxe' } }, 'SpaceKnife') == 3, 'a knife skips the reserved bracelet slot')
expect(findSlot({ slots = { 'Pickaxe' } }, 'LunarBraceletT1') == 2, 'the bracelet itself may take slot 2')
expect(findSlot({ slots = { 'Pickaxe' } }, hammerType) == 3, 'no bracelet yet: the hammer still skips slot 2')
expect(findSlot({ slots = { 'Pickaxe', 'LunarBraceletT1', 'SpaceKnife' } }, hammerType) == 4, 'the next free slot after a knife')
expect(findSlot({ slots = { 'Pickaxe', 'LunarBraceletT1', 'SpaceKnife', 'EnergyRifle', 'Scanner' } }, hammerType) == nil, 'a full hotbar has no room')
expect(findSlot({ slots = { 'Pickaxe', nil, hammerType } }, hammerType) == nil, 'one hammer each')
print('PASS '..checks..' held tool request and slot checks')
`;
const file = path.resolve('tmp/bug-reports/held-tool-tests.luau');
fs.mkdirSync(path.dirname(file), { recursive: true });
fs.writeFileSync(file, code);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
