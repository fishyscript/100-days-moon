import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

function run(command, args) {
  const result = spawnSync(command, args, { encoding: 'utf8' });
  process.stdout.write(result.stdout || '');
  process.stderr.write(result.stderr || '');
  if (result.status !== 0) process.exit(result.status ?? 1);
}
run(process.execPath, ['tools/expedition-integration/run-crafting-output-tests.mjs']);
run(process.execPath, ['tools/expedition-integration/run-crafting-lifecycle-tests.mjs']);
run(process.execPath, ['tools/bug-reports/run-crafting-action-tests.mjs']);
run(process.execPath, ['tools/bug-reports/run-crafting-touch-layer-tests.mjs']);
run(process.execPath, ['tools/fabricator-menu/run-tests.mjs']);

// --probe on|off runs the stock fixture as if CrashedProbeConfig.ENABLED were set (default: the
// file's value). Only this file's fixture follows it; the runners above use the shipped config.
const probeIndex = process.argv.indexOf('--probe');
const probeArgument = probeIndex >= 0 ? process.argv[probeIndex + 1] : null;
if (probeArgument !== null && probeArgument !== 'on' && probeArgument !== 'off') throw Error('--probe takes on or off');
const probeEnabledMatch = fs.readFileSync('src/shared/Config/CrashedProbeConfig.luau', 'utf8').match(/^\s*ENABLED = (true|false),/m);
if (!probeEnabledMatch) throw Error('CrashedProbeConfig.ENABLED not found');
const probeOn = probeArgument === null ? probeEnabledMatch[1] === 'true' : probeArgument === 'on';
const config = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8').replaceAll('\r\n', '\n');
const recipeSection = config.slice(config.indexOf('\t\tRECIPES = {'));
const recipes = [];
const pattern = /\t\t\t(\w+) = \{\n([\s\S]*?)\n\t\t\t\},/g;
for (const match of recipeSection.matchAll(pattern)) {
  if (!match[2].includes('stockPerCrewMember')) break;
  const body = match[2];
  const blueprint = body.match(/requiresBlueprint = "([^"]+)"/);
  const costs = [...body.match(/costs = \{([\s\S]*?)\}/)[1].matchAll(/(\w+) = (\d+)/g)]
    .map(cost => `${cost[1]}=${cost[2]}`).join(',');
  // GameConfig sets the Flare to level 1 below its table when the Crashed Probe is on.
  const level = probeOn && match[1] === 'Flare' ? '1' : body.match(/requiredShieldLevel = (\d+)/)[1];
  recipes.push(`{id="${match[1]}",outputItemType="${body.match(/outputItemType = "([^"]+)"/)[1]}",stockPerCrewMember=${body.match(/stockPerCrewMember = (\d+)/)[1]},requiredShieldLevel=${level},requiresBlueprint=${blueprint ? `"${blueprint[1]}"` : 'nil'},costs={${costs}}}`);
}
if (recipes.length !== 16) throw Error(`Expected 16 production recipes including T1 Bracelet, the Repair Hammer and the three blueprint recipes, got ${recipes.length}`);
if (recipes.filter(recipe => recipe.includes('requiresBlueprint="')).length !== 3) throw Error('Expected three blueprint recipes');
const crafting = fs.readFileSync('src/server/Systems/CraftingSystem.luau', 'utf8');
function extract(source, start, end) {
  const from = source.indexOf(start), to = source.indexOf(end, from + start.length);
  if (from < 0 || to < 0) throw Error(`Missing production region ${start}`);
  return source.slice(from, to);
}
const outputFixture = fs.readFileSync('tmp/expedition-integration/crafting-output-fixture.luau', 'utf8');
const prefix = outputFixture.slice(0, outputFixture.indexOf('local function rejected('));
const stockFixture = `${prefix}
local allRecipes={${recipes.join(',\n')}}
local recipeMap={}
for _,r in allRecipes do recipeMap[r.id]=r end
CraftingCatalog.GetRecipe=function(id) return recipeMap[id] end
CraftingCatalog.GetOrderedRecipes=function() return allRecipes end
local crewSize=nil
RunState.GetOriginalCrewSize=function() return crewSize end
local upgradeAllowed=true
-- This suite isolates fixed stock ceilings; receipt/reserve lifecycle uses the
-- production BraceletOnboardingSystem in run-bracelet-onboarding-tests.mjs.
BraceletOnboardingSystem.CanFundBracelet=function() return true end
BraceletOnboardingSystem.TryPurchaseOutput=function(_,_,spend) return spend() end
local plainOutputs={Battery=true,SpaceKnife=true,EnergyRifle=true,Flare=true,MedGel=true,Scanner=true}
UpgradeCatalog.IsUpgradeOutput=function(id) return not plainOutputs[id] end
-- The crew's found blueprints, by recipe id, behind the production blueprint gate.
local blueprintsFound={}
assert(CraftingSystem.RegisterBlueprintGate(function(id) return blueprintsFound[id]==true end),"blueprint gate did not register")
assert(not CraftingSystem.RegisterBlueprintGate(function() return true end),"a second blueprint gate replaced the first")
WorldItemSystem.CanReceiveLoadoutPickup=function() return upgradeAllowed end
WorldItemSystem.SpawnItem=function(id) return if capped then nil else {itemType=id} end
WorldItemSystem.SpawnLoadoutPickup=function(id) return if capped then nil else {itemType=id} end
local cases=0
level=5
local function reset()
  table.clear(stockByRecipe); pendingOutput=nil
  sharedMaterials={Iron=10000,Coal=10000,Lunacite=10000,Crimsonite=10000,Silver=10000,Rosalite=10000,Veridite=10000}
end
local function reject(id,expected)
  local before={}
  for material,count in sharedMaterials do before[material]=count end
  local stock=CraftingSystem.GetRemainingStock(id)
  local ok,reason=CraftingSystem.TryCraft(player,id)
  assert(not ok and reason==expected,"wrong rejection "..id.." "..tostring(reason))
  assert(CraftingSystem.GetRemainingStock(id)==stock,"rejection spent stock")
  for material,count in before do assert(sharedMaterials[material]==count,"rejection spent materials") end
  cases+=1
end
reset()
assert(CraftingSystem.GetRemainingStock("Battery")==nil,"stock froze before original crew initialized")
reject("Battery",CraftingResultReason.InvalidSession)
for _,size in {1,2,6} do
  crewSize=size
  for _,r in allRecipes do
    reset()
    local expected=r.stockPerCrewMember*size
    if r.requiresBlueprint then
      -- Locked for the whole crew, with stock and materials untouched, until the blueprint is found.
      blueprintsFound[r.id]=nil
      assert(not CraftingSystem.IsBlueprintUnlocked(r.id),"blueprint recipe unlocked without its blueprint")
      reject(r.id,CraftingResultReason.BlueprintRequired)
      blueprintsFound[r.id]=true
    end
    assert(CraftingSystem.IsBlueprintUnlocked(r.id),"recipe stayed locked")
    assert(CraftingSystem.GetRemainingStock(r.id)==expected,"wrong recipe cap")
    for unit=1,expected do
      pendingOutput=nil
      assert(CraftingSystem.TryCraft(player,r.id),"valid stock rejected before last craft")
      assert(CraftingSystem.GetRemainingStock(r.id)==expected-unit,"stock decrement mismatch")
      assert(attributes["Remaining_"..r.id]==expected-unit,"teammate stock replication mismatch")
      cases+=1
    end
    pendingOutput=nil
    reject(r.id,CraftingResultReason.OutOfStock)
    crewSize=size+1
    assert(CraftingSystem.GetRemainingStock(r.id)==0,"late arrival replenished stock")
    crewSize=size
    syncAllStock(player)
    assert(attributes["Remaining_"..r.id]==0,"rejoin replenished stock")
  end
end
crewSize=1; reset()
reject("Invalid",CraftingResultReason.InvalidSession)
level=1; reject("EnergyRifle",CraftingResultReason.LockedRecipe); level=5
-- The generator level is checked before the blueprint, and a new run starts with none found.
${probeOn
    ? `-- With the Crashed Probe on, the Flare is a level-1 recipe: only its blueprint locks it.
