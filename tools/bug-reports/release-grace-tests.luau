--!strict
-- Only engine services, parts and neighbouring systems are doubled. The release-grace
-- rule, the WorldItemSystem release/grace lifecycle and the real collision-group setup
-- code of WorldItemSystem, GrinderSystem, EnemyFactory and MapRevealSystem run unmodified.
local host = getfenv()
local checks = 0
local function expect(condition: boolean, message: string)
	checks += 1
	if not condition then
		error("[ReleaseGraceTests] " .. message, 2)
	end
end

local vectorMeta = {}
local Vector3 = {}
function Vector3.new(x: number?, y: number?, z: number?)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, vectorMeta)
end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.one = Vector3.new(1, 1, 1)
vectorMeta.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
vectorMeta.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
vectorMeta.__mul = function(a, b)
	if type(a) == "number" then
		a, b = b, a
	end
	return Vector3.new(a.X * b, a.Y * b, a.Z * b)
end
vectorMeta.__div = function(a, b)
	return Vector3.new(a.X / b, a.Y / b, a.Z / b)
end
vectorMeta.__unm = function(a)
	return Vector3.new(-a.X, -a.Y, -a.Z)
end
vectorMeta.__tostring = function(a)
	return string.format("(%g, %g, %g)", a.X, a.Y, a.Z)
end
vectorMeta.__index = function(a, key)
	if key == "Magnitude" then
		return math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z)
	elseif key == "Unit" then
		return a / math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z)
	elseif key == "Lerp" then
		return function(from, to, alpha)
			return from + (to - from) * alpha
		end
	end
	return nil
end

local function load(name: string, env: { [string]: any }): any
	local chunk = assert(loadstring(sources[name], name))
	env.Vector3 = Vector3
	setfenv(chunk, setmetatable(env, { __index = host }))
	return chunk()
end

local Rules = load("Rules", {})
local rulesReport = load("RulesTests", {
	game = {
		GetService = function()
			return { Shared = { Modules = { WorldItemReleaseRules = "Rules" } } }
		end,
	},
	require = function()
		return Rules
	end,
}).Run()
expect(rulesReport.casesTested > 0, "release rule fixture did not run")

local registered: { [string]: boolean } = {}
local registrationOrder: { string } = {}
local blockedPairs: { [string]: boolean } = {}
local function pairKey(a: string, b: string): string
	return if a < b then a .. "|" .. b else b .. "|" .. a
end
local function resetPhysics()
	table.clear(registered)
	table.clear(registrationOrder)
	table.clear(blockedPairs)
	registered.Default = true
	table.insert(registrationOrder, "Default")
end
local function requireRegistered(name: string)
	if not registered[name] then
		error("unregistered collision group " .. tostring(name), 3)
	end
end
local PhysicsService = {}
function PhysicsService:IsCollisionGroupRegistered(name: string): boolean
	return registered[name] == true
end
function PhysicsService:RegisterCollisionGroup(name: string)
	if registered[name] then
		error("collision group already registered: " .. name, 2)
	end
	registered[name] = true
	table.insert(registrationOrder, name)
end
function PhysicsService:CollisionGroupSetCollidable(a: string, b: string, collidable: boolean)
	requireRegistered(a)
	requireRegistered(b)
	blockedPairs[pairKey(a, b)] = if collidable then nil else true
end
function PhysicsService:CollisionGroupsAreCollidable(a: string, b: string): boolean
	requireRegistered(a)
	requireRegistered(b)
	return blockedPairs[pairKey(a, b)] ~= true
end
function PhysicsService:GetRegisteredCollisionGroups()
	local groups = {}
	for _, name in registrationOrder do
		table.insert(groups, { name = name })
	end
	return groups
end
local function collidable(a: string, b: string): boolean
	return PhysicsService:CollisionGroupsAreCollidable(a, b)
end

