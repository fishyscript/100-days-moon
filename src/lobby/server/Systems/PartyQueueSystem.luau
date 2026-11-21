--!strict

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local Network = require(ReplicatedStorage.Shared.Modules.Network)
local PlayerDataService = require(ServerScriptService.ServerShared.Data.PlayerDataService)
local RunSessionRouting = require(ServerScriptService.ServerShared.RunSessionRouting)

type PartyQueueRequest = {
	action: number,
	partySize: number,
}

type PartyRosterRequest = {
	action: number,
	targetUserId: number,
}

type PartyRosterMember = {
	userId: number,
	username: string,
}

type QueuePhase = "Available" | "Selecting" | "Open" | "Teleporting"

type ZoneState = {
	index: number,
	phase: QueuePhase,
	container: Instance,
	zonePart: BasePart,
	barrierParts: { BasePart },
	partyText: TextLabel,
	countdownBillboard: BillboardGui,
	countdownText: TextLabel,
	countdownSampledAt: number,
	countdownRate: number,
	countdownRemainingSeconds: number,
	countdownDisplayedSeconds: number,
	countdownRevision: number,
	leader: Player?,
	capacity: number,
	memberCount: number,
	members: { [Player]: boolean },
	memberOrder: { Player },
	pendingTeleportMembers: { [Player]: boolean },
	teleportAttempts: { [Player]: number },
	teleportRetryScheduled: { [Player]: boolean },
	teleportRevision: number,
	teleportRetryDeadline: number,
	teleportCleanupDeadline: number,
	reservedServerAccessCode: string?,
	runId: string?,
	runReservationCommitted: boolean,
}

type ContainmentProxyState = {
	proxy: Part,
}

local CONFIG = GameConfig.LOBBY_QUEUE
local RUN_SESSION_CONFIG = GameConfig.FOUNDATION.RUN_SESSION
local Packets = Network.Packets
local PartyQueueAction = Network.PartyQueueAction
local PartyRosterAction = Network.PartyRosterAction

local PartyQueueSystem = {
	Priority = 10,
}

-- For analytics only (LobbyAnalyticsSystem): "ZoneEntered", "SizeChosen",
-- "CountdownStarted", "TeleportStarted" or "TeleportFailed", the player, and the party
-- size at that moment.
local queueEvent = Instance.new("BindableEvent")

local zones: { ZoneState } = {}
local queueCenter = Vector3.zero
local zoneByPlayer: { [Player]: ZoneState } = {}
local reentryBlockedUntil: { [Player]: number } = {}
-- Per player, per zone index: when that zone accepts them again after they left its party.
local sameZoneBlockedUntil: { [Player]: { [number]: number } } = {}
-- Players inside PlayerRemoving: their party is cleaned up, but they are not moved or blocked.
local leavingPlayers: { [Player]: boolean } = {}
-- Zone parts and barriers, skipped when looking for a released player's floor and standing room.
local exitProbeExclusions: { Instance } = {}
local lastQueueRequestAt: { [Player]: number } = {}
local lastRosterRequestAt: { [Player]: number } = {}
local containmentProxyByPlayer: { [Player]: ContainmentProxyState } = {}

local function fail(message: string): never
	error(`[PartyQueueSystem] {message}`, 3)
end

local function normalizeName(name: string): string
	return string.lower((string.gsub(name, "[%s_%-]", "")))
end

local function findUniqueNormalizedDescendant(root: Instance, expectedName: string): Instance
	local normalizedExpectedName = normalizeName(expectedName)
	local match: Instance? = nil

	for _, descendant in root:GetDescendants() do
		if normalizeName(descendant.Name) == normalizedExpectedName then
			if match then
				return fail(
					`{root:GetFullName()} contains multiple descendants matching {expectedName}; use an unambiguous authored name`
				)
			end
			match = descendant
		end
	end

	if match == nil then
		return fail(`{root:GetFullName()} must contain a descendant named {expectedName}`)
	end
	return match
end

local function resolveZonePart(container: Instance): BasePart
	if container:IsA("BasePart") then
		return container
	end

	local zonePart = container:FindFirstChild(CONFIG.ZONE_PART_NAME)
	if zonePart == nil or not zonePart:IsA("BasePart") then
		return fail(`{container:GetFullName()}.{CONFIG.ZONE_PART_NAME} must be a BasePart`)
	end
	return zonePart
end

local function resolvePartyText(container: Instance): TextLabel
	local billboard = findUniqueNormalizedDescendant(container, CONFIG.BILLBOARD_NAME)
	if not billboard:IsA("BillboardGui") then
		return fail(`{billboard:GetFullName()} must be a BillboardGui`)
	end

	local partyText = findUniqueNormalizedDescendant(billboard, CONFIG.PARTY_TEXT_NAME)
	if not partyText:IsA("TextLabel") then
		return fail(`{partyText:GetFullName()} must be a TextLabel`)
	end
	return partyText
end

local function resolveCountdown(container: Instance): (BillboardGui, TextLabel)
	local billboard = container:FindFirstChild(CONFIG.COUNTDOWN_BILLBOARD_NAME)
	if billboard == nil or not billboard:IsA("BillboardGui") then
		return fail(`{container:GetFullName()}.{CONFIG.COUNTDOWN_BILLBOARD_NAME} must be a BillboardGui`)
	end

	local countdownText = findUniqueNormalizedDescendant(billboard, CONFIG.PARTY_TEXT_NAME)
	if not countdownText:IsA("TextLabel") then
		return fail(`{countdownText:GetFullName()} must be a TextLabel`)
	end
	return billboard, countdownText
end

local function setSelectionState(player: Player, active: boolean, zoneIndex: number)
	player:SetAttribute(CONFIG.SELECTION_ACTIVE_ATTRIBUTE_NAME, active)
	player:SetAttribute(CONFIG.ZONE_INDEX_ATTRIBUTE_NAME, zoneIndex)
end

local function setZonePhase(state: ZoneState, phase: QueuePhase)
	state.phase = phase
	local collisionGroup = if phase == "Selecting"
		then CONFIG.LOCKED_WALL_COLLISION_GROUP_NAME
		else CONFIG.WALL_COLLISION_GROUP_NAME
	for _, barrierPart in state.barrierParts do
		barrierPart.CollisionGroup = collisionGroup
	end
end

-- Zones 5 and 6 launch infinite runs (docs/specs/infinite-mode.md); the mode travels on
-- the server-written route, never in teleport data.
local function getZoneMode(state: ZoneState): string
	return if table.find(CONFIG.INFINITE_ZONE_INDICES, state.index) ~= nil
		then GameConfig.RUN.MODES.INFINITE
		else GameConfig.RUN.MODES.NORMAL
end

local function updateBillboard(state: ZoneState)
	-- Text only: the artist's billboard layout is unchanged for the infinite zones.
	local infinite = getZoneMode(state) == GameConfig.RUN.MODES.INFINITE
	if state.phase == "Open" or state.phase == "Teleporting" then
		state.partyText.Text = string.format(
			if infinite then CONFIG.INFINITE_PARTY_FORMAT else "%d / %d",
			state.memberCount,
			state.capacity
		)
	else
		state.partyText.Text = if infinite then CONFIG.INFINITE_AVAILABLE_TEXT else CONFIG.AVAILABLE_TEXT
	end
end