blueprintsFound.Flare=nil; level=1; reject("Flare",CraftingResultReason.BlueprintRequired); level=5
blueprintsFound.Flare=true`
    : `blueprintsFound.Flare=nil; level=1; reject("Flare",CraftingResultReason.LockedRecipe); level=5
reject("Flare",CraftingResultReason.BlueprintRequired); blueprintsFound.Flare=true`}
blueprintsFound.MedGel=nil; level=2; reject("MedGel",CraftingResultReason.LockedRecipe); level=5
reject("MedGel",CraftingResultReason.BlueprintRequired); blueprintsFound.MedGel=true
assert(not CraftingSystem.IsBlueprintUnlocked("Invalid"),"unknown recipe counted as unlocked")
alive=false; reject("Battery",CraftingResultReason.InvalidSession); alive=true
shieldActive=false; reject("Battery",CraftingResultReason.InvalidSession); shieldActive=true
upgradeAllowed=false; reject("LunarBraceletT2",CraftingResultReason.UpgradePrerequisite); upgradeAllowed=true
sharedMaterials.Coal=0; reject("Battery",CraftingResultReason.InsufficientMaterials); sharedMaterials.Coal=10000
capped=true; reject("Battery",CraftingResultReason.OutputUnavailable); capped=false
-- Both requests enter the production transaction with one remaining unit.
stockByRecipe.Battery={limit=24,used=23}
local succeeded=0
local requests={coroutine.create(function() if CraftingSystem.TryCraft(player,"Battery") then succeeded+=1 end end),
coroutine.create(function() if CraftingSystem.TryCraft(player,"Battery") then succeeded+=1 end end)}
for _,request in requests do assert(coroutine.resume(request)) end
assert(succeeded==1 and CraftingSystem.GetRemainingStock("Battery")==0,"two requests consumed final stock")
assert(coroutine.status(requests[1])=="dead" and coroutine.status(requests[2])=="dead","craft transaction yielded")
pendingOutput=nil
-- Paid deferred output restoration never charges stock or materials again.
local deferredRejoinOutputByPlayer={[player]="EnergyRifle"}
${extract(crafting, 'local function tryRestoreDeferredOutput(', '\nlocal function sanitizePreviewPart')}
local beforeStock=CraftingSystem.GetRemainingStock("EnergyRifle")
local beforeIron=sharedMaterials.Iron
assert(tryRestoreDeferredOutput(player),"full inventory blocked deferred spare weapon")
assert(CraftingSystem.GetRemainingStock("EnergyRifle")==beforeStock and sharedMaterials.Iron==beforeIron,"restoration charged again")
print("Crafting stock PASS: "..cases.." transaction cases, 16 recipes x crew 1/2/6, blueprint gate, failures, final-unit race, replication, frozen crew and paid restoration")
`;
fs.mkdirSync('tmp/bug-reports', { recursive: true });
const stockFile = 'tmp/bug-reports/crafting-stock-fixture.luau';
fs.writeFileSync(stockFile, stockFixture);
run(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [stockFile]);

