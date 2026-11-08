--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassConfig = require(ReplicatedStorage.Shared.Config.ClassConfig)
local StockRules = require(ReplicatedStorage.Shared.Modules.ClassStockRules)
local ShopRules = require(ReplicatedStorage.Shared.Modules.ShopRules)
export type ShopAction = "Refresh" | "Unlock" | "Equip" | "Reroll" | "LuckyReroll"

export type ClassProfile = {
	Owned: { [string]: boolean },
	Equipped: string,
	Revision: number,
}

export type ClassSnapshot = {
	revision: number,
	equippedClassId: string,
	ownedClassIds: { string },
}

local UINT32_MAX = 4_294_967_295
local DEFAULT_CLASS_ID = ClassConfig.DEFAULT_CLASS_ID

local MutationResult = table.freeze({
	Unlocked = "Unlocked",
	Equipped = "Equipped",
	InvalidProfile = "InvalidProfile",
	InvalidClass = "InvalidClass",
	AlreadyOwned = "AlreadyOwned",
	InsufficientFunds = "InsufficientFunds",
	NotOwned = "NotOwned",
	AlreadyEquipped = "AlreadyEquipped",
	Busy = "Busy",
	StockRefreshed = "StockRefreshed",
	Rerolled = "Rerolled",
	LuckyRerolled = "LuckyRerolled",
	NoStock = "NoStock",
	StockExpired = "StockExpired",
	StaleRevision = "StaleRevision",
	LuckyUnavailable = "LuckyUnavailable",
	-- Paid random items are banned in the player's region (docs/specs/lobby-shop.md).
	RandomRestricted = "RandomRestricted",
	InvalidAction = "InvalidAction",
	StockCurrent = "StockCurrent",
})

local ClassRules = { MutationResult = MutationResult }

local function finiteInteger(value: any, minimum: number, maximum: number): number
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return minimum
	end
	return math.clamp(math.floor(value), minimum, maximum)
end

local function safePersistedId(value: any): boolean
	return type(value) == "string" and #value >= 1 and #value <= 64
end

function ClassRules.IsValidClassId(classId: any): boolean
	return type(classId) == "string" and ClassConfig.DEFINITIONS[classId] ~= nil
end

function ClassRules.IsShopClassId(classId: any): boolean
	return type(classId) == "string" and table.find(ClassConfig.SHOP_ORDER, classId) ~= nil
end

-- Earned outside the shop (ClassConfig.EXCLUSIVE_ORDER): never stocked or bought.
function ClassRules.IsExclusiveClassId(classId: any): boolean
	return type(classId) == "string" and table.find(ClassConfig.EXCLUSIVE_ORDER, classId) ~= nil
end

function ClassRules.NormalizeProfileClasses(value: any): ClassProfile
	local owned: { [string]: boolean } = {}
	local rawOwned = if type(value) == "table" then value.Owned else nil
	if type(rawOwned) == "table" then
		for classId, isOwned in rawOwned do
			if safePersistedId(classId) and isOwned == true then
				owned[classId] = true
			end
		end
	end
	owned[DEFAULT_CLASS_ID] = true

	local rawEquipped = if type(value) == "table" then value.Equipped else nil
	local equipped = if ClassRules.IsValidClassId(rawEquipped) and owned[rawEquipped]
		then rawEquipped
		else DEFAULT_CLASS_ID
	local revision = finiteInteger(if type(value) == "table" then value.Revision else nil, 0, UINT32_MAX)
	return { Owned = owned, Equipped = equipped, Revision = revision }
end

local function validInteger(value: any, maximum: number): boolean
	return type(value) == "number" and value == value and value >= 0 and value <= maximum and value % 1 == 0
end

local function validMutableProfile(data: any): boolean
	if
		not (
			type(data) == "table"
			and type(data.Currencies) == "table"
			and validInteger(data.Currencies.StarDust, 9_000_000_000_000)
			and type(data.Classes) == "table"
			and type(data.Classes.Owned) == "table"
			and validInteger(data.Classes.Revision, UINT32_MAX)
			and ClassRules.IsValidClassId(data.Classes.Equipped)
			and data.Classes.Owned[data.Classes.Equipped] == true
			and data.Classes.Owned[DEFAULT_CLASS_ID] == true
		)
	then
		return false
	end
	for id, owned in data.Classes.Owned do
		if not safePersistedId(id) or type(owned) ~= "boolean" then
			return false
		end
	end
	return true
