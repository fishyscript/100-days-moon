--!strict

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local RunModeRules = require(ReplicatedStorage.Shared.Modules.RunModeRules)
local RunRouteRules = require(ReplicatedStorage.Shared.Modules.RunRouteRules)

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

local CONFIG = GameConfig.FOUNDATION.RUN_SESSION
local routeMap = MemoryStoreService:GetHashMap(CONFIG.ROUTE_MAP_NAME)
local userRouteMap = MemoryStoreService:GetHashMap(CONFIG.USER_ROUTE_MAP_NAME)

local studioRoutes: { [string]: RunRoute } = {}
local studioUserRoutes: { [string]: UserRoute } = {}

local isPositiveInteger = RunRouteRules.IsPositiveInteger
local normalizeRoute = RunRouteRules.NormalizeRoute
local normalizeUserRoute = RunRouteRules.NormalizeUserRoute
local routeContainsUser = RunRouteRules.RouteContainsUser
local validateParticipantUserIds = RunRouteRules.ValidateParticipantUserIds

local RunSessionRouting = {}

local function now(): number
	return os.time()
end

local function userKey(userId: number): string
	return tostring(userId)
end

local function copyArray(values: { number }): { number }
	local result: { number } = {}
	for _, value in values do
		table.insert(result, value)
	end
	return result
end

local function copyRoute(route: RunRoute): RunRoute
	return {
		runId = route.runId,
		protocolVersion = route.protocolVersion,
		accessCode = route.accessCode,
		privateServerId = route.privateServerId,
		participantUserIds = copyArray(route.participantUserIds),
		participantClasses = RunRouteRules.NormalizeParticipantClasses(
			route.participantClasses,
			route.participantUserIds
		),
		mode = RunModeRules.Normalize(route.mode),
		status = route.status,
		jobId = route.jobId,
		dayReached = route.dayReached,
		partySize = route.partySize,
		createdAt = route.createdAt,
		updatedAt = route.updatedAt,
	}
end

local function copyUserRoute(route: UserRoute): UserRoute
	return {
		runId = route.runId,
		status = route.status,
		dayReached = route.dayReached,
		partySize = route.partySize,
		expiresAt = route.expiresAt,
		updatedAt = route.updatedAt,
	}
end

local function setRouteAsync(route: RunRoute): boolean
	if RunService:IsStudio() then
		studioRoutes[route.runId] = copyRoute(route)
		return true
	end

	local succeeded, message = pcall(function()
		routeMap:SetAsync(route.runId, route, CONFIG.ROUTE_TTL_SECONDS)
	end)
	if not succeeded then
		warn(`[RunSessionRouting] Failed to write route {route.runId}: {message}`)
	end
	return succeeded
end

local function reserveUserRouteAsync(userId: number, route: UserRoute): (boolean, boolean)
	if RunService:IsStudio() then
		local key = userKey(userId)
		local current = studioUserRoutes[key]
		if
			current ~= nil
			and current.expiresAt > now()
			and current.status ~= "Abandoned"
			and current.status ~= "Expired"
		then
			return false, true
		end
		studioUserRoutes[key] = copyUserRoute(route)
		return true, false
	end

	local accepted = false
	local succeeded, message = pcall(function()
		userRouteMap:UpdateAsync(userKey(userId), function(value)
			accepted = false
			local current = normalizeUserRoute(value)
			if
				current ~= nil
				and current.expiresAt > now()
				and current.status ~= "Abandoned"
				and current.status ~= "Expired"
			then
				return nil
			end
			accepted = true
			return route
		end, CONFIG.USER_ROUTE_TTL_SECONDS)
	end)
	if not succeeded then
		warn(`[RunSessionRouting] Failed to write route for user {userId}: {message}`)
		return false, false
	end
	return accepted, not accepted
end

local function updateUserRouteForRunAsync(
	userId: number,
	expectedRunId: string,
	nextRoute: UserRoute,
	allowMissing: boolean,
	allowedStatuses: { [string]: boolean },
	minimumExpiresAt: number?
): boolean
	if RunService:IsStudio() then
		local key = userKey(userId)
		local current = studioUserRoutes[key]
		if
			(current == nil and not allowMissing)
			or (
				current ~= nil
				and (
					current.runId ~= expectedRunId
					or not allowedStatuses[current.status]
					or (minimumExpiresAt ~= nil and current.expiresAt <= minimumExpiresAt)
				)
			)
		then
			return false
		end
		studioUserRoutes[key] = copyUserRoute(nextRoute)
		return true
	end

	local accepted = false
	local succeeded, message = pcall(function()
		userRouteMap:UpdateAsync(userKey(userId), function(value)
			-- Contention can rerun this transform; acceptance belongs only to the
			-- final attempt that actually commits.
			accepted = false
			local current = normalizeUserRoute(value)
			if
				(current == nil and not allowMissing)
				or (
					current ~= nil
					and (
						current.runId ~= expectedRunId
						or not allowedStatuses[current.status]
						or (minimumExpiresAt ~= nil and current.expiresAt <= minimumExpiresAt)
					)
				)
			then
				return nil
			end
			accepted = true
			return nextRoute
		end, CONFIG.USER_ROUTE_TTL_SECONDS)
	end)
	if not succeeded then
		warn(`[RunSessionRouting] Failed to update route for user {userId}: {message}`)
		return false
	end
	return accepted
