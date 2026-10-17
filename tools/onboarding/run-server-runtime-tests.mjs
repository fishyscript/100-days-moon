import fs from 'node:fs';
import {spawnSync} from 'node:child_process';
fs.mkdirSync('tmp/onboarding-overhaul-20261009', {recursive:true});
const read=p=>fs.readFileSync(p,'utf8');
const config=read('src/shared/Config/GameConfig.luau');
function block(name){const start=config.indexOf(`\t${name} = {`);const tail=config.slice(start);return tail.slice(tail.indexOf('{'),tail.search(/^\t\},/m)+2);}
let out='local sources={}\n';
for(const [name,path] of Object.entries({Opening:'src/server/Systems/RunOpeningSystem.luau',Rules:'src/shared/Modules/RunOpeningRules.luau',Construction:'src/shared/Modules/CampConstructionRules.luau'}))out+=`sources.${name}=[====[${read(path)}]====]\n`;
out+=`sources.Config=[====[return ${block('RUN_OPENING')}]====]\n`;
out+=read('tools/onboarding/server-runtime-fixture.luau');
fs.writeFileSync('tmp/onboarding-overhaul-20261009/server-runtime-bundle.luau',out);
const r=spawnSync('tmp/class-integration/luau-cli/luau.exe',['tmp/onboarding-overhaul-20261009/server-runtime-bundle.luau'],{encoding:'utf8'});process.stdout.write(r.stdout);process.stderr.write(r.stderr);process.exit(r.status??1);
