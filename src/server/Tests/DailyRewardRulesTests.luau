--!strict

-- Offline tests for the Daily Rewards rules (docs/specs/lobby-daily-rewards.md "Tests").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassRules = require(ReplicatedStorage.Shared.Modules.ClassRules)
local DailyRewardConfig = require(ReplicatedStorage.Shared.Config.DailyRewardConfig)
local DailyRewardRules = require(ReplicatedStorage.Shared.Modules.DailyRewardRules)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)

local Tests = {}

local DAY = 86400
local NOW = DAY * 500 + 7200

local function profile(): any
	return {
		Currencies = { StarDust = 0 },
		Classes = ClassRules.NormalizeProfileClasses(nil),
		Shop = ShopRules.CreateDefault(),
		DailyRewards = DailyRewardRules.CreateDefault(),
	}
end

local function lucky(data: any): number
	return ShopRules.Normalize(data.Shop).LuckyRerolls
end

function Tests.Run(): { casesTested: number }
	local count = 0
	local function check(condition: boolean, message: string)
		assert(condition, message)
		count += 1
	end

	-- The approved track (chat, 2026-11-08).
	check(#DailyRewardConfig.DAYS == DailyRewardConfig.DAY_COUNT and DailyRewardConfig.DAY_COUNT == 7, "seven days")
	check(DailyRewardRules.GetClassId(7) == "Pioneer", "Day 7 grants the Pioneer")
	for day = 1, 6 do
		check(DailyRewardRules.GetClassId(day) == nil, `Day {day} grants no class`)
		check(#DailyRewardRules.GetSlots(day, false) == 1, `Day {day} has one reward`)
	end
	check(#DailyRewardRules.GetSlots(7, false) == 2 and #DailyRewardRules.GetSlots(7, true) == 2, "Day 7 has two")
	for _, definition in DailyRewardConfig.DAYS do
		for _, slots in { definition.slots, definition.repeatSlots or {} } do
			for _, slot in slots do
				check(DailyRewardConfig.ICONS[slot.icon] ~= nil, `icon {slot.icon} has an ICONS entry`)
				if slot.restrictedIcon ~= nil then
					check(DailyRewardConfig.ICONS[slot.restrictedIcon] ~= nil, `icon {slot.restrictedIcon} exists`)
				end
			end
		end
	end

	-- A first week: the approved payouts, one claim per UTC day.
	local data = profile()
	local expected = {
		{ coins = 50, lucky = 0 },
		{ coins = 0, lucky = 1 },
		{ coins = 75, lucky = 0 },
		{ coins = 0, lucky = 1 },
		{ coins = 100, lucky = 0 },
		{ coins = 0, lucky = 2 },
		{ coins = 200, lucky = 0 },
	}
	for day = 1, 7 do
		local now = NOW + (day - 1) * DAY
		local result, payout = DailyRewardRules.Claim(data, now, false)
		check(result == "Claimed" and payout ~= nil and payout.day == day, `Day {day} claimed`)
		local paid = payout :: DailyRewardRules.Payout
		check(paid.coins == expected[day].coins and paid.lucky == expected[day].lucky, `Day {day} paid`)
		check(paid.classId == (if day == 7 then "Pioneer" else nil), `Day {day} class grant`)
		local again = DailyRewardRules.Claim(data, now + 3600, false)
		check(again == "AlreadyClaimed", `Day {day} could be claimed twice in one UTC day`)
	end
	check(data.Currencies.StarDust == 425 and lucky(data) == 4, "first week totals")
	check(data.Classes.Owned.Pioneer == true and data.Classes.Equipped == "Astronaut", "Pioneer owned, not equipped")
	check(data.DailyRewards.NextDay == 1 and data.DailyRewards.Weeks == 1, "week wrapped")

	-- Repeat weeks: Day 7 pays 3 Lucky Rerolls in place of the class.
	for day = 1, 7 do
		local result, payout = DailyRewardRules.Claim(data, NOW + (6 + day) * DAY, false)
		check(result == "Claimed", `repeat Day {day} claimed`)
		if day == 7 then
			local paid = payout :: DailyRewardRules.Payout
			check(paid.lucky == 3 and paid.coins == 200 and paid.classId == nil, "repeat Day 7 pays Lucky Rerolls")
		end
	end
	check(data.DailyRewards.Weeks == 2, "second week counted")

	-- Missed days pause the track.
	local paused = profile()
	DailyRewardRules.Claim(paused, NOW, false)
	DailyRewardRules.Claim(paused, NOW + 5 * DAY, false)
	check(paused.DailyRewards.NextDay == 3, "a missed day didn't reset or skip")

	-- Restricted regions: Lucky Rerolls pay their coin value.
	local restricted = profile()
	DailyRewardRules.Claim(restricted, NOW, true)
	local result, payout = DailyRewardRules.Claim(restricted, NOW + DAY, true)
	check(result == "Claimed" and (payout :: DailyRewardRules.Payout).coins == 75, "restricted Lucky paid coins")
	check(lucky(restricted) == 0 and restricted.Currencies.StarDust == 125, "restricted pays no Lucky")

	-- An owned Pioneer (from anywhere) makes Day 7 pay the repeat reward.
	local owner = profile()
	ClassRules.TryGrant(owner, "Pioneer")
	owner.DailyRewards = { NextDay = 7, LastClaimDay = -1, Weeks = 0 }
	local _, ownerPayout = DailyRewardRules.Claim(owner, NOW, false)
	check((ownerPayout :: DailyRewardRules.Payout).classId == nil, "owned class granted again")
	check((ownerPayout :: DailyRewardRules.Payout).lucky == 3, "owned class didn't fall back to the repeat reward")

	-- Bad input never pays.
	check(DailyRewardRules.Claim(nil, NOW, false) == "Invalid", "nil profile")
	check(DailyRewardRules.Claim({ Currencies = {} }, NOW, false) == "Invalid", "profile without classes")
	check(DailyRewardRules.Claim(profile(), 0 / 0, false) == "Invalid", "NaN time")
	local broken = profile()
	broken.Classes.Equipped = "Ghost"
	broken.DailyRewards.NextDay = 7
	check(DailyRewardRules.Claim(broken, NOW, false) == "Invalid", "unsaveable classes")
	check(broken.Currencies.StarDust == 0 and broken.DailyRewards.LastClaimDay == -1, "refused claim mutated")

	-- Normalising saved data.
	local cleaned = DailyRewardRules.Normalize({ NextDay = 9, LastClaimDay = 1.5, Weeks = -2 })
	check(cleaned.NextDay == 1 and cleaned.LastClaimDay == -1 and cleaned.Weeks == 0, "garbage normalised")
	local kept = DailyRewardRules.Normalize({ NextDay = 4, LastClaimDay = 600, Weeks = 3 })
	check(kept.NextDay == 4 and kept.LastClaimDay == 600 and kept.Weeks == 3, "valid data kept")
	check(DailyRewardRules.Normalize(nil).NextDay == 1, "nil data")

	-- The save marker.
	check(DailyRewardRules.SavedHasClaim({ LastClaimDay = 600 }, 600), "saved claim found")
	check(DailyRewardRules.SavedHasClaim({ LastClaimDay = 601 }, 600), "a later claim holds the earlier one")
	check(not DailyRewardRules.SavedHasClaim({ LastClaimDay = 599 }, 600), "older save has no claim")
	check(not DailyRewardRules.SavedHasClaim(nil, 600), "no saved data")

	-- Cards.
	local fresh = DailyRewardRules.GetCards({
		nextDay = 1,
		claimedToday = false,
		weeks = 0,
		restricted = false,
		classOwned = false,
	})
	check(#fresh == 7 and fresh[1].state == "Ready" and fresh[2].state == "Later", "fresh week states")
	check(fresh[7].slots[1].kind == "Class" and fresh[7].slots[1].name == "Pioneer Class", "Day 7 shows the class")
	check(fresh[2].slots[1].name == "1 Lucky Reroll" and fresh[6].slots[1].name == "2 Lucky Rerolls", "Lucky names")
	check(fresh[1].slots[1].name == "50 Coins", "coin name")
	local waiting = DailyRewardRules.GetCards({
		nextDay = 3,
		claimedToday = true,
		weeks = 0,
		restricted = false,
		classOwned = false,
	})
	check(waiting[2].state == "Claimed" and waiting[3].state == "Next", "claimed today shows tomorrow's card next")
	local finished = DailyRewardRules.GetCards({
		nextDay = 1,
		claimedToday = true,
		weeks = 1,
		restricted = false,
		classOwned = true,
	})
	check(finished[1].state == "Claimed" and finished[7].state == "Claimed", "a finished week stays claimed")
	check(finished[7].slots[1].kind == "Class", "the finished first week still shows the class it granted")
	local repeatWeek = DailyRewardRules.GetCards({
		nextDay = 1,
		claimedToday = false,
		weeks = 1,
		restricted = false,
		classOwned = true,
	})
	check(repeatWeek[1].state == "Ready" and repeatWeek[7].slots[1].kind == "Lucky", "repeat week shows Lucky")
	local banned = DailyRewardRules.GetCards({
		nextDay = 1,
		claimedToday = false,
		weeks = 0,
		restricted = true,
		classOwned = false,
	})
	check(banned[2].slots[1].kind == "Coins" and banned[2].slots[1].name == "75 Coins", "restricted card shows coins")
	check(banned[2].slots[1].icon == "CoinsHandful", "restricted card shows a coin icon")

	-- The claimed button names the wait to the UTC reset (QA hotfix 9).
	check(DailyRewardRules.FormatShortWait(55 * 60) == "55m", "under an hour reads minutes")
	check(DailyRewardRules.FormatShortWait(54 * 60 + 1) == "55m", "minutes round up")
	check(DailyRewardRules.FormatShortWait(23 * 3600 + 12 * 60) == "23h 12m", "hours and minutes")
	check(DailyRewardRules.FormatShortWait(3600) == "1h 00m", "an hour exactly")
	check(DailyRewardRules.FormatShortWait(0) == "1m" and DailyRewardRules.FormatShortWait(-5) == "1m", "never 0m")
	check(DailyRewardRules.FormatShortWait(0 / 0) == "1m", "a NaN wait is safe")
	check(DailyRewardRules.FormatShortWait(math.huge) == "1m", "an infinite wait is safe")
	check(
		string.format(DailyRewardConfig.COPY.CLAIMED_NEXT_FORMAT, "55m") == "CLAIMED: NEXT IN 55m",
		"claimed copy names the wait"
	)
	check(not string.find(string.upper(DailyRewardConfig.COPY.CLAIMED), "TOMORROW"), "no 'tomorrow' copy")

	return { casesTested = count }
end

return Tests
