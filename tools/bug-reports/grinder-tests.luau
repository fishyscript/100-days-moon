--!strict
-- Only vector/frame engine operations are doubled; tests execute repository rule modules.
local host = getfenv()
local vector = {}
local vectorMeta = {}
function vector.new(x, y, z)
	return setmetatable({ X = x, Y = y, Z = z }, vectorMeta)
end
vector.zero = vector.new(0, 0, 0)
vectorMeta.__add = function(a, b)
	return vector.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
vectorMeta.__sub = function(a, b)
	return vector.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
vectorMeta.__mul = function(a, b)
	return vector.new(a.X * b, a.Y * b, a.Z * b)
end
vectorMeta.__div = function(a, b)
	return vector.new(a.X / b, a.Y / b, a.Z / b)
end
vectorMeta.__index = function(a, key)
	if key == "Magnitude" then
		return math.sqrt(a.X * a.X + a.Y * a.Y + a.Z * a.Z)
	end
	if key == "Unit" then
		return a / a.Magnitude
	end
	if key == "Dot" then
		return function(self, b)
			return self.X * b.X + self.Y * b.Y + self.Z * b.Z
		end
	end
end
local frame = {}
function frame.new(x, y, z)
	local position = if type(x) == "table" then x else vector.new(x or 0, y or 0, z or 0)
	return {
		Position = position,
		RightVector = vector.new(1, 0, 0),
		UpVector = vector.new(0, 1, 0),
		LookVector = vector.new(0, 0, -1),
		PointToObjectSpace = function(_, point)
			return point - position
		end,
		PointToWorldSpace = function(_, point)
			return point + position
		end,
	}
end
local environment = { Vector3 = vector, CFrame = frame }
local function load(name, extra)
	local chunk = assert(loadstring(sources[name], name))
	local env = extra or {}
	for k, v in environment do
		env[k] = v
	end
	setfenv(chunk, setmetatable(env, { __index = host }))
	return chunk()
end
local rules = load("Intake")
local placement = load("Placement")
local tests = load("Tests", {
	game = {
		GetService = function()
			return { Shared = { Modules = { GrinderIntakeRules = "Intake" } } }
		end,
	},
	script = { Parent = { Parent = { Modules = { WorldItemPlacementRules = "Placement" } } } },
	require = function(name)
		return if name == "Intake" then rules else placement
	end,
})
tests.Run()

local count = 0
local function expect(condition, message)
	count += 1
	assert(condition, message)
