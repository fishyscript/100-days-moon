--!strict

-- Data Tapes (docs/specs/exploration-content.md, phase 1): which site type holds which tape, the
-- found set for the run, the once-only grant id for its Coins, and the TapeFound analytics
-- fields. Pure rules: the server owns the state (TapeSystem); the Index reads the title and text.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local AnalyticsBuckets = require(ReplicatedStorage.Shared.Modules.AnalyticsBuckets)

export type Definition = {
	id: string,
	siteType: string,
	siteName: string,
	title: string,
	text: string,
	-- The generator level that brings the tape's site into range.
	level: number,
}
-- The tapes a crew has found this run.
export type State = { found: { [string]: boolean } }

type RawDefinition = { siteType: string, siteName: string, title: string, text: string }
type RawConfig = {
	COIN_REWARD: number,
	GRANT_ID_PREFIX: string,
	MAX_TITLE_LENGTH: number,
	MAX_TEXT_LENGTH: number,
	EXCLUDED_SITE_TYPES: { string },
	ORDER: { string },
	DEFINITIONS: { [string]: RawDefinition },
}
type RawSite = { minimumRevealLevel: number, enabled: boolean }

-- PlayerDataService.GrantStarDustOnce refuses a longer grant id, and the Index a longer entry id.
local MAX_GRANT_ID_LENGTH = 64
local MAX_ENTRY_ID_LENGTH = 64

local CONFIG: RawConfig = GameConfig.TAPES :: any

local Rules = {}

local function isWholeNumber(value: unknown, minimum: number): boolean
	return type(value) == "number" and value == value and value % 1 == 0 and value >= minimum and value ~= math.huge
end

local function isText(value: unknown, maximumLength: number): boolean
	return type(value) == "string" and value ~= "" and #value <= maximumLength
end

-- Errors on a tape config that can't work. `siteOrder` and `sites` are POIS.ORDER and
-- POIS.DEFINITIONS; they are parameters so tests can pass broken ones.
function Rules.ValidateConfig(config: any, siteOrder: { string }, sites: { [string]: any }): ()
	if
		type(config) ~= "table"
		or not isWholeNumber(config.COIN_REWARD, 1)
		or type(config.GRANT_ID_PREFIX) ~= "string"
		or config.GRANT_ID_PREFIX == ""
		or not isWholeNumber(config.MAX_TITLE_LENGTH, 1)
		or not isWholeNumber(config.MAX_TEXT_LENGTH, 1)
		or type(config.EXCLUDED_SITE_TYPES) ~= "table"
		or type(config.ORDER) ~= "table"
		or type(config.DEFINITIONS) ~= "table"
	then
		error("[TapeRules] TAPES is invalid", 2)
	end
	local seen: { [string]: boolean } = {}
	local seenSites: { [string]: boolean } = {}
	local seenTitles: { [string]: boolean } = {}
	for _, id in config.ORDER do
		local definition = if type(id) == "string" then config.DEFINITIONS[id] else nil
		if type(id) ~= "string" or id == "" or seen[id] or type(definition) ~= "table" then
			error(`[TapeRules] Invalid tape {tostring(id)}`, 2)
		end
		seen[id] = true
		local site: RawSite? = sites[definition.siteType]
		if #id > MAX_ENTRY_ID_LENGTH or #config.GRANT_ID_PREFIX + #id > MAX_GRANT_ID_LENGTH then
			error(`[TapeRules] Tape id {id} is too long for the Index or the once-only grant`, 2)
		elseif type(site) ~= "table" or site.enabled ~= true or seenSites[definition.siteType] then
			-- One tape per site type: a cache grants at most one.
			error(`[TapeRules] Tape {id} needs its own enabled POI site type`, 2)
		elseif not isText(definition.siteName, math.huge) then
			error(`[TapeRules] Tape {id} needs a siteName`, 2)
		elseif not isText(definition.title, config.MAX_TITLE_LENGTH) or seenTitles[definition.title] then
			error(`[TapeRules] Tape {id} needs its own title of at most {config.MAX_TITLE_LENGTH} characters`, 2)
		elseif not isText(definition.text, config.MAX_TEXT_LENGTH) then
			error(`[TapeRules] Tape {id} needs text of at most {config.MAX_TEXT_LENGTH} characters`, 2)
		end
		seenSites[definition.siteType] = true
		seenTitles[definition.title] = true
	end
	for id in config.DEFINITIONS do
		if not seen[id] then
			error(`[TapeRules] Tape {tostring(id)} is missing from ORDER`, 2)
		end
	end
	-- Every enabled site type has a tape or is left out on purpose, never both.
	local excluded: { [string]: boolean } = {}
	for _, siteType in config.EXCLUDED_SITE_TYPES do
		if type(siteType) ~= "string" or sites[siteType] == nil or excluded[siteType] or seenSites[siteType] then
			error(`[TapeRules] EXCLUDED_SITE_TYPES entry {tostring(siteType)} is invalid`, 2)
		end
		excluded[siteType] = true
	end
	for _, siteType in siteOrder do
		local site: RawSite? = sites[siteType]
		if type(site) == "table" and site.enabled == true and not seenSites[siteType] and not excluded[siteType] then
			error(`[TapeRules] Site type {siteType} has no tape and is not in EXCLUDED_SITE_TYPES`, 2)
		end
	end
