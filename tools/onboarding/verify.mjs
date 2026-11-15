import fs from 'node:fs';
import {spawnSync} from 'node:child_process';
// Keep shared temporary bundle writers sequential. Each harness uses production
// Luau with explicit engine doubles; none is a substitute for Game-place Play.
const suites=[
 ['tools/onboarding/run-first-raid-actions-tests.mjs'],
 ['tools/onboarding/run-pickup-selection-tests.mjs'],
 ['tools/onboarding/run-bracelet-interaction-tests.mjs'],
 ['tools/onboarding/run-day-order-tests.mjs'],
 ['tools/onboarding/run-fuel-intake-tests.mjs'],
 ['tools/onboarding/run-equipment-tests.mjs'],
 ['tools/onboarding/run-placement-tests.mjs'],
 ['tools/onboarding/run-first-grab-tests.mjs'],
 ['tools/onboarding/run-drag-acceptance-tests.mjs'],
 ['tools/onboarding/run-terrain-clearance-tests.mjs'],
 ['tools/onboarding/run-item-protection-tests.mjs'],
 ['tools/onboarding/run-server-rules-tests.mjs'],
 ['tools/onboarding/run-server-runtime-tests.mjs'],
 ['tools/onboarding/run-survival-tests.mjs'],
 ['tools/onboarding/run-presentation-tests.mjs'],
 ['tools/onboarding/run-day-one-lessons-tests.mjs'],
 ['tools/expedition-integration/run-bracelet-onboarding-tests.mjs'],
 ['tools/expedition-integration/run-opening-coal-yield-tests.mjs'],
 ['tools/expedition-integration/run-crafting-output-tests.mjs'],
 ['tools/expedition-integration/run-crafting-lifecycle-tests.mjs'],
 ['tools/expedition-integration/run-crafting-discovery-tests.mjs'],
 ['tools/expedition-integration/run-rules-tests.mjs','OpeningRaidBalanceTests','CampConstructionRulesTests','CampPresentationTests','ShieldRestartRulesTests','OpeningCueArbiterTests','DayOneLessonRulesTests','GoalLadderRulesTests','RaidWarningRulesTests','OnboardingAnalyticsRulesTests','RaidCadenceRulesTests','BraceletOnboardingRulesTests','OpeningCoalRulesTests','CraftingStockTests','UpgradeCatalogTests','RifleBatteryCraftingTests','ExpeditionIntegrationTests','ExpeditionLootTests','POIExpansionTests','OutcropRulesTests','OutcropRewardTests','OutcropFoodTests','OutcropPlacementTests','OutcropManifestTests','POILODRulesTests'],
 ['tools/bug-reports/run-grinder-tests.mjs'],
 ['tools/bug-reports/run-fuel-tests.mjs'],
 ['tools/bug-reports/run-generator-repair-tests.mjs'],
 ['tools/bug-reports/run-crafting-tests.mjs'],
 ['tools/bug-reports/run-crafting-action-tests.mjs'],
 ['tools/bug-reports/run-crafting-touch-layer-tests.mjs'],
];
const results=[];
for(const args of suites){
 const run=spawnSync(process.execPath,args,{encoding:'utf8',maxBuffer:8*1024*1024});
 const result={suite:args.join(' '),exitCode:run.status,output:(run.stdout??'')+(run.stderr??''),error:run.error?.message};
 results.push(result); console.log(`${run.status===0?'PASS':'FAIL'} ${args[0]}\n${result.output.trim()}`);
}
fs.mkdirSync('tmp/onboarding-overhaul-20261009',{recursive:true});
fs.writeFileSync('tmp/onboarding-overhaul-20261009/verification.json',JSON.stringify({runAt:new Date().toISOString(),results},null,2));
if(results.some(x=>x.exitCode!==0))process.exitCode=1;
