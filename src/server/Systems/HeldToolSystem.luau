--!strict

-- "Use the tool I'm holding" for the hotbar's held tools: the Repair Hammer swings at the
-- generator, the Scanner scans (docs/specs/playtest-2026-11-22-features.md, parts 2 and 3).
--
-- HeldToolRequest carries only a sequence number. The server reads its own record of the
-- equipped item, so a client can't choose which tool it uses, and every request is checked:
-- a run participant who may act, a rate limit, a held tool equipped, and nothing carried.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local HeldToolRules = require(ReplicatedStorage.Shared.Modules.HeldToolRules)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local FieldItemSystem = require(script.Parent.FieldItemSystem)
local GeneratorRepairSystem = require(script.Parent.GeneratorRepairSystem)
local LoadoutSystem = require(script.Parent.LoadoutSystem)
local RunState = require(script.Parent.RunState)
local WorldItemSystem = require(script.Parent.WorldItemSystem)

local HELD_TOOLS = GameConfig.HELD_TOOLS
local ITEM_KINDS: { [string]: string } = HELD_TOOLS.ITEM_KINDS :: any
local Packets = Network.Packets

local HeldToolSystem = {
	Priority = 88,
}

local requestWindows: { [Player]: HeldToolRules.RequestWindow } = {}

-- Returns the kind used, or nil when the request was refused.
function HeldToolSystem.HandleRequest(player: Player): HeldToolRules.Kind?
	if player.Parent ~= Players then
		return nil
	end
	local allowed, window =
		HeldToolRules.AllowRequest(os.clock(), requestWindows[player], HELD_TOOLS.MAX_REQUESTS_PER_SECOND)
	requestWindows[player] = window
	if
		not allowed
		or not RunState.IsActive()
		or not RunState.IsParticipant(player)
		or not RunState.IsPlayerAliveInRun(player)
		or not RunState.CanPlayerAct(player, nil)
		or WorldItemSystem.GetDraggedItem(player) ~= nil
	then
		return nil
	end
	local kind: HeldToolRules.Kind? = HeldToolRules.GetKind(LoadoutSystem.GetEquippedItemType(player), ITEM_KINDS)
	if kind == "Hammer" then
		GeneratorRepairSystem.TrySwing(player)
	elseif kind == "Scanner" then
		FieldItemSystem.TryScan(player)
	end
	-- The comparisons above widen the narrowed type to string; it is still a Kind.
	return kind :: HeldToolRules.Kind?
end

function HeldToolSystem.Init(): ()
	for itemType, kind in ITEM_KINDS do
		if
			type(itemType) ~= "string"
			or GameConfig.GROUND_TOOLS[itemType] == nil
			or HeldToolRules.GetKind(itemType, ITEM_KINDS) == nil
		then
			error(
				`[HeldToolSystem] HELD_TOOLS.ITEM_KINDS.{tostring(itemType)} = {tostring(kind)} is not a held tool`,
				2
			)
		end
	end
	Packets.HeldToolRequest.listen(function(_request: { sequence: number }, player: Player?): ()
		if player then
			HeldToolSystem.HandleRequest(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player): ()
		requestWindows[player] = nil
	end)
end

return HeldToolSystem
