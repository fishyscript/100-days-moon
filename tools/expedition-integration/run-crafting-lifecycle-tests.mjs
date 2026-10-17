import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const source = fs.readFileSync('src/server/Systems/CraftingSystem.luau', 'utf8');
const from = source.indexOf('local function releaseOutputSlot(');
const to = source.indexOf('\nlocal function recordCollectedOutput', from);
const fixture = `--!strict
type PendingOutput = any
local CONFIG={OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME="Slot"}
local CraftingResultReason={OutputCollected=8,OutputGrabbed=11}
local pendingOutput=nil
local WorldItemSystem={SetPickupOwner=function() end}
local clearPendingOutput=function() pendingOutput=nil end
local observedReason=nil
local fireOutputFeedback=function(_,_,_,reason) observedReason=reason end
${source.slice(from,to)}
local attributes={Slot=true,Authorized=true}
local item={Parent=true,SetAttribute=function(_,key,value) attributes[key]=value end}
local output={item=item,owner={},recipe={id="LunarBraceletT2"},outputId="first"}
pendingOutput=output
releaseOutputSlot(output,true)
assert(pendingOutput==nil,"successful grab must free machine slot")
assert(observedReason==CraftingResultReason.OutputGrabbed,"grab completed interaction and forced a drop")
assert(attributes.Authorized==true,"grab revoked valid drag authorization")
print("Crafting lifecycle PASS: grab releases slot without completing interaction")
`;
fs.mkdirSync('tmp/expedition-integration', { recursive: true });
const file = 'tmp/expedition-integration/crafting-lifecycle-fixture.luau';
fs.writeFileSync(file, fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
if (process.exitCode === 0) {
  function extract(start, end) {
    const from = source.indexOf(start), to = source.indexOf(end, from + start.length);
    if (from < 0 || to < 0) throw Error(`Missing production region ${start}`);
    return source.slice(from, to);
  }
  const rules = fs.readFileSync('src/shared/Modules/CraftingOutputRules.luau', 'utf8');
  const detailed = `type RecipeDefinition=any
type PendingOutput=any
local CraftingOutputRules=(function() ${rules} end)()
local CONFIG={OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME="Slot",OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME="Authorized",OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME="AuthorizedUserId"}
local OUTPUT_CONFIG={}
local BRACELET_CONFIG={RECIPE_ID="LunarBraceletT1"}
local Workspace={}
local hoverPart={Position={},CFrame={},IsDescendantOf=function() return true end}
local CraftingResultReason={OutputCollected=8,OutputGrabbed=11}
local pendingOutput=nil
local activeOutputs={}
local feedback={}
local fireOutputFeedback=function(_,recipeId,accepted,reason,outputId) table.insert(feedback,{reason=reason,outputId=outputId}) end
local function signal()
  local callbacks={}
  return {Connect=function(_,callback)
    local connection={connected=true}
    function connection:Disconnect() self.connected=false end
    table.insert(callbacks,{connection=connection,callback=callback}); return connection
  end,Fire=function() for _,entry in callbacks do if entry.connection.connected then entry.callback() end end end}
end
local createdItem=nil
local spawnRecipeOutput=function()
  local stateSignal=signal()
  local attributes={}
  createdItem={Parent=true,Destroying=signal(),UserId=1,
    GetAttribute=function(_,key) return attributes[key] end,
    SetAttribute=function(_,key,value) attributes[key]=value; if key=="State" then stateSignal.Fire() end end,
    GetAttributeChangedSignal=function() return stateSignal end}
  return createdItem
end
local guid=0
local HttpService={GenerateGUID=function() guid+=1; return tostring(guid) end}
local WorldItemSystem={TryLockWorldItem=function(item) item:SetAttribute("State","Locked"); return true end,
  SetPickupOwner=function(item,owner) item:SetAttribute("PickupOwnerUserId",if owner then owner.UserId else 0); return true end,
  SetItemCFrame=function() return true end,GetItemRoot=function(item) return item end,
  DestroyItem=function(item) item.Destroying.Fire(); item.Parent=nil end}
local Instance={new=function() return {} end}
local Enum={HighlightDepthMode={AlwaysOnTop=1}}
local configureOutputPhysics=function() end
${extract('local function clearPendingOutput(', '\nlocal function recordCollectedOutput')}
${extract('local function createPendingOutput(', '\nlocal function tryRestoreDeferredOutput')}
local owner={UserId=101}
local recipe={id="LunarBraceletT2",outputItemType="LunarBraceletT2"}
local crewOutput=assert(createPendingOutput(owner,{id="LunarBraceletT1",outputItemType="LunarBraceletT1"}))
assert(crewOutput.item:GetAttribute("PickupOwnerUserId")==0,"paid opening bracelet remained private to its crafter")
assert(crewOutput.item:GetAttribute("AuthorizedUserId")==101,"shared bracelet widened special craft-menu authorization")
destroyPendingOutput(crewOutput)
for _,terminal in {"World","Stored","Consumed","Destroyed"} do
  table.clear(feedback)
  local output=assert(createPendingOutput(owner,recipe)); pendingOutput=output
  local item=output.item
  assert(item:GetAttribute("CraftedOutputId")==output.outputId,"output identity not replicated")
  item:SetAttribute("State","World")
  assert(pendingOutput==output and #feedback==0,"reveal/ready unexpectedly completed output")
  output.ready=true
  item:SetAttribute("State","Dragged")
  assert(pendingOutput==nil and activeOutputs[item]==output,"grab did not separate slot and active interaction")
  assert(item:GetAttribute("Authorized")==true and item:GetAttribute("AuthorizedUserId")==101,"grab revoked exact owner authorization")
  assert(#feedback==1 and feedback[1].reason==11,"grab sent completion")
  -- An unsuccessful equip leaves State Dragged and emits no completion.
  assert(activeOutputs[item]==output and #feedback==1,"failed equip lost output interaction")
  if terminal=="Destroyed" then WorldItemSystem.DestroyItem(item) else item:SetAttribute("State",terminal) end
  assert(activeOutputs[item]==nil and #feedback==2 and feedback[2].reason==8,"terminal lifecycle did not complete interaction")
  assert(feedback[2].outputId==output.outputId,"completion lost output identity")
  assert(output.stateConnection==nil and output.destroyingConnection==nil,"completed output leaked listeners")
end
-- Completion of a held older output must not clear a later machine output.
local first=assert(createPendingOutput(owner,recipe)); pendingOutput=first; first.ready=true
first.item:SetAttribute("State","Dragged")
local second=assert(createPendingOutput(owner,recipe)); pendingOutput=second
first.item:SetAttribute("State","World")
assert(pendingOutput==second and activeOutputs[second.item]==second,"old completion freed new output slot")
destroyPendingOutput(second)
assert(pendingOutput==nil and activeOutputs[second.item]==nil,"death/disconnect pending cleanup leaked slot")
print("Crafting server lifecycle PASS: reveal, ready, grab, failed equip, drop/store/use/destruction, listener cleanup and rapid outputs")
`;
  const detailedFile = 'tmp/expedition-integration/crafting-server-lifecycle-fixture.luau';
  fs.writeFileSync(detailedFile, detailed);
  const checked = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [detailedFile], { encoding: 'utf8' });
  process.stdout.write(checked.stdout || '');
  process.stderr.write(checked.stderr || '');
  process.exitCode = checked.status ?? 1;
}
