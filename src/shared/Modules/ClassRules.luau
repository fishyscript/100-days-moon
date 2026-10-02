--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassConfig = require(ReplicatedStorage.Shared.Config.ClassConfig)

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

local function validMutableProfile(data: any): boolean
	return type(data) == "table"
		and type(data.Currencies) == "table"
		and type(data.Currencies.StarDust) == "number"
		and data.Currencies.StarDust == data.Currencies.StarDust
		and data.Currencies.StarDust >= 0
		and type(data.Classes) == "table"
		and type(data.Classes.Owned) == "table"
		and type(data.Classes.Equipped) == "string"
		and type(data.Classes.Revision) == "number"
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
