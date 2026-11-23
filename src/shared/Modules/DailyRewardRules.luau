--!strict
-- Pure rules for Daily Rewards (docs/specs/lobby-daily-rewards.md): the saved
-- `DailyRewards` table, which day's reward a claim pays, the Day 7 class swap,
-- restricted-region conversion, and the cards the screen shows. No services; callers
-- pass the time and own saving.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassRules = require(ReplicatedStorage.Shared.Modules.ClassRules)
local DailyRewardConfig = require(ReplicatedStorage.Shared.Config.DailyRewardConfig)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)
local UtcDay = require(ReplicatedStorage.Shared.Modules.UtcDay)

type RewardSlot = DailyRewardConfig.RewardSlot

export type DailyData = {
	-- The day the next claim pays, 1 to DAY_COUNT.
	NextDay: number,
	-- The UTC day of the last claim; -1 before the first.
	LastClaimDay: number,
	-- Full weeks claimed. Week 0's Day 7 grants the class.
	Weeks: number,
}

export type ClaimResult = "Claimed" | "AlreadyClaimed" | "Invalid"

export type Payout = {
	day: number,
	coins: number,
	lucky: number,
	classId: string?,
}

export type SlotView = {
	kind: string,
	-- Coins or Lucky Rerolls after restricted conversion; 0 for a class.
	amount: number,
	classId: string?,
	name: string,
	-- An ICONS key.
	icon: string,
}

export type CardState = "Claimed" | "Ready" | "Next" | "Later"

export type CardView = {
	day: number,
	state: CardState,
	slots: { SlotView },
}

-- What the screen needs, from the server snapshot.
export type Status = {
	nextDay: number,
	claimedToday: boolean,
	weeks: number,
	restricted: boolean,
	-- Whether the class Day 7 grants is already owned.
	classOwned: boolean,
}

local DailyRewardRules = {}

local DAY_COUNT = DailyRewardConfig.DAY_COUNT
local MAX_DAY = 2 ^ 31
local MAX_WEEKS = 2 ^ 31

local function isInteger(value: any, minimum: number, maximum: number): boolean
	return type(value) == "number" and value == value and value >= minimum and value <= maximum and value % 1 == 0
end

function DailyRewardRules.CreateDefault(): DailyData
	return { NextDay = 1, LastClaimDay = -1, Weeks = 0 }
end

function DailyRewardRules.Normalize(value: any): DailyData
	local raw = if type(value) == "table" then value else {}
	return {
		NextDay = if isInteger(raw.NextDay, 1, DAY_COUNT) then raw.NextDay else 1,
		LastClaimDay = if isInteger(raw.LastClaimDay, -1, MAX_DAY) then raw.LastClaimDay else -1,
		Weeks = if isInteger(raw.Weeks, 0, MAX_WEEKS) then raw.Weeks else 0,
	}
end

function DailyRewardRules.GetDay(now: number): number
	return UtcDay.GetDay(now)
end

function DailyRewardRules.GetNextResetAt(now: number): number
	return UtcDay.GetNextResetAt(now)
end

