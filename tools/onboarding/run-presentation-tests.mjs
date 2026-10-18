import fs from "node:fs";
import path from "node:path";
import { spawnSync } from "node:child_process";

const root = process.cwd();
const config = fs.readFileSync("src/shared/Config/GameConfig.luau", "utf8");
const opening = config.slice(config.indexOf("\tRUN_OPENING = {"));
const raids = config.slice(config.indexOf("\tRAIDS = {"));
const field = (source, name) => {
  const match = source.match(new RegExp(`\\b${name} = ([^,\\r\\n]+),`));
  if (!match) throw new Error(`Missing config field ${name}`);
  return `${name}=${match[1]}`;
};
const phases = opening.match(/^\t\tPHASES = (\{[\s\S]*?\n\t\t\}),/m)[1];
const states = raids.match(/^\t\tSTATES = (\{[\s\S]*?\n\t\t\}),/m)[1];
const notices = ["EMERGENCY_WEAPON_GRANTED", "EMERGENCY_WEAPON_EXPIRING", "RECOVERY_COMPLETE"].map(name => field(opening, name)).join(",");
const raidCopy = ["ENEMY_LEFT_SINGULAR_TEXT", "ENEMY_LEFT_PLURAL_TEXT", "DEFEND_OBJECTIVE_TEXT", "RAID_SURVIVED_TEXT"].map(name => field(raids, name)).join(",");
const files = {
  MoonViews: "src/shared/UI/Foundation/MoonViews.luau",
  RunOpeningPresentationRules: "src/shared/Modules/RunOpeningPresentationRules.luau",
  RunOpeningPresentationRulesTests: "src/server/Tests/RunOpeningPresentationRulesTests.luau",
  OpeningLessonRules: "src/shared/Modules/OpeningLessonRules.luau",
  OpeningLessonRulesTests: "src/server/Tests/OpeningLessonRulesTests.luau",
};
let bundle = "local sources = {}\n";
for (const [name, file] of Object.entries(files)) bundle += `sources["${name}"] = [====[${fs.readFileSync(file, "utf8")}]====]\n`;
bundle += `
local config = {
 RUN_OPENING={PHASES=${phases},NOTICES={${notices}}},
 ONBOARDING_PRESENTATION={${field(config, "DAY_COUNTER_DELAY_SECONDS")}},
 RAIDS={STATES=${states},PRESENTATION={${raidCopy}}},
}
local host = getfenv()
local cache = {GameConfig=config}
local modules = {}
for name in sources do modules[name] = name end
local replicated = {Shared={Config={GameConfig="GameConfig"},Modules=modules}}
local function loadModule(name)
 if cache[name] ~= nil then return cache[name] end
 local chunk = assert(loadstring(assert(sources[name]),name))
 setfenv(chunk,setmetatable({game={GetService=function(_,service) assert(service=="ReplicatedStorage"); return replicated end},require=loadModule},{__index=host}))
 cache[name]=chunk()
 return cache[name]
end
loadModule("RunOpeningPresentationRulesTests").Run()
loadModule("OpeningLessonRulesTests").Run()
`;
bundle += `
-- Exercise the real Help component with deterministic React/tween lifecycle doubles.
local function helpFixture()
 local effects, refs, refIndex, tweens = {}, {}, 0, {}
 local config = {BUTTON_NAME="FieldManualButton", NARROW_VIEWPORT_WIDTH_PIXELS=560,
  NARROW_CONTROLS_TOP_PIXELS=58, ATTENTION_PULSE_COUNT=3, ATTENTION_PULSE_SCALE=1.15,
  ATTENTION_PULSE_SECONDS=0.18, ATTENTION_PULSE_EASING_STYLE="Sine", ATTENTION_PULSE_EASING_DIRECTION="InOut"}
 local react = {Event={Activated="Activated"}}
 react.createElement = function(kind, props, children) return {kind=kind, props=props, children=children} end
 react.useRef = function(value)
  refIndex += 1
  if not refs[refIndex] then refs[refIndex] = {current=value} end
  return refs[refIndex]
 end
 react.useEffect = function(callback) table.insert(effects, callback) end
 local service = {}
 service.Create = function(_, target, info, goal)
  local tween = {target=target, info=info, goal=goal, played=false, cancelled=false}
  tween.Play = function() tween.played=true end
  tween.Cancel = function() tween.cancelled=true end
  tween.Completed = {Connect=function(_, callback)
   tween.complete = callback
   return {Disconnect=function() tween.disconnected=true end}
  end}
  table.insert(tweens, tween)
  return tween
 end
 local size = {X={Scale=0, Offset=44}, Y={Scale=0, Offset=44}}
 local button = {Size=size}
 local activations = 0
 local props = {visible=false, attentionReady=true, safeRight=0, safeTop=0, buttonRef={current=button},
  onHelpActivated=function() activations += 1 end}
 local chunk = assert(loadstring(sources.MoonViews, "MoonViews"))
 local function dimensions(x, y, z, w)
  return {X={Scale=x, Offset=y}, Y={Scale=z, Offset=w}}
 end
 setfenv(chunk, setmetatable({
  game={GetService=function(_, name)
   if name == "TweenService" then return service end
   return {Packages={React="React"}, Shared={Config={GameConfig="GameConfig", MoonUIConfig="MoonUIConfig"}}}
  end},
  script={Parent={Components="Components", useRecapReveal="useRecapReveal"}},
  require=function(name)
   if name=="React" then return react end
   if name=="GameConfig" then return {FOUNDATION={HUD={FIELD_MANUAL=config}}} end
   return {ASSETS={Help="help"}}
  end,
  UDim2={new=dimensions, fromOffset=function(x,y) return dimensions(0,x,0,y) end},
  Vector2={new=function(x,y) return {X=x,Y=y} end},
  TweenInfo={new=function(...) return {...} end},
  Enum={EasingStyle={Sine="Sine"}, EasingDirection={InOut="InOut"}},
 }, {__index=host}))
 local views = chunk()
 local cleanup
 local function render()
  if cleanup then cleanup(); cleanup=nil end
  effects={}; refIndex=0
  local tree=views.Help(props)
  for _, effect in effects do cleanup=effect() end
  return tree
 end
 return {props=props, button=button, size=size, tweens=tweens, render=render,
  activations=function() return activations end,
  unmount=function() if cleanup then cleanup(); cleanup=nil end end,
  remount=function() refs={}; return render() end}
end
local f=helpFixture()
f.render(); assert(#f.tweens==0, "hidden Help must wait")
f.props.attentionReady=false; f.props.visible=true; f.render()
assert(#f.tweens==0, "visible Help waits for the loading screen to exit")
f.props.attentionReady=true
local tree=f.render()
assert(#f.tweens==1 and f.tweens[1].played, "first visibility starts pulse")
local t=f.tweens[1]
assert(t.info[1]==0.18 and t.info[4]==2 and t.info[5]==true, "three reversing beats")
assert(math.abs(t.goal.Size.X.Offset-50.6)<0.001, "pulse scales only Help")
tree.children.Help.props.onActivated()
assert(t.cancelled and f.button.Size==f.size, "activation stops and restores immediately")
assert(f.activations()==1, "activation still opens manual without blocking input")
f.props.manualOpen=true; f.render()
f.props.manualOpen=false; f.render()
f.props.visible=false; f.render(); f.props.visible=true; f.render()
f.unmount(); f.remount()
assert(#f.tweens==1, "open, hide and remount never replay in session")
local reduced=helpFixture()
reduced.props.visible=true; reduced.props.reducedMotion=true; reduced.render()
reduced.props.reducedMotion=false; reduced.render()
assert(#reduced.tweens==0, "reduced motion consumes cue without movement")
local hidden=helpFixture()
hidden.props.visible=true; hidden.render(); hidden.props.visible=false; hidden.render()
assert(hidden.tweens[1].cancelled and hidden.button.Size==hidden.size, "hide cleans tween")
local removed=helpFixture()
removed.props.visible=true; removed.render(); removed.unmount()
assert(removed.tweens[1].cancelled and removed.tweens[1].disconnected, "unmount cleans tween and listener")
local opened=helpFixture()
opened.props.visible=true; opened.render(); opened.props.manualOpen=true; opened.render()
assert(opened.tweens[1].cancelled, "external manual open stops pulse")
local completed=helpFixture()
completed.props.visible=true; completed.render(); completed.tweens[1].complete()
assert(completed.button.Size==completed.size and completed.tweens[1].disconnected, "completion restores size and disconnects")
local toggled=helpFixture()
toggled.props.visible=true; toggled.render(); toggled.props.reducedMotion=true; toggled.render()
assert(toggled.tweens[1].cancelled, "enabling reduced motion stops active pulse")
print("PASS Field Manual attention pulse lifecycle checks")
`;
const directory = path.join(root, "tmp/onboarding-overhaul-20261009");
const foundation = fs.readFileSync("src/shared/UI/Foundation/FoundationApp.luau", "utf8");
const hudConfig = fs.readFileSync("src/shared/Config/HUDConfig.luau", "utf8");
// Keep the isolated legacy pulse contract above, but the replacement HUD now owns
// the live cue. Neither legacy child may mount with FIELD_MANUAL disabled.
if (!/FIELD_MANUAL = false/.test(hudConfig)) throw new Error("Legacy Field Manual must stay disabled");
for (const child of ["FieldManualButton", "FieldManual"]) {
  if (!foundation.includes(`${child} = if HUDConfig.LEGACY_ENABLED.FIELD_MANUAL and props.placeKind == "Game"`)) {
    throw new Error(`${child} must gate its legacy controls, panel and pulse before mounting`);
  }
}
console.log("PASS legacy Field Manual controls, panel and pulse are omitted by the HUD flag");
const materialBinding = foundation.match(/local function bindRefinedMaterialNotices\([\s\S]*?^end\r?$/m);
if (!materialBinding) throw new Error("Missing refined material notice binding");
const materialNoticeConfig = config.match(/\t\tMATERIAL_NOTICE = (\{[\s\S]*?\n\t\t\}),/)[1];
bundle += `
-- Attribute signals and delayed tasks drive the real notice binding, without a UI or Studio.
local function materialNoticeFixture(initial, participating)
 local clock, tasks, signals, notices, refined = 0, {}, {}, {}, {}
 local attributes = table.clone(initial)
 attributes.RunParticipant = participating
 local function signal(name)
  if not signals[name] then
   local listeners = {}
   signals[name] = {Connect=function(_, callback)
    local connection = {Connected=true}
    connection.Disconnect=function() connection.Connected=false end
    table.insert(listeners, {connection=connection, callback=callback})
    return connection
   end, Fire=function()
    for _, listener in listeners do if listener.connection.Connected then listener.callback() end end
   end}
  end
  return signals[name]
 end
 local player = {GetAttribute=function(_, name) return attributes[name] end,
  GetAttributeChangedSignal=function(_, name) return signal(name) end}
 local workspace = {GetAttribute=function(_, name) return attributes[name] end,
  GetAttributeChangedSignal=function(_, name) return signal(name) end}
 attributes.RunState = "Active"
 local taskStub = {delay=function(seconds, callback)
  local thread = coroutine.create(callback)
  table.insert(tasks, {at=clock+seconds, thread=thread})
  return thread
 end, cancel=function(thread) coroutine.close(thread) end}
 local chunk = assert(loadstring([====[${materialBinding[0]}
return bindRefinedMaterialNotices]====]))
 setfenv(chunk, setmetatable({localPlayer=player, Workspace=workspace, task=taskStub,
  os={clock=function() return clock end}, GameConfig={CRAFTING={
   MATERIAL_ATTRIBUTE_PREFIX="CraftingMaterial_", MATERIAL_ORDER={"Coal","Iron"},
   MATERIALS={Coal={displayName="COAL"}, Iron={displayName="IRON"}},
   MATERIAL_NOTICE=${materialNoticeConfig},
  }}}, {__index=host}))
 local bind = chunk()
 local function publishRefined(name, gain, total)
  table.insert(refined, {name=name, gain=gain, total=total})
 end
 local cleanup = bind(function(text) table.insert(notices, text) end, publishRefined)
 local function change(name, value)
  attributes[name] = value
  signal(name).Fire()
 end
 local function advance(seconds)
  local target = clock+seconds
  while true do
   local first
   for index, item in tasks do
    if item.at <= target and (first == nil or item.at < tasks[first].at) then first=index end
   end
   if first == nil then break end
   local item=table.remove(tasks, first)
   clock=item.at
   if coroutine.status(item.thread) ~= "dead" then assert(coroutine.resume(item.thread)) end
  end
  clock=target
 end
 return {notices=notices, refined=refined, change=change, advance=advance,
  cleanup=function() cleanup() end,
  remount=function() cleanup(); cleanup=bind(function(text) table.insert(notices,text) end, publishRefined) end}
end
local f=materialNoticeFixture({CraftingMaterial_Coal=2, CraftingMaterial_Iron=0}, true)
f.advance(10)
assert(#f.notices==0, "initial replicated balances must not announce gains")
f.change("CraftingMaterial_Coal",3); f.advance(0)
assert(f.notices[1]=="+1 COAL REFINED (3 TOTAL)", "first real increase announces delta and total")
f.change("CraftingMaterial_Coal",4); f.change("CraftingMaterial_Coal",6)
f.advance(3.9); assert(#f.notices==1, "rapid gains must be rate limited")
f.advance(0.1)
assert(f.notices[2]=="+3 COAL REFINED (6 TOTAL)", "rapid gains coalesce with latest total")
assert(#f.refined==2 and f.refined[2].name=="COAL" and f.refined[2].gain==3 and f.refined[2].total==6,
 "new HUD receives the same coalesced material event without a second subscription or timer")
f.change("CraftingMaterial_Coal",3); f.advance(4)
assert(#f.notices==2, "spending must never announce a gain")
f.change("CraftingMaterial_Coal",4); f.advance(0)
assert(f.notices[3]=="+1 COAL REFINED (4 TOTAL)", "spending still updates the next baseline")
f.change("CraftingMaterial_Iron",1); f.advance(3.9)
assert(#f.notices==3, "different materials share the rate limit")
f.advance(0.1); assert(f.notices[4]=="+1 IRON REFINED (1 TOTAL)", "pending second material eventually announces")
f.remount(); f.advance(8); assert(#f.notices==4, "remount must baseline current balances")
local late=materialNoticeFixture({}, true)
late.change("CraftingMaterial_Coal",8); late.advance(8)
assert(#late.notices==0, "first late-replicated value is an initial snapshot")
late.change("CraftingMaterial_Coal",9); late.advance(0)
assert(late.notices[1]=="+1 COAL REFINED (9 TOTAL)", "post-hydration gain announces normally")
local rejoin=materialNoticeFixture({CraftingMaterial_Coal=0}, false)
rejoin.change("CraftingMaterial_Coal",12); rejoin.change("RunParticipant",true); rejoin.advance(8)
assert(#rejoin.notices==0, "rejoin restoration before participation must be silent")
rejoin.change("CraftingMaterial_Coal",13); rejoin.advance(0)
assert(rejoin.notices[1]=="+1 COAL REFINED (13 TOTAL)", "post-rejoin gains use restored baseline")
rejoin.change("CraftingMaterial_Coal",14); rejoin.cleanup(); rejoin.advance(8)
rejoin.change("CraftingMaterial_Coal",15); rejoin.advance(8)
assert(#rejoin.notices==1, "cleanup cancels delayed notices and disconnects attributes")
local ended=materialNoticeFixture({CraftingMaterial_Coal=0}, true)
ended.change("CraftingMaterial_Coal",1); ended.advance(0)
ended.change("CraftingMaterial_Coal",2); ended.change("RunState","Lost"); ended.advance(8)
assert(#ended.notices==1, "terminal run cancels pending material announcements")
local fair=materialNoticeFixture({CraftingMaterial_Coal=0, CraftingMaterial_Iron=0}, true)
fair.change("CraftingMaterial_Coal",1)
fair.advance(1); fair.change("CraftingMaterial_Iron",1)
fair.advance(1); fair.change("CraftingMaterial_Coal",2)
fair.advance(2)
assert(fair.notices[2]=="+1 IRON REFINED (1 TOTAL)", "continued Coal gains must not starve earlier Iron notice")
fair.change("CraftingMaterial_Coal",3); fair.advance(4)
assert(fair.notices[3]=="+2 COAL REFINED (3 TOTAL)", "FIFO still coalesces later gains")
assert(#fair.refined==#fair.notices and fair.refined[2].name=="IRON" and fair.refined[3].gain==2,
 "new HUD and legacy busy queue share the same four-second spacing and FIFO ordering")
print("PASS refined material notices: snapshot, coalescing, shared throttle, spending, rejoin, cleanup")
`;
fs.mkdirSync(directory, {recursive:true});
const output = path.join(directory, "presentation-tests.luau");
fs.writeFileSync(output, bundle);
const executable = process.env.LUAU_EXECUTABLE ?? path.join(root, "tmp/class-integration/luau-cli/luau.exe");
const result = spawnSync(executable, [output], {encoding:"utf8"});
process.stdout.write(result.stdout ?? "");
process.stderr.write(result.stderr ?? "");
if (result.error) throw result.error;
process.exit(result.status ?? 1);