local function makeInactiveRosterState()
	return {
		active = false,
		locked = false,
		capacity = 0,
		leaderUserId = 0,
		members = {},
	}
end

local function collectRosterMembers(state: ZoneState): { PartyRosterMember }
	local rosterMembers: { PartyRosterMember } = {}
	for _, player in state.memberOrder do
		if state.members[player] and player.Parent == Players then
			table.insert(rosterMembers, {
				userId = player.UserId,
				username = player.Name,
			})
		end
	end
	return rosterMembers
end

local function sendInactiveRoster(player: Player)
	if player.Parent ~= Players then
		return
	end
	Packets.PartyRosterState.sendTo(makeInactiveRosterState(), player)
end

local function sendRosterToPlayer(state: ZoneState, player: Player)
	if
		player.Parent ~= Players
		or not state.members[player]
		or (state.phase ~= "Open" and state.phase ~= "Teleporting")
	then
		sendInactiveRoster(player)
		return
	end

	local leader = state.leader
	Packets.PartyRosterState.sendTo({
		active = true,
		locked = state.phase == "Teleporting",
		capacity = state.capacity,
		leaderUserId = if leader then leader.UserId else 0,
		members = collectRosterMembers(state),
	}, player)
end

local function publishRoster(state: ZoneState)
	for _, player in state.memberOrder do
		if state.members[player] then
			sendRosterToPlayer(state, player)
		end
	end
end

local function getLivingRoot(player: Player): BasePart?
	local character = player.Character
	if character == nil then
		return nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or humanoid.Health <= 0 or root == nil or not root:IsA("BasePart") then
		return nil
	end
	return root
end

local function getHorizontalLookVector(zonePart: BasePart): Vector3
	local lookVector = zonePart.CFrame.LookVector
	local horizontal = Vector3.new(lookVector.X, 0, lookVector.Z)
	if horizontal.Magnitude <= 0.001 then
		return Vector3.new(0, 0, -1)
	end
	return horizontal.Unit
end

local function getCenterCFrame(state: ZoneState): CFrame
	local localPosition = Vector3.new(0, state.zonePart.Size.Y * 0.5 + CONFIG.CENTER_HEIGHT_OFFSET_STUDS, 0)
	local worldPosition = state.zonePart.CFrame:PointToWorldSpace(localPosition)
	return CFrame.lookAt(worldPosition, worldPosition + getHorizontalLookVector(state.zonePart), Vector3.yAxis)
end

-- How far along a horizontal direction from the zone's centre its bounds, padded by offset, end.
local function getExitDistance(state: ZoneState, direction: Vector3, offset: number): number
	local localDirection = state.zonePart.CFrame:VectorToObjectSpace(direction)
	local halfSize = state.zonePart.Size * 0.5
	return math.min(
		if math.abs(localDirection.X) > 0 then (halfSize.X + offset) / math.abs(localDirection.X) else math.huge,
		if math.abs(localDirection.Z) > 0 then (halfSize.Z + offset) / math.abs(localDirection.Z) else math.huge
	)
end

local function getInwardDirection(state: ZoneState): Vector3?
	local toCenter = queueCenter - state.zonePart.Position
	local horizontal = Vector3.new(toCenter.X, 0, toCenter.Z)
	return if horizontal.Magnitude > 0.001 then horizontal.Unit else nil
end

-- The original exit: just past the zone's barriers toward the queue centre, unchecked. The far
-- search below falls back to it.
local function getExitCFrame(state: ZoneState): CFrame
	local direction = getInwardDirection(state) or -getHorizontalLookVector(state.zonePart)
	local worldPosition = getCenterCFrame(state).Position
		+ direction * getExitDistance(state, direction, CONFIG.EXIT_OFFSET_STUDS)
	return CFrame.lookAt(worldPosition, worldPosition + direction, Vector3.yAxis)
end

local function isNearAnyZone(position: Vector3): boolean
	local padding = CONFIG.TOUCH_TOLERANCE_STUDS + CONFIG.LEAVE_EXIT_ZONE_CLEARANCE_STUDS
	for _, zone in zones do
		local localPosition = zone.zonePart.CFrame:PointToObjectSpace(position)
		local halfSize = zone.zonePart.Size * 0.5
		if math.abs(localPosition.X) <= halfSize.X + padding and math.abs(localPosition.Z) <= halfSize.Z + padding then
			return true
		end
	end
	return false
end

-- A root CFrame on walkable floor near position, level with the zone's floor, reachable from the
-- zone in a straight line and with room to stand; or nil.
local function findStandingCFrame(
	state: ZoneState,
	zoneFloorY: number,
	position: Vector3,
	facing: Vector3,
	rayParams: RaycastParams,
	overlapParams: OverlapParams
): CFrame?
	if isNearAnyZone(position) then
		return nil
	end
	-- Probed from just above the zone's floor height, so a tall zone volume doesn't matter.
	local origin = Vector3.new(position.X, zoneFloorY + CONFIG.LEAVE_EXIT_PROBE_UP_STUDS, position.Z)
	local hit = Workspace:Raycast(
		origin,
		-Vector3.yAxis * (CONFIG.LEAVE_EXIT_PROBE_UP_STUDS + CONFIG.LEAVE_EXIT_PROBE_DOWN_STUDS),
		rayParams
	)
	if hit == nil or hit.Normal.Y < CONFIG.LEAVE_EXIT_MIN_FLOOR_NORMAL_Y then
		return nil
	end
	if math.abs(hit.Position.Y - zoneFloorY) > CONFIG.LEAVE_EXIT_MAX_FLOOR_STEP_STUDS then
		return nil
	end
	local pathHeight = Vector3.yAxis * CONFIG.LEAVE_EXIT_PATH_HEIGHT_STUDS
	local pathStart = Vector3.new(state.zonePart.Position.X, zoneFloorY, state.zonePart.Position.Z) + pathHeight
	local pathEnd = hit.Position + pathHeight
	if Workspace:Raycast(pathStart, pathEnd - pathStart, rayParams) ~= nil then
		return nil
	end
	local standingSize = CONFIG.CONTAINMENT_PROXY_SIZE
	local boxCenter = hit.Position + Vector3.yAxis * (CONFIG.LEAVE_EXIT_FLOOR_GAP_STUDS + standingSize.Y * 0.5)
	if #Workspace:GetPartBoundsInBox(CFrame.new(boxCenter), standingSize, overlapParams) > 0 then
		return nil
	end
	local rootPosition = hit.Position + Vector3.yAxis * CONFIG.CENTER_HEIGHT_OFFSET_STUDS
	return CFrame.lookAt(rootPosition, rootPosition + facing, Vector3.yAxis)
end

