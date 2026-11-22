import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Reuse the lobby's deterministic GUI/task/Tween adapter. These are behavioral
// tests, not Roblox rendering or physical input acceptance.
const lobbyRunner = fs.readFileSync('tools/class-shop/run-controller-tests.mjs', 'utf8');
const adapterStart = lobbyRunner.indexOf('const adapter = String.raw`') + 'const adapter = String.raw`'.length;
const adapterEnd = lobbyRunner.indexOf('\n`;', adapterStart);
if (adapterStart < 24 || adapterEnd < adapterStart) throw Error('Lobby adapter markers changed');
let adapter = lobbyRunner.slice(adapterStart, adapterEnd).replace('Name=key,EnumType=name', 'Name=key,EnumType=name,Value=0');
adapter = adapter.replace('local guiKinds=', 'local offlineViewport=Vector2.new(1200,800)\nlocal guiKinds=')
  .replaceAll('return Vector2.new(1200,800)', 'return offlineViewport')
  .replaceAll('else Vector2.new(1200,800)', 'else offlineViewport');
// Rebuild the fixture from the checked-in authored snapshot, including duplicate
// templates, sizes, anchors, and constraints. Class-only panels are removed below.
const baseline = JSON.parse(fs.readFileSync('assets/ui/lobby-authored-2026-10-13/appearance-baseline.json', 'utf8'));
function luaValue(value) {
  if (typeof value === 'string') return value.startsWith('Enum.') ? value : JSON.stringify(value);
  if (typeof value === 'number' || typeof value === 'boolean') return String(value);
  if (value?.type === 'UDim2') return `UDim2.new(${value.xScale},${value.xOffset},${value.yScale},${value.yOffset})`;
  if (value?.type === 'UDim') return `UDim.new(${value.scale},${value.offset})`;
  if (value?.type === 'Vector2') return `Vector2.new(${value.x},${value.y})`;
  if (value?.type === 'Color3') return `Color3.new(${value.r},${value.g},${value.b})`;
  return null;
}
const ancestors = new Map([['StarterGui', 'playerGui']]);
let fixture = 'local authored = {}\n';
for (const [index, item] of baseline.roots.find(root => root.name === 'ClassUI').nodes.entries()) {
  const variable = `authored[${index + 1}]`;
  fixture += `${variable}=add(${ancestors.get(item.parent)},${JSON.stringify(item.class)},${JSON.stringify(item.name)})\n`;
  ancestors.set(item.path, variable);
  for (const [key, value] of Object.entries(item.properties)) {
    if (/^Absolute|^Transparency$|^Archivable$/.test(key)) continue;
    const literal = luaValue(value);
    if (literal !== null) fixture += `${variable}[${JSON.stringify(key)}]=${literal}\n`;
  }
}
fixture += `local gui=authored[1]
local classHolder=gui.ClassesF.Holder
local classList=classHolder.ItemsHolder.ScrollingFrame
local perkList=gui.PerksF.Holder.ItemsHolder.ScrollingFrame
`;
const fixtureStart = adapter.indexOf('-- Deliberately bounded hierarchy fixture');
const fixtureEnd = adapter.indexOf('local replicated=', fixtureStart);
adapter = adapter.slice(0, fixtureStart) + fixture + adapter.slice(fixtureEnd);
const files = {};
for (const entry of fs.readdirSync('src/shared/Config')) {
  if (entry.endsWith('.luau')) files[entry.slice(0, -5)] = `src/shared/Config/${entry}`;
}
for (const name of ['CraftingCatalog', 'FabricatorMenuRules', 'BraceletOnboardingRules', 'UpgradeCatalog', 'BlueprintRules', 'AnalyticsBuckets', 'HeldToolRules']) {
  files[name] = `src/shared/Modules/${name}.luau`;
}
for (const name of ['FabricatorMenuView', 'FabricatorMenuReveal', 'FabricatorMenuLayout', 'GuidanceChevron']) files[name] = `src/client/UI/${name}.luau`;
files.CraftingUIController = 'src/client/Controllers/CraftingUIController.luau';
files.FabricatorMenuViewTests = 'src/client/Tests/FabricatorMenuViewTests.luau';
let sources = 'local sources = {}\n';
for (const [name, file] of Object.entries(files)) {
  const source = fs.existsSync(file) ? fs.readFileSync(file, 'utf8') : 'return {}';
  if (source.includes(']====]')) throw Error('Bundle delimiter collision');
  sources += `sources["${name}"] = [====[${source}]====]\n`;
}
// Keep the existing fixture's named controls; the view suite supplies layout
// constraints and checks runtime rows against the actual catalog.
adapter = adapter.replace(
  'if name=="GameConfig" then local result={LOBBY_CLASSES=loadModule("ClassMenuConfig")}; cache[name]=result; return result end',
  '',
).replace(
  'local configParent={WaitForChild=function(_,name) return name end}',
  'local configParent=setmetatable({WaitForChild=function(_,name) return name end},{__index=function(_,name) return name end})',
).replace(
  'local moduleParent={ClassMenuReveal="ClassMenuReveal",Parent=moduleRoot,WaitForChild=configParent.WaitForChild}',
  'moduleRoot.UI=setmetatable(moduleRoot.UI,{__index=function(_,name) return name end}); local moduleParent=setmetatable({Parent=moduleRoot,WaitForChild=configParent.WaitForChild},{__index=function(_,name) return name end})',
).replace(
  'local replicated={Shared={Config={ClassConfig="ClassConfig",ClassMenuConfig="ClassMenuConfig",GameConfig="GameConfig"}}}',
  'local refs=setmetatable({},{__index=function(_,name) return name end}); local replicated={Shared={Config=refs,Modules=refs}}',
).replace('warn=function(...) error("Unexpected warning: "..tostring(...)) end,',
  'warn=function(...) table.insert(warnings,tostring(...)) end,');
