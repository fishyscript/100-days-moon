import fs from 'node:fs';
import {spawnSync} from 'node:child_process';
fs.mkdirSync('tmp/onboarding-overhaul-20261009', {recursive:true});
const read=p=>fs.readFileSync(p,'utf8');
function fn(path,name){const src=read(path);const a=src.indexOf(`function ${name}(`);if(a<0)throw Error(name);const start=src.slice(a-6,a)==='local '?a-6:a;const tail=src.slice(start);return tail.slice(0,tail.search(/^end\r?$/m)+3);}
const config=read('src/shared/Config/GameConfig.luau');
function block(name){const start=config.indexOf(`\t${name} = {`);const tail=config.slice(start);return tail.slice(tail.indexOf('{'),tail.search(/^\t\},/m)+2);}
let out='local extracted={}\n';
const vitalsPath='src/client/Controllers/VitalsHUDController.luau';
const hudConfig=read('src/shared/Config/HUDConfig.luau');
const crewConfig=hudConfig.match(/\tCREWMATES = (table\.freeze\(\{[\s\S]*?\n\t\}\)),/);
if(!crewConfig)throw Error('HUDConfig.CREWMATES');
out+=`extracted.oxygenHud=[====[${fn(vitalsPath,'updateOxygen')}]====]\n`;
out+=`extracted.oxygenHint=[====[${read(vitalsPath).includes('function updateOxygenUpgradeHint(') ? fn(vitalsPath,'updateOxygenUpgradeHint') : ''}]====]\n`;
out+=`extracted.operationalHud=[====[${fn('src/shared/Modules/RunOpeningPresentationRules.luau','RunOpeningPresentationRules.ShouldShowOperationalHud')}]====]\n`;
out+=`extracted.normalizeOpeningPhase=[====[${fn('src/shared/Modules/RunOpeningPresentationRules.luau','RunOpeningPresentationRules.NormalizePhase')}]====]\n`;
for(const [name,path,fname] of [
 ['missing','src/server/Systems/PlayerLifeSystem.luau','handleMissingCharacter'],
 ['death','src/server/Systems/PlayerLifeSystem.luau','handleDeath'],
 ['classHealth','src/server/Systems/ClassSystem.luau','trackHealth'],
 ['oxygen','src/server/Systems/Oxygen.luau','updatePlayer'],
 ['airZoneSet','src/server/Systems/Oxygen.luau','Oxygen.SetAirZone'],
 ['airZoneClear','src/server/Systems/Oxygen.luau','clearAirZones'],
 ['protection','src/server/Systems/RunState.luau','RunState.CanPlayerTakeDamage'],
 ['melee','src/server/Systems/EnemySystem.luau','canHitPlayer'],
 ['projectile','src/server/Systems/EnemyProjectileSystem.luau','damageHitPlayer'],
 ['suffocation','src/server/Systems/PlayerLifeSystem.luau','PlayerLifeSystem.ApplyOxygenDamage'],
 ['day','src/server/Systems/DayCycle.luau','DayCycle.CompleteOpening'],
 ['cadence','src/server/Modules/RaidCadenceRules.luau','RaidCadenceRules.RecordDayAdvance']])out+=`extracted.${name}=[====[${name==='death' ? `local CrewConfig=${crewConfig[1]}\n` : ''}${fn(path,fname)}]====]\n`;
out+=`local openingConfigSource=[====[return ${block('RUN_OPENING')}]====]\nlocal oxygenConfigSource=[====[return ${block('OXYGEN')}]====]\nlocal rulesSource=[====[${read('src/shared/Modules/RunOpeningRules.luau')}]====]\nlocal raidScheduleSource=[====[${read('src/shared/Modules/RaidScheduleRules.luau')}]====]\nlocal airZoneRulesSource=[====[${read('src/shared/Modules/AirZoneRules.luau')}]====]\n`;
out+=read('tools/onboarding/survival-runtime-fixture.luau');
fs.writeFileSync('tmp/onboarding-overhaul-20261009/survival-runtime-bundle.luau',out);
const r=spawnSync('tmp/class-integration/luau-cli/luau.exe',['tmp/onboarding-overhaul-20261009/survival-runtime-bundle.luau'],{encoding:'utf8'});process.stdout.write(r.stdout);process.stderr.write(r.stderr);process.exit(r.status??1);
