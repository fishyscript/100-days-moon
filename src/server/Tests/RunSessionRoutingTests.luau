--!strict

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunSessionRouting = require(ServerScriptService.ServerShared.RunSessionRouting)

export type TestReport = {
	routesTested: number,
	rejectionsTested: number,
}

local RunSessionRoutingTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(`[RunSessionRoutingTests] {message}`, 3)
	end
end

function RunSessionRoutingTests.Run(): TestReport
	if not RunService:IsStudio() then
		error("[RunSessionRoutingTests] RunSessionRouting tests use the Studio in-memory adapter", 2)
	end

	local report: TestReport = {
		routesTested = 0,
		rejectionsTested = 0,
	}
	local firstUserId = 910000001
	local secondUserId = 910000002
	local forgedUserId = 910000003
	local route, reservationError = RunSessionRouting.ReserveRunAsync({ firstUserId, secondUserId })
	expect(route ~= nil, `expected mock reservation, got {tostring(reservationError)}`)
	local reservedRoute = route :: RunSessionRouting.RunRoute
	expect(reservedRoute.status == "Reserved", "new route must begin Reserved")
	expect(
		reservedRoute.protocolVersion == GameConfig.FOUNDATION.RUN_SESSION.ROUTE_PROTOCOL_VERSION,
		"new route did not use the current departure policy"
	)
	expect(RunSessionRouting.RouteContainsUser(reservedRoute, firstUserId), "first member was not stored")
	expect(not RunSessionRouting.RouteContainsUser(reservedRoute, forgedUserId), "forged member passed membership")
	report.routesTested += 1
	report.rejectionsTested += 1

	local active = RunSessionRouting.ActivateRunAsync(reservedRoute.runId, "job-a", 4)
	expect(active ~= nil and active.status == "Active", "expected route activation")
	expect(
		RunSessionRouting.ActivateRunAsync(reservedRoute.runId, "job-b", 4) == nil,
		"stale job must not replace the active server"
	)
	expect(not RunSessionRouting.CancelReservationAsync(reservedRoute.runId), "cancelled an active route")
	local stillActive = RunSessionRouting.GetRouteAsync(reservedRoute.runId)
	expect(stillActive ~= nil and stillActive.status == "Active", "failed cancellation changed the active route")
	report.routesTested += 1
	report.rejectionsTested += 2

	expect(
		not RunSessionRouting.MarkDisconnectedAsync(reservedRoute.runId, firstUserId, 4, 2, os.time() + 60),
		"final-departure route entered grace"
	)
	expect(RunSessionRouting.GetAvailableRejoinAsync(firstUserId) == nil, "final-departure route became rejoinable")
	expect(RunSessionRouting.GetAvailableRejoinAsync(forgedUserId) == nil, "forged user received a rejoin route")
	expect(RunSessionRouting.MarkExpiredAsync(firstUserId, reservedRoute.runId), "failed to finalize departure route")
	local replacementRoute, replacementError = RunSessionRouting.ReserveRunAsync({ firstUserId })
	expect(replacementRoute ~= nil, `final departure blocked a new reservation: {tostring(replacementError)}`)
	expect(
		RunSessionRouting.CancelReservationAsync((replacementRoute :: RunSessionRouting.RunRoute).runId),
		"failed to clean up replacement reservation"
	)
	report.routesTested += 1
	report.rejectionsTested += 2

	expect(
		not RunSessionRouting.MarkDisconnectedAsync(reservedRoute.runId, secondUserId, 4, 2, os.time() - 1),
		"final-departure route accepted an expired grace write"
	)
	expect(RunSessionRouting.MarkExpiredAsync(secondUserId, reservedRoute.runId), "failed to expire second member")
	expect(
		not RunSessionRouting.MarkDisconnectedAsync(reservedRoute.runId, firstUserId, 4, 2, os.time() + 60),
		"a delayed disconnect write resurrected a final route"
	)
	expect(
		not RunSessionRouting.ClaimRejoinAsync(reservedRoute.runId, secondUserId, 4, 2),
		"a final departure route was claimed"
	)
	report.rejectionsTested += 4
	report.routesTested += 1

	expect(RunSessionRouting.CloseRunAsync(reservedRoute.runId, "job-a"), "failed to close active route")
	expect(RunSessionRouting.GetAvailableRejoinAsync(firstUserId) == nil, "closed route remained available")
	report.routesTested += 1
	report.rejectionsTested += 1

	print(
		`[RunSessionRoutingTests] Passed {report.routesTested} route cases and {report.rejectionsTested} rejection cases`
	)
	return report
end

return table.freeze(RunSessionRoutingTests)