-- Where a player leaving this zone's party lands: LEAVE_EXIT_OFFSET_STUDS past its edge, toward the
-- queue centre first and then its other sides, searched inward until a spot would come within a
-- zone's reach. slot/slotCount spread a whole released party side by side. Runs once per release
-- (refused re-entries use the cheap getExitCFrame), never per frame.
local function getReleaseCFrame(state: ZoneState, slot: number, slotCount: number): CFrame
	local zonePart = state.zonePart
	local center = getCenterCFrame(state).Position
	local look = getHorizontalLookVector(zonePart)
	local right = look:Cross(Vector3.yAxis)
	local directions = { look, -look, right, -right }
	local inward = getInwardDirection(state)
	if inward ~= nil then
		local towardCenter: Vector3 = inward
		table.sort(directions, function(a: Vector3, b: Vector3): boolean
			return a:Dot(towardCenter) > b:Dot(towardCenter)
		end)
		-- When the centre lies straight off one side, that side is already first.
		if directions[1]:Dot(towardCenter) < 0.999 then
			table.insert(directions, 1, towardCenter)
		end
	end

	-- The floor ray ignores characters (nobody stands on a head); the standing-room box counts them,
	-- so a released player never lands inside a bystander or a party member released before them.
	local rayExclusions = table.clone(exitProbeExclusions)
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if character ~= nil then
			table.insert(rayExclusions, character)
		end
	end
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.FilterDescendantsInstances = rayExclusions
	rayParams.RespectCanCollide = true
	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = exitProbeExclusions
	overlapParams.RespectCanCollide = true

	-- The real floor under the zone: authored zones are tall volumes, so their top face is not it.
	local zoneTop = zonePart.Position + Vector3.yAxis * (zonePart.Size.Y * 0.5)
	local underZone = Workspace:Raycast(
		zoneTop + Vector3.yAxis,
		-Vector3.yAxis * (zonePart.Size.Y + 1 + CONFIG.LEAVE_EXIT_PROBE_DOWN_STUDS),
		rayParams
	)
	local zoneFloorY = if underZone ~= nil then underZone.Position.Y else zonePart.Position.Y - zonePart.Size.Y * 0.5

	local spreadSlot = slot - (slotCount + 1) * 0.5
	local spreads: { number } = if spreadSlot == 0 then { 0 } else { spreadSlot, 0 }
	for _, spread in spreads do
		for _, direction in directions do
			local lateral = direction:Cross(Vector3.yAxis) * spread * CONFIG.LEAVE_EXIT_SPREAD_STUDS
			local nearest = getExitDistance(state, direction, CONFIG.EXIT_OFFSET_STUDS)
			local distance = getExitDistance(state, direction, CONFIG.LEAVE_EXIT_OFFSET_STUDS)
			while distance >= nearest - 0.001 do
				local found = findStandingCFrame(
					state,
					zoneFloorY,
					center + direction * distance + lateral,
					direction,
					rayParams,
					overlapParams
				)
				if found ~= nil then
					return found
				end
				distance -= CONFIG.LEAVE_EXIT_SEARCH_STEP_STUDS
			end
		end
	end
	return getExitCFrame(state)
end

local function movePlayerTo(player: Player, targetCFrame: CFrame)
	local root = getLivingRoot(player)
	if root == nil then
		return
	end

	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = targetCFrame
end

local function centerPlayer(state: ZoneState, player: Player)
	movePlayerTo(player, getCenterCFrame(state))
end

local function releasePlayer(state: ZoneState, player: Player, slot: number?, slotCount: number?)
	if leavingPlayers[player] then
		return
	end
	movePlayerTo(player, getReleaseCFrame(state, slot or 1, slotCount or 1))
end

local tryEnterZone: (state: ZoneState, hit: BasePart) -> ()

-- The zone's own footprint, with no touch tolerance: the cooldown's expiry admits someone standing in
-- the zone, never someone waiting beside it.
local function isRootInsideZone(root: BasePart, zonePart: BasePart): boolean
	local localPosition = zonePart.CFrame:PointToObjectSpace(root.Position)
	local halfSize = zonePart.Size * 0.5
	return math.abs(localPosition.X) <= halfSize.X
		and math.abs(localPosition.Z) <= halfSize.Z
		and localPosition.Y >= -halfSize.Y
		and localPosition.Y <= halfSize.Y + CONFIG.CENTER_HEIGHT_OFFSET_STUDS
end

local function clearPublishedBlock(player: Player, zoneIndex: number)
	if player:GetAttribute(CONFIG.BLOCKED_ZONE_ATTRIBUTE_NAME) == zoneIndex then
		player:SetAttribute(CONFIG.BLOCKED_ZONE_ATTRIBUTE_NAME, nil)
		player:SetAttribute(CONFIG.BLOCKED_UNTIL_ATTRIBUTE_NAME, nil)
	end
end

