--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Rules = require(ReplicatedStorage.Shared.Modules.RunRouteRules)
local ClassRules = require(ReplicatedStorage.Shared.Modules.ClassRules)
local Routing = require(script.Parent.Parent.RunSessionRouting)
local Tests = {}

function Tests.Run(): { casesTested: number }
	assert(RunService:IsStudio(), "Class route tests require Studio mock routing")
	local cases = 0
	local function check(ok: boolean, message: string)
		assert(ok, message)
		cases += 1
	end
	local first, second = 920014001, 920014002
	local participantIds = { first, second }
	local normalized = Rules.NormalizeParticipantClasses(nil, participantIds)
	check(normalized[tostring(first)] == "Astronaut", "Legacy route did not default safely")
	local source = { [tostring(first)] = "Prospector", [tostring(second)] = "Invalid", stranger = "Security" }
	normalized = Rules.NormalizeParticipantClasses(source, participantIds)
	check(normalized[tostring(first)] == "Prospector", "Valid class was lost")
	check(normalized[tostring(second)] == "Astronaut", "Unknown class did not fall back")
	check(normalized.stranger == nil, "Nonparticipant class was included")
	check(not ClassRules.IsShopClassId("Medic"), "Legacy route class leaked into visible shop")
	source[tostring(second)] = "Medic"
	local route, err = Routing.ReserveRunAsync(participantIds, source)
	assert(route, err)
	local ok, failure = pcall(function()
		source[tostring(first)] = "Security"
		local stored = Routing.GetRouteAsync(route.runId)
		assert(stored and stored.participantClasses)
		check(stored.participantClasses[tostring(first)] == "Prospector", "Source mutation changed expedition class")
		stored.participantClasses[tostring(first)] = "Astronaut"
		local reread = Routing.GetRouteAsync(route.runId)
		assert(reread and reread.participantClasses)
		check(reread.participantClasses[tostring(first)] == "Prospector", "Returned map aliased stored authority")
		local activated = Routing.ActivateRunAsync(route.runId, "class-route-test", 1)
		assert(activated and activated.participantClasses)
		check(activated.participantClasses[tostring(second)] == "Medic", "Activation lost class snapshot")
	end)
	if not Routing.CloseRunAsync(route.runId, "class-route-test") then
		Routing.CancelReservationAsync(route.runId)
	end
	if not ok then
		error(failure)
	end
	return { casesTested = cases }
end

return Tests
