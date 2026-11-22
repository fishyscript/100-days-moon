--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local IndexRules = require(ReplicatedStorage.Shared.Modules.IndexRules)

local ProfileMutationRules = {}

function ProfileMutationRules.HasGrant(data: any, grantId: string): boolean
	return data.Unlocks[`Grant:{grantId}`] == true
end

function ProfileMutationRules.HasSettlement(data: any, runId: string): boolean
	return table.find(data.RecentSettledRunIds, runId) ~= nil
end

function ProfileMutationRules.HasAcknowledgedRunRecap(data: any, runId: string): boolean
	return table.find(data.RecentAcknowledgedRunRecapIds, runId) ~= nil
end

local function pendingRecapMatches(left: any, right: any): boolean
	return left ~= nil
		and right ~= nil
		and left.runId == right.runId
		and left.result == right.result
		and left.dayReached == right.dayReached
		and left.astronautsRescued == right.astronautsRescued
		and left.enemiesDefeated == right.enemiesDefeated
		and left.starDust == right.starDust
		and left.occurredAt == right.occurredAt
end

local function applyPendingRunRecap(data: any, receipt: any): boolean
	local incoming = receipt.pendingRunRecap
	if incoming == nil or ProfileMutationRules.HasAcknowledgedRunRecap(data, incoming.runId) then
		return false
	end
	local current = data.PendingRunRecap
	if pendingRecapMatches(current, incoming) or (current ~= nil and current.runId == incoming.runId) then
		return false
	end
	if
		current ~= nil
		and (
			current.occurredAt > incoming.occurredAt
			or (current.occurredAt == incoming.occurredAt and current.runId > incoming.runId)
		)
	then
		return false
	end
	data.PendingRunRecap = table.clone(incoming)
	return true
end

function ProfileMutationRules.ApplySettlement(data: any, receipt: any, ledgerLimit: number): boolean
	local recapChanged = applyPendingRunRecap(data, receipt)
	if ProfileMutationRules.HasSettlement(data, receipt.runId) then
		return recapChanged
	end

	table.insert(data.RecentSettledRunIds, 1, receipt.runId)
	while #data.RecentSettledRunIds > ledgerLimit do
		table.remove(data.RecentSettledRunIds)
	end
	data.Currencies.StarDust += receipt.starDust
	data.Stats.RunsPlayed += 1
	if receipt.result == "Won" then
		data.Stats.Wins += 1
	end
	data.Stats.BestDay = math.max(data.Stats.BestDay, receipt.dayReached)
	data.Stats.TotalAstronautsReturned += receipt.astronautsRescued
	data.Stats.TotalEnemyKills += receipt.enemiesDefeated
	return true
end

function ProfileMutationRules.AcknowledgePendingRunRecap(data: any, runId: string, ledgerLimit: number): boolean
	local recap = data.PendingRunRecap
	if recap == nil or recap.runId ~= runId then
		return false
	end
	data.PendingRunRecap = nil
	if not ProfileMutationRules.HasAcknowledgedRunRecap(data, runId) then
		table.insert(data.RecentAcknowledgedRunRecapIds, 1, runId)
		while #data.RecentAcknowledgedRunRecapIds > ledgerLimit do
			table.remove(data.RecentAcknowledgedRunRecapIds)
		end
	end
	return true
end

function ProfileMutationRules.GrantStarDustOnce(data: any, grantId: string, amount: number): boolean
	local ledgerKey = `Grant:{grantId}`
	if ProfileMutationRules.HasGrant(data, grantId) then
		return false
	end
	data.Unlocks[ledgerKey] = true
	data.Currencies.StarDust += amount
	return true
end

-- Clears an Index entry's NEW tag and, the first time the entry is opened at its current stage,
-- pays `coins` through the once-only grant ledger. Both happen in this one call, so they always
-- save together: a lost save restores the NEW tag with the coins unpaid
-- (docs/specs/economy-rebalance.md). Returns whether the tag changed and the Coins paid.
function ProfileMutationRules.MarkIndexSeen(data: any, entryId: string, coins: number): (boolean, number)
	local index = data.Index
	local stage = IndexRules.GetStage(index, entryId)
	if not IndexRules.MarkSeen(index, entryId) then
		return false, 0
	end
	index.Revision += 1
	local grantId = IndexRules.GetRewardGrantId(entryId, stage)
	local amount = if coins == coins and coins > 0 and coins % 1 == 0 then coins else 0
	if amount > 0 and grantId ~= nil and ProfileMutationRules.GrantStarDustOnce(data, grantId, amount) then
		return true, amount
	end
	return true, 0
end

-- The player skipped the tutorial (docs/specs/skip-tutorial.md). The reward stays Granted only when
-- it was paid; otherwise it is Forfeited, the same rule ApplyTutorialFirstContact and load
-- normalization apply to a Skipped record. Returns whether anything changed.
function ProfileMutationRules.ApplyTutorialSkip(data: any, rewardGrantId: string): boolean
	local tutorial = data.Tutorial
	if tutorial.Status == "Skipped" then
		return false
	end
	tutorial.Status = "Skipped"
	tutorial.RewardState = if ProfileMutationRules.HasGrant(data, rewardGrantId) then "Granted" else "Forfeited"
	return true
end

function ProfileMutationRules.ApplyTutorialFirstContact(
	data: any,
	tutorialVersion: number,
	completedMask: number,
	firstContactObservationBit: number,
	rewardGrantId: string,
	rewardAmount: number
): (boolean, boolean)
	local tutorial = data.Tutorial
	local changed = false

	if tutorial.Version ~= tutorialVersion then
		tutorial.Version = tutorialVersion
		changed = true
	end
	if tutorial.FirstContactComplete ~= true then
		tutorial.FirstContactComplete = true
		changed = true
	end
	local nextObservedMask = bit32.bor(tutorial.ObservedMask, firstContactObservationBit)
	if tutorial.ObservedMask ~= nextObservedMask then
		tutorial.ObservedMask = nextObservedMask
		changed = true
	end
	if tutorial.CompletedMask ~= completedMask then
		tutorial.CompletedMask = completedMask
		changed = true
	end

	if tutorial.Status == "Skipped" then
		local skippedRewardState = if ProfileMutationRules.HasGrant(data, rewardGrantId) then "Granted" else "Forfeited"
		if tutorial.RewardState ~= skippedRewardState then
			tutorial.RewardState = skippedRewardState
			changed = true
		end
		return changed, false
	end

	if tutorial.Status ~= "Completed" then
		tutorial.Status = "Completed"
		changed = true
	end
	local rewardGranted = ProfileMutationRules.GrantStarDustOnce(data, rewardGrantId, rewardAmount)
	if rewardGranted then
		changed = true
	end
	if tutorial.RewardState ~= "Granted" then
		tutorial.RewardState = "Granted"
		changed = true
	end
	return changed, rewardGranted
end

return table.freeze(ProfileMutationRules)
