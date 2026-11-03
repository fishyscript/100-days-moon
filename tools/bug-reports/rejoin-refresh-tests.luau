--!strict
-- Runs the real RejoinSystem.refresh with stubbed services, routing reads and PartyQueueSystem.
-- MemoryStore latency and the cross-place teleport itself need native verification.
local host = getfenv()
local cases = 0
local function check(condition, message)
	assert(condition, message)
	cases += 1
end

local function node(name)
	return setmetatable({ Name = name }, {
		__index = function(_, key)
			return node(key)
		end,
	})
end

local function signal()
	local handlers = {}
	return {
		Connect = function(_, callback)
			table.insert(handlers, callback)
		end,
		Fire = function(_, ...)
			for _, callback in handlers do
				callback(...)
			end
		end,
	}
end

local NOW = 1000

local function fixture(options)
	local Players = { PlayerAdded = signal(), PlayerRemoving = signal() }
	Players.GetPlayers = function()
		return {}
	end
	local snapshots = {}
	local expired = {}
	local delayed = {}
	local suspended = {}
	local function spawnThread(callback, ...)
		local thread = coroutine.create(callback)
		local ok, yielded = coroutine.resume(thread, ...)
		assert(ok, yielded)
		if coroutine.status(thread) ~= "dead" then
			table.insert(suspended, thread)
		end
		return thread
	end
	local taskDouble = {
		spawn = spawnThread,
		defer = spawnThread,
		delay = function(seconds, callback)
			table.insert(delayed, { seconds = seconds, callback = callback })
		end,
		wait = function() end,
	}
	local userRoute = options.userRoute
	local route = options.route
	local routing = {
		TryGetAvailableRejoinAsync = function()
			return true, nil, nil
		end,
		TryGetUserRouteAsync = function()
			return true, userRoute
		end,
		TryGetRouteAsync = function()
			if options.yieldOnRouteRead then
				coroutine.yield("route-read")
			end
			return true, route
		end,
		RouteContainsUser = function()
			return true
		end,
		MarkExpiredAsync = function(userId, runId)
			table.insert(expired, { userId = userId, runId = runId })
			return true
		end,
	}
	local pendingByPlayer = {}
	local partyQueue = {
		IsTeleportPending = function(player)
			return pendingByPlayer[player] == true
		end,
	}
	local function listener()
		return { listen = function() end }
	end
	local network = {
		Packets = {
			RejoinSnapshot = {
				sendTo = function(packet, player)
					table.insert(snapshots, { packet = packet, player = player })
				end,
			},
			PendingRunRecapSnapshot = { sendTo = function() end },
			RejoinCommand = listener(),
			PendingRunRecapCommand = listener(),
		},
		RejoinCommandAction = { Sync = 0, Rejoin = 1, Abandon = 2 },
		RejoinState = { None = 0, Available = 1, Joining = 2, Failed = 3 },
		PendingRunRecapCommandAction = { Sync = 0, Acknowledge = 1 },
		PendingRunRecapState = { Hidden = 0, Ready = 1, Saving = 2, Failed = 3 },
		RunResult = { None = 0, Won = 1, Lost = 2, Departed = 3 },
	}
	local data = {
		AwaitReady = function()
			return true
		end,
		IsReady = function()
			return true
		end,
		GetPendingRunRecap = function()
			return nil
		end,
		GetSnapshot = function()
			return { starDust = 0 }
		end,
		GetProfileData = function()
			return nil
		end,
		OnSnapshotChanged = function() end,
	}
	local configs = {
		PLACE_IDS = { GAME = 1 },
		FOUNDATION = {
			PROFILE = { LOAD_TIMEOUT_SECONDS = 30 },
			RUN_SESSION = {
				REJOIN_REFRESH_DELAY_SECONDS = 2,
				REJOIN_STATUS_POLL_SECONDS = 15,
				ROUTE_TTL_SECONDS = 90,
				REJOIN_COMMAND_COOLDOWN_SECONDS = 1,
				TELEPORT_DATA_KIND = "RunSession",
				TELEPORT_DATA_VERSION = 3,
			},
		},
	}
	local modules = {
		GameConfig = configs,
		FoundationNetwork = network,
		RunRouteRules = {
			UsesFinalDeparture = function()
				return false
			end,
		},
		PlayerDataService = data,
		-- The recap's index count is covered by IndexRulesTests.
		IndexRules = {
			CountForRun = function()
				return 0
			end,
		},
		RunSessionRouting = routing,
		PartyQueueSystem = partyQueue,
	}
	local services = {
		AnalyticsService = {},
		Players = Players,
		ReplicatedStorage = node("ReplicatedStorage"),
		RunService = {
			IsStudio = function()
				return true
			end,
		},
		ServerScriptService = node("ServerScriptService"),
		TeleportService = { TeleportInitFailed = signal() },
	}
	local chunk = assert(loadstring(sources.RejoinSystem, "RejoinSystem"))
	setfenv(
		chunk,
		setmetatable({
			game = {
				GetService = function(_, service)
					return assert(services[service], service)
				end,
			},
			script = node("RejoinSystem"),
			require = function(ref)
				return assert(modules[ref.Name], ref.Name)
			end,
			task = taskDouble,
			os = {
				time = function()
					return NOW
				end,
				clock = function()
					return NOW
				end,
			},
			warn = function() end,
		}, { __index = host })
	)
	local RejoinSystem = chunk()
	RejoinSystem.Init()

	local function player(id)
		local attributes = {}
		return {
			UserId = id,
			Name = "Player" .. id,
			Parent = Players,
			GetAttribute = function(_, key)
				return attributes[key]
			end,
			SetAttribute = function(_, key, value)
				attributes[key] = value
			end,
		}
	end
	return {
		Players = Players,
		player = player,
		pendingByPlayer = pendingByPlayer,
		snapshots = snapshots,
		expired = expired,
		delayed = delayed,
		resumeSuspended = function()
			local thread = table.remove(suspended, 1)
			local ok, yielded = coroutine.resume(thread)
			assert(ok, yielded)
		end,
	}