local GameConfig = {
	WORLD_ITEMS = productionConfig.WORLD_ITEMS,
	ENEMIES = productionConfig.ENEMIES,
	CRAFTING = {
		OUTPUT_DRAG_AUTHORIZED_ATTRIBUTE_NAME = "CraftedOutputDragAuthorized",
		OUTPUT_DRAG_AUTHORIZED_USER_ID_ATTRIBUTE_NAME = "CraftedOutputDragAuthorizedUserId",
		OUTPUT_SLOT_OCCUPIED_ATTRIBUTE_NAME = "CraftedOutputSlotOccupied",
	},
}
local GRACE = GameConfig.WORLD_ITEMS.RELEASE_GRACE_COLLISION_GROUP_NAME
local PLAYER_GROUP = GameConfig.ENEMIES.PLAYER_COLLISION_GROUP_NAME
local CORPSE_GROUP = GameConfig.ENEMIES.CORPSE_COLLISION_GROUP_NAME
local BOUNDARY_GROUP = productionConfig.BOUNDARY_COLLISION_GROUP_NAME
local MIN = GameConfig.WORLD_ITEMS.RELEASE_GRACE_MIN_SECONDS
local MAX = GameConfig.WORLD_ITEMS.RELEASE_GRACE_MAX_SECONDS
local REST = GameConfig.WORLD_ITEMS.RELEASE_GRACE_REST_SPEED_STUDS_PER_SECOND
local MARGIN = GameConfig.WORLD_ITEMS.RELEASE_GRACE_CHARACTER_MARGIN_STUDS
expect(
	GRACE ~= GameConfig.WORLD_ITEMS.COLLISION_GROUP_NAME and GRACE ~= PLAYER_GROUP,
	"grace group aliases a base group"
)
expect(GameConfig.WORLD_ITEMS.RELEASE_GRACE_POLL_SECONDS > 0 and MARGIN >= 0, "grace poll or margin is invalid")

local now = 100
local character = { Name = "Character" }
local player = { UserId = 7, Character = character }
local overlapping = false
local failingOverlapQuery: number? = nil
local warnings: { string } = {}
local queries = {}
local watchingRelease = false
local violations = 0
local notifyCallback: ((any) -> ())? = nil
local recordsByPart = {}
local draggedByPlayer = {}
local WorldItemSystem = {}
local DragReason = { None = 0, Invalid = 1, Stale = 2, NotAlive = 3 }
-- The cinematic release hands a dragged starter pickaxe to its dragger (LoadoutSystem doubled).
local STARTER_PICKAXE = "Pickaxe"
local starterClaimAllowed = true
local starterClaims: { any } = {}
local pickedUp: { string } = {}

local function playerCollidable(group: string): boolean
	return not registered[group] or collidable(group, PLAYER_GROUP)
end
local function newPart(name: string, group: string, canCollide: boolean)
	local state = {
		Name = name,
		CollisionGroup = group,
		CanCollide = canCollide,
		CanTouch = canCollide,
		Anchored = false,
		Parent = "Workspace",
		Size = Vector3.new(2, 2, 2),
		CFrame = { name = name },
		Position = Vector3.new(0, 10, 0),
		AssemblyLinearVelocity = Vector3.zero,
		AssemblyAngularVelocity = Vector3.zero,
	}
	local attributes = {}
	local methods = {
		IsA = function(_, className)
			return className == "BasePart"
		end,
		IsDescendantOf = function()
			return true
		end,
		GetDescendants = function()
			return {}
		end,
		GetAttribute = function(_, key)
			return attributes[key]
		end,
		SetAttribute = function(_, key, attributeValue)
			attributes[key] = attributeValue
		end,
	}
	return setmetatable({}, {
		__index = function(_, key)
			local method = methods[key]
			if method ~= nil then
				return method
			end
			return state[key]
		end,
		__newindex = function(_, key, newValue)
			-- The exploit window: a release making a part solid while it still collides with players.
			if
				watchingRelease
				and key == "CanCollide"
				and newValue == true
				and playerCollidable(state.CollisionGroup)
			then
				violations += 1
			end
			state[key] = newValue
		end,
	})
