import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
const moduleSource=fs.readFileSync('src/server/Modules/WorldItemPlacementRules.luau','utf8');
const worldSource=fs.readFileSync('src/server/Systems/WorldItemSystem.luau','utf8');
const clientSource=fs.readFileSync('src/client/Controllers/InteractionController.luau','utf8');
const region=(start,end)=>{
 const a=worldSource.indexOf(start),b=worldSource.indexOf(end,a+start.length);
 if(a<0||b<0)throw Error(`Missing production region ${start}`);
 return worldSource.slice(a,b);
};
const clientRegion=(start,end)=>{
 const a=clientSource.indexOf(start),b=clientSource.indexOf(end,a+start.length);
 if(a<0||b<0)throw Error(`Missing client production region ${start}`);
 return clientSource.slice(a,b);
};
const engineDoubles=fs.readFileSync('tools/bug-reports/grinder-tests.luau','utf8').split('local rules = load("Intake")')[0];
const cases=`
local rules=load('Placement')
local n=0
local function expect(condition,message) n+=1; assert(condition,message) end
local origin=vector.new(0,2,0)
local destination=vector.new(4,2,0)
local clear=function() return false end
local noHit=function() return nil end
local function floor(point) return point.Y<1 end
local function resolve(from,to,occupied,sweep)
 return rules.ResolveDragPosition(from,to,0.1,3,0.5,occupied,sweep)
end
local free=resolve(origin,destination,clear,noHit)
expect(free.X==4 and free.Y==2,'free-air release moved')
local blocked=resolve(origin,destination,clear,function() return 2 end)
expect(math.abs(blocked.X-1.9)<0.001,'swept box crossed wall')
local overlapping=resolve(origin,vector.new(4,0,0),floor,noHit)
expect(overlapping.X==origin.X and overlapping.Y==origin.Y,'unsafe final overlap did not preserve clear pose')
local initial=resolve(nil,vector.new(0,0,0),floor,noHit)
expect(initial and initial.Y==1,'initial embedded item not lifted to first clear position')
expect(resolve(nil,origin,function() return true end,noHit)==nil,'fully obstructed search accepted occupied pose')
expect(resolve(origin,vector.new(0/0,1,0),clear,noHit)==nil,'NaN destination accepted')
expect(resolve(origin,destination,clear,function() return 0 end).X==0,'zero-distance obstruction crossed')
-- Carrier fallback: free pose plus a clear path from the carrier's body.
local function carrier(anchor,to,occupied,sweep) return rules.ResolveCarrierPath(anchor,to,3,0.5,occupied,sweep) end
local anchor=vector.new(4,3,0)
local follow=carrier(anchor,destination,clear,noHit)
expect(follow and follow.X==4 and follow.Y==2,'carrier path did not accept a free pose')
local lifted=carrier(anchor,vector.new(4,0,0),floor,noHit)
expect(lifted and lifted.Y==1,'carrier path did not lift an embedded pose')
expect(carrier(origin,destination,clear,function() return 1 end)==nil,'carrier path crossed an obstruction')
expect(carrier(anchor,destination,function() return true end,noHit)==nil,'carrier path accepted an occupied pose')
expect(carrier(vector.new(0/0,0,0),destination,clear,noHit)==nil,'NaN carrier anchor accepted')
-- Run the production ray setup and UpdateDrag against queryable decoration
-- followed by a solid wall, matching the native gantry obstruction regression.
do
 local RaycastParams={new=function() return {RespectCanCollide=false} end}
 local Enum={RaycastFilterType={Exclude=1}}
 ${region('local dragRaycastParams =','local dropRaycastParams =')}
 local WorldItemSystem={}
 local player={Character={}}
 local part={Position=vector.new(0,2,0)}
 local root={Position=vector.new(0,2,0)}
 local record={part=part,root=part,state='Dragged',owner=player,revision=1,lastUpdateAt=0,clearanceRadius=.5}
 local draggedByPlayer={[player]=record}
 local RunState={CanPlayerAct=function() return true end}
 local function getInteractionAction() return nil end
 local GameConfig={NETWORK={MAX_DRAG_UPDATES_PER_SECOND=30},WORLD_ITEMS={MAX_DRAG_DISTANCE=18}}
 local function isFiniteNumber(x) return type(x)=='number' and x==x and math.abs(x)<math.huge end
 local function isFiniteVector3(v) return isFiniteNumber(v.X) and isFiniteNumber(v.Y) and isFiniteNumber(v.Z) end
 local getRootPart=function() return root end
 local resolveDragClearance=function(_,_,point) return point end
 local setRecordPosition=function(r,point) r.part.Position=point end
 local WorldItemReleaseRules={Begin=function() return {} end,Update=function(state) return state end}
 local RELEASE_MOTION_CONFIG={}
 local dragPositionChanged={Fire=function() end}
 local scene={}
 local Workspace={Raycast=function(_,_,direction,params)
  local nearest=nil
  for _,surface in scene do
   local eligible=if params.RespectCanCollide then surface.CanCollide else surface.CanQuery
   if eligible and surface.distance<=direction.Magnitude and (nearest==nil or surface.distance<nearest.Distance) then
    nearest={Distance=surface.distance,Instance=surface}
   end
  end
  return nearest
 end}
 ${region('function WorldItemSystem.UpdateDrag(', 'function WorldItemSystem.EndDrag(')}
 local decoration={CanCollide=false,CanQuery=true,distance=3}
 local wall={CanCollide=true,CanQuery=true,distance=7}
 scene={decoration}
 WorldItemSystem.UpdateDrag(player,1,vector.new(10,2,0),true)
 expect(part.Position.X==10,'queryable noncollidable gantry pulled a clear tray drag away from its target')
 scene={decoration,wall}
 WorldItemSystem.UpdateDrag(player,1,vector.new(10,2,0),true)
 expect(part.Position.X==6.5,'solid wall behind decoration did not retain collision clearance')
 scene={wall}
 WorldItemSystem.UpdateDrag(player,1,vector.new(10,2,0),true)
 expect(part.Position.X==6.5,'collidable wall no longer limits drag')
 scene={}
 WorldItemSystem.UpdateDrag(player,1,vector.new(30,2,0),true)
 expect(part.Position.X==18,'collision filter change bypassed maximum drag distance')
 expect(decoration.CanQuery and dragRaycastParams.IgnoreWater==false,'drag fix changed decorative query or water semantics')
end
-- Execute the real client predictor as well: its sent target must not be
-- shortened by decoration that the authoritative server deliberately ignores.
do
 local RaycastParams={new=function() return {RespectCanCollide=false} end}
 local Enum={RaycastFilterType={Exclude=1}}
 ${clientRegion('local interactionRaycastParams =','local releaseRaycastParams =')}
 local VECTOR_EPSILON=1e-5
 local GameConfig={WORLD_ITEMS={ITEM_SIZE=2},CRAFTING={GAME_MAP_NAME='GameMap'}}
 local root={Position=vector.new(0,2,0)}
 local character={}
 local corpse={}
 local item={GetAttribute=function(_,key) return if key=='DragClearanceRadius' then 2 else nil end}
 local activeDraggedItem=item
 local localPlayer={Character=character}
 local InteractionController={_pickupRaycastFilter={}}
 local getCarryableRoot=function(value) assert(value==item);return corpse end
 local scene={}
 local Workspace={FindFirstChild=function()return nil end,Raycast=function(_,_,direction,params)
  local nearest=nil
  for _,surface in scene do
   local excluded=table.find(params.FilterDescendantsInstances or {},surface.parent)~=nil
   local eligible=if params.RespectCanCollide then surface.CanCollide else surface.CanQuery
   if not excluded and eligible and surface.distance<=direction.Magnitude and (nearest==nil or surface.distance<nearest.Distance) then
    nearest={Distance=surface.distance,Instance=surface}
   end
  end
  return nearest
 end}
 ${clientRegion('local function refreshRaycastFilter()', 'InteractionController._selectionFilterRefreshQueued =')}
 ${clientRegion('local function clampLocalDragTarget(', 'local function getScreenDragPosition(')}
 refreshRaycastFilter()
 local destination=vector.new(10,2,0)
 local decoration={CanCollide=false,CanQuery=true,distance=3}
 local wall={CanCollide=true,CanQuery=true,distance=7}
 scene={decoration}
 expect(clampLocalDragTarget(item,root,destination).X==10,'client query-only decoration blocks a corpse before the intake')
 scene={decoration,wall}
 expect(clampLocalDragTarget(item,root,destination).X==5,'client corpse clearance does not preserve the actual wall behind decoration')
 scene={wall}
 expect(clampLocalDragTarget(item,root,destination).X==5,'client physical wall clamp changed')
 wall.CanQuery=false
 expect(clampLocalDragTarget(item,root,destination).X==5,'client ignored a collidable non-queryable wall')
 scene={}
 expect(clampLocalDragTarget(item,root,destination).X==10,'client unobstructed carry changed')
 expect(clampLocalDragTarget(item,root,root.Position)==root.Position,'client zero-length drag changed')
 scene={{CanCollide=true,CanQuery=true,distance=1,parent=character},{CanCollide=true,CanQuery=true,distance=2,parent=corpse}}
 expect(clampLocalDragTarget(item,root,destination).X==10,'client drag filter hits its player or carried ragdoll')
 scene={decoration}
 expect(Workspace:Raycast(root.Position,destination-root.Position,interactionRaycastParams).Instance==decoration,'pickup query no longer sees noncollidable queryable objects')
 expect(not interactionRaycastParams.RespectCanCollide and dragRaycastParams.RespectCanCollide,'pickup and drag queries must retain separate collision policies')
 activeDraggedItem=nil;localPlayer.Character=nil;refreshRaycastFilter()
 expect(#dragRaycastParams.FilterDescendantsInstances==0 and #interactionRaycastParams.FilterDescendantsInstances==0,'client query filters retained an old character or ragdoll')
end
print('PASS '..n..' drag volume and safe release cases')
`;
const file=path.resolve('tmp/onboarding-overhaul-20261009/placement-tests.luau');
fs.mkdirSync(path.dirname(file),{recursive:true});
fs.writeFileSync(file,`local sources={Placement=[====[${moduleSource}]====]}\n${engineDoubles}\n${cases}`);
const result=spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'),[file],{encoding:'utf8'});
process.stdout.write(result.stdout||'');process.stderr.write(result.stderr||'');process.exitCode=result.status??1;
