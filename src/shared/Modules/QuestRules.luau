--!strict

-- Pure rules for daily quests (docs/specs/lobby-quests.md): which three quests a
-- player has on a day, the saved `Quests` table, progress, claims, and the
-- daily rollover that pays finished but unclaimed quests. No services; callers
-- pass the time and own saving.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local QuestConfig = require(ReplicatedStorage.Shared.Config.QuestConfig)
local UtcDay = require(ReplicatedStorage.Shared.Modules.UtcDay)

export type QuestData = {
	-- The UTC day the progress belongs to; -1 when unset.
	Day: number,
	Progress: { [string]: number },
	Claimed: { [string]: boolean },
}

export type ClaimResult = "Claimed" | "NotComplete" | "AlreadyClaimed" | "Expired" | "Invalid"

export type QuestView = {
	id: string,
	progress: number,
	target: number,
	reward: number,
	claimed: boolean,
}

local QuestRules = {}

local MAX_DAY = 2 ^ 31
local MINSTD_MODULUS = 2147483647
local MINSTD_MULTIPLIER = 48271

local function isInteger(value: any, minimum: number, maximum: number): boolean
	return type(value) == "number" and value == value and value >= minimum and value <= maximum and value % 1 == 0
end

-- Each tier's quest ids, sorted, so every machine picks from the same order.
local idsByTier: { [string]: { string } } = {}
for id, definition in QuestConfig.POOL do
	local ids = idsByTier[definition.tier]
	if ids == nil then
		ids = {}
		idsByTier[definition.tier] = ids
	end
	table.insert(ids, id)
end
for _, ids in idsByTier do
	table.sort(ids)
end

function QuestRules.CreateDefault(): QuestData
	return { Day = -1, Progress = {}, Claimed = {} }
end

function QuestRules.GetDay(now: number): number
	return UtcDay.GetDay(now)
end

function QuestRules.GetNextResetAt(now: number): number
	return UtcDay.GetNextResetAt(now)
end