const flow = fs.readFileSync('src/client/Controllers/CraftingFlowController.luau', 'utf8');
const rules = fs.readFileSync('src/shared/Modules/CraftingOutputRules.luau', 'utf8');
const clientFixture = `local CraftingOutputRules=(function() ${rules} end)()
local activeOutputId="first"
local activeOutputDragItem=nil
local activeOutputDragRevision=nil
local presentationStage="Output"
local Network={CraftingResultReason={OutputCollected=8,OutputGrabbed=11}}
local dragItem,dragRevision=nil,nil
local InteractionController={GetDraggedWorldItem=function() return dragItem,dragRevision end}
local returned=0
local CraftingFlowController={ReturnToCraftingUI=function()
  returned+=1; activeOutputId=nil; activeOutputDragItem=nil; activeOutputDragRevision=nil
end}
${extract(flow,'local function reconcileOutputDrag(', '\nfunction CraftingFlowController.SetCinematicSuspended')}
local first={GetAttribute=function() return "first" end}
local second={GetAttribute=function() return "second" end}
for _,feedbackFirst in {true,false} do
  returned=0; activeOutputId="first"; activeOutputDragItem=nil; activeOutputDragRevision=nil; dragItem=nil; dragRevision=nil
  if feedbackFirst then assert(CraftingFlowController.HandleOutputFeedback("first",11)) end
  dragItem=first; dragRevision=10; reconcileOutputDrag()
  if not feedbackFirst then assert(CraftingFlowController.HandleOutputFeedback("first",11)) end
  assert(returned==0 and activeOutputDragItem==first and activeOutputDragRevision==10,"grab closed output view")
  -- Failed equip emits no successful completion or drag release.
  reconcileOutputDrag(); assert(returned==0,"failed equip returned to catalog")
  dragItem=nil; dragRevision=nil; reconcileOutputDrag()
  assert(returned==1,"explicit drop failed to return to recipes")
end
for _,feedbackFirst in {true,false} do
  returned=0; activeOutputId="first"; activeOutputDragItem=nil; activeOutputDragRevision=nil; dragItem=first; dragRevision=20
  reconcileOutputDrag()
  if feedbackFirst then assert(CraftingFlowController.HandleOutputFeedback("first",8)) end
  dragItem=nil; dragRevision=nil; reconcileOutputDrag()
  if not feedbackFirst then assert(not CraftingFlowController.HandleOutputFeedback("first",8)) end
  assert(returned==1,"equip/use/store completion did not return exactly once")
end
activeOutputId="second"; activeOutputDragItem=nil; activeOutputDragRevision=nil; returned=0; dragItem=second; dragRevision=30
assert(not CraftingFlowController.HandleOutputFeedback("first",8),"stale prior output feedback matched new output")
reconcileOutputDrag()
assert(returned==0 and activeOutputDragItem==second,"stale feedback released next output")
dragRevision=31; reconcileOutputDrag()
assert(returned==1,"tracked drag revision was silently replaced")
print("Crafting client lifecycle PASS: both feedback orders, failed equip, equip/use/store/drop, stale IDs and exact drag revisions")
`;
const clientFile = 'tmp/bug-reports/crafting-client-fixture.luau';
fs.writeFileSync(clientFile, clientFixture);
run(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [clientFile]);
run(process.execPath, ['tools/expedition-integration/run-rules-tests.mjs', 'CraftingStockTests', 'CraftingOutputRulesTests']);