end

local function advanceRevision(classes: ClassProfile)
	classes.Revision = (finiteInteger(classes.Revision, 0, UINT32_MAX) + 1) % (UINT32_MAX + 1)
end

function ClassRules.TryPurchase(data: any, classId: any): (boolean, string)
	if not validMutableProfile(data) then
		return false, MutationResult.InvalidProfile
	end
	if not ClassRules.IsValidClassId(classId) then
		return false, MutationResult.InvalidClass
	end

	local classes = data.Classes :: ClassProfile
	if classes.Owned[classId] == true then
		return false, MutationResult.AlreadyOwned
	end
	local definition = ClassConfig.DEFINITIONS[classId]
	local balance = finiteInteger(data.Currencies.StarDust, 0, 9_000_000_000_000)
	if balance < definition.cost then
		return false, MutationResult.InsufficientFunds
	end

	-- Currency, ownership, and revision are one non-yielding profile mutation.
	data.Currencies.StarDust = balance - definition.cost
	classes.Owned[classId] = true
	classes.Equipped = classId
	advanceRevision(classes)
	return true, MutationResult.Unlocked
end

function ClassRules.TryEquip(data: any, classId: any): (boolean, string)
	if not validMutableProfile(data) then
		return false, MutationResult.InvalidProfile
	end
	if not ClassRules.IsValidClassId(classId) then
		return false, MutationResult.InvalidClass
	end

	local classes = data.Classes :: ClassProfile
	if classes.Owned[classId] ~= true then
		return false, MutationResult.NotOwned
	end
	if classes.Equipped == classId then
		return false, MutationResult.AlreadyEquipped
	end
	classes.Equipped = classId
	advanceRevision(classes)
	return true, MutationResult.Equipped
end

