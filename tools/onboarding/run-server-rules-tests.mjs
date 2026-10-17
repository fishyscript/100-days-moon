import fs from 'node:fs';
import {spawnSync} from 'node:child_process';
fs.mkdirSync('tmp/onboarding-overhaul-20261009', {recursive:true});
const read=p=>fs.readFileSync(p,'utf8');
const config=read('src/shared/Config/GameConfig.luau');
function block(name){const start=config.indexOf(`\t${name} = {`); const tail=config.slice(start); const end=tail.search(/^\t\},/m); return tail.slice(tail.indexOf('{'),end+2);}
const paths={RunOpeningRules:'src/shared/Modules/RunOpeningRules.luau',RunOpeningRulesTests:'src/server/Tests/RunOpeningRulesTests.luau'};
let out='local sources={}\n';
for(const [name,path] of Object.entries(paths))out+=`sources.${name}=[====[${read(path)}]====]\n`;
out+=`sources.GameConfig=[====[return {RUN_OPENING=${block('RUN_OPENING')}, OXYGEN=${block('OXYGEN')},ONBOARDING_ANALYTICS=${block('ONBOARDING_ANALYTICS')}}]====]\n`;
out+=`local host=getfenv()
local cache={}
local function load(name)
 if cache[name] then return cache[name] end
 local chunk=assert(loadstring(sources[name],name))
 setfenv(chunk,setmetatable({require=load,Color3={fromRGB=function() return {} end},Vector3={new=function() return {} end},game={GetService=function() return {Shared={Config={GameConfig="GameConfig"},Modules={RunOpeningRules="RunOpeningRules"}}} end}},{__index=host}))
 cache[name]=chunk()
 return cache[name]
end
load("RunOpeningRulesTests").Run()
`;
fs.writeFileSync('tmp/onboarding-overhaul-20261009/server-rules-bundle.luau',out);
const r=spawnSync('tmp/class-integration/luau-cli/luau.exe',['tmp/onboarding-overhaul-20261009/server-rules-bundle.luau'],{encoding:'utf8'});process.stdout.write(r.stdout);process.stderr.write(r.stderr);process.exit(r.status??1);