end
local function newRecord(parts, rigidCarry: boolean)
	local record = {
		part = parts[1],
		parts = parts,
		root = {
			IsA = function(_, className)
				return className == "Model"
			end,
			IsDescendantOf = function()
				return true
			end,
			GetDescendants = function()
				return parts
			end,
			SetAttribute = function() end,
		},
		itemType = "Coal_Chunk",
		state = "World",
		owner = nil,
		revision = 0,
		rigidCarry = rigidCarry,
		carryPartStates = nil,
		originalAnchored = false,
		originalCanCollide = true,
		originalCanTouch = true,
		countsTowardGlobalCap = false,
		releaseMotionState = nil,
	}
	recordsByPart[parts[1]] = record
	return record
end
local function allIn(record, group: string): boolean
	for _, part in record.parts do
		if part.CollisionGroup ~= group then
			return false
		end
	end
	return true
end

local world = load("World", {
	GameConfig = GameConfig,
	PhysicsService = PhysicsService,
	Players = {
		GetPlayers = function()
			return { player }
		end,
	},
	Workspace = {
		GetPartBoundsInBox = function(_, cframe, size, params)
			if failingOverlapQuery ~= nil and #queries + 1 >= failingOverlapQuery then
				error("overlap query failed")
			end
			table.insert(queries, {
				cframe = cframe,
				size = size,
				filter = table.clone(params.FilterDescendantsInstances),
			})
			return if overlapping then { {} } else {}
		end,
	},
	os = {
		clock = function()
			return now
		end,
	},
	OverlapParams = {
		new = function()
			return {}
		end,
	},
	Enum = { RaycastFilterType = { Include = "Include", Exclude = "Exclude" } },
	warn = function(message)
		table.insert(warnings, tostring(message))
	end,
	WorldItemReleaseRules = Rules,
	recordsByPart = recordsByPart,
	draggedByPlayer = draggedByPlayer,
	CollectionService = {
		HasTag = function()
			return true
		end,
		RemoveTag = function() end,
	},
	WORLD_ITEM_TAG = "WorldItem",
	unlinkPresentationRoot = function() end,
	liveItemCount = 0,
	nextRevision = function(revision)
		return revision + 1
	end,
	DragReason = DragReason,
	RELEASE_MOTION_CONFIG = {},
	resolveDragClearance = function(record)
		return record.part.Position
	end,
	WorldItemPlacementRules = {},
	WorldItemSystem = WorldItemSystem,
	setRecordPosition = function(record, position)
		record.part.Position = position
	end,
	setServerNetworkOwner = function() end,
	scheduleIdleCleanup = function() end,
	sendDragState = function() end,
	RunState = {
		IsParticipant = function()
			return true
		end,
	},
	UpgradeCatalog = {
		GetStartingPickaxeItemType = function()
			return STARTER_PICKAXE
		end,
	},
	LoadoutSystem = {
		TryAcquireStarterPickaxe = function(claimant)
			table.insert(starterClaims, claimant)
			return starterClaimAllowed
		end,
	},
	notifyLoadoutItemPickedUp = function(_, _, itemType)
		table.insert(pickedUp, itemType)
	end,
	notifyItemReleased = function(_, item)
		local callback = notifyCallback
		if callback then
			callback(item)
		end
	end,
})
expect(world.overlapParams.FilterType == "Include", "character overlap query is not an include filter")
expect(world.overlapParams.RespectCanCollide == false, "character overlap query skips non-collidable limbs")
expect(Rules.IsGraceConfigValid(world.config), "production grace configuration is invalid")

-- A group registered before WorldItemSystem.Init (for example saved in the place) is reused.
resetPhysics()
PhysicsService:RegisterCollisionGroup(PLAYER_GROUP)
world.configure()
expect(not collidable(GRACE, PLAYER_GROUP), "grace group collides with players")

