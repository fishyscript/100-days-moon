import fs from 'node:fs';

const read = (file) => fs.readFileSync(file, 'utf8');
const quote = (source) => `[====[${source}]====]`;
function tableLiteral(source, marker) {
  const markerIndex = source.indexOf(marker);
  if (markerIndex < 0) throw Error(`Missing production table ${marker}`);
  const start = source.indexOf('{', markerIndex);
  let depth = 0;
  for (let i = start; i < source.length; i++) {
    if (source[i] === '{') depth++;
    if (source[i] === '}' && --depth === 0) return source.slice(start, i + 1);
  }
  throw Error(`Unclosed production table ${marker}`);
}

// Load real touch copy, presentation and notification decisions. Only module
// references, color construction and notification transport are engine doubles.
export function touchPresentationFixture() {
  const config = read('src/shared/Config/HUDConfig.luau');
  const constants = config.slice(config.indexOf('local itemIcons ='), config.indexOf('return table.freeze({'));
  const configSource = `${constants}\nreturn {TOUCH_BUTTONS=${tableLiteral(config, 'TOUCH_BUTTONS = table.freeze({')},NOTIFICATIONS=${tableLiteral(config, 'NOTIFICATIONS = table.freeze({')}}`;
  return `
local HUDConfig,TouchActionPresentation,HUDNotificationSources,touchNotices=(function()
 local function node(name)
  return setmetatable({Name=name},{__index=function(_,key)return node(key)end})
 end
 -- The goal line isn't exercised here; its copy is covered by the notification source tests.
 local modules={GameConfig=GameConfig or {},Network={},GoalLadderRules={GetGoal=function()return nil end,GetRank=function()return nil end}}
 local notices={}
 modules.HUDNotifications={Show=function(key,text,kind,seconds)
  table.insert(notices,{key=key,text=text,kind=kind,seconds=seconds})
 end}
 local function loadModule(source)
  local chunk=assert(loadstring(source))
  setfenv(chunk,setmetatable({
   script=node('script'),game={GetService=function()return node('ReplicatedStorage')end},
   Color3={fromRGB=function(r,g,b)return {R=r/255,G=g/255,B=b/255}end},
   require=function(module)return assert(modules[module.Name],'Missing fixture module '..module.Name)end,
  },{__index=getfenv()}))
  return chunk()
 end
 modules.HUDConfig=loadModule(${quote(configSource)})
 modules.TitleCase=loadModule(${quote(read('src/shared/Modules/TitleCase.luau'))})
 local presentation=loadModule(${quote(read('src/shared/UI/TouchActionPresentation.luau'))})
 local notifications=loadModule(${quote(read('src/shared/UI/HUDNotificationSources.luau'))})
 return modules.HUDConfig,presentation,notifications,notices
end)()
`;
}
