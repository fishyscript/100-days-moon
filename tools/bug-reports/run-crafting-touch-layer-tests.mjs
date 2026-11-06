import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
const flow = fs.readFileSync('src/client/Controllers/CraftingFlowController.luau','utf8');
const mobile = fs.readFileSync('src/client/UI/MobileActionButton.luau','utf8');
function extract(source,start,end) {
  const from=source.indexOf(start), to=source.indexOf(end,from+start.length);
  if(from<0 || to<0) throw Error(`Missing region ${start}`);
  return source.slice(from,to);
}
const fixture=`
type GuiLayer=any
type LayerState=any
type ButtonState=any
local GameConfig={CRAFTING={ACTIVE_ATTRIBUTE_NAME="CraftingActive",OUTPUT_INTERACTION_ATTRIBUTE_NAME="OutputActive"},HUD={CROSSHAIR_OVERLAY={SCREEN_GUI_NAME="Crosshair"}},FOUNDATION={HUD={SCREEN_GUI_NAME="Foundation"}}}
local HUDConfig={NAMES={SCREEN_GUI="HUD"},ATTRIBUTES={PANEL_OPEN="HUDPanelOpen"}}
local CONFIG={}
local SCREEN_EFFECT={SCREEN_GUI_NAME="Effect"}
local ITEM_INFO={SCREEN_GUI_NAME="Info"}
local UserInputService={TouchEnabled=true}
local outputActive=true
local player={IsA=function(_,name) return name=="Player" end,GetAttribute=function(_,name) return name=="CraftingActive" or (name=="OutputActive" and outputActive) end}
local playerGui={Parent=player}
local flowGui,helmetHudGui,resourceGui,gameHudGui={},{},{},{}
local presentationStage="UI"
local presentationActive=true
local layerStates={}
local outputHudVisibilityStates=nil
local outputHudChildAddedConnection=nil
local signal={Connect=function() return {Disconnect=function() end} end}
local touchGui={Name="TouchGui",Parent=playerGui,Enabled=true,IsA=function(_,name) return name=="ScreenGui" end,GetPropertyChangedSignal=function() return signal end}
local touchFrame={Parent=touchGui,Visible=true,IsA=function(_,name) return name=="GuiObject" end}
local jump={Parent=touchFrame,Visible=true,IsA=touchFrame.IsA}
${extract(flow,'local function isManagedHudLayer(', '\nlocal function isOutputHudControl')}
${extract(flow,'local function isOutputHudControl(', '\nlocal function suppressPlayerGui')}
${extract(flow,'local function restorePlayerGui(', '\nlocal function suppressCoreGui')}
${extract(mobile,'local function isEffectivelyVisible(', '\nlocal function findJumpButton')}
${extract(mobile,'local function syncVisibility(', '\nlocal function placeButton')}
-- HUDController owns the replacement HUD through every stage. Crafting must
-- neither force it on nor remember an earlier value for restoration.
local managedHud={Name=HUDConfig.NAMES.SCREEN_GUI,Parent=playerGui,Enabled=false,IsA=touchGui.IsA,GetPropertyChangedSignal=function() error("crafting subscribed to managed HUD Enabled") end}
for _,stage in {"UI","Output"} do
  presentationStage=stage
  for _,enabled in {false,true} do
    managedHud.Enabled=enabled
    local count=#layerStates
    rememberAndSuppressLayer(managedHud)
    assert(managedHud.Enabled==enabled,"crafting changed managed HUD visibility in "..stage)
    assert(#layerStates==count,"crafting snapshotted managed HUD in "..stage)
  end
end
presentationStage="UI"
rememberAndSuppressLayer(touchGui)
assert(not touchGui.Enabled and layerStates[1].enabled,"recipes did not preserve original TouchGui suppression state")
presentationStage="Output"
rememberAndSuppressLayer(touchGui)
assert(not touchGui.Enabled,"output view unexpectedly enabled movement TouchGui")
for _,name in {"DropButton","StoreButton","MineButton"} do
  local button={Name=name,Parent=gameHudGui,Visible=true,IsA=touchFrame.IsA,GetAttribute=function(_,key) return key=="CraftingOutputAction" end}
  local unrelated={Name="Unrelated",Parent=gameHudGui,Visible=true,IsA=touchFrame.IsA,GetAttribute=function() return nil end,GetPropertyChangedSignal=function() return signal end}
  gameHudGui.Parent=playerGui
  gameHudGui.GetChildren=function() return {button,unrelated} end
  gameHudGui.ChildAdded=signal
  setOutputHudLayerActive(true)
  assert(button.Visible and not unrelated.Visible,"actual output HUD suppression hid marked action or exposed unrelated HUD")
  local state={button=button,requestedVisible=true,jumpButton=jump,playerGui=playerGui}
  syncVisibility(state)
  assert(button.Visible,"real mobile helper hid "..name.." under crafting-suppressed TouchGui")
  state.requestedVisible=false; syncVisibility(state)
  assert(not button.Visible,"mobile helper bypassed requested action availability")
  state.requestedVisible=true; outputActive=false; syncVisibility(state)
  assert(not button.Visible,"mobile output exception survived output view closure")
  outputActive=true; touchFrame.Visible=false; syncVisibility(state)
  assert(not button.Visible,"mobile output exception bypassed a hidden anchor descendant")
  touchFrame.Visible=true
end
local ordinary={GetAttribute=function() return nil end}
syncVisibility({button=ordinary,requestedVisible=true,jumpButton=jump,playerGui=playerGui})
assert(not ordinary.Visible,"ordinary action inherited crafting output exception")
touchGui.Enabled=layerStates[1].enabled
syncVisibility({button=ordinary,requestedVisible=true,jumpButton=jump,playerGui=playerGui})
assert(ordinary.Visible,"normal touch action visibility failed after original layer restoration")
-- DescendantAdded calls this same policy for a HUD arriving mid-presentation.
local lateHud={Name=HUDConfig.NAMES.SCREEN_GUI,Parent=playerGui,Enabled=false,IsA=touchGui.IsA,GetPropertyChangedSignal=managedHud.GetPropertyChangedSignal}
rememberAndSuppressLayer(lateHud)
assert(not lateHud.Enabled,"late HUD was forced visible during output")
managedHud.Enabled=false -- HUDController hides for a cinematic before closing.
restorePlayerGui()
assert(not managedHud.Enabled and not lateHud.Enabled,"close restored stale HUD state over cinematic hiding")
assert(touchGui.Enabled,"close failed to restore ordinary layers")
-- A HUD first seen while hidden must also be free to become visible before close.
layerStates={}
rememberAndSuppressLayer(managedHud)
managedHud.Enabled=true
restorePlayerGui()
assert(managedHud.Enabled,"close restored an old hidden HUD value over its owner")
-- Exercise the actual presentation lock, including CharacterJump, independently
-- of the visibility exception; no movement action is unlocked by output stage.
local localPlayer={SetAttribute=function() end}
CONFIG.PRESENTATION_ATTRIBUTE_NAME="Presentation"
local BLOCK_MOVEMENT_ACTION_NAME="Block"
local blockMovementAction=function() end
local Enum={ContextActionPriority={High={Value=1}},PlayerActions={CharacterForward="Forward",CharacterBackward="Backward",CharacterLeft="Left",CharacterRight="Right",CharacterJump="Jump"}}
local blocked={}
local ContextActionService={BindActionAtPriority=function(_,_,_,_,_,...) blocked={...} end,UnbindAction=function() blocked={} end}
${extract(flow,'local function setPresentationLock(', '\nlocal function setOutputInteractionActive')}
setPresentationLock(true)
assert(#blocked==5 and blocked[5]=="Jump","output presentation unlocked movement/jump")
print("Crafting touch layers PASS: real TouchGui/GameHUD suppression, managed HUD menu/output/close/cinematic/late binding, real mobile visibility, primary/Store/Drop, restricted exception and movement lock")
`;
fs.mkdirSync('tmp/bug-reports',{recursive:true});
const file='tmp/bug-reports/crafting-touch-layer-fixture.luau';
fs.writeFileSync(file,fixture);
const result=spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'),[file],{encoding:'utf8'});
process.stdout.write(result.stdout||''); process.stderr.write(result.stderr||'');
process.exitCode=result.status??1;
