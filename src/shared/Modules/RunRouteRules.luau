--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunModeRules = require(ReplicatedStorage.Shared.Modules.RunModeRules)

export type RouteStatus = "Reserved" | "Active" | "Closed"
export type UserRouteStatus = "Reserved" | "Active" | "Grace" | "Abandoned" | "Expired"

export type RunRoute = {
	runId: string,
	protocolVersion: number,
	accessCode: string,
	privateServerId: string,
	participantUserIds: { number },
	participantClasses: { [string]: string }?,
	-- "Normal" or "Infinite"; written only by the lobby server (docs/specs/infinite-mode.md).
	mode: RunModeRules.Mode,
	status: RouteStatus,
	jobId: string,
	dayReached: number,
	partySize: number,
	createdAt: number,
	updatedAt: number,
}

export type UserRoute = {
	runId: string,
	status: UserRouteStatus,
	dayReached: number,
	partySize: number,
	expiresAt: number,
	updatedAt: number,
}

local RunRouteRules = {}

function RunRouteRules.IsPositiveInteger(value: any): boolean
	return type(value) == "number" and value == value and value < math.huge and value > 0 and value % 1 == 0
end

function RunRouteRules.ValidateParticipantUserIds(value: any): { number }?
	if type(value) ~= "table" then
		return nil
	end

	local participantUserIds = value :: { [any]: any }
	local expectedSize = #participantUserIds
	if expectedSize < 1 or expectedSize > GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE then
		return nil
	end

	local seen: { [number]: boolean } = {}
	local normalized: { number } = {}
	for index, userId in participantUserIds do
		if
			not RunRouteRules.IsPositiveInteger(index)
			or index > GameConfig.LOBBY_QUEUE.MAX_PARTY_SIZE
			or not RunRouteRules.IsPositiveInteger(userId)
			or seen[userId]
		then
			return nil
		end
		seen[userId] = true
		table.insert(normalized, userId)
	end
	if #normalized ~= expectedSize then
		return nil
	end
	for index = 1, expectedSize do
		if participantUserIds[index] == nil then
			return nil
		end
	end

	table.sort(normalized)
	return normalized
end

function RunRouteRules.NormalizeParticipantClasses(value: any, userIds: { number }): { [string]: string }
	local result: { [string]: string } = {}
	for _, userId in userIds do
		local key = tostring(userId)
		local classId = if type(value) == "table" then value[key] else nil
		result[key] = if type(classId) == "string" and GameConfig.CLASSES.DEFINITIONS[classId] ~= nil
			then classId
			else GameConfig.CLASSES.DEFAULT_CLASS_ID
	end
	return result
end

function RunRouteRules.NormalizeRoute(value: any): RunRoute?
	if type(value) ~= "table" then
		return nil
	end

	local route = value :: { [string]: any }
	-- Routes published before the final-departure policy did not carry a
	-- protocol field. Keep those readable while their old servers drain.
	local protocolVersion = if route.protocolVersion == nil
		then GameConfig.FOUNDATION.RUN_SESSION.LEGACY_REJOIN_ROUTE_PROTOCOL_MAX
		else route.protocolVersion
	local participantUserIds = RunRouteRules.ValidateParticipantUserIds(route.participantUserIds)
	if
		type(route.runId) ~= "string"
		or route.runId == ""
		or #route.runId > 96
		or not RunRouteRules.IsPositiveInteger(protocolVersion)
		or protocolVersion > 255
		or type(route.accessCode) ~= "string"
		or route.accessCode == ""
		or type(route.privateServerId) ~= "string"
		or participantUserIds == nil
		or (route.status ~= "Reserved" and route.status ~= "Active" and route.status ~= "Closed")
		or type(route.jobId) ~= "string"
		or not RunRouteRules.IsPositiveInteger(route.dayReached)
		or not RunRouteRules.IsPositiveInteger(route.partySize)
		or route.partySize ~= #participantUserIds
		or not RunRouteRules.IsPositiveInteger(route.createdAt)
		or not RunRouteRules.IsPositiveInteger(route.updatedAt)
	then
		return nil
	end

	return {
		runId = route.runId,
		protocolVersion = protocolVersion,
		accessCode = route.accessCode,
		privateServerId = route.privateServerId,
		participantUserIds = participantUserIds,
		participantClasses = RunRouteRules.NormalizeParticipantClasses(route.participantClasses, participantUserIds),
		-- A route written before modes existed has no field and stays a normal run.
		mode = RunModeRules.Normalize(route.mode),
		status = route.status,
		jobId = route.jobId,
		dayReached = route.dayReached,
		partySize = route.partySize,
		createdAt = route.createdAt,
		updatedAt = route.updatedAt,
	}
end

function RunRouteRules.UsesFinalDeparture(route: RunRoute): boolean
	return route.protocolVersion > GameConfig.FOUNDATION.RUN_SESSION.LEGACY_REJOIN_ROUTE_PROTOCOL_MAX
end

function RunRouteRules.NormalizeUserRoute(value: any): UserRoute?
	if type(value) ~= "table" then
		return nil
	end

	local route = value :: { [string]: any }
	if
		type(route.runId) ~= "string"
		or route.runId == ""
		or #route.runId > 96
		or (route.status ~= "Reserved" and route.status ~= "Active" and route.status ~= "Grace" and route.status ~= "Abandoned" and route.status ~= "Expired")
		or not RunRouteRules.IsPositiveInteger(route.dayReached)
		or not RunRouteRules.IsPositiveInteger(route.partySize)
		or type(route.expiresAt) ~= "number"
		or type(route.updatedAt) ~= "number"
	then
		return nil
	end

	return {
		runId = route.runId,
		status = route.status,
		dayReached = route.dayReached,
		partySize = route.partySize,
		expiresAt = route.expiresAt,
		updatedAt = route.updatedAt,
	}
end

function RunRouteRules.RouteContainsUser(route: RunRoute, userId: number): boolean
	return table.find(route.participantUserIds, userId) ~= nil
end

function RunRouteRules.IsAvailableRejoin(
	userRoute: UserRoute?,
	route: RunRoute?,
	userId: number,
	timestamp: number
): boolean
	return userRoute ~= nil
		and userRoute.status == "Grace"
		and userRoute.expiresAt > timestamp
		and route ~= nil
		and not RunRouteRules.UsesFinalDeparture(route)
		and route.status == "Active"
		and route.jobId ~= ""
		and RunRouteRules.RouteContainsUser(route, userId)
		and route.updatedAt + GameConfig.FOUNDATION.RUN_SESSION.ROUTE_TTL_SECONDS > timestamp
end

return table.freeze(RunRouteRules)
