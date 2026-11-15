import fs from 'node:fs';
import path from 'node:path';
import {spawnSync} from 'node:child_process';
const source=fs.readFileSync('src/server/Systems/WorldItemSystem.luau','utf8');
const start=source.indexOf('function WorldItemSystem.TryBeginDrag(');
const end=source.indexOf('function WorldItemSystem.UpdateDrag(',start);
if(start<0||end<0)throw Error('Missing production first-grab boundary');
const poseStart=source.indexOf('local function setRecordPosition(');
const poseEnd=source.indexOf('local function sendDragState(',poseStart);
if(poseStart<0||poseEnd<0)throw Error('Missing production model-movement boundary');
const doubles=fs.readFileSync('tools/bug-reports/grinder-tests.luau','utf8').split('local rules = load("Intake")')[0];
const body=`
local WorldItemSystem={}
local Vector3=vector
local checks=0
local function expect(condition,message) checks+=1;assert(condition,message) end
local player={UserId=17,Character={}}
local attributes={}
local item={Position=vector.new(0,0,0),GetAttribute=function(_,key)return attributes[key]end,SetAttribute=function(_,key,value)attributes[key]=value end}
local torso={Position=vector.new(0,0,0)}
local corpseModel={IsA=function(_,class)return class=='Model'end,TranslateBy=function(_,offset)item.Position+=offset;torso.Position+=offset end}
local root={Position=vector.new(0,2,0)}
local record={part=item,root=corpseModel,state='World',revision=0,pickupOwnerUserId=0,rigidCarry=true,moveWholeModel=true}
local recordsByPart={[item]=record}
local draggedByPlayer={}
local RunState={CanPlayerAct=function()return true end}
local function getInteractionAction() return nil end
local CollectionService={HasTag=function()return true end}
local WORLD_ITEM_TAG='WorldItem'
local GameConfig={WORLD_ITEMS={GRAB_DISTANCE=12},NETWORK={MAX_DRAG_UPDATES_PER_SECOND=20}}
local DragReason={Busy=1,Invalid=2,NotAlive=3,TooFar=4,None=0}
local function isRecordRootInWorkspace()return true end
local function isFiniteVector3()return true end
local function getRootPart()return root end
local function nextRevision(revision)return revision+1 end
local function beginRigidCarry(value) value.frozen=true;return true end
local function finishRigidCarry(value) value.frozen=false end
local carrierChecks={}
local function carrierBlocked(_,from,to) table.insert(carrierChecks,{from=from,to=to});return false end
local clearance=vector.new(0,1,0)
local function resolveDragClearance(value,owner,destination)
 expect(value.frozen,'initial clearance queried before ragdoll was frozen')
 expect(owner==player and destination==item.Position,'clearance did not resolve actual initial pickup pose')
 return clearance
end
${source.slice(poseStart,poseEnd)}
local WorldItemReleaseRules={Begin=function(position)return {position=position}end}
local function transition(value,expected,nextState)
 expect(value.state==expected,'first grab transitioned from wrong state')
 value.state=nextState;return true
end
local function startDragWatchdog()end
local function notifyDragStarted()end
local OnboardingAnalyticsSystem={RecordOnboardingMilestone=function()end}
${source.slice(start,end)}
local accepted,revision=WorldItemSystem.TryBeginDrag(player,item)
expect(accepted and revision==1,'first grab rejected a recoverable corpse')
expect(record.lastClearDragPosition==clearance,'initial clear pose not retained')
expect(#carrierChecks==1 and carrierChecks[1].to==root.Position,'a first grab did not check its carrier line')
expect(record.carrierAnchor==root.Position and record.carrierLinked==true,'a first grab did not link its carrier')
expect((item.Position-clearance).Magnitude==0,'first grab remembers lifted safe pose but leaves corpse at embedded pickup pose')
expect((torso.Position-clearance).Magnitude==0,'first grab moved only the invisible handle and left the corpse behind')
expect((record.releaseMotionState.position-item.Position).Magnitude==0,'first grab seeds release motion at the obsolete embedded pose')
expect(record.frozen and record.state=='Dragged' and record.owner==player,'first grab lost rigid carry or ownership')
expect(attributes.DragOwnerUserId==player.UserId and attributes.Revision==1,'first grab published stale ownership or revision')
local acceptedAgain=WorldItemSystem.TryBeginDrag(player,item)
expect(not acceptedAgain and record.revision==1,'duplicate first grab acquired another claim')
-- Releasing and grabbing an already-clear corpse must use the same initialization.
record.state='World';record.owner=nil;record.frozen=false;draggedByPlayer[player]=nil
clearance=item.Position
local acceptedSecond,revisionSecond=WorldItemSystem.TryBeginDrag(player,item)
expect(acceptedSecond and revisionSecond==2 and (item.Position-clearance).Magnitude==0,'second-grab behavior differs from first-grab safe initialization')
print('PASS '..checks..' first-grab clearance and ownership assertions')
`;
const file=path.resolve('tmp/onboarding-followup-20261010/first-grab-tests.luau');
fs.mkdirSync(path.dirname(file),{recursive:true});fs.writeFileSync(file,`local sources={}\n${doubles}\n${body}`);
const result=spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'),[file],{encoding:'utf8'});
process.stdout.write(result.stdout||'');process.stderr.write(result.stderr||'');process.exitCode=result.status??1;
