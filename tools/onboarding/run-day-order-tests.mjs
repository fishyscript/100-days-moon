import fs from 'node:fs';
import {spawnSync} from 'node:child_process';
const read=p=>fs.readFileSync(p,'utf8');
function fn(path,name){const src=read(path);const at=src.indexOf(`local function ${name}(`);if(at<0)throw Error(`Missing ${name}`);const tail=src.slice(at);return tail.slice(0,tail.search(/^end\r?$/m)+3);}
function assignedFn(path,name){const src=read(path);const at=src.indexOf(`${name} = function(`);if(at<0)throw Error(`Missing ${name}`);const tail=src.slice(at);return tail.slice(0,tail.search(/^end\r?$/m)+3);}
const rules='src/shared/Modules/DayTransitionRules.luau';
const hud='src/shared/Modules/CampHudRules.luau';
const rendererPath=process.argv.includes('--baseline-regression')?'tmp/onboarding-followup-20261010/baseline/src/client/Controllers/SurvivalHUDController.luau':'src/client/Controllers/SurvivalHUDController.luau';
// Keep the real reset/completion helpers in the extracted renderer so the disabled path is exercised too.
const rendererNames=process.argv.includes('--baseline-regression')?['runDayTransition']:['cancelDayTransition','completeOpeningDayTransition','runDayTransition'];
const rendererSource=rendererNames.map(name=>fn(rendererPath,name)).join('\n');
let source=`local durationSource=[====[${read(rules)}]====]\nlocal hudSource=[====[${read(hud)}]====]\nlocal waitSource=[====[${fn('src/server/Systems/RaidDirector.luau','waitForDayPresentation')}]====]\nlocal rendererSource=[====[${rendererSource}]====]\nlocal blockerSource=[====[${fn(rendererPath,'isFoundationPresentationBlockingDayTransition')}]====]\n`;
source+=`local openingSource=[====[${assignedFn(rendererPath,'updateOpeningPresentation')}]====]\nlocal openingRulesSource=[====[${read('src/shared/Modules/RunOpeningPresentationRules.luau')}]====]\n`;
source+=read('tools/onboarding/day-order-fixture.luau');
fs.mkdirSync('tmp/onboarding-followup-20261010',{recursive:true});
const output='tmp/onboarding-followup-20261010/day-order-tests.luau';fs.writeFileSync(output,source);
const result=spawnSync('tmp/class-integration/luau-cli/luau.exe',[output],{encoding:'utf8'});process.stdout.write(result.stdout??'');process.stderr.write(result.stderr??'');process.exit(result.status??1);
