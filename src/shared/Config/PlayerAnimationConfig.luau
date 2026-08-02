--!strict

export type AnimationSlot =
	"Idle"
	| "IdleAlt"
	| "Walk"
	| "Run"
	| "Sprint"
	| "Jump"
	| "Fall"
	| "Land"
	| "CrouchIdle"
	| "CrouchWalk"
	| "Interact"
	| "PickaxeSwing"
	| "SpaceKnifeSwing"
	| "Damage"
	| "Death"
	| "Climb"
	| "Swim"
	| "SwimIdle"

type AnimationIdValue = string | number

-- Paste either the numeric asset ID or a full rbxassetid:// value here.
-- Leave a value blank to keep the fallback behavior documented below.
local OVERRIDES: { [AnimationSlot]: AnimationIdValue } = {
	Idle = "rbxassetid://137027719381059",
	IdleAlt = "rbxassetid://102539063785572",
	Walk = "rbxassetid://123893680459714",
	Run = "",
	Sprint = "rbxassetid://98875268491792",
	Jump = "",
	Fall = "rbxassetid://114015391604044",
	Land = "rbxassetid://111210320656711",
	CrouchIdle = "",
	CrouchWalk = "",
	Interact = "",
	PickaxeSwing = "rbxassetid://116308662656774",
	SpaceKnifeSwing = "rbxassetid://116308662656774",
	Damage = "",
	Death = "",

	-- These are included so the standard Roblox Animate script always remains complete.
	Climb = "",
	Swim = "",
	SwimIdle = "",
}

local DEFAULTS: { [AnimationSlot]: string } = {
	Idle = "rbxassetid://507766666",
	IdleAlt = "rbxassetid://507766951",
	Walk = "rbxassetid://507777826",
	Run = "rbxassetid://507767714",
	Jump = "rbxassetid://507765000",
	Fall = "rbxassetid://507767968",
	PickaxeSwing = "rbxassetid://126022285109645",
	SpaceKnifeSwing = "rbxassetid://126022285109645",
	Climb = "rbxassetid://507765644",
	Swim = "rbxassetid://507784897",
	SwimIdle = "rbxassetid://507785072",
}

-- Sprint and crouch remain usable while their custom clips are still blank.
local FALLBACK_SLOTS: { [AnimationSlot]: AnimationSlot } = {
	IdleAlt = "Idle",
	Sprint = "Run",
	CrouchIdle = "Idle",
	CrouchWalk = "Walk",
}

local warnedInvalidSlots: { [AnimationSlot]: boolean } = {}

local function normalizeId(value: AnimationIdValue): string?
	if type(value) == "number" then
		if value <= 0 or value ~= value then
			return nil
		end
		return `rbxassetid://{math.floor(value)}`
	end

	local trimmed = string.match(value, "^%s*(.-)%s*$") or ""
	if trimmed == "" then
		return nil
	end
	if string.match(trimmed, "^%d+$") then
		return `rbxassetid://{trimmed}`
	end

	local assetDigits = string.match(trimmed, "^rbxassetid://(%d+)$")
	if assetDigits then
		return `rbxassetid://{assetDigits}`
	end
	return nil
end

local function getCustom(slot: AnimationSlot): string?
	local rawValue = OVERRIDES[slot]
	local animationId = normalizeId(rawValue)
	if animationId == nil and rawValue ~= "" and not warnedInvalidSlots[slot] then
		warnedInvalidSlots[slot] = true
		warn(`[PlayerAnimationConfig] Ignoring invalid {slot} animation ID; using its fallback`)
	end
	return animationId
end

local function resolve(slot: AnimationSlot): string?
	local custom = getCustom(slot)
	if custom then
		return custom
	end

	local fallbackSlot = FALLBACK_SLOTS[slot] :: AnimationSlot?
	if fallbackSlot then
		local fallbackCustom = getCustom(fallbackSlot :: AnimationSlot)
		if fallbackCustom then
			return fallbackCustom
		end
	end

	local default = DEFAULTS[slot]
	if default then
		return default
	end
	return if fallbackSlot then resolve(fallbackSlot :: AnimationSlot) else nil
end

local PlayerAnimationConfig = {
	Overrides = table.freeze(OVERRIDES),
	Defaults = table.freeze(DEFAULTS),
	GetCustom = getCustom,
	Resolve = resolve,
}

return table.freeze(PlayerAnimationConfig)