end

local function updateUserRouteStatusAsync(
	userId: number,
	expectedRunId: string,
	status: UserRouteStatus,
	allowedStatuses: { [string]: boolean }
): boolean
	if RunService:IsStudio() then
		local route = studioUserRoutes[userKey(userId)]
		if route == nil or route.runId ~= expectedRunId or not allowedStatuses[route.status] then
			return false
		end
		route.status = status
		route.expiresAt = now()
		route.updatedAt = now()
		return true
	end

	local accepted = false
	local succeeded, message = pcall(function()
		userRouteMap:UpdateAsync(userKey(userId), function(value)
			accepted = false
			local route = normalizeUserRoute(value)
			if route == nil or route.runId ~= expectedRunId or not allowedStatuses[route.status] then
				return nil
			end
			route.status = status
			route.expiresAt = now()
			route.updatedAt = now()
			accepted = true
			return route
		end, CONFIG.USER_ROUTE_TTL_SECONDS)
	end)
	if not succeeded then
		warn(`[RunSessionRouting] Failed to mark route {status} for user {userId}: {message}`)
		return false
	end
	return accepted
end

function RunSessionRouting.ReserveRunAsync(
	participantUserIds: { number },
	participantClasses: { [string]: string }?,
	mode: string?
): (RunRoute?, string?)
	local normalizedUserIds = validateParticipantUserIds(participantUserIds)
	if normalizedUserIds == nil then
		return nil, "Invalid participant list"
	end
	-- Copy before the reservation yields; a later lobby selection cannot change this expedition.
	local frozenClasses = RunRouteRules.NormalizeParticipantClasses(participantClasses, normalizedUserIds)

	local runId = HttpService:GenerateGUID(false)
	local accessCode: string
	local privateServerId: string
	if RunService:IsStudio() then
		accessCode = `studio-access-{runId}`
		privateServerId = `studio-private-{runId}`
	else
		local succeeded, first, second = pcall(function()
			return TeleportService:ReserveServerAsync(GameConfig.PLACE_IDS.GAME)
		end)
		if not succeeded or type(first) ~= "string" or first == "" then
			return nil, `ReserveServerAsync failed: {first}`
		end
		accessCode = first
		privateServerId = if type(second) == "string" then second else ""
	end

	local timestamp = now()
	local route: RunRoute = {
		runId = runId,
		protocolVersion = CONFIG.ROUTE_PROTOCOL_VERSION,
		accessCode = accessCode,
		privateServerId = privateServerId,
		participantUserIds = normalizedUserIds,
		participantClasses = frozenClasses,
		mode = RunModeRules.Normalize(mode),
		status = "Reserved",
		jobId = "",
		dayReached = 1,
		partySize = #normalizedUserIds,
		createdAt = timestamp,
		updatedAt = timestamp,
	}
	if not setRouteAsync(route) then
		return nil, "Could not persist the reserved route"
	end

	for _, userId in normalizedUserIds do
		local stored, conflicted = reserveUserRouteAsync(userId, {
			runId = runId,
			status = "Reserved",
			dayReached = 1,
			partySize = #normalizedUserIds,
			expiresAt = timestamp + CONFIG.ROUTE_TTL_SECONDS,
			updatedAt = timestamp,
		})
		if not stored then
			RunSessionRouting.CancelReservationAsync(runId)
			return nil,
				if conflicted
					then `User {userId} already belongs to an active expedition`
					else `Could not persist the reserved route for user {userId}`
		end
	end

	return copyRoute(route), nil
end

function RunSessionRouting.TryGetRouteAsync(runId: string): (boolean, RunRoute?)
	if runId == "" or #runId > 96 then
		return true, nil
	end
	if RunService:IsStudio() then
		local route = studioRoutes[runId]
		if route == nil or now() - route.updatedAt > CONFIG.ROUTE_TTL_SECONDS then
			studioRoutes[runId] = nil
			return true, nil
		end
		return true, copyRoute(route)
	end

	local succeeded, value = pcall(function()
		return routeMap:GetAsync(runId)
	end)
	if not succeeded then
		warn(`[RunSessionRouting] Failed to read route {runId}: {value}`)
		return false, nil
	end
	return true, normalizeRoute(value)
