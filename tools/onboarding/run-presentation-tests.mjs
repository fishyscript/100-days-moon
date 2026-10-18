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
fs.mkdirSync(directory, {recursive:true});
const output = path.join(directory, "presentation-tests.luau");
fs.writeFileSync(output, bundle);
const executable = process.env.LUAU_EXECUTABLE ?? path.join(root, "tmp/class-integration/luau-cli/luau.exe");
const result = spawnSync(executable, [output], {encoding:"utf8"});
process.stdout.write(result.stdout ?? "");
process.stderr.write(result.stderr ?? "");
if (result.error) throw result.error;
process.exit(result.status ?? 1);
