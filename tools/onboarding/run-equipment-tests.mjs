import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const source = fs.readFileSync('src/server/Systems/LoadoutSystem.luau', 'utf8');
const start = source.indexOf('function LoadoutSystem.CanAcquireStarterPickaxe');
const end = source.indexOf('function LoadoutSystem.CanReplaceItem', start);
if (start < 0 || end < 0) throw new Error('Missing explicit starter-pickaxe acquisition boundary');
const starter = source.slice(start, end);
const body = `
local checks = 0
local function expect(value, message) checks += 1; assert(value, message) end
local loadout = {slotItemTypes={},tools={}}
local backpack = {}
local attrs = {}
local player = {FindFirstChildOfClass=function() return backpack end,
 GetAttribute=function(_,key) return attrs[key] end,SetAttribute=function(_,key,value) attrs[key]=value end}
local playerLoadouts = {[player]=loadout}
local eligible = true
local original = true
local RunState = {CanPlayerAct=function() return eligible end,IsOriginalParticipant=function() return original end}
local GameConfig = {LOADOUT={PICKAXE_SLOT=1},RUN_OPENING={PICKAXES={CLAIMED_ATTRIBUTE_NAME='OpeningPickaxeClaimed'}}}
local UpgradeCatalog = {GetStartingPickaxeItemType=function() return 'Pickaxe' end}
local LoadoutSystem = {}
local built, equipped = 0, 0
local function getSlotItemType(state, slot) return state.slotItemTypes[slot] end
local function getHotbarSlotAttributeName(slot) return 'HotbarSlot'..slot..'ItemType' end
local function createLoadoutTool() built+=1; return {} end
local function trackTool(_,state,slot,tool) state.tools[slot]=tool end
local function equipTrackedSlot() equipped+=1; return true end
local function canReceivePickup() return eligible end
${starter}
expect(LoadoutSystem.CanAcquireStarterPickaxe(player), 'fresh authorized player cannot claim')
expect(LoadoutSystem.TryAcquireStarterPickaxe(player), 'first acquisition rejected')
expect(loadout.slotItemTypes[1]=='Pickaxe' and attrs.OpeningPickaxeClaimed==true, 'claim not committed with slot')
expect(not LoadoutSystem.TryAcquireStarterPickaxe(player), 'duplicate claim accepted')
expect(built==1 and equipped==1, 'duplicate created or equipped another tool')
loadout.slotItemTypes[1]=nil
expect(not LoadoutSystem.CanAcquireStarterPickaxe(player), 'claim latch bypassed after missing slot')
attrs.OpeningPickaxeClaimed=nil; eligible=false
expect(not LoadoutSystem.TryAcquireStarterPickaxe(player), 'inactive player claimed')
eligible=true; loadout.slotItemTypes[1]='PickaxeT2'
expect(not LoadoutSystem.TryAcquireStarterPickaxe(player), 'existing upgraded pickaxe overwritten')
loadout.slotItemTypes[1]=nil; original=false
expect(not LoadoutSystem.TryAcquireStarterPickaxe(player), 'outsider claimed original crew supply')
print('PASS '..checks..' starter equipment transaction checks')
`;
fs.mkdirSync('tmp/onboarding-overhaul-20261009', { recursive: true });
const file = path.join(root, 'tmp/onboarding-overhaul-20261009/equipment-tests.luau');
fs.writeFileSync(file, body);
const result = spawnSync(path.join(root, 'tmp/class-integration/luau-cli/luau.exe'), [file], { encoding:'utf8' });
process.stdout.write(result.stdout || ''); process.stderr.write(result.stderr || '');
process.exitCode=result.status ?? 1;
