import fs from 'node:fs';
import { spawnSync } from 'node:child_process';

const source = fs.readFileSync(process.argv[2] || 'src/client/Controllers/VitalsHUDController.luau', 'utf8');
const config = fs.readFileSync('src/shared/Config/GameConfig.luau', 'utf8');
const oxygenStart = config.indexOf('\tOXYGEN = {');
const oxygenEnd = config.indexOf('\n\t},', oxygenStart);
const oxygen = config.slice(oxygenStart + '\tOXYGEN = '.length, oxygenEnd + '\n\t}'.length);
function extract(name) {
  const start = source.indexOf(`local function ${name}(`);
  if (start < 0) return '';
  const tail = source.slice(start);
  const end = tail.search(/^end\r?$/m);
  if (end < 0) throw Error(`Missing end of ${name}`);
  return tail.slice(0, end + 3);
}
const functions = ['applyMeterRatio', 'setMeterRatio', 'finishMeterTween', 'stepMeterTween', 'shouldAnimateMeters', 'updateOxygenText', 'updateOxygenMeter', 'updateOxygen'].map(extract).join('\n');
const body = `
-- Real HUD update/tween functions; rendering and replicated attributes are doubles.
local checks=0
local function expect(value,message) checks+=1; assert(value,message) end
local GameConfig={OXYGEN=${oxygen}, RUN={CINEMATIC_ACTIVE_ATTRIBUTE_NAME="Cinematic"},RUN_OPENING={ATTRIBUTES={PHASE="Phase"},PHASES={NORMAL_RUN="NormalRun"}}}
local VISOR_HUD={VITALS_METER_TWEEN_SECONDS=0.2}
local METER_RATIO_EPSILON=0.0001
local Enum={EasingStyle={Quad="Quad",Linear="Linear"},EasingDirection={Out="Out"}}
local TweenService={GetValue=function(_,t,style) return if style=="Linear" then t else 1-(1-t)^2 end}
local Color3={new=function()return "white"end}
local LUNAR_STYLE={WARNING="red",ICE="white",CYAN="cyan",TRACK="track"}
local OXYGEN_WARNING_CONFIG={DEPLETED_TEXT="EMPTY",LOW_TEXT="LOW"}
local RunOpeningPresentationRules={ShouldShowOperationalHud=function()return false end}
local attrs={Oxygen=0,MaxOxygen=45,IsInsideShield=false,RunParticipant=true,IsAlive=true}
local world={RunState="Active",Phase="NormalRun",Cinematic=false}
local localPlayer={GetAttribute=function(_,key)return attrs[key]end}
local workspace={GetAttribute=function(_,key)return world[key]end}
local function numberAttribute(key,fallback)return attrs[key] or fallback end
local function updateOxygenPulse()end
local function setOxygenWarningSoundPlaying()end
local oxygenMeter={radialFill={},leftFill={},rightFill={},leftMask={},rightMask={},displayedRatio=1,startRatio=1,targetRatio=1,elapsed=0,duration=0.2,easingStyle="Quad",tweening=false}
local oxygenValue,oxygenCaption,oxygenIcon,oxygenTrack={},{},{},{}
local oxygenRecoveryMaximum,oxygenDisplayedValue,oxygenDisplayedMaximum
local oxygenWarningActive,oxygenPulseElapsed=false,0
${functions}
updateOxygen(false)
attrs.IsInsideShield=true
updateOxygen()
expect(oxygenMeter.targetRatio==1 and oxygenMeter.tweening,"Recovery must start one tween to full")
expect(math.abs(oxygenMeter.duration-3)<0.00001,"Starter tank should recover from empty in three seconds")
stepMeterTween(oxygenMeter,0.125)
local quarterStep=oxygenMeter.displayedRatio
stepMeterTween(oxygenMeter,0.125)
expect(math.abs(oxygenMeter.displayedRatio-quarterStep*2)<0.00001,"Recovery eased into individual steps instead of moving continuously")
local originalStart=oxygenMeter.startRatio
for sample=1,11 do
 attrs.Oxygen=sample*0.25*attrs.MaxOxygen/3
 local elapsed=oxygenMeter.elapsed
 updateOxygen()
 expect(oxygenMeter.elapsed==elapsed and oxygenMeter.startRatio==originalStart,"Server snapshot restarted the recovery tween")
 stepMeterTween(oxygenMeter,0.25)
end
expect(oxygenMeter.displayedRatio==1 and not oxygenMeter.tweening,"Continuous recovery failed to finish at full")
attrs.Oxygen=45
updateOxygen()
expect(oxygenValue.Text=="45/45","Recovery number did not follow the filled meter")

attrs.IsInsideShield=false;attrs.Oxygen=15;updateOxygen(false)
attrs.IsInsideShield=true;updateOxygen();stepMeterTween(oxygenMeter,0.5)
expect(math.abs(oxygenMeter.displayedRatio-0.5)<0.00001,"Partial refill used a full-tank duration")
attrs.IsInsideShield=false;attrs.Oxygen=22.5;updateOxygen()
expect(oxygenMeter.targetRatio==0.5,"Leaving the shield did not interrupt refill")
stepMeterTween(oxygenMeter,1)
expect(oxygenMeter.displayedRatio==0.5,"Oxygen kept refilling outside the shield")

attrs.IsInsideShield=true;updateOxygen()
attrs.MaxOxygen=90;updateOxygen()
expect(math.abs(oxygenMeter.displayedRatio-0.25)<0.00001,"Tank upgrade changed current oxygen")
expect(math.abs(oxygenMeter.duration-2.25)<0.00001,"Tank upgrade did not recalculate remaining refill duration")
attrs.ReducedHudMotion=true;attrs.Oxygen=30;updateOxygen()
expect(not oxygenMeter.tweening and oxygenMeter.displayedRatio==30/90,"Reduced motion jumped ahead to full")
attrs.ReducedHudMotion=false;updateOxygen()
world.Cinematic=true;updateOxygen()
expect(oxygenMeter.targetRatio==30/90,"Cinematic pause did not cancel predicted recovery")
world.Cinematic=false;world.Phase="RestoreGenerator";updateOxygen()
expect(oxygenMeter.targetRatio==30/90,"Refueling lesson started shield recovery")
world.Phase="NormalRun";attrs.IsAlive=false;updateOxygen()
expect(oxygenMeter.targetRatio==30/90,"Dead participant kept refilling")
attrs.IsAlive=true
for _,maximum in {45,90,165,300} do
 attrs.IsInsideShield=false;attrs.Oxygen=0;attrs.MaxOxygen=maximum;updateOxygen(false)
 attrs.IsInsideShield=true;updateOxygen()
 expect(math.abs(oxygenMeter.duration-3)<0.00001,"Full refill duration changed with tank capacity")
 stepMeterTween(oxygenMeter,1.5)
 expect(math.abs(oxygenMeter.displayedRatio-0.5)<0.00001,"Tank must visually be half full at 1.5 seconds")
 stepMeterTween(oxygenMeter,1.5)
 expect(oxygenMeter.displayedRatio==1 and not oxygenMeter.tweening,"Tank failed to visually refill in three seconds")
end
print("PASS",checks,"oxygen refill presentation checks")
`;
fs.mkdirSync('tmp/oxygen-refill', { recursive: true });
const file = 'tmp/oxygen-refill/tests.luau';
fs.writeFileSync(file, body);
const result = spawnSync('tmp/class-integration/luau-cli/luau.exe', [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