adapter = adapter.replace('local host=getfenv(); local cache={}', `
gui.Name="FabricatorUI"
for _,name in {"CurrencyH","OddsF"} do gui[name]:Destroy() end
classHolder.RollButtons:Destroy(); classHolder.OddsB:Destroy()
local warnings={}
local host=getfenv(); local cache={}
`);
const extra = fs.existsSync('tools/fabricator-menu/adapter-extension.luau')
  ? fs.readFileSync('tools/fabricator-menu/adapter-extension.luau', 'utf8') : '';
adapter = adapter.replace('local function run(callback)', `${extra}\nlocal function run(callback)`);
const output = 'tmp/fabricator-menu';
fs.mkdirSync(output, { recursive: true });
const bundle = path.join(output, 'tests.luau');
const guidanceSource = fs.readFileSync('src/shared/UI/Foundation/TutorialGuidance.luau', 'utf8');
const guidanceStart = guidanceSource.indexOf('local function isGuiEffectivelyVisible(');
const guidanceEnd = guidanceSource.indexOf('\nlocal function findCraftedOutput(', guidanceStart);
if (guidanceStart < 0 || guidanceEnd < 0) throw Error('Guidance control markers changed');
const controllerCases = fs.readFileSync('tools/fabricator-menu/controller-cases.luau', 'utf8')
  .replace('-- GUIDANCE_CONTROLS', guidanceSource.slice(guidanceStart, guidanceEnd));
const uiSource = fs.readFileSync(files.CraftingUIController, 'utf8');
const initStart = uiSource.indexOf('local function buildMenu(');
const initEnd = uiSource.indexOf('\nreturn CraftingUIController', initStart);
if (initStart < 0 || initEnd < 0) throw Error('Crafting controller Init markers changed');
const fallbackCases = fs.readFileSync('tools/fabricator-menu/fallback-cases.luau', 'utf8')
  .replace('-- INIT_ROUTER', uiSource.slice(initStart, initEnd));
const flowSource = fs.readFileSync('src/client/Controllers/CraftingFlowController.luau', 'utf8');
const exitStart = flowSource.indexOf('local function updateExitButton()');
const exitEnd = flowSource.indexOf('\nlocal function cancelCameraTweens()', exitStart);
if (exitStart < 0 || exitEnd < 0) throw Error('Flow exit presenter markers changed');
const exitCases = fs.readFileSync('tools/fabricator-menu/flow-exit-cases.luau', 'utf8')
  .replace('-- EXIT_PRESENTER', flowSource.slice(exitStart, exitEnd));
fs.writeFileSync(bundle, `${sources}\n${adapter}
run(function()
 local report=loadModule("FabricatorMenuViewTests").Run(function() services.UserInputService.WindowFocusReleased:Fire() end)
 print("Fabricator menu PASS",report.casesTested,"checks (offline GUI/task/Tween adapter)")
end)
run(function()
${controllerCases}
end)
run(function()
${fallbackCases}
end)
run(function()
${exitCases}
end)
run(function()
${fs.readFileSync('tools/fabricator-menu/hud-cases.luau', 'utf8')}
end)
`);
const result = spawnSync(process.env.LUAU_BIN || path.resolve('tmp/class-integration/luau-cli/luau.exe'), [bundle], { encoding: 'utf8' });
fs.writeFileSync(path.join(output, 'results.txt'), `${result.stdout ?? ''}${result.stderr ?? ''}`);
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exitCode = result.status ?? 1;
