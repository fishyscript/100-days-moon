import fs from 'node:fs';
import {spawnSync} from 'node:child_process';
const source=fs.readFileSync('src/client/Controllers/InteractionController.luau','utf8');
const configSource=fs.readFileSync('src/shared/Config/GameConfig.luau','utf8');
const pileMaxSkips=Number(configSource.match(/\bWORLD_ITEMS = \{[\s\S]*?\bPILE_MAX_SKIPS\s*=\s*(\d+)/)?.[1]);
if(pileMaxSkips!==3)throw Error('GameConfig.WORLD_ITEMS.PILE_MAX_SKIPS must start at 3');
const openingSource=fs.readFileSync('src/shared/Modules/RunOpeningRules.luau','utf8');
// Extracted rule tests cannot catch module-wide register exhaustion in Studio.
for(const optimization of ['-O0','-O1']){
 const compile=spawnSync('tmp/class-integration/luau-cli/luau-compile.exe',['--null',optimization,'src/client/Controllers/InteractionController.luau'],{encoding:'utf8'});
 if(compile.status!==0)throw Error(compile.error?.message??compile.stderr??'Interaction controller compilation failed');
}
function region(start,end,text=source){const a=text.indexOf(start),b=text.indexOf(end,a+start.length);if(a<0||b<0)throw Error(start);return text.slice(a,b);}
const engine=fs.readFileSync('tools/bug-reports/grinder-tests.luau','utf8').split('local rules = load("Intake")')[0];
const script=`${engine}
local Vector3=vector
local Vector2={new=function(x,y)return vector.new(x,y,0)end}
local RaycastParams={new=function()
 local values={}
 return setmetatable({}, {
  __index=function(_,key)return if key=='FilterDescendantsInstances' and values[key] then table.clone(values[key]) else values[key]end,
  __newindex=function(_,key,value)values[key]=if key=='FilterDescendantsInstances' then table.clone(value) else value end,
 })
end}
local Enum={RaycastFilterType={Exclude=1},PreferredInput={Touch='Touch',KeyboardAndMouse='Mouse'}}
local GameConfig={CRAFTING={GAME_MAP_NAME='GameMap',CRAFT_AREA_NAME='CraftArea',FABRICATOR_NAME='Fabricator',GRINDER={MODEL_NAME='Grinder'}},RESCUE={INTERACTION_ROOT_NAME='InteractionRoot'},RUN_OPENING={ATTRIBUTES={PHASE='RunOpeningPhase'},PICKAXES={ITEM_ATTRIBUTE_NAME='OpeningStarterPickaxe',CLAIMED_ATTRIBUTE_NAME='OpeningPickaxeClaimed'}},WORLD_ITEMS={GRAB_DISTANCE=16,SELECTION_RAY_DISTANCE=100,PILE_MAX_SKIPS=${pileMaxSkips},PICKUP_AIM_ASSIST_TOUCH_RADIUS_PIXELS=30,PICKUP_AIM_ASSIST_DESKTOP_RADIUS_PIXELS=10,ACTION_LABELS={ALREADY_CLAIMED='ALREADY CLAIMED'}}}
local UpgradeCatalog={GetStartingPickaxeItemType=function()return 'Pickaxe'end}
local RunOpeningRules={}
${region('function RunOpeningRules.CanPerformAction(', 'function RunOpeningRules.CanAcceptFuel(',openingSource)}
local WORLD_ITEM_TAG='WorldItem'
local WORLD_ITEM_ROOT_TAG='WorldItemRoot'
local WORLD_ITEM_HANDLE_REFERENCE_NAME='WorldItemHandle'
local CARRYABLE_ASTRONAUT_TAG='CarryableAstronaut'
local CollectionService={HasTag=function(_,instance,tag)return instance.tags[tag]==true end}
local function node(name,parent,className)
 local n={Name=name,Parent=parent,ClassName=className or 'BasePart',children={},tags={},Position=vector.new(5,0,0),Size=vector.new(1,1,1),attrs={State='World',DragOwnerUserId=0,PickupOwnerUserId=0}}
 if parent then parent.children[name]=n end
 function n:FindFirstChild(key)return self.children[key]end
 function n:IsDescendantOf(root)local p=self.Parent;while p do if p==root then return true end;p=p.Parent end;return false end
 function n:GetAttribute(key)return self.attrs[key]end
 function n:IsA(className)return self.ClassName==className end
 return n
end
local Workspace=node('Workspace')
local map=node('GameMap',Workspace)
local area=node('CraftArea',map)
local fab=node('Fabricator',area)
local grinder=node('Grinder',area)
local worldItems=node('WorldItems',Workspace,'Folder')
local function worldItem(name)
 local itemRoot=node(name,worldItems,'Model');itemRoot.tags[WORLD_ITEM_ROOT_TAG]=true
 local handle=node('WorldItemCollider',itemRoot);handle.tags[WORLD_ITEM_TAG]=true
 local reference=node(WORLD_ITEM_HANDLE_REFERENCE_NAME,itemRoot,'ObjectValue');reference.Value=handle
 local artwork=node('Artwork',itemRoot)
 return handle,artwork,itemRoot
end
local output=worldItem('Bracelet')
local character=node('Character',Workspace)
local corpse=node('CarriedCorpse',Workspace)
local root={Position=vector.zero}
local localPlayer={Character=character,UserId=1,attrs={}}
function localPlayer:GetAttribute(key)return self.attrs[key]end
local activeDraggedItem=nil
local scene={}
local directMiss=false
local rayCalls={}
local sceneForRay=nil
local function excluded(part,params)
 for _,entry in params.FilterDescendantsInstances or {} do if part==entry or part:IsDescendantOf(entry) then return true end end
 return false
end
function Workspace:Raycast(origin,direction,params)
 table.insert(rayCalls,{origin=origin,direction=direction,params=params,excluded=params.FilterDescendantsInstances})
 if directMiss and direction.Magnitude>50 then return nil end
 for _,part in (if sceneForRay then sceneForRay(direction) else scene) do
  if not excluded(part,params) and (part.Position-origin).Magnitude<=direction.Magnitude then return {Instance=part,Position=part.Position} end
 end
 return nil
end
local camera={CFrame={Position=vector.zero},ViewportPointToRay=function()return {Origin=vector.zero,Direction=vector.new(1,0,0)}end,WorldToViewportPoint=function(_,p)return vector.new(0,0,p.X),true end}
Workspace.CurrentCamera=camera
local UserInputService={PreferredInput='Mouse'}
local getRootPart=function()return root end
${region('local function findTaggedAncestor(', 'local function getRootPart(')}
local craftingOutputActive=false
local isCraftingOutputInteractionActive=function()return craftingOutputActive end
local isReservedCraftedOutput=function(item)return item.attrs.CraftingAuthorized==true end
local VECTOR_EPSILON=1e-5
local InteractionController={_pickupRaycastFilter={}}
${region('function InteractionController._getPickupBlockedText(', 'function InteractionController._getUpgradeRequirementText(')}
${region('function InteractionController._canUseWorldActions(', 'local function isReservedCraftedOutput(')}
local deferred={}
local task={defer=function(callback)table.insert(deferred,callback)end}
${region('local interactionRaycastParams =','local releaseRaycastParams =')}
${region('local function refreshRaycastFilter()', 'local function getViewportPosition(')}
local ReleasePresentationController={presentation=nil}
${region('local PickupAimAssist =','local function getMiningAimFromResult(')}
local count=0
local function expect(value,message)count+=1;assert(value,message)end
refreshRaycastFilter()
local function first(params)return Workspace:Raycast(vector.zero,vector.new(100,0,0),params)end
for _,machine in {fab,grinder} do
 local plate=node('SolidSupport',machine)
 local gantry=node('QueryableGantry',node('Art',machine))
 scene={gantry,plate,output}
 expect(getDirectWorldItem(Vector2.new(0,0))==output,machine.Name..' blocks direct item selection')
 expect(first(interactionRaycastParams).Instance==gantry,'machine exclusion leaked into mining/interaction')
 expect(first(dragRaycastParams).Instance==gantry,'machine exclusion leaked into carry collision')
 directMiss=true;UserInputService.PreferredInput='Touch';PickupAimAssist.targets={[output]=true}
 expect(getDirectWorldItem(Vector2.new(0,0))==output,machine.Name..' blocks touch aim-assist item selection')
 directMiss=false;UserInputService.PreferredInput='Mouse'
end
local wall=node('Wall',Workspace)
scene={wall,output}
expect(getDirectWorldItem(Vector2.new(0,0))==nil,'unrelated wall no longer blocks pickup')
scene={output};output.attrs.DragOwnerUserId=2
expect(getDirectWorldItem(Vector2.new(0,0))==nil,'another player carry became selectable')
output.attrs.DragOwnerUserId=0;output.attrs.PickupOwnerUserId=2
expect(getDirectWorldItem(Vector2.new(0,0))==nil,'another player reserved output became selectable')
output.attrs.PickupOwnerUserId=0;output.Position=vector.new(30,0,0)
expect(getDirectWorldItem(Vector2.new(0,0))==nil,'selection ignored pickup range')
output.Position=vector.new(5,0,0)
-- A released item hidden behind its falling stand-in can't be grabbed where it hangs.
ReleasePresentationController.presentation={item=output}
expect(getDirectWorldItem(Vector2.new(0,0))==nil,'the hidden real item of a falling release was selectable')
ReleasePresentationController.presentation={item=wall}
expect(getDirectWorldItem(Vector2.new(0,0))==output,'another item falling blocked selection')
ReleasePresentationController.presentation=nil
local front,frontArtwork,frontRoot=worldItem('FrontTool')
local function resetFront()
 front.attrs={State='World',DragOwnerUserId=0,PickupOwnerUserId=0}
 front.Position=vector.new(5,0,0)
 craftingOutputActive=false
 output.attrs.CraftingAuthorized=nil
 output.attrs.OpeningStarterPickaxe=nil
 output.attrs.LoadoutItemType=nil
 Workspace.attrs.RunOpeningPhase='NormalRun'
 localPlayer.attrs.OpeningPickaxeClaimed=nil
end
local function selectScene(parts,touch)
 scene=parts;directMiss=touch==true
 UserInputService.PreferredInput=if touch then 'Touch' else 'Mouse'
 PickupAimAssist.targets={[output]=true};table.clear(rayCalls)
 return getDirectWorldItem(Vector2.new(0,0))
end
for _,touch in {false,true} do
 local mode=if touch then 'touch assist' else 'direct'
 for _,blocked in {
  {key='State',value='Locked',name='locked item'},
  {key='DragOwnerUserId',value=2,name='another player carry'},
  {key='PickupOwnerUserId',value=2,name='another player reserved item'},
 } do
  resetFront();front.attrs[blocked.key]=blocked.value
  local selected,hit=selectScene({frontArtwork,front,output},touch)
  expect(selected==output,mode..' did not look past '..blocked.name)
  expect(hit==output.Position,mode..' returned the skipped item hit position')
  expect(#rayCalls==(if touch then 3 else 2),mode..' did not skip the whole root including artwork and collider in one skip')
  local first=rayCalls[if touch then 2 else 1];local retry=rayCalls[#rayCalls]
  expect(first.origin==retry.origin and first.direction==retry.direction,mode..' retry changed the origin or ray range')
  expect(first.params==retry.params,mode..' allocated different raycast params for the retry')
  expect(not excluded(frontArtwork,pickupRaycastParams),mode..' retained temporary exclusions after success')
 end
 resetFront();Workspace.attrs.RunOpeningPhase='FirstContact'
 output.attrs.OpeningStarterPickaxe=true;output.attrs.LoadoutItemType='Pickaxe'
 expect(selectScene({frontArtwork,output},touch)==output,mode..' did not skip a world-action-gated item to an eligible starter pickaxe')
 resetFront();craftingOutputActive=true;output.attrs.CraftingAuthorized=true
 expect(selectScene({frontArtwork,output},touch)==output,mode..' did not preserve crafting-output authorization when skipping')
 resetFront();front.attrs.State='Locked'
 for _,blocker in {wall,node('Terrain',Workspace,'Terrain')} do
  expect(selectScene({blocker,frontArtwork,output},touch)==nil,mode..' skipped unrelated '..blocker.Name)
  expect(selectScene({frontArtwork,blocker,output},touch)==nil,mode..' skipped '..blocker.Name..' behind an unavailable item')
  expect(not excluded(frontArtwork,pickupRaycastParams),mode..' retained temporary exclusions after occlusion')
 end
 local siblingWall=node('PileSupport',worldItems)
 expect(selectScene({frontArtwork,siblingWall,output},touch)==nil,mode..' excluded geometry outside the unavailable world-item root')
 resetFront()
 local selected=selectScene({frontArtwork,output},touch)
 expect(selected==(if touch then nil else front),mode..' looked through a usable front item')
 resetFront();front.attrs.State='Locked'
 expect(selectScene({frontArtwork},touch)==nil,mode..' returned an unavailable item after an empty retry')
 resetFront()
 expect(selectScene({frontArtwork,output},touch)==(if touch then nil else front),mode..' leaked exclusions into the next selection')
 resetFront();front.attrs.State='Locked';output.Position=vector.new(30,0,0)
 expect(selectScene({frontArtwork,output},touch)==nil,mode..' selected a rear item outside player grab range')
 output.Position=vector.new(5,0,0)
end
-- The server refuses even carrying a claimed starter, so selection looks past it to a
-- usable rear item, but falls back to it (for its ALREADY CLAIMED label) when nothing is
-- behind. During FirstContact all its actions are gated.
resetFront();front.attrs.OpeningStarterPickaxe=true;front.attrs.LoadoutItemType='Pickaxe'
localPlayer.attrs.OpeningPickaxeClaimed=true
expect(selectScene({frontArtwork,output},false)==output,'claimed starter blocked a usable rear item')
expect(selectScene({frontArtwork},false)==front,'claimed starter alone lost its refusal-label fallback')
directMiss=true;UserInputService.PreferredInput='Touch';PickupAimAssist.targets={[front]=true}
expect(getDirectWorldItem(Vector2.new(0,0))==front,'claimed starter refusal changed NormalRun touch selection eligibility')
Workspace.attrs.RunOpeningPhase='FirstContact'
expect(selectScene({frontArtwork,output},false)==nil,'claimed starter bypassed the FirstContact world-action gate')
resetFront()
local loose=node('LooseWorldItem',worldItems);loose.tags[WORLD_ITEM_TAG]=true;loose.attrs.State='Locked'
expect(selectScene({loose,output},false)==output,'unrooted world-item handle was not skipped on its own')
local unavailable={}
for index=1,4 do
 local handle,artwork=worldItem('Blocked'..index);handle.attrs.State='Locked'
 table.insert(unavailable,artwork)
end
for _,touch in {false,true} do
 local mode=if touch then 'touch assist' else 'direct'
 expect(selectScene({unavailable[1],unavailable[2],unavailable[3],output},touch)==output,mode..' did not allow exactly three skips')
 expect(#rayCalls==(if touch then 5 else 4),mode..' cast count changed at the three-skip boundary')
 expect(selectScene({unavailable[1],unavailable[2],unavailable[3],unavailable[4],output},touch)==nil,mode..' exceeded the three-skip limit')
 expect(#rayCalls==(if touch then 5 else 4),mode..' cast again after exhausting the skip budget')
 GameConfig.WORLD_ITEMS.PILE_MAX_SKIPS=1
 expect(selectScene({unavailable[1],output},touch)==output,mode..' ignored the configured one-skip allowance')
 expect(selectScene({unavailable[1],unavailable[2],output},touch)==nil,mode..' ignored the configured one-skip cap')
 GameConfig.WORLD_ITEMS.PILE_MAX_SKIPS=0
 expect(selectScene({unavailable[1],output},touch)==nil,mode..' skipped with the configured budget disabled')
 expect(#rayCalls==(if touch then 2 else 1),mode..' retried when the skip budget was zero')
 GameConfig.WORLD_ITEMS.PILE_MAX_SKIPS=3
end
local alternate=worldItem('AlternateBracelet');alternate.Position=vector.new(5,1,0)
local firstCandidate=nil
local projectedCandidate=nil
local originalProjection=camera.WorldToViewportPoint
camera.WorldToViewportPoint=function(_,position)
 projectedCandidate=if position==output.Position then output else alternate
 if firstCandidate==nil then firstCandidate=projectedCandidate end
 return vector.new(0,0,position.X),true
end
sceneForRay=function()
 if projectedCandidate==firstCandidate then return {unavailable[1],unavailable[2],unavailable[3],projectedCandidate} end
 return {unavailable[1],unavailable[2],unavailable[3],unavailable[4],projectedCandidate}
end
directMiss=false;UserInputService.PreferredInput='Touch';PickupAimAssist.targets={[output]=true,[alternate]=true};table.clear(rayCalls)
expect(PickupAimAssist.Get(Vector2.new(0,0),camera,root)==firstCandidate,'touch assist leaked skipped roots between candidate visibility tests')
expect(#rayCalls==8,'touch assist did not give each candidate its own three-skip budget')
camera.WorldToViewportPoint=originalProjection;sceneForRay=nil
directMiss=false;UserInputService.PreferredInput='Mouse'
local oldFab=fab;fab=node('Fabricator',area);oldFab.Parent=nil
refreshRaycastFilter();scene={node('NewArt',fab),output}
expect(getDirectWorldItem(Vector2.new(0,0))==output,'replacement machine did not enter the filter')
expect(not table.find(pickupRaycastParams.FilterDescendantsInstances,oldFab),'replacement retained stale machine root')
activeDraggedItem=corpse;refreshRaycastFilter()
expect(table.find(pickupRaycastParams.FilterDescendantsInstances,character)~=nil and table.find(pickupRaycastParams.FilterDescendantsInstances,corpse)~=nil,'pickup filter lost character/carried-item exclusion')
expect(table.find(dragRaycastParams.FilterDescendantsInstances,corpse)~=nil,'drag filter lost carried-item exclusion')
Workspace.children.GameMap=nil;refreshRaycastFilter()
expect(not table.find(pickupRaycastParams.FilterDescendantsInstances,fab),'removed map remained in selection filter')
InteractionController._queueSelectionFilterRefresh(node('UnrelatedDecoration'))
expect(#deferred==0,'unrelated descendant queued a filter refresh')
Workspace.children.GameMap=map
InteractionController._queueSelectionFilterRefresh(map)
InteractionController._queueSelectionFilterRefresh(area)
InteractionController._queueSelectionFilterRefresh(fab)
expect(#deferred==1,'related descendant bursts were not coalesced')
table.remove(deferred,1)()
expect(table.find(pickupRaycastParams.FilterDescendantsInstances,fab)~=nil,'deferred add did not refresh machine roots')
InteractionController._queueSelectionFilterRefresh(fab)
area.children.Fabricator=nil
table.remove(deferred,1)()
expect(not table.find(pickupRaycastParams.FilterDescendantsInstances,fab),'deferred remove retained the old machine root')
print('PASS '..count..' actual item selection, pile skips, touch, ownership, and collision isolation assertions')
`;
const file='tmp/bracelet-pickup-20261010/selection-tests.luau';fs.mkdirSync('tmp/bracelet-pickup-20261010',{recursive:true});fs.writeFileSync(file,script);
const run=spawnSync('tmp/class-integration/luau-cli/luau.exe',[file],{encoding:'utf8'});process.stdout.write(run.stdout??'');process.stderr.write(run.stderr??'');process.exitCode=run.status??1;