end

Rules.ValidateConfig(CONFIG, GameConfig.POIS.ORDER, GameConfig.POIS.DEFINITIONS)

local sites: { [string]: RawSite } = GameConfig.POIS.DEFINITIONS :: any
local ordered: { Definition } = {}
local byId: { [string]: Definition } = {}
local bySite: { [string]: Definition } = {}
for _, id in CONFIG.ORDER do
	local raw = CONFIG.DEFINITIONS[id]
	local definition: Definition = table.freeze({
		id = id,
		siteType = raw.siteType,
		siteName = raw.siteName,
		title = raw.title,
		text = raw.text,
		level = sites[raw.siteType].minimumRevealLevel,
	})
	table.insert(ordered, definition)
	byId[id] = definition
	bySite[raw.siteType] = definition
end
table.freeze(ordered)

-- In story order.
function Rules.GetOrdered(): { Definition }
	return ordered
end

function Rules.Get(id: string): Definition?
	return byId[id]
end

-- The tape a cache at this site type holds, if any. The argument comes from a cache record,
-- but is checked like any other value.
function Rules.GetForSite(siteType: unknown): Definition?
	return if type(siteType) == "string" then bySite[siteType] else nil
end

function Rules.GetCoinReward(): number
	return CONFIG.COIN_REWARD
end

-- The id for PlayerDataService.GrantStarDustOnce: one per tape, for the life of the account.
function Rules.GetGrantId(id: string): string?
	return if byId[id] ~= nil then CONFIG.GRANT_ID_PREFIX .. id else nil
end

function Rules.NewState(): State
	return { found = {} }
end

function Rules.Has(state: State, id: string): boolean
	return state.found[id] == true
end

-- Opening a cache at `siteType`. Returns the tape only the first time the crew finds it, so the
-- caller grants and logs once per run; a second cache at the same site type returns nil.
function Rules.Grant(state: State, siteType: unknown): Definition?
	local definition = Rules.GetForSite(siteType)
	if definition == nil or state.found[definition.id] then
		return nil
	end
	state.found[definition.id] = true
	return definition
end

-- A new run starts with nothing found.
function Rules.Reset(state: State): ()
	table.clear(state.found)
end

-- TapeFound custom fields: the site type, the day band, the party size.
function Rules.GetAnalyticsFields(definition: Definition, day: number, partySize: number): { string }
	return { definition.siteType, AnalyticsBuckets.DayBand(day), AnalyticsBuckets.PartySize(partySize) }
end

return table.freeze(Rules)
