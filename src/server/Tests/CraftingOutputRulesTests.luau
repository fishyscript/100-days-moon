--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CraftingOutputRules = require(ReplicatedStorage.Shared.Modules.CraftingOutputRules)

export type TestReport = {
	casesTested: number,
}

local CraftingOutputRulesTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[CraftingOutputRulesTests] {message}`, 3)
	end
end

function CraftingOutputRulesTests.Run(): TestReport
	expect(not CraftingOutputRules.ShouldFreeSlot(false, "Dragged"), "unready output released its slot")
	expect(not CraftingOutputRules.ShouldFreeSlot(true, "World"), "world output released its slot")
	expect(CraftingOutputRules.ShouldFreeSlot(true, "Dragged"), "successful first grab retained the slot")

	expect(
		CraftingOutputRules.CanUseDragAuthorization(101, 101, true, true, false),
		"exact living owner lost drag authorization"
	)
	expect(
		not CraftingOutputRules.CanUseDragAuthorization(101, 202, true, true, false),
		"different player inherited drag authorization"
	)
	expect(
		not CraftingOutputRules.CanUseDragAuthorization(101, 101, false, true, false),
		"disabled authorization remained active"
	)
	expect(
		not CraftingOutputRules.CanUseDragAuthorization(101, 101, true, false, false),
		"dead player retained drag authorization"
	)
	expect(
		not CraftingOutputRules.CanUseDragAuthorization(101, 101, true, true, true),
		"cinematic player retained drag authorization"
	)
	expect(not CraftingOutputRules.CanUseDragAuthorization(0, 101, true, true, false), "zero user id authorized a drag")
	expect(CraftingOutputRules.MatchesOutput("first", "first"), "current output feedback did not match")
	expect(not CraftingOutputRules.MatchesOutput("second", "first"), "stale output feedback matched")
	expect(not CraftingOutputRules.MatchesOutput(nil, "first"), "feedback matched absent output view")
	expect(not CraftingOutputRules.MatchesOutput("", ""), "empty output IDs matched")
	local item = ({} :: any) :: BasePart
	expect(not CraftingOutputRules.HasDragEnded(nil, nil, item, 1), "first acquisition ended an untracked drag")
	expect(not CraftingOutputRules.HasDragEnded(item, 1, item, 1), "same item/revision ended its drag")
	expect(CraftingOutputRules.HasDragEnded(item, 1, nil, nil), "drop retained tracked drag")
	expect(CraftingOutputRules.HasDragEnded(item, 1, item, 2), "new revision retained prior drag")

	expect(GameConfig.CRAFTING.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME ~= "", "slot attribute name is empty")
	expect(GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME ~= "", "authorization attribute name is empty")
	expect(
		GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME ~= "",
		"authorization owner attribute name is empty"
	)
	expect(
		GameConfig.CRAFTING.OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME
			~= GameConfig.CRAFTING.OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME,
		"slot and authorization attributes alias each other"
	)

	local report = {
		casesTested = 21,
	}
	print(`[CraftingOutputRulesTests] Passed {report.casesTested} output-lifecycle cases`)
	return report
end

return table.freeze(CraftingOutputRulesTests)
