import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Offline behavioral adapter. It executes the actual view suite and pure flow
// cases; it does not validate Roblox rendering, camera projection, or input.
const root = process.cwd();
function extractFunction(file, name) {
  const source = fs.readFileSync(path.join(root, file), 'utf8');
  const start = source.indexOf(`function ${name}(`);
  if (start < 0) throw new Error(`Missing regression-test function: ${name}`);
  const end = source.indexOf('\nend', start);
  if (end < 0) throw new Error(`Missing function end: ${name}`);
  return source.slice(start, end + '\nend'.length);
}
const helper = extractFunction('src/lobby/client/Controllers/ClassMenuController.luau', 'Controller.GetRestoredMouseState');
const tests = extractFunction('src/lobby/client/Tests/ClassMenuFlowTests.luau', 'Tests.TestMouseRestore');
const cameraHelpers = ['GetPreviewDirection', 'GetPreviewTarget', 'IsVisibleCameraBlocker', 'GetVisibleCameraDistance', 'AppendTransparentCameraParts']
  .map(name => extractFunction('src/lobby/client/Controllers/ClassMenuController.luau', `Controller.${name}`)).join('\n');
const cameraTests = extractFunction('src/lobby/client/Tests/ClassMenuFlowTests.luau', 'Tests.TestCameraRules');
const files = {
  ClassConfig: 'src/shared/Config/ClassConfig.luau',
  ClassMenuConfig: 'src/shared/Config/ClassMenuConfig.luau',
  ClassMenuReveal: 'src/lobby/client/UI/ClassMenuReveal.luau',
  ClassMenuView: 'src/lobby/client/UI/ClassMenuView.luau',
  ClassShopViewTests: 'src/lobby/client/Tests/ClassShopViewTests.luau',
};
let sources = 'local sources = {}\n';
for (const [name, file] of Object.entries(files)) {
  const source = fs.readFileSync(path.join(root, file), 'utf8');
  if (source.includes(']====]')) throw new Error('Bundle delimiter collision');
  sources += `sources.${name} = [====[${source}]====]\n`;
}
const adapter = String.raw`
--!strict
-- Linear interpolation is intentional: endpoints, delays, cancellation and
-- callbacks are tested here; the engine owns easing/rendering acceptance.
local clock, sequence = 0, 0
local queue, animations = {}, {}
local function enqueue(thread, time, args)
 sequence += 1
 table.insert(queue, {thread=thread, time=time, args=args or {}, sequence=sequence})
end
local function resume(thread, args)
 if coroutine.status(thread) == "dead" then return end
 local ok, seconds = coroutine.resume(thread, table.unpack(args or {}))
 if not ok then error(seconds, 0) end
 if coroutine.status(thread) ~= "dead" then enqueue(thread, clock + (seconds or 1/60)) end
end
local task = {}
function task.spawn(callback, ...)
 local thread = coroutine.create(callback)
 resume(thread, {...})
 return thread
end
function task.defer(callback, ...) local thread=coroutine.create(callback); enqueue(thread,clock,{...}); return thread end
function task.delay(seconds, callback, ...) local thread=coroutine.create(callback); enqueue(thread,clock+seconds,{...}); return thread end
function task.wait(seconds) return coroutine.yield(seconds or 1/60) end
function task.cancel(thread)
 for i=#queue,1,-1 do if queue[i].thread==thread then table.remove(queue,i) end end
end
local function signal()
 local callbacks = {}
 local self = {}
 function self:Connect(callback)
  local connection={Connected=true}
  function connection:Disconnect() self.Connected=false end
  table.insert(callbacks,{connection,callback})
  return connection
 end
 function self:Fire(...) for _, item in table.clone(callbacks) do if item[1].Connected then task.spawn(item[2],...) end end end
 function self:DisconnectAll() for _, item in callbacks do item[1]:Disconnect() end end
 function self:Wait() task.wait(1/60) end
 return self
end
local function enumGroup(name)
 return setmetatable({}, {__index=function(self,key) local value={Name=key,EnumType=name}; rawset(self,key,value); return value end})
end
local Enum = setmetatable({}, {__index=function(self,key) local value=enumGroup(key); rawset(self,key,value); return value end})
local Vector2, Vector3, UDim2, Color3, CFrame = {}, {}, {}, {}, {}
local function vector(lib, x,y,z)
 local v={X=x or 0,Y=y or 0,Z=z or 0}
 return setmetatable(v, lib._mt)
end
for _, lib in {Vector2,Vector3} do
 lib._mt={}
 lib.new=function(x,y,z) return vector(lib,x,y,z) end
 lib._mt.__index=function(v,key)
  if key=="Magnitude" then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z) end
  if key=="Unit" then local length=math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z); return vector(lib,v.X/length,v.Y/length,v.Z/length) end
  if key=="Dot" then return function(a,b) return a.X*b.X+a.Y*b.Y+a.Z*b.Z end end
  if key=="Lerp" then return function(a,b,t) return a+(b-a)*t end end
 end
 lib._mt.__add=function(a,b) return vector(lib,a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
 lib._mt.__sub=function(a,b) return vector(lib,a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
 lib._mt.__unm=function(a) return vector(lib,-a.X,-a.Y,-a.Z) end
 lib._mt.__mul=function(a,b) if type(a)=="number" then a,b=b,a end; return vector(lib,a.X*b,a.Y*b,a.Z*b) end
 lib._mt.__div=function(a,b) return vector(lib,a.X/b,a.Y/b,a.Z/b) end
 lib._mt.__eq=function(a,b) return a.X==b.X and a.Y==b.Y and a.Z==b.Z end
 lib.zero=lib.new(0,0,0)
end
Vector3.xAxis,Vector3.yAxis,Vector3.zAxis=Vector3.new(1,0,0),Vector3.new(0,1,0),Vector3.new(0,0,1)
local udimMt={__eq=function(a,b) return a.Scale==b.Scale and a.Offset==b.Offset end}
local UDim={new=function(scale,offset) return setmetatable({Scale=scale,Offset=offset},udimMt) end}
local udim2Mt={}
function UDim2.new(xs,xo,ys,yo) return setmetatable({X=UDim.new(xs,xo),Y=UDim.new(ys,yo)},udim2Mt) end
function UDim2.fromScale(x,y) return UDim2.new(x,0,y,0) end
function UDim2.fromOffset(x,y) return UDim2.new(0,x,0,y) end
udim2Mt.__add=function(a,b) return UDim2.new(a.X.Scale+b.X.Scale,a.X.Offset+b.X.Offset,a.Y.Scale+b.Y.Scale,a.Y.Offset+b.Y.Offset) end
udim2Mt.__sub=function(a,b) return UDim2.new(a.X.Scale-b.X.Scale,a.X.Offset-b.X.Offset,a.Y.Scale-b.Y.Scale,a.Y.Offset-b.Y.Offset) end
udim2Mt.__eq=function(a,b) return a.X==b.X and a.Y==b.Y end
udim2Mt.__index={Lerp=function(a,b,t) return UDim2.new(a.X.Scale+(b.X.Scale-a.X.Scale)*t,a.X.Offset+(b.X.Offset-a.X.Offset)*t,a.Y.Scale+(b.Y.Scale-a.Y.Scale)*t,a.Y.Offset+(b.Y.Offset-a.Y.Offset)*t) end}
local colorMt={}
function Color3.new(r,g,b) return setmetatable({R=r,G=g,B=b},colorMt) end
function Color3.fromRGB(r,g,b) return Color3.new(r/255,g/255,b/255) end
colorMt.__index={Lerp=function(a,b,t) return Color3.new(a.R+(b.R-a.R)*t,a.G+(b.G-a.G)*t,a.B+(b.B-a.B)*t) end}
colorMt.__eq=function(a,b) return a.R==b.R and a.G==b.G and a.B==b.B end
function CFrame.new(x,y,z) return {Position=if type(x)=="table" then x else Vector3.new(x,y,z),PointToWorldSpace=function(self,v) return self.Position+v end} end
function CFrame.Angles(_,yaw,_z) return {VectorToWorldSpace=function(_,v) return Vector3.new(v.X*math.cos(yaw)+v.Z*math.sin(yaw),v.Y,-v.X*math.sin(yaw)+v.Z*math.cos(yaw)) end} end
local guiKinds={Frame=true,TextLabel=true,TextButton=true,TextBox=true,ImageLabel=true,ImageButton=true,ScrollingFrame=true}
local buttonKinds={TextButton=true,ImageButton=true}
local methods, instanceMt = {}, {}
local Instance = {}
local eventNames={Destroying=true,Changed=true,MouseEnter=true,MouseLeave=true,InputBegan=true,InputEnded=true,Activated=true,AncestryChanged=true}
function Instance.new(kind)
 return setmetatable({_kind=kind,_children={},_attributes={},_signals={},_properties={
 Name=kind,Visible=true,Enabled=true,Interactable=true,Position=UDim2.fromScale(0,0),Size=UDim2.fromScale(1,1),
 AnchorPoint=Vector2.zero,Scale=1,Value=if kind=="StringValue" then "" else 0,Text="",Image="",ZIndex=1,Rotation=0,
 BackgroundTransparency=1,TextTransparency=0,TextStrokeTransparency=1,ImageTransparency=0,Transparency=0,
 BackgroundColor3=Color3.fromRGB(70,80,90),ImageColor3=Color3.fromRGB(180,190,200),TextColor3=Color3.fromRGB(230,235,240),FontFace="AuthoredFont",
 }}, instanceMt)
end
function methods:IsA(kind) return self._kind==kind or kind=="Instance" or (kind=="GuiObject" and guiKinds[self._kind]) or (kind=="GuiButton" and buttonKinds[self._kind]) end
function methods:GetChildren() return table.clone(self._children) end
function methods:GetDescendants() local result={}; for _, child in self._children do table.insert(result,child); for _, descendant in child:GetDescendants() do table.insert(result,descendant) end end; return result end
function methods:FindFirstChild(name, recursive) for _, child in self._children do if child.Name==name then return child end; if recursive then local found=child:FindFirstChild(name,true); if found then return found end end end; return nil end
function methods:WaitForChild(name) return assert(self:FindFirstChild(name),name) end
function methods:FindFirstChildOfClass(kind) for _, child in self._children do if child:IsA(kind) then return child end end; return nil end
function methods:GetFullName() return if self.Parent then self.Parent:GetFullName().."."..self.Name else self.Name end
function methods:SetAttribute(name,value) local old=self._attributes[name]; self._attributes[name]=value; if old~=value then self:GetAttributeChangedSignal(name):Fire() end end
function methods:GetAttribute(name) return self._attributes[name] end
function methods:GetAttributeChangedSignal(name) local key="attr:"..name; if not self._signals[key] then self._signals[key]=signal() end; return self._signals[key] end
function methods:GetPropertyChangedSignal(name) local key="prop:"..name; if not self._signals[key] then self._signals[key]=signal() end; return self._signals[key] end
function methods:Clone() local copy=Instance.new(self._kind); for key,value in self._properties do if key~="Parent" then copy[key]=value end end; copy._attributes=table.clone(self._attributes); for _, child in self._children do child:Clone().Parent=copy end; return copy end
function methods:Destroy()
 if self._destroyed then return end
 self._destroyed=true
 self.Destroying:Fire()
 for _, child in self:GetChildren() do child:Destroy() end
 self.Parent=nil
 for _, event in self._signals do event:DisconnectAll() end
end
instanceMt.__index=function(self,key)
 if methods[key] then return methods[key] end
 if eventNames[key] then if not self._signals[key] then self._signals[key]=signal() end; return self._signals[key] end
 if key=="AbsoluteSize" then
  if self._kind=="ScreenGui" then return Vector2.new(1200,800) end
  local parentSize=if self.Parent and self.Parent:IsA("GuiObject") then self.Parent.AbsoluteSize else Vector2.new(1200,800)
  return Vector2.new(parentSize.X*self.Size.X.Scale+self.Size.X.Offset,parentSize.Y*self.Size.Y.Scale+self.Size.Y.Offset)
 end
 if key=="AbsolutePosition" then
  if self._kind=="ScreenGui" then return Vector2.zero end
  local parent=self.Parent
  local size=if parent and (parent:IsA("GuiObject") or parent:IsA("ScreenGui")) then parent.AbsoluteSize else Vector2.new(1200,800)
  local origin=if parent and (parent:IsA("GuiObject") or parent:IsA("ScreenGui")) then parent.AbsolutePosition else Vector2.zero
  return origin+Vector2.new(size.X*self.Position.X.Scale+self.Position.X.Offset,size.Y*self.Position.Y.Scale+self.Position.Y.Offset)-Vector2.new(self.AbsoluteSize.X*self.AnchorPoint.X,self.AbsoluteSize.Y*self.AnchorPoint.Y)
 end
 if self._properties[key]~=nil then return self._properties[key] end
 return methods.FindFirstChild(self,key)
end
instanceMt.__newindex=function(self,key,value)
 if string.sub(key,1,1)=="_" then rawset(self,key,value); return end
 local old=self._properties[key]
 if key=="Parent" and old~=value then
  if old then local index=table.find(old._children,self); if index then table.remove(old._children,index) end end
  if value then table.insert(value._children,self) end
 end
 self._properties[key]=value
 if old~=value then
  if self._signals["prop:"..key] then self._signals["prop:"..key]:Fire() end
  if key=="Value" and self._signals.Changed then self._signals.Changed:Fire(value) end
 end
end
local TweenInfo={new=function(seconds,style,direction,repeats,reverses,delay) return {Time=seconds,DelayTime=delay or 0,EasingStyle=style,EasingDirection=direction} end}
local TweenService={}
function TweenService:Create(object,info,goals)
 local tween={Completed=signal(),cancelled=false}
 function tween:Play()
  self.start=clock+info.DelayTime; self.finish=self.start+info.Time; self.from={}; self.object=object; self.goals=goals
  for property in goals do self.from[property]=object[property] end
  table.insert(animations,self)
 end
 function tween:Cancel() self.cancelled=true end
 return tween
end
local function interpolate(a,b,t) if type(a)=="number" then return a+(b-a)*t end; if a and a.Lerp then return a:Lerp(b,t) end; return if t==1 then b else a end
local function tickTweens()
 for i=#animations,1,-1 do
  local tween=animations[i]
  if tween.cancelled then table.remove(animations,i)
  elseif clock>=tween.start then
   local alpha=if tween.finish==tween.start then 1 else math.clamp((clock-tween.start)/(tween.finish-tween.start),0,1)
   for property,goal in tween.goals do tween.object[property]=interpolate(tween.from[property],goal,alpha) end
   if alpha==1 then table.remove(animations,i); tween.Completed:Fire(Enum.PlaybackState.Completed) end
  end
 end
end
local player=Instance.new("Player"); player.Name="OfflinePlayer"
local playerGui=Instance.new("PlayerGui"); playerGui.Parent=player
local function add(parent,kind,name,position,size)
 local object=Instance.new(kind); object.Name=name; if position then object.Position=position end; if size then object.Size=size end; object.Parent=parent; return object
end
-- Deliberately bounded hierarchy fixture, not an artist asset/rendering replica.
local gui=add(playerGui,"ScreenGui","ClassUI")
local panels={ClassesF={0.02,0.18,0.24,0.64},PerksF={0.74,0.18,0.24,0.64},BottomButtons={0.35,0.86,0.3,0.08},TopInfoH={0.35,0.03,0.3,0.1},CurrencyH={0.79,0.03,0.19,0.1},OddsF={0.30,0.20,0.4,0.6}}
for name,p in panels do add(gui,"Frame",name,UDim2.fromScale(p[1],p[2]),UDim2.fromScale(p[3],p[4])) end
local classHolder=add(gui.ClassesF,"Frame","Holder")
local classList=add(add(classHolder,"Frame","ItemsHolder"),"ScrollingFrame","ScrollingFrame")
local row=add(classList,"Frame","ClassTemp",nil,UDim2.fromScale(1,0.2)); local holder=add(row,"ImageLabel","Holder")
for _, name in {"ClassNameT","OwnedT"} do add(holder,"TextLabel",name) end
add(holder,"ImageLabel","PlayerIcon"); add(holder,"ImageLabel","Line").Image="authored-line"
for _, name in {"Active","Default"} do add(holder,"StringValue",name).Value=name end
add(add(holder,"Frame","PriceH"),"TextLabel","CoinValueT")
local badge=add(holder,"ImageButton","StockButton"); add(badge,"TextLabel","StockT")
for _, name in {"GreenID","RedID"} do add(badge,"StringValue",name).Value=name end
local rolls=add(classHolder,"Frame","RollButtons",UDim2.fromScale(0,0.9),UDim2.fromScale(1,0.1))
for _,name in {"RerollB","LuckyRerollB"} do local button=add(rolls,"ImageButton",name); add(add(button,"Frame","PriceH"),"TextLabel","PriceT") end
add(add(classHolder,"ImageButton","OddsB",UDim2.fromScale(0,0.95),UDim2.fromScale(1,0.05)),"TextLabel","T")
local perkHolder=add(gui.PerksF,"Frame","Holder"); add(add(perkHolder,"Frame","Top"),"TextLabel","T2")
local perkList=add(add(perkHolder,"Frame","ItemsHolder"),"ScrollingFrame","ScrollingFrame")
-- Like the authored rows: an ImageLabel with its text and +/- icon.
for _,name in {"PlusH","MinH"} do local row=add(perkList,"ImageLabel",name); add(row,"TextLabel","T"); add(row,"ImageLabel","Icon") end
local oddsHolder=add(gui.OddsF,"Frame","Holder"); local oddsList=add(oddsHolder,"ScrollingFrame","ScrollingFrame")
local chance=add(oddsList,"Frame","ChanceH"); add(chance,"TextLabel","ClassNameT"); add(chance,"TextLabel","ChanceT")
for _,name in {"BuyB","BackB"} do add(add(gui.BottomButtons,"ImageButton",name),"TextLabel","T") end
local currency=add(gui.CurrencyH,"Frame","Holder"); add(currency,"ImageButton","IconB"); add(currency,"TextLabel","CoinsValueT")
add(add(gui.TopInfoH,"Frame","ClassH"),"TextLabel","ClassT"); add(gui.TopInfoH,"TextLabel","OwnedT")
local replicated={Shared={Config={ClassConfig="ClassConfig",ClassMenuConfig="ClassMenuConfig",GameConfig="GameConfig"}}}
replicated.Shared.Modules=replicated.Shared.Modules or {SoundCues="SoundCues"}
local services={Players={LocalPlayer=player},ReplicatedStorage=replicated,TweenService=TweenService,
 Workspace={GetServerTimeNow=function() return clock end},RunService={RenderStepped=signal()},UserInputService={InputBegan=signal(),InputChanged=signal(),InputEnded=signal(),WindowFocusReleased=signal(),TouchEnabled=false,GetLastInputType=function() return Enum.UserInputType.MouseMovement end}}
local host=getfenv(); local cache={}
-- UI cues are client audio with no offline engine; the fabricator runner reuses this adapter.
cache.SoundCues={play=function(_name,_options) end,playAt=function(_name,_target,_options) end}
local function loadModule(name)
 if cache[name]~=nil then return cache[name] end
 if name=="GameConfig" then local result={LOBBY_CLASSES=loadModule("ClassMenuConfig")}; cache[name]=result; return result end
 local chunk=assert(loadstring(assert(sources[name],name),name))
 local configParent={WaitForChild=function(_,name) return name end}
 local moduleRoot={UI={ClassMenuView="ClassMenuView",ClassMenuReveal="ClassMenuReveal"},Controllers={ClassShopController="ClassShopController"}}
 local moduleParent={ClassMenuReveal="ClassMenuReveal",Parent=moduleRoot,WaitForChild=configParent.WaitForChild}
 setfenv(chunk,setmetatable({game={GetService=function(_,name) return assert(services[name],name) end},script={Parent=moduleParent},
  require=loadModule,task=task,Enum=Enum,Instance=Instance,TweenInfo=TweenInfo,Vector2=Vector2,Vector3=Vector3,UDim=UDim,UDim2=UDim2,Color3=Color3,CFrame=CFrame,
  os={clock=function() return clock end},warn=function(...) error("Unexpected warning: "..tostring(...)) end,
 },{__index=host}))
 local result=chunk(); cache[name]=result; return result
end
local function run(callback)
 local finished=false
 task.spawn(function() callback(); finished=true end)
 local budget=0
 while not finished do
  budget+=1; assert(budget<100000,"Offline scheduler exceeded task budget")
  table.sort(queue,function(a,b) return if a.time==b.time then a.sequence<b.sequence else a.time<b.time end)
  local event=table.remove(queue,1); assert(event,"Offline scheduler deadlocked")
  clock=event.time; tickTweens(); resume(event.thread,event.args)
 end
end
`;
const bundle = path.join(root, 'tmp/class-integration/class-menu-offline-tests.luau');
fs.mkdirSync(path.dirname(bundle), { recursive: true });
fs.writeFileSync(bundle, `${sources}\n${adapter}
local CONFIG = loadModule("ClassMenuConfig")
local Controller = {}
local Tests = {}
${helper}
${tests}
${cameraHelpers}
${cameraTests}
print("PASS class menu mouse restore: " .. Tests.TestMouseRestore(Controller) .. " cases")
print("PASS class menu camera rules: " .. Tests.TestCameraRules(Controller) .. " cases (pure helpers only)")
run(function()
 local report=loadModule("ClassShopViewTests").Run()
 print("ClassShopViewTests PASS",report.casesTested,"cases (offline GUI/task/Tween adapter; rendering not covered)")
end)
print("PENDING ClassMenuFlowTests.Run: Roblox camera projection, physics, focus/character lifecycle, mobile/desktop rendering")
`);
const result = spawnSync(process.env.LUAU_BIN || path.join(root, 'tmp/class-integration/luau-cli/luau.exe'), [bundle], { encoding: 'utf8' });
fs.writeFileSync(path.join(root, 'tmp/class-integration/class-menu-offline-results.txt'), `${result.stdout ?? ''}${result.stderr ?? ''}`);
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
if (result.status !== 0) process.exit(result.status ?? 1);

// This boundary runner exits the process, so run the pure menu cases first.
process.argv[2] = 'controller';
await import('./run-profile-tests.mjs');
