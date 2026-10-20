import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Exercise the production presentation functions with a player-attribute fixture.
const ui = fs.readFileSync('src/client/Controllers/CraftingUIController.luau', 'utf8');
const rules = fs.readFileSync('src/shared/Modules/FabricatorMenuRules.luau', 'utf8');
const mining = fs.readFileSync('src/client/Controllers/MiningPresentationController.luau', 'utf8');
function extract(source, start, end) {
  const from = source.indexOf(start);
  const to = source.indexOf(end, from + start.length);
  if (from < 0 || to < 0) throw new Error(`Missing production function: ${start}`);
  return source.slice(from, to);
}
const fixture = `--!strict
type MaterialDefinition = {id: string, displayName: string}
local attributes = {}
local LOCAL_PLAYER = {
  GetAttribute = function(_, name) return attributes[name] end,
  SetAttribute = function(_, name, value) attributes[name] = value end,
}
local localPlayer = LOCAL_PLAYER
local material = {id="Lunacite", displayName="LUNACITE"}
local rare = {id="Crimsonite",displayName="CRIMSONITE"}
local CONFIG = {DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX="CraftingDiscovered_", UNDISCOVERED_MATERIAL_NAME="???",
  FABRICATOR_MATERIAL_ORDER={"Lunacite","Crimsonite"}, MATERIALS={Lunacite=material,Crimsonite=rare},
  MENU={TEXT={MATERIAL_NAMES={}}}}
local TEXT = CONFIG.MENU.TEXT
local GameConfig = {CRAFTING=CONFIG, MAP_GENERATION={
  RESOURCES={DEFINITIONS={Coal={},Iron={},Lunacite={},Crimsonite={}}},
  DISCOVERY={PLAYER_NOTICE_ATTRIBUTE="Notice",PLAYER_NOTICE_REVISION_ATTRIBUTE="NoticeRevision",TITLE_PREFIX="FOUND "},
}}
local discoveredResourceTypes = {}
local published: {string} = {}
local HUDNotificationSources = {
  Discovery = function(oreType: string) return {key="discovery:" .. oreType} end,
  Publish = function(message: {key: string}?) if message ~= nil then table.insert(published, message.key) end end,
}
local discoveryAttribute = CONFIG.DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX .. material.id
local materialCount = 0
local getMaterialCount = function(_) return materialCount end
local renders = 0
local renderAll = function() renders += 1 end
local CraftingCatalog = {GetFabricatorMaterials=function() return {material, rare} end}
type Recipe = {costs: {[string]: number}}
type MaterialRow = {id: string, name: string, have: number, need: number, enough: boolean}
local Rules = {}
${extract(rules, 'function Rules.BuildMaterialRows(', '\nreturn table.freeze(Rules)')}
${extract(ui, 'local function menuMaterials(', '\nlocal function ')}
-- The menu's material row name, as the details panel shows it.
local function getMaterialDisplayName(m: MaterialDefinition): string
  local materials, discovered = menuMaterials()
  return Rules.BuildMaterialRows({costs={[m.id]=1}}, materials, discovered)[1].name
end
${extract(mining, 'local function publishResourceDiscovery(', '\nlocal function onMiningFeedback')}
${extract(ui, '\t\tlocal function onMaterialChanged(): ()', '\n\t\tconnect(LOCAL_PLAYER:GetAttributeChangedSignal(attributeName)')}
assert(getMaterialDisplayName(material) == "???", "undiscovered material leaked its name")
onMaterialChanged()
assert(getMaterialDisplayName(material) == "???", "zero balance revealed material")
materialCount = 2
onMaterialChanged()
assert(getMaterialDisplayName(material) == "LUNACITE", "refined stock did not reveal material")
materialCount = 0
onMaterialChanged()
assert(getMaterialDisplayName(material) == "LUNACITE", "spending forgot discovery")
assert(renders == 3, "balance changes did not refresh UI")
assert(getMaterialDisplayName(rare) == "???", "another material's discovery leaked")
publishResourceDiscovery("Crimsonite")
assert(getMaterialDisplayName(rare) == "CRIMSONITE", "mining did not reveal material")
assert(attributes.NoticeRevision == 1, "mining discovery notice missing")
assert(#published == 1 and published[1] == "discovery:Crimsonite", "mining discovery toast missing")
publishResourceDiscovery("Crimsonite")
assert(attributes.NoticeRevision == 1, "repeat discovery duplicated notice")
assert(#published == 1, "repeat discovery duplicated toast")
publishResourceDiscovery("Unknown")
assert(attributes.CraftingDiscovered_Unknown == nil, "invalid ore marked discovered")
assert(#published == 1, "invalid ore published a toast")
publishResourceDiscovery("Iron")
assert(#published == 2 and published[2] == "discovery:Iron", "second ore type did not toast")
print("Crafting discovery: 14 behavioral checks passed")
`;
fs.mkdirSync('tmp/expedition-integration', { recursive: true });
const file = 'tmp/expedition-integration/crafting-discovery-fixture.luau';
fs.writeFileSync(file, fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;

// Load the entire server flow module so the public Init wiring, join/leave
// lifecycle and real prompt writes are exercised together without Studio.
const serverFlow = fs.readFileSync('src/server/Systems/CraftingFlowSystem.luau', 'utf8')
  .replace(/local (\w+) = require\([^\n]+\)/g, 'local $1 = dependencies.$1');
const promptFixture = `--!strict
local function signal()
  local listeners = {}
  return {
    Connect = function(_, callback)
      local connection = {Connected=true}
      function connection:Disconnect() self.Connected=false end
      table.insert(listeners,{connection=connection,callback=callback})
      return connection
    end,
    Fire = function(_, ...)
      for _,entry in table.clone(listeners) do
        if entry.connection.Connected then entry.callback(...) end
      end
    end,
    Count = function()
      local count=0
      for _,entry in listeners do if entry.connection.Connected then count+=1 end end
      return count
    end,
  }
end
local players = {PlayerAdded=signal(),PlayerRemoving=signal(),list={}}
function players:GetPlayers() return table.clone(self.list) end
local materials = {
  {id="Coal",displayName="COAL"}, {id="Iron",displayName="IRON"},
  {id="Lunacite",displayName="LUNACITE"}, {id="Crimsonite",displayName="CRIMSONITE"},
  {id="Gold",displayName="GOLD"},
}
local shared = {Coal=0,Iron=0,Lunacite=0,Crimsonite=0,Gold=0}
local function player()
  local p={Parent=players,attributes={},signals={},CharacterRemoving=signal()}
  function p:GetAttributeChangedSignal(name)
    if self.signals[name]==nil then self.signals[name]=signal() end
    return self.signals[name]
  end
  function p:GetAttribute(name) return self.attributes[name] end
  function p:SetAttribute(name,value)
    if self.attributes[name]~=value then
      self.attributes[name]=value
      self:GetAttributeChangedSignal(name):Fire()
    end
  end
  return p
end
local function node(class)
  local n={Parent=true,children={},AncestryChanged=signal()}
  function n:IsA(want) return want==class end
  function n:FindFirstChild(name) return self.children[name] end
  function n:GetAttribute() return true end
  function n:GetAttributeChangedSignal() return signal() end
  return n
end
local prompt=node("ProximityPrompt")
prompt.Enabled=true; prompt.Triggered=signal()
local console=node("Model")
function console:FindFirstChildWhichIsA() return prompt end
local workspace=node("Workspace")
local map=node("Model"); workspace.children.GameMap=map
local area=node("Model"); map.children.CraftArea=area
local machine=node("Model"); area.children.Fabricator=machine; machine.children.Console=console
local cameras=node("Folder"); map.children.Cams=cameras
cameras.children.FabricatorMarker=node("BasePart")
local marker=node("BasePart"); workspace.children.Marker=marker
marker.Anchored=true; marker.Transparency=1; marker.CanCollide=false; marker.CanTouch=false; marker.CanQuery=false
local Enum={KeyCode={}}
local key={EnumType=Enum.KeyCode}
local function typeof(value) return if value==key then "EnumItem" else type(value) end
local noop=function() end
local config={ENTRY_DISTANCE_TOLERANCE_STUDS=0,REENTRY_COOLDOWN_SECONDS=0,CRAFT_REQUEST_COOLDOWN_SECONDS=0,
  ACTIVE_ATTRIBUTE_NAME="CraftingActive",PRESENTATION_ATTRIBUTE_NAME="CraftingPresentation",ENTRY_KEY_CODE=key,
  GAME_MAP_NAME="GameMap",CRAFT_AREA_NAME="CraftArea",FABRICATOR_NAME="Fabricator",CONSOLE_NAME="Console",
  CAMERAS_FOLDER_NAME="Cams",FABRICATOR_CAMERA_MARKER_NAME="FabricatorMarker",PLAYER_MARKER_NAME="Marker",
  PROMPT_OBJECT_TEXT="FABRICATOR",PROMPT_ACTION_TEXT="CRAFT GEAR",
  PROMPT_MATERIAL_FORMAT="%s %d",PROMPT_MATERIAL_SEPARATOR=" · ",
}
local dependencies={
  GameConfig={CRAFTING=config,RUN_OPENING={CONSTRUCTION={MACHINES_READY_ATTRIBUTE="Ready"}}},
  Network={Packets={CraftingSessionRequest={listen=noop},CraftingRequest={listen=noop}},CraftingAction={},CraftingResultReason={}},
  CraftingCatalog={GetOrderedMaterials=function() return materials end,
    GetMaterialAttributeName=function(id) return "CraftingMaterial_"..id end},
  CraftingSystem={OnOutputFeedback=noop,GetMaterialCount=function(p,id)
    assert(p.Parent==players,"reading departed player")
    return shared[id]
  end},
  RunState={OnStateChanged=noop,OnCinematicChanged=noop},
  ShieldGenerator={IsActive=function() return true end,OnPowerChanged=noop},
  TutorialProgressSystem={},WorldItemSystem={},
}
local game={GetService=function(_,name)
  if name=="Players" then return players elseif name=="Workspace" then return workspace end
  return {}
end}
local flow=(function()
${serverFlow}
end)()
local first=player(); table.insert(players.list,first)
shared.Coal=3; shared.Iron=1
flow.Init()
assert(prompt.ObjectText=="FABRICATOR · COAL 3 · IRON 1","initial shared totals missing or out of order")
assert(prompt.ActionText=="CRAFT GEAR","totals changed the interaction action")
local function publish(id,count)
  shared[id]=count
  for _,p in players:GetPlayers() do p:SetAttribute("CraftingMaterial_"..id,count) end
end
publish("Coal",4)
assert(prompt.ObjectText=="FABRICATOR · COAL 4 · IRON 1","grinding did not refresh")
local second=player(); table.insert(players.list,second); players.PlayerAdded:Fire(second)
publish("Iron",2)
assert(prompt.ObjectText=="FABRICATOR · COAL 4 · IRON 2","mirrored balances multiplied on teammate join")
publish("Coal",0)
assert(prompt.ObjectText=="FABRICATOR · IRON 2","spending to zero did not remove material")
publish("Gold",7)
assert(prompt.ObjectText=="FABRICATOR · IRON 2 · GOLD 7","non-recipe refined balance hidden")
-- PlayerRemoving fires while Parent may still be Players.
players.PlayerRemoving:Fire(first); table.remove(players.list,1); first.Parent=nil
for _,s in first.signals do assert(s.Count()==0,"material listener retained departed player") end
publish("Iron",1)
assert(prompt.ObjectText=="FABRICATOR · IRON 1 · GOLD 7","observer departure stopped updates")
publish("Gold",0); publish("Iron",0)
assert(prompt.ObjectText=="FABRICATOR","zero balances cluttered prompt")
players.PlayerRemoving:Fire(second); table.clear(players.list); second.Parent=nil
local third=player(); table.insert(players.list,third); shared.Coal=9
players.PlayerAdded:Fire(third)
assert(prompt.ObjectText=="FABRICATOR · COAL 9","empty-server rejoin left stale totals")
publish("Coal",8)
assert(prompt.ObjectText=="FABRICATOR · COAL 8","rejoin did not attach updates")
-- Always read the spending pool; replicated attributes are wakeups only.
third:SetAttribute("CraftingMaterial_Coal",99)
assert(prompt.ObjectText=="FABRICATOR · COAL 8","attribute mirror replaced authoritative balance")
print("Fabricator prompt: 12 behavioral checks passed (full server Init, shared totals, spends, zero omission, join/leave, authoritative reads)")
`;
const promptFile = 'tmp/expedition-integration/fabricator-prompt-fixture.luau';
fs.writeFileSync(promptFile, promptFixture);
const promptResult = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [promptFile], { encoding: 'utf8' });
process.stdout.write(promptResult.stdout || '');
process.stderr.write(promptResult.stderr || '');
if (promptResult.status !== 0) process.exitCode = promptResult.status ?? 1;
