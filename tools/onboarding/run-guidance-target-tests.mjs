import fs from "node:fs";
import path from "node:path";
import { spawnSync } from "node:child_process";

const file = "src/shared/UI/Foundation/AdaptiveGuidance.luau";
const source = process.argv.includes("--baseline")
  ? spawnSync("git", ["show", `HEAD:${file}`], { encoding: "utf8" }).stdout
  : fs.readFileSync(file, "utf8");
const config = fs.readFileSync("src/shared/Config/FoundationConfig.luau", "utf8");
function region(first, last) {
  const start = source.indexOf(first), end = source.indexOf(last, start);
  if (start < 0 || end < 0) throw new Error(`Missing guidance region ${first}`);
  return source.slice(start, end);
}
const hints = ["OCCLUSION_IGNORE_TRANSPARENCY", "OCCLUSION_MAX_PASSES", "OCCLUSION_RAY_ADVANCE_STUDS"]
  .map(name => `${name}=${config.match(new RegExp(`${name} = ([\\d.]+)`))[1]}`).join(",");
const lessonRules = fs.readFileSync("src/shared/Modules/OpeningLessonRules.luau", "utf8");
const tutorialRules = fs.readFileSync("src/shared/Modules/TutorialRules.luau", "utf8")
  .match(/function TutorialRules.IsLooseWorldItemState[\s\S]*?\nend/)[0];
