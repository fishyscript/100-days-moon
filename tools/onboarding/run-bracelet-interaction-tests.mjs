import fs from 'node:fs';
import {spawnSync} from 'node:child_process';

// Exercise the production client actions against the real upgrade catalog.
// Instance attributes, UI state and packet transport are engine doubles.
const read = file => fs.readFileSync(file, 'utf8');
const client = read('src/client/Controllers/InteractionController.luau');
const config = read('src/shared/Config/GameConfig.luau');
const hudConfig = read('src/shared/Config/HUDConfig.luau');
function tableLiteral(source, marker) {
  const markerIndex = source.indexOf(marker);
  if (markerIndex < 0) throw Error(`Missing production table ${marker}`);
  const start = source.indexOf('{', markerIndex);
  let depth = 0;
  for (let i = start; i < source.length; i++) {
    if (source[i] === '{') depth++;
    if (source[i] === '}' && --depth === 0) return source.slice(start, i + 1);
  }
  throw Error(`Unclosed production table ${marker}`);
}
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
  'isStorable', 'getPrimaryInteractPresentation',
];
for (const name of ['_getPickupBlockedText', '_getUpgradeRequirementText', '_getStoreActionText']) {
  if (client.includes(`function InteractionController.${name}(`)) names.push(`InteractionController.${name}`);
}
if (client.includes('function InteractionController._getUpgradeActionText(')) {
  names.push('InteractionController._getUpgradeActionText');
}
const eligibilityTests = `
env.isSackEquipped=function()return true end
env.getPrimaryInteractPresentation=actions.primary
env.pendingDraggedItem=nil;env.activeDraggedItem=nil;env.dragUsesTouch=false
env.Workspace=env.workspace
local worldAttributes={RunState='Active',OpeningBraceletUnfundedCount=1}
env.workspace.GetAttribute=function(_,key)return worldAttributes[key]end
env.GameConfig=config
local starter=item('Pickaxe');starter.attributes.OpeningStarterPickaxe=true
attributes.OpeningPickaxeClaimed=true;env.hoveredWorldItem=starter
presentation=actions.primary()
expect(presentation.label=='Blocked' and presentation.state=='Blocked' and presentation.reason=='Already Claimed','claimed starter still offers touch pickup')
starter.attributes.OpeningStarterPickaxe=false
presentation=actions.primary()
expect(presentation.label=='Pick Up' and presentation.state=='Ready','claim restriction leaked onto ordinary tools')
starter.attributes.OpeningStarterPickaxe=true;attributes.OpeningPickaxeClaimed=false
presentation=actions.primary()
expect(presentation.label=='Pick Up' and presentation.state=='Ready','unclaimed starter lost pickup')
attributes.OpeningPickaxeClaimed=nil
presentation=actions.primary()
expect(presentation.label=='Pick Up' and presentation.state=='Ready','unreplicated claim was guessed')

local coal=item('CoalFragment');coal.attributes.PickupToHotbar=false;coal.attributes.Storable=true;coal.attributes.OpeningRequiredCoal=true
env.hoveredWorldItem=coal
presentation=actions.primary()
expect(presentation.label=='Pick Up' and presentation.state=='Ready','coal reservation blocked touch carry')
env.activeDraggedItem=coal;env.dragUsesTouch=true
presentation=actions.primary()
expect(presentation.label=='Drop' and presentation.state=='Ready','coal reservation blocked touch release')
local storeButton={}
env.storeButton=storeButton
env.VisualSystem={SetMobileActionVisible=function(button,value)button.Visible=value end,SetMobileActionState=function(button,active,ready,state)button.Active=active;button.ready=ready;button.state=state;if state=='Blocked' then button.Text='Blocked' end end}
env.setButtonText=function(button,text)button.Text=text end
env.InteractionController.IsEquippedLoadoutItemDroppable=function()return false end
actions.mobile()
expect(storeButton.Visible and storeButton.Text=='Blocked' and storeButton.state=='Blocked' and not storeButton.ready,'reserved coal still offers touch STORE')
for _,demand in {0,-1,'unknown'} do
 worldAttributes.OpeningBraceletUnfundedCount=demand
 actions.mobile()
 expect(storeButton.Text=='Store' and storeButton.ready,'coal stayed reserved after demand cleared or became unknown')
end
worldAttributes.OpeningBraceletUnfundedCount=nil;actions.mobile()
expect(storeButton.Text=='Store' and storeButton.ready,'unreplicated demand was guessed')
worldAttributes.OpeningBraceletUnfundedCount=1;coal.attributes.OpeningRequiredCoal=false;actions.mobile()
expect(storeButton.Text=='Store' and storeButton.ready,'ordinary coal inherited opening reservation')

env.activeDraggedItem=nil;env.dragUsesTouch=false
for _,case in {
 {'LunarBraceletT2','HotbarSlot2ItemType','', 'REQUIRES STORAGE BRACELET TIER 1','LunarBraceletT1'},
 {'LunarTechPickaxeT3','HotbarSlot1ItemType','Pickaxe','REQUIRES PICKAXE TIER 2','LunarTechPickaxeT2'},
 {'OxygenCapacityUpgradeT2','OxygenCapacityTier',0,'REQUIRES OXYGEN TIER 1',1},
} do
 local upgrade=item(case[1]);env.hoveredWorldItem=upgrade;attributes[case[2]]=case[3]
 presentation=actions.primary()
 expect(presentation.label=='Pick Up' and presentation.state=='Ready' and presentation.reason==titleCase.Convert(case[4]),'missing upgrade prerequisite vanished or blocked carry: '..case[1])
 -- A prerequisite is advisory. Touch can still carry, and a held unusable
 -- upgrade retains its existing release action instead of sending Use.
 local grabbed,released=0,0
 target=upgrade
 controller._requestBeginDrag=function(value)expect(value==upgrade,'wrong carry target');grabbed+=1 end
 controller._requestEndDrag=function()released+=1 end
 controller._activatePrimaryInteract()
 expect(grabbed==1,'prerequisite suppressed carry')
 env.activeDraggedItem=upgrade;env.dragUsesTouch=true
 presentation=actions.primary()
 expect(presentation.label=='Drop' and presentation.state=='Ready','unusable held upgrade lost release')
 controller._activatePrimaryInteract()
 expect(released==1,'unusable held upgrade did not release')
 env.activeDraggedItem=nil;env.dragUsesTouch=false
 attributes[case[2]]=case[5]
 presentation=actions.primary()
 expect((presentation.label=='Equip' or presentation.label=='Use') and presentation.state=='Ready','prerequisite label did not clear after progression')
 attributes[case[2]]=nil
 presentation=actions.primary()
 expect(presentation==nil,'unreplicated upgrade state invented a prerequisite')
 attributes[case[2]]={}
 presentation=actions.primary()
 expect(presentation==nil,'malformed upgrade state invented a prerequisite')
 attributes[case[2]]=case[3];upgrade.attributes.PickupOwnerUserId=202
 presentation=actions.primary()
 expect(presentation==nil,'foreign reservation gained a prerequisite carry action')
 upgrade.attributes.PickupOwnerUserId=0;upgrade.attributes.State='Consumed'
 presentation=actions.primary()
 expect(presentation==nil,'consumed upgrade gained a prerequisite carry action')
end
attributes.HotbarSlot2ItemType='LunarBraceletT3';env.hoveredWorldItem=t2
presentation=actions.primary()
expect(presentation==nil,'higher tier mislabeled as missing predecessor')
attributes.OxygenCapacityTier=2;env.hoveredWorldItem=item('OxygenCapacityUpgradeT2')
presentation=actions.primary()
expect(presentation==nil,'applied oxygen upgrade mislabeled as missing predecessor')
print('PASS '..checks..' total bracelet and QA I16 eligibility checks')

-- The actual controller and notification source run together. Repeated target
-- refreshes must not reset a pill's lifetime or publish on desktop.
local primaryButton={}
env.mineButton=primaryButton
env.isMiningActionAvailable=function()return false end
env.primaryToolActions={}
env.hoveredWorldItem=starter
starter.attributes.OpeningStarterPickaxe=true
attributes.OpeningPickaxeClaimed=true
local before=#notices
actions.mobile()
expect(primaryButton.Text=='Blocked' and primaryButton.state=='Blocked','claimed pickup did not render Blocked')
expect(primaryButton.Active and primaryButton.Visible,'blocked presentation changed the primary input contract')
expect(#notices==before+1,'blocked pickup failed to publish one reason')
local notice=notices[#notices]
expect(notice.text=='Already Claimed' and notice.kind=='Problem','blocked pickup notice did not use Title Case Problem copy')
expect(notice.key==hudConfig.TOUCH_BUTTONS.NOTIFICATION.KEY_PREFIX..'primary','primary reason lacks its own key')
expect(notice.seconds==hudConfig.TOUCH_BUTTONS.NOTIFICATION.LIFETIME_SECONDS,'touch notice ignored configured lifetime')
for _=1,5 do actions.mobile()end
expect(#notices==before+1,'unchanged blocked reason repeated on every refresh')
env.UserInputService.TouchEnabled=false;actions.mobile()
expect(not primaryButton.Visible and #notices==before+1,'desktop displayed touch reason feedback')
env.UserInputService.TouchEnabled=true;actions.mobile()
expect(#notices==before+2,'returning to touch did not rearm visible feedback')
attributes.OpeningPickaxeClaimed=false;actions.mobile()
expect(primaryButton.Text=='Pick Up' and primaryButton.ready,'ready pickup kept the blocked label')
attributes.OpeningPickaxeClaimed=true;actions.mobile()
expect(#notices==before+3,'clear then blocked did not publish a new reason transition')

attributes.HotbarSlot2ItemType='';env.hoveredWorldItem=t2
actions.mobile()
expect(primaryButton.Text=='Pick Up' and primaryButton.ready and primaryButton.Active,'advisory warning replaced the carry action')
expect(#notices==before+4 and notices[#notices].text=='Requires Storage Bracelet Tier 1','changed advisory reason did not publish once')
actions.mobile()
expect(#notices==before+4,'unchanged advisory reason repeated')

env.hoveredWorldItem=nil;env.activeDraggedItem=coal;env.dragUsesTouch=true
attributes.SackCount=5;attributes.SackCapacity=5
actions.mobile()
expect(storeButton.Text=='Blocked' and storeButton.state=='Blocked' and storeButton.Active,'full bracelet presentation changed input or failed to block its label')
expect(notices[#notices].text=='Bracelet Full' and notices[#notices].key==hudConfig.TOUCH_BUTTONS.NOTIFICATION.KEY_PREFIX..'store','store refusal did not use its own source')
local fullCount=#notices;actions.mobile()
expect(#notices==fullCount,'full bracelet repeated unchanged reason')
for _,capacity in {10,'unknown',0,-1} do
 attributes.SackCapacity=capacity;actions.mobile()
 expect(storeButton.Text=='Store' and storeButton.ready,'free or unknown capacity fabricated a storage refusal')
end
attributes.SackCapacity=nil;actions.mobile()
expect(storeButton.Text=='Store' and storeButton.ready,'unreplicated capacity fabricated a storage refusal')
attributes.SackCapacity=5;attributes.SackCount=nil;actions.mobile()
expect(storeButton.Text=='Store' and storeButton.ready,'unreplicated count fabricated a storage refusal')
coal.attributes.OpeningRequiredCoal=true
actions.mobile()
expect(notices[#notices].text=='Carry to Grinder' and storeButton.Text=='Blocked','reserved-coal reason was lost when bracelet count was unknown')
local reservationCount=#notices;actions.mobile()
expect(#notices==reservationCount,'reserved-coal reason repeated')
env.dragUsesTouch=false;actions.mobile()
expect(not storeButton.Visible and #notices==reservationCount,'desktop carry published a touch storage reason')
env.dragUsesTouch=true
coal.attributes.OpeningRequiredCoal=false

env.FUEL_INTAKE_CONFIG=config.GENERATOR.FUEL_INTAKE
env.draggedFuelAtIntake=true
worldAttributes[config.RUN_OPENING.OXYGEN_RESERVE.FUEL_BLOCKED_ATTRIBUTE_NAME]=true
actions.mobile()
expect(primaryButton.Text=='Blocked' and primaryButton.state=='Blocked' and primaryButton.Active,'fuel-intake refusal must be Blocked without disabling the dispatcher')
expect(notices[#notices].text==titleCase.Convert(config.GENERATOR.FUEL_INTAKE.BLOCKED_ACTION_TEXT),'fuel-intake reason disappeared')
local fuelCount=#notices;actions.mobile()
expect(#notices==fuelCount,'fuel-intake reason repeated')
local fuelRelease=0
controller._requestEndDrag=function()fuelRelease+=1 end
controller._activatePrimaryInteract()
expect(fuelRelease==1,'blocked fuel presentation prevented the existing release action')
worldAttributes[config.RUN_OPENING.OXYGEN_RESERVE.FUEL_BLOCKED_ATTRIBUTE_NAME]=false
actions.mobile()
expect(primaryButton.Text=='Insert' and primaryButton.ready,'unblocked intake failed to restore Insert')

env.activeDraggedItem=nil;env.draggedFuelAtIntake=false;env.pendingDraggedItem=coal
env.pendingReleaseRequested=false;actions.mobile()
expect(primaryButton.Text=='Grabbing' and primaryButton.state=='NotReady','in-progress grab became Blocked')
env.pendingReleaseRequested=true;actions.mobile()
expect(primaryButton.Text=='Releasing' and primaryButton.state=='NotReady','in-progress release became Blocked')
env.pendingDraggedItem=nil;env.isMiningActionAvailable=function()return true end
actions.mobile()
expect(primaryButton.Text=='Mine' and primaryButton.state=='NotReady','mining without aim became Blocked')
env.isMiningActionAvailable=function()return false end
env.primaryToolActions.Ranged={label='NO CHARGE',ready=false}
actions.mobile()
expect(primaryButton.Text=='No Charge' and primaryButton.state=='NotReady','empty rifle lost its not-ready label')
expect(#notices==fuelCount,'plain not-ready actions published false blocked reasons')
env.primaryToolActions={};actions.mobile()
expect(not primaryButton.Visible,'missing action visibility changed')

-- Release list item 9: touch can drop items the primary button eats or uses.
local dropButton={}
env.dropButton=dropButton
local food=item('RationBar')
env.isConsumable=function(candidate)return candidate==food end
env.activeDraggedItem=coal;env.dragUsesTouch=true;env.endingDrag=false;actions.mobile()
expect(not dropButton.Visible,'ordinary carried coal shows Drop Item although its primary button drops it')
env.activeDraggedItem=food;actions.mobile()
expect(dropButton.Visible and dropButton.Text=='Drop Item' and dropButton.Active,'carried food on touch has no way to drop it')
local dropped=0
controller._requestEndDrag=function()dropped+=1 end
local eaten=0
controller._requestContextDraggedItem=function()eaten+=1 end
controller._activatePrimaryInteract()
expect(eaten==1 and dropped==0,'the primary button stopped eating carried food')
env.endingDrag=true;actions.mobile()
expect(not dropButton.Visible,'Drop Item stayed up while the drop was ending')
env.endingDrag=false;env.dragUsesTouch=false;actions.mobile()
expect(not dropButton.Visible,'a desktop carry showed the touch Drop Item button')
env.dragUsesTouch=true;env.isCraftingOutputInteractionActive=function()return true end;actions.mobile()
expect(not dropButton.Visible,'crafting-output interaction showed Drop Item for a non-output item')
env.isCraftingOutputInteractionActive=function()return false end
env.isConsumable=function()return false end
env.activeDraggedItem=nil;actions.mobile()
expect(not dropButton.Visible,'Drop Item showed with nothing carried')
print('PASS '..checks..' total structured touch presentation and notification checks')
`;
const mobileStart = client.indexOf('updateMobileControls = function()');
const mobileEnd = client.indexOf('\nend', mobileStart);
const mobile = client.slice(mobileStart, mobileEnd + 4);
const fixture = read('tools/onboarding/bracelet-interaction-fixture.luau')
  .replace('Color3 = constructor,', 'Vector2 = constructor, UDim2 = constructor, Color3 = constructor,')
  .replace('local env = {', 'local env = { GameConfig = config,')
  .replace('local actions = load(clientSource, env)', 'env.Workspace=env.workspace\nlocal actions = load(clientSource, env)');
