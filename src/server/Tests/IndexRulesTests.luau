--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local ResourceCatalog = require(ReplicatedStorage.Shared.Config.ResourceCatalog)
local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)
local ItemDisplayName = require(ReplicatedStorage.Shared.Modules.ItemDisplayName)
local ProfileMutationRules = require(ServerScriptService.ServerShared.Data.ProfileMutationRules)

export type TestReport = {
	casesTested: number,
}

local IndexRulesTests = {}

local casesTested = 0

local function expect(condition: boolean, label: string)
	casesTested += 1
	if not condition then
		error(`[IndexRulesTests] {label}`, 2)
	end
end

local function expectEqual(actual: any, expected: any, label: string)
	casesTested += 1
	if actual ~= expected then
		error(`[IndexRulesTests] {label}: expected {tostring(expected)}, got {tostring(actual)}`, 2)
	end
end

local function testCatalog()
	local tabEntries: { [string]: { IndexConfig.EntryDefinition } } = IndexConfig.ENTRIES :: any
	local seen: { [string]: number } = {}
	local total = 0
	local validKinds = { Ore = true, Food = true, Item = true, Alien = true, Tape = true }
	for _, tabId in IndexConfig.TABS do
		for _, definition in tabEntries[tabId] do
			seen[definition.id] = (seen[definition.id] or 0) + 1
			total += 1
			expect(validKinds[definition.kind] == true, `{definition.id} has a known kind`)
		end
	end
	local probeOn = GameConfig.CRASHED_PROBE.ENABLED
	-- The Burrower's entry appears with its ambush (BurrowerConfig.ENABLED).
	local burrowerOn = GameConfig.BURROWER.ENABLED
	-- The phase-2 sites add two tapes (ExplorationPhase2Config.SITES_ENABLED).
	local phase2Tapes = if GameConfig.EXPLORATION_PHASE_2.SITES_ENABLED then 2 else 0
	expectEqual(total, (if probeOn then 46 else 45) + (if burrowerOn then 1 else 0) + phase2Tapes, "catalog size")
	expectEqual(#IndexConfig.TABS, 4, "tab count")
	expectEqual(#tabEntries.Ores, 9, "ore count")
	expectEqual(#tabEntries.Items, 24, "item count")
	-- Sword, Rifle, Brute, Sapper, and the Burrower once switched on (docs/specs/exploration-phase-2.md).
	expectEqual(#tabEntries.Aliens, if burrowerOn then 5 else 4, "alien count")
	-- One per Data Tape (TapeCatalog); TapeRulesTests covers their text and rules.
	expectEqual(#tabEntries.Tapes, (if probeOn then 9 else 8) + phase2Tapes, "tape count")
	for entryId, count in seen do
		expectEqual(count, 1, `{entryId} appears once`)
	end

	for _, oreId in ResourceCatalog.ORDER do
		expectEqual(IndexRules.GetKind(oreId), "Ore", `{oreId} is an ore entry`)
	end
	local consumables: { [string]: any } = GameConfig.CONSUMABLES :: any
	for itemType in consumables do
		expectEqual(IndexRules.GetKind(itemType), "Food", `{itemType} is a food entry`)
	end
	for _, recipe in GameConfig.CRAFTING.RECIPES :: any do
		expectEqual(IndexRules.GetKind(recipe.outputItemType), "Item", `{recipe.outputItemType} is an item entry`)
	end
	expectEqual(IndexRules.GetKind("Pickaxe"), "Item", "starting pickaxe is an item entry")
	for _, enemyType in GameConfig.ENEMIES.TYPES do
		if enemyType == GameConfig.BURROWER.ENEMY_TYPE and not burrowerOn then
			expect(not IndexRules.IsEntry(enemyType), "the Burrower has no entry until it is switched on")
			continue
		end
		expectEqual(IndexRules.GetKind(enemyType), "Alien", `{enemyType} is an alien entry`)
	end
	expect(not IndexRules.IsEntry("EmergencyFuelCell"), "unspawned emergency fuel cell is left out")
	expectEqual(
		IndexConfig.ENCOUNTER_RADIUS_STUDS,
		GameConfig.ENEMIES.HEALTH_BAR.MAX_DISTANCE_STUDS,
		"encounter radius matches the health bar range"
	)
	expect(IndexConfig.SAVE_THROTTLE_SECONDS >= 6, "forced saves stay above the DataStore key limit")
end

local function testResolveEntryId()
	local resolve = IndexRules.ResolveEntryId
	expectEqual(resolve("Coal_Fragment"), "Coal", "coal fragment")
	expectEqual(resolve("Coal_Chunk"), "Coal", "coal chunk")
	expectEqual(resolve("Rosalite_Chunk"), "Rosalite", "rosalite chunk uses the gameplay name")
	expectEqual(resolve("Crimsonite_Fragment"), "Crimsonite", "crimsonite fragment")
	expectEqual(resolve("Lunar_MRE"), "Lunar_MRE", "food with an underscore maps to itself")
	expectEqual(resolve("RationBar"), "RationBar", "food")
	expectEqual(resolve("LunarTechPickaxeT3"), "LunarTechPickaxeT3", "gear")
	expectEqual(resolve("Pickaxe"), "Pickaxe", "starting pickaxe")
	expectEqual(resolve("Battery"), "Battery", "battery")
	expectEqual(resolve("Coal"), nil, "ore ids are not pickups")
	expectEqual(resolve("SwordAlien"), nil, "alien ids never come from items")
	expectEqual(resolve("EmergencyFuelCell"), nil, "emergency fuel cell")
	expectEqual(resolve("EnemyCorpse"), nil, "corpse")
	expectEqual(resolve("Astronaut"), nil, "astronaut")
	expectEqual(resolve("Unknown_Chunk"), nil, "unknown chunk")
	expectEqual(resolve(""), nil, "empty id")
	expectEqual(resolve(nil), nil, "nil id")
	expectEqual(resolve(42), nil, "number id")
end

local function testRangeLevels()
	local expected: { [string]: number } = {
		Coal = 1,
		Iron = 1,
		Silver = 2,
		-- One Rosalite Fragment waits in the Crashed Probe's level-1 cache; deposits start at 2.
		Rosalite = if GameConfig.CRASHED_PROBE.ENABLED then 1 else 2,
		Bismuth = 3,
		Veridite = 3,
		-- The Lava Tube (level 3, sites flag) holds an Expedition cache, but its Gold Chunk draw waits
		-- for level 4 (minimumLevel), where Gold deposits start.
		Gold = 4,
		Lunacite = 4,
		-- The Alien Nest (level 4, sites flag) pays a Crimson cache, whose rolls include Crimsonite.
		Crimsonite = if GameConfig.EXPLORATION_PHASE_2.SITES_ENABLED then 4 else 5,
		RationBar = 1,
		DriedFruitPouch = 1,
		ProteinTin = 1,
		NutrientPasteTube = 1,
		CrackerPack = 1,
		ExpeditionMealTray = 1,
		-- The same Expedition cache's draws: the MRE is gated to level 4 too.
		Lunar_MRE = 4,
		Pickaxe = 1,
		LunarTechPickaxeT2 = 2,
		LunarTechPickaxeT3 = 3,
		LunarTechPickaxeT4 = 5,
		LunarBraceletT1 = 1,
		LunarBraceletT2 = 2,
		LunarBraceletT3 = 4,
		SpaceKnife = 1,
		EnergyRifle = 2,
		OxygenCapacityUpgradeT1 = 1,
		OxygenCapacityUpgradeT2 = 3,
		OxygenCapacityUpgradeT3 = 4,
		-- The Crashed Probe's level-1 cache draws from the field pool, which holds a Battery.
		Battery = if GameConfig.CRASHED_PROBE.ENABLED then 1 else 2,
	}
	for entryId, level in expected do
		expectEqual(IndexRules.GetRangeLevel(entryId), level, `{entryId} range level`)
	end
	expectEqual(IndexRules.GetRangeLevel("SwordAlien"), nil, "aliens have no range level")

	expectEqual(IndexRules.GetSourceText("SpaceKnife"), "Crafted at the fabricator", "knife source")
	-- Caches are listed by level, then name. With the sites flag the Nest's Crimson cache is level 4
	-- and the Lava Tube's Expedition cache level 3, so Expedition still comes before Crimson.
	expectEqual(
		IndexRules.GetSourceText("Battery"),
		"Crafted at the fabricator · Found in Field Caches, Expedition Caches and Crimson Caches",
		"battery source"
	)
	expectEqual(
		IndexRules.GetSourceText("RationBar"),
		"Found in Buried Supplies, Field Caches and expedition sites · Packed in every class kit",
		"ration bar source"
	)
	local classes: any = GameConfig.CLASSES
	for _, classId in classes.ORDER do
		expect(
			table.find(classes.DEFINITIONS[classId].startingItems, "RationBar") ~= nil,
			`{classId} kit carries the ration bar the source line promises`
		)
	end
	expectEqual(
		IndexRules.GetSourceText("Lunar_MRE"),
		"Found in Expedition Caches and Crimson Caches",
		"lunar MRE source"
	)
	expectEqual(IndexRules.GetSourceText("Pickaxe"), "Issued to every crew member at landing", "pickaxe source")
	expectEqual(IndexRules.GetSourceText("Coal"), "", "ores have no source line")

	local function appearance(entryId: string): string
		local raidDay, siteLevel = IndexRules.GetAlienAppearance(entryId)
		return `{tostring(raidDay)}/{tostring(siteLevel)}`
	end
	expectEqual(appearance("SwordAlien"), "2/2", "sword alien appearance")
	expectEqual(appearance("RifleAlien"), "20/4", "rifle alien appearance")
	expectEqual(appearance("BruteAlien"), "35/5", "brute alien appearance")
	expectEqual(appearance("SapperAlien"), "25/nil", "sapper alien appearance")
end

local function testDescribe()
	local locked = IndexRules.Describe("Coal", 0)
	expect(locked ~= nil, "locked view exists")
	if locked ~= nil then
		expectEqual(locked.name, "???", "locked name")
		expectEqual(locked.bodyText, "", "locked body")
		expectEqual(locked.rangeText, "", "locked range")
		expectEqual(locked.tab, "Ores", "locked tab")
	end
	expectEqual(IndexRules.Describe("Unknown", 1), nil, "unknown entry")

	local coal = IndexRules.Describe("Coal", 1) :: IndexRules.EntryView
	expectEqual(coal.name, "COAL", "coal name")
	expectEqual(coal.typeText, "ORE · METAL", "coal type")
	expectEqual(coal.rangeText, "Comes into range at Shield Level 1", "coal range")
	expectEqual(
		coal.bodyText,
		"Look for dark meteorite fields and low regolith basins.\nFuels the shield generator.\nUsed to craft: Lunar Bracelet T1, Energy Rifle, Lunar Tech Pickaxe T2, Oxygen Capacity T1, Lunar Bracelet T2, Lunar Tech Pickaxe T3, Oxygen Capacity T2, Rifle Battery and Repair Hammer",
		"coal body"
	)
	local rosalite = IndexRules.Describe("Rosalite", 1) :: IndexRules.EntryView
	expectEqual(rosalite.typeText, "ORE · CRYSTAL", "rosalite type")
	-- Rosalite fuels nothing; since 2026-11-17 it pays for the Flare.
	expectEqual(
		rosalite.bodyText,
		(ResourceCatalog.DEFINITIONS :: any).Rosalite.discoveryHint .. "\nUsed to craft: Flare",
		"rosalite body is the hint and its recipe"
	)
	local crimsonite = IndexRules.Describe("Crimsonite", 1) :: IndexRules.EntryView
	expect(
		string.find(crimsonite.bodyText, "Used to craft: Lunar Tech Pickaxe T4", 1, true) ~= nil,
		"crimsonite crafts"
	)
	expect(string.find(crimsonite.bodyText, "Fuels", 1, true) == nil, "crimsonite does not fuel")

	local ration = IndexRules.Describe("RationBar", 1) :: IndexRules.EntryView
	expectEqual(ration.name, "RATION BAR", "food name")
	expectEqual(ration.typeText, "FOOD", "food type")
	expect(string.find(ration.bodyText, "RESTORES", 1, true) ~= nil, "food body adds the hunger line")
	local mre = IndexRules.Describe("Lunar_MRE", 1) :: IndexRules.EntryView
	expectEqual(mre.name, "LUNAR MRE", "underscore food name")

	local pickaxe = IndexRules.Describe("Pickaxe", 1) :: IndexRules.EntryView
	expectEqual(pickaxe.name, "PICKAXE", "pickaxe name")
	expectEqual(pickaxe.typeText, "MINING TOOL", "pickaxe type")
	expectEqual(pickaxe.bodyText, "The standard-issue mining pickaxe every crew member lands with.", "pickaxe body")
	local oxygen = IndexRules.Describe("OxygenCapacityUpgradeT1", 1) :: IndexRules.EntryView
	expectEqual(oxygen.name, "OXYGEN CAPACITY T1", "recipe display name")
	expectEqual(oxygen.typeText, "OXYGEN UPGRADE", "recipe display type")
	expectEqual(
		oxygen.bodyText,
		GameConfig.WORLD_ITEMS.INFO.DESCRIPTIONS.OxygenCapacityUpgradeT1,
		"oxygen body keeps the full description"
	)
	local battery = IndexRules.Describe("Battery", 1) :: IndexRules.EntryView
	expectEqual(battery.name, "RIFLE BATTERY", "battery name")
	expectEqual(battery.counterText, "", "items have no counter")

	local sword = IndexRules.Describe("SwordAlien", 1) :: IndexRules.EntryView
	expectEqual(sword.name, "SWORD ALIEN", "alien name")
	expectEqual(sword.typeText, "ALIEN", "alien type")
	expectEqual(sword.rangeText, "Raids from day 2 · sites from Shield Level 2", "alien where")
	expectEqual(sword.sourceText, "Health 75 · Melee", "alien stats")
	expectEqual(sword.counterText, IndexConfig.COPY.COUNTER_LOCKED, "counter hidden before Defeated")
	local defeatedSword = IndexRules.Describe("SwordAlien", 2) :: IndexRules.EntryView
	expectEqual(defeatedSword.counterText, IndexConfig.ENTRIES.Aliens[1].counter, "counter shown at Defeated")
	local rifle = IndexRules.Describe("RifleAlien", 1) :: IndexRules.EntryView
	expectEqual(rifle.sourceText, "Health 75 · Ranged", "projectile aliens read as ranged")
	local brute = IndexRules.Describe("BruteAlien", 1) :: IndexRules.EntryView
	expectEqual(brute.sourceText, "Health 150 · Melee", "brute stats")
	expectEqual(brute.rangeText, "Raids from day 35 · sites from Shield Level 5", "brute where")
	local sapper = IndexRules.Describe("SapperAlien", 1) :: IndexRules.EntryView
	expectEqual(sapper.sourceText, "Health 40 · Drains fuel", "a fuel-draining alien reads as that, not melee")
	expectEqual(sapper.rangeText, "Raids from day 25", "sapper where")

	expectEqual(IndexRules.GetNoticeName("SwordAlien"), "Sword Alien", "notice name is title case")
	expectEqual(IndexRules.GetNoticeName("Coal"), "Coal", "ore notice name")
	expectEqual(IndexRules.GetNoticeName("Rosalite"), "Rosalite", "ore notice name matches the discovery key")
	expectEqual(IndexRules.GetNoticeName("Lunar_MRE"), "Lunar MRE", "notice name keeps the acronym")
	expectEqual(IndexRules.GetNoticeName("OxygenCapacityUpgradeT1"), "Oxygen Capacity T1", "notice name keeps tiers")
	expectEqual(ItemDisplayName.Humanize("NutrientPasteTube"), "NUTRIENT PASTE TUBE", "humanize camel case")
	expectEqual(ItemDisplayName.Humanize("Lunar_MRE"), "LUNAR MRE", "humanize underscores and acronyms")
end

local function testStages()
	local index = IndexRules.CreateEmpty()
	expectEqual(IndexRules.ApplyDiscovery(index, "Coal", 1, "run-a"), "New", "first discovery")
	local coal = index.Entries.Coal
	expect(coal ~= nil and coal.New == true and coal.RunId == "run-a" and coal.Stage == 1, "first discovery fields")
	expectEqual(IndexRules.ApplyDiscovery(index, "Coal", 1, "run-b"), nil, "repeat discovery")
	expectEqual(index.Entries.Coal.RunId, "run-a", "repeat keeps the run")
	expectEqual(IndexRules.ApplyDiscovery(index, "Coal", 2, "run-b"), nil, "ores have no Defeated stage")

	expectEqual(IndexRules.ApplyDiscovery(index, "SwordAlien", 1, "run-a"), "New", "alien encountered")
	expect(IndexRules.MarkSeen(index, "SwordAlien"), "mark seen")
	expect(not IndexRules.MarkSeen(index, "SwordAlien"), "mark seen twice")
	expectEqual(IndexRules.ApplyDiscovery(index, "SwordAlien", 2, "run-b"), "Upgraded", "alien defeated")
	local sword = index.Entries.SwordAlien
	expect(sword.Stage == 2 and sword.New == true and sword.RunId == "run-b", "upgrade sets New and the run")
	expectEqual(IndexRules.ApplyDiscovery(index, "SwordAlien", 1, "run-c"), nil, "no downgrade")
	expectEqual(index.Entries.SwordAlien.Stage, 2, "stage kept after a lower discovery")
	expectEqual(IndexRules.ApplyDiscovery(index, "BruteAlien", 2, "run-c"), "New", "straight to Defeated is new")

	expectEqual(IndexRules.ApplyDiscovery(index, "Iron", 0, "run-a"), nil, "stage 0")
	expectEqual(IndexRules.ApplyDiscovery(index, "Iron", 3, "run-a"), nil, "stage 3")
	expectEqual(IndexRules.ApplyDiscovery(index, "Iron", 1.5, "run-a"), nil, "fractional stage")
	expectEqual(IndexRules.ApplyDiscovery(index, "Iron", 0 / 0, "run-a"), nil, "NaN stage")
	expectEqual(IndexRules.ApplyDiscovery(index, "Unknown", 1, "run-a"), nil, "unknown id")
	expectEqual(IndexRules.ApplyDiscovery(index, "Iron", 1, string.rep("x", 97)), "New", "long run id")
	expectEqual(index.Entries.Iron.RunId, nil, "long run id is dropped")
	local boundaryRunId = string.rep("r", IndexConfig.MAX_RUN_ID_LENGTH)
	expectEqual(IndexRules.ApplyDiscovery(index, "Silver", 1, boundaryRunId), "New", "run id at the bound")
	expectEqual(index.Entries.Silver.RunId, boundaryRunId, "run id at the bound is kept")
	expect(not IndexRules.MarkSeen(index, "Gold"), "mark seen on a missing entry")
	expect(not IndexRules.MarkSeen(index, "Unknown"), "mark seen on an unknown id")
end

local function testNormalize()
	local function empty(data: IndexRules.IndexData): boolean
		return data.Revision == 0 and next(data.Entries) == nil
	end
	expect(empty(IndexRules.Normalize(nil)), "nil")
	expect(empty(IndexRules.Normalize("index")), "string")
	expect(empty(IndexRules.Normalize(5)), "number")
	expect(empty(IndexRules.Normalize({ Revision = 0 / 0 })), "NaN revision")
	expect(empty(IndexRules.Normalize({ Revision = -1 })), "negative revision")
	expect(empty(IndexRules.Normalize({ Revision = 1.5 })), "fractional revision")
	expect(empty(IndexRules.Normalize({ Revision = math.huge })), "infinite revision")
	expect(empty(IndexRules.Normalize({ Revision = 2 ^ 53 })), "revision past the bound")
	expectEqual(
		IndexRules.Normalize({ Revision = IndexConfig.MAX_REVISION }).Revision,
		IndexConfig.MAX_REVISION,
		"revision at the bound"
	)
	expect(empty(IndexRules.Normalize({ Revision = "7" })), "string revision")
	expectEqual(IndexRules.Normalize({ Revision = 7, Entries = "bad" }).Revision, 7, "valid revision kept")

	local longId = string.rep("y", IndexConfig.MAX_ENTRY_ID_LENGTH + 1)
	local raw: { [any]: any } = {
		Coal = { Stage = 2, New = true, RunId = "run-a" },
		Iron = { Stage = "1", New = true },
		Silver = { Stage = 3 },
		Gold = { Stage = 0 / 0 },
		Bismuth = "entry",
		SwordAlien = { Stage = 2, New = "yes", RunId = 42 },
		RifleAlien = { Stage = 1, New = false, RunId = string.rep("z", 200) },
		RemovedThing = { Stage = 2, New = true, RunId = "run-a" },
		[longId] = { Stage = 1 },
		[3] = { Stage = 1 },
	}
	local data = IndexRules.Normalize({ Revision = 4, Entries = raw })
	expectEqual(data.Revision, 4, "revision kept")
	expectEqual(data.Entries.Coal.Stage, 1, "known non-alien stage 2 lowers to 1")
	expect(data.Entries.Coal.New == true and data.Entries.Coal.RunId == "run-a", "valid fields kept")
	expectEqual(data.Entries.Iron, nil, "string stage dropped")
	expectEqual(data.Entries.Silver, nil, "stage 3 dropped")
	expectEqual(data.Entries.Gold, nil, "NaN stage dropped")
	expectEqual(data.Entries.Bismuth, nil, "non-table entry dropped")
	expectEqual(data.Entries.SwordAlien.Stage, 2, "alien Defeated kept")
	expectEqual(data.Entries.SwordAlien.New, false, "non-boolean New becomes false")
	expectEqual(data.Entries.SwordAlien.RunId, nil, "number run id dropped")
	expectEqual(data.Entries.RifleAlien.RunId, nil, "oversized run id dropped")
	expectEqual(data.Entries.RemovedThing.Stage, 2, "unknown ids keep their stage")
	expectEqual((data.Entries :: any)[longId], nil, "oversized id dropped")
	expectEqual((data.Entries :: any)[3], nil, "numeric key dropped")
end

local function testCounts()
	local index = IndexRules.Normalize({
		Revision = 3,
		Entries = {
			Coal = { Stage = 1, New = true, RunId = "run-a" },
			Iron = { Stage = 1, New = false, RunId = "run-a" },
			RationBar = { Stage = 1, New = true, RunId = "run-b" },
			SwordAlien = { Stage = 2, New = true, RunId = "run-a" },
			RemovedThing = { Stage = 1, New = true, RunId = "run-a" },
		},
	})
	expectEqual(IndexRules.CountForRun(index, "run-a"), 3, "count for run ignores unknown ids")
	expectEqual(IndexRules.CountForRun(index, "run-b"), 1, "count for another run")
	expectEqual(IndexRules.CountForRun(index, nil), 0, "nil run id")
	expectEqual(IndexRules.CountForRun(index, ""), 0, "empty run id")
	expectEqual(IndexRules.CountNew(index), 3, "new count ignores unknown ids")

	local function progress(tabId: string): string
		local found, total = IndexRules.GetProgress(index, tabId)
		return `{found}/{total}`
	end
	expectEqual(progress("Ores"), "2/9", "ore progress")
	expectEqual(progress("Items"), "1/24", "item progress")
	expectEqual(progress("Aliens"), if GameConfig.BURROWER.ENABLED then "1/5" else "1/4", "alien progress")
	expectEqual(progress("Unknown"), "0/0", "unknown tab")

	local snapshot = IndexRules.BuildSnapshot(index)
	expectEqual(#snapshot, 4, "snapshot holds catalog entries only")
	expectEqual(snapshot[1].id, "Coal", "snapshot follows tab order")
	expectEqual(snapshot[3].id, "RationBar", "items after ores")
	expect(snapshot[4].id == "SwordAlien" and snapshot[4].stage == 2 and snapshot[4].isNew, "alien snapshot fields")
end

-- Opening a NEW card pays IndexConfig.REWARD.COINS once per entry per stage, through the
-- profile's once-only grant ledger (docs/specs/economy-rebalance.md).
local function testRewards()
	local coins = IndexConfig.REWARD.COINS
	expect(coins > 0 and coins % 1 == 0, "the reward is a whole number of Coins")
	expectEqual(IndexRules.GetRewardGrantId("Coal", 1), "Index:Coal:1", "grant id names the entry and stage")
	expectEqual(IndexRules.GetRewardGrantId("SwordAlien", 2), "Index:SwordAlien:2", "an alien's Defeated stage")
	expectEqual(IndexRules.GetRewardGrantId("Coal", 2), nil, "an ore has no stage 2")
	expectEqual(IndexRules.GetRewardGrantId("Coal", 0), nil, "stage 0")
	expectEqual(IndexRules.GetRewardGrantId("Unknown", 1), nil, "unknown id")
	for _, tabId in IndexConfig.TABS do
		for _, definition in IndexRules.GetTabEntries(tabId) do
			for stage = 1, IndexRules.GetMaxStage(definition.id) do
				expect(
					IndexRules.GetRewardGrantId(definition.id, stage) ~= nil,
					`{definition.id} stage {stage} can pay`
				)
			end
		end
	end

	local profile: any = { Currencies = { StarDust = 0 }, Unlocks = {}, Index = IndexRules.CreateEmpty() }
	local index = profile.Index
	IndexRules.ApplyDiscovery(index, "Coal", 1, "run-a")
	IndexRules.ApplyDiscovery(index, "SwordAlien", 1, "run-a")
	local revision = index.Revision
	local changed, paid = ProfileMutationRules.MarkIndexSeen(profile, "Coal", coins)
	expect(changed and paid == coins, "opening a NEW card pays")
	expect(profile.Currencies.StarDust == coins and index.Entries.Coal.New == false, "paid and seen together")
	expectEqual(index.Revision, revision + 1, "clearing the tag bumps the revision")
	expect(profile.Unlocks["Grant:Index:Coal:1"] == true, "the ledger entry is in the profile")
	changed, paid = ProfileMutationRules.MarkIndexSeen(profile, "Coal", coins)
	expect(not changed and paid == 0, "a seen card pays nothing")
	expectEqual(index.Revision, revision + 1, "a refused request leaves the revision")
	changed, paid = ProfileMutationRules.MarkIndexSeen(profile, "Silver", coins)
	expect(not changed and paid == 0, "an undiscovered entry pays nothing")
	changed, paid = ProfileMutationRules.MarkIndexSeen(profile, "Unknown", coins)
	expect(not changed and paid == 0, "an unknown id pays nothing")
	expectEqual(profile.Currencies.StarDust, coins, "refusals changed no Coins")

	-- An alien pays when met, and again when its card turns NEW after the first kill.
	changed, paid = ProfileMutationRules.MarkIndexSeen(profile, "SwordAlien", coins)
	expect(changed and paid == coins, "an encountered alien pays")
	IndexRules.ApplyDiscovery(index, "SwordAlien", 2, "run-b")
	changed, paid = ProfileMutationRules.MarkIndexSeen(profile, "SwordAlien", coins)
	expect(changed and paid == coins, "the Defeated stage pays again")
	expectEqual(profile.Currencies.StarDust, coins * 3, "three cards paid")

	-- A NEW tag set again for a stage already paid (a lost save restored only the tag) clears
	-- without paying twice.
	index.Entries.Coal.New = true
	changed, paid = ProfileMutationRules.MarkIndexSeen(profile, "Coal", coins)
	expect(changed and paid == 0, "the ledger stops a second payment")
	expectEqual(profile.Currencies.StarDust, coins * 3, "still three cards paid")

	-- Bad amounts never pay, but the tag still clears.
	IndexRules.ApplyDiscovery(index, "Iron", 1, "run-c")
	changed, paid = ProfileMutationRules.MarkIndexSeen(profile, "Iron", 0 / 0)
	expect(changed and paid == 0 and profile.Currencies.StarDust == coins * 3, "NaN pays nothing")
	expect(profile.Unlocks["Grant:Index:Iron:1"] == nil, "an unpaid card leaves no ledger entry")
end

function IndexRulesTests.Run(): TestReport
	casesTested = 0
	testCatalog()
	testResolveEntryId()
	testRangeLevels()
	testDescribe()
	testStages()
	testNormalize()
	testCounts()
	testRewards()
	return { casesTested = casesTested }
end

return IndexRulesTests
