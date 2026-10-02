--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClassConfig = require(ReplicatedStorage.Shared.Config.ClassConfig)
local ClassRules = require(ReplicatedStorage.Shared.Modules.ClassRules)
local Rules = require(ReplicatedStorage.Shared.Modules.ExpeditionClassRules)

type Binding = { record: Rules.Record, ready: boolean }
local records: Rules.Records = {}
local bindings: { [Player]: Binding } = {}
local baseHealth: { [Humanoid]: number } = setmetatable({}, { __mode = "k" }) :: any
local State = {}

function State.Bind(player: Player, runId: string, classId: any): string
	local existing = bindings[player]
	if existing ~= nil then
		return existing.record.classId
	end
	local record = Rules.Bind(records, runId, player.UserId, classId)
	bindings[player] = { record = record, ready = false }
	player:SetAttribute(ClassConfig.ATTRIBUTES.EXPEDITION_CLASS_ID, record.classId)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		State.ApplyHumanoid(player, humanoid)
	end
	return record.classId
end

function State.MarkReady(player: Player)
	local binding = bindings[player]
	if binding then
		binding.ready = true
	end
end

function State.IsReady(player: Player): boolean
	local binding = bindings[player]
	return binding ~= nil and binding.ready
end

function State.GetClassId(player: Player): string
	local binding = bindings[player]
	return if binding then binding.record.classId else ClassConfig.DEFAULT_CLASS_ID
end

function State.GetModifier(player: Player, modifierId: string): number
	return ClassRules.GetModifier(State.GetClassId(player), modifierId)
end

function State.ApplyHumanoid(player: Player, humanoid: Humanoid)
	local base = baseHealth[humanoid]
	if base == nil then
		base = humanoid.MaxHealth
		baseHealth[humanoid] = base
	end
	humanoid.MaxHealth = base * State.GetModifier(player, "maxHealthMultiplier")
	if humanoid.Health > humanoid.MaxHealth then
		humanoid.Health = humanoid.MaxHealth
	end
end

function State.DeliverKit(player: Player, grant: (string) -> boolean): boolean
	local binding = bindings[player]
	if binding == nil or not binding.ready then
		return false
	end
	return Rules.DeliverKit(binding.record, ClassConfig.DEFINITIONS[binding.record.classId].startingItems, grant)
end

function State.CloseKit(player: Player)
	local binding = bindings[player]
	if binding then
		Rules.CloseKit(binding.record)
	end
end

function State.Unbind(player: Player)
	-- Retain the run/user record for supported same-server rejoin, independently
	-- of Player and character lifetime. A reserved server hosts only one run.
	bindings[player] = nil
end

return table.freeze(State)
