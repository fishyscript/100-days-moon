--!strict

-- What the store key (F, and gamepad X while the bracelet is held) does
-- (spec starter-bracelet-and-replay, part 2). One key both stores and takes out.
export type Carrying = "None" | "Storable" | "Other"
export type Action = "StoreCarried" | "StoreAimed" | "TakeOut"

local SackInputRules = {}

-- `aimedStorable` is a storable ground item under the desktop aim; `sackCount` is the
-- bracelet's item count (a bad value reads as empty). Nil means the key does nothing.
function SackInputRules.ResolveStoreKey(
	sackEquipped: boolean,
	carrying: Carrying,
	aimedStorable: boolean,
	sackCount: unknown
): Action?
	if not sackEquipped then
		return nil
	elseif carrying == "Storable" then
		return "StoreCarried"
	elseif carrying == "Other" then
		-- Carrying something that can't go in the bracelet: don't drop a stored item on top of it.
		return nil
	elseif aimedStorable then
		return "StoreAimed"
	elseif type(sackCount) == "number" and sackCount == sackCount and sackCount >= 1 then
		return "TakeOut"
	end
	return nil
end

return table.freeze(SackInputRules)