const source = `local configSource=[====[return {${['LOADOUT','GROUND_TOOLS','UPGRADES','OXYGEN','RUN_OPENING','WORLD_ITEMS','BRACELET_ONBOARDING','SACK','GENERATOR'].map(section).join('\n').replaceAll(/Enum\.[\w.]+\.Value/g, '0')}}]====]\n`
  + `local hudConfigSource=[====[${hudConfig.slice(hudConfig.indexOf('local itemIcons ='),hudConfig.indexOf('return table.freeze({'))}\nreturn {TOUCH_BUTTONS=${tableLiteral(hudConfig,'TOUCH_BUTTONS = table.freeze({')},NOTIFICATIONS=${tableLiteral(hudConfig,'NOTIFICATIONS = table.freeze({')}}]====]\n`
  + `local titleCaseSource=[====[${read('src/shared/Modules/TitleCase.luau')}]====]\n`
  + `local touchPresentationSource=[====[${read('src/shared/UI/TouchActionPresentation.luau')}]====]\n`
  + `local notificationSourcesSource=[====[${read('src/shared/UI/HUDNotificationSources.luau')}]====]\n`
  + `local catalogSource=[====[${read('src/shared/Modules/UpgradeCatalog.luau')}]====]\n`
  + `local clientSource=[====[${names.map(fn).join('\n')}\n${mobile}\nreturn {controller=InteractionController,primary=getPrimaryInteractPresentation,mobile=updateMobileControls}]====]\n`
  + fixture + eligibilityTests;
fs.mkdirSync('tmp/bracelet-pickup-20261010', {recursive:true});
const output = 'tmp/bracelet-pickup-20261010/bracelet-interaction-tests.luau';
fs.writeFileSync(output, source);
const result = spawnSync('tmp/class-integration/luau-cli/luau.exe', [output], {encoding:'utf8'});
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
process.exitCode = result.status ?? 1;
