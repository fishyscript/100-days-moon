import fs from 'node:fs';
import {spawnSync} from 'node:child_process';

// Exercise the production client actions against the real upgrade catalog.
// Instance attributes, UI state and packet transport are engine doubles.
const read = file => fs.readFileSync(file, 'utf8');
const client = read('src/client/Controllers/InteractionController.luau');
const config = read('src/shared/Config/GameConfig.luau');
function section(name) {
  const start = config.indexOf(`\t${name} = {`);
  const end = config.indexOf('\n\t},', start);
  if (start < 0 || end < 0) throw Error(`Missing config ${name}`);
  return config.slice(start, end + 4);
}
function fn(name) {
  const match = client.match(new RegExp(`^(?:local )?function ${name.replaceAll('.', '\\.')}\\(`, 'm'));
  if (!match) throw Error(`Missing client function ${name}`);
  const tail = client.slice(match.index);
  return tail.slice(0, tail.search(/^end\r?$/m) + 3);
}
const names = [
  'InteractionController._getUpgradeItemType', 'InteractionController._canUseUpgradeItem',
  'isLoadoutPickup', 'InteractionController._requestUseUpgradeItem',
  'InteractionController._requestContextItem', 'InteractionController._requestContextHoveredItem',
  'InteractionController._requestContextDraggedItem', 'InteractionController._activatePrimaryInteract',
  'getPrimaryInteractPresentation', 'updateDesktopEatPrompt',
];
if (client.includes('function InteractionController._getUpgradeActionText(')) {
  names.push('InteractionController._getUpgradeActionText');
}
const source = `local configSource=[====[return {${['LOADOUT','GROUND_TOOLS','UPGRADES','OXYGEN'].map(section).join('\n')}}]====]\n`
  + `local catalogSource=[====[${read('src/shared/Modules/UpgradeCatalog.luau')}]====]\n`
  + `local clientSource=[====[${names.map(fn).join('\n')}\nreturn {controller=InteractionController,primary=getPrimaryInteractPresentation,desktop=updateDesktopEatPrompt}]====]\n`
  + read('tools/onboarding/bracelet-interaction-fixture.luau');
fs.mkdirSync('tmp/bracelet-pickup-20261010', {recursive:true});
const output = 'tmp/bracelet-pickup-20261010/bracelet-interaction-tests.luau';
fs.writeFileSync(output, source);
const result = spawnSync('tmp/class-integration/luau-cli/luau.exe', [output], {encoding:'utf8'});
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
process.exitCode = result.status ?? 1;
