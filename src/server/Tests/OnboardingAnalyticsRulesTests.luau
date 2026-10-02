--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.OnboardingAnalyticsRules)

local Tests = {}

function Tests.Run(): { casesTested: number }
	local checks = 0
	local function expect(condition: boolean, message: string)
		assert(condition, `[OnboardingAnalyticsRulesTests] {message}`)
		checks += 1
	end
	local state = Rules.New()
	expect(Rules.IsFirstContactSource("Raid/FirstContact/Wave/1"), "opening raid source was rejected")
	expect(Rules.IsFirstContactSource("Raid/FirstContact/Wave/2"), "second opening wave was rejected")
	expect(not Rules.IsFirstContactSource("POI/CrashedLander"), "POI combat counted as opening participation")
	expect(not Rules.IsFirstContactSource("Raid/Day10/Wave/1"), "another raid counted as opening participation")
	expect(not Rules.IsFirstContactSource(nil), "unknown enemy source counted as opening participation")
	expect(Rules.RecordWeapon(state, "TeammateCraft", "SpaceKnife"), "teammate acquisition was lost")
	expect(not state.observed["Craft:SpaceKnife"], "receiving a weapon claimed a craft")
	expect(not Rules.RecordWeapon(state, "TeammateCraft", "SpaceKnife"), "same acquisition was logged twice")
	expect(Rules.RecordWeapon(state, "TeammateGift", "SpaceKnife"), "teammate inventory drop source was lost")
	expect(Rules.RecordWeapon(state, "OwnDrop", "SpaceKnife"), "own inventory drop source was lost")
	expect(Rules.RecordWeapon(state, "WorldPickup", "SpaceKnife"), "world pickup source was lost")
	expect(not state.observed["Craft:SpaceKnife"], "inventory drops or world pickups claimed a craft")
	expect(Rules.RecordWeapon(state, "Fallback", "SpaceKnife"), "fallback source was hidden by an earlier source")
	expect(not Rules.RecordWeapon(state, "GuessedCraft", "SpaceKnife"), "unrecognized source was accepted")
	expect(Rules.RecordCraft(state, "SpaceKnife"), "actual craft was suppressed by weapon acquisition")
	expect(not Rules.RecordCraft(state, "SpaceKnife"), "same recipe's first craft was logged twice")
	expect(not Rules.RecordCombat(state, "Hit", 25, 50), "pre-encounter hit became opening participation")
	expect(Rules.BeginEncounter(state, 100), "encounter did not start at engagement")
	expect(not Rules.BeginEncounter(state, 110), "duplicate spawn reset encounter timing")
	local accepted, firstHitSeconds = Rules.RecordCombat(state, "Hit", 25, 104)
	expect(accepted and firstHitSeconds == 4, "first hit timing included preparation or warning")
	local secondAccepted, secondTiming = Rules.RecordCombat(state, "Hit", 25, 106)
	expect(secondAccepted and secondTiming == nil, "second hit overwrote first-hit timing")
	expect(Rules.RecordCombat(state, "Kill", 0, 106), "confirmed kill did not count")
	expect(not Rules.RecordCombat(state, "Hit", -1, 107), "negative damage entered participation")
	expect(not Rules.RecordCombat(state, "Hit", 0 / 0, 107), "nonfinite damage entered participation")
	local summary = Rules.FinishEncounter(state, 112)
	expect(
		summary ~= nil and summary.hits == 2 and summary.kills == 1 and summary.damage == 50,
		"participation totals are wrong"
	)
	expect(
		summary ~= nil and summary.durationSeconds == 12 and summary.firstHitSeconds == 4,
		"active encounter timing is wrong"
	)
	expect(Rules.FinishEncounter(state, 113) == nil, "duplicate completion emitted a second summary")
	expect(not Rules.RecordCombat(state, "Hit", 25, 113), "later raid contaminated opening participation")
	expect(Rules.BeginEncounter(state, 200), "retry encounter could not start")
	local retry = Rules.FinishEncounter(state, 215)
	expect(
		retry ~= nil and retry.attempt == 2 and retry.hits == 0 and retry.firstHitSeconds == nil,
		"retry inherited old participation"
	)
	local spectator = Rules.New()
	Rules.BeginEncounter(spectator, 300)
	local noHits = Rules.FinishEncounter(spectator, 320)
	expect(
		noHits ~= nil and noHits.hits == 0 and noHits.firstHitSeconds == nil,
		"crew victory invented individual participation"
	)
	return { casesTested = checks }
end

return Tests
