--!strict

local FirstContactPresentationRules = {}

function FirstContactPresentationRules.ShouldAcceptEvent(
	state: string,
	activeState: string,
	completeState: string,
	ageSeconds: number,
	staleAfterSeconds: number
): boolean
	return (state == activeState or state == completeState) and ageSeconds <= staleAfterSeconds
end

return table.freeze(FirstContactPresentationRules)