-- The player's quest ids for a day, one per tier in TIER_ORDER. A small
-- integer generator (every product stays below 2^53) makes the same picks
-- on the server and the client.
function QuestRules.PickQuests(userId: number, day: number): { string }
	local picks: { string } = {}
	for tierIndex, tier in QuestConfig.TIER_ORDER do
		local ids = idsByTier[tier]
		if ids ~= nil and #ids > 0 then
			local state = (math.abs(math.floor(userId)) % (MINSTD_MODULUS - 1))
			state = (state + math.abs(math.floor(day)) * 7919 + tierIndex * 104729) % (MINSTD_MODULUS - 1) + 1
			for _ = 1, 3 do
				state = (state * MINSTD_MULTIPLIER) % MINSTD_MODULUS
			end
			table.insert(picks, ids[state % #ids + 1])
		end
	end
	return picks
end

function QuestRules.GetReward(id: string): number
	local definition = QuestConfig.POOL[id]
	return if definition then QuestConfig.REWARDS[definition.tier] or 0 else 0
end

-- Cleans a loaded `Quests` table: unknown ids drop, counts clamp to their target.
function QuestRules.Normalize(value: any): QuestData
	local quests = QuestRules.CreateDefault()
	if type(value) ~= "table" then
		return quests
	end
	quests.Day = if isInteger(value.Day, -1, MAX_DAY) then value.Day else -1
	if type(value.Progress) == "table" then
		for id, count in value.Progress do
			local definition = if type(id) == "string" then QuestConfig.POOL[id] else nil
			if definition and type(count) == "number" and count == count and count > 0 then
				quests.Progress[id] = math.min(definition.target, math.floor(count))
			end
		end
	end
	if type(value.Claimed) == "table" then
		for id, claimed in value.Claimed do
			if claimed == true and type(id) == "string" and QuestConfig.POOL[id] ~= nil then
				quests.Claimed[id] = true
			end
		end
	end
	return quests
end

local function addCoins(data: any, amount: number): number
	local balance = data.Currencies.StarDust
	balance = if type(balance) == "number" and balance == balance then math.max(0, math.floor(balance)) else 0
	local total = math.min(QuestConfig.MAX_STAR_DUST, balance + amount)
	data.Currencies.StarDust = total
	return total - balance
end

local function validProfile(data: any): boolean
	return type(data) == "table" and type(data.Currencies) == "table"
end

-- Moves `data.Quests` to today. A stale day's finished, unclaimed quests are
-- paid first. Returns the coins paid.
function QuestRules.EnsureDay(data: any, userId: number, now: number): number
	if not validProfile(data) then
		return 0
	end
	local quests = QuestRules.Normalize(data.Quests)
	local today = QuestRules.GetDay(now)
	-- Only forwards: a server whose clock runs a little behind at midnight
	-- keeps the newer day instead of resetting it.
	if quests.Day >= today then
		data.Quests = quests
		return 0
	end
	local paid = 0
	if quests.Day >= 0 then
		for _, id in QuestRules.PickQuests(userId, quests.Day) do
			local definition = QuestConfig.POOL[id]
			if not quests.Claimed[id] and (quests.Progress[id] or 0) >= definition.target then
				paid += addCoins(data, QuestRules.GetReward(id))
			end
		end
	end
	data.Quests = { Day = today, Progress = {}, Claimed = {} }
	return paid
end

-- Counts an event toward today's quests of that kind. Returns whether any
-- progress changed, and the coins a day rollover paid on the way.
function QuestRules.AddProgress(data: any, userId: number, kind: string, amount: number, now: number): (boolean, number)
	if not validProfile(data) or type(amount) ~= "number" or amount ~= amount or amount <= 0 then
		return false, 0
	end
	local paid = QuestRules.EnsureDay(data, userId, now)
	local quests: QuestData = data.Quests
	local changed = false
	for _, id in QuestRules.PickQuests(userId, quests.Day) do
		local definition = QuestConfig.POOL[id]
		local current = quests.Progress[id] or 0
		if definition.kind == kind and not quests.Claimed[id] and current < definition.target then
			quests.Progress[id] = math.min(definition.target, current + math.floor(amount))
			changed = true
		end
	end
	return changed, paid
end

-- Claims one of today's quests. Returns the result, the reward paid, and the
-- coins a day rollover paid first.
function QuestRules.Claim(data: any, userId: number, id: any, now: number): (ClaimResult, number, number)
	if not validProfile(data) or type(id) ~= "string" or QuestConfig.POOL[id] == nil then
		return "Invalid", 0, 0
	end
	local paid = QuestRules.EnsureDay(data, userId, now)
	local quests: QuestData = data.Quests
	if table.find(QuestRules.PickQuests(userId, quests.Day), id) == nil then
		return "Expired", 0, paid
	end
	if quests.Claimed[id] then
		return "AlreadyClaimed", 0, paid
	end
	if (quests.Progress[id] or 0) < QuestConfig.POOL[id].target then
		return "NotComplete", 0, paid
	end
	quests.Claimed[id] = true
	return "Claimed", addCoins(data, QuestRules.GetReward(id)), paid
end

-- Today's quests for the panel, from data already moved to today.
function QuestRules.GetQuests(quests: QuestData, userId: number): { QuestView }
	local views: { QuestView } = {}
	for _, id in QuestRules.PickQuests(userId, quests.Day) do
		local definition = QuestConfig.POOL[id]
		table.insert(views, {
			id = id,
			progress = quests.Progress[id] or 0,
			target = definition.target,
			reward = QuestRules.GetReward(id),
			claimed = quests.Claimed[id] == true,
		})
	end
	return views
end

-- Save-marker check against a profile's LastSavedData.Quests. A save from a
-- later day also holds the claim: the claim came first, then the rollover.
function QuestRules.SavedHasClaim(savedQuests: any, day: number, id: string): boolean
	if type(savedQuests) ~= "table" or type(savedQuests.Day) ~= "number" then
		return false
	end
	if savedQuests.Day > day then
		return true
	end
	return savedQuests.Day == day and type(savedQuests.Claimed) == "table" and savedQuests.Claimed[id] == true
end

return table.freeze(QuestRules)
