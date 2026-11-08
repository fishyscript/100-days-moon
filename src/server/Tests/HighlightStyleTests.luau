--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local MiningConfig = require(ReplicatedStorage.Shared.Config.MiningConfig)

local HighlightStyleTests = {}

function HighlightStyleTests.Run(): { casesTested: number }
	local casesTested = 0
	local function expectColor(actual: Color3, expected: Color3, name: string): ()
		assert(actual.R == expected.R and actual.G == expected.G and actual.B == expected.B, `{name} changed color`)
		casesTested += 1
	end
	local token = GameConfig.INTERACTION_HIGHLIGHT.COLOR
	expectColor(token, Color3.fromRGB(255, 255, 255), "interaction token")
	local neutralColors: { [string]: Color3 } = {
		HoverFill = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_FILL_COLOR,
		HoverOutline = GameConfig.WORLD_ITEMS.DESKTOP_HOVER_HIGHLIGHT_OUTLINE_COLOR,
		DragFill = GameConfig.WORLD_ITEMS.DESKTOP_HIGHLIGHT_FILL_COLOR,
		DragOutline = GameConfig.WORLD_ITEMS.DESKTOP_HIGHLIGHT_OUTLINE_COLOR,
		MiningTarget = MiningConfig.PRESENTATION.TARGET_COLOR,
		GrinderIntake = GameConfig.CRAFTING.GRINDER.ACTIVE_COLOR,
		OutputFill = GameConfig.CRAFTING.OUTPUT.HIGHLIGHT_FILL_COLOR,
		OutputOutline = GameConfig.CRAFTING.OUTPUT.HIGHLIGHT_OUTLINE_COLOR,
		LockedPreview = GameConfig.CRAFTING.MENU.PREVIEW.LOCKED_FILL_COLOR,
	}
	for name, color in neutralColors do
		expectColor(color, token, name)
	end
	expectColor(GameConfig.FOUNDATION.TUTORIAL.FUEL_HIGHLIGHT_COLOR, Color3.fromRGB(255, 154, 54), "tutorial fuel")
	-- Every tutorial mark shares one colour that no neutral highlight uses.
	local guidanceColor = GameConfig.FOUNDATION.TUTORIAL.GUIDANCE_STYLE.COLOR
	expectColor(guidanceColor, Color3.fromRGB(255, 212, 59), "tutorial guidance")
	assert(guidanceColor ~= token, "tutorial guidance colour must differ from the neutral highlight")
	casesTested += 1
	expectColor(GameConfig.GENERATOR.FUEL_INTAKE.ACTIVE_COLOR, Color3.fromRGB(224, 58, 58), "generator intake")
	expectColor(GameConfig.RAIDS.PRESENTATION.GUIDANCE.DOT_COLOR, Color3.fromRGB(255, 75, 75), "later raid marker dot")
	expectColor(GameConfig.RUN_OPENING.EMERGENCY_FUEL.HIGHLIGHT_COLOR, Color3.fromRGB(255, 216, 64), "opening fuel")
	expectColor(GameConfig.ENEMIES.HIT_REACTION.FLASH_COLOR, Color3.fromRGB(255, 48, 48), "enemy hit")
	expectColor(GameConfig.ENEMIES.HUD.HEALTHY_COLOR, Color3.fromRGB(91, 229, 183), "enemy healthy")
	expectColor(GameConfig.ENEMIES.HUD.LOW_COLOR, Color3.fromRGB(255, 79, 100), "enemy low health")
	expectColor(GameConfig.FOUNDATION.HUD.SUCCESS_COLOR, Color3.fromRGB(104, 232, 166), "success state")
	expectColor(GameConfig.FOUNDATION.HUD.WARNING_COLOR, Color3.fromRGB(221, 105, 92), "warning state")
	local impactColors: { [string]: Color3 } = {
		Coal = Color3.fromRGB(139, 151, 164),
		Iron = Color3.fromRGB(218, 137, 75),
		Silver = Color3.fromRGB(210, 231, 241),
		Bismuth = Color3.fromRGB(177, 111, 224),
		Gold = Color3.fromRGB(244, 190, 64),
		Crimsonite = Color3.fromRGB(235, 76, 91),
		Rosalite = Color3.fromRGB(244, 126, 177),
		Veridite = Color3.fromRGB(72, 214, 139),
		Lunacite = Color3.fromRGB(91, 194, 235),
	}
	local resources: { [string]: typeof(MiningConfig.RESOURCES.Coal) } = MiningConfig.RESOURCES
	for name, color in impactColors do
		expectColor(resources[name].uiColor, color, `{name} impact`)
	end
	expectColor(
		GameConfig.FOUNDATION.TUTORIAL.HINTS.EDGE_CHEVRON_STYLE.DOT_COLOR,
		Color3.fromRGB(93, 255, 5),
		"guidance dot"
	)
	print(`[HighlightStyleTests] Passed {casesTested} highlight style cases`)
	return { casesTested = casesTested }
end

return table.freeze(HighlightStyleTests)
