import fs from 'node:fs';
import path from 'node:path';
import { spawnSync } from 'node:child_process';

const root = process.cwd();
const files = {
  RunRouteRules: 'src/shared/Modules/RunRouteRules.luau',
  RunModeRules: 'src/shared/Modules/RunModeRules.luau',
  RunSessionRouting: 'src/server-shared/RunSessionRouting.luau',
  ExpeditionClassRules: 'src/shared/Modules/ExpeditionClassRules.luau',
  ExpeditionClassState: 'src/server/Modules/ExpeditionClassState.luau',
  ClassConfig: 'src/shared/Config/ClassConfig.luau',
  ClassMenuConfig: 'src/shared/Config/ClassMenuConfig.luau',
  FoundationConfig: 'src/shared/Config/FoundationConfig.luau',
  FoundationNetwork: 'src/shared/Modules/FoundationNetwork.luau',
  ClassStockRules: 'src/shared/Modules/ClassStockRules.luau',
  FoundationDataTests: 'src/server/Tests/FoundationDataTests.luau',
  RunSettlementRulesTests: 'src/server/Tests/RunSettlementRulesTests.luau',
  ClassRules: 'src/shared/Modules/ClassRules.luau',
  TutorialRules: 'src/shared/Modules/TutorialRules.luau',
  RunSettlementRules: 'src/shared/Modules/RunSettlementRules.luau',
  ProfileMutationRules: 'src/server-shared/Data/ProfileMutationRules.luau',
  AnalyticsConfig: 'src/shared/Config/AnalyticsConfig.luau',
  ReturnWaypointConfig: 'src/shared/Config/ReturnWaypointConfig.luau',
  CoinFlowAnalytics: 'src/server-shared/Analytics/CoinFlowAnalytics.luau',
  ProfileTemplate: 'src/server-shared/Data/ProfileTemplate.luau',
  ShopConfig: 'src/shared/Config/ShopConfig.luau',
  ShopRules: 'src/shared/Modules/ShopRules.luau',
  QuestConfig: 'src/shared/Config/QuestConfig.luau',
  QuestRules: 'src/shared/Modules/QuestRules.luau',
  DailyRewardConfig: 'src/shared/Config/DailyRewardConfig.luau',
  DailyRewardRules: 'src/shared/Modules/DailyRewardRules.luau',
  UtcDay: 'src/shared/Modules/UtcDay.luau',
  PlayerDataService: 'src/server-shared/Data/PlayerDataService.luau',
};
const suite = process.argv[2] ?? 'data';
if (suite === 'all') {
  for (const mode of ['data', 'shop', 'controller', 'settings']) {
    const result = spawnSync(process.execPath, [process.argv[1], mode], { stdio: 'inherit', env: process.env });
    if (result.error) throw result.error;
    if (result.status !== 0) process.exit(result.status ?? 1);
  }
  process.exit(0);
}
if (!['data', 'shop', 'controller', 'settings'].includes(suite)) throw new Error('Unknown suite');
files.ClassShopSystem = 'src/lobby/server/Systems/ClassShopSystem.luau';
files.ClassShopController = 'src/lobby/client/Controllers/ClassShopController.luau';
files.ClassNetwork = 'src/shared/Modules/ClassNetwork.luau';
let text = `local suite = '${suite}'\nlocal sources = {}\n`;
for (const [key, file] of Object.entries(files)) {
  const source = fs.readFileSync(path.join(root, file), 'utf8');
  if (source.includes(']====]')) throw new Error('Long string delimiter collision');
  text += `sources.${key} = [====[${source}]====]\n`;
}
// RunSessionRouting needs RunModeRules, which reads the production RUN and INFINITE_MODE tables.
const gameConfigSource = fs.readFileSync(path.join(root, 'src/shared/Config/GameConfig.luau'), 'utf8');
for (const [key, name] of [['GameConfigRun', 'RUN'], ['GameConfigInfiniteMode', 'INFINITE_MODE']]) {
  const match = gameConfigSource.match(new RegExp(`\\n\\t${name} = (\\{[\\s\\S]*?\\n\\t\\}),`));
  if (!match) throw new Error(`Missing GameConfig.${name}`);
  text += `sources.${key} = [====[return ${match[1]}]====]\n`;
}
text += fs.readFileSync(path.join(root, 'tools/class-shop/profile-tests.luau'), 'utf8');
fs.mkdirSync(path.join(root, 'tmp/class-integration'), { recursive: true });
const bundle = path.join(root, 'tmp/class-integration/profile-boundary-bundle.luau');
fs.writeFileSync(bundle, text);
const result = spawnSync(process.env.LUAU_BIN || path.join(root, 'tmp/class-integration/luau-cli/luau.exe'), [bundle], { encoding: 'utf8' });
fs.writeFileSync(path.join(root, 'tmp/class-integration/profile-boundary-results.txt'), (result.stdout ?? '') + (result.stderr ?? ''));
process.stdout.write(result.stdout ?? '');
process.stderr.write(result.stderr ?? '');
if (result.error) throw result.error;
process.exit(result.status ?? 1);
