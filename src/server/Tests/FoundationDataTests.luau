--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunSettlementRules = require(ReplicatedStorage.Shared.Modules.RunSettlementRules)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local ProfileMutationRules = require(ServerScriptService.ServerShared.Data.ProfileMutationRules)
local ProfileTemplate = require(ServerScriptService.ServerShared.Data.ProfileTemplate)

export type TestReport = {
	settlementsTested: number,
	grantCasesTested: number,
	ledgerBoundaryCasesTested: number,
	receiptCasesTested: number,
	recapCasesTested: number,
	tutorialCompletionCasesTested: number,
}

local FoundationDataTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[FoundationDataTests] {message}`, 3)
	end
end

local function receipt(runId: string, result: string, starDust: number): any
	return {
		kind = "RunSettlement",
		version = 1,
		runId = runId,
		result = result,
		dayReached = if result == "Won" then 100 else 12,
		astronautsRescued = 2,
		enemiesDefeated = 4,
		starDust = starDust,
	}
end

function FoundationDataTests.Run(): TestReport
	local data = ProfileTemplate.Create()
	local limit = GameConfig.FOUNDATION.PROFILE.SETTLEMENT_LEDGER_LIMIT
	expect(data.SchemaVersion == 3, "new profiles do not use schema 3")
	local settingsDefaults = GameConfig.FOUNDATION.SETTINGS.DEFAULTS
	expect(
		data.Settings.ReducedHudMotion == settingsDefaults.ReducedHudMotion,
		"new reduced-motion default is incorrect"
	)
	expect(data.Settings.MusicVolume == settingsDefaults.MusicVolume, "new music-volume default is incorrect")
	expect(
		data.Settings.SoundEffectsVolume == settingsDefaults.SoundEffectsVolume,
		"new SFX-volume default is incorrect"
	)
	expect(
		data.Settings.PerformanceMode == settingsDefaults.PerformanceMode,
		"new performance-mode default is incorrect"
	)
	expect(data.Settings.CameraShake == settingsDefaults.CameraShake, "new camera-shake default is incorrect")
	expect(
		data.Settings.CameraSensitivity == settingsDefaults.CameraSensitivity,
		"new camera-sensitivity default is incorrect"
	)
	expect(
		settingsDefaults.CameraSensitivity >= GameConfig.FOUNDATION.SETTINGS.MIN_CAMERA_SENSITIVITY
			and settingsDefaults.CameraSensitivity <= GameConfig.FOUNDATION.SETTINGS.MAX_CAMERA_SENSITIVITY,
		"camera-sensitivity default is outside its range"
	)
	expect(
		data.Settings.ReturnWaypoint == settingsDefaults.ReturnWaypoint and settingsDefaults.ReturnWaypoint == true,
		"new base-marker default is not on"
	)
	expect(data.Classes.Owned.Astronaut == true, "new profiles do not own Astronaut")
	expect(data.Classes.Equipped == "Astronaut", "new profiles do not equip Astronaut")
	expect(data.Classes.Revision == 0, "new class state does not start at revision zero")
	expect(data.Tutorial.Version == 3, "new profiles do not start on Tutorial V3")
	expect(data.Tutorial.CompletedMask == 0, "new profiles start with tutorial progress")
	expect(data.Tutorial.ObservedMask == 0, "new profiles start with observed actions")
	expect(not data.Tutorial.FirstContactComplete, "new profiles start after First Contact")
	expect(data.Tutorial.RewardState == "Eligible", "new profiles cannot earn the tutorial reward")

	expect(ProfileMutationRules.ApplySettlement(data, receipt("run-1", "Lost", 15), limit), "first receipt rejected")
	expect(
		not ProfileMutationRules.ApplySettlement(data, receipt("run-1", "Won", 999), limit),
		"duplicate receipt applied"
	)
	expect(data.Currencies.StarDust == 15, "duplicate receipt changed balance")
	expect(data.Stats.RunsPlayed == 1 and data.Stats.Wins == 0, "duplicate receipt changed run stats")
	expect(data.Stats.BestDay == 12, "best day was not applied")
	expect(data.Stats.TotalAstronautsReturned == 2, "rescue total was not applied")
	expect(data.Stats.TotalEnemyKills == 4, "kill total was not applied")
	expect(ProfileMutationRules.HasSettlement(data, "run-1"), "settlement receipt was not recorded")
	expect(not ProfileMutationRules.HasSettlement(data, "never-settled"), "unknown receipt reported settled")

	local departureData = ProfileTemplate.Create()
	local departureReceipt = RunSettlementRules.CreateDepartureReceipt("departure-run", 7, 1, 3, 25, 1_800_000_000)
	local compatibilityReceipt = RunSettlementRules.CreateLegacyDepartureSettlementReceipt(departureReceipt)
	expect(
		ProfileMutationRules.ApplySettlement(departureData, compatibilityReceipt, limit),
		"legacy departure settlement was rejected"
	)
	expect(
		ProfileMutationRules.ApplySettlement(departureData, departureReceipt, limit),
		"same-run pending recap was not applied after its compatibility settlement"
	)
	expect(departureData.Currencies.StarDust == 25, "departure compatibility pair paid twice")
	expect(
		departureData.PendingRunRecap ~= nil and departureData.PendingRunRecap.runId == "departure-run",
		"departure recap was not stored"
	)
	expect(
		not ProfileMutationRules.ApplySettlement(departureData, departureReceipt, limit),
		"duplicate departure recap changed the profile"
	)
	expect(
		ProfileMutationRules.AcknowledgePendingRunRecap(departureData, "departure-run", limit),
		"pending departure recap could not be acknowledged"
	)
	expect(departureData.PendingRunRecap == nil, "acknowledged departure recap remained pending")
	expect(
		ProfileMutationRules.HasAcknowledgedRunRecap(departureData, "departure-run"),
		"recap acknowledgement was not recorded"
	)
	expect(
		not ProfileMutationRules.ApplySettlement(departureData, departureReceipt, limit),
		"late duplicate resurrected an acknowledged recap"
	)
	expect(
		not ProfileMutationRules.AcknowledgePendingRunRecap(departureData, "departure-run", limit),
		"duplicate recap acknowledgement changed the profile"
	)
	for index = 1, limit + 3 do
		local pending = table.clone(departureReceipt.pendingRunRecap :: RunSettlementRules.PendingRunRecap)
		pending.runId = `acknowledged-{index}`
		pending.occurredAt += index
		departureData.PendingRunRecap = pending
		expect(
			ProfileMutationRules.AcknowledgePendingRunRecap(departureData, pending.runId, limit),
			`recap acknowledgement {index} was rejected`
		)
	end
	expect(#departureData.RecentAcknowledgedRunRecapIds == limit, "recap acknowledgement ledger exceeded its bound")
	expect(
		departureData.RecentAcknowledgedRunRecapIds[1] == `acknowledged-{limit + 3}`,
		"newest recap acknowledgement is not first"
	)

	for index = 2, limit + 5 do
		expect(
			ProfileMutationRules.ApplySettlement(data, receipt(`run-{index}`, "Won", 1), limit),
			`unique receipt {index} rejected`
		)
	end
	expect(#data.RecentSettledRunIds == limit, "settlement ledger exceeded its bound")
	expect(data.RecentSettledRunIds[1] == `run-{limit + 5}`, "newest receipt is not first")
	expect(data.RecentSettledRunIds[limit] == "run-6", "oldest retained receipt is incorrect")
	expect(data.Stats.RunsPlayed == limit + 5, "unique settlements did not increment run count")
	expect(data.Stats.Wins == limit + 4, "win count is incorrect")
	expect(data.Stats.BestDay == 100, "best day did not retain the maximum")
	expect(not ProfileMutationRules.HasSettlement(data, "run-5"), "bounded ledger retained an evicted receipt")
	expect(ProfileMutationRules.HasSettlement(data, "run-6"), "bounded ledger evicted one receipt too many")

	local beforeDuplicate = {
		starDust = data.Currencies.StarDust,
		runs = data.Stats.RunsPlayed,
		wins = data.Stats.Wins,
		bestDay = data.Stats.BestDay,
		rescues = data.Stats.TotalAstronautsReturned,
		kills = data.Stats.TotalEnemyKills,
		newestRunId = data.RecentSettledRunIds[1],
	}
	expect(
		not ProfileMutationRules.ApplySettlement(data, receipt("run-6", "Lost", 500), limit),
		"oldest retained receipt applied twice"
	)
	expect(data.Currencies.StarDust == beforeDuplicate.starDust, "retained duplicate changed currency")
	expect(data.Stats.RunsPlayed == beforeDuplicate.runs, "retained duplicate changed run count")
	expect(data.Stats.Wins == beforeDuplicate.wins, "retained duplicate changed win count")
	expect(data.Stats.BestDay == beforeDuplicate.bestDay, "retained duplicate changed best day")
	expect(data.Stats.TotalAstronautsReturned == beforeDuplicate.rescues, "retained duplicate changed rescues")
	expect(data.Stats.TotalEnemyKills == beforeDuplicate.kills, "retained duplicate changed kills")
	expect(data.RecentSettledRunIds[1] == beforeDuplicate.newestRunId, "duplicate reordered the receipt ledger")

	expect(ProfileMutationRules.GrantStarDustOnce(data, "TutorialV1", 50), "tutorial grant rejected")
	local grantedBalance = data.Currencies.StarDust
	expect(not ProfileMutationRules.GrantStarDustOnce(data, "TutorialV1", 50), "tutorial grant repeated")
	expect(data.Currencies.StarDust == grantedBalance, "duplicate grant changed balance")
	expect(ProfileMutationRules.GrantStarDustOnce(data, "FounderBonus", 10), "independent grant ID was rejected")
	expect(data.Currencies.StarDust == grantedBalance + 10, "independent grant used the wrong amount")

	local tutorial = GameConfig.FOUNDATION.TUTORIAL
	local firstContactData = ProfileTemplate.Create()
	local changed, rewardGranted = ProfileMutationRules.ApplyTutorialFirstContact(
		firstContactData,
		tutorial.VERSION,
		tutorial.ALL_COMPLETED_MASK,
		tutorial.FIRST_CONTACT_OBSERVATION_BIT,
		tutorial.REWARD_GRANT_ID,
		tutorial.COMPLETION_REWARD_STAR_DUST
	)
	expect(changed and rewardGranted, "first First Contact completion did not grant its reward")
	expect(firstContactData.Tutorial.Status == "Completed", "First Contact did not complete onboarding")
	expect(firstContactData.Tutorial.FirstContactComplete, "First Contact marker was not recorded")
	expect(
		firstContactData.Tutorial.CompletedMask == tutorial.ALL_COMPLETED_MASK,
		"First Contact did not seal the compatibility checklist"
	)
	expect(
		bit32.band(firstContactData.Tutorial.ObservedMask, tutorial.FIRST_CONTACT_OBSERVATION_BIT) ~= 0,
		"First Contact was not added to the observed-action mask"
	)
	expect(
		firstContactData.Currencies.StarDust == tutorial.COMPLETION_REWARD_STAR_DUST,
		"First Contact used the wrong reward amount"
	)
	local firstContactBalance = firstContactData.Currencies.StarDust
	local duplicateChanged, duplicateReward = ProfileMutationRules.ApplyTutorialFirstContact(
		firstContactData,
		tutorial.VERSION,
		tutorial.ALL_COMPLETED_MASK,
		tutorial.FIRST_CONTACT_OBSERVATION_BIT,
		tutorial.REWARD_GRANT_ID,
		tutorial.COMPLETION_REWARD_STAR_DUST
	)
	expect(not duplicateChanged and not duplicateReward, "duplicate First Contact completion changed the profile")
	expect(firstContactData.Currencies.StarDust == firstContactBalance, "duplicate First Contact paid twice")

	local grantedBeforeMigration = ProfileTemplate.Create()
	expect(
		ProfileMutationRules.GrantStarDustOnce(
			grantedBeforeMigration,
			tutorial.REWARD_GRANT_ID,
			tutorial.COMPLETION_REWARD_STAR_DUST
		),
		"legacy tutorial grant setup failed"
	)
	local legacyBalance = grantedBeforeMigration.Currencies.StarDust
	local reconciled, reconciledReward = ProfileMutationRules.ApplyTutorialFirstContact(
		grantedBeforeMigration,
		tutorial.VERSION,
		tutorial.ALL_COMPLETED_MASK,
		tutorial.FIRST_CONTACT_OBSERVATION_BIT,
		tutorial.REWARD_GRANT_ID,
		tutorial.COMPLETION_REWARD_STAR_DUST
	)
	expect(reconciled and not reconciledReward, "legacy Grant:TutorialV1 was not reconciled idempotently")
	expect(grantedBeforeMigration.Currencies.StarDust == legacyBalance, "legacy tutorial grant was paid twice")

	local skipped = ProfileTemplate.Create()
	skipped.Tutorial.Status = "Skipped"
	skipped.Tutorial.RewardState = "Forfeited"
	local skippedChanged, skippedReward = ProfileMutationRules.ApplyTutorialFirstContact(
		skipped,
		tutorial.VERSION,
		tutorial.ALL_COMPLETED_MASK,
		tutorial.FIRST_CONTACT_OBSERVATION_BIT,
		tutorial.REWARD_GRANT_ID,
		tutorial.COMPLETION_REWARD_STAR_DUST
	)
	expect(skippedChanged and not skippedReward, "skipped profile did not record First Contact without a reward")
	expect(skipped.Tutorial.Status == "Skipped", "First Contact re-enrolled a skipped profile")
	expect(skipped.Tutorial.RewardState == "Forfeited", "skipped First Contact changed reward forfeiture")
	expect(skipped.Currencies.StarDust == 0, "skipped First Contact paid a reward")

	-- The Settings skip (docs/specs/skip-tutorial.md): Skipped for good, the reward kept only if paid.
	for _, status in { "NotStarted", "Active" } do
		local fresh = ProfileTemplate.Create()
		fresh.Tutorial.Status = status
		local maskBefore, observedBefore = fresh.Tutorial.CompletedMask, fresh.Tutorial.ObservedMask
		expect(ProfileMutationRules.ApplyTutorialSkip(fresh, tutorial.REWARD_GRANT_ID), `{status} skip changed nothing`)
		expect(fresh.Tutorial.Status == "Skipped", `{status} skip did not mark Skipped`)
		expect(fresh.Tutorial.RewardState == "Forfeited", `{status} skip kept an unpaid reward`)
		expect(
			fresh.Tutorial.CompletedMask == maskBefore and fresh.Tutorial.ObservedMask == observedBefore,
			`{status} skip touched lesson progress`
		)
		expect(fresh.Currencies.StarDust == 0, `{status} skip paid StarDust`)
		expect(not ProfileMutationRules.ApplyTutorialSkip(fresh, tutorial.REWARD_GRANT_ID), `{status} skip repeated`)
		local afterSkipChanged, afterSkipReward = ProfileMutationRules.ApplyTutorialFirstContact(
			fresh,
			tutorial.VERSION,
			tutorial.ALL_COMPLETED_MASK,
			tutorial.FIRST_CONTACT_OBSERVATION_BIT,
			tutorial.REWARD_GRANT_ID,
			tutorial.COMPLETION_REWARD_STAR_DUST
		)
		expect(afterSkipChanged and not afterSkipReward, `First Contact after a {status} skip paid a reward`)
		expect(fresh.Tutorial.Status == "Skipped" and fresh.Currencies.StarDust == 0, "a skip stays skipped")
	end
	local completed = ProfileTemplate.Create()
	ProfileMutationRules.ApplyTutorialFirstContact(
		completed,
		tutorial.VERSION,
		tutorial.ALL_COMPLETED_MASK,
		tutorial.FIRST_CONTACT_OBSERVATION_BIT,
		tutorial.REWARD_GRANT_ID,
		tutorial.COMPLETION_REWARD_STAR_DUST
	)
	local paidBalance = completed.Currencies.StarDust
	expect(
		ProfileMutationRules.ApplyTutorialSkip(completed, tutorial.REWARD_GRANT_ID),
		"completed skip changed nothing"
	)
	expect(
		completed.Tutorial.Status == "Skipped" and completed.Tutorial.RewardState == "Granted",
		"a skip after the reward was paid must keep it Granted"
	)
	expect(completed.Currencies.StarDust == paidBalance, "a skip changed a paid balance")

	local firstContactReceipt = PlayerDataService.CreateFirstContactCompletionReceipt("run-opening-1")
	expect(firstContactReceipt ~= nil, "valid First Contact receipt was rejected")
	expect(
		firstContactReceipt ~= nil
			and firstContactReceipt.kind == tutorial.FIRST_CONTACT_RECEIPT_KIND
			and firstContactReceipt.version == tutorial.FIRST_CONTACT_RECEIPT_VERSION
			and firstContactReceipt.completionId == "run-opening-1",
		"First Contact receipt contract drifted"
	)
	expect(PlayerDataService.CreateFirstContactCompletionReceipt("") == nil, "empty completion receipt ID was accepted")
	expect(
		PlayerDataService.CreateFirstContactCompletionReceipt(string.rep("x", 97)) == nil,
		"oversized completion receipt ID was accepted"
	)

	local report: TestReport = table.freeze({
		settlementsTested = limit + 7,
		grantCasesTested = 3,
		ledgerBoundaryCasesTested = 4,
		receiptCasesTested = 3,
		recapCasesTested = limit + 15,
		tutorialCompletionCasesTested = 7,
	})
	print(
		`[FoundationDataTests] Passed {report.settlementsTested} settlements, {report.ledgerBoundaryCasesTested} ledger boundaries, {report.grantCasesTested} grants, {report.receiptCasesTested} receipt cases, {report.recapCasesTested} recap cases, and {report.tutorialCompletionCasesTested} tutorial-completion cases`
	)
	return report
end

return table.freeze(FoundationDataTests)
