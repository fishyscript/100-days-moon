import fs from 'node:fs';
import { spawnSync } from 'node:child_process';

const source = fs.readFileSync('src/client/Controllers/InteractionController.luau', 'utf8');
const start = source.indexOf('local function startPickaxeSwing(');
const end = source.indexOf('\nlocal requestMiningSwing:', start);
if (start < 0 || end < 0) throw Error('Pickaxe swing function was not found');
const body = `
local source = [====[${source.slice(start, end)}]====]
local checks = 0
local function expect(value, message)
 checks += 1
 assert(value, message)
end
local function fixture(options)
 options = options or {}
 local marker, fallback
 local calls = {swing=0, hit=0, combat=0, disconnected=0}
 local track = {
  GetMarkerReachedSignal=function() return {Connect=function(_, callback)
   marker=callback
   return {Disconnect=function() calls.disconnected+=1 end}
  end} end,
  Play=function() end,
 }
 local env = setmetatable({
  GameConfig={MINING={ANIMATION_MARKER="Strike", ANIMATION_FADE_SECONDS=0.1, ANIMATION_PLAYBACK_SPEED=1, ANIMATION_HIT_FALLBACK_SECONDS=0.4}, MELEE={PICKAXE={SWING_COOLDOWN_SECONDS=0.9}}},
  InteractionController={_getPickaxeSwingCooldownSeconds=function() return 0.8 end},
  MiningPresentationController={PlaySwing=function() calls.swing+=1 end},
  isMiningActionAvailable=function() return options.available~=false end,
  getMiningAim=function() return if options.rock then {} else nil end,
  getAimViewportPosition=function() return nil end,
  setCurrentMiningAim=function() end,
  preparePickaxeStrike=function() return if options.combat then function() calls.combat+=1 end else nil end,
  refreshLockedMiningAim=function(aim) return if options.lostTarget then nil else aim end,
  sendMiningHit=function() calls.hit+=1 end,
  getSwingTrack=function() return if options.noTrack then nil else track end,
  nextMiningRequestSequence=function() return 1 end,
  nextPickaxeSwingAt=if options.cooldown then math.huge else -math.huge,
  swingRevision=0, warnedAnimationFallback=false,
  os={clock=function() return 0 end},
  task={delay=function(_, callback) fallback=callback end},
  warn=function() end,
 }, {__index=getfenv()})
 local chunk=assert(loadstring(source.."\\nreturn startPickaxeSwing", "PickaxeAudio"))
 setfenv(chunk, env)
 local run=chunk()
 return {run=run,calls=calls,env=env,marker=function() marker() end,fallback=function() fallback() end}
end
do
 local f=fixture({rock=true})
 expect(f.run(true), "Rock swing was rejected")
 expect(f.calls.swing==0 and f.calls.hit==0, "Swing audio played before rock contact was resolved")
 f.marker(); f.fallback()
 expect(f.calls.hit==1 and f.calls.swing==0, "Rock strike played both sounds or duplicated its hit")
end
do
 local f=fixture()
 expect(f.run(true), "Explicit miss was rejected")
 expect(f.calls.swing==1, "Miss audio did not play immediately on accepted input")
 f.marker(); f.fallback()
 expect(f.calls.swing==1 and f.calls.hit==0, "Miss did not play exactly one swing")
end
do
 local f=fixture({rock=true,lostTarget=true})
 f.run(true); f.marker(); f.fallback()
 expect(f.calls.swing==0 and f.calls.hit==0, "Lost rock target played a delayed swing sound")
end
do
 local f=fixture({rock=true,noTrack=true})
 f.run(true); f.fallback(); f.fallback()
 expect(f.calls.hit==1 and f.calls.swing==0, "Animation fallback duplicated or layered rock audio")
end
do
 local f=fixture({combat=true})
 f.run(true)
 expect(f.calls.swing==0 and f.calls.combat==0, "Alien strike played a swing sound or dealt damage before contact")
 f.marker(); f.fallback()
 expect(f.calls.swing==0 and f.calls.combat==1 and f.calls.hit==0, "Alien strike played a swing sound or lost its hit dispatch")
end
do
 local f=fixture({noTrack=true})
 f.run(true)
 expect(f.calls.swing==1, "Miss without an animation waited for the fallback")
 f.fallback(); f.fallback()
 expect(f.calls.swing==1 and f.calls.hit==0, "Miss fallback replayed swing audio")
end
do
 local f=fixture({combat=true,noTrack=true})
 f.run(true); f.fallback(); f.fallback()
 expect(f.calls.swing==0 and f.calls.combat==1, "Alien fallback played swing audio or duplicated damage")
end
do
 local f=fixture({rock=true})
 f.run(true); f.env.swingRevision+=1; f.marker(); f.fallback()
 expect(f.calls.swing==0 and f.calls.hit==0, "Cancelled animation produced a sound or hit")
end
for _, options in {{cooldown=true}, {available=false}} do
 local f=fixture(options)
 expect(not f.run(true) and f.calls.swing==0 and f.calls.hit==0, "Blocked swing produced audio")
end
do
 local f=fixture()
 expect(not f.run(false) and f.calls.swing==0, "Automatic mining played an unsolicited miss")
end
print("PASS", checks, "pickaxe contact audio checks (animation/network doubles)")
`;
fs.mkdirSync('tmp/tool-audio', { recursive: true });
const file = 'tmp/tool-audio/audio-tests.luau';
fs.writeFileSync(file, body);
const result = spawnSync('tmp/class-integration/luau-cli/luau.exe', [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
