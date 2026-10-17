import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

// Exercise the production presentation functions with a player-attribute fixture.
const ui = fs.readFileSync('src/client/Controllers/CraftingUIController.luau', 'utf8');
const mining = fs.readFileSync('src/client/Controllers/MiningPresentationController.luau', 'utf8');
function extract(source, start, end) {
  const from = source.indexOf(start);
  const to = source.indexOf(end, from + start.length);
  if (from < 0 || to < 0) throw new Error(`Missing production function: ${start}`);
  return source.slice(from, to);
}
const fixture = `--!strict
type MaterialDefinition = {id: string, displayName: string}
local attributes = {}
local LOCAL_PLAYER = {
  GetAttribute = function(_, name) return attributes[name] end,
  SetAttribute = function(_, name, value) attributes[name] = value end,
}
local localPlayer = LOCAL_PLAYER
local CONFIG = {DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX="CraftingDiscovered_", UNDISCOVERED_MATERIAL_NAME="???"}
local GameConfig = {CRAFTING=CONFIG, MAP_GENERATION={
  RESOURCES={DEFINITIONS={Coal={},Iron={},Lunacite={},Crimsonite={}}},
  DISCOVERY={PLAYER_NOTICE_ATTRIBUTE="Notice",PLAYER_NOTICE_REVISION_ATTRIBUTE="NoticeRevision",TITLE_PREFIX="FOUND "},
}}
local discoveredResourceTypes = {}
local material = {id="Lunacite", displayName="LUNACITE"}
local discoveryAttribute = CONFIG.DISCOVERED_MATERIAL_ATTRIBUTE_PREFIX .. material.id
local materialCount = 0
local getMaterialCount = function(_) return materialCount end
local renders = 0
local renderAll = function() renders += 1 end
${extract(ui, 'local function getMaterialDisplayName(', '\nlocal function ')}
${extract(mining, 'local function publishResourceDiscovery(', '\nlocal function onMiningFeedback')}
${extract(ui, '\t\tlocal function onMaterialChanged()', '\n\t\tLOCAL_PLAYER:GetAttributeChangedSignal(attributeName)')}
assert(getMaterialDisplayName(material) == "???", "undiscovered material leaked its name")
onMaterialChanged()
assert(getMaterialDisplayName(material) == "???", "zero balance revealed material")
materialCount = 2
onMaterialChanged()
assert(getMaterialDisplayName(material) == "LUNACITE", "refined stock did not reveal material")
materialCount = 0
onMaterialChanged()
assert(getMaterialDisplayName(material) == "LUNACITE", "spending forgot discovery")
assert(renders == 3, "balance changes did not refresh UI")
local rare = {id="Crimsonite",displayName="CRIMSONITE"}
assert(getMaterialDisplayName(rare) == "???", "another material's discovery leaked")
publishResourceDiscovery("Crimsonite")
assert(getMaterialDisplayName(rare) == "CRIMSONITE", "mining did not reveal material")
assert(attributes.NoticeRevision == 1, "mining discovery notice missing")
publishResourceDiscovery("Crimsonite")
assert(attributes.NoticeRevision == 1, "repeat discovery duplicated notice")
publishResourceDiscovery("Unknown")
assert(attributes.CraftingDiscovered_Unknown == nil, "invalid ore marked discovered")
print("Crafting discovery: 10 behavioral checks passed")
`;
fs.mkdirSync('tmp/expedition-integration', { recursive: true });
const file = 'tmp/expedition-integration/crafting-discovery-fixture.luau';
fs.writeFileSync(file, fixture);
const result = spawnSync(path.resolve('tmp/class-integration/luau-cli/luau.exe'), [file], { encoding: 'utf8' });
process.stdout.write(result.stdout || '');
process.stderr.write(result.stderr || '');
process.exitCode = result.status ?? 1;
