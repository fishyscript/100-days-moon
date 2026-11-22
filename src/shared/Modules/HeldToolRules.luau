--!strict

-- Hotbar tools you hold out and use with the primary action: the Repair Hammer and the Scanner
-- (docs/specs/playtest-2026-11-22-features.md, parts 2 and 3). Pure rules shared by
-- HeldToolSystem (server) and HeldToolController (client). No services.

local HeldToolRules = {}

export type Kind = "Hammer" | "Scanner"

export type RequestWindow = {
	startedAt: number,
	count: number,
}

local function isFinite(value: unknown): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- The held-tool kind of an item type, from HELD_TOOLS.ITEM_KINDS; nil for anything else.
function HeldToolRules.GetKind(itemType: unknown, kinds: { [string]: string }): Kind?
	if type(itemType) ~= "string" then
		return nil
	end
	local kind = kinds[itemType]
	if kind == "Hammer" then
		return "Hammer"
	elseif kind == "Scanner" then
		return "Scanner"
	end
	return nil
end

function HeldToolRules.IsHeldTool(itemType: unknown, kinds: { [string]: string }): boolean
	return HeldToolRules.GetKind(itemType, kinds) ~= nil
end

-- At most `maxPerSecond` requests in any one-second window per player. Returns whether this one
-- is allowed and the window to keep.
function HeldToolRules.AllowRequest(now: number, window: RequestWindow?, maxPerSecond: number): (boolean, RequestWindow)
	if not isFinite(now) or not isFinite(maxPerSecond) or maxPerSecond < 1 then
		return false, window or { startedAt = now, count = 0 }
	end
	if window == nil or now - window.startedAt >= 1 or now < window.startedAt then
		return true, { startedAt = now, count = 1 }
	end
	if window.count >= maxPerSecond then
		return false, window
	end
	return true, { startedAt = window.startedAt, count = window.count + 1 }
end

-- Whether a hammer swing repairs: an active generator level, damaged, within reach.
function HeldToolRules.CanHammerRepair(
	distance: number,
	rangeStuds: number,
	health: number,
	maxHealth: number,
	level: number,
	firstActiveLevel: number
): boolean
	return isFinite(distance)
		and isFinite(rangeStuds)
		and isFinite(health)
		and isFinite(maxHealth)
		and distance >= 0
		and distance <= rangeStuds
		and maxHealth > 0
		and health < maxHealth
		and level >= firstActiveLevel
end

-- Whole seconds left before a scanner is ready again (0 when ready); `readyAt` is server time.
function HeldToolRules.GetSecondsUntilReady(now: number, readyAt: unknown): number
	if not isFinite(now) or not isFinite(readyAt) then
		return 0
	end
	return math.max(0, math.ceil((readyAt :: number) - now))
end

-- The touch primary button's text for a held tool. `nearRepair` is the hammer's local guess that
-- a swing would repair; `secondsLeft` the scanner's recharge.
function HeldToolRules.GetTouchLabel(
	kind: Kind,
	labels: { REPAIR: string, SWING: string, SCAN: string, SCAN_RECHARGING_FORMAT: string },
	nearRepair: boolean,
	secondsLeft: number
): string
	if kind == "Hammer" then
		return if nearRepair then labels.REPAIR else labels.SWING
	end
	return if secondsLeft > 0 then string.format(labels.SCAN_RECHARGING_FORMAT, secondsLeft) else labels.SCAN
end

return table.freeze(HeldToolRules)
