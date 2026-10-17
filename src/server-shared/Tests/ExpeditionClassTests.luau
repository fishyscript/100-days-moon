--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Rules = require(ReplicatedStorage.Shared.Modules.ExpeditionClassRules)
local ClassRules = require(ReplicatedStorage.Shared.Modules.ClassRules)
local Tests = {}

function Tests.Run(): { casesTested: number }
	local cases = 0
	local function check(ok: boolean, message: string)
		assert(ok, message)
		cases += 1
	end
	check(not ClassRules.IsShopClassId("Scout"), "Frozen legacy class leaked into shop")
	check(ClassRules.GetModifier("Scout", "movementSpeedMultiplier") == 1.08, "Legacy modifier lost")
	local records = {}
	local first = Rules.Bind(records, "run-a", 41, "Scout")
	check(first.classId == "Scout", "Validated selection was lost")
	check(Rules.Bind(records, "run-a", 41, "Security") == first, "Supported rejoin replaced participant record")
	check(first.classId == "Scout", "Rejoin changed immutable class")
	check(Rules.Bind(records, "run-b", 41, "Security") ~= first, "Different run shared a receipt")
	check(Rules.Bind(records, "run-a", 42, "Unknown").classId == "Astronaut", "Invalid class did not default")
	local delivered = {}
	local function grant(item: string): boolean
		table.insert(delivered, item)
		return true
	end
	check(Rules.DeliverKit(first, { "RationBar" }, grant), "Initial kit rejected")
	check(Rules.DeliverKit(first, { "RationBar" }, grant) and #delivered == 1, "Kit replayed")
	local rebound = Rules.Bind(records, "run-a", 41, "Medic")
	check(Rules.DeliverKit(rebound, { "RationBar" }, grant) and #delivered == 1, "Rejoin replenished kit")
	local partial = Rules.Bind(records, "run-a", 43, "Medic")
	local attempts = 0
	check(not Rules.DeliverKit(partial, { "RationBar", "RationBar" }, function(item)
		attempts += 1
		if attempts == 2 then
			return false
		end
		return grant(item)
	end), "Partial failure reported complete")
	check(partial.nextKitItem == 2, "Successful first grant receipt missing")
	local before = #delivered
	check(
		Rules.DeliverKit(partial, { "RationBar", "RationBar" }, grant) and #delivered == before + 1,
		"Partial retry duplicated first grant"
	)
	local died = Rules.Bind(records, "run-a", 44, "Medic")
	Rules.CloseKit(died)
	check(
		not Rules.DeliverKit(died, { "RationBar" }, grant) and #delivered == before + 1,
		"Death allowed later kit delivery"
	)
	local sources = { { eligible = true, distance = 5, amount = 1, radius = 10, cooldown = 10, interval = 2 } }
	check(Rules.GetHealAmount(true, 50, 100, 20, 0, 0, sources) == 1, "Eligible teammate not healed")
	table.insert(sources, sources[1])
	check(Rules.GetHealAmount(true, 50, 100, 20, 0, 0, sources) == 1, "Medics stacked")
	check(Rules.GetHealAmount(true, 99.5, 100, 20, 0, 0, sources) == 0.5, "Heal exceeded maximum")
	check(Rules.GetHealAmount(true, 50, 100, 20, 11, 0, sources) == 0, "Recent damage did not block heal")
	check(Rules.GetHealAmount(true, 50, 100, 20, 0, 19, sources) == 0, "Heal interval ignored")
	check(Rules.GetHealAmount(false, 50, 100, 20, 0, 0, sources) == 0, "Unauthorized target healed")
	check(Rules.GetHealAmount(true, 0, 100, 20, 0, 0, sources) == 0, "Dead target resurrected")
	sources[1].distance = 11
	check(Rules.GetHealAmount(true, 50, 100, 20, 0, 0, sources) == 0, "Out of range target healed")
	sources[1].distance = 10
	check(Rules.GetHealAmount(true, 50, 100, 20, 10, 18, sources) == 1, "Exact radius or timing boundary rejected")
	sources[1].eligible = false
	check(Rules.GetHealAmount(true, 50, 100, 20, 0, 0, sources) == 0, "Dead or unauthorized Medic healed")
	return { casesTested = cases }
end

return Tests
