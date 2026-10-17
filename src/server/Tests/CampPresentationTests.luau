--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CampPresentationRules = require(ReplicatedStorage.Shared.Modules.CampPresentationRules)

export type TestReport = {
	stateCasesTested: number,
	startupAudioCasesTested: number,
	configCasesTested: number,
}

local CampPresentationTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[CampPresentationTests] {message}`, 3)
	end
end

function CampPresentationTests.Run(): TestReport
	local stateCases = {
		{
			name = "offline overrides later milestones",
			inputs = { shieldActive = false, generatorLevel = 5, weaponSecured = true, firstRaidCleared = true },
			expected = "Offline",
		},
		{
			name = "completed onboarding charge powers level one",
			inputs = { shieldActive = true, generatorLevel = 1, weaponSecured = false, firstRaidCleared = false },
			expected = "Online",
		},
		{
			name = "level-one weapon arms online machinery",
			inputs = { shieldActive = true, generatorLevel = 1, weaponSecured = true, firstRaidCleared = false },
			expected = "Armed",
		},
		{
			name = "later generator levels remain online",
			inputs = { shieldActive = true, generatorLevel = 2, weaponSecured = false, firstRaidCleared = false },
			expected = "Online",
		},
		{
			name = "weapon arms the camp",
			inputs = { shieldActive = true, generatorLevel = 1, weaponSecured = true, firstRaidCleared = false },
			expected = "Armed",
		},
		{
			name = "first raid clear wins precedence",
			inputs = { shieldActive = true, generatorLevel = 1, weaponSecured = true, firstRaidCleared = true },
			expected = "Clear",
		},
	}
	for _, case in stateCases do
		local actual = CampPresentationRules.ResolveState(case.inputs :: any)
		expect(actual == case.expected, `{case.name}: expected {case.expected}, got {actual}`)
	end

	local offlineGroups = CampPresentationRules.GetActiveGroups("Offline")
	expect(offlineGroups.emergency, "offline state did not enable emergency effects")
	expect(not offlineGroups.powered and not offlineGroups.armed and not offlineGroups.clear, "offline group layering")
	local onlineGroups = CampPresentationRules.GetActiveGroups("Online")
	expect(not onlineGroups.emergency, "completed startup retained emergency lighting")
	expect(onlineGroups.powered, "completed startup did not enable powered machinery")
	local clearGroups = CampPresentationRules.GetActiveGroups("Clear")
	expect(not clearGroups.emergency, "clear state retained emergency effects")
	expect(clearGroups.powered and clearGroups.armed and clearGroups.clear, "clear state did not retain prior layers")
	expect(CampPresentationRules.ShouldOpenBlastDoor("Online"), "shield startup did not open the blast door")
	expect(CampPresentationRules.ShouldFlickerEmergencyLights("Offline"), "offline lights do not flicker")
	expect(not CampPresentationRules.ShouldFlickerEmergencyLights("Online"), "online lights still flicker")
	expect(CampPresentationRules.ShouldPlayEmergencyAlarm("Offline"), "offline alarm is muted")
	expect(not CampPresentationRules.ShouldPlayEmergencyAlarm("Online"), "online alarm keeps playing")
	expect(not CampPresentationRules.ShouldPlayShieldHum("Offline"), "offline shield hum is playing")
	expect(CampPresentationRules.ShouldPlayShieldHum("Online"), "completed startup does not start the shield hum")

	local startupAudioCases = {
		{
			name = "initial startup level",
			previousLevel = 0,
			currentLevel = 1,
			wasActive = false,
			isActive = true,
			expected = true,
		},
		{
			name = "active level upgrade",
			previousLevel = 1,
			currentLevel = 2,
			wasActive = true,
			isActive = true,
			expected = true,
		},
		{
			name = "later active level upgrade",
			previousLevel = 4,
			currentLevel = 5,
			wasActive = true,
			isActive = true,
			expected = true,
		},
		{
			name = "same-level power restoration",
			previousLevel = 2,
			currentLevel = 2,
			wasActive = false,
			isActive = true,
			expected = true,
		},
		{
			name = "duplicate active publication",
			previousLevel = 2,
			currentLevel = 2,
			wasActive = true,
			isActive = true,
			expected = false,
		},
		{
			name = "shield power loss",
			previousLevel = 2,
			currentLevel = 2,
			wasActive = true,
			isActive = false,
			expected = false,
		},
	}
	for _, case in startupAudioCases do
		local actual = CampPresentationRules.ShouldPlayGeneratorStartupSound(
			case.previousLevel,
			case.currentLevel,
			case.wasActive,
			case.isActive
		)
		expect(actual == case.expected, `{case.name}: expected {case.expected}, got {actual}`)
	end

	expect(GameConfig.GENERATOR.INITIAL_FUEL_PERCENT == 0, "generator does not begin offline")
	expect(GameConfig.GENERATOR.STARTING_LEVEL == 0, "generator does not begin at onboarding level zero")
	expect(GameConfig.GENERATOR.FIRST_ACTIVE_LEVEL == 1, "first active generator level changed")
	expect(
		GameConfig.GENERATOR.ONBOARDING_FUEL_REQUIREMENT == GameConfig.ENEMIES.SwordAlien.corpseFuelValue,
		"initial startup must be achievable with one opening corpse"
	)
	expect(GameConfig.GENERATOR.LEVEL_UP_FUEL_PERCENT == 50, "generator level-up seed changed")
	expect(GameConfig.GENERATOR.LEVELS[1].fuelRequirement == 100, "level-one fuel requirement changed")
	for index, definition in GameConfig.WORLD_ITEMS.STARTING_SPAWNS do
		expect(definition.itemType ~= "Battery", `starting spawn {index} still grants a free test battery`)
		expect(definition.requiredGeneratorLevel >= 1, `starting item {index} is available before shield startup`)
	end

	local report = table.freeze({
		stateCasesTested = #stateCases + 13,
		startupAudioCasesTested = #startupAudioCases,
		configCasesTested = 6 + #GameConfig.WORLD_ITEMS.STARTING_SPAWNS * 2,
	})
	print(
		`[CampPresentationTests] Passed {report.stateCasesTested} state cases, {report.startupAudioCasesTested} startup-audio cases, and {report.configCasesTested} config cases`
	)
	return report
end

return table.freeze(CampPresentationTests)
