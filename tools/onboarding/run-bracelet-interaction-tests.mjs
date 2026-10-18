import fs from 'node:fs';
import {spawnSync} from 'node:child_process';

// Exercise the production client actions against the real upgrade catalog.
// Instance attributes, UI state and packet transport are engine doubles.
const read = file => fs.readFileSync(file, 'utf8');
const client = read('src/client/Controllers/InteractionController.luau');
const config = read('src/shared/Config/GameConfig.luau');
function section(name) {
  const start = config.indexOf(`\t${name} = {`);
  const end = config.indexOf('\n\t},', start);
  if (start < 0 || end < 0) throw Error(`Missing config ${name}`);
  return config.slice(start, end + 4);
}
function fn(name) {
  const match = client.match(new RegExp(`^(?:local )?function ${name.replaceAll('.', '\\.')}\\(`, 'm'));
  if (!match) throw Error(`Missing client function ${name}`);
  const tail = client.slice(match.index);
  return tail.slice(0, tail.search(/^end\r?$/m) + 3);
}
const names = [
  'InteractionController._getUpgradeItemType', 'InteractionController._canUseUpgradeItem',
  'isLoadoutPickup', 'InteractionController._requestUseUpgradeItem',
  'InteractionController._requestContextItem', 'InteractionController._requestContextHoveredItem',
  'InteractionController._requestContextDraggedItem', 'InteractionController._activatePrimaryInteract',
  'isStorable', 'getPrimaryInteractPresentation', 'updateDesktopEatPrompt',
  'updateDesktopStorePrompt',
];
for (const name of ['_getPickupBlockedText', '_getUpgradeRequirementText', '_getStoreActionText']) {
  if (client.includes(`function InteractionController.${name}(`)) names.push(`InteractionController.${name}`);
}
if (client.includes('function InteractionController._getUpgradeActionText(')) {
  names.push('InteractionController._getUpgradeActionText');
}
const eligibilityTests = `
env.isSackEquipped=function()return true end
env.setSackStorePromptVisible=function(value)env.storeShown=value end
env.sackStorePrompt={}
env.getPrimaryInteractPresentation=actions.primary
env.updateDesktopStorePrompt=actions.store
env.pendingDraggedItem=nil;env.activeDraggedItem=nil;env.dragUsesTouch=false
env.Workspace=env.workspace
local worldAttributes={RunState='Active',OpeningBraceletUnfundedCount=1}
env.workspace.GetAttribute=function(_,key)return worldAttributes[key]end
env.GameConfig=config
local starter=item('Pickaxe');starter.attributes.OpeningStarterPickaxe=true
attributes.OpeningPickaxeClaimed=true;env.hoveredWorldItem=starter
label,ready=actions.primary()
expect(label=='ALREADY CLAIMED' and not ready,'claimed starter still offers touch pickup')
actions.desktop()
expect(shown and env.eatPrompt.Text=='ALREADY CLAIMED','claimed starter still offers desktop pickup')
starter.attributes.OpeningStarterPickaxe=false
label,ready=actions.primary()
expect(label=='PICK UP' and ready,'claim restriction leaked onto ordinary tools')
starter.attributes.OpeningStarterPickaxe=true;attributes.OpeningPickaxeClaimed=false
label,ready=actions.primary()
expect(label=='PICK UP' and ready,'unclaimed starter lost pickup')
attributes.OpeningPickaxeClaimed=nil
label,ready=actions.primary()
expect(label=='PICK UP' and ready,'unreplicated claim was guessed')

local coal=item('CoalFragment');coal.attributes.PickupToHotbar=false;coal.attributes.Storable=true;coal.attributes.OpeningRequiredCoal=true
env.hoveredWorldItem=coal
actions.store()
expect(env.storeShown and env.sackStorePrompt.Text=='CARRY TO GRINDER','reserved coal still offers desktop STORE')
label,ready=actions.primary()
expect(label=='PICK UP' and ready,'coal reservation blocked touch carry')
env.activeDraggedItem=coal;env.dragUsesTouch=true
label,ready=actions.primary()
expect(label=='DROP' and ready,'coal reservation blocked touch release')
local storeButton={}
env.storeButton=storeButton
env.VisualSystem={SetMobileActionVisible=function(button,value)button.Visible=value end,SetMobileActionState=function(button,active,ready)button.ready=ready end}
env.setButtonText=function(button,text)button.Text=text end
env.InteractionController.IsEquippedLoadoutItemDroppable=function()return false end
actions.mobile()
expect(storeButton.Visible and storeButton.Text=='CARRY TO GRINDER' and not storeButton.ready,'reserved coal still offers touch STORE')
for _,demand in {0,-1,'unknown'} do
 worldAttributes.OpeningBraceletUnfundedCount=demand
 actions.mobile()
 expect(storeButton.Text=='STORE' and storeButton.ready,'coal stayed reserved after demand cleared or became unknown')
end
worldAttributes.OpeningBraceletUnfundedCount=nil;actions.mobile()
expect(storeButton.Text=='STORE' and storeButton.ready,'unreplicated demand was guessed')
worldAttributes.OpeningBraceletUnfundedCount=1;coal.attributes.OpeningRequiredCoal=false;actions.mobile()
expect(storeButton.Text=='STORE' and storeButton.ready,'ordinary coal inherited opening reservation')
env.dragUsesTouch=false;actions.store()
expect(env.storeShown and env.sackStorePrompt.Text=='[F]  STORE','desktop STORE text did not reset')

env.activeDraggedItem=nil;env.dragUsesTouch=false
for _,case in {
 {'LunarBraceletT2','HotbarSlot2ItemType','', 'REQUIRES STORAGE BRACELET TIER 1','LunarBraceletT1'},
 {'LunarTechPickaxeT3','HotbarSlot1ItemType','Pickaxe','REQUIRES PICKAXE TIER 2','LunarTechPickaxeT2'},
 {'OxygenCapacityUpgradeT2','OxygenCapacityTier',0,'REQUIRES OXYGEN TIER 1',1},
} do
 local upgrade=item(case[1]);env.hoveredWorldItem=upgrade;attributes[case[2]]=case[3]
 label,ready=actions.primary()
 expect(label==case[4] and ready,'missing upgrade prerequisite vanished or blocked carry: '..case[1])
 actions.desktop()
 expect(shown and env.eatPrompt.Text==case[4],'desktop prerequisite missing: '..case[1])
 -- A prerequisite is advisory. Touch can still carry, and a held unusable
 -- upgrade retains its existing release action instead of sending Use.
 local grabbed,released=0,0
 target=upgrade
 controller._requestBeginDrag=function(value)expect(value==upgrade,'wrong carry target');grabbed+=1 end
 controller._requestEndDrag=function()released+=1 end
 controller._activatePrimaryInteract()
 expect(grabbed==1,'prerequisite suppressed carry')
 env.activeDraggedItem=upgrade;env.dragUsesTouch=true
 label,ready=actions.primary()
 expect(label=='DROP' and ready,'unusable held upgrade lost release')
 controller._activatePrimaryInteract()
 expect(released==1,'unusable held upgrade did not release')
 env.activeDraggedItem=nil;env.dragUsesTouch=false
 attributes[case[2]]=case[5]
 label,ready=actions.primary()
 expect((label=='EQUIP' or label=='USE') and ready,'prerequisite label did not clear after progression')
 attributes[case[2]]=nil
 label,ready=actions.primary()
 expect(label==nil and not ready,'unreplicated upgrade state invented a prerequisite')
 attributes[case[2]]={}
 label,ready=actions.primary()
 expect(label==nil and not ready,'malformed upgrade state invented a prerequisite')
 attributes[case[2]]=case[3];upgrade.attributes.PickupOwnerUserId=202
 label,ready=actions.primary()
 expect(label==nil and not ready,'foreign reservation gained a prerequisite carry action')
 upgrade.attributes.PickupOwnerUserId=0;upgrade.attributes.State='Consumed'
 label,ready=actions.primary()
 expect(label==nil and not ready,'consumed upgrade gained a prerequisite carry action')
end
attributes.HotbarSlot2ItemType='LunarBraceletT3';env.hoveredWorldItem=t2
label,ready=actions.primary()
expect(label==nil and not ready,'higher tier mislabeled as missing predecessor')
attributes.OxygenCapacityTier=2;env.hoveredWorldItem=item('OxygenCapacityUpgradeT2')
label,ready=actions.primary()
expect(label==nil and not ready,'applied oxygen upgrade mislabeled as missing predecessor')
print('PASS '..checks..' total bracelet and QA I16 eligibility checks')
`;
const mobileStart = client.indexOf('updateMobileControls = function()');
const mobileEnd = client.indexOf('\nend', mobileStart);
const mobile = client.slice(mobileStart, mobileEnd + 4);
const fixture = read('tools/onboarding/bracelet-interaction-fixture.luau')
  .replace('Color3 = constructor,', 'Vector2 = constructor, UDim2 = constructor, Color3 = constructor,')
  .replace('local env = {', 'local env = { GameConfig = config,')
  .replace('local actions = load(clientSource, env)', 'env.Workspace=env.workspace\nlocal actions = load(clientSource, env)');
const source = `local configSource=[====[return {${['LOADOUT','GROUND_TOOLS','UPGRADES','OXYGEN','RUN_OPENING','WORLD_ITEMS','BRACELET_ONBOARDING','SACK'].map(section).join('\n').replaceAll(/Enum\.[\w.]+\.Value/g, '0')}}]====]\n`
  + `local catalogSource=[====[${read('src/shared/Modules/UpgradeCatalog.luau')}]====]\n`
  + `local clientSource=[====[${names.map(fn).join('\n')}\n${mobile}\nreturn {controller=InteractionController,primary=getPrimaryInteractPresentation,desktop=updateDesktopEatPrompt,store=updateDesktopStorePrompt,mobile=updateMobileControls}]====]\n`
  + fixture + eligibilityTests;
fs.mkdirSync('tmp/bracelet-pickup-20261010', {recursive:true});
const output = 'tmp/bracelet-pickup-20261010/bracelet-interaction-tests.luau';
fs.writeFileSync(output, source);
const result = spawnSync('tmp/class-integration/luau-cli/luau.exe', [output], {encoding:'utf8'});
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
process.exitCode = result.status ?? 1;
