--!strict

local CraftingOutputRules = {}

function CraftingOutputRules.ShouldFreeSlot(ready: boolean, state: any): boolean
	return ready and state == "Dragged"
end

function CraftingOutputRules.CanUseDragAuthorization(
	authorizedUserId: number,
	playerUserId: number,
	authorized: boolean,
	isAliveInRun: boolean,
	cinematicActive: boolean
): boolean
	return authorized
		and authorizedUserId > 0
		and authorizedUserId == playerUserId
		and isAliveInRun
		and not cinematicActive
end

return table.freeze(CraftingOutputRules)
