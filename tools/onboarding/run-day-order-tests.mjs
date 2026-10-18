import fs from 'node:fs';
import {spawnSync} from 'node:child_process';
const read=p=>fs.readFileSync(p,'utf8');
function fn(path,name){const src=read(path);const at=src.indexOf(`local function ${name}(`);if(at<0)throw Error(`Missing ${name}`);const tail=src.slice(at);return tail.slice(0,tail.search(/^end\r?$/m)+3);}
const rules='src/shared/Modules/DayTransitionRules.luau';
const hud='src/shared/Modules/CampHudRules.luau';
// The old full-screen day transition and day panel were deleted with the old HUD;
// HUDDay (tools/hud/day-tests.luau) covers the new counter.
let source=`local durationSource=[====[${read(rules)}]====]
local hudSource=[====[${read(hud)}]====]
local waitSource=[====[${fn('src/server/Systems/RaidDirector.luau','waitForDayPresentation')}]====]
`;
source+=read('tools/onboarding/day-order-fixture.luau');
fs.mkdirSync('tmp/onboarding-followup-20261010',{recursive:true});
const output='tmp/onboarding-followup-20261010/day-order-tests.luau';fs.writeFileSync(output,source);
const result=spawnSync('tmp/class-integration/luau-cli/luau.exe',[output],{encoding:'utf8'});process.stdout.write(result.stdout??'');process.stderr.write(result.stderr??'');process.exit(result.status??1);
