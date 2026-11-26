import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const source = fs.readFileSync('src/server/Systems/WorldItemSystem.luau', 'utf8');
const placement = fs.readFileSync('src/server/Modules/WorldItemPlacementRules.luau', 'utf8');
const start = source.indexOf('local function carrierBlocked(');
const end = source.indexOf('local function releaseDrag(', start);
if (start < 0 || end < 0) throw Error('Missing production drag-clearance function');
const engine = fs.readFileSync('tools/bug-reports/grinder-tests.luau', 'utf8').split('local rules = load("Intake")')[0];
const code = `local sources={Placement=[====[${placement}]====]}
${engine}
local Vector3=vector
Vector3.yAxis=vector.new(0,1,0)
vectorMeta.__unm=function(v)return v*-1 end
local CFrame=frame
local frameNew=frame.new
function frame.new(...)
 local value=frameNew(...)
 return setmetatable(value,{__mul=function(a,_)return a end})
end
local WorldItemPlacementRules=load('Placement')
local GameConfig={WORLD_ITEMS={DROP_SURFACE_CLEARANCE_STUDS=.1,DRAG_RECOVERY_LIFT_STUDS=3,DROP_SEARCH_STEP_STUDS=.5,DRAG_STUCK_TOLERANCE_STUDS=.01}}
local Enum={RaycastFilterType={Exclude=1,Include=2}}
local OverlapParams={new=function()return {}end}
local RaycastParams={new=function()return {}end}
local wall=false
local queries={overlap=0,terrain=0,sweep=0,reach=0}
local Workspace={Terrain={}}
-- GroundQuery as WorldItemSystem uses it: Terrain first, no flat ground folder in this fixture.
local GroundQuery={AppendGroundExclusion=function(list)return list end,GroundRaycastParams=function()return {FilterType=Enum.RaycastFilterType.Include,FilterDescendantsInstances={Workspace.Terrain}}end}
local Players={GetPlayers=function()return {{Character={}}}end}
local WorldItemSystem={GetWorldItemsContainer=function()return {}end}
function Workspace:GetPartBoundsInBox(pose,size,params)
 queries.overlap+=1
 assert(params.RespectCanCollide and params.FilterType==Enum.RaycastFilterType.Exclude,'solid overlap collision policy changed')
 return if wall and pose.Position.X+size.X*.5>4 and pose.Position.X-size.X*.5<4.5 then {{}} else {}
end
function Workspace:Raycast(origin,direction,params)
 if params.FilterType==Enum.RaycastFilterType.Exclude then
  -- Carrier reach ray: solid geometry only; the wall is a slab at X 4 to 4.5.
  queries.reach+=1
  assert(params.RespectCanCollide,'carrier reach ray stopped respecting solid geometry')
  local a,b=origin.X,origin.X+direction.X
  return if wall and math.min(a,b)<4.5 and math.max(a,b)>4 then {Position=vector.new(4,origin.Y,origin.Z)} else nil
 end
 queries.terrain+=1
 assert(params.FilterType==Enum.RaycastFilterType.Include and params.FilterDescendantsInstances[1]==Workspace.Terrain,'terrain footprint query changed filters')
 if origin.Y>=0 and origin.Y+direction.Y<=0 then
  return {Position=vector.new(origin.X,0,origin.Z)}
 end
 return nil
end
function Workspace:Blockcast(pose,size,direction,params)
 queries.sweep+=1
 assert(params.RespectCanCollide,'sweep stopped respecting solid geometry')
 local fraction=nil
 if direction.Y<0 and pose.Position.Y-size.Y*.5>=0 then
  local groundFraction=(pose.Position.Y-size.Y*.5)/-direction.Y
  if groundFraction<=1 then fraction=groundFraction end
 end
 if wall and direction.X>0 and pose.Position.X+size.X*.5<=4 then
  local wallFraction=(4-size.X*.5-pose.Position.X)/direction.X
  if wallFraction<=1 then fraction=if fraction then math.min(fraction,wallFraction) else wallFraction end
 end
 return if fraction then {Distance=direction.Magnitude*fraction} else nil
end
${source.slice(start, end)}
local record={part={CFrame=frame.new(),Size=vector.new(2,2,2)},root={},lastClearDragPosition=nil}
record.part.CFrame.Rotation={}
local owner={Character={}}
local count=0
local function expect(value,message)count+=1;assert(value,message)end
local function close(a,b)return math.abs(a-b)<1e-6 end
local function resolve(y)
 record.lastClearDragPosition=nil
 return resolveDragClearance(record,owner,vector.new(0,y,0))
end
local lifted=resolve(.95)
expect(lifted~=nil and lifted.Y>=1.1,'Terrain penetration was accepted as an initially clear drag pose')
expect(close(lifted.Y,1.45),'embedded pickup did not use the first valid bounded lift step')
local touching=resolve(1)
expect(touching~=nil and close(touching.Y,1.5),'exact terrain contact bypassed positive surface clearance')
local narrowGap=resolve(1.05)
expect(narrowGap~=nil and close(narrowGap.Y,1.55),'sub-clearance gap was missed because the terrain ray stopped at the collider bottom')
for _, clearY in {1.1,1.2,2,6} do
 local clear=resolve(clearY)
 expect(clear~=nil and close(clear.Y,clearY),'already clear pickup was lifted or rejected')
end
expect(resolve(-3.1)==nil,'recovery exceeded the configured maximum lift')
wall=true;record.lastClearDragPosition=nil
expect(resolveDragClearance(record,owner,vector.new(5,2,0))==nil,'solid wall overlap was accepted by terrain fix')
record.lastClearDragPosition=vector.new(0,2,0)
local blocked=resolveDragClearance(record,owner,vector.new(5,2,0))
expect(blocked~=nil and close(blocked.X,2.9) and close(blocked.Y,2),'wall sweep no longer preserves body clearance')
wall=false;record.lastClearDragPosition=vector.new(0,2,0)
local free=resolveDragClearance(record,owner,vector.new(7,4,2))
expect(free~=nil and close(free.X,7) and close(free.Y,4) and close(free.Z,2),'valid free-air throw target changed')
record.lastClearDragPosition=vector.new(0,3,0)
local downward=resolveDragClearance(record,owner,vector.new(0,0,0))
expect(downward~=nil and close(downward.Y,1.1),'downward release did not stop at floor with surface clearance')
-- A carry dragged along the ground can't leave its last clear pose (every step clips the
-- surface clearance), so it froze and dropped back at the pickup spot on release.
record.lastClearDragPosition=vector.new(0,1.1,0)
local stuck=resolveDragClearance(record,owner,vector.new(3,1,0))
expect(stuck~=nil and close(stuck.X,0) and close(stuck.Y,1.1),'grounded carry without a carrier anchor changed')
record.lastClearDragPosition=vector.new(0,1.1,0)
local followed=resolveDragClearance(record,owner,vector.new(3,1,0),vector.new(3,3,0))
expect(followed~=nil and close(followed.X,3) and close(followed.Y,1.5),'grounded carry did not follow its carrier at the first clear lift')
wall=true;record.lastClearDragPosition=vector.new(0,2,0)
local walled=resolveDragClearance(record,owner,vector.new(5,2,0),vector.new(0,2,0))
expect(walled~=nil and close(walled.X,2.9),'carrier anchor let an item into a wall')
-- A noclipped carrier beyond the wall asks for a clear spot on its side: the item stays.
record.lastClearDragPosition=vector.new(2.9,2,0)
local noclip=resolveDragClearance(record,owner,vector.new(6,2,0),vector.new(7,2,0))
expect(noclip~=nil and close(noclip.X,2.9),'carrier on the far side of a wall pulled an item through it')
-- Discord bug report 2026-11-10: a carrier that walked round the fabricator (every step clear)
-- stays linked, so the item stuck on its back follows instead of dropping back there.
record.lastClearDragPosition=vector.new(2.9,2,0)
record.carrierLinked=true;record.carrierAnchor=vector.new(6,2,3)
local linked=resolveDragClearance(record,owner,vector.new(6,2,0),vector.new(7,2,0))
expect(linked~=nil and close(linked.X,6) and close(linked.Y,2),'a linked carrier past the wall left its item stuck behind it')
expect(record.carrierLinked==true,'a clear step broke the carrier link')
-- A step through the wall breaks the link, and the item stays put.
record.lastClearDragPosition=vector.new(2.9,2,0)
record.carrierLinked=true;record.carrierAnchor=vector.new(2,2,0)
local stepped=resolveDragClearance(record,owner,vector.new(6,2,0),vector.new(7,2,0))
expect(stepped~=nil and close(stepped.X,2.9),'a carrier that stepped through a wall pulled its item through')
expect(record.carrierLinked==false and record.carrierAnchor.X==7,'a step through a wall kept the carrier link')
local still=resolveDragClearance(record,owner,vector.new(6,2,0),vector.new(7,2,0))
expect(still~=nil and close(still.X,2.9),'a broken link came back without a clear line')
-- A clear line from the stuck item to the carrier links it again.
wall=false;record.lastClearDragPosition=vector.new(0,1.1,0)
local relinked=resolveDragClearance(record,owner,vector.new(3,1,0),vector.new(3,3,0))
expect(relinked~=nil and close(relinked.X,3) and record.carrierLinked==true,'a clear line did not restore the carrier link')
wall=true
wall=false
expect(queries.terrain>0 and queries.overlap>0 and queries.sweep>0 and queries.reach>0,'terrain, solid overlap, sweep or reach path was not exercised')
print('PASS '..count..' terrain clearance, bounded recovery, wall, and throw assertions')
`;
const file = path.resolve('tmp/onboarding-overhaul-20261009/terrain-clearance-tests.luau');
fs.mkdirSync(path.dirname(file), { recursive: true });
fs.writeFileSync(file, code);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