-- The wait until the next claim, for the claimed button: "23h 12m", or "55m" under an hour
-- (rounded up, so it never reads "0m" before the reset).
function DailyRewardRules.FormatShortWait(seconds: number): string
	local copy = DailyRewardConfig.COPY
	local total = if seconds == seconds and math.abs(seconds) < math.huge
		then math.max(0, math.ceil(seconds / 60))
		else 0
	if total >= 60 then
		return string.format(copy.SHORT_HOURS, total // 60, total % 60)
	end
	return string.format(copy.SHORT_MINUTES, math.max(1, total))
end

function DailyRewardRules.HasClaimedToday(daily: DailyData, today: number): boolean
	return daily.LastClaimDay >= today
end

-- The class a day grants in its first week, if any.
function DailyRewardRules.GetClassId(day: number): string?
	local definition = DailyRewardConfig.DAYS[day]
	if definition == nil then
		return nil
	end
	for _, slot in definition.slots do
		if slot.kind == "Class" then
			return slot.classId
		end
	end
	return nil
end

-- The slots a claim of `day` pays: the class slots while the class is new, otherwise
-- the day's repeat slots.
function DailyRewardRules.GetSlots(day: number, classOwned: boolean): { RewardSlot }
	local definition = DailyRewardConfig.DAYS[day]
	if definition == nil then
		return {}
	end
	if definition.repeatSlots ~= nil and classOwned then
		return definition.repeatSlots
	end
	return definition.slots
end

local function formatCount(amount: number): string
	local reversed = string.reverse(string.format("%.0f", math.max(0, amount)))
	local grouped = string.gsub(reversed, "(%d%d%d)", "%1,")
	local trimmed = string.gsub(grouped, ",$", "")
	return string.reverse(trimmed)
end

-- A slot as shown and paid: Lucky Rerolls become coins where they're restricted.
function DailyRewardRules.ResolveSlot(slot: RewardSlot, restricted: boolean): SlotView
	local copy = DailyRewardConfig.COPY
	if slot.kind == "Class" then
		return { kind = "Class", amount = 0, classId = slot.classId, name = slot.name or "", icon = slot.icon }
	end
	if slot.kind == "Lucky" and not restricted then
		return {
			kind = "Lucky",
			amount = slot.amount,
			name = if slot.amount == 1
				then copy.LUCKY_ONE
				else string.format(copy.LUCKY_FORMAT, formatCount(slot.amount)),
			icon = slot.icon,
		}
	end
	local grant = ShopRules.ConvertGrant(
		if slot.kind == "Coins" then slot.amount else 0,
		if slot.kind == "Lucky" then slot.amount else 0,
		restricted
	)
	return {
		kind = "Coins",
		amount = grant.coins,
		name = string.format(copy.COINS_FORMAT, formatCount(grant.coins)),
		icon = if slot.kind == "Lucky" then slot.restrictedIcon or slot.icon else slot.icon,
	}
end

-- The seven cards. Right after a Day 7 claim the finished week stays on screen, all
-- claimed, until the next UTC day starts a new one.
function DailyRewardRules.GetCards(status: Status): { CardView }
	local finishedWeek = status.claimedToday and status.nextDay == 1 and status.weeks > 0
	-- The week on screen: the finished one shows the class it just granted.
	local showsClassWeek = if finishedWeek then status.weeks == 1 else not status.classOwned
	local cards: { CardView } = {}
	for day = 1, DAY_COUNT do
		local state: CardState
		if finishedWeek or day < status.nextDay then
			state = "Claimed"
		elseif day == status.nextDay then
			state = if status.claimedToday then "Next" else "Ready"
		else
			state = "Later"
		end
		local slots: { SlotView } = {}
		for _, slot in DailyRewardRules.GetSlots(day, not showsClassWeek) do
			table.insert(slots, DailyRewardRules.ResolveSlot(slot, status.restricted))
		end
		table.insert(cards, { day = day, state = state, slots = slots })
	end
	return cards
end

-- Claims today's reward in one non-yielding change: the class first (the only part
-- that can refuse), then coins and Lucky Rerolls, then the track.
function DailyRewardRules.Claim(data: any, now: number, restricted: boolean): (ClaimResult, Payout?)
	if
		type(data) ~= "table"
		or type(data.Currencies) ~= "table"
		or type(data.Classes) ~= "table"
		or type(data.Classes.Owned) ~= "table"
		or type(now) ~= "number"
		or now ~= now
		or now < 0
		or now == math.huge
	then
		return "Invalid", nil
	end
	local daily = DailyRewardRules.Normalize(data.DailyRewards)
	local today = DailyRewardRules.GetDay(now)
	if DailyRewardRules.HasClaimedToday(daily, today) then
		data.DailyRewards = daily
		return "AlreadyClaimed", nil
	end
	local day = daily.NextDay
	local classId = DailyRewardRules.GetClassId(day)
	local classOwned = classId ~= nil and data.Classes.Owned[classId] == true
	local slots = DailyRewardRules.GetSlots(day, classOwned)
	local coins, lucky = 0, 0
	local grantedClass: string? = nil
	for _, slot in slots do
		if slot.kind == "Class" and slot.classId ~= nil then
			local granted = ClassRules.TryGrant(data, slot.classId)
			if not granted then
				return "Invalid", nil
			end
			grantedClass = slot.classId
		elseif slot.kind == "Coins" then
			coins += slot.amount
		elseif slot.kind == "Lucky" then
			lucky += slot.amount
		end
	end
	local landed = ShopRules.AddEarnedGrant(data, coins, lucky, restricted)
	daily.LastClaimDay = today
	if day >= DAY_COUNT then
		daily.NextDay = 1
		daily.Weeks = math.min(MAX_WEEKS, daily.Weeks + 1)
	else
		daily.NextDay = day + 1
	end
	data.DailyRewards = daily
	return "Claimed",
		{
			day = day,
			coins = if landed ~= nil then landed.coins else 0,
			lucky = if landed ~= nil then landed.lucky else 0,
			classId = grantedClass,
		}
end

-- Save-marker check against a profile's LastSavedData.DailyRewards.
function DailyRewardRules.SavedHasClaim(savedDaily: any, day: number): boolean
	return type(savedDaily) == "table" and type(savedDaily.LastClaimDay) == "number" and savedDaily.LastClaimDay >= day
end

return table.freeze(DailyRewardRules)