-- Bootstrap order: WorldItemSystem 30, RescueSystem 45, GrinderSystem 48, MapReveal Init 50,
-- projectile systems 84/87, EnemySystem 85 (EnemyFactory), then MapRevealSystem.Start.
resetPhysics()
world.configure()
world.configure()
pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, PLAYER_GROUP)
pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, "RescueAstronauts")
PhysicsService:CollisionGroupSetCollidable(PLAYER_GROUP, "RescueAstronauts", false)
PhysicsService:CollisionGroupSetCollidable("RescueAstronauts", "Default", true)
load("Grinder", {
	PhysicsService = PhysicsService,
	PLAYER_COLLISION_GROUP = PLAYER_GROUP,
	PROCESSING_ITEM_COLLISION_GROUP = "GrinderItems",
})()
local boundary = load("MapReveal", {
	PhysicsService = PhysicsService,
	PLAYER_BOUNDARY = { COLLISION_GROUP_NAME = BOUNDARY_GROUP },
	PLAYER_COLLISION_GROUP_NAME = PLAYER_GROUP,
})
boundary.register()
for _, projectileGroup in { "EnemyProjectiles", "RangedProjectiles" } do
	pcall(PhysicsService.RegisterCollisionGroup, PhysicsService, projectileGroup)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, projectileGroup, false)
	PhysicsService:CollisionGroupSetCollidable(projectileGroup, "Default", true)
end
load("EnemyFactory", {
	PhysicsService = PhysicsService,
	EnemyFactory = {},
	LIVE_COLLISION_GROUP = GameConfig.ENEMIES.LIVE_COLLISION_GROUP_NAME,
	CONFIG = GameConfig.ENEMIES,
})()
boundary.configure()
expect(not collidable(GRACE, PLAYER_GROUP), "a later system re-enabled grace/player collision")
expect(collidable(PLAYER_GROUP, "Default"), "players stopped colliding with Default")
expect(not collidable(BOUNDARY_GROUP, GRACE), "map-reveal boundary blocks released items")
expect(collidable(BOUNDARY_GROUP, PLAYER_GROUP), "map-reveal boundary stopped blocking players")
for _, entry in PhysicsService:GetRegisteredCollisionGroups() do
	local group = entry.name
	if group ~= PLAYER_GROUP then
		local peer = if group == GRACE then "Default" else group
		expect(
			collidable(GRACE, group) == collidable("Default", peer),
			"grace group diverges from Default against " .. group
		)
	end
end

local function carry(record)
	-- Mirrors TryBeginDrag's physics changes; the World -> Dragged transition is production code.
	expect(world.transition(record, "World", "Dragged"), "carry transition was rejected")
	record.owner = player
	draggedByPlayer[player] = record
	if record.rigidCarry then
		local states = {}
		for _, part in record.parts do
			states[part] = { anchored = part.Anchored, canCollide = part.CanCollide, canTouch = part.CanTouch }
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
		end
		record.carryPartStates = states
	end
	record.part.Anchored = true
	record.part.CanCollide = false
	record.part.CanTouch = false
end
local function release(record)
	watchingRelease = true
	world.releaseDrag(record, DragReason.None, true)
	watchingRelease = false
	expect(violations == 0, "release made a part solid while it still collided with players")
end

-- Item released under or inside the player.
local handle = newPart("Handle", "Default", true)
local visual = newPart("Visual", "Default", false)
local item = newRecord({ handle, visual }, false)
local seenByCallbacks: string? = nil
notifyCallback = function()
	seenByCallbacks = handle.CollisionGroup