end

function RunSessionRouting.GetRouteAsync(runId: string): RunRoute?
	local _succeeded, route = RunSessionRouting.TryGetRouteAsync(runId)
	return route
end

function RunSessionRouting.TryGetUserRouteAsync(userId: number): (boolean, UserRoute?)
	if not isPositiveInteger(userId) then
		return true, nil
	end
	if RunService:IsStudio() then
		local key = userKey(userId)
		local route = studioUserRoutes[key]
		if route == nil or now() - route.updatedAt > CONFIG.USER_ROUTE_TTL_SECONDS then
			studioUserRoutes[key] = nil
			return true, nil
		end
		return true, copyUserRoute(route)
	end

	local succeeded, value = pcall(function()
		return userRouteMap:GetAsync(userKey(userId))
	end)
	if not succeeded then
		warn(`[RunSessionRouting] Failed to read route for user {userId}: {value}`)
		return false, nil
	end
	return true, normalizeUserRoute(value)
end

function RunSessionRouting.GetUserRouteAsync(userId: number): UserRoute?
	local _succeeded, route = RunSessionRouting.TryGetUserRouteAsync(userId)
	return route
end

function RunSessionRouting.TryGetAvailableRejoinAsync(userId: number): (boolean, UserRoute?, RunRoute?)
	local userReadSucceeded, userRoute = RunSessionRouting.TryGetUserRouteAsync(userId)
	if not userReadSucceeded then
		return false, nil, nil
	end
	if userRoute == nil or userRoute.status ~= "Grace" or userRoute.expiresAt <= now() then
		return true, nil, nil
	end

	local routeReadSucceeded, route = RunSessionRouting.TryGetRouteAsync(userRoute.runId)
	if not routeReadSucceeded then
		return false, nil, nil
	end
	if not RunRouteRules.IsAvailableRejoin(userRoute, route, userId, now()) then
		return true, nil, nil
	end
	return true, userRoute, route
end

function RunSessionRouting.GetAvailableRejoinAsync(userId: number): (UserRoute?, RunRoute?)
	local _succeeded, userRoute, route = RunSessionRouting.TryGetAvailableRejoinAsync(userId)
	return userRoute, route
end

function RunSessionRouting.ActivateRunAsync(runId: string, jobId: string, dayReached: number): RunRoute?
	if runId == "" or jobId == "" or not isPositiveInteger(dayReached) then
		return nil
	end

	if RunService:IsStudio() then
		local route = studioRoutes[runId]
		if route == nil or route.status == "Closed" or (route.jobId ~= "" and route.jobId ~= jobId) then
			return nil
		end
		route.status = "Active"
		route.jobId = jobId
		route.dayReached = dayReached
		route.updatedAt = now()
		return copyRoute(route)
	end

	local accepted: RunRoute? = nil
	local succeeded, message = pcall(function()
		routeMap:UpdateAsync(runId, function(value)
			-- UpdateAsync can retry this callback after a contention conflict. Never
			-- retain an accepted value from an earlier attempt that did not win.
			accepted = nil
			local route = normalizeRoute(value)
			if route == nil or route.status == "Closed" or (route.jobId ~= "" and route.jobId ~= jobId) then
				return nil
			end
			route.status = "Active"
			route.jobId = jobId
			route.dayReached = dayReached
			route.updatedAt = now()
			accepted = copyRoute(route)
			return route
		end, CONFIG.ROUTE_TTL_SECONDS)
	end)
	if not succeeded then
		warn(`[RunSessionRouting] Failed to activate route {runId}: {message}`)
		return nil
	end
	return accepted
end

function RunSessionRouting.HeartbeatRunAsync(runId: string, jobId: string, dayReached: number): boolean
	return RunSessionRouting.ActivateRunAsync(runId, jobId, math.max(1, math.floor(dayReached))) ~= nil
end

function RunSessionRouting.MarkConnectedAsync(
	runId: string,
	userId: number,
	dayReached: number,
	partySize: number
): boolean
	return updateUserRouteForRunAsync(userId, runId, {
		runId = runId,
		status = "Active",
		dayReached = math.max(1, math.floor(dayReached)),
		partySize = math.max(1, math.floor(partySize)),
		expiresAt = now() + CONFIG.USER_ROUTE_TTL_SECONDS,
		updatedAt = now(),
	}, true, { Reserved = true, Active = true }, nil)
end

