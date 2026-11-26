export default String.raw`
-- Offline engine/React doubles; the complete production AdaptiveGuidance component runs below.
local vectorMT = {}
local function vec(x, y, z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0}, vectorMT) end
vectorMT.__add=function(a,b)return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z)end
vectorMT.__sub=function(a,b)return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z)end
vectorMT.__unm=function(a)return vec(-a.X,-a.Y,-a.Z)end
vectorMT.__mul=function(a,b)return vec(a.X*b,a.Y*b,a.Z*b)end
vectorMT.__div=function(a,b)return vec(a.X/b,a.Y/b,a.Z/b)end
vectorMT.__index=function(a,k)
 if k=='Magnitude' then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end
 if k=='Unit' then return a/a.Magnitude end
 if k=='Dot' then return function(self,other)return self.X*other.X+self.Y*other.Y+self.Z*other.Z end end
end
local Vector3={new=vec,zero=vec(),one=vec(1,1,1),yAxis=vec(0,1,0)}
local Vector2={new=vec,zero=vec()}
local function frame(p)
 local f={Position=p,RightVector=vec(1,0,0),UpVector=vec(0,1,0),LookVector=vec(0,0,-1)}
 function f:ToObjectSpace(other)return frame(other.Position-self.Position)end
 return setmetatable(f,{__mul=function(a,b)return frame(a.Position+b.Position)end})
end
local function signal()
 local listeners={}
 return {Connect=function(_,fn)
  local c={Connected=true};function c:Disconnect()self.Connected=false end
  table.insert(listeners,{c=c,fn=fn});return c
 end,Wait=function()coroutine.yield()end,Fire=function()
  for _,l in listeners do if l.c.Connected then l.fn()end end
 end,Count=function()
  local count=0;for _,l in listeners do if l.c.Connected then count+=1 end end;return count
 end}
end
local created=0
local allInstances={}
local function instance(kind,parent,position)
 created+=1
 local value={ClassName=kind,Name=kind,Parent=parent,Position=position or vec(),Size=vec(2,2,2),attributes={},signals={},Visible=true,AbsolutePosition=vec(10,20),AbsoluteSize=vec(800,600)}
 function value:IsA(name)return name==kind or (name=='GuiObject' and (kind=='Frame' or kind=='ImageLabel')) or (name=='GuiButton' and kind=='TextButton')end
 function value:IsDescendantOf(root)
  local current=self.Parent
  while current do if current==root then return true end;current=current.Parent end
  return false
 end
 function value:GetAttribute(name)return self.attributes[name]end
 function value:SetAttribute(name,v)self.attributes[name]=v;if self.signals[name]then self.signals[name].Fire()end end
 function value:GetAttributeChangedSignal(name)
  if not self.signals[name]then self.signals[name]=signal()end;return self.signals[name]
 end
 function value:FindFirstChild(name)return self[name]end
 function value:FindFirstChildWhichIsA()return nil end
 function value:WaitForChild(name)return assert(self[name],name)end
 function value:GetPivot()return frame(self.Position)end
 function value:GetBoundingBox()return frame(self.center or self.Position),self.Size end
 function value:Destroy()self.Parent=nil;self.destroyed=true end
 table.insert(allInstances,value)
 return value
end
local Workspace=instance('Workspace')
local camera={CFrame=frame(vec()),ViewportSize=vec(800,600)}
function camera:WorldToViewportPoint(p)return p,p.X>=0 and p.X<=800 and p.Y>=0 and p.Y<=600 end
function camera:WorldToScreenPoint(p)local q,onScreen=self:WorldToViewportPoint(p);return q+vec(10,20),onScreen end
Workspace.CurrentCamera=camera
function Workspace:Raycast()return nil end
local character=instance('Model',Workspace)
character.HumanoidRootPart=instance('BasePart',character,vec())
local localPlayer=instance('Player');localPlayer.UserId=42;localPlayer.Character=character
local playerGui=instance('PlayerGui');localPlayer.PlayerGui=playerGui
local tagged={}
local ores={}
local astronauts={}
local renderStep=signal()
local tasks={}
local taskStub={wait=function()coroutine.yield()end,cancel=coroutine.close}
-- Delayed callbacks wait for the test to run them (the stall timer, done marks).
local delays={}
function taskStub.delay(seconds,fn)
 local thread=coroutine.create(fn);table.insert(delays,{seconds=seconds,thread=thread});return thread
end
function taskStub.spawn(fn)
 local thread=coroutine.create(fn);table.insert(tasks,thread)
 local ok,err=coroutine.resume(thread);assert(ok,err);return thread
end
local tweens={}
local TweenService={Create=function(_,object,info,goal)
 local tween={object=object,info=info,goal=goal,cancelled=false}
 function tween:Play()self.played=true end
 function tween:Cancel()self.cancelled=true end
 table.insert(tweens,tween);return tween
end}
local nodes={}
local function node(name)
 if not nodes[name]then nodes[name]=setmetatable({Name=name,Value=0,WaitForChild=function(_,child)return node(child)end},{__index=function(_,key)return node(key)end})end
 return nodes[name]
end
local function rgb(r,g,b)return {R=r/255,G=g/255,B=b/255,__type='Color3'}end
local Color3={new=function(r,g,b)return {R=r,G=g,B=b,__type='Color3'}end,fromRGB=rgb}
local UDim2={fromOffset=function(x,y)return {X={Scale=0,Offset=x},Y={Scale=0,Offset=y}}end,fromScale=function(x,y)return {X={Scale=x,Offset=0},Y={Scale=y,Offset=0}}end}
UDim2.new=function(xs,xo,ys,yo)return {X={Scale=xs,Offset=xo},Y={Scale=ys,Offset=yo}}end
local services={Workspace=Workspace,Players={LocalPlayer=localPlayer,GetPlayers=function()return {localPlayer}end},RunService={RenderStepped=renderStep},TweenService=TweenService,
 GuiService={GetGuiInset=function()return vec(0,20),vec()end},CollectionService={GetTagged=function(_,tag)return if tag=='WorldItem' then tagged elseif tag=='CarryableAstronaut' then astronauts else ores end,
  HasTag=function(_,item,tag)if tag~='WorldItem' then return false end;for _,v in tagged do if v==item then return true end end;return false end},
 UserInputService={GetLastInputType=function()return {Name='Keyboard'}end},PathfindingService={CreatePath=function()return {Status=node('Success'),ComputeAsync=function()end,Destroy=function()end}end}}
local React={Fragment='Fragment'}
local current,hookIndex,dirty=nil,0,false
function React.createElement(kind,props,children)return {kind=kind,props=props or {},children=children or {}}end
local function hook()
 hookIndex+=1
 if not current.hooks[hookIndex]then current.hooks[hookIndex]={}end
 return current.hooks[hookIndex]
end
local function same(a,b)
 if a==nil or b==nil or #a~=#b then return false end
 for i=1,#a do if a[i]~=b[i]then return false end end;return true
end
function React.useRef(value)local h=hook();if not h.ref then h.ref={current=value}end;return h.ref end
function React.useState(value)
 local h=hook();if not h.initialized then h.value=value;h.initialized=true end
 return h.value,function(nextValue)if h.value~=nextValue then h.value=nextValue;dirty=true end end
end
function React.useMemo(fn,deps)local h=hook();if not same(h.deps,deps)then h.value=fn();h.deps=deps end;return h.value end
function React.useEffect(fn,deps)
 local h=hook();if not same(h.deps,deps)then h.pending=fn;h.nextDeps=deps end
end
local lessonView={step=nil,stored=0,completedCueId=nil}
local goalView={goalId=nil,marks=false}
local goalReveals,activated=0,{}
local cache={React=React,Theme={Colors={}},MoonUIConfig={},FoundationNetwork={Packets={GuidanceCueTelemetry={send=function()end}}},
 Network={Packets={MeleeFeedback={listen=function()end,getListeners=function()return {}end}}},
 HUDNotifications={Clear=function()end,Update=function()end,SetActivated=function(key,callback)activated[key]=callback end},HUDNotificationSources={Objective=function()return nil end,Publish=function()end},
 SoundCues={play=function()end},
 -- Day 1 lessons: the tests set lessonView.step to drive a lesson cue.
 DayOneLessons=function()return lessonView end,
 -- Goal line: the tests set goalView to drive a goal cue and its marks.
 GoalLadder=function()return goalView,function()goalReveals+=1 end end}
local loadModule
loadModule=function(ref)
 local name=if type(ref)=='string' then ref else ref.Name
 if cache[name]~=nil then return cache[name]end
 local chunk=assert(loadstring(assert(sources[name],name),name))
 setfenv(chunk,setmetatable({game={GetService=function(_,service)return services[service] or node(service)end},script=node(name),require=loadModule,
  Vector2=Vector2,Vector3=Vector3,CFrame={identity=frame(vec()),new=function(x,y,z)return frame(vec(x,y,z))end,lookAt=function(at,toward,up)local f=frame(at);f.LookVector=(toward-at).Unit;f.UpVector=up;return f end},Color3=Color3,UDim2=UDim2,UDim={new=function(...)return {...}end},
  Enum=node('Enum'),Font={new=function()return {}end},TweenInfo={new=function(...)return {...}end},RaycastParams={new=function()return {}end},task=taskStub,
  NumberRange={new=function(...)return {...}end},NumberSequence={new=function(...)return {...}end},NumberSequenceKeypoint={new=function(...)return {...}end},ColorSequence={new=function(...)return {...}end},
  Instance={new=function(kind)return instance(kind)end},
  typeof=function(v)return if type(v)=='table' and v.__type then v.__type else typeof(v)end,
 },{__index=getfenv()}))
 cache[name]=chunk();return cache[name]
end
local GameConfig=loadModule('GameConfig')
local gameHud=instance('ScreenGui',playerGui);playerGui[GameConfig.CRAFTING.GAME_HUD_NAME]=gameHud
local controls=instance('Frame',gameHud);gameHud.DragControls=controls
local mineButton=instance('TextButton',controls);controls.MineButton=mineButton
local AdaptiveGuidance=loadModule('AdaptiveGuidance')
local function unmount(n)
 if not n then return end
 for _,h in n.hooks or {}do if h.cleanup then h.cleanup();h.cleanup=nil end end
 for _,child in n.children or {}do unmount(child)end
 if n.instance then n.instance:Destroy()end
 if n.ref then n.ref.current=nil end
end
local function reconcile(old,element,parent)
 if not element then unmount(old);return nil end
 if old and (old.kind~=element.kind or old.key~=element.props.key)then unmount(old);old=nil end
 local n=old or {kind=element.kind,key=element.props.key,hooks={},children={}}
 local children=element.children
 if type(n.kind)=='function'then
  current=n;hookIndex=0
  children={result=n.kind(element.props)}
 elseif n.kind~='Fragment'then
  if not n.instance then n.instance=instance(n.kind,parent)end
  for key,v in element.props do
   if key~='ref' and key~='key' and (not n.props or n.props[key]~=v)then n.instance[key]=v end
  end
  n.instance.Parent=parent
  if element.props.ref then element.props.ref.current=n.instance;n.ref=element.props.ref end
  parent=n.instance
 end
 n.props=element.props
 for key,child in n.children do if children[key]==nil then unmount(child);n.children[key]=nil end end
 for key,child in children do n.children[key]=reconcile(n.children[key],child,parent)end
 return n
end
local function effects(n)
 for _,child in n.children do effects(child)end
 for _,h in n.hooks do
  if h.pending then
   if h.cleanup then h.cleanup()end
   local fn=h.pending;h.pending=nil;h.deps=h.nextDeps;h.cleanup=fn()
  end
 end
end
local host=instance('Frame',playerGui)
local props={visible=true,helpRequested=true,blocked=false,phase=GameConfig.RUN_OPENING.PHASES.NORMAL_RUN,phaseStartedAt=0,now=20,desktopScale=1,reducedMotion=false}
local root=nil
local function render()
 local attempts=0
 repeat
  dirty=false;root=reconcile(root,React.createElement(AdaptiveGuidance,props),host);effects(root)
  attempts+=1;assert(attempts<12,'render loop')
 until not dirty
end
local function refresh()
 for _,thread in tasks do if coroutine.status(thread)=='suspended'then local ok,err=coroutine.resume(thread);assert(ok,err)end end
 render()
end
local cases=0
local function check(value,message)cases+=1;assert(value,message)end
local function find(name)
 local found={};for _,v in allInstances do if not v.destroyed and v.Name==name and v:IsDescendantOf(host)then table.insert(found,v)end end;return found
end
local function visible(name)
 local found={};for _,v in find(name)do if v.Visible then table.insert(found,v)end end;return found
end
local function guidanceColor(color)local expected=GameConfig.FOUNDATION.TUTORIAL.GUIDANCE_STYLE.COLOR;return color and color.R==expected.R and color.G==expected.G and color.B==expected.B end
local function loose(x,y,z)
 local item=instance('BasePart',Workspace,vec(x,y,z));item.CFrame=frame(item.Position)
 item.attributes={State='World',DragOwnerUserId=0,ItemType='Coal_Fragment',SourceOreNodeId='SelectedNode'};return item
end
localPlayer.attributes[GameConfig.RUN_OPENING.PICKAXES.CLAIMED_ATTRIBUTE_NAME]=true
localPlayer.attributes.Oxygen=100;localPlayer.attributes.MaxOxygen=100
localPlayer.attributes[GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME]=false
Workspace.attributes[GameConfig.BRACELET_ONBOARDING.UNFUNDED_COUNT_ATTRIBUTE_NAME]=1
local ore=instance('Model',Workspace,vec(100,100,10))
ore.attributes={OreType='Coal',WorldBandReady=true,Health=100,RemainingMaterialYield=12,NodeId='SelectedNode'}
ores={ore}
-- Reverse input order: nearest-first must be decided by the production component.
for i=8,1,-1 do table.insert(tagged,loose(i*50,100,10))end
-- The ground trail has its own per-frame connection while it is mounted.
local function trailFrames()
 for _,v in allInstances do if v.Name==GameConfig.FOUNDATION.TUTORIAL.GUIDANCE_STYLE.TRAIL_FOLDER_NAME and v.Parent==Workspace and not v.destroyed then return 1 end end
 return 0
end
render();refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==6,'configured coal cue must mount one arrow per piece, capped at six')
local arrows=visible('AdaptiveGuidanceTargetArrow')
check(#arrows==6,'all six on-screen loose pieces need arrows')
table.sort(arrows,function(a,b)return a.Position.X.Offset<b.Position.X.Offset end)
check(arrows[1].Position.X.Offset==50 and arrows[6].Position.X.Offset==300,'arrows must select nearest pieces, not tagged order')
check(#visible('AdaptiveGuidanceChevron')==0,'any on-screen arrow must suppress the edge fallback')
check(renderStep.Count()==1+trailFrames(),'all arrows and fallback must share one render connection')
local highlightCount=0
for _,v in allInstances do
 if v.Name=='AdaptiveGuidanceTargetHighlight' and v.Parent==Workspace then
  local style=GameConfig.FOUNDATION.TUTORIAL.GUIDANCE_STYLE
  highlightCount+=1;check(guidanceColor(v.FillColor) and guidanceColor(v.OutlineColor),'guidance highlight must use the tutorial colour')
  check(v.FillTransparency==style.FILL_TRANSPARENCY and v.OutlineTransparency==style.OUTLINE_TRANSPARENCY,'guidance highlight must use the configured opacity')
 end
 if v.Name=='AdaptiveGuidanceInteractPulse' and v.Parent==mineButton then check(guidanceColor(v.Color),'mine-button pulse must use the tutorial colour')end
end
check(highlightCount==8,'arrows must preserve every existing piece highlight')
check(arrows[1].Position.Y.Offset==77,'tip must clear bounds top/lift by configured gap and nudge')
local createdBefore=created
renderStep.Fire();renderStep.Fire()
check(created==createdBefore,'render must reuse arrow instances')
local nearest=tagged[8]
nearest.attributes.State='Dragged';nearest.attributes.DragOwnerUserId=42
renderStep.Fire()
check(#visible('AdaptiveGuidanceTargetArrow')==5,'grabbing a piece must hide its arrow before refresh')
nearest.attributes.State='World';nearest.attributes.DragOwnerUserId=0;nearest.Parent=nil
renderStep.Fire()
check(#visible('AdaptiveGuidanceTargetArrow')==5,'leaving Workspace must keep the arrow hidden')
refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==6,'refresh must replace removed target with next nearest piece')
tagged[7].attributes.GrinderContributorUserId=42
renderStep.Fire()
check(#visible('AdaptiveGuidanceTargetArrow')==5,'grinder claim must hide an arrow immediately')
tagged[6]:Destroy();renderStep.Fire()
check(#visible('AdaptiveGuidanceTargetArrow')==4,'destroyed piece must hide immediately')
refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==5,'refresh must remove claimed and destroyed targets')
for _,item in tagged do item.Position=vec(-100,100,10);item.CFrame=frame(item.Position)end
renderStep.Fire()
check(#visible('AdaptiveGuidanceTargetArrow')==0 and #visible('AdaptiveGuidanceChevron')==1,'off-screen pieces need the existing edge fallback')
tagged[1].Position=vec(200,100,-10);tagged[1].CFrame=frame(tagged[1].Position);renderStep.Fire()
check(#visible('AdaptiveGuidanceTargetArrow')==0,'behind-camera piece must stay hidden')
tagged[1].Position=vec(200,100,10);tagged[1].CFrame=frame(tagged[1].Position);renderStep.Fire()
check(#visible('AdaptiveGuidanceTargetArrow')==1 and #visible('AdaptiveGuidanceChevron')==0,'visible piece must immediately hide fallback')
-- Full cue transition through the real arbiter: with no loose pieces left the cue becomes
-- "mine coal", and the ore node (a station-like target, not a world item) gets its own arrow.
for _,item in tagged do item.Parent=nil end
refresh();renderStep.Fire()
local oreArrows=visible('AdaptiveGuidanceTargetArrow')
check(#find('AdaptiveGuidanceTargetArrow')==1 and #oreArrows==1 and renderStep.Count()==1+trailFrames(),'mine-coal cue must swap the piece arrows for one ore arrow on one projection')
check(oreArrows[1].Position.X.Offset==100 and oreArrows[1].Position.Y.Offset==77,'ore arrow must sit over the node bounds top')
local oreHighlights=0
for _,v in allInstances do if v.Name=='AdaptiveGuidanceTargetHighlight' and v.Parent==Workspace and not v.destroyed then oreHighlights+=1;check(v.Adornee==ore,'ore highlight must adorn the node itself')end end
check(oreHighlights==1,'mine-coal cue must keep exactly one highlight, on the ore')
local orePulse=nil
for _,tween in tweens do if tween.object.Adornee==ore and tween.goal.OutlineTransparency~=nil then orePulse=tween end end
check(orePulse~=nil and orePulse.played and not orePulse.cancelled,'the ore highlight outline must pulse')
refresh();refresh()
check(not orePulse.cancelled,'refresh ticks with the same target must not recreate the pulsing highlight')
ore.Position=vec(-100,100,10);renderStep.Fire()
check(#visible('AdaptiveGuidanceTargetArrow')==0 and #visible('AdaptiveGuidanceChevron')==1,'an off-screen ore must show the edge chevron at once')
ore.Position=vec(100,100,10);renderStep.Fire()
for _,v in visible('AdaptiveGuidanceChevron')do check(false,'an on-screen ore must hide the edge chevron')end
-- A target class with no bounds (here a Folder holding a part) gets no arrow, but the edge
-- chevron still points at it when it is off screen.
local oddOre=instance('Folder',Workspace)
oddOre.attributes=ore.attributes;local inner=instance('BasePart',oddOre,vec(-100,100,10))
function oddOre:FindFirstChildWhichIsA()return inner end
ores={oddOre};ore.Parent=nil
refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==0,'a target with no bounds gets no arrow')
check(#visible('AdaptiveGuidanceChevron')==1,'a boundless off-screen target must still get the edge chevron')
inner.Position=vec(100,100,10);renderStep.Fire()
check(#visible('AdaptiveGuidanceChevron')==0,'a boundless on-screen target must hide the edge chevron')
ores={ore};ore.Parent=Workspace;oddOre.Parent=nil
tagged={loose(100,100,10)};refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==1,'coal cue can remount')
props.blocked=true;render()
check(#find('AdaptiveGuidanceTargetArrow')==0 and renderStep.Count()==0,'blocked guidance must unmount arrows')
props.blocked=false;render();props.helpRequested=false;render()
check(#find('AdaptiveGuidanceTargetArrow')==0 and renderStep.Count()==0,'guide-off must unmount arrows')
props.helpRequested=true;props.reducedMotion=true
local tweenCount=#tweens;render();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==1 and #tweens==tweenCount,'reduced motion must mount static arrows without nudge tween')
props.desktopScale=2;render();renderStep.Fire()
check(visible('AdaptiveGuidanceTargetArrow')[1].Position.Y.Offset==53,'desktop scale must scale tip/nudge clearance')
props.desktopScale=1
local wrapper=instance('Model',Workspace,vec(100,80,10));wrapper.center=vec(100,100,10);wrapper.Size=vec(4,6,4)
local wrapped=loose(100,20,10);wrapped.Parent=wrapper
wrapper.WorldItemHandle=instance('ObjectValue',wrapper);wrapper.WorldItemHandle.Value=wrapped
local unrelated=loose(20,100,10);unrelated.attributes.SourceOreNodeId='OtherNode'
local iron=loose(25,100,10);iron.attributes.ItemType='Iron_Fragment'
tagged={wrapped,unrelated,iron};refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==1,'only selected-node coal pieces belong in arrow list')
check(visible('AdaptiveGuidanceTargetArrow')[1].Position.Y.Offset==79,'wrapped piece must project visual model bounds top instead of low handle')
wrapper.Position=vec(100,90,10);renderStep.Fire()
check(visible('AdaptiveGuidanceTargetArrow')[1].Position.Y.Offset==89,'cached bounds must follow moving model pivot')
local tilted=loose(100,100,10);tilted.Size=vec(10,2,2)
tilted.CFrame.RightVector=vec(0,1,0);tilted.CFrame.UpVector=vec(1,0,0)
tagged={tilted};refresh();renderStep.Fire()
check(visible('AdaptiveGuidanceTargetArrow')[1].Position.Y.Offset==81,'tilted part must use world-space bounds height')
Workspace.CurrentCamera=nil;renderStep.Fire()
check(#visible('AdaptiveGuidanceTargetArrow')==0 and #visible('AdaptiveGuidanceChevron')==0,'missing camera must hide arrows and fallback')
Workspace.CurrentCamera=camera
-- Ground trail: dashes on flat ground from the player (at the origin) toward the target.
local style=GameConfig.FOUNDATION.TUTORIAL.GUIDANCE_STYLE
local function trailDashes()
 local folder=nil
 for _,v in allInstances do if v.Name==style.TRAIL_FOLDER_NAME and v.Parent==Workspace and not v.destroyed then check(folder==nil,'only one trail folder may exist');folder=v end end
 local dashes={}
 if folder then for _,v in allInstances do if v.Parent==folder and v.ClassName=='Part' then table.insert(dashes,v)end end end
 return dashes,folder
end
local function shown(dashes)local count=0;for _,d in dashes do if d.Transparency<1 then count+=1 end end;return count end
local rayParamsSeen=nil
-- Only the trail's straight-down rays find ground; camera occlusion rays still see nothing.
Workspace.Raycast=function(_,origin,direction,params)
 if direction.X~=0 or direction.Z~=0 then return nil end
 rayParamsSeen=params;return {Position=vec(origin.X,0,origin.Z),Normal=vec(0,1,0),Instance=Workspace}
end
local bulkMoves=0
function Workspace:BulkMoveTo(parts,frames)bulkMoves+=1;for i,part in parts do part.CFrame=frames[i];part.Position=frames[i].Position end end
refresh()
local dashes,trailFolder=trailDashes()
check(#dashes==style.TRAIL_MAX_SEGMENTS,'the trail must pool its configured dash count')
check(shown(dashes)==style.TRAIL_MAX_SEGMENTS and bulkMoves>0,'a far target must show every pooled dash, moved in one bulk call')
local closest=math.huge
local byDistance=table.clone(dashes)
local function flatDistance(d)return math.sqrt(d.Position.X^2+d.Position.Z^2)end
table.sort(byDistance,function(x,y)return flatDistance(x)<flatDistance(y)end)
for index,d in byDistance do
 check(math.abs(d.Position.Y-style.TRAIL_GROUND_LIFT_STUDS)<1e-6,'dashes must sit just above the ground hit')
 if index==1 or index==#byDistance then
  -- The player-end dash fades in with walking and the far-end dash of a capped trail fades out.
  check(d.Transparency>style.TRAIL_TRANSPARENCY and d.Transparency<1,'the dashes at both ends of a capped trail are part-faded')
 else
  check(d.Transparency==style.TRAIL_TRANSPARENCY,'far dashes must be fully lit')
 end
 check(d.CFrame.LookVector.X>0.99,'dashes must point along the line to the target')
 closest=math.min(closest,flatDistance(d))
end
check(math.abs((1-byDistance[1].Transparency)+(1-byDistance[#byDistance].Transparency)-(1-style.TRAIL_TRANSPARENCY))<1e-6,'the two end fades add up to one dash, so the swap is invisible')
check(closest>=style.TRAIL_START_OFFSET_STUDS and closest<=style.TRAIL_START_OFFSET_STUDS+style.TRAIL_SEGMENT_STUDS+style.TRAIL_DASH_STUDS,'the first dash must start just ahead of the player')
local excludesFolder=false
for _,v in rayParamsSeen.FilterDescendantsInstances do if v==trailFolder then excludesFolder=true end end
check(excludesFolder,'ground rays must skip the trail itself')
local createdBefore=created;refresh()
check(created==createdBefore,'trail refresh ticks must reuse the dash pool')
-- The trail follows the player every frame, not just on the refresh loop.
local movesBefore=bulkMoves;renderStep.Fire()
check(bulkMoves==movesBefore,'a still frame must not lay the trail out again')
local rootPart=character.HumanoidRootPart
rootPart.Position=vec(0,0,30);renderStep.Fire()
check(bulkMoves==movesBefore+1,'a moving player must move the trail on the next frame')
local turned=false
for _,d in trailDashes()do if d.Transparency<1 and d.CFrame.LookVector.Z<-0.1 then turned=true end end
check(turned,'the dashes must turn toward the target as the player moves')
rootPart.Position=vec(0,0,30+style.TRAIL_MOVE_EPSILON_STUDS*0.5);renderStep.Fire()
check(bulkMoves==movesBefore+1,'a move below the epsilon must not lay the trail out again')
rootPart.Position=vec();refresh()
tilted.Position=vec(10,100,0);tilted.CFrame=frame(tilted.Position);refresh()
check(shown(trailDashes())==0,'a target within the minimum distance must hide the trail')
tilted.Position=vec(100,100,10);tilted.CFrame=frame(tilted.Position)
Workspace.Raycast=function()return nil end;refresh()
check(shown(trailDashes())==0,'dashes with no ground under them must hide')
props.helpRequested=false;render()
check(select(2,trailDashes())==nil,'guide-off must remove the trail')
props.helpRequested=true;render()
local Trail=loadModule('GuidanceTrailRules')
local distances,transparencies={},{}
local count=Trail.Layout(20,0,style,distances,transparencies)
check(count==4 and distances[1]==14 and distances[4]==2,'a 20-stud trail lays four dashes, nearest the player first')
check(transparencies[1]==style.TRAIL_TRANSPARENCY and transparencies[4]==1 and math.abs(transparencies[3]-0.575)<1e-6,'dashes fade out toward the target')
check(Trail.Layout(500,0,style,distances,transparencies)==style.TRAIL_MAX_SEGMENTS and distances[1]<=497,'a long trail is capped and keeps the dashes nearest the player')
check(transparencies[style.TRAIL_MAX_SEGMENTS]==1,'a capped trail fades its far-end dash out as the next player-end dash comes in')
Trail.Layout(21,0,style,distances,transparencies)
check(distances[1]==18 and transparencies[1]==1,'a dash level with the player end is still faded out')
Trail.Layout(21+style.TRAIL_EDGE_FADE_STUDS*0.5,0,style,distances,transparencies)
check(math.abs(transparencies[1]-(style.TRAIL_TRANSPARENCY+(1-style.TRAIL_TRANSPARENCY)*0.5))<1e-6,'the player-end dash fades in with walking')
check(style.TRAIL_EDGE_FADE_STUDS<=style.TRAIL_SEGMENT_STUDS,'the edge fade must fit inside one dash spacing')
check(Trail.Layout(0/0,0,style,distances,transparencies)==0 and Trail.Layout(math.huge,0,style,distances,transparencies)==0,'non-finite distances lay no dashes')
check(Trail.Layout(style.TRAIL_MIN_DISTANCE_STUDS,0,style,distances,transparencies)==0,'the trail starts beyond the minimum distance')
check(Trail.Layout(16,20,style,distances,transparencies)==0,'a target wider than the gap lays no dashes')
-- Day 1 lessons: a lesson's marks wait for a stall, then point at its target.
local function runStall()
 local seconds=GameConfig.FOUNDATION.TUTORIAL.HINTS.NO_PROGRESS_SECONDS
 local ran=false
 for _,d in delays do
  if d.seconds==seconds and coroutine.status(d.thread)=='suspended'then local ok,err=coroutine.resume(d.thread);assert(ok,err);ran=true end
 end
 return ran
end
local gameMap=instance('Folder',Workspace);Workspace[GameConfig.RAIDS.GAME_MAP_NAME]=gameMap
local craftArea=instance('Folder',gameMap);gameMap[GameConfig.CRAFTING.CRAFT_AREA_NAME]=craftArea
local fabricator=instance('Model',craftArea,vec(100,100,10));craftArea[GameConfig.CRAFTING.FABRICATOR_NAME]=fabricator
localPlayer.attributes[GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME]=true
-- The oxygen lesson points at the fabricator once the crew has ground its materials.
for materialId,cost in GameConfig.CRAFTING.RECIPES[GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS.OXYGEN_RECIPE_ID].costs do localPlayer.attributes[GameConfig.CRAFTING.MATERIAL_ATTRIBUTE_PREFIX..materialId]=cost end
props.reducedMotion=false;tagged={}
lessonView={step='OxygenCapacity',stored=0,completedCueId=nil}
table.clear(delays);refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==0 and #visible('AdaptiveGuidanceChevron')==0,'a lesson shows no marks before a stall')
check(select(2,trailDashes())==nil,'a lesson shows no trail before a stall')
check(runStall(),'a lesson starts its stall timer');render();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==1,'a stalled lesson gets an arrow on its target')
for _,v in allInstances do if v.Name=='AdaptiveGuidanceTargetHighlight' and v.Parent==Workspace and not v.destroyed then check(v.Adornee==fabricator,'the lesson highlight marks the fabricator')end end
local lessonsConfig=GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS
check(localPlayer:GetAttribute(lessonsConfig.FABRICATOR_FOCUS_ATTRIBUTE_NAME)==lessonsConfig.OXYGEN_RECIPE_ID,'the oxygen lesson asks the fabricator to open on its recipe')
lessonView={step='LeaveShield',stored=0,completedCueId=nil}
table.clear(delays);refresh();renderStep.Fire()
check(localPlayer:GetAttribute(lessonsConfig.FABRICATOR_FOCUS_ATTRIBUTE_NAME)==nil,'other lessons leave the fabricator alone')
check(runStall(),'a lesson with no target still stalls');render();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==0 and #visible('AdaptiveGuidanceChevron')==0,'stepping outside has nothing to point at')
-- A returning player's opening steps are quiet until they stall.
lessonView={step=nil,stored=0,completedCueId=nil}
localPlayer.attributes[GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME]=false
localPlayer:SetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_FULL_GUIDANCE_ATTRIBUTE_NAME,false);tagged={loose(100,100,10)}
table.clear(delays);refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==0,'a returning player gets no marks before a stall')
check(runStall(),'a returning player stall starts');render();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==1,'a stalled returning player gets the marks')
localPlayer:SetAttribute(GameConfig.FOUNDATION.TUTORIAL.CLIENT_FULL_GUIDANCE_ATTRIBUTE_NAME,nil);table.clear(delays)
-- Context hints stay away while a lesson is busy (the gap after a payoff), then come back.
local nearOre=instance('Model',Workspace,vec(20,30,10))
nearOre.attributes={OreType='Iron',WorldBandReady=true,Health=75,RemainingMaterialYield=6}
ores={nearOre};tagged={}
localPlayer.attributes[GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME]=true
lessonView={step=nil,stored=0,completedCueId=nil,busy=true}
refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==0,'no context hint while a lesson is busy')
lessonView={step=nil,stored=0,completedCueId=nil,busy=false}
refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==1,'context hints come back once the lessons are idle')
-- Rescue lesson: marks at once on the tutorial astronaut; carried or stored, they lead home.
local astronautModel=instance('Model',Workspace,vec(150,100,10))
astronautModel.attributes={[GameConfig.RESCUE.TUTORIAL_ATTRIBUTE_NAME]=true,AstronautState='Stranded'}
local astronautRoot=instance('Part',astronautModel,vec(150,100,10));astronautModel[GameConfig.RESCUE.INTERACTION_ROOT_NAME]=astronautRoot
astronautRoot.attributes={State='World'}
local otherAstronaut=instance('Model',Workspace,vec(60,100,10));otherAstronaut.attributes={AstronautState='Stranded'}
local savedOres,savedTagged=ores,tagged
astronauts={otherAstronaut,astronautModel};ores={};tagged={}
local function lessonHighlight()
 for _,v in allInstances do if v.Name=='AdaptiveGuidanceTargetHighlight' and v.Parent==Workspace and not v.destroyed then return v.Adornee end end
 return nil
end
table.clear(delays)
lessonView={step='RescueAstronaut',stored=0,completedCueId=nil}
refresh();render();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==1,'the rescue lesson points at the astronaut at once, with no stall')
check(lessonHighlight()==astronautModel,'only the tutorial astronaut is marked')
lessonView={step='ReturnAstronaut',stored=0,completedCueId=nil}
refresh();render();renderStep.Fire()
check(lessonHighlight()==astronautModel,'a freed astronaut lying on the ground is the one to pick up')
astronautRoot.attributes.State='Dragged'
refresh();render();renderStep.Fire()
check(lessonHighlight()~=astronautModel,'a carried astronaut leads to the shield, not to itself')
astronautRoot.attributes.State='World';astronauts={otherAstronaut}
refresh();render();renderStep.Fire()
check(lessonHighlight()~=astronautModel,'a stored astronaut leads to the shield too')
astronauts={};ores,tagged=savedOres,savedTagged;lessonView={step=nil,stored=0,completedCueId=nil}
refresh();render();renderStep.Fire()
-- Goal line: quiet until the goal hook allows marks (idle or a tap), then it points at ore to
-- gather. Station hints stay away while it shows, and a rescue goal never reveals an astronaut.
local generatorMarker=instance('Part',gameMap,vec(0,0,0));gameMap[GameConfig.FOUNDATION.TUTORIAL.DAY_ONE_LESSONS.GENERATOR_MARKER_NAME]=generatorMarker
generatorMarker.attributes={Level=2,FuelPercent=50}
goalView={goalId='GeneratorLevel3',marks=false}
refresh();render();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==0,'a goal shows no marks until idle or tapped, and no station hint')
check(activated.objective~=nil,'the goal line is tappable')
activated.objective()
check(goalReveals==1,'tapping the goal line asks for its marks')
goalView={goalId='GeneratorLevel3',marks=true}
-- Nearer decoys the arrow must skip (QA 2026-11-23): ore in a locked area, an outcrop (Buried
-- Supplies), a mined-out rock, and a streamed-out node whose own pivot reads near but whose
-- published position is far.
local lockedOre=instance('Model',Workspace,vec(5,30,10))
lockedOre.attributes={OreType='Bismuth',WorldBandReady=false,Health=75,RemainingMaterialYield=9}
local outcrop=instance('Model',Workspace,vec(6,30,10))
outcrop.attributes={OreType='Buried Supplies',WorldBandReady=true,Health=60}
local spent=instance('Model',Workspace,vec(7,30,10))
spent.attributes={OreType='Coal',WorldBandReady=true,Health=0,RemainingMaterialYield=0}
local streamedOut=instance('Model',Workspace,vec(8,30,10))
local farPosition=Vector3.new(900,30,10);rawset(farPosition,'__type','Vector3')
streamedOut.attributes={OreType='Coal',WorldBandReady=true,Health=75,RemainingMaterialYield=3,[GameConfig.MINING.GUIDANCE_POSITION_ATTRIBUTE_NAME]=farPosition}
ores={lockedOre,outcrop,spent,streamedOut,nearOre}
refresh();render();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==1,'an idle goal gets an arrow')
for _,v in allInstances do if v.Name=='AdaptiveGuidanceTargetHighlight' and v.Parent==Workspace and not v.destroyed then check(v.Adornee==nearOre,'the goal points at mineable ore, not locked ore, outcrops, spent rock or a far streamed-out node')end end
ores={nearOre}
-- Level 5 burns fuel (playtest 2026-11-22): only a full level-5 bar takes nothing.
generatorMarker.attributes={Level=#GameConfig.GENERATOR.LEVELS,FuelPercent=GameConfig.GENERATOR.MAX_FUEL_PERCENT}
goalView={goalId='Day50',marks=true}
refresh();render();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==0,'a day goal with a full generator has nothing to feed')
check(activated.objective==nil,'a goal with nothing to point at is not tappable')
generatorMarker.attributes={Level=2,FuelPercent=50}
goalView={goalId='Rescue1',marks=true}
refresh();render();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==0 and #visible('AdaptiveGuidanceChevron')==0,'a rescue goal has nothing to point at')
goalView={goalId=nil,marks=false}
refresh();render();renderStep.Fire()
check(activated.objective==nil,'the objective stops being tappable once no goal shows')
ores={ore};nearOre.Parent=nil
localPlayer.attributes[GameConfig.BRACELET_ONBOARDING.ACQUIRED_ATTRIBUTE_NAME]=false
props.phase=GameConfig.RUN_OPENING.PHASES.COLLECT_PICKAXES;render()
check(#find('AdaptiveGuidanceTargetArrow')==0,'unconfigured cue must never mount arrows')
unmount(root)
check(renderStep.Count()==0,'unmount must disconnect every projection')
for _,tween in tweens do check(tween.cancelled,'unmount must cancel nudge tween')end
print('PASS AdaptiveGuidance target arrows: '..cases..' checks (offline production component)')
`;