end
for _, capacity in { 5, 10, 15 } do
	local players = {}
	local player = { Parent = players }
	local items = {}
	local expectedYield = 0
	for index = 1, capacity do
		local amount = if index % 2 == 0 then 2 else 1
		items[index] =
			{ kind = "WorldItem", itemType = if amount == 2 then "IronChunk" else "IronFragment", amount = amount }
		expectedYield += amount
	end
	local sack = { items = items, lastDropAt = -math.huge }
	local loose, materials, consumed = {}, 0, 0
	local environment = {
		SackSystem = {},
		Players = players,
		RunState = {
			CanPlayerAct = function()
				return true
			end,
		},
		hasSackEquipped = function()
			return true
		end,
		playerSacks = { [player] = sack },
		WorldItemSystem = {
			GetDraggedItem = function()
				return nil
			end,
		},
		GameConfig = { SACK = { DROP_COOLDOWN_SECONDS = 0 } },
		SackReason = { Invalid = 1, NotAlive = 2, NotEquipped = 3, Busy = 4, Cooldown = 5, None = 0 },
		getDropPosition = function()
			return vector.zero
		end,
		syncAttributes = function() end,
	}
	local failRestore = true
	environment.restoreStoredItem = function(stored)
		expect(sack.items[#sack.items] == stored, "bracelet removed its item before the spawn succeeded")
		if failRestore then
			return false
		end
		local item =
			{ Parent = {}, Anchored = false, amount = stored.amount, itemType = stored.itemType, locked = false }
		item.SetAttribute = function() end
		loose[#loose + 1] = item
		return true
	end
	local dropSystem = load("SackDrop", environment)
	local before = items[#items]
	expect(not dropSystem.DropLast(player), "failed spawn reported success")
	expect(#items == capacity and items[#items] == before, "failed spawn changed bracelet contents/order")
	failRestore = false
	local active = true
	local machinesReady = true
	local processQueue, claimed = {}, {}
	local processEnvironment = {
		GameConfig = { RUN_OPENING = { CONSTRUCTION = { MACHINES_READY_ATTRIBUTE = "OpeningMachinesReady" } } },
		Workspace = {
			GetAttribute = function(_, key)
				return if key == "OpeningMachinesReady" then machinesReady else nil
			end,
		},
		ShieldGenerator = {
			IsActive = function()
				return active
			end,
		},
		claimedItems = claimed,
		processQueue = processQueue,
		processQueueHead = 1,
		activeProcess = nil,
		getItemDefinition = function(item)
			return item.itemType,
				if item.itemType == "EmergencyFuelCell" then nil else { materialId = "Iron", yieldCount = item.amount }
		end,
		touchesGrinderCollision = function()
			return false
		end,
		overlapsVisualCapture = function()
			return true
		end,
		resolveContributor = function()
			return player
		end,
		moveItemIntoGrinder = function(item)
			item.Anchored = true
			return true
		end,
		applyProcessingCollisionGroup = function()
			return {}
		end,
		restoreProcessingState = function(process)
			process.item.Anchored = process.originalAnchored
		end,
		startNextProcess = function() end,
		CONFIG = { CONTRIBUTOR_USER_ID_ATTRIBUTE_NAME = "Contributor" },
		CraftingSystem = {
			AddMaterial = function(_, _, amount)
				materials += amount
				return true
			end,
		},
		TutorialProgressSystem = { RecordAction = function() end },
		WorldItemSystem = {
			TryLockWorldItem = function(item)
				if item.locked then
					return false
				end
				item.locked = true
				return true
			end,
			UnlockWorldItem = function(item)
				item.locked = false
			end,
			IsWorldItemLocked = function(item)
				return item.locked
			end,
			SetLastInteractor = function() end,
			DestroyItem = function(item)
				item.Parent = nil
				consumed += 1
			end,
		},
		grinder = { Parent = nil },
		stopGrinderSound = function() end,
	}
	local process = load("Claim", processEnvironment)
	while #items > 0 do
		expect(dropSystem.DropLast(player), "full bracelet drop failed")
		local item = loose[#loose]
		machinesReady = false
		expect(
			not process.claim(item, player, true) and not item.locked and not item.Anchored,
			"unfinished grinder captured ore"
		)
		machinesReady = true
		expect(process.claim(item, player, true), "dropped ore was not claimed")
		expect(process.claim(item, player, true), "repeat claim should acknowledge existing claim")
	end
	expect(#processQueue == capacity, "repeat claim duplicated processing queue")
	local reject = { itemType = "EmergencyFuelCell", locked = false }
	expect(not process.claim(reject, player, true) and not reject.locked, "startup fuel was locked by grinder")
	active = false
	local stopped = load("PowerLoss", processEnvironment)
	stopped()
	expect(#processQueue == 0, "power loss retained queue")
	for _, item in loose do
		expect(not item.locked and not item.Anchored, "power loss stranded locked/anchored ore")
	end
	active = true
	for _, item in loose do
		expect(process.claim(item, player, true), "restored loose ore was not claimable")
	end
	for _, entry in table.clone(processQueue) do
		processEnvironment.activeProcess = entry
		process.finish(entry)
		process.finish(entry)
	end
	expect(materials == expectedYield, `capacity {capacity} violated fragment=1/chunk=2 material conservation`)
	expect(consumed == capacity, "ore item destroyed zero or multiple times")
	expect(#items == 0, "successfully dropped items remained in bracelet")
end
print(`PASS {count} grinder transaction, queue and material conservation assertions`)

local releaseCount, claimCount = 0, 0
local actualOverlap, blocked, startBlocked = false, true, false
local guide = { CFrame = frame.new(0, 6.622, 0), Size = vector.new(5.445435, 2.244, 2.70174) }
local item = {
	Position = vector.new(0, 6.622, -3),
	CFrame = frame.new(0, 6.622, -3),
	Size = vector.new(1, 1, 1),
	GetAttribute = function()
		return 1
	end,
}
local env = {
	getItemDefinition = function()
		return "IronFragment", {}
	end,
	ShieldGenerator = {
		IsActive = function()
			return true
		end,
	},
	overlapsVisualCapture = function()
		return actualOverlap
	end,
	touchesGrinderCollision = function()
		return false
	end,
	isPositionInsideVisualCapture = function(position)
		return rules.IsInside(position, guide.CFrame, guide.Size)
	end,
	GrinderIntakeRules = rules,
	visualHitbox = guide,
	WorldItemSystem = {
		GetWorldItemsContainer = function()
			return {}
		end,
		EndDrag = function()
			releaseCount += 1
		end,
	},
	tryClaimItem = function()
		claimCount += 1
		return true
	end,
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
	Enum = { RaycastFilterType = { Exclude = 1 } },
	Workspace = {
		GetPartBoundsInBox = function()
			return if startBlocked then { {} } else {}
		end,
		Blockcast = function()
			return if blocked then {} else nil
		end,
	},
}
local drag = load("DragCapture", env)
drag({}, item, vector.new(0, 6.622, -2), vector.new(0, 6.622, 0))
expect(releaseCount == 0 and claimCount == 0, "unclamped through-wall cursor authorized grinder capture")
drag({}, item, vector.new(0, 6.622, 0), vector.new(0, 6.622, 0))
expect(releaseCount == 0, "blocked front sweep authorized assisted capture")
blocked = false
startBlocked = true
drag({}, item, vector.new(0, 6.622, 0), vector.new(0, 6.622, 0))
expect(releaseCount == 0, "starting item overlap bypassed sweep")
startBlocked = false
drag({}, item, vector.new(0, 6.622, 0), vector.new(0, 6.622, 0))
expect(releaseCount == 1 and claimCount == 1, "clear front assisted capture did not release/claim exactly once")
actualOverlap = true
drag({}, item, vector.new(0, 6.622, -2), vector.new(0, 6.622, -2))
expect(releaseCount == 2 and claimCount == 2, "actual item overlap was not accepted")
print("PASS 5 real grinder drag authorization assertions")

-- Real drop resolver, with deterministic axis-aligned engine query doubles.
local worldBoxes = {}
local function rayBox(origin, delta, min, max)
	local first, last = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		if math.abs(delta[axis]) < 1e-8 then
			if origin[axis] < min[axis] or origin[axis] > max[axis] then
				return nil
			end
		else
			local a, b = (min[axis] - origin[axis]) / delta[axis], (max[axis] - origin[axis]) / delta[axis]
			if a > b then
				a, b = b, a
			end
			first, last = math.max(first, a), math.min(last, b)
			if first > last then
				return nil
			end
		end
	end
	return first
end
local root = { Position = vector.new(0, 5.5, -4), CFrame = frame.new() }
root.CFrame.LookVector = vector.new(0, 0, 1)
local intake = {
	Position = vector.new(0, 6.62251, 0),
	CFrame = frame.new(0, 6.62251, 0),
	Size = vector.new(5.445435, 2.244088, 2.70174),
	IsA = function()
		return true
	end,
}
local tray = {
	FindFirstChild = function()
		return intake
	end,
}
local area = {
	FindFirstChild = function()
		return tray
	end,
}
local map = {
	FindFirstChild = function()
		return area
	end,
}
local resolverEnv = {
	WorldItemSystem = {},
	getRootPart = function()
		return root
	end,
	isFiniteVector3 = function()
		return true
	end,
	ensureWorldItemsFolder = function()
		return {}
	end,
	dropRaycastParams = {},
	GrinderIntakeRules = rules,
	WorldItemPlacementRules = placement,
	OverlapParams = {
		new = function()
			return {}
		end,
	},
	Enum = { RaycastFilterType = { Exclude = 1 } },
	GameConfig = {
		WORLD_ITEMS = {
			DROP_ORIGIN_UP_STUDS = 2.5,
			DROP_DISTANCE = 8,
			DROP_SURFACE_PROBE_UP_STUDS = 12,
			DROP_SURFACE_PROBE_DOWN_STUDS = 28,
			DROP_SURFACE_CLEARANCE_STUDS = 0.1,
			DROP_SEARCH_STEP_STUDS = 0.5,
		},
		CRAFTING = {
			GAME_MAP_NAME = "GameMap",
			CRAFT_AREA_NAME = "CraftArea",
			GRINDER = { MODEL_NAME = "Grinder", VISUAL_HITBOX_NAME = "VisualHitbox" },
		},
	},
	Workspace = {
		FindFirstChild = function()
			return map
		end,
		GetPartBoundsInBox = function(_, cf, size)
			for _, box in worldBoxes do
				local min, max = box[1] - size * 0.5, box[2] + size * 0.5
				local p = cf.Position
				if p.X > min.X and p.X < max.X and p.Y > min.Y and p.Y < max.Y and p.Z > min.Z and p.Z < max.Z then
					return { {} }
				end
			end
			return {}
		end,
		Blockcast = function(_, cf, size, direction)
			local first = nil
			for _, box in worldBoxes do
				local t = rayBox(cf.Position, direction, box[1] - size * 0.5, box[2] + size * 0.5)
				if t and (not first or t < first) then
					first = t
				end
			end
			return if first then { Distance = direction.Magnitude * first } else nil
		end,
		Raycast = function(_, origin, _direction)
			return { Position = vector.new(origin.X, 2.5, origin.Z), Normal = vector.new(0, 1, 0) }
		end,
	},
}
local resolver = load("DropResolver", resolverEnv)
for _, distance in { 1, 3, 6 } do
	root.Position = vector.new(0, 5.5, -intake.Size.Z * 0.5 - distance)
	worldBoxes = { { vector.new(-2.7227, 5.066, -1.35087), vector.new(2.7227, 5.500466, 1.35087) } }
	local point = resolver({}, vector.new(2, 2, 2))
	expect(
		point ~= nil and rules.IsInside(point, intake.CFrame, intake.Size),
		`real resolver misses tray at {distance} studs`
	)
	expect(point ~= nil and point.Z < 0, "close drop spawned behind machine")
end
root.Position = vector.new(0, 5.5, -4)
worldBoxes = { { vector.new(-10, 0, -2.1), vector.new(10, 20, -1.9) } }
local point = resolver({}, vector.new(2, 2, 2))
expect(point ~= nil and point.Z < -3, "blocking wall did not retain drop on player's side")
worldBoxes = { { vector.new(-2, 0, -5), vector.new(2, 20, -3) } }
expect(resolver({}, vector.new(2, 2, 2)) == nil, "occupied starting point spawned through wall")
print("PASS 8 real drop resolver assertions with deterministic physics doubles")

local collisionContainer = {}
local function fixturePart(name, collidable, isCollision)
	return {
		Name = name,
		CanCollide = collidable,
		CanQuery = true,
		IsA = function(_, class)
			return class == "BasePart"
		end,
		IsDescendantOf = function(_, ancestor)
			return isCollision and ancestor == collisionContainer
		end,
	}
end
local decorativeHopper = fixturePart("Runtime_RSP_Hopper_WarmWhiteArmor", false, false)
local decorativeDrum = fixturePart("Runtime_RSP_Drum", false, false)
local authoredBlocker = fixturePart("AuthoredBlocker", true, false)
local floor = fixturePart("IntakeFloor", true, true)
local wall = fixturePart("IntakeRear", true, true)
local base = fixturePart("Runtime_RSP_Collision_Base", true, true)
local model = {
	GetDescendants = function()
		return { decorativeHopper, decorativeDrum, authoredBlocker, floor, wall, base }
	end,
}
load("QuerySetup", {})(model, collisionContainer)
expect(not decorativeHopper.CanQuery, "noncolliding hopper art still blocks the fuel pickup ray")
expect(not decorativeDrum.CanQuery, "noncolliding drum art still blocks world-item queries")
expect(authoredBlocker.CanQuery, "physical authored blocker lost queries")
expect(floor.CanQuery and wall.CanQuery and base.CanQuery, "real grinder floor/wall/base lost obstruction queries")
print("PASS 4 real grinder decorative-query setup assertions")

local restoredChecks = 0
local function expectRestored(value, message)
	restoredChecks += 1
	assert(value, message)
end
local rotatedFrame = frame.new(0, 0, 0)
local diagonal = math.sqrt(0.5)
rotatedFrame.RightVector = vector.new(diagonal, 0, -diagonal)
rotatedFrame.LookVector = vector.new(-diagonal, 0, -diagonal)
local handle = { Position = vector.new(0, 0, 0), CFrame = rotatedFrame, Size = vector.new(2, 2, 2) }
local rootIsModel = false
local modelFrame = frame.new(10, 0, 0)
local root = {
	IsA = function(_, class)
		return rootIsModel and class == "Model"
	end,
	GetBoundingBox = function()
		return modelFrame, vector.new(6, 4, 3)
	end,
}
local record = { root = root }
local definition = { storable = true, resourcePickup = {} }
local seenEnvelope, seenPosition = nil, nil
local shouldFail, shouldThrow = false, false
local destroyed = 0
local spawnEnvironment = {
	WorldItemSystem = {
		ResolveDropPosition = function(_, size)
			seenEnvelope = size
			if shouldThrow then
				error("query failure")
			end
			return if shouldFail then nil else vector.new(20, 5, 0)
		end,
		DestroyItem = function()
			destroyed += 1
		end,
	},
	WorldItemPlacementRules = placement,
	recordsByPart = { [handle] = record },
	getItemDefinition = function()
		return "IronFragment", definition
	end,
	createItem = function()
		return handle
	end,
	setRecordPosition = function(_, position)
		seenPosition = position
	end,
}
local spawn = load("StoredSpawn", spawnEnvironment)
expectRestored(spawn("IronFragment", vector.zero, false, {}) == handle, "rotated authored stored item did not spawn")
expectRestored(
	seenEnvelope ~= nil
		and math.abs(seenEnvelope.X - math.sqrt(8)) < 1e-5
		and math.abs(seenEnvelope.Z - math.sqrt(8)) < 1e-5,
	"SpawnStoredItem ignored rotated collider corners"
)
definition.resourcePickup = nil
rootIsModel = true
handle.Position = vector.new(11, 0, 0)
spawn("RationBar", vector.zero, false, {})
expectRestored(
	seenEnvelope ~= nil and seenEnvelope.X == 6 and seenEnvelope.Y == 4 and seenEnvelope.Z == 3,
	"SpawnStoredItem omitted complete model envelope"
)
expectRestored(seenPosition ~= nil and seenPosition.X == 21, "model bounding-box center offset was lost during spawn")
shouldFail = true
expectRestored(
	spawn("RationBar", vector.zero, false, {}) == nil and destroyed == 1,
	"unsafe stored spawn was not rolled back"
)
shouldFail = false
shouldThrow = true
expectRestored(
	spawn("RationBar", vector.zero, false, {}) == nil and destroyed == 2,
	"query exception left a duplicate loose item"
)
shouldThrow = false

local storedFolder, worldFolder, astronautFolder = {}, {}, {}
local actor = { UserId = 42 }
local restoredModel = { Parent = storedFolder }
local restoredHandle = { Position = vector.new(11, 0, 0), lastInteractor = nil }
local offsetCalls = 0
local failGeometry, failRegistration = false, false
local boundsFrame = frame.new(10, 0, 0)
restoredModel.GetBoundingBox = function()
	return boundsFrame, vector.new(6, 4, 3)
end
restoredModel.TranslateBy = function(_, offset)
	restoredHandle.Position = restoredHandle.Position + offset
	boundsFrame = frame.new(boundsFrame.Position + offset)
end
local externalWorld = {
	ResolveDropPosition = function(_, size)
		seenEnvelope = size
		return if failGeometry then nil else vector.new(20, 5, 0)
	end,
	GetWorldItemsContainer = function()
		return worldFolder
	end,
	SetLastInteractor = function(item, player)
		item.lastInteractor = player
		return true
	end,
}
local modelResolver = load("ModelOffset", { WorldItemSystem = externalWorld, WorldItemPlacementRules = placement })
externalWorld.ResolveModelDropOffset = function(player, model)
	offsetCalls += 1
	return modelResolver(player, model)
end
local corpseRecord = { dead = true, corpseState = "Stored", model = restoredModel, root = restoredHandle }
local corpse = load("CorpseRestore", {
	recordsById = { corpse = corpseRecord },
	getStoredCorpseFolder = function()
		return storedFolder
	end,
	WorldItemSystem = externalWorld,
	setCollisionGroup = function() end,
	CORPSE_COLLISION_GROUP = "Corpse",
	registerCorpse = function(record)
		record.root.lastInteractor = nil
		return not failRegistration
	end,
})
local corpseItem = { kind = "EnemyCorpse", corpseId = "corpse", fuelValue = 20 }
failGeometry = true
local originalPosition = restoredHandle.Position
expectRestored(not corpse(corpseItem, vector.zero, "Drop", actor), "unsafe corpse drop succeeded")
expectRestored(
	restoredModel.Parent == storedFolder
		and corpseRecord.corpseState == "Stored"
		and restoredHandle.Position == originalPosition,
	"unsafe corpse drop mutated stored parent/state/position"
)
failGeometry = false
expectRestored(corpse(corpseItem, vector.zero, "Drop", actor), "safe corpse drop failed")
expectRestored(
	restoredHandle.lastInteractor == actor,
	"successful corpse bracelet drop lost rejection-notice attribution"
)
expectRestored(
	seenEnvelope ~= nil and seenEnvelope.X == 6 and restoredHandle.Position.X == 21 and restoredHandle.Position.Y == 5,
	"corpse drop did not use actual bounds and center offset"
)
corpseRecord.corpseState = "Stored"
restoredModel.Parent = storedFolder
local callsBefore = offsetCalls
expectRestored(corpse(corpseItem, vector.new(5, 2, 1), "Spill", nil), "corpse spill contract failed")
expectRestored(
	offsetCalls == callsBefore and restoredHandle.lastInteractor == nil and restoredHandle.Position.X == 5,
	"corpse spill changed geometry or attribution semantics"
)
corpseRecord.corpseState = "Stored"
restoredModel.Parent = storedFolder
failRegistration = true
expectRestored(
	not corpse(corpseItem, vector.zero, "Drop", actor)
		and corpseRecord.corpseState == "Stored"
		and restoredModel.Parent == storedFolder,
	"failed corpse registration did not roll back storage"
)
failRegistration = false

local astronautRecord = { state = "Stored", model = restoredModel, root = restoredHandle }
local astronaut = load("AstronautRestore", {
	recordsById = { astronaut = astronautRecord },
	getStoredFolder = function()
		return storedFolder
	end,
	getAstronautFolder = function()
		return astronautFolder
	end,
	WorldItemSystem = externalWorld,
	zeroVelocities = function() end,
	finishModelCarry = function()
		return true
	end,
	setState = function(record, state)
		record.state = state
	end,
	setCollisionGroupForModel = function() end,
	ASTRONAUT_COLLISION_GROUP = "Astronaut",
	setActivity = function() end,
	registerCarryable = function()
		return true
	end,
	notifyShieldOffline = function() end,
})
local astronautItem = { kind = "Astronaut", astronautId = "astronaut" }
failGeometry = true
restoredModel.Parent = storedFolder
originalPosition = restoredHandle.Position
expectRestored(not astronaut(astronautItem, vector.zero, "Drop", actor), "unsafe astronaut drop succeeded")
expectRestored(
	restoredModel.Parent == storedFolder
		and astronautRecord.state == "Stored"
		and restoredHandle.Position == originalPosition,
	"unsafe astronaut drop mutated stored parent/state/position"
)
failGeometry = false
expectRestored(astronaut(astronautItem, vector.zero, "Drop", actor), "safe astronaut drop failed")
expectRestored(
	astronautRecord.state == "Ragdolled" and astronautRecord.lastReleasedBy == actor and restoredHandle.Position.X == 21,
	"astronaut actual bounds or dropper contract changed"
)
astronautRecord.state = "Stored"
restoredModel.Parent = storedFolder
callsBefore = offsetCalls
expectRestored(astronaut(astronautItem, vector.new(7, 2, 1), "Spill", nil), "astronaut spill failed")
expectRestored(
	offsetCalls == callsBefore and restoredHandle.Position.X == 7,
	"astronaut spill changed geometry semantics"
)
print(`PASS {restoredChecks} real authored spawn/corpse/astronaut restore assertions`)
