--!strict
-- Runs the real queue handlers with a controllable scheduler and service boundaries.
-- Physics, ByteNet transport, and actual cross-place teleport need native verification.
local host = getfenv()
local cases = 0
local function check(condition, message)
	assert(condition, message)
	cases += 1
end

local vectorMeta = {}
local function vector(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, vectorMeta)
end
vectorMeta.__add = function(a, b)
	return vector(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
vectorMeta.__sub = function(a, b)
	return vector(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
vectorMeta.__unm = function(a)
	return vector(-a.X, -a.Y, -a.Z)
end
vectorMeta.__mul = function(a, b)
	return vector(a.X * b, a.Y * b, a.Z * b)
end
vectorMeta.__div = function(a, b)
	return vector(a.X / b, a.Y / b, a.Z / b)
end
vectorMeta.__index = function(a, key)
	if key == "Magnitude" then
		return math.sqrt(a.X ^ 2 + a.Y ^ 2 + a.Z ^ 2)
	end
	if key == "Unit" then
		return a / a.Magnitude
	end
	if key == "Cross" then
		return function(u, v)
			return vector(u.Y * v.Z - u.Z * v.Y, u.Z * v.X - u.X * v.Z, u.X * v.Y - u.Y * v.X)
		end
	end
	if key == "Dot" then
		return function(u, v)
			return u.X * v.X + u.Y * v.Y + u.Z * v.Z
		end
	end
end
local Vector = { new = vector, zero = vector(), yAxis = vector(0, 1, 0) }
local function frame(position)
	return {
		Position = position,
		LookVector = vector(0, 0, -1),
		PointToWorldSpace = function(_, point)
			return position + point
		end,
		PointToObjectSpace = function(_, point)
			return point - position
		end,
		VectorToObjectSpace = function(_, direction)
			return direction
		end,
	}
end
local function node(name)
	return setmetatable({
		Name = name,
		WaitForChild = function(_, key)
			return node(key)
		end,
	}, {
		__index = function(_, key)
			return node(key)
		end,
	})
end
local constructor = { new = vector, fromRGB = vector, fromScale = vector, fromOffset = vector }
local configChunk = assert(loadstring(sources.QueueConfig, "QueueConfig"))
setfenv(
	configChunk,
	setmetatable({
		Vector3 = Vector,
		Color3 = constructor,
		UDim2 = constructor,
		Enum = node("Enum"),
	}, { __index = host })
)
local CONFIG = configChunk()
-- The artist's countdown colour; the queue must never change it (human, chat, 2026-11-07).
local AUTHORED_COLOR = "authored-color"

local function fixture(options)
	options = options or {}
	local now = 0
	local ready = {}
	local delayed = {}
	local roster = {}
	local reserveRequests = {}
	local teleportRequests = {}
	local collisionPairs = {}
	local Players = {}
	local actions = { Sync = 0, Remove = 1 }
	local taskDouble = {}
	local function enqueue(callback, ...)
		local thread = coroutine.create(callback)
		table.insert(ready, { thread = thread, args = { ... } })
		return thread
	end
	taskDouble.spawn = enqueue
	taskDouble.defer = enqueue
	taskDouble.wait = function(seconds)
		return coroutine.yield(seconds)
	end
	taskDouble.delay = function(seconds, callback)
		table.insert(delayed, { due = now + seconds, callback = callback })
	end
	local routing = {
		ReserveRunAsync = function(userIds, classes, mode)
			table.insert(
				reserveRequests,
				{ userIds = userIds, classes = classes, mode = mode, text = options.state.countdownText.Text }
			)
			if options.reserveYield then
				coroutine.yield("reservation")
			end
			if options.reserveFailure then
				return nil, "fixture reservation failed"
			end
			return { runId = "run-1", accessCode = "server-1" }, nil
		end,
		CancelReservationAsync = function() end,
	}
	local data = {
		IsReady = function(player)
			return player.ready ~= false
		end,
		GetEquippedClassId = function()
			return "Astronaut"
		end,
	}
	local teleport = {
		TeleportAsync = function(_, placeId, members, teleportOptions)
			table.insert(teleportRequests, {
				placeId = placeId,
				members = members,
				options = teleportOptions,
				text = options.state.countdownText.Text,
			})
			if #teleportRequests <= (options.teleportFailures or 0) then
				error("fixture teleport failed")
			end
			return true
		end,
	}
	local services = {
		Players = Players,
		ReplicatedStorage = node("ReplicatedStorage"),
		ServerScriptService = node("ServerScriptService"),
		-- A flat floor at Y = 0 everywhere unless a case removes it or blocks standing room.
		Workspace = {
			GetServerTimeNow = function()
				return now
			end,
			Raycast = function(_, origin, direction)
				if math.abs(direction.X) + math.abs(direction.Z) > 0.001 then -- A path check: open unless a wall is set.
					if options.wallBetween and options.wallBetween(origin, origin + direction) then
						return { Position = origin, Normal = vector(0, 0, 1) }
					end
					return nil
				end
				if options.noFloor then
					return nil
				end
				local floorY = if options.floorYAt then options.floorYAt(origin) else 0
				return { Position = vector(origin.X, floorY, origin.Z), Normal = vector(0, 1, 0) }
			end,
			GetPartBoundsInBox = function(_, boxFrame)
				if options.blockedAt and options.blockedAt(boxFrame.Position) then
					return { {} }
				end
				return {}
			end,
		},
		TeleportService = teleport,
		RunService = {
			IsStudio = function()
				return options.studio == true
			end,
		},
		PhysicsService = {
			IsCollisionGroupRegistered = function()
				return true
			end,
			GetRegisteredCollisionGroups = function()
				return {
					{ name = "Default" },
					{ name = CONFIG.WALL_COLLISION_GROUP_NAME },
					{ name = CONFIG.LOCKED_WALL_COLLISION_GROUP_NAME },
					{ name = CONFIG.PROXY_COLLISION_GROUP_NAME },
				}
			end,
			CollisionGroupSetCollidable = function(_, a, b, enabled)
				collisionPairs[a .. ":" .. b] = enabled
				collisionPairs[b .. ":" .. a] = enabled
			end,
		},
	}
	Players.GetPlayerFromCharacter = function(_, character)
		return character.player
	end
	local createdPlayers = {}
	Players.GetPlayers = function()
		return createdPlayers
	end
	local function instance(className)
		return {
			Name = className,
			Destroy = function(self)
				self.Parent = nil
			end,
			SetTeleportData = function(self, value)
				self.data = value
			end,
			-- PartyQueueSystem's analytics event; nothing here listens to it.
			Fire = function() end,
		}
	end
	local network = {
		PartyQueueAction = { Confirm = 0, Cancel = 1 },
		PartyRosterAction = actions,
		Packets = { PartyRosterState = {
			sendTo = function(packet, player)
				roster[player] = packet
			end,
		} },
	}
	local configs = {
		LOBBY_QUEUE = CONFIG,
		PLACE_IDS = { GAME = 114300851838412 },
		RUN = {
			PLAYER_READY_TIMEOUT_SECONDS = 60,
			MODES = { NORMAL = "Normal", INFINITE = "Infinite" },
		},
		FOUNDATION = {
			RUN_SESSION = {
				ROUTE_WRITE_RETRY_SECONDS = 1,
				TELEPORT_DATA_KIND = "RunSession",
				TELEPORT_DATA_VERSION = 3,
			},
		},
	}
	local modules = { GameConfig = configs, Network = network, PlayerDataService = data, RunSessionRouting = routing }
	local chunk = assert(loadstring(sources.PartyQueueSystem, "PartyQueueSystem"))
	setfenv(
		chunk,
		setmetatable({
			game = {
				GetService = function(_, service)
					return assert(services[service], service)
				end,
			},
			require = function(ref)
				return assert(modules[ref.Name], ref.Name)
			end,
			Vector3 = Vector,
			CFrame = {
				lookAt = function(position)
					return frame(position)
				end,
				new = function(position)
					return frame(position)
				end,
			},
			RaycastParams = {
				new = function()
					return {}
				end,
			},
			OverlapParams = {
				new = function()
					return {}
				end,
			},
			Enum = node("Enum"),
			Instance = { new = instance },
			task = taskDouble,
			os = {
				clock = function()
					return now
				end,
			},
			warn = function() end,
		}, { __index = host })
	)
	local queue = chunk()
	local state = {
		index = options.zoneIndex or 1,
		phase = "Available",
		barrierParts = { {} },
		zonePart = { Position = vector(), Size = vector(20, 2, 20), CFrame = frame(vector()) },
		partyText = { Text = "AVAILABLE" },
		countdownBillboard = { Enabled = false },
		countdownText = { Text = "", TextColor3 = AUTHORED_COLOR },
		countdownSampledAt = 0,
		countdownRate = CONFIG.COUNTDOWN_NORMAL_RATE,
		countdownRemainingSeconds = 0,
		countdownDisplayedSeconds = 0,
		countdownRevision = 0,
		capacity = 0,
		memberCount = 0,
		members = {},
		memberOrder = {},
		pendingTeleportMembers = {},
		teleportAttempts = {},
		teleportRetryScheduled = {},
		teleportRevision = 0,
		teleportRetryDeadline = 0,
		teleportCleanupDeadline = 0,
		runReservationCommitted = false,
	}
	options.state = state
	local function player(id)
		local rootProperties = {
			Position = vector(0, 3, 0),
			CFrame = frame(vector(0, 3, 0)),
			IsA = function()
				return true
			end,
		}
		local root = setmetatable({}, {
			__index = rootProperties,
			__newindex = function(_, key, value)
				rootProperties[key] = value
				if key == "CFrame" then
					rootProperties.Position = value.Position
				end
			end,
		})
		local character
		rootProperties.FindFirstAncestorOfClass = function()
			return character
		end
		character = {
			FindFirstChild = function(_, key)
				return if key == "HumanoidRootPart" then root else nil
			end,
			FindFirstChildOfClass = function()
				return { Health = 100 }
			end,
		}
		local attributes = {}
		local p = {
			UserId = id,
			Name = "Player" .. id,
			Character = character,
			Parent = Players,
			GetAttribute = function(_, key)
				return attributes[key]
			end,
			SetAttribute = function(_, key, value)
				attributes[key] = value
			end,
		}
		character.player = p
		table.insert(createdPlayers, p)
		local hit = {
			FindFirstAncestorOfClass = function()
				return character
			end,
		}
		return p, hit, root
	end
	local function resumeOne()
		local entry = table.remove(ready, 1)
		if entry == nil then
			return nil
		end
		local success, yielded = coroutine.resume(entry.thread, table.unpack(entry.args))
		assert(success, yielded)
		if coroutine.status(entry.thread) ~= "dead" then
			table.insert(ready, { thread = entry.thread, args = {} })
		end
		return yielded
	end
	-- Another zone sharing this queue (cooldowns are per zone index).
	local function otherZone(index, position)
		local other = table.clone(state)
		other.index = index
		other.phase = "Available"
		other.members = {}
		other.memberOrder = {}
		other.memberCount = 0
		other.capacity = 0
		other.pendingTeleportMembers = {}
		other.teleportAttempts = {}
		other.teleportRetryScheduled = {}
		other.partyText = { Text = "AVAILABLE" }
		other.countdownBillboard = { Enabled = false }
		other.countdownText = { Text = "", TextColor3 = AUTHORED_COLOR }
		other.barrierParts = { {} }
		other.zonePart = { Position = position, Size = vector(20, 2, 20), CFrame = frame(position) }
		return other
	end
	return {
		queue = queue,
		state = state,
		otherZone = otherZone,
		player = player,
		roster = roster,
		actions = actions,
		reserveRequests = reserveRequests,
		teleportRequests = teleportRequests,
		collisionPairs = collisionPairs,
		resumeOne = resumeOne,
		advance = function(seconds)
			now += seconds
		end,
		-- Runs the task.delay callbacks that are due.
		runDue = function()
			local due = {}
			for i = #delayed, 1, -1 do
				if delayed[i].due <= now then
					table.insert(due, 1, table.remove(delayed, i))
				end
			end
			for _, entry in due do
				entry.callback()
			end
		end,
		countdown = function()
			resumeOne() -- Begin the countdown and wait for its first server sample.
			now += 20
			resumeOne() -- Expire the real countdown and schedule route reservation.
		end,
	}
end

local function openQueue(f, capacity)
	local leader, hit = f.player(10)
	f.queue.tryEnterZone(f.state, hit)
	f.queue.handleConfirm(leader, capacity)
	return leader
end

-- Removing the phase's reservation status or restoring a numeric zero must fail this case.
do
	local f = fixture({ reserveYield = true })
	local leader = openQueue(f, 2)
	f.countdown()
	check(f.state.phase == "Teleporting", "Expired countdown did not enter the authoritative teleport phase")
	check(
		f.state.countdownBillboard.Enabled
			and f.state.countdownText.Text ~= ""
			and tonumber(f.state.countdownText.Text) == nil,
		"Expired queue displays a frozen zero instead of an active teleport status"
	)
	check(f.roster[leader].locked, "Roster remains editable during reservation")
	f.resumeOne()
	check(#f.reserveRequests == 1 and #f.teleportRequests == 0, "Reservation wait bypassed or duplicated the teleport")
	check(tonumber(f.reserveRequests[1].text) == nil, "Reservation sees a stale numeric countdown")
	f.advance(8)
	check(tonumber(f.state.countdownText.Text) == nil, "Slow reservation restored a frozen countdown")
	f.resumeOne()
	check(
		#f.teleportRequests == 1 and tonumber(f.teleportRequests[1].text) == nil,
		"Teleport request lost active status"
	)
	check(
		f.teleportRequests[1].members[1] == leader and f.teleportRequests[1].options.data.runId == "run-1",
		"Transition changed the reserved participant or route payload"
	)
end

-- Existing selection protection: early guests must leave and then join/count once after confirmation.
do
	local f = fixture()
	local leader, leaderHit = f.player(10)
	local guest, guestHit, guestRoot = f.player(20)
	f.queue.configureCollisionGroups()
	f.queue.tryEnterZone(f.state, leaderHit)
	check(
		f.state.barrierParts[1].CollisionGroup == CONFIG.LOCKED_WALL_COLLISION_GROUP_NAME,
		"Host selection did not lock authored barriers"
	)
	check(
		f.collisionPairs[CONFIG.LOCKED_WALL_COLLISION_GROUP_NAME .. ":Default"] == true,
		"Selection barriers allow unqueued character collisions through"
	)
	f.queue.tryEnterZone(f.state, guestHit)
	check(f.state.memberCount == 1 and f.queue.zoneByPlayer[guest] == nil, "Early guest was silently counted")
	check(math.abs(guestRoot.CFrame.Position.Z) > 10, "Overlapping early guest was left stranded inside selection")
	f.queue.handleConfirm(leader, 2)
	check(
		f.state.partyText.Text == "1 / 2" and f.state.barrierParts[1].CollisionGroup == CONFIG.WALL_COLLISION_GROUP_NAME,
		"Confirmed duo failed to reopen admission"
	)
	guestRoot.CFrame = frame(vector(0, 3, 0)) -- Guest walks back in immediately after the host confirms.
	f.queue.tryEnterZone(f.state, guestHit)
	check(f.state.memberCount == 1, "Released guest bypassed the reentry cooldown")
	check(
		math.abs(guestRoot.CFrame.Position.Z) > 10,
		"Cooldown ignored an early guest touch but stranded that uncounted guest inside the open queue"
	)
	guestRoot.CFrame = frame(vector(100, 3, 100))
	f.queue.tryEnterZone(f.state, guestHit)
	check(guestRoot.CFrame.Position.X == 100, "Remote limb touch displaced a player whose root is outside the zone")
	f.advance(1)
	guestRoot.CFrame = frame(vector(0, 3, 0))
	f.queue.tryEnterZone(f.state, guestHit)
	check(
		f.state.partyText.Text == "2 / 2" and f.roster[leader].members[2].userId == 20,
		"Guest reentry after host confirmation did not update occupancy and roster"
	)
	f.queue.tryEnterZone(f.state, guestHit)
	check(f.state.memberCount == 2, "Repeat touch duplicated a party member")
	local outsider, outsiderHit = f.player(30)
	f.queue.tryEnterZone(f.state, outsiderHit)
	check(f.queue.zoneByPlayer[outsider] == nil and f.state.memberCount == 2, "Full party accepted an extra member")
end

do
	local f = fixture()
	openQueue(f, 1)
	check(f.state.countdownText.Text == "00:20", "Full solo crew jumped to five seconds")
	check(f.state.countdownText.TextColor3 == AUTHORED_COLOR, "Full crew countdown changed the authored colour")
	f.resumeOne()
	f.advance(1)
	f.resumeOne()
	check(f.state.countdownText.Text == "00:17", "Full crew did not consume three seconds per real second")
	f.advance(4)
	f.resumeOne()
	check(f.state.countdownText.Text == "00:05", "Full crew timer drifted from 3x speed")
	check(f.state.countdownText.TextColor3 == AUTHORED_COLOR, "Five-second countdown changed the authored colour")
	f.advance(1)
	f.resumeOne()
	check(f.state.phase == "Open" and f.state.countdownText.Text == "00:02", "Warning changed full-crew speed")
	f.advance(0.7)
	f.resumeOne()
	check(
		f.state.phase == "Teleporting" and f.state.countdownText.Text == CONFIG.TELEPORTING_TEXT,
		"Full crew did not depart at the 3x deadline"
	)
end

do
	local f = fixture()
	openQueue(f, 2)
	check(f.state.countdownText.Text == "00:20", "Normal countdown lost minutes:seconds formatting")
	check(f.state.countdownText.TextColor3 == AUTHORED_COLOR, "Unfilled crew timer changed the authored colour")
	f.resumeOne()
	f.advance(14)
	f.resumeOne()
	check(f.state.countdownText.Text == "00:06", "Unfilled crew did not tick at normal speed")
	check(f.state.countdownText.TextColor3 == AUTHORED_COLOR, "Six-second timer changed the authored colour")
	f.advance(1)
	f.resumeOne()
	check(f.state.countdownText.Text == "00:05", "Unfilled crew missed the five-second boundary")
	check(
		f.state.countdownText.TextColor3 == AUTHORED_COLOR,
		"Unfilled crew changed the authored colour at five seconds"
	)
	f.advance(1)
	f.resumeOne()
	check(
		f.state.countdownText.Text == "00:04" and f.state.countdownText.TextColor3 == AUTHORED_COLOR,
		"Countdown below five seconds changed the authored colour"
	)
	f.queue.resetZone(f.state, false)
	check(f.state.countdownText.TextColor3 == AUTHORED_COLOR, "Reset changed the authored colour")
end

do
	local f = fixture()
	openQueue(f, 2)
	f.resumeOne()
	f.advance(2.25)
	local guest, hit = f.player(20)
	f.queue.tryEnterZone(f.state, hit)
	check(f.state.countdownText.Text == "00:18", "Filling a crew skipped time or retroactively accelerated it")
	check(f.state.countdownText.TextColor3 == AUTHORED_COLOR, "Filling a crew changed the authored colour")
	f.resumeOne()
	f.advance(1)
	f.resumeOne()
	check(f.state.countdownText.Text == "00:15", "Late full crew did not switch to 3x speed")
	f.queue.tryEnterZone(f.state, hit)
	check(f.state.countdownText.Text == "00:15", "Repeated touch reset the countdown")
	f.advance(0.25)
	f.queue.handlePlayerRemoving(guest)
	check(f.state.countdownText.Text == "00:14", "Departure lost the prior full-crew elapsed time")
	f.advance(1)
	f.resumeOne()
	check(f.state.countdownText.Text == "00:13", "Crew did not return to normal speed after a member left")
end

do
	local f = fixture()
	openQueue(f, 2)
	f.resumeOne()
	f.advance(17)
	f.resumeOne()
	local guest, hit = f.player(20)
	f.queue.tryEnterZone(f.state, hit)
	check(f.state.countdownText.Text == "00:03", "Late full crew changed the remaining time")
	f.queue.handlePlayerRemoving(guest)
	check(f.state.countdownText.TextColor3 == AUTHORED_COLOR, "Leaving a full crew changed the authored colour")
	f.advance(3)
	f.resumeOne()
	check(f.state.phase == "Teleporting", "Late departure prevented the countdown from finishing")
end

do
	local f = fixture({ reserveFailure = true })
	local leader = openQueue(f, 2)
	f.countdown()
	f.resumeOne()
	check(
		f.state.phase == "Available" and not f.state.countdownBillboard.Enabled and f.state.countdownText.Text == "",
		"Reservation failure left a stuck transition label"
	)
	check(f.queue.zoneByPlayer[leader] == nil and not f.roster[leader].active, "Reservation failure trapped the party")
	check(not f.queue.IsTeleportPending(leader), "Reservation failure left the player marked as in transit")
end

do
	local f = fixture({ teleportFailures = 2 })
	openQueue(f, 2)
	f.countdown()
	f.resumeOne()
	check(#f.teleportRequests == 1 and tonumber(f.state.countdownText.Text) == nil, "First retry lost teleport status")
	f.advance(1)
	f.resumeOne()
	check(
		#f.teleportRequests == 2 and f.state.phase == "Teleporting",
		"Second teleport attempt did not preserve the transition"
	)
	f.advance(1)
	f.resumeOne()
	check(
		#f.teleportRequests == 3 and f.state.runReservationCommitted,
		"Bounded retry no longer commits a successful route"
	)
end

do
	local f = fixture({ teleportFailures = 3 })
	local leader = openQueue(f, 2)
	f.countdown()
	for _ = 1, 3 do
		f.resumeOne()
		f.advance(1)
	end
	check(
		#f.teleportRequests == 3 and f.state.phase == "Available" and f.state.countdownText.Text == "",
		"Retry exhaustion left a frozen transition instead of releasing the queue"
	)
	check(
		f.queue.zoneByPlayer[leader] == nil and not f.roster[leader].active,
		"Retry exhaustion did not release roster members"
	)
	check(not f.queue.IsTeleportPending(leader), "Retry exhaustion left the player marked as in transit")
end

-- RejoinSystem only holds a Reserved route open while this reports the teleport as pending; a quit on
-- the teleport screen (or a fresh Player after rejoin) must report false so the orphaned route expires.
do
	local f = fixture({ reserveYield = true })
	local leader = openQueue(f, 2)
	local guest, guestHit = f.player(20)
	local outsider = f.player(30)
	f.queue.tryEnterZone(f.state, guestHit)
	check(f.state.memberCount == 2, "Duo fixture did not fill before departure")
	check(not f.queue.IsTeleportPending(leader), "Open countdown reported a pending teleport")
	f.countdown()
	check(
		f.state.phase == "Teleporting" and f.queue.IsTeleportPending(leader) and f.queue.IsTeleportPending(guest),
		"Teleport was not pending before the route reservation was written"
	)
	check(not f.queue.IsTeleportPending(outsider), "Unqueued player reported a pending teleport")
	f.resumeOne()
	check(f.queue.IsTeleportPending(guest), "Reservation wait dropped the pending teleport")
	f.resumeOne()
	check(
		f.state.runReservationCommitted and #f.teleportRequests == 1 and f.queue.IsTeleportPending(guest),
		"Committed teleport stopped counting as pending before the player left the lobby"
	)
	f.queue.handlePlayerRemoving(guest)
	check(not f.queue.IsTeleportPending(guest), "Departed player still reported a pending teleport")
	check(f.queue.IsTeleportPending(leader), "Partner departure cleared the remaining member's pending teleport")
	local rejoinedGuest = f.player(20)
	check(not f.queue.IsTeleportPending(rejoinedGuest), "Rejoined player inherited the old teleport")
	f.queue.handlePlayerRemoving(leader)
	check(
		f.state.phase == "Available" and not f.queue.IsTeleportPending(leader),
		"Last departure left a teleport pending"
	)
end

do
	local f = fixture()
	local leader = openQueue(f, 2)
	f.countdown()
	f.queue.handleRosterRequest({ action = f.actions.Remove, targetUserId = leader.UserId }, leader)
	check(f.state.phase == "Teleporting" and f.state.memberCount == 1, "Leader disband bypassed teleport lock")
	f.queue.handlePlayerRemoving(leader)
	check(
		f.state.phase == "Available" and f.state.countdownText.Text == "",
		"Departure left an empty queue stuck teleporting"
	)
end

-- Infinite mode (docs/specs/infinite-mode.md): zones 5 and 6 read INFINITE and reserve an
-- infinite route; the mode never rides in teleport data.
do
	for _, zoneIndex in { 5, 6 } do
		local f = fixture({ zoneIndex = zoneIndex })
		check(f.state.partyText.Text == "AVAILABLE", "Fixture starts with the authored text")
		local leader = openQueue(f, 2)
		check(f.state.partyText.Text == "INFINITE 1 / 2", `Zone {zoneIndex} open text`)
		f.countdown()
		f.resumeOne()
		check(
			#f.reserveRequests == 1 and f.reserveRequests[1].mode == "Infinite",
			`Zone {zoneIndex} reserves an infinite run`
		)
		check(f.teleportRequests[1].options.data.mode == nil, "The mode is not in teleport data")
		f.queue.handlePlayerRemoving(leader)
		check(f.state.partyText.Text == "INFINITE", `Zone {zoneIndex} resets to INFINITE`)
	end
	for _, zoneIndex in { 1, 4 } do
		local f = fixture({ zoneIndex = zoneIndex })
		local leader = openQueue(f, 2)
		check(f.state.partyText.Text == "1 / 2", `Zone {zoneIndex} open text stays plain`)
		f.countdown()
		f.resumeOne()
		check(f.reserveRequests[1].mode == "Normal", `Zone {zoneIndex} reserves a normal run`)
		f.queue.handlePlayerRemoving(leader)
		check(f.state.partyText.Text == "AVAILABLE", `Zone {zoneIndex} resets to AVAILABLE`)
	end
end

-- Leaving a party: the same zone refuses the player for SAME_ZONE_REJOIN_COOLDOWN_SECONDS, other
-- zones only for the short reentry block, and released players land LEAVE_EXIT_OFFSET_STUDS out.
local NEAR_EXIT = 10 + CONFIG.EXIT_OFFSET_STUDS
local FAR_EXIT = 10 + CONFIG.LEAVE_EXIT_OFFSET_STUDS
local function horizontalDistance(root)
	local position = root.CFrame.Position
	return math.sqrt(position.X ^ 2 + position.Z ^ 2)
end

do -- A member who leaves can't walk back into the same party until the cooldown ends.
	local f = fixture()
	local leader = openQueue(f, 3)
	local guest, guestHit, guestRoot = f.player(20)
	f.queue.tryEnterZone(f.state, guestHit)
	check(f.state.memberCount == 2, "Guest did not join the open party")
	f.queue.handleRosterRequest({ action = f.actions.Remove, targetUserId = guest.UserId }, guest)
	check(f.state.memberCount == 1 and f.queue.zoneByPlayer[guest] == nil, "Self-leave kept the guest")
	check(
		math.abs(horizontalDistance(guestRoot) - FAR_EXIT) < 0.01,
		"Self-leave did not land the guest at the far exit"
	)
	check(
		guest:GetAttribute(CONFIG.BLOCKED_ZONE_ATTRIBUTE_NAME) == f.state.index,
		"The block was not published for the guest's client wall"
	)
	check(
		guest:GetAttribute(CONFIG.BLOCKED_UNTIL_ATTRIBUTE_NAME) == CONFIG.SAME_ZONE_REJOIN_COOLDOWN_SECONDS,
		"The published block does not end with the cooldown"
	)
	f.advance(1)
	guestRoot.CFrame = frame(vector(0, 3, 0))
	f.queue.tryEnterZone(f.state, guestHit)
	check(f.state.memberCount == 1, "Left guest rejoined the same zone inside the cooldown")
	check(horizontalDistance(guestRoot) < 0.01, "A refused guest was pushed out instead of being left alone")
	f.advance(CONFIG.SAME_ZONE_REJOIN_COOLDOWN_SECONDS)
	f.runDue()
	check(f.state.memberCount == 2, "A guest standing in the zone when the cooldown ended was not admitted")
	check(f.queue.sameZoneBlockedUntil[guest] == nil, "An expired cooldown entry was kept")
	check(guest:GetAttribute(CONFIG.BLOCKED_ZONE_ATTRIBUTE_NAME) == nil, "The expired block was still published")
	check(f.roster[leader].members[2].userId == 20, "Rejoined guest missing from the roster")
end

do -- A guest waiting just beside the zone when the cooldown ends isn't pulled into it.
	local f = fixture()
	openQueue(f, 3)
	local guest, guestHit, guestRoot = f.player(20)
	f.queue.tryEnterZone(f.state, guestHit)
	f.queue.handleRosterRequest({ action = f.actions.Remove, targetUserId = guest.UserId }, guest)
	f.advance(1)
	-- Within the touch tolerance of the zone's edge, but outside the zone itself.
	guestRoot.CFrame = frame(vector(10 + CONFIG.TOUCH_TOLERANCE_STUDS / 2, 3, 0))
	f.advance(CONFIG.SAME_ZONE_REJOIN_COOLDOWN_SECONDS)
	f.runDue()
	check(f.state.memberCount == 1, "A guest beside the zone was pulled in when the cooldown ended")
	check(guest:GetAttribute(CONFIG.BLOCKED_ZONE_ATTRIBUTE_NAME) == nil, "The expired block was still published")
end

do -- A guest who waits outside through the cooldown joins on their next touch, not by themselves.
	local f = fixture()
	openQueue(f, 3)
	local guest, guestHit, guestRoot = f.player(20)
	f.queue.tryEnterZone(f.state, guestHit)
	f.queue.handleRosterRequest({ action = f.actions.Remove, targetUserId = guest.UserId }, guest)
	f.advance(CONFIG.SAME_ZONE_REJOIN_COOLDOWN_SECONDS)
	f.runDue()
	check(f.state.memberCount == 1, "A guest outside the zone was pulled in when the cooldown ended")
	check(guest:GetAttribute(CONFIG.BLOCKED_UNTIL_ATTRIBUTE_NAME) == nil, "The expired block end was still published")
	guestRoot.CFrame = frame(vector(0, 3, 0))
	f.queue.tryEnterZone(f.state, guestHit)
	check(f.state.memberCount == 2, "Guest could not rejoin after the cooldown")
end

do -- A kicked member gets the same cooldown; a different zone takes them after the short block.
	local f = fixture()
	local leader = openQueue(f, 3)
	local guest, guestHit, guestRoot = f.player(20)
	f.queue.tryEnterZone(f.state, guestHit)
	f.queue.handleRosterRequest({ action = f.actions.Remove, targetUserId = guest.UserId }, leader)
	check(f.queue.zoneByPlayer[guest] == nil, "Kick kept the guest")
	local other = f.otherZone(2, vector(500, 0, 0))
	f.advance(CONFIG.CANCEL_REENTRY_COOLDOWN_SECONDS + 0.01)
	guestRoot.CFrame = frame(vector(0, 3, 0))
	f.queue.tryEnterZone(f.state, guestHit)
	check(f.queue.zoneByPlayer[guest] == nil, "Kicked guest walked straight back into the same party")
	guestRoot.CFrame = frame(vector(500, 3, 0))
	f.queue.tryEnterZone(other, guestHit)
	check(f.queue.zoneByPlayer[guest] == other, "Same-zone cooldown blocked a different zone")
end

do -- Cancelling the size menu blocks the leader from that zone for the full cooldown.
	local f = fixture()
	local leader, leaderHit, leaderRoot = f.player(10)
	f.queue.tryEnterZone(f.state, leaderHit)
	f.queue.handleCancel(leader)
	check(f.state.phase == "Available" and f.queue.zoneByPlayer[leader] == nil, "Cancel did not reset the zone")
	check(math.abs(horizontalDistance(leaderRoot) - FAR_EXIT) < 0.01, "Cancel did not use the far exit")
	f.advance(CONFIG.CANCEL_REENTRY_COOLDOWN_SECONDS + 0.01)
	leaderRoot.CFrame = frame(vector(0, 3, 0))
	f.queue.tryEnterZone(f.state, leaderHit)
	check(f.state.phase == "Available", "Cancelled leader reopened the same zone inside the cooldown")
end

do -- A disband releases everyone, spread apart and far out, and blocks them all.
	local f = fixture()
	local leader = openQueue(f, 3)
	local roots = {}
	local guests = {}
	for id = 20, 21 do
		local guest, hit, root = f.player(id)
		f.queue.tryEnterZone(f.state, hit)
		table.insert(roots, root)
		table.insert(guests, guest)
	end
	check(f.state.memberCount == 3, "Disband fixture did not fill")
	f.queue.handleRosterRequest({ action = f.actions.Remove, targetUserId = leader.UserId }, leader)
	check(f.state.phase == "Available" and f.state.memberCount == 0, "Disband left the zone occupied")
	for i, root in roots do
		check(horizontalDistance(root) > NEAR_EXIT, `Disbanded member {i} landed at the old near exit`)
		check(f.queue.sameZoneBlockedUntil[guests[i]] == nil, `Disbanded member {i} was punished with a cooldown`)
	end
	check(f.queue.sameZoneBlockedUntil[leader] ~= nil, "The disbanding leader has no same-zone cooldown")
	local a, b = roots[1].CFrame.Position, roots[2].CFrame.Position
	check((a - b).Magnitude >= CONFIG.LEAVE_EXIT_SPREAD_STUDS - 0.01, "Disbanded members landed on top of each other")
end

do -- Leaving the game in a solo party resets the zone and leaves nothing behind for the leaver.
	local f = fixture()
	local leader = openQueue(f, 1)
	local leaderRoot = leader.Character:FindFirstChild("HumanoidRootPart")
	local before = leaderRoot.CFrame.Position
	f.queue.handlePlayerRemoving(leader)
	check(f.state.phase == "Available" and f.state.memberCount == 0, "Solo leader quitting left the zone occupied")
	check(f.state.partyText.Text == "AVAILABLE" and f.state.countdownText.Text == "", "Solo quit left zone text behind")
	check(f.queue.zoneByPlayer[leader] == nil, "Solo quit kept the zone membership")
	check(
		f.queue.sameZoneBlockedUntil[leader] == nil and f.queue.reentryBlockedUntil[leader] == nil,
		"Solo quit leaked a cooldown"
	)
	check(f.queue.leavingPlayers[leader] == nil, "Solo quit stayed marked as leaving")
	check(leaderRoot.CFrame.Position == before, "A quitting player's character was moved")
	f.resumeOne() -- The countdown thread notices the reset and ends.
	check(#f.reserveRequests == 0, "A reset solo party still reserved a run")
end

do -- Leaving the game in a size menu (selecting) resets the zone too.
	local f = fixture()
	local leader, leaderHit = f.player(10)
	f.queue.tryEnterZone(f.state, leaderHit)
	f.queue.handlePlayerRemoving(leader)
	check(f.state.phase == "Available" and f.state.leader == nil, "Quitting while choosing a size left the zone locked")
end

do -- The leader quitting releases the rest like a disband; the leaver is not moved or blocked.
	local f = fixture()
	local leader = openQueue(f, 2)
	local guest, guestHit, guestRoot = f.player(20)
	f.queue.tryEnterZone(f.state, guestHit)
	f.queue.handlePlayerRemoving(leader)
	check(f.state.phase == "Available" and f.queue.zoneByPlayer[guest] == nil, "Leader quit kept the guest queued")
	check(
		math.abs(horizontalDistance(guestRoot) - FAR_EXIT) < 0.01,
		"Guest of a quitting leader was not released far out"
	)
	check(f.queue.sameZoneBlockedUntil[guest] == nil, "Guest of a quitting leader was given a cooldown")
	check(f.queue.sameZoneBlockedUntil[leader] == nil, "The quitting leader kept a cooldown entry")
	check(not f.roster[guest].active, "Guest kept an active roster after the leader quit")
end

do -- A member quitting just shrinks the party.
	local f = fixture()
	openQueue(f, 3)
	local guest, guestHit = f.player(20)
	f.queue.tryEnterZone(f.state, guestHit)
	f.queue.handlePlayerRemoving(guest)
	check(f.state.memberCount == 1 and f.state.phase == "Open", "Member quit broke the party")
	check(f.queue.sameZoneBlockedUntil[guest] == nil, "Quitting member kept a cooldown entry")
end

do -- A failed teleport is not the player's leave: only the short reentry block applies.
	local f = fixture({ teleportFailures = 3 })
	local leader, leaderHit, leaderRoot = f.player(10)
	f.queue.tryEnterZone(f.state, leaderHit)
	f.queue.handleConfirm(leader, 2)
	f.countdown()
	for _ = 1, 3 do
		f.resumeOne()
		f.advance(1)
	end
	check(f.state.phase == "Available", "Retry exhaustion did not release the queue")
	check(f.queue.sameZoneBlockedUntil[leader] == nil, "A failed teleport put the player on the same-zone cooldown")
	f.advance(CONFIG.CANCEL_REENTRY_COOLDOWN_SECONDS)
	leaderRoot.CFrame = frame(vector(0, 3, 0))
	f.queue.tryEnterZone(f.state, leaderHit)
	check(f.queue.zoneByPlayer[leader] == f.state, "After a failed teleport the player could not queue again")
end

do -- The Studio mock teleport releases the party without a cooldown.
	local f = fixture({ studio = true })
	local leader = openQueue(f, 1)
	f.countdown()
	f.resumeOne()
	check(f.state.phase == "Available" and f.queue.zoneByPlayer[leader] == nil, "Studio mock did not reset the queue")
	check(f.queue.sameZoneBlockedUntil[leader] == nil, "Studio mock teleport put the party on a cooldown")
end

do -- No floor out there: the release falls back to the old near exit instead of a drop.
	local f = fixture({ noFloor = true })
	local leader, leaderHit, leaderRoot = f.player(10)
	f.queue.tryEnterZone(f.state, leaderHit)
	f.queue.handleCancel(leader)
	check(
		math.abs(horizontalDistance(leaderRoot) - NEAR_EXIT) < 0.01,
		"No-floor release did not fall back to the near exit"
	)
end

do -- Blocked standing room steps the exit inward rather than into a wall.
	local f = fixture({
		blockedAt = function(position)
			return math.abs(position.Z) > 20
		end,
	})
	local leader, leaderHit, leaderRoot = f.player(10)
	f.queue.tryEnterZone(f.state, leaderHit)
	f.queue.handleCancel(leader)
	local distance = horizontalDistance(leaderRoot)
	check(distance <= 20 and distance >= NEAR_EXIT - 0.01, "Release ignored blocked standing room")
end

do -- A spot next to another queue zone is skipped, so a release never joins a second zone.
	local f = fixture()
	local neighbour = f.otherZone(2, vector(0, 0, -36))
	table.insert(f.queue.zones, f.state)
	table.insert(f.queue.zones, neighbour)
	local leader, leaderHit, leaderRoot = f.player(10)
	f.queue.tryEnterZone(f.state, leaderHit)
	f.queue.handleCancel(leader)
	local position = leaderRoot.CFrame.Position
	local localToNeighbour = position - neighbour.zonePart.Position
	local padding = 10 + CONFIG.TOUCH_TOLERANCE_STUDS + CONFIG.LEAVE_EXIT_ZONE_CLEARANCE_STUDS
	check(
		not (math.abs(localToNeighbour.X) <= padding and math.abs(localToNeighbour.Z) <= padding),
		"Release landed inside another queue zone's reach"
	)
end

do -- A spot on a raised counter (floor well above the zone's) is skipped for a level one.
	local f = fixture({
		floorYAt = function(position)
			return if math.abs(position.Z) > 20 then 6 else 1
		end,
	})
	local leader, leaderHit, leaderRoot = f.player(10)
	f.queue.tryEnterZone(f.state, leaderHit)
	f.queue.handleCancel(leader)
	local position = leaderRoot.CFrame.Position
	check(
		math.abs(position.Z) <= 20 and math.abs(position.Y - (1 + CONFIG.CENTER_HEIGHT_OFFSET_STUDS)) < 0.01,
		"Release landed on a raised counter"
	)
end

do -- A spot behind a wall (no straight walk from the zone) is skipped.
	local f = fixture({
		wallBetween = function(_, target)
			return math.abs(target.Z) > 20
		end,
	})
	local leader, leaderHit, leaderRoot = f.player(10)
	f.queue.tryEnterZone(f.state, leaderHit)
	f.queue.handleCancel(leader)
	check(horizontalDistance(leaderRoot) <= 20, "Release landed behind a wall")
end

print("PartyQueueSystem PASS", cases)