-- A free unlock for a class earned outside the shop (Daily Rewards' Day 7). It owns the
-- class without equipping it; the player equips it from the class menu.
function ClassRules.TryGrant(data: any, classId: any): (boolean, string)
	if not validMutableProfile(data) then
		return false, MutationResult.InvalidProfile
	end
	if not ClassRules.IsValidClassId(classId) then
		return false, MutationResult.InvalidClass
	end
	local classes = data.Classes :: ClassProfile
	if classes.Owned[classId] == true then
		return false, MutationResult.AlreadyOwned
	end
	classes.Owned[classId] = true
	advanceRevision(classes)
	return true, MutationResult.Unlocked
end

-- All checks precede writes; refresh and paid commands are separate mutations.
function ClassRules.TryShopMutation(
	data: any,
	action: ShopAction,
	classId: string,
	expectedRevision: number,
	now: number,
	luckyAllowed: boolean,
	sample: () -> number,
	-- Rerolls are banned in the player's region (PolicyService, once known).
	restricted: boolean
): (boolean, string)
	if not validMutableProfile(data) or type(now) ~= "number" or now ~= now or now < 0 or now == math.huge then
		return false, MutationResult.InvalidProfile
	end
	if not validInteger(expectedRevision, UINT32_MAX) or expectedRevision ~= data.Classes.Revision then
		return false, MutationResult.StaleRevision
	end
	if
		action ~= "Refresh"
		and action ~= "Unlock"
		and action ~= "Equip"
		and action ~= "Reroll"
		and action ~= "LuckyReroll"
	then
		return false, MutationResult.InvalidAction
	end
	-- Only shop classes can be bought; any owned class can be equipped, including an
	-- exclusive one (TryEquip checks ownership).
	if action == "Unlock" and not ClassRules.IsShopClassId(classId) then
		return false, MutationResult.InvalidClass
	end
	if action == "Equip" and not ClassRules.IsValidClassId(classId) then
		return false, MutationResult.InvalidClass
	end
	-- Where paid random items are banned, rerolls are refused and every class
	-- can be bought whatever the stock (docs/specs/lobby-shop.md "Regions").
	-- A local, not an inline `and (a or b)`: that form mis-refines `action` for
	-- the rest of the function under the old type solver.
	local isRoll = action == "Reroll" or action == "LuckyReroll"
	if restricted and isRoll then
		return false, MutationResult.RandomRestricted
	end
	-- `luckyAllowed` is the free Studio test roll; published servers spend a
	-- Lucky Reroll the player bought.
	local spendsLucky = action == "LuckyReroll" and not luckyAllowed
	if spendsLucky and ShopRules.Normalize(data.Shop).LuckyRerolls < 1 then
		return false, MutationResult.LuckyUnavailable
	end
	local classes = data.Classes :: ClassProfile
	if action == "Equip" then
		return ClassRules.TryEquip(data, classId)
	end
	local stock = StockRules.Normalize(data.ClassShop)
	if action == "Refresh" then
		if StockRules.IsCurrent(stock, now) then
			return false, MutationResult.StockCurrent
		end
		data.ClassShop = StockRules.Roll(now, stock.RollSerial + 1, false, sample)
		advanceRevision(classes)
		return true, MutationResult.StockRefreshed
	end
	if action == "Unlock" and restricted then
		return ClassRules.TryPurchase(data, classId)
	end
	if not StockRules.IsCurrent(stock, now) then
		return false, MutationResult.StockExpired
	end
	if action == "Unlock" then
		if classes.Owned[classId] == true then
			return false, MutationResult.AlreadyOwned
		end
		if stock.Available[classId] ~= true then
			return false, MutationResult.NoStock
		end
		return ClassRules.TryPurchase(data, classId)
	end
	local cost = if action == "LuckyReroll" then 0 else ClassConfig.SHOP.REROLL_COST
	if data.Currencies.StarDust < cost then
		return false, MutationResult.InsufficientFunds
	end
	local rolled = StockRules.Roll(now, stock.RollSerial + 1, action == "LuckyReroll", sample)
	-- Spend last, after every check: it checks and writes in one step, so a
	-- refusal here leaves the profile untouched.
	if spendsLucky and not ShopRules.SpendLuckyReroll(data, restricted) then
		return false, MutationResult.LuckyUnavailable
	end
	data.Currencies.StarDust -= cost
	data.ClassShop = rolled
	advanceRevision(classes)
	return true, if action == "LuckyReroll" then MutationResult.LuckyRerolled else MutationResult.Rerolled
end

-- Any valid owned class, so an equipped exclusive class travels to runs as itself.
function ClassRules.GetEquippedClassId(classes: any): string
	if
		type(classes) == "table"
		and ClassRules.IsValidClassId(classes.Equipped)
		and type(classes.Owned) == "table"
		and classes.Owned[classes.Equipped] == true
	then
		return classes.Equipped
	end
	return DEFAULT_CLASS_ID
end

function ClassRules.GetOwnedClassIds(classes: any): { string }
	local owned: { string } = {}
	local rawOwned = if type(classes) == "table" then classes.Owned else nil
	for _, classId in ClassConfig.ORDER do
		if type(rawOwned) == "table" and rawOwned[classId] == true then
			table.insert(owned, classId)
		end
	end
	return owned
end

function ClassRules.GetSnapshot(classes: any): ClassSnapshot
	return {
		revision = finiteInteger(if type(classes) == "table" then classes.Revision else nil, 0, UINT32_MAX),
		equippedClassId = ClassRules.GetEquippedClassId(classes),
		ownedClassIds = ClassRules.GetOwnedClassIds(classes),
	}
end

function ClassRules.GetModifier(classId: any, modifierId: string): number
	local defaultValue = ClassConfig.MODIFIER_DEFAULTS[modifierId]
	if defaultValue == nil then
		return 1
	end
	local definition = if ClassRules.IsValidClassId(classId) then ClassConfig.DEFINITIONS[classId] else nil
	return if definition then definition.modifiers[modifierId] or defaultValue else defaultValue
end

return table.freeze(ClassRules)
