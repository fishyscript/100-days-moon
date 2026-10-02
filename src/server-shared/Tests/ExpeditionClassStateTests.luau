--!strict

local ServerScriptService = game:GetService("ServerScriptService")
local State = require(ServerScriptService.Server.Modules.ExpeditionClassState)
local Tests = {}
local runNumber = 0

function Tests.Run(): { casesTested: number }
	runNumber += 1
	local runId = "state-test-" .. tostring(runNumber)
	local cases = 0
	local function check(ok: boolean, message: string)
		assert(ok, message)
		cases += 1
	end
	local function playerDouble(id: number): any
		return { UserId = id, Character = nil, SetAttribute = function() end }
	end
	local player = playerDouble(41)
	check(State.GetModifier(player, "miningDamageMultiplier") == 1, "Unbound modifiers not neutral")
	check(State.Bind(player, runId, "Scout") == "Scout", "Initial binding lost")
	check(State.Bind(player, runId, "Security") == "Scout", "Current Player binding changed")
	local delivered = 0
	local function grant(_item: string): boolean
		delivered += 1
		return true
	end
	check(not State.DeliverKit(player, grant) and delivered == 0, "Kit delivered before personal-state restoration")
	State.MarkReady(player)
	check(State.DeliverKit(player, grant) and delivered == 1, "Ready kit was not delivered")
	local humanoid: any = { MaxHealth = 100, Health = 100 }
	State.ApplyHumanoid(player, humanoid)
	check(humanoid.MaxHealth == 90 and humanoid.Health == 90, "Scout health was not applied")
	humanoid.Health = 40
	State.ApplyHumanoid(player, humanoid)
	check(humanoid.MaxHealth == 90 and humanoid.Health == 40, "Health compounded or healed on repeated setup")
	local newHumanoid: any = { MaxHealth = 200, Health = 200 }
	State.ApplyHumanoid(player, newHumanoid)
	check(newHumanoid.MaxHealth == 180, "New character did not capture its own base health")
	State.Unbind(player)
	local rejoined = playerDouble(41)
	check(State.Bind(rejoined, runId, "Medic") == "Scout", "New Player identity changed saved expedition class")
	State.MarkReady(rejoined)
	check(State.DeliverKit(rejoined, grant) and delivered == 1, "Rejoin restored kit twice")
	local deadPlayer = playerDouble(42)
	State.Bind(deadPlayer, runId, "Security")
	State.MarkReady(deadPlayer)
	State.CloseKit(deadPlayer)
	State.Unbind(deadPlayer)
	local deadRejoin = playerDouble(42)
	State.Bind(deadRejoin, runId, "Scout")
	State.MarkReady(deadRejoin)
	check(not State.DeliverKit(deadRejoin, grant) and delivered == 1, "Death receipt did not survive rejoin")
	State.Unbind(rejoined)
	State.Unbind(deadRejoin)
	return { casesTested = cases }
end

return Tests
