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
		Workspace = {},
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
			},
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
		local character = {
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
	return {
		queue = queue,
		state = state,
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
	check(
		f.state.countdownText.TextColor3 == AUTHORED_COLOR,
		"Filling a crew changed the authored colour"
	)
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
	check(
		f.state.countdownText.TextColor3 == AUTHORED_COLOR,
		"Leaving a full crew changed the authored colour"
	)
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
		check(#f.reserveRequests == 1 and f.reserveRequests[1].mode == "Infinite", `Zone {zoneIndex} reserves an infinite run`)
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

print("PartyQueueSystem PASS", cases)
