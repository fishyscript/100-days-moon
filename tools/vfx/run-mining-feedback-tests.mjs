// Mining impact and swing sound routing in MiningPresentationController: pooled cues
// first, authored Studio takes only while a cue has no upload, never both, and a
// break that is never silent. Runs the controller's own functions with doubles.
//
//   node tools/vfx/run-mining-feedback-tests.mjs
import fs from 'node:fs';
import { spawnSync } from 'node:child_process';

const source = fs.readFileSync('src/client/Controllers/MiningPresentationController.luau', 'utf8');
function slice(startText, endText) {
  const start = source.indexOf(startText);
  const end = source.indexOf(endText, start);
  if (start < 0 || end < 0) throw Error(`Section starting "${startText}" was not found`);
  return source.slice(start, end);
}
const routing = slice('local function getImpactProfile(', '\nlocal function surfaceCFrame(');
const swing = slice('function MiningPresentationController.PlaySwing()', '\nfunction MiningPresentationController.PlayPredictedImpact(');

const body = `
local routing = [====[${routing}]====]
local swing = [====[${swing}]====]
local checks = 0
local function expect(value, message)
 checks += 1
 assert(value, message)
end
local KIND = {NodeHit=1, StageBreak=2, NodeBreak=3}
local function family(hit, brk, hitCue, breakCue, pitch)
 return {SOUND_VARIATION_MULTIPLIER=1, HIT_SOUND_NAME=hit, BREAK_SOUND_NAME=brk,
  HIT_CUE_NAME=hitCue, BREAK_CUE_NAME=breakCue, PITCH=pitch}
end
local FAMILIES = {
 Rock=family("rockHit", "ShellBreak", "ore_hit_rock", "ore_break_rock", 1),
 Metal=family("IronHit", "IronBreak", "ore_hit_metal", "ore_break_metal", 1),
 Crystal=family("CrystalHit", "CrystalBreak", "ore_hit_crystal", "ore_break_crystal", 1),
 Outcrop=family("rockHit", "ShellBreak", "ore_hit_rock", "ore_break_rock", 0.82),
}
local function fixture(options)
 local log = {}
 local clones = 0
 local function sound(name)
  local s = {Name=name, PlaybackSpeed=1, TimePosition=0, Looped=false}
  function s:IsA(kind) return kind == "Sound" end
  function s:IsDescendantOf() return true end
  function s:Clone()
   clones += 1
   local copy = sound(self.Name)
   function copy:Play() table.insert(log, {kind="authored", name=self.Name, speed=self.PlaybackSpeed}) end
   return copy
  end
  return s
 end
 local authored = {}
 for _, name in options.authored or {} do authored[name] = sound(name) end
 local soundService = {FindFirstChild=function(_, name) return authored[name] end}
 local root = {Position="root"}
 function root:IsA(kind) return kind == "BasePart" end
 local character = {FindFirstChild=function(_, name) return if name == "HumanoidRootPart" then root else nil end}
 local env = setmetatable({
  OutcropConfig={DISPLAY_NAME="Buried Supplies"},
  WORLD_RESOURCES={Coal={impactFamily="Rock"}, Iron={impactFamily="Metal"}},
  RESOURCES={Veridite={category="Crystal"}},
  IMPACT_FAMILIES=FAMILIES,
  PRESENTATION={OUTCROP_IMPACT_FAMILY="Outcrop", SOUND_FOLDER_NAME="MiningSFX", DEFAULT_HIT_SOUND_NAME="rockHit",
   SWING_CUE_NAME="pickaxe_swing", SWING_SOUND_NAMES={"PickaxeSwing"}, NODE_HIT_SOUND_NAMES={"ShellHit1"},
   STAGE_BREAK_SOUND_NAME="ShellBreak", AUTHORED_SOUND_VOICES=3, SOUND_PLAYBACK_VARIATION=0},
  FEEDBACK={NODE_BREAK_PITCH_SCALE=0.9, BREAK_FALLBACK_PITCH_SCALE=0.8},
  GameConfig={AUDIO={COMBAT={FOLDER_NAME="Combat", MELEE_SWING_SOUND_NAME="bladeSwing"}}},
  SoundCueConfig={CUES=setmetatable({}, {__index=function() return {} end})},
  SoundCues={
   has=function() return options.uploaded ~= false end,
   playAt=function(name, target, playOptions)
    table.insert(log, {kind="cue", name=name, target=target, pitch=if playOptions then playOptions.pitch else nil})
   end,
  },
  cueOptions={pitch=1},
  MiningImpactKind=KIND,
  isBreakKind=function(kind) return kind == KIND.StageBreak or kind == KIND.NodeBreak end,
  SoundService=soundService,
  Workspace={Terrain={}},
  Instance={new=function() return {} end},
  random={NextNumber=function() return 0 end, NextInteger=function(_, low) return low end},
  localPlayer={Character=if options.noCharacter then nil else character},
  MiningPresentationController={},
  spatialSoundPools={}, flatSoundPools={},
 }, {__index=getfenv()})
 local chunk = assert(loadstring(routing .. "\\n" .. swing .. "\\nreturn getImpactProfile, playImpactSound", "MiningRouting"))
 setfenv(chunk, env)
 local getImpactProfile, playImpactSound = chunk()
 return {log=log, env=env, root=root, profile=getImpactProfile, impact=playImpactSound,
  swing=env.MiningPresentationController.PlaySwing, clones=function() return clones end}
end
local function only(log, kind, name)
 return #log == 1 and log[1].kind == kind and log[1].name == name
end

do
 local f = fixture({authored={"rockHit", "IronHit", "ShellBreak", "PickaxeSwing"}})
 expect(f.profile("Coal") == FAMILIES.Rock and f.profile("Iron") == FAMILIES.Metal, "World resources keep their families")
 expect(f.profile("Veridite") == FAMILIES.Crystal, "Crystal resources fall back to the Crystal family")
 expect(f.profile("Buried Supplies") == FAMILIES.Outcrop, "Outcrops do not use the Metal family")
 f.impact(KIND.NodeHit, FAMILIES.Metal, "hit")
 expect(only(f.log, "cue", "ore_hit_metal") and f.log[1].pitch == 1, "An uploaded hit cue doubled with its authored take")
 table.clear(f.log)
 f.impact(KIND.StageBreak, FAMILIES.Crystal, "hit")
 expect(only(f.log, "cue", "ore_break_crystal"), "A stage break did not play only its family break cue")
 table.clear(f.log)
 f.impact(KIND.NodeBreak, FAMILIES.Rock, "hit")
 expect(only(f.log, "cue", "ore_break_rock") and math.abs(f.log[1].pitch - 0.9) < 1e-6, "Depletion lost its lower break pitch")
 table.clear(f.log)
 f.impact(KIND.NodeHit, FAMILIES.Outcrop, "hit")
 expect(only(f.log, "cue", "ore_hit_rock") and math.abs(f.log[1].pitch - 0.82) < 1e-6, "Outcrop hits do not sound like dug rock")
 table.clear(f.log)
 f.swing()
 expect(only(f.log, "cue", "pickaxe_swing") and f.log[1].target == f.root, "A miss did not play one swing cue on the swinger")
end
do
 local f = fixture({uploaded=false, authored={"IronHit", "PickaxeSwing"}})
 f.impact(KIND.NodeHit, FAMILIES.Metal, "hit")
 expect(only(f.log, "authored", "IronHit"), "A silent hit cue did not fall back to its authored take")
 table.clear(f.log)
 f.swing()
 expect(only(f.log, "authored", "PickaxeSwing"), "A silent swing cue did not fall back to one authored swing")
 table.clear(f.log)
 for _ = 1, 5 do f.impact(KIND.NodeHit, FAMILIES.Metal, "hit") end
 expect(#f.log == 5 and f.clones() == 4, "Authored fallback hits kept cloning after the voice pool warmed")
end
do
 -- The striker's confirmed break after a predicted contact: no break take anywhere.
 local f = fixture({uploaded=false, authored={"rockHit"}})
 f.impact(KIND.StageBreak, FAMILIES.Metal, "hit")
 expect(only(f.log, "authored", "rockHit") and math.abs(f.log[1].speed - 0.8) < 1e-6, "A break with no break take was silent")
 table.clear(f.log)
 f.impact(KIND.NodeBreak, FAMILIES.Crystal, "hit")
 expect(only(f.log, "authored", "rockHit"), "A depletion with no break take was silent")
end
do
 local f = fixture({noCharacter=true, authored={"PickaxeSwing"}})
 f.swing()
 expect(only(f.log, "authored", "PickaxeSwing"), "A swing without a character root was silent or doubled")
end
print("PASS", checks, "mining hit, break and swing sound routing checks")
`;
fs.mkdirSync('tmp/mining-feedback', { recursive: true });
const file = 'tmp/mining-feedback/routing-tests.luau';
fs.writeFileSync(file, body);
const result = spawnSync('tmp/class-integration/luau-cli/luau.exe', [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
