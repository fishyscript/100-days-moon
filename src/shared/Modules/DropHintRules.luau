--!strict

local GameConfig = require(script.Parent.Parent.Config.GameConfig)
local HUDConfig = require(script.Parent.Parent.Config.HUDConfig)
local UpgradeCatalog = require(script.Parent.UpgradeCatalog)

export type Kind = "Sack" | "Loadout"
export type InputKind = "Keyboard" | "Gamepad" | "Touch"
export type Snapshot = {
	runState: unknown,
	runParticipant: unknown,
	isAlive: unknown,
	craftingActive: unknown,
	craftingPresentation: unknown,
	equippedItemType: unknown,
	sackCount: unknown,
}

type GroundToolDefinition = { droppable: boolean? }
local GROUND_TOOL_DEFINITIONS: { [string]: GroundToolDefinition } = GameConfig.GROUND_TOOLS

local DropHintRules = {}

function DropHintRules.GetDropKind(snapshot: Snapshot): Kind?
	if
		snapshot.runState ~= HUDConfig.HINTS.RUN_ACTIVE_STATE
		or snapshot.runParticipant ~= true
		or snapshot.isAlive ~= true
		or snapshot.craftingActive == true
		or snapshot.craftingPresentation == true
	then
		return nil
	end

	local equippedItemType = snapshot.equippedItemType
	local sackCount = snapshot.sackCount
	if
		type(equippedItemType) == "string"
		and UpgradeCatalog.IsStorageItem(equippedItemType)
		and type(sackCount) == "number"
		and sackCount > 0
	then
		return "Sack"
	end

	local definition = if type(equippedItemType) == "string" then GROUND_TOOL_DEFINITIONS[equippedItemType] else nil
	return if definition ~= nil and definition.droppable == true then "Loadout" else nil
end

function DropHintRules.ClassifyInput(inputName: string): InputKind
	if inputName == "Touch" then
		return "Touch"
	elseif string.find(inputName, "Gamepad") ~= nil then
		return "Gamepad"
	end
	return "Keyboard"
end

function DropHintRules.ResolveInput(preferredInputName: string?, lastInputName: string): InputKind
	if preferredInputName == "Touch" or preferredInputName == "Gamepad" or preferredInputName == "KeyboardAndMouse" then
		return DropHintRules.ClassifyInput(preferredInputName)
	end
	return DropHintRules.ClassifyInput(lastInputName)
end

return table.freeze(DropHintRules)
