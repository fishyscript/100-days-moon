import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Executes production ore stages and final manifest supply validation with
// Roblox instance doubles. Terrain placement remains a native-engine check.
const ore = fs.readFileSync('src/server/Systems/OreSpawner.luau', 'utf8');
const mining = fs.readFileSync('src/shared/Config/MiningConfig.luau', 'utf8');
const validator = fs.readFileSync('src/server/Modules/MapGenerationValidator.luau', 'utf8');
const config = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
function region(source, start, end) {
  const from = source.indexOf(start), to = source.indexOf(end, from + start.length);
  if (from < 0 || to < 0) throw Error(`Missing production region ${start}`);
  return source.slice(from, to);
}
const fixture = `--!strict
local tested=0
local function expect(value,message) assert(value,message); tested+=1 end
local Color3={fromRGB=function(...) return {...} end}
local MINING=(function() ${mining} end)()
local REWARDS=MINING.REWARDS
${region(config,'local RESOURCE_GRINDER_YIELD_BY_FORM =','\nlocal function buildResourceCraftingConfig')}
local GameConfig={
${region(config,'\tBRACELET_ONBOARDING = {','\n\tCRAFTING = {')}
CRAFTING={GRINDER={YIELD_BY_FORM=RESOURCE_GRINDER_YIELD_BY_FORM}}}
local function model()
 local attrs={}
 return {SetAttribute=function(_,key,value) attrs[key]=value end,GetAttribute=function(_,key) return attrs[key] end,
 Destroy=function(self) self.destroyed=true end}
end
local record={model=model(),nodeId="opening-1",material="Coal",currentSize="Large",originalSize="Large",health=1,
 resourceDefinition={category="Metal",pickupItemTypes={Fragment="CoalFragment",Chunk="CoalChunk"}},rewardMultiplier=99,flags={},flagTags={},
 region={id="opening-1",placementMode="Deposit",requiredLevel=1,eligible=true,openingCoal=true,liveCount=1,exhaustedCount=0,liveMaterialCounts={Coal=1}},collider={Position={}}}
${region(ore,'local function getRemainingMaterialYield(', '\nlocal function createNode(')}
for _,case in {{"Large","Large",9},{"Large","Medium",8},{"Large","Small",7},{"Medium","Medium",6},{"Medium","Small",5},{"Small","Small",3}} do
 record.originalSize=case[1]; record.currentSize=case[2]
 for _,multiplier in {1,2,3,99} do
  record.rewardMultiplier=multiplier
  expect(getRemainingMaterialYield(record)==case[3],"remaining yield incorrect or multiplied by deprecated class metadata")
 end
end
record.originalSize="Large"; record.currentSize="Large"; setNodeAttributes(record)
expect(record.model:GetAttribute("OpeningRequiredCoal")==true and record.model:GetAttribute("RemainingMaterialYield")==9,"initial opening yield not published")
local oreNodesFolder={}
local nodesByModel={}
local nodesById={}
local CollectionService={AddTag=function() end,RemoveTag=function() end}
local ORE_NODE_TAG,MINEABLE_ORE_TAG="OreNode","MineableOre"
local ORE_REVEAL={TAG="OreReveal"}
local OreSpawner={ApplyRevealTag=function() end}
local createRuntimeNodeModel=function() return model(),{Position={}},2 end
${region(ore,'local function getRewardCounts(', '\nfunction OreSpawner.IsNodeTarget(')}
local original=record.model
replaceNodeStage(record,"Medium")
expect(record.model~=original and original.destroyed,"stage replacement did not replace model")
expect(record.model:GetAttribute("OpeningRequiredCoal")==true and record.model:GetAttribute("RemainingMaterialYield")==8,"opening provenance/yield lost on replacement")
replaceNodeStage(record,"Small")
expect(record.model:GetAttribute("RemainingMaterialYield")==7,"final rich stage did not retain three final chunks")
local getNodeRecord=function() return record end
local isFiniteNumber=function(n) return type(n)=="number" and n==n and math.abs(n)<math.huge end
local asNodeSize=function(v) return v end
local scheduleRespawn=function() error("opening ore unexpectedly respawned") end
${region(ore,'function OreSpawner.TryDamage(', '\nfunction OreSpawner.Init(')}
local depleted=record.model
local result=OreSpawner.TryDamage(depleted,MINING.STAGE_HEALTH,nil)
expect(result.destroyed and depleted.destroyed and depleted:GetAttribute("RemainingMaterialYield")==0,"depletion left visible remaining yield")
expect(result.rewards[1].count==1 and result.rewards[2].count==3,"published remaining yield differs from actual final rewards")
record.region.openingCoal=nil; record.model=model(); setNodeAttributes(record)
expect(record.model:GetAttribute("OpeningRequiredCoal")==false,"ordinary ore marked as opening supply")

local Vector2={new=function(x,y) return setmetatable({X=x,Y=y},{__sub=function(a,b) return {Magnitude=math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2)} end}) end}
local EPSILON=0.001
${region(validator,'local function validateOpeningCoalSupply(', '\nlocal function validateManifestResources(')}
local function entry(units,x)
 return {id="opening",resourceType="Coal",openingCoal=true,yieldUnits=units,x=x or 100,z=0,revealLevel=1,guaranteed=true,placementMode="Surface"}
end
for crew=1,6 do
 local manifest={partySize=crew,center=Vector2.new(0,0),resources={entry(math.min(3,crew))}}
 if crew>3 then table.insert(manifest.resources,entry(crew-3,-100)) end
 expect(validateOpeningCoalSupply(manifest)==crew,"manifest crew guarantee does not match processed output")
 table.remove(manifest.resources)
 expect(not pcall(validateOpeningCoalSupply,manifest),"missing opening supply accepted")
end
for _,change in {function(e) e.x=129 end,function(e) e.revealLevel=2 end,function(e) e.resourceType="Iron" end,function(e) e.guaranteed=false end,function(e) e.placementMode="Chamber" end} do
 local e=entry(1); change(e)
 expect(not pcall(validateOpeningCoalSupply,{partySize=1,center=Vector2.new(0,0),resources={e}}),"inaccessible opening supply accepted")
end
print("Opening Coal stages and manifest PASS",tested,"cases")
`;
fs.mkdirSync('tmp/expedition-integration', { recursive: true });
const file = 'tmp/expedition-integration/opening-coal-yield-fixture.luau';
fs.writeFileSync(file, fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
