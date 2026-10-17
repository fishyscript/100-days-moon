import fs from 'node:fs';
import {spawnSync} from 'node:child_process';
const source=fs.readFileSync('src/client/Controllers/InteractionController.luau','utf8');
// Extracted rule tests cannot catch module-wide register exhaustion in Studio.
for(const optimization of ['-O0','-O1']){
 const compile=spawnSync('tmp/class-integration/luau-cli/luau-compile.exe',['--null',optimization,'src/client/Controllers/InteractionController.luau'],{encoding:'utf8'});
 if(compile.status!==0)throw Error(compile.error?.message??compile.stderr??'Interaction controller compilation failed');
}
function region(start,end){const a=source.indexOf(start),b=source.indexOf(end,a+start.length);if(a<0||b<0)throw Error(start);return source.slice(a,b);}
const engine=fs.readFileSync('tools/bug-reports/grinder-tests.luau','utf8').split('local rules = load("Intake")')[0];
const script=`${engine}
local Vector3=vector
local Vector2={new=function(x,y)return vector.new(x,y,0)end}
local RaycastParams={new=function()return {}end}
local Enum={RaycastFilterType={Exclude=1},PreferredInput={Touch='Touch',KeyboardAndMouse='Mouse'}}
local GameConfig={CRAFTING={GAME_MAP_NAME='GameMap',CRAFT_AREA_NAME='CraftArea',FABRICATOR_NAME='Fabricator',GRINDER={MODEL_NAME='Grinder'}},ORGANIC_PROCESSOR={MODEL_NAME='Organic_Processor'},WORLD_ITEMS={GRAB_DISTANCE=16,SELECTION_RAY_DISTANCE=100,PICKUP_AIM_ASSIST_TOUCH_RADIUS_PIXELS=30,PICKUP_AIM_ASSIST_DESKTOP_RADIUS_PIXELS=10}}
local function node(name,parent)
 local n={Name=name,Parent=parent,children={},Position=vector.new(5,0,0),Size=vector.new(1,1,1),attrs={State='World',DragOwnerUserId=0,PickupOwnerUserId=0}}
 if parent then parent.children[name]=n end
 function n:FindFirstChild(key)return self.children[key]end
 function n:IsDescendantOf(root)local p=self.Parent;while p do if p==root then return true end;p=p.Parent end;return false end
 function n:GetAttribute(key)return self.attrs[key]end
 return n
end
local Workspace=node('Workspace')
local map=node('GameMap',Workspace)
local area=node('CraftArea',map)
local fab=node('Fabricator',area)
local grinder=node('Grinder',area)
local food=node('Organic_Processor',area)
local output=node('WorldItemCollider',node('Bracelet',node('WorldItems',Workspace)))
local character=node('Character',Workspace)
local corpse=node('CarriedCorpse',Workspace)
local root={Position=vector.zero}
local localPlayer={Character=character,UserId=1}
local activeDraggedItem=nil
local getCarryableRoot=function()return corpse end
local scene={}
local directMiss=false
local function excluded(part,params)
 for _,entry in params.FilterDescendantsInstances or {} do if part==entry or part:IsDescendantOf(entry) then return true end end
 return false
end
function Workspace:Raycast(_,direction,params)
 if directMiss and direction.Magnitude>50 then return nil end
 for _,part in scene do if not excluded(part,params) then return {Instance=part,Position=part.Position} end end
 return nil
end
local camera={CFrame={Position=vector.zero},ViewportPointToRay=function()return {Origin=vector.zero,Direction=vector.new(1,0,0)}end,WorldToViewportPoint=function(_,p)return vector.new(0,0,p.X),true end}
Workspace.CurrentCamera=camera
local UserInputService={PreferredInput='Mouse'}
local getRootPart=function()return root end
local resolveWorldItemHandle=function(part)return if part==output then output else nil end
local isCraftingOutputInteractionActive=function()return false end
local isReservedCraftedOutput=function()return true end
local VECTOR_EPSILON=1e-5
local InteractionController={_canUseWorldActions=function() return true end}
local deferred={}
local task={defer=function(callback)table.insert(deferred,callback)end}
${region('local interactionRaycastParams =','local releaseRaycastParams =')}
${region('local function refreshRaycastFilter()', 'local function getViewportPosition(')}
${region('local PickupAimAssist =','local function getMiningAimFromResult(')}
local count=0
local function expect(value,message)count+=1;assert(value,message)end
refreshRaycastFilter()
local function first(params)return Workspace:Raycast(vector.zero,vector.new(100,0,0),params)end
for _,machine in {fab,grinder,food} do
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
print('PASS '..count..' actual item selection, touch, ownership, and collision isolation assertions')
`;
const file='tmp/bracelet-pickup-20261010/selection-tests.luau';fs.mkdirSync('tmp/bracelet-pickup-20261010',{recursive:true});fs.writeFileSync(file,script);
const run=spawnSync('tmp/class-integration/luau-cli/luau.exe',[file],{encoding:'utf8'});process.stdout.write(run.stdout??'');process.stderr.write(run.stderr??'');process.exitCode=run.status??1;