end

local function reservedRoute()
	return { runId = "run-1", status = "Reserved", expiresAt = NOW + 60, dayReached = 0 }
end
local function liveRunRoute()
	return { runId = "run-1", status = "Reserved", updatedAt = NOW - 5, jobId = "", partySize = 1, dayReached = 0 }
end

-- Orphaned Reserved route (rejoined player, no pending teleport here) must expire and unblock queueing.
do
	local f = fixture({ userRoute = reservedRoute(), route = liveRunRoute() })
	local p = f.player(42)
	f.Players.PlayerAdded:Fire(p)
	check(#f.expired == 1 and f.expired[1].runId == "run-1", "Orphaned Reserved route was not expired")
	check(p:GetAttribute("RejoinCheckPending") == false, "Orphaned Reserved route still blocks queueing")
	check(#f.snapshots == 1 and f.snapshots[1].packet.state == 0, "Unblocked player did not get an unavailable snapshot")
end

-- Reserved route while this lobby still owns the teleport keeps the in-transit hold (pre-fix behavior).
do
	local f = fixture({ userRoute = reservedRoute(), route = liveRunRoute() })
	local p = f.player(42)
	f.pendingByPlayer[p] = true
	f.Players.PlayerAdded:Fire(p)
	check(#f.expired == 0, "In-flight teleport route was expired")
	check(p:GetAttribute("RejoinCheckPending") == true, "In-flight teleport released the queue hold")
	check(#f.snapshots == 0 and f.delayed[#f.delayed].seconds == 2, "In-flight hold stopped polling")
end

-- Active route is unchanged: the game server still owns the participant.
do
	local userRoute = reservedRoute()
	userRoute.status = "Active"
	local f = fixture({ userRoute = userRoute, route = liveRunRoute() })
	local p = f.player(42)
	f.Players.PlayerAdded:Fire(p)
	check(#f.expired == 0 and p:GetAttribute("RejoinCheckPending") == true, "Active route hold changed")
end

-- A player who teleports out while the route read is in flight must not have their route expired.
do
	local f = fixture({ userRoute = reservedRoute(), route = liveRunRoute(), yieldOnRouteRead = true })
	local p = f.player(42)
	f.pendingByPlayer[p] = true
	f.Players.PlayerAdded:Fire(p)
	-- Teleport success: PartyQueueSystem clears pending, the player leaves the lobby.
	f.pendingByPlayer[p] = nil
	f.Players.PlayerRemoving:Fire(p)
	p.Parent = nil
	f.resumeSuspended()
	check(#f.expired == 0, "Departing player's in-flight Reserved route was expired")
end

-- Same race, but only PartyQueueSystem's handler has run (Parent still set): the token guard catches it.
do
	local f = fixture({ userRoute = reservedRoute(), route = liveRunRoute(), yieldOnRouteRead = true })
	local p = f.player(42)
	f.pendingByPlayer[p] = true
	f.Players.PlayerAdded:Fire(p)
	f.pendingByPlayer[p] = nil
	f.Players.PlayerRemoving:Fire(p)
	f.resumeSuspended()
	check(#f.expired == 0, "Stale refresh expired a departing player's route")
end

print("RejoinSystem refresh PASS", cases)
