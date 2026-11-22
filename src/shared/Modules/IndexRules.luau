--!strict

-- Pure rules for the Items & Aliens Index: the catalog, discovery stages,
-- saved-data cleanup and the card text. Levels, sources and descriptions are
-- read from the game's config so retuning the game keeps the index right
-- (docs/specs/items-aliens-index.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local IndexConfig = require(ReplicatedStorage.Shared.Config.IndexConfig)
local ResourceCatalog = require(ReplicatedStorage.Shared.Config.ResourceCatalog)
local ItemDisplayName = require(ReplicatedStorage.Shared.Modules.ItemDisplayName)
local TapeRules = require(ReplicatedStorage.Shared.Modules.TapeRules)
local TitleCase = require(ReplicatedStorage.Shared.Modules.TitleCase)
local WorldItemInfoRules = require(ReplicatedStorage.Shared.Modules.WorldItemInfoRules)

export type EntryKind = IndexConfig.EntryKind
export type EntryDefinition = IndexConfig.EntryDefinition
export type IndexEntry = {
	Stage: number,
	New: boolean,
	RunId: string?,
}
export type IndexData = {
	Revision: number,
	Entries: { [string]: IndexEntry },
}
export type DiscoveryResult = "New" | "Upgraded"
export type SnapshotEntry = {
	id: string,
	stage: number,
	isNew: boolean,
}
export type EntryView = {
	id: string,
	kind: EntryKind,
	tab: string,
	stage: number,
	name: string,
	typeText: string,
	rangeText: string,
	sourceText: string,
	bodyText: string,
	counterText: string,
}

type CatalogEntry = {
	definition: EntryDefinition,
	tab: string,
}
type Recipe = {
	index: number,
	displayName: string,
	displayType: string,
	outputItemType: string,
	requiredShieldLevel: number,
	costs: { [string]: number },
}
type SourceRecord = {
	level: number?,
	crafted: boolean,
	foundIn: { string },
	-- How many classes start with the item.
	classKitCount: number,
	startingGear: boolean,
}
type LootDrop = { itemType: string, minimumLevel: number? }

local COPY = IndexConfig.COPY
local STAGES = IndexConfig.STAGES

local tabEntries: { [string]: { EntryDefinition } } = IndexConfig.ENTRIES :: any
local resources: { [string]: any } = GameConfig.MINING.RESOURCES :: any
local recipes: { [string]: Recipe } = GameConfig.CRAFTING.RECIPES :: any
local worldItemDefinitions: { [string]: any } = GameConfig.WORLD_ITEMS.DEFINITIONS :: any
local descriptions: { [string]: string } = GameConfig.WORLD_ITEMS.INFO.DESCRIPTIONS :: any
local enemies: { [string]: any } = GameConfig.ENEMIES :: any
local pois: any = GameConfig.POIS
local caches: { [string]: any } = GameConfig.CACHES.DEFINITIONS :: any
local outcrops: any = GameConfig.OUTCROPS
local classes: any = GameConfig.CLASSES

local entriesById: { [string]: CatalogEntry } = {}
for _, tabId in IndexConfig.TABS do
	for _, definition in tabEntries[tabId] do
		entriesById[definition.id] = { definition = definition, tab = tabId }
	end
end

-- Ore pickups map back through their configured item types, not by splitting
-- on "_", because food ids like Lunar_MRE contain one.
local pickupToOre: { [string]: string } = {}
for oreId, resource in resources do
	for _, itemType in resource.pickupItemTypes do
		pickupToOre[itemType] = oreId
	end
end

local recipeByOutput: { [string]: Recipe } = {}
local recipesInOrder: { Recipe } = {}
for _, recipe in recipes do
	recipeByOutput[recipe.outputItemType] = recipe
	table.insert(recipesInOrder, recipe)
end
table.sort(recipesInOrder, function(a: Recipe, b: Recipe): boolean
	return a.index < b.index
end)

local IndexRules = {}

local function boundedRunId(runId: unknown): string?
	if type(runId) == "string" and runId ~= "" and #runId <= IndexConfig.MAX_RUN_ID_LENGTH then
		return runId
	end
	return nil
end

local function englishList(names: { string }): string
	local count = #names
	if count <= 1 then
		return names[1] or ""
	end
	return table.concat(names, COPY.LIST_SEPARATOR, 1, count - 1) .. COPY.LIST_LAST_SEPARATOR .. names[count]
end

function IndexRules.ResolveEntryId(itemType: unknown): string?
	if type(itemType) ~= "string" then
		return nil
	end
	local oreId = pickupToOre[itemType]
	if oreId ~= nil then
		return if entriesById[oreId] ~= nil then oreId else nil
	end
	local entry = entriesById[itemType]
	if entry ~= nil and (entry.definition.kind == "Food" or entry.definition.kind == "Item") then
		return itemType
	end
	return nil
end

-- Sources and the lowest Shield Level each entry comes into range at.
local sources: { [string]: SourceRecord } = {}

local function sourceFor(entryId: string?): SourceRecord?
	if entryId == nil then
		return nil
	end
	local record = sources[entryId]
	if record == nil then
		record = { level = nil, crafted = false, foundIn = {}, classKitCount = 0, startingGear = false }
		sources[entryId] = record
	end
	return record
end

local function addLevel(record: SourceRecord?, level: unknown)
	if record ~= nil and type(level) == "number" and (record.level == nil or level < record.level) then
		record.level = level
	end
end

local function addFoundIn(record: SourceRecord?, name: string)
	if record ~= nil and table.find(record.foundIn, name) == nil then
		table.insert(record.foundIn, name)
	end
end

for oreId, entry in entriesById do
	if entry.definition.kind == "Ore" then
		local definition: any = (ResourceCatalog.DEFINITIONS :: any)[oreId]
		addLevel(sourceFor(oreId), if definition ~= nil then definition.firstReliableLevel else nil)
	end
end

for _, recipe in recipesInOrder do
	local record = sourceFor(IndexRules.ResolveEntryId(recipe.outputItemType))
	if record ~= nil then
		record.crafted = true
		addLevel(record, recipe.requiredShieldLevel)
	end
end

local firstOutcropLevel: number? = nil
for level, count in outcrops.COUNT_BY_LEVEL do
	if count > 0 then
		firstOutcropLevel = level
		break
	end
end
if firstOutcropLevel ~= nil then
	for _, itemType in outcrops.FOOD_ITEMS do
		local record = sourceFor(IndexRules.ResolveEntryId(itemType))
		addLevel(record, firstOutcropLevel)
		addFoundIn(record, outcrops.DISPLAY_NAME)
	end
end
for level, itemTypes in outcrops.MATERIAL_ITEMS_BY_LEVEL do
	if (outcrops.COUNT_BY_LEVEL[level] or 0) > 0 then
		for _, itemType in itemTypes do
			local record = sourceFor(IndexRules.ResolveEntryId(itemType))
			addLevel(record, level)
			addFoundIn(record, outcrops.DISPLAY_NAME)
		end
	end
end

-- A cache's level is the lowest reveal level of an enabled POI that holds it:
-- POI contentProfileId -> CONTENT_PROFILES lootProfileIds -> LOOT_PROFILES cacheId.
local cacheLevels: { [string]: number } = {}
local alienSiteLevels: { [string]: number } = {}
local function forEachEnabledPOI(callback: (level: number, profile: any) -> ())
	for _, poiId in pois.ORDER do
		local definition = pois.DEFINITIONS[poiId]
		local profile = if definition ~= nil then pois.CONTENT_PROFILES[definition.contentProfileId] else nil
		if definition ~= nil and definition.enabled ~= false and profile ~= nil then
			callback(definition.minimumRevealLevel, profile)
		end
	end
end
forEachEnabledPOI(function(level: number, profile: any)
	for _, lootProfileId in profile.lootProfileIds or {} do
		local lootProfile = pois.LOOT_PROFILES[lootProfileId]
		if lootProfile ~= nil and lootProfile.spawnKind == "Cache" then
			local current = cacheLevels[lootProfile.cacheId]
			cacheLevels[lootProfile.cacheId] = if current == nil then level else math.min(current, level)
		end
	end
	for _, spawn in profile.enemies or {} do
		local current = alienSiteLevels[spawn.enemyType]
		alienSiteLevels[spawn.enemyType] = if current == nil then level else math.min(current, level)
	end
end)

local cacheIds: { string } = {}
for cacheId in cacheLevels do
	if caches[cacheId] ~= nil then
		table.insert(cacheIds, cacheId)
	end
end
table.sort(cacheIds, function(a: string, b: string): boolean
	if cacheLevels[a] ~= cacheLevels[b] then
		return cacheLevels[a] < cacheLevels[b]
	end
	return a < b
end)
for _, cacheId in cacheIds do
	local cache = caches[cacheId]
	local name = string.format(COPY.CACHE_PLURAL, cache.displayName)
	local drops: { LootDrop } = table.clone(cache.guaranteed or {})
	for _, drop in (cache.rolls and cache.rolls.pool) or {} do
		table.insert(drops, drop)
	end
	for _, drop in drops do
		local record = sourceFor(IndexRules.ResolveEntryId(drop.itemType))
		-- A draw gated to a later shield level (CacheLootRules) comes into range there.
		addLevel(record, math.max(cacheLevels[cacheId], drop.minimumLevel or 1))
		addFoundIn(record, name)
	end
end

forEachEnabledPOI(function(level: number, profile: any)
	for _, spawn in profile.consumables or {} do
		local record = sourceFor(IndexRules.ResolveEntryId(spawn.itemType))
		addLevel(record, level)
		addFoundIn(record, COPY.SITE_SOURCE_NAME)
	end
end)

for _, classId in classes.ORDER do
	local definition = classes.DEFINITIONS[classId]
	for _, itemType in (if definition ~= nil then definition.startingItems else nil) or {} do
		local record = sourceFor(IndexRules.ResolveEntryId(itemType))
		if record ~= nil then
			record.classKitCount += 1
			addLevel(record, 1)
		end
	end
end
local classCount = #classes.ORDER

for entryId, entry in entriesById do
	local fixedSources: { IndexConfig.FixedSource } = entry.definition.fixedSources or {}
	for _, fixedSource in fixedSources do
		local record = sourceFor(entryId)
		if record ~= nil and fixedSource == "StartingGear" then
			record.startingGear = true
			addLevel(record, 1)
		end
	end
end

-- Data Tapes come into range with the site that holds them.
for entryId, entry in entriesById do
	local tape = if entry.definition.kind == "Tape" then TapeRules.Get(entryId) else nil
	if tape ~= nil then
		addLevel(sourceFor(entryId), tape.level)
	end
end

-- Aliens: the first raid tier with that type in any wave.
local alienRaidDays: { [string]: number } = {}
local raidSchedule: { any } = GameConfig.RAIDS.SCHEDULE :: any
for _, tier in raidSchedule do
	for _, wave in tier.waves do
		for enemyType, count in wave do
			local current = alienRaidDays[enemyType]
			if count > 0 and (current == nil or tier.day < current) then
				alienRaidDays[enemyType] = tier.day
			end
		end
	end
end

function IndexRules.IsEntry(entryId: unknown): boolean
	return type(entryId) == "string" and entriesById[entryId] ~= nil
end

function IndexRules.GetKind(entryId: string): EntryKind?
	local entry = entriesById[entryId]
	return if entry ~= nil then entry.definition.kind else nil
end

function IndexRules.GetTab(entryId: string): string?
	local entry = entriesById[entryId]
	return if entry ~= nil then entry.tab else nil
end

function IndexRules.GetTabEntries(tabId: string): { EntryDefinition }
	return tabEntries[tabId] or {}
end

function IndexRules.GetMaxStage(entryId: string): number
	local kind = IndexRules.GetKind(entryId)
	if kind == nil then
		return 0
	end
	return if kind == "Alien" then STAGES.Defeated else STAGES.Discovered
end

function IndexRules.IsValidStage(entryId: string, stage: unknown): boolean
	return type(stage) == "number"
		and stage % 1 == 0
		and stage >= STAGES.Discovered
		and stage <= IndexRules.GetMaxStage(entryId)
end

-- The once-only grant id that pays IndexConfig.REWARD.COINS for opening this entry's NEW card
-- at this stage, or nil for an unknown entry or stage (docs/specs/economy-rebalance.md).
function IndexRules.GetRewardGrantId(entryId: string, stage: number): string?
	if not IndexRules.IsEntry(entryId) or not IndexRules.IsValidStage(entryId, stage) then
		return nil
	end
	local grantId = `{IndexConfig.REWARD.GRANT_ID_PREFIX}{entryId}:{stage}`
	return if #grantId <= IndexConfig.MAX_ENTRY_ID_LENGTH then grantId else nil
end

function IndexRules.GetRangeLevel(entryId: string): number?
	local record = sources[entryId]
	return if record ~= nil then record.level else nil
end

-- Returns the first raid day and the lowest site Shield Level an alien appears at.
function IndexRules.GetAlienAppearance(entryId: string): (number?, number?)
	return alienRaidDays[entryId], alienSiteLevels[entryId]
end

function IndexRules.GetDisplayName(entryId: string): string
	local entry = entriesById[entryId]
	if entry == nil then
		return COPY.LOCKED_NAME
	end
	local kind = entry.definition.kind
	if kind == "Alien" then
		local enemy = enemies[entryId]
		return if enemy ~= nil and type(enemy.displayName) == "string"
			then enemy.displayName
			else ItemDisplayName.Humanize(entryId)
	end
	if kind == "Tape" then
		-- Upper case, like every other name in the entry panel.
		local tape = TapeRules.Get(entryId)
		return if tape ~= nil then string.upper(tape.title) else ItemDisplayName.Humanize(entryId)
	end
	local recipe = recipeByOutput[entryId]
	if recipe ~= nil then
		return recipe.displayName
	end
	local worldItem = worldItemDefinitions[entryId]
	if worldItem ~= nil and type(worldItem.displayName) == "string" then
		return worldItem.displayName
	end
	return ItemDisplayName.Humanize(entryId)
end

-- Title case for the in-run notice (to match "Coal Discovered!") and the lobby
-- card names (like the fabricator's item rows).
function IndexRules.GetNoticeName(entryId: string): string
	local entry = entriesById[entryId]
	if entry ~= nil and entry.definition.noticeName ~= nil then
		return entry.definition.noticeName
	end
	-- A tape's title is shown as written, so title-casing can't change it.
	local tape = if entry ~= nil and entry.definition.kind == "Tape" then TapeRules.Get(entryId) else nil
	if tape ~= nil then
		return tape.title
	end
	return TitleCase.Convert(IndexRules.GetDisplayName(entryId))
end

function IndexRules.GetSourceText(entryId: string): string
	local kind = IndexRules.GetKind(entryId)
	local record = sources[entryId]
	if record == nil or (kind ~= "Food" and kind ~= "Item") then
		return ""
	end
	local parts = {}
	if record.startingGear then
		table.insert(parts, COPY.SOURCE_STARTING_GEAR)
	end
	if record.crafted then
		table.insert(parts, COPY.SOURCE_CRAFTED)
	end
	if #record.foundIn > 0 then
		table.insert(parts, string.format(COPY.SOURCE_FOUND, englishList(record.foundIn)))
	end
	if record.classKitCount >= classCount then
		table.insert(parts, COPY.SOURCE_CLASS_KIT)
	elseif record.classKitCount > 0 then
		table.insert(parts, COPY.SOURCE_SOME_CLASS_KITS)
	end
	return table.concat(parts, COPY.SOURCE_SEPARATOR)
end

local function describeOre(oreId: string): (string, string)
	local definition: any = (ResourceCatalog.DEFINITIONS :: any)[oreId]
	local resource = resources[oreId]
	local lines = {}
	if definition ~= nil then
		table.insert(lines, definition.discoveryHint)
	end
	if resource ~= nil and (resource.fuelValues.Fragment > 0 or resource.fuelValues.Chunk > 0) then
		table.insert(lines, COPY.FUELS)
	end
	local crafts = {}
	for _, recipe in recipesInOrder do
		if (recipe.costs[oreId] or 0) > 0 then
			table.insert(crafts, TitleCase.Convert(recipe.displayName))
		end
	end
	if #crafts > 0 then
		table.insert(lines, string.format(COPY.USED_TO_CRAFT, englishList(crafts)))
	end
	local category = if definition ~= nil then string.upper(definition.category) else ""
	return string.format(COPY.TYPE_ORE, category), table.concat(lines, "\n")
end

local function describeItem(entryId: string, definition: EntryDefinition): (string, string)
	local recipe = recipeByOutput[entryId]
	local typeText = definition.typeText or (if recipe ~= nil then recipe.displayType else "")
	-- Not ResolveDescription: it replaces an oxygen upgrade's description with
	-- only the new maximum, and DESCRIPTIONS already names it.
	local body = descriptions[entryId]
		or definition.description
		or WorldItemInfoRules.ResolveDescription({ itemType = entryId })
	return typeText, body
end

local function describeAlien(entryId: string): (string, string)
	local enemy = enemies[entryId]
	if enemy == nil then
		return "", ""
	end
	local attackMode = if enemy.generatorFuelDrainPerSecond ~= nil
		then COPY.ATTACK_MODE_FUEL_DRAIN
		else (COPY.ATTACK_MODES :: { [string]: string })[enemy.attackMode] or tostring(enemy.attackMode)
	local stats = string.format(COPY.ALIEN_STATS, enemy.maxHealth, attackMode)
	local raidDay, siteLevel = IndexRules.GetAlienAppearance(entryId)
	local where = ""
	if raidDay ~= nil and siteLevel ~= nil then
		where = string.format(COPY.ALIEN_WHERE_BOTH, raidDay, siteLevel)
	elseif raidDay ~= nil then
		where = string.format(COPY.ALIEN_WHERE_RAIDS, raidDay)
	elseif siteLevel ~= nil then
		where = string.format(COPY.ALIEN_WHERE_SITES, siteLevel)
	end
	return where, stats
end

-- The card and detail text for an entry at a saved stage (0 is locked).
function IndexRules.Describe(entryId: string, stage: number): EntryView?
	local entry = entriesById[entryId]
	if entry == nil then
		return nil
	end
	local definition = entry.definition
	local view: EntryView = {
		id = entryId,
		kind = definition.kind,
		tab = entry.tab,
		stage = stage,
		name = COPY.LOCKED_NAME,
		typeText = "",
		rangeText = "",
		sourceText = "",
		bodyText = "",
		counterText = "",
	}
	if stage < STAGES.Discovered then
		return view
	end
	view.name = IndexRules.GetDisplayName(entryId)
	if definition.kind == "Alien" then
		view.typeText = COPY.TYPE_ALIEN
		view.rangeText, view.sourceText = describeAlien(entryId)
		view.bodyText = definition.specialty or ""
		view.counterText = if stage >= STAGES.Defeated then definition.counter or "" else COPY.COUNTER_LOCKED
		return view
	end
	local level = IndexRules.GetRangeLevel(entryId)
	view.rangeText = if level ~= nil then string.format(COPY.RANGE, level) else ""
	if definition.kind == "Tape" then
		-- The story text is the body; the title and text come from TapeCatalog.
		local tape = TapeRules.Get(entryId)
		view.typeText = COPY.TYPE_TAPE
		view.sourceText = if tape ~= nil then string.format(COPY.TAPE_SOURCE, tape.siteName) else ""
		view.bodyText = if tape ~= nil then tape.text else ""
		return view
	end
	view.sourceText = IndexRules.GetSourceText(entryId)
	if definition.kind == "Ore" then
		view.typeText, view.bodyText = describeOre(entryId)
	elseif definition.kind == "Food" then
		view.typeText = COPY.TYPE_FOOD
		view.bodyText = WorldItemInfoRules.ResolveDescription({ itemType = entryId })
	else
		view.typeText, view.bodyText = describeItem(entryId, definition)
	end
	return view
end

function IndexRules.CreateEmpty(): IndexData
	return { Revision = 0, Entries = {} }
end

-- Cleans saved data on load. Unknown ids keep their stage so content that is
-- removed and later restored doesn't lose progress; the UI ignores them.
function IndexRules.Normalize(raw: unknown): IndexData
	local result = IndexRules.CreateEmpty()
	if type(raw) ~= "table" then
		return result
	end
	local data = raw :: any
	local revision = data.Revision
	if type(revision) == "number" and revision >= 0 and revision <= IndexConfig.MAX_REVISION and revision % 1 == 0 then
		result.Revision = revision
	end
	if type(data.Entries) ~= "table" then
		return result
	end
	for entryId, entry in data.Entries do
		if type(entryId) ~= "string" or entryId == "" or #entryId > IndexConfig.MAX_ENTRY_ID_LENGTH then
			continue
		end
		if type(entry) ~= "table" then
			continue
		end
		local stage = entry.Stage
		if stage ~= STAGES.Discovered and stage ~= STAGES.Defeated then
			continue
		end
		local kind = IndexRules.GetKind(entryId)
		if kind ~= nil and kind ~= "Alien" then
			stage = STAGES.Discovered
		end
		result.Entries[entryId] = {
			Stage = stage,
			New = entry.New == true,
			RunId = boundedRunId(entry.RunId),
		}
	end
	return result
end

function IndexRules.GetStage(index: IndexData, entryId: string): number
	local entry = index.Entries[entryId]
	return if entry ~= nil then entry.Stage else 0
end

-- Raises an entry's stage; never lowers one. The caller bumps Revision.
function IndexRules.ApplyDiscovery(index: IndexData, entryId: string, stage: number, runId: string?): DiscoveryResult?
	if not IndexRules.IsEntry(entryId) or not IndexRules.IsValidStage(entryId, stage) then
		return nil
	end
	local existing = index.Entries[entryId]
	if existing ~= nil and existing.Stage >= stage then
		return nil
	end
	index.Entries[entryId] = { Stage = stage, New = true, RunId = boundedRunId(runId) }
	return if existing == nil then "New" else "Upgraded"
end

function IndexRules.MarkSeen(index: IndexData, entryId: string): boolean
	local entry = index.Entries[entryId]
	if not IndexRules.IsEntry(entryId) or entry == nil or entry.New ~= true then
		return false
	end
	entry.New = false
	return true
end

function IndexRules.CountForRun(index: IndexData, runId: string?): number
	if runId == nil or runId == "" then
		return 0
	end
	local count = 0
	for entryId, entry in index.Entries do
		if entry.RunId == runId and IndexRules.IsEntry(entryId) then
			count += 1
		end
	end
	return count
end

function IndexRules.CountNew(index: IndexData): number
	local count = 0
	for entryId, entry in index.Entries do
		if entry.New and IndexRules.IsEntry(entryId) then
			count += 1
		end
	end
	return count
end

function IndexRules.GetProgress(index: IndexData, tabId: string): (number, number)
	local found = 0
	local definitions = IndexRules.GetTabEntries(tabId)
	for _, definition in definitions do
		if IndexRules.GetStage(index, definition.id) >= STAGES.Discovered then
			found += 1
		end
	end
	return found, #definitions
end

-- Catalog entries the player has, in tab order, for the lobby snapshot.
function IndexRules.BuildSnapshot(index: IndexData): { SnapshotEntry }
	local snapshot = {}
	for _, tabId in IndexConfig.TABS do
		for _, definition in IndexRules.GetTabEntries(tabId) do
			local entry = index.Entries[definition.id]
			if entry ~= nil then
				table.insert(snapshot, { id = definition.id, stage = entry.Stage, isNew = entry.New })
			end
		end
	end
	return snapshot
end

return table.freeze(IndexRules)
