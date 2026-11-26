--!strict

export type Participant = { acquired: boolean, departed: boolean }
export type Receipt = { crafterUserId: number, physicalId: string?, redeemed: boolean }
export type State = {
	participants: { [number]: Participant },
	receipts: { [string]: Receipt },
	receiptOrder: { string },
}
export type Counts = { unacquired: number, outstanding: number, unfunded: number, physical: number }

local BraceletOnboardingRules = {}

function BraceletOnboardingRules.NewState(userIds: { number }): State
	local state: State = { participants = {}, receipts = {}, receiptOrder = {} }
	for _, userId in userIds do
		state.participants[userId] = { acquired = false, departed = false }
	end
	return state
end

-- `granted`: the bracelet is handed out on arrival, so its recipe is never offered and
-- nothing waits for it (spec starter-bracelet-and-replay).
function BraceletOnboardingRules.IsRecipeAllowed(
	acquired: boolean,
	recipeId: string,
	braceletRecipeId: string,
	granted: boolean?
): boolean
	if granted == true then
		return recipeId ~= braceletRecipeId
	end
	return acquired or recipeId == braceletRecipeId
end

function BraceletOnboardingRules.GetReservedCoal(
	unacquiredCount: number,
	outstandingPaidCount: number,
	coalPerBracelet: number
): number
	return coalPerBracelet * math.max(0, unacquiredCount - outstandingPaidCount)
end

function BraceletOnboardingRules.CanSpendCoal(coalCount: number, spend: number, reserved: number): boolean
	return spend >= 0 and coalCount - spend >= reserved
end

function BraceletOnboardingRules.GetCounts(state: State): Counts
	local unacquired, outstanding, physical = 0, 0, 0
	for _, participant in state.participants do
		if not participant.acquired and not participant.departed then
			unacquired += 1
		end
	end
	for _, receipt in state.receipts do
		if not receipt.redeemed then
			outstanding += 1
			if receipt.physicalId ~= nil then
				physical += 1
			end
		end
	end
	return {
		unacquired = unacquired,
		outstanding = outstanding,
		unfunded = math.max(0, unacquired - outstanding),
		physical = physical,
	}
end

function BraceletOnboardingRules.RecordAcquired(state: State, userId: number): boolean
	local participant = state.participants[userId]
	if participant == nil or participant.departed or participant.acquired then
		return false
	end
	participant.acquired = true
	return true
end

function BraceletOnboardingRules.RemoveParticipant(state: State, userId: number): boolean
	local participant = state.participants[userId]
	if participant == nil or participant.departed then
		return false
	end
	participant.departed = true
	return true
end

function BraceletOnboardingRules.TryPurchase(
	state: State,
	receiptId: string,
	crafterUserId: number,
	physicalId: string
): boolean
	local crafter = state.participants[crafterUserId]
	if
		receiptId == ""
		or physicalId == ""
		or state.receipts[receiptId] ~= nil
		or crafter == nil
		or crafter.departed
		or BraceletOnboardingRules.GetCounts(state).unfunded <= 0
	then
		return false
	end
	state.receipts[receiptId] = { crafterUserId = crafterUserId, physicalId = physicalId, redeemed = false }
	table.insert(state.receiptOrder, receiptId)
	return true
end

function BraceletOnboardingRules.MarkOutputMissing(state: State, receiptId: string, physicalId: string): boolean
	local receipt = state.receipts[receiptId]
	if receipt == nil or receipt.redeemed or receipt.physicalId ~= physicalId then
		return false
	end
	receipt.physicalId = nil
	return true
end

function BraceletOnboardingRules.BindOutput(state: State, receiptId: string, physicalId: string): boolean
	local receipt = state.receipts[receiptId]
	if receipt == nil or receipt.redeemed or receipt.physicalId ~= nil or physicalId == "" then
		return false
	end
	receipt.physicalId = physicalId
	return true
end

function BraceletOnboardingRules.GetNextMissingReceiptId(state: State): string?
	local counts = BraceletOnboardingRules.GetCounts(state)
	if counts.physical >= counts.unacquired then
		return nil
	end
	for _, receiptId in state.receiptOrder do
		local receipt = state.receipts[receiptId]
		if not receipt.redeemed and receipt.physicalId == nil then
			return receiptId
		end
	end
	return nil
end

function BraceletOnboardingRules.CanRedeem(state: State, receiptId: string, userId: number, physicalId: string): boolean
	local participant = state.participants[userId]
	local receipt = state.receipts[receiptId]
	return participant ~= nil
		and not participant.departed
		and not participant.acquired
		and receipt ~= nil
		and not receipt.redeemed
		and receipt.physicalId == physicalId
end

-- Eligibility is checked before the no-yield equipment operation. The successful
-- operation may publish acquisition before this receipt is retired.
function BraceletOnboardingRules.RedeemReceipt(state: State, receiptId: string, physicalId: string): boolean
	local receipt = state.receipts[receiptId]
	if receipt == nil or receipt.redeemed or receipt.physicalId ~= physicalId then
		return false
	end
	receipt.redeemed = true
	receipt.physicalId = nil
	return true
end

return table.freeze(BraceletOnboardingRules)
