--!strict

export type AttackMode = "Melee" | "Projectile"

local EnemyCoordinationRules = {}

function EnemyCoordinationRules.CanStartPlayerAttack(
	attackMode: AttackMode,
	meleeAttackers: number,
	rangedAttackers: number,
	now: number,
	lastAnyAttackAt: number,
	lastMeleeAttackAt: number,
	lastRangedAttackAt: number,
	maxMeleeAttackers: number,
	maxRangedAttackers: number,
	maxTotalAttackers: number,
	anyAttackSpacingSeconds: number,
	meleeAttackSpacingSeconds: number,
	rangedAttackSpacingSeconds: number
): boolean
	if meleeAttackers + rangedAttackers >= maxTotalAttackers then
		return false
	end
	if now - lastAnyAttackAt < anyAttackSpacingSeconds then
		return false
	end
	if attackMode == "Projectile" then
		return rangedAttackers < maxRangedAttackers and now - lastRangedAttackAt >= rangedAttackSpacingSeconds
	end
	return meleeAttackers < maxMeleeAttackers and now - lastMeleeAttackAt >= meleeAttackSpacingSeconds
end

function EnemyCoordinationRules.IsMeleeLeaseValid(
	isEligible: boolean,
	targetMatches: boolean,
	isActivelyAttacking: boolean,
	now: number,
	leaseUntil: number
): boolean
	return isEligible and targetMatches and (isActivelyAttacking or now < leaseUntil)
end

function EnemyCoordinationRules.CanAcquireMeleeLease(
	activeLeaseCount: number,
	unleasedCandidateRank: number,
	maxMeleeAttackers: number
): boolean
	local availableSlots = math.max(0, maxMeleeAttackers - activeLeaseCount)
	return unleasedCandidateRank >= 1 and unleasedCandidateRank <= availableSlots
end

return table.freeze(EnemyCoordinationRules)
