import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Execute the production crafting transaction with world/inventory doubles.
// Rendering, physics and touch interactions still need a Studio playtest.
const source = fs.readFileSync('src/server/Systems/CraftingSystem.luau', 'utf8');
if (!source.includes('function CraftingSystem.GetRemainingStock(')) {
  throw Error('Successful crafts have no expedition stock ceiling');
}
function extract(start, end) {
  const from = source.indexOf(start);
  const to = source.indexOf(end, from + start.length);
  if (from < 0 || to < 0) throw Error(`Missing production function: ${start}`);
  return source.slice(from, to);
}
const fixture = `--!strict
type RecipeDefinition = any
local Players = {}
local attributes={}
local player = {Parent=Players, GetAttribute=function() return true end,SetAttribute=function(_,key,value) attributes[key]=value end}
Players.GetPlayers=function() return {player} end
local recipe = {id="Battery",stockPerCrewMember=24,outputItemType="Battery",requiredShieldLevel=2,costs={Iron=1,Coal=2},previewAssetName="Battery"}
local rifle = {id="EnergyRifle",stockPerCrewMember=2,outputItemType="EnergyRifle",requiredShieldLevel=2,costs={Iron=2,Coal=3},previewAssetName="EnergyRifle"}
local sharedMaterials = {Iron=1,Coal=2}
local stockByRecipe = {}
local pendingOutput = nil
local alive, shieldActive, level, capped, inventoryFull = true, true, 2, false, true
local spentPublished, reveals, destroyed, worldSpawns, toolSpawns = 0,0,0,0,0
local CONFIG = {ACTIVE_ATTRIBUTE_NAME="CraftingActive"}
local BRACELET_CONFIG={RECIPE_ID="LunarBraceletT1"}
local BraceletOnboardingRules={CanSpendCoal=function(count,spend,reserved) return count-spend>=reserved end}
local BraceletOnboardingSystem={IsRecipeAllowed=function() return true end,GetReservedCoal=function() return 0 end,CanFundBracelet=function() return false end}
local machinesReady=true
local Workspace={GetAttribute=function(_,key) return if key=='OpeningMachinesReady' then machinesReady else nil end}
local GameConfig = {RUN_OPENING={CONSTRUCTION={MACHINES_READY_ATTRIBUTE='OpeningMachinesReady'}},WORLD_ITEMS={ITEM_SIZE=2,DEFINITIONS={Battery={color={},material={}}}}}
local CraftingSystem = {}
local CraftingResultReason = {InvalidSession=1,OutputOccupied=2,Busy=3,LockedRecipe=4,InsufficientMaterials=5,UpgradePrerequisite=6,InventoryBlocked=7,OutputUnavailable=8,OutOfStock=12,None=0}
local CraftingCatalog = {GetRecipe=function(id) return if id=="Battery" then recipe elseif id=="EnergyRifle" then rifle else nil end,
GetOrderedRecipes=function() return {recipe,rifle} end,GetStockRemainingAttributeName=function(id) return "Remaining_"..id end,GetStockLimitAttributeName=function(id) return "Limit_"..id end}
local RunState = {IsPlayerAliveInRun=function() return alive end,GetOriginalCrewSize=function() return 1 end}
local ShieldGenerator = {IsActive=function() return shieldActive end,GetLevel=function() return level end}
local UpgradeCatalog = {IsUpgradeOutput=function() return false end}
local WorldItemSystem = {
  CanReceiveLoadoutPickup=function() return not inventoryFull end,
  SpawnItem=function(id) assert(id=="Battery"); worldSpawns+=1; return if capped then nil else {itemType=id} end,
  SpawnLoadoutPickup=function(id) assert(id=="EnergyRifle"); toolSpawns+=1; return if capped then nil else {itemType=id} end,
}
local TutorialProgressSystem = {RecordAcceptedAction=function() end}
local OnboardingAnalyticsSystem = {RecordCraft=function() end}
local craftedCallbacks = {}
local publishMaterialCount=function() spentPublished+=1 end
local destroyPendingOutput=function() destroyed+=1; pendingOutput=nil end
local startOutputReveal=function() reveals+=1 end
${extract('local function syncStock(', '\nlocal function publishMaterialCount')}
${extract('local function spendRecipeMaterials(', '\nlocal function configureOutputPhysics')}
-- No held tools among these recipes (CraftingSystem's top-level helper isn't in a slice).
local function isHeldToolOutput() return false end
${extract('local function canReceiveRecipeOutput(', '\nlocal function createPendingOutput')}
local createPendingOutput=function(_, r)
  local item=spawnRecipeOutput(r,{})
  return if item then {item=item,owner=player,outputId="test"} else nil
end
${extract('function CraftingSystem.CanAfford(', '\nfunction CraftingSystem.TryCraft')}
${extract('function CraftingSystem.TryCraft(', '\nfunction CraftingSystem.')}
${extract('function CraftingSystem.ReleaseRejoinSnapshot(', '\nfunction CraftingSystem.Init')}
local function rejected(reason)
  local iron,coal=sharedMaterials.Iron,sharedMaterials.Coal
  local ok, actual=CraftingSystem.TryCraft(player,"Battery")
  assert(not ok and actual==reason, "incorrect craft rejection")
  assert(sharedMaterials.Iron==iron and sharedMaterials.Coal==coal,"rejected craft spent materials")
end
level=1; rejected(CraftingResultReason.LockedRecipe); level=2
shieldActive=false; rejected(CraftingResultReason.InvalidSession); shieldActive=true
alive=false; rejected(CraftingResultReason.InvalidSession); alive=true
machinesReady=false; rejected(CraftingResultReason.InvalidSession)
assert(next(stockByRecipe)==nil and pendingOutput==nil and worldSpawns==0 and reveals==0,'unfinished fabricator spent stock or created output')
machinesReady=true
sharedMaterials.Coal=1; rejected(CraftingResultReason.InsufficientMaterials); sharedMaterials.Coal=2
capped=true; rejected(CraftingResultReason.OutputUnavailable); capped=false
local ok, reason=CraftingSystem.TryCraft(player,"Battery")
assert(ok and reason==0,"battery blocked by full equipment inventory")
assert(sharedMaterials.Iron==0 and sharedMaterials.Coal==0,"battery cost not spent exactly once")
assert(pendingOutput.item.itemType=="Battery" and reveals==1 and spentPublished==2,"battery output transaction failed")
rejected(CraftingResultReason.OutputOccupied)
pendingOutput=nil; sharedMaterials.Iron=2; sharedMaterials.Coal=3
ok,reason=CraftingSystem.TryCraft(player,"EnergyRifle")
assert(ok and reason==CraftingResultReason.None,"spare weapon craft rejected by personal inventory")
assert(toolSpawns==1 and worldSpawns==2,"wrong output spawning path")
CraftingSystem.ReleaseRejoinSnapshot({pendingRecipeId="Battery"},{})
assert(worldSpawns==3,"released battery snapshot used equipment path")

-- Verify the real preview builder handles both Model and single-part batteries.
local previews, removed, mode = 0,0,"Model"
local function part() return {CFrame={},IsA=function(_,class) return class=="BasePart" end} end
local handle=part()
local root={IsA=function(_,class) return class==mode end,GetDescendants=function() return if mode=="Model" then {handle} else {} end,Destroy=function() removed+=1 end}
local ItemModelFactory={CreateWorldItem=function(name,_,_,size)
  assert(name=="Battery" and size==2,"wrong battery preview parameters")
  return {root=root,handle=handle}
end,CreateTool=function() error("battery preview tried to use an equipment template") end}
local Instance={new=function() return {SetAttribute=function() end} end}
local sanitizePreviewPart=function() previews+=1; return {} end
${extract('local function createPreviewModel(', '\nlocal function publishPreviewModels')}
assert(createPreviewModel(recipe).Name=="Battery")
mode="BasePart"; createPreviewModel(recipe)
assert(previews==2 and removed==2,"battery preview lost root geometry or leaked source clone")
print("Crafting outputs PASS: gates, cost transaction, item cap, full inventory, equipment, recovery, previews")
`;
fs.mkdirSync('tmp/expedition-integration', { recursive: true });
const file = 'tmp/expedition-integration/crafting-output-fixture.luau';
fs.writeFileSync(file, fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