function RunSessionRouting.ClaimRejoinAsync(
	runId: string,
	userId: number,
	dayReached: number,
	partySize: number
): boolean
	local routeReadSucceeded, route = RunSessionRouting.TryGetRouteAsync(runId)
	if not routeReadSucceeded or route == nil or RunRouteRules.UsesFinalDeparture(route) then
		return false
	end
	return updateUserRouteForRunAsync(userId, runId, {
		runId = runId,
		status = "Active",
		dayReached = math.max(1, math.floor(dayReached)),
		partySize = math.max(1, math.floor(partySize)),
		expiresAt = now() + CONFIG.USER_ROUTE_TTL_SECONDS,
		updatedAt = now(),
	}, false, { Grace = true }, now())
end

function RunSessionRouting.MarkDisconnectedAsync(
	runId: string,
	userId: number,
	dayReached: number,
	partySize: number,
	expiresAt: number
): boolean
	local routeReadSucceeded, route = RunSessionRouting.TryGetRouteAsync(runId)
	if not routeReadSucceeded or route == nil or RunRouteRules.UsesFinalDeparture(route) then
		return false
	end
	return updateUserRouteForRunAsync(userId, runId, {
		runId = runId,
		status = "Grace",
		dayReached = math.max(1, math.floor(dayReached)),
		partySize = math.max(1, math.floor(partySize)),
		expiresAt = expiresAt,
		updatedAt = now(),
	}, true, { Reserved = true, Active = true, Grace = true }, nil)
end

function RunSessionRouting.MarkAbandonedAsync(userId: number, expectedRunId: string): boolean
	return updateUserRouteStatusAsync(userId, expectedRunId, "Abandoned", { Grace = true })
end

function RunSessionRouting.MarkExpiredAsync(userId: number, expectedRunId: string): boolean
	return updateUserRouteStatusAsync(userId, expectedRunId, "Expired", {
		Reserved = true,
		Active = true,
		Grace = true,
		Expired = true,
	})
end

function RunSessionRouting.CancelReservationAsync(runId: string): boolean
	local route: RunRoute?
	if RunService:IsStudio() then
		local current = studioRoutes[runId]
		if current == nil or current.status ~= "Reserved" then
			return false
		end
		current.status = "Closed"
		current.updatedAt = now()
		route = copyRoute(current)
	else
		local cancelled: RunRoute? = nil
		local succeeded, message = pcall(function()
			routeMap:UpdateAsync(runId, function(value)
				cancelled = nil
				local current = normalizeRoute(value)
				if current == nil or current.status ~= "Reserved" then
					return nil
				end
				current.status = "Closed"
				current.updatedAt = now()
				cancelled = copyRoute(current)
				return current
			end, CONFIG.ROUTE_TTL_SECONDS)
		end)
		if not succeeded then
			warn(`[RunSessionRouting] Failed to cancel route {runId}: {message}`)
			return false
		end
		route = cancelled
	end
	if route == nil then
		return false
	end
	task.spawn(function()
		local pending: { [number]: boolean } = {}
		for _, userId in (route :: RunRoute).participantUserIds do
			pending[userId] = true
		end
		while next(pending) ~= nil do
			for userId in pending do
				if RunSessionRouting.MarkExpiredAsync(userId, runId) then
					pending[userId] = nil
					continue
				end
				local readSucceeded, userRoute = RunSessionRouting.TryGetUserRouteAsync(userId)
				if
					readSucceeded
					and (
						userRoute == nil
						or userRoute.runId ~= runId
						or userRoute.status == "Abandoned"
						or userRoute.status == "Expired"
					)
				then
					pending[userId] = nil
				end
			end
			if next(pending) ~= nil then
				task.wait(CONFIG.ROUTE_WRITE_RETRY_SECONDS)
			end
		end
	end)
	return true
end

function RunSessionRouting.CloseRunAsync(runId: string, jobId: string): boolean
	local route: RunRoute?
	if RunService:IsStudio() then
		local current = studioRoutes[runId]
		if current == nil or current.jobId ~= jobId then
			return false
		end
		current.status = "Closed"
		current.updatedAt = now()
		route = copyRoute(current)
	else
		local accepted: RunRoute? = nil
		local succeeded, message = pcall(function()
			routeMap:UpdateAsync(runId, function(value)
				accepted = nil
				local current = normalizeRoute(value)
				if current == nil or current.jobId ~= jobId then
					return nil
				end
				current.status = "Closed"
				current.updatedAt = now()
				accepted = copyRoute(current)
				return current
			end, CONFIG.ROUTE_TTL_SECONDS)
		end)
		if not succeeded then
			warn(`[RunSessionRouting] Failed to close route {runId}: {message}`)
			return false
		end
		route = accepted
	end
	if route == nil then
		return false
	end
	for _, userId in route.participantUserIds do
		RunSessionRouting.MarkExpiredAsync(userId, runId)
	end
	return true
end

function RunSessionRouting.RouteContainsUser(route: RunRoute, userId: number): boolean
	return routeContainsUser(route, userId)
end

return RunSessionRouting
