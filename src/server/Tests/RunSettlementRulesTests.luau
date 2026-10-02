--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RunSettlementRules = require(ReplicatedStorage.Shared.Modules.RunSettlementRules)

export type TestReport = {
	receiptsTested: number,
	rejectionsTested: number,
}

local RunSettlementRulesTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[RunSettlementRulesTests] {message}`, 3)
	end
end

function RunSettlementRulesTests.Run(): TestReport
	local departure = RunSettlementRules.CreateDepartureReceipt("run-departed", 8, 2, 5, 30, 1_800_000_000)
	local normalized = RunSettlementRules.NormalizeSettlementReceipt(departure)
	expect(normalized ~= nil, "valid departure receipt was rejected")
	expect(normalized ~= nil and normalized.result == "Departed", "departure result was not preserved")
	expect(
		normalized ~= nil and normalized.pendingRunRecap ~= nil and normalized.pendingRunRecap.runId == normalized.runId,
		"departure recap was not preserved"
	)
	local legacyDeparture = RunSettlementRules.CreateLegacyDepartureSettlementReceipt(departure)
	expect(legacyDeparture.version == 1 and legacyDeparture.result == "Lost", "legacy departure envelope is invalid")
	expect(
		legacyDeparture.runId == departure.runId and legacyDeparture.starDust == departure.starDust,
		"legacy departure envelope changed settlement identity"
	)

	local legacy = {
		kind = "RunSettlement",
		version = 1,
		runId = "legacy-terminal",
		result = "Lost",
		dayReached = 4,
		astronautsRescued = 1,
		enemiesDefeated = 3,
		starDust = 12,
	}
	expect(RunSettlementRules.NormalizeSettlementReceipt(legacy) ~= nil, "legacy terminal receipt was rejected")
	for _, result in { "Won", "Lost" } do
		local receipt =
			RunSettlementRules.CreateReceipt("terminal-" .. result, result :: any, 12, 3, 9, 55, 1_800_000_001)
		local terminal = RunSettlementRules.NormalizeSettlementReceipt(receipt)
		expect(terminal ~= nil and terminal.result == result, "terminal receipt was rejected")
		expect(
			terminal ~= nil and terminal.pendingRunRecap ~= nil and terminal.pendingRunRecap.result == result,
			"terminal run did not retain its lobby recap"
		)
	end

	local mismatched = table.clone(departure)
	local mismatchedRecap = table.clone(departure.pendingRunRecap :: RunSettlementRules.PendingRunRecap)
	mismatchedRecap.runId = "forged-run"
	mismatched.pendingRunRecap = mismatchedRecap
	expect(RunSettlementRules.NormalizeSettlementReceipt(mismatched) == nil, "mismatched recap passed validation")

	local forgedV1Departure = table.clone(departure)
	forgedV1Departure.version = 1
	expect(RunSettlementRules.NormalizeSettlementReceipt(forgedV1Departure) == nil, "v1 departure receipt passed")

	local missingRecap = table.clone(departure)
	missingRecap.pendingRunRecap = nil
	expect(RunSettlementRules.NormalizeSettlementReceipt(missingRecap) == nil, "departure without recap passed")

	local fractionalReward = table.clone(departure)
	fractionalReward.starDust = 1.5
	expect(RunSettlementRules.NormalizeSettlementReceipt(fractionalReward) == nil, "fractional reward passed")

	local report: TestReport = table.freeze({
		receiptsTested = 5,
		rejectionsTested = 4,
	})
	print(
		`[RunSettlementRulesTests] Passed {report.receiptsTested} receipts and {report.rejectionsTested} rejection cases`
	)
	return report
end

return table.freeze(RunSettlementRulesTests)