const fixture = `
local HINTS = {${hints}}
local vectorMT = {}
local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z}, vectorMT) end
vectorMT.__sub = function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
vectorMT.__add = function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
vectorMT.__mul = function(a,b) return vec(a.X*b,a.Y*b,a.Z*b) end
vectorMT.__index = function(a,k)
 if k == "Magnitude" then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end
 if k == "Unit" then local m=a.Magnitude; return vec(a.X/m,a.Y/m,a.Z/m) end
end
local Workspace = {}
local function instance(kind, parent, position)
 local value = {Parent=parent, Position=position, Transparency=0, attributes={}}
 function value:IsA(name) return name == kind end
 function value:IsDescendantOf(root)
  local current=self.Parent
  while current do if current==root then return true end; current=current.Parent end
  return false
 end
 function value:GetAttribute(name) return self.attributes[name] end
 function value:FindFirstChild(name) return self[name] end
 function value:GetPivot() return {Position=self.Position} end
 function value:GetBoundingBox() return {Position=self.center}, vec(10,10,10) end
 return value
end
local localPlayer = {UserId=42, Character=instance("Model",Workspace)}
local model=instance("Model", Workspace, vec(100,100,10)); model.center=vec(100,110,10)
local handle=instance("BasePart",model,vec(50,50,5))
local reference=instance("ObjectValue",model); reference.Value=handle; model.WorldItemHandle=reference
local tagged={handle}
local CollectionService={GetTagged=function() return tagged end}
local paramsCreated=0
local RaycastParams={new=function() paramsCreated+=1; return {} end}
local Enum={RaycastFilterType={Exclude="Exclude"}}
local hits, casts = {}, 0
function Workspace:Raycast(origin, ray, params)
 casts+=1
 while #hits>0 do
  local part=table.remove(hits,1)
  local excluded=false
  for _,root in params.FilterDescendantsInstances do
   if part==root or part:IsDescendantOf(root) then excluded=true end
  end
  if not excluded then return {Instance=part,Distance=1,Position=origin+ray.Unit} end
 end
 return nil
end
local camera={CFrame={Position=vec(0,0,0)},ViewportSize={X=800,Y=600}}
function camera:WorldToViewportPoint(point) return point, point.X>=0 and point.Y>=0 and point.X<=800 and point.Y<=600 end
Workspace.CurrentCamera=camera
local GameConfig={MINING={GUIDANCE_POSITION_ATTRIBUTE_NAME="GuidancePosition"}}
${region("local function getWorldPosition(", "local function getRootPosition(")}
${region("local function getHighlightAdornee(", "local function findInteractButton(")}
local cases=0
local function check(value, message) cases+=1; assert(value,message) end
local grinder=instance("Model",Workspace,vec(100,100,10)); grinder.center=vec(100,110,10)
local body=instance("BasePart",grinder,grinder.center)
local wall=instance("BasePart",Workspace,vec(50,50,5))
local transparent=instance("BasePart",Workspace,vec(50,50,5)); transparent.Transparency=0.9
local function reset(list) hits=list; casts=0 end
-- Baseline has no refresh helper; its character-only ray must fail the carried-item case.
if refreshOcclusionFilter then refreshOcclusionFilter() end
reset({handle,body})
check(targetIsInView(grinder),"dragged WorldItem model must not occlude the grinder")
check(paramsCreated==1,"reuse one RaycastParams")
check(table.find(occlusionParams.FilterDescendantsInstances,model)~=nil,"exclude the visual model around a tagged handle")
check(table.find(occlusionParams.FilterDescendantsInstances,localPlayer.Character)~=nil,"exclude character")
reset({transparent,body})
check(targetIsInView(grinder),"threshold-transparent hit must be skipped")
reset({wall,wall})
check(not targetIsInView(grinder),"opaque walls must occlude both points")
reset({wall,body})
check(targetIsInView(grinder),"visible pivot must rescue an occluded bbox center")
grinder.Position=vec(-10,100,10); reset({body})
check(targetIsInView(grinder),"bbox center must rescue an offscreen low pivot")
grinder.center=vec(-10,100,10); reset({})
check(not targetIsInView(grinder) and casts==0,"both offscreen points must fail before raycasting")
grinder.Position=vec(100,100,-10); grinder.center=grinder.Position; reset({})
check(not targetIsInView(grinder),"behind-camera points are not visible")
grinder.Position=vec(100,100,10); grinder.center=grinder.Position
local many={}; for i=1,20 do table.insert(many,transparent) end; reset(many)
check(not targetIsInView(grinder),"transparent pass budget stays bounded")
check(casts==2*(HINTS.OCCLUSION_MAX_PASSES+1),"each candidate has a bounded ray budget")
reset({}); check(targetIsInView(grinder),"clear line of sight is visible")
local replacement=instance("Model",Workspace); localPlayer.Character=replacement
tagged={wall}; refreshOcclusionFilter()
check(table.find(occlusionParams.FilterDescendantsInstances,replacement)~=nil,"refresh follows respawn")
check(table.find(occlusionParams.FilterDescendantsInstances,wall)~=nil,"refresh follows new world items")
check(table.find(occlusionParams.FilterDescendantsInstances,model)==nil,"refresh drops stale world items")
check(paramsCreated==1,"refresh never rebuilds RaycastParams")
print("PASS AdaptiveGuidance visibility: "..cases.." checks (offline camera/raycast fixture)")
local OpeningLessonRules = assert(loadstring([====[${lessonRules}]====]))()
local TutorialRules = {}
${tutorialRules}
local GameConfig={CRAFTING={GRINDER={CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME="GrinderContributorUserId",
 ITEMS={CoalFragment={materialId="Coal",yieldCount=1},CoalChunk={materialId="Coal",yieldCount=2},
 IronChunk={materialId="Iron",yieldCount=2}}}}}
${region("local function isLooseWorldItem(", "local function isFuel(")}
local function coalCount(coal)
 local braceletCoal
 ${region("\t\t\t\tlocal pendingCoal =", "\t\t\t\tlocal drops =")}
 return braceletCoal
end
local function item(itemType, contributor, processed, parent)
 local value=instance("BasePart",parent,vec(10,10,10))
 value.attributes={ItemType=itemType,GrinderContributorUserId=contributor,
 OpeningCoalProcessed=processed,State="World",DragOwnerUserId=0}
 return value
end
local fragment=item("CoalFragment",42,false,Workspace)
local chunk=item("CoalChunk",42,false,Workspace)
tagged={fragment,chunk,item("CoalChunk",43,false,Workspace),item("IronChunk",42,false,Workspace),
 item("CoalFragment",42,true,Workspace),item("CoalChunk",42,false,nil),item("Unknown",42,false,Workspace)}
check(coalCount(0)==3,"claimed fragment and chunk count immediately using configured yields")
check(not isLooseWorldItem(fragment),"claimed grinder coal must not count as a loose drop")
check(OpeningLessonRules.ResolveStep(false,false,false,coalCount(0),3,true,1)=="CraftBracelet",
 "three pending coal advances to fabricator before processing")
fragment.attributes.OpeningCoalProcessed=true
check(coalCount(1)==3,"refined plus pending preserves progress without counting processed coal twice")
chunk.attributes.GrinderContributorUserId=nil
check(coalCount(1)==1,"released claims stop counting")
check(isLooseWorldItem(chunk),"released world-state coal can become loose again")
print("PASS AdaptiveGuidance pending coal adapter: 6 checks")
`;
const directory = path.resolve("tmp/onboarding-guidance");
fs.mkdirSync(directory, { recursive: true });
const output = path.join(directory, "target-tests.luau");
fs.writeFileSync(output, fixture);
const executable = process.env.LUAU_EXECUTABLE ?? path.resolve("tmp/class-integration/luau-cli/luau.exe");
const result = spawnSync(executable, [output], { encoding: "utf8" });
process.stdout.write(result.stdout ?? "");
process.stderr.write(result.stderr ?? "");
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
if (process.exitCode === 0 && !process.argv.includes("--baseline")) {
  const arrows = spawnSync(process.execPath, ["tools/onboarding/run-target-arrow-tests.mjs"], { encoding: "utf8" });
  process.stdout.write(arrows.stdout ?? "");
  process.stderr.write(arrows.stderr ?? "");
  if (arrows.error) throw arrows.error;
  process.exitCode = arrows.status ?? 1;
}