end
carry(item)
release(item)
notifyCallback = nil
expect(item.state == "World" and handle.CanCollide and not handle.Anchored, "release did not restore physics")
expect(allIn(item, GRACE), "release left a part colliding with players")
expect(seenByCallbacks == GRACE, "release callbacks ran before the grace began")
local releasedAt = now
now = releasedAt + MIN / 2
world.update()
expect(allIn(item, GRACE), "grace ended before the minimum")
now = releasedAt + MIN
overlapping = true
table.clear(queries)
world.update()
expect(allIn(item, GRACE), "grace ended while a character overlapped the item")
expect(#queries == 1, "overlap probed a non-collidable part or skipped the collider")
local expectedProbeSize = handle.Size + Vector3.one * (2 * MARGIN)
expect((queries[1].size - expectedProbeSize).Magnitude < 1e-9, "overlap box ignored the margin")
expect(queries[1].cframe == handle.CFrame, "overlap did not probe the collider pose")
expect(#queries[1].filter == 1 and queries[1].filter[1] == character, "overlap did not target live characters")
overlapping = false
handle.AssemblyLinearVelocity = Vector3.new(0, -5 * (REST + 1), 0)
world.update()
expect(allIn(item, GRACE), "grace ended while the item was still falling")
handle.AssemblyLinearVelocity = Vector3.zero
world.update()
expect(allIn(item, "Default") and world.graces[item] == nil, "settled clear item did not regain player collision")

-- The maximum grace never overrides an overlap.
carry(item)
release(item)
releasedAt = now
handle.AssemblyLinearVelocity = Vector3.new(30, 0, 0)
now = releasedAt + MAX
overlapping = true
world.update()
expect(allIn(item, GRACE), "maximum grace overrode a character overlap")
overlapping = false
world.update()
expect(allIn(item, "Default"), "moving item stayed in grace past the maximum")
handle.AssemblyLinearVelocity = Vector3.zero

-- Grab/release spam never snapshots the grace group as an original.
carry(item)
release(item)
for _ = 1, 3 do
	carry(item)
	expect(allIn(item, "Default") and world.graces[item] == nil, "regrab did not end the release grace")
	release(item)
	expect(allIn(item, GRACE), "spam release skipped the grace")
end
world.finish(item)
expect(allIn(item, "Default"), "grab/release spam lost the original collision group")

-- A release callback locking the item (GrinderSystem) snapshots the real groups.
local snapshot: { string }? = nil
notifyCallback = function(part)
	expect(WorldItemSystem.TryLockWorldItem(part, nil), "release callback could not lock the item")
	snapshot = { handle.CollisionGroup, visual.CollisionGroup }
	handle.CollisionGroup = "GrinderItems"
	visual.CollisionGroup = "GrinderItems"
end
carry(item)
release(item)
notifyCallback = nil
local locked = snapshot or {}
expect(locked[1] == "Default" and locked[2] == "Default", "lock snapshotted the grace group as the original")
expect(item.state == "Locked" and world.graces[item] == nil, "lock did not end the release grace")
world.update()
expect(allIn(item, "GrinderItems"), "grace cleanup clobbered the grinder's group")
handle.CollisionGroup = "Default"
visual.CollisionGroup = "Default"
expect(world.transition(item, "Locked", "World"), "unlock transition failed")

-- Removal restores only grace-owned groups.
carry(item)
release(item)
visual.CollisionGroup = "GrinderItems"
world.removeRecord(item)
expect(
	handle.CollisionGroup == "Default" and visual.CollisionGroup == "GrinderItems",
	"removal restored the wrong groups"
)
expect(recordsByPart[handle] == nil and world.graces[item] == nil, "removal left a grace entry behind")

-- Items that already ignore players (corpses, astronauts) keep their groups.
local corpse = newRecord({ newPart("CorpseRoot", CORPSE_GROUP, true), newPart("CorpseLimb", CORPSE_GROUP, true) }, true)
carry(corpse)
release(corpse)
expect(allIn(corpse, CORPSE_GROUP) and world.graces[corpse] == nil, "corpse lost its non-player collision group")

-- Rigid-carry colliders are non-collidable while carried and still enter the grace.
local collider = newPart("Collider", "Default", true)
local shell = newPart("Shell", "Default", true)
local trim = newPart("Trim", "Default", false)
local core = newRecord({ collider, shell, trim }, true)
carry(core)
expect(not collider.CanCollide and not shell.CanCollide, "rigid carry kept its colliders solid")
release(core)
expect(allIn(core, GRACE) and collider.CanCollide and shell.CanCollide, "rigid release skipped carried colliders")
now += MIN
table.clear(queries)
world.update()
expect(#queries == 2 and allIn(core, "Default"), "rigid release did not probe and restore every collider")

-- Unknown groups, repeated begins and stale records.
local odd = newPart("Odd", "NeverRegistered", true)
local oddRecord = newRecord({ odd }, false)
world.begin(oddRecord)
expect(odd.CollisionGroup == GRACE, "unknown group was not treated as player-collidable")
local late = newPart("Late", "Default", true)
table.insert(oddRecord.parts, late)
world.begin(oddRecord)
world.finish(oddRecord)
expect(odd.CollisionGroup == "NeverRegistered", "repeated grace begin overwrote the original group")
expect(late.CollisionGroup == "Default", "repeated grace begin stranded a part in the grace group")
table.remove(oddRecord.parts)
world.begin(oddRecord)
recordsByPart[odd] = nil
world.update()
expect(odd.CollisionGroup == "NeverRegistered" and world.graces[oddRecord] == nil, "stale grace entry was not dropped")

-- A failing pass warns instead of ending the poll, and the next pass still ends graces.
local first = newRecord({ newPart("FirstRock", "Default", true) }, false)
local second = newRecord({ newPart("SecondRock", "Default", true) }, false)
carry(first)
release(first)
carry(second)
release(second)
now += MIN
table.clear(queries)
table.clear(warnings)
failingOverlapQuery = 2
local passSucceeded = pcall(world.pass)
failingOverlapQuery = nil
expect(passSucceeded, "a failing release-grace pass escaped the guard and would end the poll")
expect(
	#warnings == 1 and string.find(warnings[1], "Release-grace pass failed", 1, true) ~= nil,
	"a failing release-grace pass was not reported"
)
expect(#world.finished == 0, "a failing release-grace pass kept its half-built finished list")
expect(allIn(first, GRACE) and allIn(second, GRACE), "a failing release-grace pass ended graces partway")
world.pass()
expect(#warnings == 1, "a healthy release-grace pass warned")
expect(
	allIn(first, "Default") and allIn(second, "Default") and next(world.graces) == nil,
	"the pass after a failure did not end the remaining graces"
)

-- Bug report 2026-11-10: a player dragging the starter pickaxe when the first raid's cinematic
-- starts keeps it as a tool; anything else, or a refused claim, is set down as before.
local function starterPickaxe(name: string, opening: boolean)
	local record = newRecord({ newPart(name, "Default", true) }, false)
	record.itemType = STARTER_PICKAXE
	record.loadoutItemType = STARTER_PICKAXE
	record.part:SetAttribute("OpeningStarterPickaxe", opening)
	return record
end
local claimed = starterPickaxe("StarterPickaxe", true)
carry(claimed)
world.releaseForCinematic()
expect(#starterClaims == 1 and starterClaims[1] == player, "the dragger was not offered their starter pickaxe")
expect(
	claimed.state == "Consumed" and recordsByPart[claimed.part] == nil and draggedByPlayer[player] == nil,
	"a claimed starter pickaxe stayed in the world"
)
expect(#pickedUp == 1 and pickedUp[1] == STARTER_PICKAXE, "the claim skipped the pickup callbacks")
expect(world.graces[claimed] == nil, "a claimed pickaxe kept a release grace")

starterClaimAllowed = false
local refused = starterPickaxe("RefusedPickaxe", true)
carry(refused)
world.releaseForCinematic()
expect(#starterClaims == 2, "a refused claim was not tried")
expect(
	refused.state == "World" and recordsByPart[refused.part] == refused and draggedByPlayer[player] == nil,
	"a refused starter pickaxe was not set down"
)
starterClaimAllowed = true

local dropped = starterPickaxe("DroppedPickaxe", false)
carry(dropped)
world.releaseForCinematic()
local rock = newRecord({ newPart("CinematicRock", "Default", true) }, false)
carry(rock)
world.releaseForCinematic()
expect(#starterClaims == 2 and #pickedUp == 1, "a non-starter item was offered as the starter pickaxe")
expect(dropped.state == "World" and rock.state == "World", "the cinematic did not set other items down")

print(
	string.format(
		"PASS %d release-grace rule cases; PASS %d grace lifecycle and collision-matrix assertions",
		rulesReport.casesTested,
		checks
	)
)
