--!strict

export type RunResult = "Won" | "Lost" | "Departed"

export type PendingRunRecap = {
	runId: string,
	result: RunResult,
	dayReached: number,
	astronautsRescued: number,
	enemiesDefeated: number,
	starDust: number,
	occurredAt: number,
}

export type SettlementReceipt = {
	kind: string,
	version: number,
	runId: string,
	result: RunResult,
	dayReached: number,
	astronautsRescued: number,
	enemiesDefeated: number,
	starDust: number,
	pendingRunRecap: PendingRunRecap?,
}

local RUN_ID_LIMIT = 96
local MAX_UINT8 = 255
local MAX_UINT16 = 65535
local MAX_UINT32 = 4_000_000_000

local RunSettlementRules = {}

local function isBoundedInteger(value: any, minimum: number, maximum: number): boolean
	return type(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value % 1 == 0
		and value >= minimum
		and value <= maximum
end

local function isRunId(value: any): boolean
	return type(value) == "string" and #value > 0 and #value <= RUN_ID_LIMIT
end

local function isResult(value: any): boolean
	return value == "Won" or value == "Lost" or value == "Departed"
end

function RunSettlementRules.NormalizePendingRunRecap(value: any): PendingRunRecap?
	if type(value) ~= "table" then
		return nil
	end
	local recap = value :: { [string]: any }
	if
		not isRunId(recap.runId)
		or not isResult(recap.result)
		or not isBoundedInteger(recap.dayReached, 1, MAX_UINT16)
		or not isBoundedInteger(recap.astronautsRescued, 0, MAX_UINT8)
		or not isBoundedInteger(recap.enemiesDefeated, 0, MAX_UINT32)
		or not isBoundedInteger(recap.starDust, 0, MAX_UINT32)
		or not isBoundedInteger(recap.occurredAt, 1, MAX_UINT32)
	then
		return nil
	end
	return {
		runId = recap.runId,
		result = recap.result,
		dayReached = recap.dayReached,
		astronautsRescued = recap.astronautsRescued,
		enemiesDefeated = recap.enemiesDefeated,
		starDust = recap.starDust,
		occurredAt = recap.occurredAt,
	}
end

function RunSettlementRules.NormalizeSettlementReceipt(value: any): SettlementReceipt?
	if type(value) ~= "table" then
		return nil
	end
	local receipt = value :: { [string]: any }
	if
		receipt.kind ~= "RunSettlement"
		or (receipt.version ~= 1 and receipt.version ~= 2)
		or not isRunId(receipt.runId)
		or not isResult(receipt.result)
		or not isBoundedInteger(receipt.dayReached, 1, MAX_UINT16)
		or not isBoundedInteger(receipt.astronautsRescued, 0, MAX_UINT8)
		or not isBoundedInteger(receipt.enemiesDefeated, 0, MAX_UINT32)
		or not isBoundedInteger(receipt.starDust, 0, MAX_UINT32)
	then
		return nil
	end
	if receipt.version == 1 and receipt.result == "Departed" then
		return nil
	end

	local pendingRunRecap: PendingRunRecap? = nil
	if receipt.pendingRunRecap ~= nil then
		pendingRunRecap = RunSettlementRules.NormalizePendingRunRecap(receipt.pendingRunRecap)
		if
			pendingRunRecap == nil
			or pendingRunRecap.runId ~= receipt.runId
			or pendingRunRecap.result ~= receipt.result
			or pendingRunRecap.dayReached ~= receipt.dayReached
			or pendingRunRecap.astronautsRescued ~= receipt.astronautsRescued
			or pendingRunRecap.enemiesDefeated ~= receipt.enemiesDefeated
			or pendingRunRecap.starDust ~= receipt.starDust
		then
			return nil
		end
	end
	if receipt.result == "Departed" and (receipt.version ~= 2 or pendingRunRecap == nil) then
		return nil
	end

	return {
		kind = "RunSettlement",
		version = receipt.version,
		runId = receipt.runId,
		result = receipt.result,
		dayReached = receipt.dayReached,
		astronautsRescued = receipt.astronautsRescued,
		enemiesDefeated = receipt.enemiesDefeated,
		starDust = receipt.starDust,
		pendingRunRecap = pendingRunRecap,
	}
end

function RunSettlementRules.CreateReceipt(
	runId: string,
	result: RunResult,
	dayReached: number,
	astronautsRescued: number,
	enemiesDefeated: number,
	starDust: number,
	occurredAt: number
): SettlementReceipt
	local recap: PendingRunRecap = {
		runId = runId,
		result = result,
		dayReached = math.clamp(math.floor(dayReached), 1, MAX_UINT16),
		astronautsRescued = math.clamp(math.floor(astronautsRescued), 0, MAX_UINT8),
		enemiesDefeated = math.clamp(math.floor(enemiesDefeated), 0, MAX_UINT32),
		starDust = math.clamp(math.floor(starDust), 0, MAX_UINT32),
		occurredAt = math.clamp(math.floor(occurredAt), 1, MAX_UINT32),
	}
	return {
		kind = "RunSettlement",
		version = if result == "Departed" then 2 else 1,
		runId = recap.runId,
		result = recap.result,
		dayReached = recap.dayReached,
		astronautsRescued = recap.astronautsRescued,
		enemiesDefeated = recap.enemiesDefeated,
		starDust = recap.starDust,
		pendingRunRecap = recap,
	}
end

function RunSettlementRules.CreateDepartureReceipt(
	runId: string,
	dayReached: number,
	astronautsRescued: number,
	enemiesDefeated: number,
	starDust: number,
	occurredAt: number
): SettlementReceipt
	return RunSettlementRules.CreateReceipt(
		runId,
		"Departed",
		dayReached,
		astronautsRescued,
		enemiesDefeated,
		starDust,
		occurredAt
	)
end

function RunSettlementRules.CreateLegacyDepartureSettlementReceipt(departure: SettlementReceipt): SettlementReceipt
	return {
		kind = "RunSettlement",
		version = 1,
		runId = departure.runId,
		result = "Lost",
		dayReached = departure.dayReached,
		astronautsRescued = departure.astronautsRescued,
		enemiesDefeated = departure.enemiesDefeated,
		starDust = departure.starDust,
		pendingRunRecap = nil,
	}
end

return table.freeze(RunSettlementRules)
