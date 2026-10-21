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
local renderStep=signal()
local tasks={}
local taskStub={wait=function()coroutine.yield()end,cancel=coroutine.close}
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
local services={Workspace=Workspace,Players={LocalPlayer=localPlayer},RunService={RenderStepped=renderStep},TweenService=TweenService,
 GuiService={GetGuiInset=function()return vec(0,20),vec()end},CollectionService={GetTagged=function(_,tag)return if tag=='WorldItem' then tagged else ores end},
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
local cache={React=React,Theme={Colors={}},MoonUIConfig={},FoundationNetwork={Packets={GuidanceCueTelemetry={send=function()end}}},
 Network={Packets={MeleeFeedback={listen=function()end,getListeners=function()return {}end}}},
 HUDNotifications={Clear=function()end},HUDNotificationSources={Objective=function()return nil end,Publish=function()end}}
local loadModule
loadModule=function(ref)
 local name=if type(ref)=='string' then ref else ref.Name
 if cache[name]~=nil then return cache[name]end
 local chunk=assert(loadstring(assert(sources[name],name),name))
 setfenv(chunk,setmetatable({game={GetService=function(_,service)return services[service] or node(service)end},script=node(name),require=loadModule,
  Vector2=Vector2,Vector3=Vector3,CFrame={identity=frame(vec()),new=function(x,y,z)return frame(vec(x,y,z))end},Color3=Color3,UDim2=UDim2,UDim={new=function(...)return {...}end},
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
local function white(color)return color and color.R==1 and color.G==1 and color.B==1 end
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
render();refresh();renderStep.Fire()
check(#find('AdaptiveGuidanceTargetArrow')==6,'configured coal cue must mount one arrow per piece, capped at six')
local arrows=visible('AdaptiveGuidanceTargetArrow')
check(#arrows==6,'all six on-screen loose pieces need arrows')
table.sort(arrows,function(a,b)return a.Position.X.Offset<b.Position.X.Offset end)
check(arrows[1].Position.X.Offset==50 and arrows[6].Position.X.Offset==300,'arrows must select nearest pieces, not tagged order')
check(#visible('AdaptiveGuidanceChevron')==0,'any on-screen arrow must suppress the edge fallback')
check(renderStep.Count()==1,'all arrows and fallback must share one render connection')
local highlightCount=0
for _,v in allInstances do
 if v.Name=='AdaptiveGuidanceTargetHighlight' and v.Parent==Workspace then
  highlightCount+=1;check(white(v.FillColor) and white(v.OutlineColor),'guidance highlight must use neutral white')
  check(v.FillTransparency==0.82 and v.OutlineTransparency==0.08,'guidance highlight opacity must stay unchanged')
 end
 if v.Name=='AdaptiveGuidanceInteractPulse' and v.Parent==mineButton then check(white(v.Color),'mine-button pulse must use neutral white')end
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
-- Full cue transition through the real arbiter, without changing target presentation rules.
for _,item in tagged do item.Parent=nil end
refresh()
check(#find('AdaptiveGuidanceTargetArrow')==0 and renderStep.Count()==0,'cue advance must unmount arrows and disconnect projection')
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
props.phase=GameConfig.RUN_OPENING.PHASES.COLLECT_PICKAXES;render()
check(#find('AdaptiveGuidanceTargetArrow')==0,'unconfigured cue must never mount arrows')
unmount(root)
check(renderStep.Count()==0,'unmount must disconnect every projection')
for _,tween in tweens do check(tween.cancelled,'unmount must cancel nudge tween')end
print('PASS AdaptiveGuidance target arrows: '..cases..' checks (offline production component)')
`;
