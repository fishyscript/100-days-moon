--!strict

local CraftingOutputRules = {}

function CraftingOutputRules.MatchesOutput(activeOutputId: string?, feedbackOutputId: string): boolean
	return activeOutputId ~= nil and activeOutputId ~= "" and activeOutputId == feedbackOutputId
end

function CraftingOutputRules.HasDragEnded(
	trackedItem: BasePart?,
	trackedRevision: number?,
	draggedItem: BasePart?,
	draggedRevision: number?
): boolean
	return trackedItem ~= nil
		and trackedRevision ~= nil
		and (draggedItem ~= trackedItem or draggedRevision ~= trackedRevision)
end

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