-- Leaving a party keeps that zone closed to the player for SAME_ZONE_REJOIN_COOLDOWN_SECONDS. The block
-- is published on the player so their client can wall the zone off instead of the server pushing them out.
local function blockSameZone(player: Player, state: ZoneState)
	if leavingPlayers[player] or player.Parent ~= Players then
		return
	end
	local blocked = sameZoneBlockedUntil[player]
	if blocked == nil then
		blocked = {}
		sameZoneBlockedUntil[player] = blocked
	end
	local cooldown = CONFIG.SAME_ZONE_REJOIN_COOLDOWN_SECONDS
	local blockedUntil = os.clock() + cooldown
	blocked[state.index] = blockedUntil
	player:SetAttribute(CONFIG.BLOCKED_ZONE_ATTRIBUTE_NAME, state.index)
	player:SetAttribute(CONFIG.BLOCKED_UNTIL_ATTRIBUTE_NAME, Workspace:GetServerTimeNow() + cooldown)
	task.delay(cooldown, function()
		local current = sameZoneBlockedUntil[player]
		if player.Parent ~= Players or current == nil or current[state.index] ~= blockedUntil then
			return
		end
		current[state.index] = nil
		if next(current) == nil then
			sameZoneBlockedUntil[player] = nil
		end
		clearPublishedBlock(player, state.index)
		-- A body already inside the zone fires no new touch, so someone who got in during the block
		-- (past a client wall that wasn't there yet) joins now rather than standing in it unseen.
		local character = player.Character
		local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if
			zoneByPlayer[player] == nil
			and root ~= nil
			and root:IsA("BasePart")
			and isRootInsideZone(root, state.zonePart)
		then
			tryEnterZone(state, root)
		end
	end)
end

local function isSameZoneBlocked(player: Player, state: ZoneState): boolean
	local blocked = sameZoneBlockedUntil[player]
	local blockedUntil = if blocked ~= nil then blocked[state.index] else nil
	if blockedUntil == nil then
		return false
	end
	if os.clock() < blockedUntil then
		return true
	end
	blocked[state.index] = nil
	if next(blocked) == nil then
		sameZoneBlockedUntil[player] = nil
	end
	clearPublishedBlock(player, state.index)
	return false
end

local function destroyContainmentProxy(player: Player)
	local proxyState = containmentProxyByPlayer[player]
	if proxyState == nil then
		return
	end

	containmentProxyByPlayer[player] = nil
	if proxyState.proxy.Parent ~= nil then
		proxyState.proxy:Destroy()
	end
end

local function createContainmentProxy(player: Player, character: Model)
	destroyContainmentProxy(player)

	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end

	local existing = character:FindFirstChild(CONFIG.CONTAINMENT_PROXY_NAME)
	if existing then
		if not existing:IsA("Part") then
			return fail(`{existing:GetFullName()} must be a Part`)
		end
		existing:Destroy()
	end

	local proxy = Instance.new("Part")
	-- This collider only interacts with queue barriers, preserving every authored character collision group.
	proxy.Name = CONFIG.CONTAINMENT_PROXY_NAME
	proxy.Size = CONFIG.CONTAINMENT_PROXY_SIZE
	proxy.CFrame = root.CFrame
	proxy.Anchored = false
	proxy.CanCollide = true
	proxy.CanQuery = false
	proxy.CanTouch = false
	proxy.CastShadow = false
	proxy.Massless = true
	proxy.Transparency = 1
	proxy.CollisionGroup = CONFIG.PROXY_COLLISION_GROUP_NAME

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = proxy
	weld.Parent = proxy
	proxy.Parent = character

	containmentProxyByPlayer[player] = {
		proxy = proxy,
	}
end

local function clearPlayerMembership(player: Player, state: ZoneState)
	if zoneByPlayer[player] == state then
		zoneByPlayer[player] = nil
	end
	state.members[player] = nil
	local memberIndex = table.find(state.memberOrder, player)
	if memberIndex then
		table.remove(state.memberOrder, memberIndex)
	end
	destroyContainmentProxy(player)
	setSelectionState(player, false, 0)
end

local function updateCountdown(state: ZoneState)
	local now = os.clock()
	local elapsed = math.max(0, now - state.countdownSampledAt)
	-- Charge elapsed time at the previous rate before applying a membership change.
	state.countdownRemainingSeconds = math.max(0, state.countdownRemainingSeconds - elapsed * state.countdownRate)
	state.countdownSampledAt = now
	local isFull = state.capacity > 0 and state.memberCount == state.capacity
	state.countdownRate = if isFull then CONFIG.COUNTDOWN_FULL_RATE else CONFIG.COUNTDOWN_NORMAL_RATE
	local displayedSeconds = math.ceil(state.countdownRemainingSeconds)
	if displayedSeconds ~= state.countdownDisplayedSeconds then
		state.countdownDisplayedSeconds = displayedSeconds
		state.countdownText.Text = string.format("%02d:%02d", math.floor(displayedSeconds / 60), displayedSeconds % 60)
	end
end

-- releaseMembers moves the members out. blockedPlayer, the one who ended the party (cancelled or
-- disbanded), also can't rejoin this zone for SAME_ZONE_REJOIN_COOLDOWN_SECONDS; the members they
-- released land far out but may queue again at once.
local function resetZone(state: ZoneState, releaseMembers: boolean, blockedPlayer: Player?)
	local runId = state.runId
	local shouldCancelReservation = runId ~= nil and not state.runReservationCommitted
	local membersToClear = table.clone(state.memberOrder)
	for _, player in membersToClear do
		sendInactiveRoster(player)
	end

	state.countdownRevision += 1
	state.countdownSampledAt = 0
	state.countdownRate = CONFIG.COUNTDOWN_NORMAL_RATE
	state.countdownRemainingSeconds = 0
	state.countdownDisplayedSeconds = 0
	state.countdownBillboard.Enabled = false
	state.countdownText.Text = ""
	state.teleportRevision += 1
	table.clear(state.pendingTeleportMembers)
	table.clear(state.teleportAttempts)
	table.clear(state.teleportRetryScheduled)
	state.teleportRetryDeadline = 0
	state.teleportCleanupDeadline = 0
	state.reservedServerAccessCode = nil
	state.runId = nil
	state.runReservationCommitted = false
	if shouldCancelReservation and runId ~= nil then
		task.spawn(RunSessionRouting.CancelReservationAsync, runId)
	end

	local released: { Player } = {}
	for _, player in membersToClear do
		clearPlayerMembership(player, state)
		if releaseMembers and player.Parent == Players and not leavingPlayers[player] then
			table.insert(released, player)
		end
	end
	for slot, player in released do
		reentryBlockedUntil[player] = os.clock() + CONFIG.CANCEL_REENTRY_COOLDOWN_SECONDS
		-- Released first, so the client sees the block once the player is already outside and walls
		-- the zone off (QueueZoneBlockController skips the wall around someone still inside).
		releasePlayer(state, player, slot, #released)
		if player == blockedPlayer then
			blockSameZone(player, state)
		end
	end

	table.clear(state.members)
	table.clear(state.memberOrder)
	setZonePhase(state, "Available")
	state.leader = nil
	state.capacity = 0
	state.memberCount = 0
	updateBillboard(state)
end

local function canPlayerQueue(player: Player): boolean
	return PlayerDataService.IsReady(player)
		and player:GetAttribute("ClassMutationPending") ~= true
		and player:GetAttribute("ClassTravelPending") ~= true
		and player:GetAttribute("RejoinCheckPending") ~= true
		and player:GetAttribute("ActiveRunRejoinAvailable") ~= true
		and player:GetAttribute("PendingRunRecapCheckPending") ~= true
		and player:GetAttribute("PendingRunRecapAcknowledgement") ~= true
end

local function addPlayer(state: ZoneState, player: Player): boolean
	if not canPlayerQueue(player) or zoneByPlayer[player] ~= nil or state.members[player] then
		return false
	end

	state.members[player] = true
	table.insert(state.memberOrder, player)
	state.memberCount += 1
	zoneByPlayer[player] = state
	setSelectionState(player, false, state.index)
	local character = player.Character
	if character then
		createContainmentProxy(player, character)
	end
	centerPlayer(state, player)
	queueEvent:Fire("ZoneEntered", player, state.memberCount)
	if state.phase == "Open" then
		queueEvent:Fire("CountdownStarted", player, state.memberCount)
	end
	return true
end

local function removePlayer(state: ZoneState, player: Player, releaseFromZone: boolean)
	if not state.members[player] then
		return
	end

	sendInactiveRoster(player)
	clearPlayerMembership(player, state)
	state.memberCount = math.max(0, state.memberCount - 1)
	if releaseFromZone and player.Parent == Players then
		reentryBlockedUntil[player] = os.clock() + CONFIG.CANCEL_REENTRY_COOLDOWN_SECONDS
		releasePlayer(state, player)
		blockSameZone(player, state)
	end
	if state.memberCount == 0 then
		resetZone(state, false)
	else
		if state.phase == "Open" then
			updateCountdown(state)
		end
		updateBillboard(state)
		publishRoster(state)
	end
end

local function finishTeleportIfComplete(state: ZoneState)
	if state.phase == "Teleporting" and next(state.pendingTeleportMembers) == nil then
		resetZone(state, false)
	end
end

local function failPendingTeleportPlayer(
	state: ZoneState,
	player: Player,
	reason: string,
	slot: number?,
	slotCount: number?
)
	if state.phase ~= "Teleporting" or not state.pendingTeleportMembers[player] then
		return
	end

	warn(`[PartyQueueSystem] Teleport failed for {player.Name}: {reason}`)
	queueEvent:Fire("TeleportFailed", player, state.memberCount)
	state.pendingTeleportMembers[player] = nil
	state.teleportAttempts[player] = nil
	state.teleportRetryScheduled[player] = nil
	local failedRunId = state.runId
	if state.runReservationCommitted and failedRunId ~= nil then
		player:SetAttribute("RejoinCheckPending", true)
		task.spawn(function()
			while player.Parent == Players do
				if RunSessionRouting.MarkExpiredAsync(player.UserId, failedRunId) then
					player:SetAttribute("ActiveRunRejoinAvailable", false)
					player:SetAttribute("RejoinCheckPending", false)
					return
				end

				local readSucceeded, userRoute = RunSessionRouting.TryGetUserRouteAsync(player.UserId)
				if
					readSucceeded
					and (
						userRoute == nil
						or userRoute.runId ~= failedRunId
						or userRoute.status == "Abandoned"
						or userRoute.status == "Expired"
					)
				then
					player:SetAttribute("RejoinCheckPending", false)
					return
				end
				task.wait(RUN_SESSION_CONFIG.ROUTE_WRITE_RETRY_SECONDS)
			end
		end)
	end

	if state.members[player] then
		sendInactiveRoster(player)
		clearPlayerMembership(player, state)
		state.memberCount = math.max(0, state.memberCount - 1)
	end
	if player.Parent == Players then
		reentryBlockedUntil[player] = os.clock() + CONFIG.CANCEL_REENTRY_COOLDOWN_SECONDS
		releasePlayer(state, player, slot, slotCount)
	end

	if next(state.pendingTeleportMembers) == nil then
		finishTeleportIfComplete(state)
	else
		updateBillboard(state)
		publishRoster(state)
	end
end

local function schedulePlayerTeleportRetry(
	state: ZoneState,
	player: Player,
	teleportOptions: TeleportOptions,
	delaySeconds: number,
	teleportRevision: number
)
	if
		state.phase ~= "Teleporting"
		or state.teleportRevision ~= teleportRevision
		or not state.pendingTeleportMembers[player]
		or state.teleportRetryScheduled[player]
	then
		return
	end

	local currentAttempt = state.teleportAttempts[player] or 1
	if currentAttempt >= CONFIG.TELEPORT_ATTEMPT_LIMIT then
		failPendingTeleportPlayer(state, player, "retry limit reached")
		return
	end
	if state.teleportRetryDeadline <= 0 or os.clock() + delaySeconds > state.teleportRetryDeadline then
		failPendingTeleportPlayer(state, player, "retry would arrive after the destination readiness window")
		return
	end

	state.teleportRetryScheduled[player] = true
	task.delay(delaySeconds, function()
		if state.teleportRevision ~= teleportRevision then
			return
		end
		if state.phase ~= "Teleporting" or not state.pendingTeleportMembers[player] or player.Parent ~= Players then
			state.teleportRetryScheduled[player] = nil
			return
		end
		if os.clock() > state.teleportRetryDeadline then
			state.teleportRetryScheduled[player] = nil
			failPendingTeleportPlayer(state, player, "destination readiness window expired before retry")
			return
		end

		state.teleportRetryScheduled[player] = nil
		local nextAttempt = (state.teleportAttempts[player] or 1) + 1
		state.teleportAttempts[player] = nextAttempt
		local success, result = pcall(function()
			return TeleportService:TeleportAsync(GameConfig.PLACE_IDS.GAME, { player }, teleportOptions)
		end)
		if success then
			return
		end

		local errorMessage = tostring(result)
		if nextAttempt >= CONFIG.TELEPORT_ATTEMPT_LIMIT then
			failPendingTeleportPlayer(state, player, errorMessage)
			return
		end

		warn(`[PartyQueueSystem] Teleport retry {nextAttempt} failed for {player.Name}: {errorMessage}; retrying`)
		schedulePlayerTeleportRetry(
			state,
			player,
			teleportOptions,
			CONFIG.TELEPORT_RETRY_DELAY_SECONDS,
			teleportRevision
		)
	end)
end

local function handleTeleportInitFailed(
	player: Player,
	teleportResult: Enum.TeleportResult,
	errorMessage: string,
	placeId: number,
	teleportOptions: TeleportOptions
)
	if placeId ~= GameConfig.PLACE_IDS.GAME then
		return
	end

	local state = zoneByPlayer[player]
	if state == nil or state.phase ~= "Teleporting" or not state.pendingTeleportMembers[player] then
		return
	end

	local accessCode = state.reservedServerAccessCode
	if accessCode == nil or accessCode == "" or teleportOptions.ReservedServerAccessCode ~= accessCode then
		return
	end
	local teleportRevision = state.teleportRevision

	local attempts = state.teleportAttempts[player] or 1
	if attempts >= CONFIG.TELEPORT_ATTEMPT_LIMIT then
		failPendingTeleportPlayer(state, player, errorMessage)
		return
	end

	local retryDelay: number?
	if teleportResult == Enum.TeleportResult.Failure then
		retryDelay = CONFIG.TELEPORT_RETRY_DELAY_SECONDS
	elseif teleportResult == Enum.TeleportResult.Flooded then
		retryDelay = CONFIG.TELEPORT_FLOODED_RETRY_DELAY_SECONDS
	end

	if retryDelay == nil then
		failPendingTeleportPlayer(state, player, `{teleportResult.Name}: {errorMessage}`)
		return
	end

	warn(`[PartyQueueSystem] Teleport initialization failed for {player.Name} ({teleportResult.Name}); retrying`)
	schedulePlayerTeleportRetry(state, player, teleportOptions, retryDelay, teleportRevision)
end

local function collectTeleportMembers(state: ZoneState): ({ Player }, { number })
	local members: { Player } = {}
	for player in state.members do
		if player.Parent == Players and canPlayerQueue(player) then
			table.insert(members, player)
		elseif player.Parent == Players then
			return {}, {}
		end
	end
	table.sort(members, function(a, b)
		return a.UserId < b.UserId
	end)

	local expectedUserIds: { number } = {}
	for _, player in members do
		table.insert(expectedUserIds, player.UserId)
	end
	return members, expectedUserIds
end

local function beginPartyTeleport(state: ZoneState)
	local members, expectedUserIds = collectTeleportMembers(state)
	if #members == 0 then
		resetZone(state, true)
		return
	end

	state.teleportRevision += 1
	local teleportRevision = state.teleportRevision
	state.reservedServerAccessCode = nil
	state.runId = nil
	state.runReservationCommitted = false
	local participantClasses: { [string]: string } = {}
	for _, player in members do
		participantClasses[tostring(player.UserId)] = PlayerDataService.GetEquippedClassId(player)
		state.pendingTeleportMembers[player] = true
		state.teleportAttempts[player] = 1
		queueEvent:Fire("TeleportStarted", player, #members)
	end

	task.spawn(function()
		local route, reservationError =
			RunSessionRouting.ReserveRunAsync(expectedUserIds, participantClasses, getZoneMode(state))
		if route == nil then
			if state.phase == "Teleporting" and state.teleportRevision == teleportRevision then
				warn(`[PartyQueueSystem] Could not reserve the party server: {reservationError}`)
				resetZone(state, true)
			end
			return
		end
		if state.phase ~= "Teleporting" or state.teleportRevision ~= teleportRevision then
			RunSessionRouting.CancelReservationAsync(route.runId)
			return
		end

		state.runId = route.runId
		state.reservedServerAccessCode = route.accessCode
		state.teleportRetryDeadline = os.clock()
			+ GameConfig.RUN.PLAYER_READY_TIMEOUT_SECONDS
			- CONFIG.TELEPORT_ARRIVAL_BUFFER_SECONDS
		state.teleportCleanupDeadline = state.teleportRetryDeadline + CONFIG.TELEPORT_ARRIVAL_BUFFER_SECONDS

		if RunService:IsStudio() then
			print(
				`[PartyQueueSystem] Studio reserved mock run {route.runId}; skipping teleport and resetting the queue`
			)
			resetZone(state, true, nil)
			return
		end

		local teleportOptions = Instance.new("TeleportOptions")
		teleportOptions.ReservedServerAccessCode = route.accessCode
		teleportOptions:SetTeleportData({
			kind = GameConfig.FOUNDATION.RUN_SESSION.TELEPORT_DATA_KIND,
			version = GameConfig.FOUNDATION.RUN_SESSION.TELEPORT_DATA_VERSION,
			runId = route.runId,
			rejoin = false,
		})

		local lastError = "Unknown teleport error"
		for attempt = 1, CONFIG.TELEPORT_ATTEMPT_LIMIT do
			if state.phase ~= "Teleporting" or state.teleportRevision ~= teleportRevision then
				return
			end

			local activeMembers: { Player } = {}
			for _, player in members do
				if state.pendingTeleportMembers[player] and player.Parent == Players then
					table.insert(activeMembers, player)
				end
			end
			if #activeMembers == 0 then
				finishTeleportIfComplete(state)
				return
			end

			for _, player in activeMembers do
				state.teleportAttempts[player] = attempt
			end
			local success, result = pcall(function()
				return TeleportService:TeleportAsync(GameConfig.PLACE_IDS.GAME, activeMembers, teleportOptions)
			end)
			if success then
				if state.phase == "Teleporting" and state.teleportRevision == teleportRevision then
					state.runReservationCommitted = true
					task.delay(math.max(0, state.teleportCleanupDeadline - os.clock()), function()
						if state.phase ~= "Teleporting" or state.teleportRevision ~= teleportRevision then
							return
						end

						local remainingPlayers: { Player } = {}
						for player in state.pendingTeleportMembers do
							table.insert(remainingPlayers, player)
						end
						for slot, player in remainingPlayers do
							failPendingTeleportPlayer(
								state,
								player,
								"teleport completion was not observed before the cleanup deadline",
								slot,
								#remainingPlayers
							)
						end
						finishTeleportIfComplete(state)
					end)
				end
				return
			end

			lastError = tostring(result)
			if attempt < CONFIG.TELEPORT_ATTEMPT_LIMIT then
				task.wait(CONFIG.TELEPORT_RETRY_DELAY_SECONDS)
			end
		end

		if state.phase == "Teleporting" and state.teleportRevision == teleportRevision then
			warn(`[PartyQueueSystem] Party teleport failed: {lastError}`)
			resetZone(state, true)
		end
	end)
end

local function startCountdown(state: ZoneState)
	state.countdownRevision += 1
	local revision = state.countdownRevision
	state.countdownSampledAt = os.clock()
	state.countdownRemainingSeconds = CONFIG.COUNTDOWN_DURATION_SECONDS
	updateCountdown(state)
	state.countdownBillboard.Enabled = true

	task.spawn(function()
		while state.phase == "Open" and state.countdownRevision == revision do
			task.wait(CONFIG.COUNTDOWN_UPDATE_INTERVAL_SECONDS)
			if state.phase ~= "Open" or state.countdownRevision ~= revision then
				return
			end

			updateCountdown(state)

			if state.countdownRemainingSeconds <= 0 then
				state.countdownRemainingSeconds = 0
				state.countdownDisplayedSeconds = 0
				state.countdownText.Text = CONFIG.TELEPORTING_TEXT
				state.countdownRevision += 1
				setZonePhase(state, "Teleporting")
				updateBillboard(state)
				publishRoster(state)
				beginPartyTeleport(state)
				return
			end
		end
	end)
end

local function isRootTouchingZone(root: BasePart, zonePart: BasePart): boolean
	local localPosition = zonePart.CFrame:PointToObjectSpace(root.Position)
	local halfSize = zonePart.Size * 0.5
	local tolerance = CONFIG.TOUCH_TOLERANCE_STUDS
	return math.abs(localPosition.X) <= halfSize.X + tolerance
		and math.abs(localPosition.Z) <= halfSize.Z + tolerance
		and localPosition.Y >= -halfSize.Y - tolerance
		and localPosition.Y <= halfSize.Y + CONFIG.CENTER_HEIGHT_OFFSET_STUDS + tolerance
end

local function getTouchingPlayer(hit: BasePart): (Player?, BasePart?)
	local character = hit:FindFirstAncestorOfClass("Model")
	if character == nil then
		return nil, nil
	end

	local player = Players:GetPlayerFromCharacter(character)
	if player == nil or player.Character ~= character then
		return nil, nil
	end

	local root = getLivingRoot(player)
	return player, root
end

function tryEnterZone(state: ZoneState, hit: BasePart)
	local player, root = getTouchingPlayer(hit)
	if player == nil or root == nil then
		return
	end
	if zoneByPlayer[player] ~= nil then
		return
	end
	if not isRootTouchingZone(root, state.zonePart) then
		return
	end

	if isSameZoneBlocked(player, state) then
		-- No push-out: the player's client walls this zone off for the cooldown, and the block's expiry
		-- admits anyone who got inside anyway (blockSameZone).
		return
	end
	local blockedUntil = reentryBlockedUntil[player]
	if blockedUntil and os.clock() < blockedUntil then
		-- The short block on every other zone: keep a rejected reentry outside so its next valid touch
		-- can admit it. The cheap near exit: this can repeat on every touch during the block.
		movePlayerTo(player, getExitCFrame(state))
		return
	end
	reentryBlockedUntil[player] = nil

	if state.phase == "Selecting" then
		-- A second character may already overlap the zone when its barriers lock.
		reentryBlockedUntil[player] = os.clock() + CONFIG.CANCEL_REENTRY_COOLDOWN_SECONDS
		movePlayerTo(player, getExitCFrame(state))
		return
	end

	if state.phase == "Available" then
		setZonePhase(state, "Selecting")
		state.leader = player
		if addPlayer(state, player) then
			setSelectionState(player, true, state.index)
			updateBillboard(state)
		else
			resetZone(state, false)
		end
		return
	end

	if state.phase == "Open" and state.memberCount < state.capacity and addPlayer(state, player) then
		updateCountdown(state)
		updateBillboard(state)
		publishRoster(state)
	end
end

local function isValidPartySize(partySize: number): boolean
	return partySize == partySize
		and partySize ~= math.huge
		and partySize % 1 == 0
		and partySize >= CONFIG.MIN_PARTY_SIZE
		and partySize <= CONFIG.MAX_PARTY_SIZE
end

local function handleConfirm(player: Player, partySize: number)
	local state = zoneByPlayer[player]
	if
		not canPlayerQueue(player)
		or state == nil
		or state.phase ~= "Selecting"
		or state.leader ~= player
		or not isValidPartySize(partySize)
	then
		return
	end

	state.capacity = partySize
	setZonePhase(state, "Open")
	setSelectionState(player, false, state.index)
	updateBillboard(state)
	publishRoster(state)
	startCountdown(state)
	queueEvent:Fire("SizeChosen", player, partySize)
	queueEvent:Fire("CountdownStarted", player, partySize)
end

local function handleCancel(player: Player)
	local state = zoneByPlayer[player]
	if state == nil or state.phase ~= "Selecting" or state.leader ~= player then
		return
	end

	reentryBlockedUntil[player] = os.clock() + CONFIG.CANCEL_REENTRY_COOLDOWN_SECONDS
	resetZone(state, true, player)
end

local function allowRequest(player: Player, requestTimes: { [Player]: number }): boolean
	local now = os.clock()
	local previousRequestAt = requestTimes[player]
	if previousRequestAt and now - previousRequestAt < CONFIG.REQUEST_COOLDOWN_SECONDS then
		return false
	end
	requestTimes[player] = now
	return true
end

local function handleQueueRequest(request: PartyQueueRequest, player: Player?)
	if player == nil or not canPlayerQueue(player) or not allowRequest(player, lastQueueRequestAt) then
		return
	end

	if request.action == PartyQueueAction.Confirm then
		handleConfirm(player, request.partySize)
	elseif request.action == PartyQueueAction.Cancel then
		handleCancel(player)
	end
end

local function isValidUserId(userId: number): boolean
	return userId == userId and userId ~= math.huge and userId > 0 and userId % 1 == 0
end

local function handleRosterRequest(request: PartyRosterRequest, player: Player?)
	if player == nil or not canPlayerQueue(player) or not allowRequest(player, lastRosterRequestAt) then
		return
	end

	if request.action == PartyRosterAction.Sync then
		if request.targetUserId ~= 0 then
			return
		end
		local state = zoneByPlayer[player]
		if state then
			sendRosterToPlayer(state, player)
		else
			sendInactiveRoster(player)
		end
		return
	end

	if request.action ~= PartyRosterAction.Remove or not isValidUserId(request.targetUserId) then
		local currentState = zoneByPlayer[player]
		if currentState then
			sendRosterToPlayer(currentState, player)
		else
			sendInactiveRoster(player)
		end
		return
	end

	local state = zoneByPlayer[player]
	if state == nil or state.phase ~= "Open" or not state.members[player] then
		if state then
			sendRosterToPlayer(state, player)
		else
			sendInactiveRoster(player)
		end
		return
	end

	local target: Player? = nil
	for _, member in state.memberOrder do
		if member.UserId == request.targetUserId then
			target = member
			break
		end
	end
	if target == nil or not state.members[target] then
		sendRosterToPlayer(state, player)
		return
	end
	if state.leader ~= player and target ~= player then
		sendRosterToPlayer(state, player)
		return
	end

	if target == state.leader then
		if player == state.leader then
			resetZone(state, true, player)
		end
		return
	end

	removePlayer(state, target, true)
end

local function setupPlayer(player: Player)
	setSelectionState(player, false, 0)
	local function removeIfBlocked()
		if canPlayerQueue(player) then
			return
		end
		local state = zoneByPlayer[player]
		if state == nil then
			return
		end
		if state.phase == "Teleporting" and state.pendingTeleportMembers[player] then
			failPendingTeleportPlayer(state, player, "pending expedition recap requires acknowledgement")
		elseif state.leader == player then
			resetZone(state, true, player)
		else
			removePlayer(state, player, true)
		end
	end
	player:GetAttributeChangedSignal("PendingRunRecapCheckPending"):Connect(function()
		task.defer(removeIfBlocked)
	end)
	player:GetAttributeChangedSignal("ClassMutationPending"):Connect(function()
		task.defer(removeIfBlocked)
	end)
	player:GetAttributeChangedSignal("ClassTravelPending"):Connect(function()
		task.defer(removeIfBlocked)
	end)
	player:GetAttributeChangedSignal("PendingRunRecapAcknowledgement"):Connect(function()
		task.defer(removeIfBlocked)
	end)
	player.CharacterAdded:Connect(function(character)
		task.spawn(function()
			local root = character:WaitForChild("HumanoidRootPart", CONFIG.CHARACTER_LOAD_TIMEOUT_SECONDS)
			if root == nil or not root:IsA("BasePart") or player.Character ~= character then
				return
			end

			local state = zoneByPlayer[player]
			if state == nil then
				return
			end

			createContainmentProxy(player, character)
			centerPlayer(state, player)
			setSelectionState(player, state.phase == "Selecting" and state.leader == player, state.index)
		end)
	end)
end

local function handlePlayerRemoving(player: Player)
	-- The leaver is cleaned out of their party but never moved or given a cooldown: their
	-- character is going away, and these tables must not keep them.
	leavingPlayers[player] = true
	local state = zoneByPlayer[player]
	-- Guarded so a failure here can never keep the Player in the tables cleared below.
	local cleaned: boolean, cleanupError: any = pcall(function(): ()
		if state == nil then
			return
		end
		if state.phase == "Teleporting" then
			state.pendingTeleportMembers[player] = nil
			state.teleportAttempts[player] = nil
			state.teleportRetryScheduled[player] = nil
			if state.members[player] then
				clearPlayerMembership(player, state)
				state.memberCount = math.max(0, state.memberCount - 1)
			end
			if next(state.pendingTeleportMembers) == nil then
				finishTeleportIfComplete(state)
			else
				updateBillboard(state)
				publishRoster(state)
			end
		elseif state.leader == player then
			-- A solo party just resets; the rest of a larger one is released far out, free to requeue.
			resetZone(state, true, nil)
		else
			removePlayer(state, player, false)
		end
	end)
	if not cleaned then
		warn(`[PartyQueueSystem] Cleaning up {player.Name}'s queue on leave failed: {cleanupError}`)
	end

	reentryBlockedUntil[player] = nil
	sameZoneBlockedUntil[player] = nil
	leavingPlayers[player] = nil
	lastQueueRequestAt[player] = nil
	lastRosterRequestAt[player] = nil
	destroyContainmentProxy(player)
end

local function validateConfig()
	if
		CONFIG.ZONE_COUNT < 1
		or CONFIG.MIN_PARTY_SIZE < 1
		or CONFIG.MAX_PARTY_SIZE < CONFIG.MIN_PARTY_SIZE
		or CONFIG.COUNTDOWN_DURATION_SECONDS <= 0
		or CONFIG.COUNTDOWN_DURATION_SECONDS % 1 ~= 0
		or CONFIG.COUNTDOWN_NORMAL_RATE <= 0
		or CONFIG.COUNTDOWN_FULL_RATE <= CONFIG.COUNTDOWN_NORMAL_RATE
		or CONFIG.COUNTDOWN_UPDATE_INTERVAL_SECONDS <= 0
		or CONFIG.TELEPORT_ATTEMPT_LIMIT < 1
		or CONFIG.TELEPORT_ATTEMPT_LIMIT % 1 ~= 0
		or CONFIG.TELEPORT_RETRY_DELAY_SECONDS < 0
		or CONFIG.TELEPORT_FLOODED_RETRY_DELAY_SECONDS < 0
		or CONFIG.TELEPORT_ARRIVAL_BUFFER_SECONDS <= 0
		or CONFIG.TELEPORT_ARRIVAL_BUFFER_SECONDS >= GameConfig.RUN.PLAYER_READY_TIMEOUT_SECONDS
		or CONFIG.TELEPORT_DATA_KIND == ""
		or CONFIG.TELEPORT_DATA_VERSION < 1
		or CONFIG.TELEPORT_DATA_VERSION % 1 ~= 0
		or CONFIG.TOUCH_TOLERANCE_STUDS < 0
		or CONFIG.CENTER_HEIGHT_OFFSET_STUDS <= 0
		or CONFIG.EXIT_OFFSET_STUDS <= 0
		or CONFIG.CONTAINMENT_PROXY_SIZE.X <= 0
		or CONFIG.CONTAINMENT_PROXY_SIZE.Y <= 0
		or CONFIG.CONTAINMENT_PROXY_SIZE.Z <= 0
		or CONFIG.BARRIER_PART_COUNT < 1
		or CONFIG.CANCEL_REENTRY_COOLDOWN_SECONDS < 0
		or not (CONFIG.SAME_ZONE_REJOIN_COOLDOWN_SECONDS >= 0)
		or not (CONFIG.LEAVE_EXIT_OFFSET_STUDS >= CONFIG.EXIT_OFFSET_STUDS)
		or not (CONFIG.LEAVE_EXIT_SEARCH_STEP_STUDS > 0)
		or not (CONFIG.LEAVE_EXIT_SPREAD_STUDS >= 0)
		or not (CONFIG.LEAVE_EXIT_ZONE_CLEARANCE_STUDS >= 0)
		or not (CONFIG.LEAVE_EXIT_PROBE_UP_STUDS > 0)
		or not (CONFIG.LEAVE_EXIT_PROBE_DOWN_STUDS > 0)
		or not (CONFIG.LEAVE_EXIT_MIN_FLOOR_NORMAL_Y > 0 and CONFIG.LEAVE_EXIT_MIN_FLOOR_NORMAL_Y <= 1)
		or not (CONFIG.LEAVE_EXIT_FLOOR_GAP_STUDS >= 0)
		or not (CONFIG.LEAVE_EXIT_MAX_FLOOR_STEP_STUDS >= 0)
		or not (CONFIG.LEAVE_EXIT_PATH_HEIGHT_STUDS > 0)
		or CONFIG.REQUEST_COOLDOWN_SECONDS < 0
		or CONFIG.CHARACTER_LOAD_TIMEOUT_SECONDS <= 0
		or RUN_SESSION_CONFIG.ROUTE_WRITE_RETRY_SECONDS <= 0
	then
		error("[PartyQueueSystem] Lobby queue configuration is invalid", 2)
	end
end

local function registerCollisionGroup(name: string)
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end

local function configureCollisionGroups()
	registerCollisionGroup(CONFIG.WALL_COLLISION_GROUP_NAME)
	registerCollisionGroup(CONFIG.LOCKED_WALL_COLLISION_GROUP_NAME)
	registerCollisionGroup(CONFIG.PROXY_COLLISION_GROUP_NAME)

	local collisionGroups = PhysicsService:GetRegisteredCollisionGroups()
	for _, collisionGroup in collisionGroups do
		PhysicsService:CollisionGroupSetCollidable(CONFIG.WALL_COLLISION_GROUP_NAME, collisionGroup.name, false)
		PhysicsService:CollisionGroupSetCollidable(CONFIG.PROXY_COLLISION_GROUP_NAME, collisionGroup.name, false)
	end
	for _, collisionGroup in collisionGroups do
		PhysicsService:CollisionGroupSetCollidable(
			CONFIG.LOCKED_WALL_COLLISION_GROUP_NAME,
			collisionGroup.name,
			collisionGroup.name ~= CONFIG.WALL_COLLISION_GROUP_NAME
		)
	end
	PhysicsService:CollisionGroupSetCollidable(
		CONFIG.WALL_COLLISION_GROUP_NAME,
		CONFIG.PROXY_COLLISION_GROUP_NAME,
		true
	)
end

local function configureAuthoredBarriers(container: Instance): { BasePart }
	local barriersInstance = container:FindFirstChild(CONFIG.BARRIERS_MODEL_NAME)
	if barriersInstance == nil or not barriersInstance:IsA("Model") then
		fail(`{container:GetFullName()}.{CONFIG.BARRIERS_MODEL_NAME} must be a Model`)
	end
	local barriers = barriersInstance :: Model

	local barrierParts: { BasePart } = {}
	for _, descendant in barriers:GetDescendants() do
		if descendant:IsA("BasePart") then
			table.insert(barrierParts, descendant)
		end
	end

	if #barrierParts ~= CONFIG.BARRIER_PART_COUNT then
		fail(
			`{barriers:GetFullName()} must contain exactly {CONFIG.BARRIER_PART_COUNT} BaseParts; found {#barrierParts}`
		)
	end

	for _, barrierPart in barrierParts do
		barrierPart.CanCollide = true
		barrierPart.CollisionGroup = CONFIG.WALL_COLLISION_GROUP_NAME
	end
	return barrierParts
end

local function resolveZones()
	local centerSum = Vector3.zero
	local gameMap = Workspace:FindFirstChild(CONFIG.MAP_NAME)
	if gameMap == nil then
		fail(`Workspace.{CONFIG.MAP_NAME} must exist`)
	end

	local zonesFolder = gameMap:FindFirstChild(CONFIG.ZONES_FOLDER_NAME)
	if zonesFolder == nil then
		fail(`{gameMap:GetFullName()}.{CONFIG.ZONES_FOLDER_NAME} must exist`)
	end

	for index = 1, CONFIG.ZONE_COUNT do
		local zoneName = `{CONFIG.ZONE_NAME_PREFIX}{index}`
		local container = zonesFolder:FindFirstChild(zoneName)
		if container == nil then
			fail(`{zonesFolder:GetFullName()}.{zoneName} must exist`)
		end

		local zonePart = resolveZonePart(container)
		if not zonePart.CanTouch then
			fail(`{zonePart:GetFullName()} must have CanTouch enabled`)
		end
		local barrierParts = configureAuthoredBarriers(container)
		local countdownBillboard, countdownText = resolveCountdown(container)

		local state: ZoneState = {
			index = index,
			phase = "Available",
			container = container,
			zonePart = zonePart,
			barrierParts = barrierParts,
			partyText = resolvePartyText(container),
			countdownBillboard = countdownBillboard,
			countdownText = countdownText,
			countdownSampledAt = 0,
			countdownRate = CONFIG.COUNTDOWN_NORMAL_RATE,
			countdownRemainingSeconds = 0,
			countdownDisplayedSeconds = 0,
			countdownRevision = 0,
			leader = nil,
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
			reservedServerAccessCode = nil,
			runId = nil,
			runReservationCommitted = false,
		}
		table.insert(zones, state)
		table.insert(exitProbeExclusions, zonePart)
		for _, barrierPart in barrierParts do
			table.insert(exitProbeExclusions, barrierPart)
		end
		centerSum += zonePart.Position
		state.countdownBillboard.Enabled = false
		state.countdownText.Text = ""
		-- Text only: the artist's billboard font and colours are left as authored.
		updateBillboard(state)
		zonePart.Touched:Connect(function(hit)
			tryEnterZone(state, hit)
		end)
	end
	queueCenter = centerSum / #zones
end

-- Read-only: RejoinSystem treats a Reserved route as in transit only while this lobby still owns the teleport.
function PartyQueueSystem.OnQueueEvent(callback: (string, Player, number) -> ()): RBXScriptConnection
	return queueEvent.Event:Connect(callback)
end

function PartyQueueSystem.IsTeleportPending(player: Player): boolean
	local state = zoneByPlayer[player]
	return state ~= nil and state.phase == "Teleporting" and state.pendingTeleportMembers[player] == true
end

function PartyQueueSystem.Init()
	validateConfig()
	configureCollisionGroups()
	resolveZones()

	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(handlePlayerRemoving)
	TeleportService.TeleportInitFailed:Connect(handleTeleportInitFailed)
	Packets.PartyQueueRequest.listen(handleQueueRequest)
	Packets.PartyRosterRequest.listen(handleRosterRequest)
end

return PartyQueueSystem
