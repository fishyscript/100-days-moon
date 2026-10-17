--!strict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Stock = require(ReplicatedStorage.Shared.Modules.ClassStockRules)
local Rules = require(ReplicatedStorage.Shared.Modules.ClassRules)
local ProfileTemplate = require(game:GetService("ServerScriptService").Server.Data.ProfileTemplate)
local Tests = {}
local function fixture(balance: number): any
	local data: any = ProfileTemplate.Create()
	data.Currencies.StarDust = balance
	data.Classes = { Owned = { Astronaut = true }, Equipped = "Astronaut", Revision = 7 }
	data.ClassShop = { Day = 0, RollSerial = 1, Available = { Astronaut = true, Prospector = true } }
	return data
end
local function equal(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b or (type(a) == "number" and a ~= a and b ~= b)
	end
	for k, v in a do
		if not equal(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end
local function copy(a: any): any
	if type(a) ~= "table" then
		return a
	end
	local b = {}
	for k, v in a do
		b[k] = copy(v)
	end
	return b
end
function Tests.Run(): { casesTested: number }
	local count = 0
	local function case(name: string, test: () -> ())
		local ok, err = pcall(test)
		assert(ok, name .. ": " .. tostring(err))
		count += 1
	end
	case("midnight_windows_and_odds_boundaries", function()
		assert(Stock.GetDay(86399) == 0 and Stock.GetDay(86400) == 1)
		assert(Stock.GetResetAt(86400) == 172800)
		for _, v in { { false, 0.499, true }, { false, 0.5, false }, { true, 0.899, true }, { true, 0.9, false } } do
			assert(Stock.Roll(1, 1, v[1], function()
				return v[2]
			end).Available.Prospector == v[3])
		end
		local calls = 0
		Stock.Roll(1, 1, false, function()
			calls += 1
			return 0
		end)
		assert(calls == 1)
	end)
	case("exact_balance_unlocks_and_equips", function()
		local d = fixture(100)
		assert(Rules.TryShopMutation(d, "Unlock", "Prospector", 7, 1, false, function()
			return 0
		end))
		assert(
			d.Currencies.StarDust == 0
				and d.Classes.Owned.Prospector
				and d.Classes.Equipped == "Prospector"
				and d.Classes.Revision == 8
		)
	end)
	case("hidden_legacy_selection_is_preserved", function()
		local d = fixture(100)
		d.Classes.Owned.Medic = true
		d.Classes.Equipped = "Medic"
		assert(Rules.IsValidClassId("Medic") and not Rules.IsShopClassId("Medic"))
		assert(
			Rules.GetEquippedClassId(d.Classes) == "Astronaut"
				and d.Classes.Equipped == "Medic"
				and d.Classes.Owned.Medic
		)
	end)
	case("rejections_preserve_full_input", function()
		for _, v in
			{
				{ 99, "Unlock", "Prospector", 7, "InsufficientFunds" },
				{ 24, "Reroll", "", 7, "InsufficientFunds" },
				{ 100, "Unlock", "Medic", 7, "InvalidClass" },
				{ 100, "Unlock", "Prospector", 6, "StaleRevision" },
				{ 100, "Unknown", "", 7, "InvalidAction" },
				{ 100, "LuckyReroll", "", 7, "LuckyUnavailable" },
			}
		do
			local d = fixture(v[1])
			local before = copy(d)
			local ok, reason = Rules.TryShopMutation(d, v[2], v[3], v[4], 1, false, function()
				error("Unexpected RNG")
			end)
			assert(not ok and reason == v[5] and equal(d, before), tostring(reason))
		end
		for _, bad in { math.huge, -math.huge, 0 / 0, -1, 1.5 } do
			local d = fixture(bad)
			local before = copy(d)
			local ok, reason = Rules.TryShopMutation(d, "Reroll", "", 7, 1, false, function()
				error("Unexpected RNG")
			end)
			assert(not ok and reason == "InvalidProfile" and equal(d, before))
		end
		for _, field in { "Revision", "Equipped", "Owned" } do
			local d = fixture(100)
			d.Classes[field] = if field == "Revision" then math.huge else false
			local before = copy(d)
			assert(not Rules.TryShopMutation(d, "Reroll", "", 7, 1, false, function()
				error("Unexpected RNG")
			end))
			assert(equal(d, before))
		end
	end)
	case("malformed_profile_fields_do_not_mutate", function()
		for _, bad in { "Unknown", "Medic", "" } do
			local d = fixture(100)
			d.Classes.Equipped = bad
			local before = copy(d)
			local ok, code = Rules.TryShopMutation(d, "Reroll", "", 7, 1, false, function()
				return 0
			end)
			assert(not ok and code == "InvalidProfile" and equal(d, before))
		end
		local d = fixture(100)
		d.Classes.Owned.Prospector = "true"
		local before = copy(d)
		assert(not Rules.TryShopMutation(d, "Reroll", "", 7, 1, false, function()
			return 0
		end))
		assert(equal(d, before))
	end)
	case("stock_and_owned_boundaries", function()
		local d = fixture(100)
		d.ClassShop.Available.Prospector = false
		local before = copy(d)
		local ok, reason = Rules.TryShopMutation(d, "Unlock", "Prospector", 7, 1, false, function()
			return 0
		end)
		assert(not ok and reason == "NoStock" and equal(d, before))
		d.ClassShop.Day = 1
		before = copy(d)
		ok, reason = Rules.TryShopMutation(d, "Unlock", "Prospector", 7, 1, false, function()
			return 0
		end)
		assert(not ok and reason == "StockExpired" and equal(d, before))
		d.Classes.Owned.Prospector = true
		d.ClassShop = nil
		assert(Rules.TryShopMutation(d, "Equip", "Prospector", 7, 1, false, function()
			return 0
		end))
	end)
	case("refresh_and_reroll_revision", function()
		local d = fixture(25)
		local before = copy(d)
		assert(not Rules.TryShopMutation(d, "Refresh", "", 7, 1, false, function()
			error("Unexpected RNG")
		end))
		assert(equal(d, before))
		assert(Rules.TryShopMutation(d, "Refresh", "", 7, 3 * 86400, false, function()
			return 0
		end))
		assert(d.ClassShop.Day == 3 and d.ClassShop.RollSerial == 2 and d.Classes.Revision == 8)
		assert(Rules.TryShopMutation(d, "Reroll", "", 8, 3 * 86400, false, function()
			return 0
		end))
		assert(
			d.Currencies.StarDust == 0
				and d.ClassShop.Day == 3
				and d.ClassShop.RollSerial == 3
				and d.Classes.Revision == 9
		)
		d.Currencies.StarDust = 0
		local ok, code = Rules.TryShopMutation(d, "LuckyReroll", "", 9, 3 * 86400, true, function()
			return 0.8
		end)
		assert(
			ok
				and code == "LuckyRerolled"
				and d.ClassShop.Available.Prospector
				and d.Classes.Revision == 10
				and d.Currencies.StarDust == 0
		)
	end)
	case("malformed_stock_is_uninitialized", function()
		for _, v in
			{
				false,
				{},
				{ Day = 0, RollSerial = 1, Available = { Astronaut = true } },
				{ Day = math.huge, RollSerial = 1, Available = { Astronaut = true, Prospector = true } },
				{ Day = 0, RollSerial = 0 / 0, Available = { Astronaut = true, Prospector = true } },
			}
		do
			assert(Stock.Normalize(v).Day == -1)
		end
		local d = fixture(100)
		local normalized = Stock.Normalize(d.ClassShop)
		assert(Stock.IsCurrent(normalized, 1))
		assert(not Stock.IsCurrent(normalized, 86400))
		normalized.Available.Prospector = false
		assert(d.ClassShop.Available.Prospector)
	end)
	return { casesTested = count }
end
return Tests
